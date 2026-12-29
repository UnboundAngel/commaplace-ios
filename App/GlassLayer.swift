import SwiftUI

/// One of the page's buttons. `id` names it to bridge.js, `pics` are the page's own icons.
struct Item: Decodable, Equatable {
    let id: Int
    let symbol, text, badge: String
    let pics: [String]
    let on: Bool
    /// The rows of its drawer, when that is a short list: a tap then grows them out of the button as a menu.
    let menu: [Block]?
}

/// One floating bar of the page's buttons, measured by bridge.js from the corner of its layer's marker.
struct Bar: Decodable, Identifiable, Equatable {
    let id: String
    let x, y, w, h: CGFloat
    /// On the screen with nothing over it.
    let live: Bool
    let items: [Item]
    /// Only on a plate: glass behind a surface the page draws itself, with these corners.
    let r: CGFloat?
    var frame: CGRect { CGRect(x: x, y: y, width: w, height: h) }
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

    func glass(_ id: String, in ns: Namespace.ID, shape: some InsettableShape) -> some View {
        glassEffect(.regular.interactive(), in: shape).glassEffectID(id, in: ns).rim(shape)
    }
}

/// Native sheets for the page's drawers, over the whole page. Its floating glass is in the page's own layers.
struct GlassLayer: View {
    @ObservedObject var page: Page

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
                guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                page.under(max(0, page.view.bounds.height - f.minY))
            }
            .sheet(isPresented: Binding(get: { page.state.sheet != nil && !page.closing }, set: { if !$0 { page.closeDrawer() } })) {
                Drawer(page: page)
            }
    }
}

/// Real Liquid Glass for one layer's floating buttons and composer. The system adapts it to the user's transparency and
/// contrast settings.
struct LayerGlass: View {
    let page: Page
    @ObservedObject var layer: Layer
    @Namespace private var ns

    var body: some View {
        // Less than the 6 points between Back and Threads, or the two would melt together.
        GlassEffectContainer(spacing: 4) {
            ZStack(alignment: .topLeading) {
                ForEach(layer.bars) { bar in
                    if let r = bar.r {
                        Color.clear
                            .frame(width: bar.w, height: bar.h)
                            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: r, style: .continuous))
                            .position(x: bar.frame.midX, y: bar.frame.midY)
                    } else {
                        HStack(spacing: 0) {
                            ForEach(Array(bar.items.enumerated()), id: \.offset) { _, item in GlassButton(page: page, item: item) }
                        }
                        .padding(.horizontal, bar.items.count > 1 ? 4 : 0)
                        .frame(width: bar.w, height: bar.h)
                        // The list's button has the corners of the search field beside it. The rest are round.
                        .glass(bar.id, in: ns, shape: RoundedRectangle(cornerRadius: layer.id == "side" ? 14 : bar.h / 2))
                        .position(x: bar.frame.midX, y: bar.frame.midY)
                    }
                }
                if let c = layer.comp { Composer(page: page, layer: layer, c: c, ns: ns) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .coordinateSpace(.named("layer"))
        .ignoresSafeArea()
        // Only the scroll button comes and goes while the layer is at rest.
        .animation(.smooth(duration: 0.3), value: layer.bars.contains { $0.id == ".dend" })
    }
}

struct GlassButton: View {
    let page: Page
    let item: Item
    var ink = Color.white

    var body: some View {
        if let menu = item.menu, !menu.isEmpty {
            Menu { MenuRows(page: page, blocks: menu) } label: { face }
                // Top to bottom as the page lists them, also when the menu opens upwards.
                .menuOrder(.fixed)
                .menuStyle(.button)
                .buttonStyle(.plain)
        } else {
            Button { page.tap(item.id) } label: { face }
                .buttonStyle(.plain)
        }
    }

    private var face: some View {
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
}

/// A drawer's rows as a system menu. A heading in the drawer heads the rows after it.
private struct MenuRows: View {
    @ObservedObject var page: Page
    let blocks: [Block]

    var body: some View {
        ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
            if b.kind == "rows" {
                Section {
                    ForEach(Array(b.rows.enumerated()), id: \.offset) { _, r in row(r) }
                } header: {
                    if i > 0, blocks[i - 1].kind == "label" { Text(blocks[i - 1].text) }
                }
            }
        }
    }

    private func row(_ r: Block.Row) -> some View {
        Group {
            if r.end == "check" {
                Toggle(isOn: Binding(get: { true }, set: { _ in page.tap(r.id) })) { face(r) }
            } else {
                Button(role: r.bad ? .destructive : nil) { page.tap(r.id) } label: { face(r) }
            }
        }
        .disabled(r.off)
    }

    @ViewBuilder private func face(_ r: Block.Row) -> some View {
        let sub = [r.sub, r.value].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        Text(r.text)
        if !sub.isEmpty { Text(sub) }
        // The pictures are 96 pixels square, and a menu shows them at their own size.
        if let i = r.pics.first.flatMap({ page.pics[$0]?.cgImage }) { Image(uiImage: UIImage(cgImage: i, scale: 4, orientation: .up)) }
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
