import SwiftUI

@main
struct CommaplaceApp: App {
    var body: some Scene {
        WindowGroup { RootView().preferredColorScheme(.dark) }
    }
}

extension Color {
    static let base = Color(red: 15 / 255, green: 15 / 255, blue: 14 / 255)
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
        }
        .ignoresSafeArea(.all)
        .onAppear { page.prefs = .init(flat: flat, contrast: contrast == .increased) }
        .onChange(of: flat) { page.prefs.flat = flat }
        .onChange(of: contrast) { page.prefs.contrast = contrast == .increased }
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
