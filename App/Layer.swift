import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// One of the page's sliding layers (list, chat, thread) and the glass that rides on it. bridge.js leaves a scrolling
/// marker in the layer, WebKit backs it with a real UIScrollView, and the glass is hosted in there. So whatever moves the
/// layer moves the glass in the same frame, and whatever covers the layer covers the glass.
@MainActor
final class Layer: ObservableObject {
    struct State: Decodable {
        let id: String
        let bars: [Bar]
        let comp: Comp?
    }

    let id: String
    @Published private(set) var bars: [Bar] = []
    @Published private(set) var comp: Comp?
    @Published private(set) var text = ""
    @Published var focus = false
    /// The message box as laid out.
    var box = CGRect.zero {
        didSet { if box.height != oldValue.height { page.run("shell.height('\(id)',\(Int(box.height.rounded(.up))))") } }
    }
    /// The page has this layer, so its glass belongs in it.
    private(set) var wanted = false

    private let width: CGFloat
    private unowned let page: Page
    private var seq = 0
    private lazy var holder = Holder { [weak self] in self?.page.host() }
    private lazy var host: UIHostingController<LayerGlass> = {
        let h = UIHostingController(rootView: LayerGlass(page: page, layer: self))
        // The page does its own layout around the keyboard and the notch.
        h.safeAreaRegions = []
        h.overrideUserInterfaceStyle = .dark
        h.view.backgroundColor = .clear
        // VoiceOver reads the page's own buttons, which are still underneath.
        h.view.accessibilityElementsHidden = true
        return h
    }()

    init(_ id: String, _ width: CGFloat, page: Page) {
        self.id = id
        self.width = width
        self.page = page
    }

    var attached: Bool { holder.window != nil }

    /// Puts the glass in the layer. False while WebKit has not made the marker's scroll view yet.
    func attach() -> Bool {
        guard !attached else { return true }
        guard let s = page.view.scrollView.marker(width), !s.bounds.isEmpty else { return false }
        let near = sequence(first: s as UIResponder, next: { $0.next }).first { $0 is UIViewController } as? UIViewController
        if host.parent == nil { near?.addChild(host) }
        if host.view.superview == nil {
            host.view.frame = holder.bounds
            host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            holder.addSubview(host.view)
        }
        s.topEdgeEffect.isHidden = true
        holder.frame = CGRect(origin: .zero, size: s.bounds.size)
        s.addSubview(holder)
        host.didMove(toParent: host.parent)
        return attached
    }

    func show(_ s: State) {
        wanted = true
        // The page changed the text itself: a draft, a picked tag, or a sent message.
        if let c = s.comp, comp == nil || c.seq == seq, c.text != text { text = c.text }
        if s.bars != bars { bars = s.bars }
        if s.comp != comp { comp = s.comp }
    }

    /// The page it was in is gone.
    func reset() {
        wanted = false
        holder.removeFromSuperview()
        (bars, comp, text, focus, seq) = ([], nil, "", false, 0)
    }

    func typed(_ s: String) {
        guard s != text else { return }
        text = s
        seq += 1
        page.run("shell.type('\(id)',\(seq),\(Page.json(s)))")
    }

    func blur() { page.run("shell.blur('\(id)')") }

    /// The glass under a finger, if any of it is on the screen and uncovered.
    func hit(_ p: CGPoint, from v: UIView, with e: UIEvent?) -> UIView? {
        guard attached else { return nil }
        let q = v.convert(p, to: holder)
        guard bars.contains(where: { $0.live && $0.frame.contains(q) }) || comp?.live == true && box.contains(q) else { return nil }
        // The marker scrolls only so that WebKit makes it a scroll view.
        (holder.superview as? UIScrollView)?.isScrollEnabled = false
        return holder.hitTest(q, with: e)
    }
}

/// Reports when WebKit rebuilds the layer and drops the glass with it.
private final class Holder: UIView {
    private let lost: @MainActor () -> Void

    init(lost: @escaping @MainActor () -> Void) {
        self.lost = lost
        super.init(frame: .zero)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let g = Claim(target: nil, action: nil)
        g.cancelsTouchesInView = false
        g.delaysTouchesEnded = false
        addGestureRecognizer(g)
    }
    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { lost() }
    }
}

/// Wins a touch on the glass from WebKit's own taps and long presses, which would also click the page underneath and take
/// the keyboard. The page still sees the finger, so its swipes can start on the glass.
private final class Claim: UIGestureRecognizer {
    private func theirs(_ g: UIGestureRecognizer) -> Bool {
        guard g is UITapGestureRecognizer || g is UILongPressGestureRecognizer, let v = view, let o = g.view else { return false }
        return !o.isDescendant(of: v)
    }

    override func canPrevent(_ g: UIGestureRecognizer) -> Bool { theirs(g) }
    override func canBePrevented(by g: UIGestureRecognizer) -> Bool { false }
    override func shouldBeRequiredToFail(by g: UIGestureRecognizer) -> Bool { theirs(g) }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { if state == .possible { state = .began } }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish(event, .ended) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(event, .cancelled) }

    private func finish(_ event: UIEvent, _ end: UIGestureRecognizer.State) {
        let left = event.touches(for: self)?.contains { $0.phase != .ended && $0.phase != .cancelled } ?? false
        if !left { state = end }
    }
}

private extension UIView {
    func marker(_ width: CGFloat) -> UIScrollView? {
        if let s = self as? UIScrollView, abs(s.contentSize.width - width) < 1 { return s }
        for v in subviews { if let s = v.marker(width) { return s } }
        return nil
    }
}
