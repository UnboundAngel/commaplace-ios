import SwiftUI

/// The page's message box as bridge.js reads it. `seq` is the last typing the page has seen.
struct Comp: Decodable, Equatable {
    let text, hint: String
    let x, w: CGFloat
    let seq: Int
    let lead, inner, trail: [Item]
    let send: Item
    let go: Bool
    /// On the screen with nothing over it.
    let live: Bool
}

/// The message box in real glass. Everything typed goes into the page's own hidden field, so drafts, autocomplete and
/// sending stay the page's.
struct Composer: View {
    let page: Page
    @ObservedObject var layer: Layer
    let c: Comp
    let ns: Namespace.ID
    @FocusState private var focused: Bool
    @State private var keyboard: CGFloat = 0

    private var lift: CGFloat { focused ? keyboard : 0 }
    private var sends: Bool { c.go || !layer.text.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 8) {
                if !c.lead.isEmpty {
                    buttons(c.lead).padding(.horizontal, 5).frame(height: 46)
                        .glass("lead", in: ns, shape: Capsule())
                }
                HStack(alignment: .bottom, spacing: 0) {
                    buttons(c.inner).padding(.leading, c.inner.isEmpty ? 0 : 4)
                    TextField("", text: Binding(get: { layer.text }, set: { layer.typed($0) }), prompt: Text(c.hint).foregroundStyle(.white.opacity(0.6)), axis: .vertical)
                        .lineLimit(1...6)
                        .font(.system(size: 17))
                        .tint(Color.clay)
                        .focused($focused)
                        .padding(.vertical, 12)
                        .frame(minHeight: 46)
                        .padding(.leading, c.inner.isEmpty ? 16 : 4)
                        .padding(.trailing, c.trail.isEmpty && !sends ? 16 : 4)
                    buttons(c.trail).padding(.trailing, c.trail.isEmpty || sends ? 0 : 4)
                    if sends {
                        GlassButton(page: page, item: c.send, ink: c.go ? .black : .white)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(c.go ? 1 : 0.12), in: .circle)
                            .padding(5)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .frame(minHeight: 46)
                .glass("box", in: ns, shape: RoundedRectangle(cornerRadius: 23, style: .continuous))
            }
            .frame(width: c.w)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("layer")) } action: { layer.box = $0 }
            .padding(.leading, c.x)
            .padding(.bottom, lift > 0 ? lift + 8 : max(10, page.view.safeAreaInsets.bottom))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.smooth(duration: 0.3), value: lift)
        .animation(.smooth(duration: 0.25), value: c.lead.count)
        .animation(.smooth(duration: 0.2), value: sends)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            keyboard = max(0, page.view.bounds.height - f.minY)
        }
        .onChange(of: lift) { page.keyboard(lift, layer.id) }
        .onChange(of: layer.focus) { focused = layer.focus }
        .onChange(of: focused) {
            layer.focus = focused
            if !focused { layer.blur() }
        }
        .onAppear { focused = layer.focus }
        .onDisappear {
            layer.focus = false
            page.keyboard(0, layer.id)
        }
    }

    private func buttons(_ items: [Item]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                GlassButton(page: page, item: item).frame(width: 38, height: 46)
            }
        }
    }
}
