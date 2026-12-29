import Foundation

/// bridge.js comes from the website, so a web deploy reaches installed apps. Behind that copy are the last one that worked
/// and then the one this build carries.
@MainActor
enum BridgeScript {
    /// The page sees it as `SHELL`. Raise it when this app gains something bridge.js has to check for before using.
    static let shell = 2
    static let cache = URL.cachesDirectory.appending(path: "bridge.js")
    static var bundled: String { try! String(contentsOf: Bundle.main.url(forResource: "bridge", withExtension: "js")!, encoding: .utf8) }

    /// The website's copy if it comes quickly, else the last one that worked. Nil leaves the bundled one.
    static func latest() async -> String? {
        #if DEBUG
        // A test run looks at the bridge it was built with, not the live one.
        if ProcessInfo.processInfo.environment["SEED_JS"] != nil { return nil }
        #endif
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForResource = 1.5
        let session = URLSession(configuration: c)
        defer { session.finishTasksAndInvalidate() }
        if let got = try? await session.data(from: Page.home.appending(path: "bridge.js"), delegate: Stay()),
           let h = got.1 as? HTTPURLResponse, h.statusCode == 200,
           // A file that is not there is answered with the page itself.
           h.mimeType?.hasSuffix("javascript") == true,
           let js = String(data: got.0, encoding: .utf8) { return js }
        return try? String(contentsOf: cache, encoding: .utf8)
    }
}

/// Follows no redirect, so the script can only come from the site itself.
private final class Stay: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }
}
