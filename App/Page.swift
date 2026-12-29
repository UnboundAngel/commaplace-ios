import SwiftUI
import WebKit

/// What bridge.js last saw on the page.
struct PageState: Decodable {
    var layers: [Layer.State] = []
    var sheet: [Block]?
    var ready = false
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
    /// Swiped away here, while the page still has to close it.
    @Published private(set) var closing = false
    @Published private(set) var pics: [String: UIImage] = [:]
    @Published private(set) var failed = false
    @Published private(set) var painted = false
    /// Bottom to top. The numbers are the widths bridge.js gives their markers.
    private lazy var layers = [Layer("side", 20011, page: self), Layer("chat", 20012, page: self), Layer("thr", 20013, page: self)]
    private var hosting = false
    /// The layer whose message box is above the keyboard.
    private var typing: String?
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
        v.glass = { [weak self, unowned v] p, e in
            guard let self else { return nil }
            for l in layers.reversed() { if let hit = l.hit(p, from: v, with: e) { return hit } }
            return nil
        }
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

    func tap(_ id: Int) { run("shell.tap(\(id))") }

    func write(_ id: Int, _ s: String) { run("shell.write(\(id),\(Self.json(s)))") }

    static func json(_ v: some Encodable) -> String {
        (try? JSONEncoder().encode(v)).map { String(decoding: $0, as: UTF8.self) } ?? "null"
    }

    func keyboard(_ height: CGFloat, _ id: String) {
        // A box left behind closes its keyboard after the next one has opened its own.
        guard height > 0 || typing == id else { return }
        typing = height > 0 ? id : nil
        run("shell.lift(\(Int(height)))")
    }
    func under(_ height: CGFloat) { run("shell.under(\(Int(height)))") }

    /// WebKit makes a marker's scroll view a few frames after the page asks, and again whenever it rebuilds the layer.
    func host() {
        guard !hosting else { return }
        hosting = true
        Task {
            for _ in 0..<90 {
                for l in layers where l.wanted && !l.attached && l.attach() { run("shell.hosted('\(l.id)',true)") }
                if layers.allSatisfy({ !$0.wanted || $0.attached }) { break }
                try? await Task.sleep(for: .milliseconds(8))
            }
            hosting = false
            for l in layers where l.wanted && !l.attached {
                NSLog("shell no place for the glass in %@", l.id)
                run("shell.hosted('\(l.id)',false)")
            }
        }
    }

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
            if d != drawer { drawer = d }
        } else { closing = false }
        for new in s.layers {
            guard let l = layers.first(where: { $0.id == new.id }) else { continue }
            l.show(new)
            if !l.attached { host() }
        }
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

    func run(_ js: String) { view.evaluateJavaScript(js, in: nil, in: Self.world) { _ in } }
}

/// Without the bar of arrows and a tick that iOS puts above the keyboard for web pages.
final class BareWebView: WKWebView {
    override var inputAccessoryView: UIView? { nil }

    /// The glass at a point. WebKit does not know about it and would hand the touch to the page underneath.
    var glass: ((CGPoint, UIEvent?) -> UIView?)?
    override func hitTest(_ p: CGPoint, with e: UIEvent?) -> UIView? { glass?(p, e) ?? super.hitTest(p, with: e) }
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
        struct Focus: Decodable { let id: String, on: Bool }
        struct Message: Decodable { let state: PageState?, pics: [String: Data]?, focus: Focus?, buzz: Double? }
        guard let s = m.body as? String else { return }
        do {
            let m = try JSONDecoder().decode(Message.self, from: Data(s.utf8))
            for (k, d) in m.pics ?? [:] { pics[k] = UIImage(data: d) }
            if let f = m.focus { layers.first { $0.id == f.id }?.focus = f.on }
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
        layers.forEach { $0.reset() }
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
