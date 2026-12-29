import SwiftUI

@main
struct CommaplaceApp: App {
    var body: some Scene {
        WindowGroup { RootView().preferredColorScheme(.dark) }
    }
}

extension Color {
    static let base = Color(red: 15 / 255, green: 15 / 255, blue: 14 / 255)
    static let clay = Color(red: 217 / 255, green: 119 / 255, blue: 87 / 255)
}

extension Animation {
    /// The website's `--ease`.
    static func house(_ seconds: Double) -> Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: seconds) }
}

struct RootView: View {
    @StateObject private var page = Page()
    @Environment(\.accessibilityReduceTransparency) private var flat
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.base
            PageView(page: page)
            if page.failed {
                Unreachable(online: page.online, retry: page.load).transition(.opacity)
            } else {
                GlassLayer(page: page)
                // The mark comes toward you as the app opens behind it.
                if !page.painted { Launch(retrying: page.tries > 0).transition(still ? .opacity : .asymmetric(insertion: .opacity, removal: .opacity.combined(with: .scale(scale: 1.12)))) }
            }
        }
        .animation(.house(0.36), value: page.painted)
        .animation(.house(0.36), value: page.failed)
        .ignoresSafeArea(.all)
        .onAppear { page.prefs = .init(flat: flat, contrast: contrast == .increased) }
        .onChange(of: flat) { page.prefs.flat = flat }
        .onChange(of: contrast) { page.prefs.contrast = contrast == .increased }
        .onChange(of: phase) { if phase == .active { page.woke() } }
    }
}

/// Starts as the system launch screen, mark in the same spot, then the mark wakes up. Stays until the page is on the screen.
struct Launch: View {
    let retrying: Bool
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var still

    private var note: String { retrying ? "Slow connection. Trying again." : step > 2 ? "Still opening" : " " }

    var body: some View {
        ZStack {
            Color.base
            Image("Mark").overlay { if !still { WakingEye() } }
            VStack(spacing: 0) {
                Text("Commaplace").font(.title2.bold())
                    .opacity(step > 0 ? 1 : 0).offset(y: step > 0 || still ? 0 : 10)
                Busy().padding(.top, 22).opacity(step > 1 && !still ? 1 : 0)
                Text(note).font(.footnote).foregroundStyle(.secondary).contentTransition(.opacity).padding(.top, 16)
            }
            .frame(height: 120, alignment: .top)
            .offset(y: 132)
        }
        .animation(.house(0.5), value: step)
        .animation(.house(0.5), value: retrying)
        .task {
            // A quick start is gone before the name would show.
            for wait in [0.35, 0.65, 6] {
                try? await Task.sleep(for: .seconds(wait))
                step += 1
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Opening Commaplace")
        .accessibilityIdentifier("launch")
    }
}

/// The mark's closed eye opens, looks both ways and shuts, on the website mark's own timing. Drawn over the picture, in the 554 point box the mark is made in.
private struct WakingEye: View {
    @State private var start = Date()

    private func ease(_ x: Double) -> Double { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }

    var body: some View {
        TimelineView(.animation) { clock in
            Canvas { g, size in
                let t = 2.6 + max(0, clock.date.timeIntervalSince(start)).truncatingRemainder(dividingBy: 4.2)
                let open = ease((t - 3) / 0.4) * ease((5.3 - t) / 0.4), shut = 1 - open
                guard open > 0 else { return }
                let ink = GraphicsContext.Shading.color(Color(red: 26 / 255, green: 25 / 255, blue: 23 / 255))
                g.translateBy(x: size.width / 2, y: size.height / 2)
                g.scaleBy(x: size.width / 554, y: size.width / 554)
                g.fill(Path(roundedRect: CGRect(x: -110, y: -58, width: 136, height: 64), cornerRadius: 30), with: ink)

                // A curved line that shortens and thickens until it is a circle.
                let x = -42 * shut - 21 * open, y = -38 * shut - 46 * open, half = max(0.1, 48 * shut)
                var lid = Path()
                lid.move(to: CGPoint(x: x - half, y: y))
                lid.addQuadCurve(to: CGPoint(x: x + half, y: y), control: CGPoint(x: x, y: y + 48 * shut * shut * shut))
                g.stroke(lid, with: .color(Color(red: 250 / 255, green: 249 / 255, blue: 245 / 255)), style: StrokeStyle(lineWidth: 30 * shut + 146 * open, lineCap: .round))

                let r = 32 * ease(open * 2 - 1), look = 30 * open * sin((t - 3.4) / 1.5 * 2 * .pi)
                g.fill(Path(ellipseIn: CGRect(x: x + look - r, y: y - r, width: 2 * r, height: 2 * r)), with: ink)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct Busy: View {
    @State private var far = false

    var body: some View {
        Capsule().fill(.white.opacity(0.12)).frame(width: 72, height: 4)
            .overlay(alignment: .leading) { Capsule().fill(Color.clay).frame(width: 28, height: 4).offset(x: far ? 44 : 0) }
            .onAppear { withAnimation(.timingCurve(0.42, 0, 0.58, 1, duration: 0.8).repeatForever(autoreverses: true)) { far = true } }
    }
}

/// Laid out like the launch view it follows, with the mark asleep. Reloads by itself when the network is back.
struct Unreachable: View {
    let online: Bool
    let retry: () -> Void

    var body: some View {
        ZStack {
            Color.base
            Image("Mark").accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(online ? "Commaplace is not answering" : "You're offline").font(.title2.bold())
                Text(online ? "Give it a minute, then try again." : "It opens by itself once you're back online.").foregroundStyle(.secondary)
                Button(action: retry) { Text("Try again").font(.headline).foregroundStyle(.black).padding(.horizontal, 28).frame(height: 50).background(Color.clay, in: .rect(cornerRadius: 14)) }
                    .buttonStyle(.plain).padding(.top, 18)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .frame(height: 200, alignment: .top)
            .offset(y: 172)
        }
    }
}
