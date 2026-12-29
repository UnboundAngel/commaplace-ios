import AuthenticationServices

/// Google and Apple in the system's own sign-in sheets. The page sends a challenge and finishes with the server itself:
/// what comes back here only works together with the cookie that challenge was made with.
@MainActor
final class SignIn: NSObject {
    struct Ask: Decodable { let how, challenge: String }
    typealias Answer = ([String: String]) -> Void

    private let window: () -> UIWindow?
    private var answer: Answer?
    /// Both stop when nothing holds them.
    private var webSheet: ASWebAuthenticationSession?
    private var appleSheet: ASAuthorizationController?

    init(window: @escaping () -> UIWindow?) { self.window = window }

    /// Always answers, or the page would wait for ever.
    func start(_ ask: Ask, answer: @escaping Answer) {
        guard self.answer == nil, ask.challenge.wholeMatch(of: /[A-Za-z0-9_-]{43}/) != nil else { return answer(["result": "failed"]) }
        self.answer = answer
        switch ask.how {
        case "google": google(ask.challenge)
        case "apple": apple(ask.challenge)
        default: finish(["result": "failed"])
        }
    }

    private func finish(_ r: [String: String]) {
        let done = answer
        (answer, webSheet, appleSheet) = (nil, nil, nil)
        done?(r)
    }

    private func google(_ challenge: String) {
        let url = Page.home.appending(path: "api/auth/google").appending(queryItems: [.init(name: "app", value: challenge)])
        let s = ASWebAuthenticationSession(url: url, callback: .customScheme("commaplace")) { @Sendable [weak self] back, error in
            let items = back.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
            let value = { (name: String) in items.first { $0.name == name }?.value }
            let cancelled = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
            let r = value("code").map { ["code": $0] } ?? ["result": cancelled ? "cancelled" : value("signin") ?? "failed"]
            Task { @MainActor in self?.finish(r) }
        }
        s.presentationContextProvider = self
        webSheet = s
        if !s.start() { finish(["result": "failed"]) }
    }

    private func apple(_ challenge: String) {
        let r = ASAuthorizationAppleIDProvider().createRequest()
        r.requestedScopes = [.fullName, .email]
        r.nonce = challenge
        let c = ASAuthorizationController(authorizationRequests: [r])
        c.delegate = self
        c.presentationContextProvider = self
        appleSheet = c
        c.performRequests()
    }
}

extension SignIn: ASWebAuthenticationPresentationContextProviding, ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for s: ASWebAuthenticationSession) -> ASPresentationAnchor { window() ?? ASPresentationAnchor() }
    func presentationAnchor(for c: ASAuthorizationController) -> ASPresentationAnchor { window() ?? ASPresentationAnchor() }
}

extension SignIn: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization a: ASAuthorization) {
        guard let id = a.credential as? ASAuthorizationAppleIDCredential, let token = id.identityToken else { return finish(["result": "failed"]) }
        // Apple gives the name only the first time.
        finish(["token": String(decoding: token, as: UTF8.self), "name": id.fullName?.formatted() ?? ""])
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        NSLog("shell apple sign-in failed: %@", error.localizedDescription)
        finish(["result": (error as? ASAuthorizationError)?.code == .canceled ? "cancelled" : "failed"])
    }
}
