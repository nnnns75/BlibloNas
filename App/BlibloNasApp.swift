import SwiftUI

@main
struct BlibloNasApp: App {
    @StateObject private var model = AppModel()

    init() {
        // Les affiches restent sur l'appareil entre deux lancements.
        URLCache.shared = URLCache(memoryCapacity: 64_000_000, diskCapacity: 500_000_000)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView {
            NavigationStack { HomeView() }
                .tabItem { Label("Accueil", systemImage: "house") }
            NavigationStack { LibraryView() }
                .tabItem { Label("Bibliothèque", systemImage: "square.grid.2x2") }
            NavigationStack { SourcesView() }
                .tabItem { Label("Dossiers", systemImage: "folder") }
            NavigationStack { SearchView() }
                .tabItem { Label("Recherche", systemImage: "magnifyingglass") }
            NavigationStack { SettingsView() }
                .tabItem { Label("Réglages", systemImage: "gearshape") }
        }
        .fullScreenCover(item: $model.playing) { request in
            PlayerView(request: request).environmentObject(model)
        }
        .task { await model.start() }
    }
}
