import SwiftUI
import WebKit

@MainActor
final class Page: NSObject, ObservableObject {
    struct Prefs: Equatable { var flat = false, contrast = false }

    static let home = URL(string: "https://ideas.ruforge.app/")!
    /// The bridge runs apart from the page's own scripts, so the page cannot call into the shell.
    private static let world = WKContentWorld.defaultClient

    @Published private(set) var bars: [Bar] = []
    @Published private(set) var failed = false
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
        view.load(URLRequest(url: Self.home))
    }

    func tap(_ bar: Int, _ item: Int) { run("shell.tap(\(bar),\(item))") }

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
        guard let s = m.body as? String, let b = try? JSONDecoder().decode([Bar].self, from: Data(s.utf8)) else { return }
        bars = b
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

    func webView(_ v: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { bars = [] }
    func webView(_ v: WKWebView, didFinish n: WKNavigation!) { sendPrefs() }
    func webView(_ v: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        NSLog("shell load failed: %@", e.localizedDescription)
        if (e as NSError).code != NSURLErrorCancelled { failed = true }
    }
    func webViewWebContentProcessDidTerminate(_ v: WKWebView) { load() }
}
