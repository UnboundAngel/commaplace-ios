import SwiftUI

/// One bar of the page's own buttons, measured by bridge.js in screen points.
struct Bar: Decodable, Identifiable, Equatable {
    struct Item: Decodable, Equatable {
        let act: String, symbol: String, label: String
    }
    let id: Int
    let x, y, w, h: CGFloat
    let items: [Item]
}

/// Real Liquid Glass drawn exactly over the page's buttons. The system adapts it to the user's
/// transparency and contrast settings.
struct GlassLayer: View {
    @ObservedObject var page: Page

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(page.bars) { bar in
                HStack(spacing: 0) {
                    ForEach(Array(bar.items.enumerated()), id: \.offset) { i, item in
                        Button { page.tap(bar.id, i) } label: {
                            Image(systemName: item.symbol)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.label)
                        .accessibilityIdentifier("glass." + item.act)
                    }
                }
                .frame(width: bar.w, height: bar.h)
                .glassEffect(.regular.interactive(), in: .capsule)
                .offset(x: bar.x, y: bar.y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
