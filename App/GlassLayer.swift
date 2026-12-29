import SwiftUI

/// One of the page's buttons. `id` names it to bridge.js, `pics` are the page's own icons.
struct Item: Decodable, Equatable {
    let id: Int
    let act, symbol, text, label, badge: String
    let pics: [String]
    let on: Bool
}

/// One floating bar of the page's buttons, measured by bridge.js in screen points.
struct Bar: Decodable, Identifiable, Equatable {
    let id: String
    let x, y, w, h: CGFloat
    let items: [Item]
}

extension Color {
    init?(_ c: [Double]?) {
        guard let c, c.count == 4, c[3] > 0 else { return nil }
        self.init(.sRGB, red: c[0], green: c[1], blue: c[2], opacity: c[3])
    }
}

private struct Rim<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.overlay {
            if contrast == .increased { shape.strokeBorder(.white.opacity(0.5), lineWidth: 1).allowsHitTesting(false) }
        }
    }
}

extension View {
    /// The outline the page draws on its own controls with Increase Contrast on.
    func rim(_ shape: some InsettableShape) -> some View { modifier(Rim(shape: shape)) }

    /// Interactive glass that a drawer can grow out of.
    func glass(_ id: String, in ns: Namespace.ID, shape: some InsettableShape) -> some View {
        glassEffect(.regular.interactive(), in: shape)
            .glassEffectID(id, in: ns)
            .rim(shape)
            .matchedTransitionSource(id: "zoom." + id, in: ns)
    }

    @ViewBuilder func zoom(from id: String?, in ns: Namespace.ID) -> some View {
        if let id { navigationTransition(.zoom(sourceID: "zoom." + id, in: ns)) } else { self }
    }
}

/// Real Liquid Glass over the page's floating buttons and composer, and native sheets for its drawers. The system
/// adapts the glass to the user's transparency and contrast settings.
struct GlassLayer: View {
    @ObservedObject var page: Page
    @Namespace private var ns

    var body: some View {
        // Less than the 6 points between Back and Threads, or the two would melt together.
        GlassEffectContainer(spacing: 4) {
            ZStack(alignment: .topLeading) {
                ForEach(page.state.bars) { bar in
                    HStack(spacing: 0) {
                        ForEach(Array(bar.items.enumerated()), id: \.offset) { _, item in
                            GlassButton(page: page, item: item, from: bar.id)
                        }
                    }
                    .padding(.horizontal, bar.items.count > 1 ? 4 : 0)
                    .frame(width: bar.w, height: bar.h)
                    .glass(bar.id, in: ns, shape: Capsule())
                    .position(x: bar.x + bar.w / 2, y: bar.y + bar.h / 2)
                }
                if let c = page.state.comp { Composer(page: page, c: c, ns: ns).id(c.id) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .animation(.smooth(duration: 0.3), value: page.state.bars.map(\.id))
        // The sliding page shows its own buttons, so the swap has to be a cut.
        .opacity(page.state.moving ? 0 : 1)
        .allowsHitTesting(!page.state.moving)
        .transaction(value: page.state.moving) { $0.animation = nil; $0.disablesAnimations = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            page.under(max(0, page.view.bounds.height - f.minY))
        }
        .sheet(isPresented: Binding(get: { page.state.sheet != nil && !page.closing }, set: { if !$0 { page.closeDrawer() } })) {
            Drawer(page: page).zoom(from: page.source, in: ns)
        }
    }
}

struct GlassButton: View {
    let page: Page
    let item: Item
    let from: String
    var ink = Color.white

    var body: some View {
        Button { page.tap(item.id, from: from) } label: {
            HStack(spacing: 6) {
                if item.symbol.isEmpty { Pics(page: page, keys: item.pics) } else {
                    Image(systemName: item.symbol).font(.system(size: 18, weight: .semibold))
                }
                if !item.text.isEmpty { Text(item.text).font(.system(size: 15, weight: .semibold)).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if item.on { Capsule().fill(.white.opacity(0.18)).padding(.vertical, 4) } }
            .overlay(alignment: .topTrailing) {
                if !item.badge.isEmpty {
                    Text(item.badge).font(.caption2.bold()).foregroundStyle(.black).padding(.horizontal, 5)
                        .frame(minWidth: 18, minHeight: 18).background(Color.clay, in: .capsule).offset(x: 3, y: -3)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.label)
        .accessibilityIdentifier("glass." + item.act)
    }
}

/// Icons and avatars as the page draws them.
struct Pics: View {
    @ObservedObject var page: Page
    let keys: [String]
    var size: CGFloat = 24

    var body: some View {
        HStack(spacing: -6) {
            ForEach(keys, id: \.self) { k in
                if let i = page.pics[k] { Image(uiImage: i).resizable().scaledToFit().frame(width: size, height: size) }
            }
        }
        .accessibilityHidden(true)
    }
}
