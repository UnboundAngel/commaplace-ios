import SwiftUI

/// One part of the page's open drawer: head, label, note, quote, field, rows, chips, buttons, link or suggestion.
struct Block: Decodable, Equatable {
    struct Row: Decodable, Equatable {
        let id: Int
        let tap, bad, off: Bool
        let text, sub, value, end: String
        let pics: [String]
        let seg: [Step]
        let tint: [Double]?
    }
    struct Step: Decodable, Equatable {
        let id: Int
        let text, label: String
        let on: Bool
    }
    struct Chip: Decodable, Equatable {
        let id: Int
        let text: String
        let pics: [String]
        let on: Bool
        let tint: [Double]?
    }
    let kind, text, sub: String
    let back: Int
    let id, max: Int?
    /// A one-line field.
    let line: Bool?
    let top, count: String?
    let pair: [String]?
    let pics: [String]
    let rows: [Row]
    let chips: [Chip]
}

/// The page's drawer in a system sheet. Taps go to the page's own buttons, which redraw or close it.
struct Drawer: View {
    @ObservedObject var page: Page
    @State private var height: CGFloat = 320

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(page.drawer.enumerated()), id: \.offset) { i, b in block(b, first: i == 0) }
            }
            .padding(.horizontal, 18)
            .padding(.top, 30)
            .padding(.bottom, 10)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(height > page.view.bounds.height * 0.75 ? [.medium, .large] : [.height(height)])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("drawer")
    }

    @ViewBuilder private func block(_ b: Block, first: Bool) -> some View {
        switch b.kind {
        case "head": head(b)
        case "label": HStack {
            Text(b.text).font(first ? Font.title3.bold() : Font.subheadline.weight(.semibold)).foregroundStyle(first ? .primary : .secondary)
                .accessibilityAddTraits(.isHeader)
            if !b.sub.isEmpty {
                Spacer(minLength: 8)
                Text(b.sub).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        case "field": Field(page: page, b: b)
        case "quote": Text(b.text).padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
        case "rows": rows(b.rows)
        case "chips": chips(b.chips)
        case "buttons": buttons(b.chips)
        case "sugg": sugg(b)
        case "link": ForEach(Array(b.chips.enumerated()), id: \.offset) { _, c in
            Button { page.tap(c.id) } label: {
                Text(c.text).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        default: Text(b.text).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
        }
    }

    private func head(_ b: Block) -> some View {
        HStack(spacing: 12) {
            if b.back > 0 {
                Button { page.tap(b.back) } label: { Image(systemName: "chevron.left").font(.headline).frame(width: 40, height: 40) }
                    .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).rim(Circle()).accessibilityLabel("Back")
            }
            if !b.pics.isEmpty { Pics(page: page, keys: b.pics, size: 40) }
            VStack(alignment: .leading, spacing: 2) {
                Text(b.text).font(.title3.bold()).lineLimit(2)
                if !b.sub.isEmpty { Text(b.sub).font(.subheadline).foregroundStyle(.secondary) }
            }
            // The head's own action, such as Submit.
            if let c = b.chips.first {
                Spacer(minLength: 8)
                Button { page.tap(c.id) } label: {
                    Text(c.text).font(.headline).foregroundStyle(c.on ? Color.white : Color.secondary)
                        .padding(.horizontal, 16).frame(minHeight: 40).contentShape(.capsule)
                }
                .buttonStyle(.plain).disabled(!c.on)
                .glassEffect(.regular.tint(c.on ? Color.clay : nil).interactive(), in: .capsule)
                .rim(Capsule())
            }
        }
    }

    /// One suggestion at a time: the arrows, the drawing of the change and at most three lines, which lead to its message.
    private func sugg(_ b: Block) -> some View {
        VStack(spacing: 10) {
            if b.chips.count == 2 {
                HStack(spacing: 6) {
                    arrow(b.chips[0], "chevron.left", "Previous suggestion")
                    Text(b.count ?? "").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                    arrow(b.chips[1], "chevron.right", "Next suggestion")
                }
            }
            Button { if let id = b.id { page.tap(id) } } label: {
                VStack(spacing: 6) {
                    VStack(spacing: 6) {
                        if let pair = b.pair {
                            HStack(alignment: .top, spacing: 0) {
                                ForEach(Array(pair.enumerated()), id: \.offset) { i, title in
                                    VStack(spacing: 4) {
                                        drawing(b.pics.dropFirst(i + 1).first, 12 / 13).frame(width: 56)
                                        Text(title).font(.footnote.weight(.medium)).lineLimit(4)
                                    }
                                    .padding(.horizontal, 6).frame(maxWidth: .infinity)
                                }
                            }
                        }
                        drawing(b.pics.first, b.pair == nil ? 24 / 13 : 89 / 29)
                    }
                    .frame(maxWidth: b.pair == nil ? 300 : 400).padding(.bottom, 8)
                    if let top = b.top, !top.isEmpty { Text(top).font(.subheadline).foregroundStyle(.secondary) }
                    if !b.text.isEmpty { Text(b.text).font(.title3.weight(.semibold)) }
                    if !b.sub.isEmpty { Text(b.sub).font(.subheadline).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain).allowsHitTesting(b.id != nil)
            .id(b.pics.joined() + b.text)
            .transition(.opacity)
        }
        .animation(.smooth(duration: 0.25), value: b)
    }

    private func drawing(_ key: String?, _ ratio: CGFloat) -> some View {
        Group {
            if let art = key.flatMap({ page.pics[$0] }) { Image(uiImage: art).resizable().scaledToFit() } else { Color.clear }
        }
        .aspectRatio(ratio, contentMode: .fit)
    }

    private func arrow(_ c: Block.Chip, _ symbol: String, _ label: String) -> some View {
        Button { page.tap(c.id) } label: { Image(systemName: symbol).font(.headline).frame(width: 44, height: 40).contentShape(.rect) }
            .buttonStyle(.plain).disabled(!c.on).opacity(c.on ? 1 : 0.25).accessibilityLabel(label)
    }

    private func rows(_ list: [Block.Row]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, r in
                if i > 0 { Divider().padding(.leading, r.pics.isEmpty ? 16 : 54) }
                if r.tap { Button { page.tap(r.id) } label: { row(r) }.buttonStyle(RowStyle()).disabled(r.off) } else { row(r) }
            }
        }
        .card()
    }

    private func row(_ r: Block.Row) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                if !r.pics.isEmpty { Pics(page: page, keys: r.pics) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.text).foregroundStyle(r.bad ? Color.red : Color.primary)
                    if !r.sub.isEmpty { Text(r.sub).font(.footnote).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if !r.value.isEmpty { Text(r.value).font(.subheadline).foregroundStyle(.secondary) }
                switch r.end {
                case "check": Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.clay)
                case "more": Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                case "on", "off": Toggle("", isOn: .constant(r.end == "on")).labelsHidden().tint(Color.clay).allowsHitTesting(false)
                default: EmptyView()
                }
            }
            if !r.seg.isEmpty { steps(r) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .opacity(r.off ? 0.4 : 1)
        .contentShape(.rect)
        .accessibilityAddTraits(r.end == "check" ? .isSelected : [])
    }

    private func steps(_ r: Block.Row) -> some View {
        HStack(spacing: 6) {
            ForEach(r.seg, id: \.text) { s in
                Button { page.tap(s.id) } label: {
                    Text(s.text).fontWeight(.semibold).foregroundStyle(s.on ? Color.black : Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(s.on ? (Color(r.tint) ?? Color.clay) : Color.white.opacity(0.1), in: .capsule)
                        .rim(Capsule())
                }
                .buttonStyle(.plain).accessibilityLabel(s.label).accessibilityAddTraits(s.on ? .isSelected : [])
            }
        }
        .animation(.smooth(duration: 0.2), value: r.seg)
    }

    private func chips(_ list: [Block.Chip]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: list.contains { !$0.pics.isEmpty } ? 76 : 100), spacing: 8)], spacing: 8) {
            ForEach(Array(list.enumerated()), id: \.offset) { _, c in
                Button { page.tap(c.id) } label: {
                    VStack(spacing: 4) {
                        if !c.pics.isEmpty { Pics(page: page, keys: c.pics, size: 22) }
                        Text(c.text).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.vertical, c.pics.isEmpty ? 0 : 6)
                    .background(Color.white.opacity(c.on ? 0.24 : 0.08), in: .rect(cornerRadius: 16))
                    .rim(RoundedRectangle(cornerRadius: 16))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(c.on ? .isSelected : [])
            }
        }
        .animation(.smooth(duration: 0.2), value: list)
    }

    private func buttons(_ list: [Block.Chip]) -> some View {
        HStack(spacing: 10) {
            ForEach(Array(list.enumerated()), id: \.offset) { _, c in
                Button { page.tap(c.id) } label: {
                    Text(c.text).font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 50).contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(Color(c.tint)).interactive(), in: .capsule)
                .rim(Capsule())
            }
        }
        .padding(.top, 4)
    }
}

/// Everything typed goes into the page's own hidden field, as the composer's does.
private struct Field: View {
    let page: Page
    let b: Block
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(b.sub, text: $text, axis: b.line == true ? .horizontal : .vertical)
            .lineLimit(b.line == true ? 1...1 : 3...6)
            .submitLabel(b.line == true ? .done : .return)
            .tint(Color.clay)
            .focused($focused)
            .padding(14)
            .card()
            .accessibilityIdentifier("drawer.field")
            .onChange(of: text) {
                if let m = b.max, m > 0, text.count > m { text = String(text.prefix(m)) } else if let id = b.id { page.write(id, text) }
            }
            .task {
                text = b.text
                // Focus asked for while the sheet is still rising is dropped.
                try? await Task.sleep(for: .seconds(0.35))
                focused = true
            }
    }
}

private struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(Color.white.opacity(configuration.isPressed ? 0.1 : 0))
    }
}

private extension View {
    func card() -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return background(Color.white.opacity(0.07), in: shape).clipShape(shape).rim(shape)
    }
}
