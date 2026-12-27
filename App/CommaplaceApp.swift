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

struct RootView: View {
    @StateObject private var page = Page()
    @Environment(\.accessibilityReduceTransparency) private var flat
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.base
            PageView(page: page)
            if page.failed { Unreachable(retry: page.load) } else { GlassLayer(page: page) }
            if !page.painted && !page.failed { Launch().transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.25), value: page.painted)
        .ignoresSafeArea(.all)
        .onAppear { page.prefs = .init(flat: flat, contrast: contrast == .increased) }
        .onChange(of: flat) { page.prefs.flat = flat }
        .onChange(of: contrast) { page.prefs.contrast = contrast == .increased }
    }
}

/// Matches the system launch screen, and stays until the page is on the screen.
struct Launch: View {
    @State private var slow = false

    var body: some View {
        ZStack {
            Color.base
            Image("Mark")
            if slow { ProgressView().offset(y: 92).transition(.opacity) }
        }
        .task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { slow = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Opening Commaplace")
        .accessibilityIdentifier("launch")
    }
}

struct Unreachable: View {
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("Can't reach Commaplace").font(.headline)
            Text("Check your connection, then try again.").foregroundStyle(.secondary)
            Button("Try again", action: retry).buttonStyle(.glass)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.base)
    }
}
