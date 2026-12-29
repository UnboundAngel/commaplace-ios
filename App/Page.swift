import SwiftUI
import WebKit

/// What bridge.js last saw on the page.
struct PageState: Decodable {
    var bars: [Bar] = []
    var comp: Comp?
    var sheet: [Block]?
    var ready = false
    /// A page is sliding in or out and carries its own buttons.
    var moving = false
}

@MainActor
final class Page: NSObject, ObservableObject {
    struct Prefs: Equatable { var flat = false, contrast = false }

    static let home = URL(string: "https://ideas.ruforge.app/")!
    /// The bridge runs apart from the page's own scripts, so the page cannot call into the shell.
    private static let world = WKContentWorld.defaultClient

    @Published private(set) var state = PageState()
    /// The open drawer, kept while its sheet slides away.
    @Published private(set) var drawer: [Block] = []
    /// The glass the drawer grows out of, when one was just tapped.
    @Published private(set) var source: String?
    /// Swiped away here, while the page still has to close it.
    @Published private(set) var closing = false
    @Published private(set) var pics: [String: UIImage] = [:]
    @Published private(set) var text = ""
    @Published private(set) var failed = false
    @Published private(set) var painted = false
    @Published var focus = false
    private var seq = 0
    private var tapped = (from: "", at: Date.distantPast)
    private var opened = Date()
    var prefs = Prefs() { didSet { if prefs != oldValue { sendPrefs() } } }

    lazy var view: WKWebView = {
        let c = WKWebViewConfiguration()
        c.limitsNavigationsToAppBoundDomains = true
        c.allowsInlineMediaPlayback = true
        c.userContentController.add(self, contentWorld: Self.world, name: "shell")
        #if DEBUG
        if let js = ProcessInfo.processInfo.environment["SEED_JS"] {
            c.userContentController.addUserScript(.init(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        #endif
        let js = try! String(contentsOf: Bundle.main.url(forResource: "bridge", withExtension: "js")!, encoding: .utf8)
        c.userContentController.addUserScript(.init(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: Self.world))

        let v = BareWebView(frame: .zero, configuration: c)
        v.navigationDelegate = self
        v.uiDelegate = self
        v.isOpaque = false
        v.backgroundColor = UIColor(Color.base)
        v.scrollView.contentInsetAdjustmentBehavior = .never
        v.scrollView.bounces = false
        #if DEBUG
        v.isInspectable = true
        #endif
        return v
    }()

    func load() {
        failed = false
        painted = false
        opened = Date()
        view.load(URLRequest(url: Self.home))
    }

    func tap(_ id: Int, from: String? = nil) {
        if let from { tapped = (from, Date()) }
        run("shell.tap(\(id))")
    }

    func typed(_ s: String) {
        guard s != text, let json = try? JSONEncoder().encode(s) else { return }
        text = s
        seq += 1
        run("shell.type(\(seq),\(String(decoding: json, as: UTF8.self)))")
    }

    func write(_ id: Int, _ s: String) {
        guard let json = try? JSONEncoder().encode(s) else { return }
        run("shell.write(\(id),\(String(decoding: json, as: UTF8.self)))")
    }

    func blur() { run("shell.blur()") }
    func keyboard(_ height: CGFloat) { run("shell.lift(\(Int(height)))") }
    func under(_ height: CGFloat) { run("shell.under(\(Int(height)))") }
    func composerHeight(_ height: CGFloat) { run("shell.height(\(Int(height.rounded(.up))))") }

    func closeDrawer() {
        guard state.sheet != nil, !closing else { return }
        closing = true
        run("shell.close()")
        // If the page kept its drawer, or opened the next one in the same moment, show it again.
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            closing = false
        }
    }

    private func show(_ s: PageState) {
        if let d = s.sheet {
            if state.sheet == nil { source = tapped.at.timeIntervalSinceNow > -2 ? tapped.from : nil }
            if d != drawer { drawer = d }
        } else { closing = false }
        // The page changed the text itself: a draft, a picked tag, or a sent message.
        if let c = s.comp, c.id != state.comp?.id || c.seq == seq, c.text != text { text = c.text }
        state = s
        if s.ready { paint("page") }
    }

    private func clock(_ what: String) { NSLog("shell %@ after %.1fs", what, Date().timeIntervalSince(opened)) }

    private func paint(_ by: String) {
        guard !painted else { return }
        painted = true
        clock("painted by " + by)
    }

    private func sendPrefs() {
        NSLog("shell prefs flat=%d contrast=%d", prefs.flat ? 1 : 0, prefs.contrast ? 1 : 0)
        run("shell.prefs(\(prefs.flat),\(prefs.contrast))")
    }

    private func run(_ js: String) { view.evaluateJavaScript(js, in: nil, in: Self.world) { _ in } }
}

/// Without the bar of arrows and a tick that iOS puts above the keyboard for web pages.
final class BareWebView: WKWebView {
    override var inputAccessoryView: UIView? { nil }
}

struct PageView: UIViewRepresentable {
    let page: Page

    func makeUIView(context: Context) -> WKWebView {
        // Publishing a change while SwiftUI is still building the view is not allowed.
        DispatchQueue.main.async { page.load() }
        return page.view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

extension Page: WKScriptMessageHandler {
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        struct Message: Decodable { let state: PageState?, pics: [String: Data]?, focus: Bool?, buzz: Double? }
        guard let s = m.body as? String else { return }
        do {
            let m = try JSONDecoder().decode(Message.self, from: Data(s.utf8))
            for (k, d) in m.pics ?? [:] { pics[k] = UIImage(data: d) }
            if let f = m.focus, f != focus { focus = f }
            if let s = m.state { show(s) }
            if let ms = m.buzz { UIImpactFeedbackGenerator(style: ms >= 12 ? .medium : .light).impactOccurred() }
        } catch { NSLog("shell message failed: %@", "\(error)") }
    }
}

extension Page: WKNavigationDelegate, WKUIDelegate {
    func webView(_ v: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = a.request.url, a.targetFrame?.isMainFrame != false, url.host() != Self.home.host(),
              ["http", "https", "mailto"].contains(url.scheme) else { return .allow }
        await UIApplication.shared.open(url)
        return .cancel
    }

    func webView(_ v: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = a.request.url { UIApplication.shared.open(url) }
        return nil
    }

    // Not when a load starts: one that never arrives, such as a link opened outside, leaves the old page and its buttons.
    func webView(_ v: WKWebView, didCommit n: WKNavigation!) {
        clock("first bytes")
        seq = 0
        show(PageState())
        // The app scrolls its own lists and must never move as a whole. Plain pages such as Privacy do scroll.
        v.scrollView.isScrollEnabled = v.url?.path() != Self.home.path()
    }
    func webView(_ v: WKWebView, didFinish n: WKNavigation!) {
        clock("loaded")
        sendPrefs()
        // A page the bridge cannot read still has to come out from behind the launch view.
        Task {
            try? await Task.sleep(for: .seconds(4))
            paint("fallback")
        }
    }
    func webView(_ v: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        NSLog("shell load failed: %@", e.localizedDescription)
        if (e as NSError).code != NSURLErrorCancelled { failed = true }
    }
    func webViewWebContentProcessDidTerminate(_ v: WKWebView) { load() }
}
