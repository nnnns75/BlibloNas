import SwiftUI

@main
struct BlibloNasApp: App {
    @StateObject private var model = AppModel()
    #if os(iOS)
    @StateObject private var downloads = Downloads()
    #endif

    init() {
        // Les affiches restent sur l'appareil entre deux lancements.
        URLCache.shared = URLCache(memoryCapacity: 64_000_000, diskCapacity: 500_000_000)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                #if os(iOS)
                .environmentObject(downloads)
                .onAppear { downloads.attach(model) }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    downloads.resume()
                }
                #endif
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = 0

    private var askResume: Binding<Bool> {
        Binding(get: { model.resumeChoice != nil }, set: { if !$0 { model.resumeChoice = nil } })
    }

    var body: some View {
        screens
        .onChange(of: model.playing == nil) { closed in
            if closed { model.scheduleSync(after: 1) }
        }
        .fullScreenCover(item: $model.playing) { request in
            PlayerView(request: request).environmentObject(model)
        }
        .confirmationDialog("Cette vidéo est déjà commencée", isPresented: askResume, titleVisibility: .visible,
                            presenting: model.resumeChoice) { request in
            Button("Reprendre à \(clock(model.watch.resumePosition(request.entry.id)))") { model.playing = request }
            Button("Reprendre depuis le début") {
                var restart = request
                restart.fromStart = true
                model.playing = restart
            }
            Button("Annuler", role: .cancel) {}
        }
        .task {
            model.scheduleSync(after: 0)
            await model.start()
        }
        .onChange(of: scenePhase) { phase in
            // Reçoit les changements au retour, envoie les siens au départ.
            if phase != .inactive { model.scheduleSync(after: 0.5) }
            if phase == .active && model.lastScanFailed && model.items.isEmpty { Task { await model.scan() } }
        }
    }
    private var tabs: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView() }
                .tabItem { Label("Accueil", systemImage: "house") }
                .tag(0)
            NavigationStack { LibraryView() }
                .tabItem { Label("Bibliothèque", systemImage: "square.grid.2x2") }
                .tag(1)
            NavigationStack { SourcesView() }
                .tabItem { Label("Dossiers", systemImage: "folder") }
                .tag(2)
            NavigationStack { SearchView() }
                .tabItem { Label("Recherche", systemImage: "magnifyingglass") }
                .tag(3)
            NavigationStack { SettingsView() }
                .tabItem { Label("Réglages", systemImage: "gearshape") }
                .tag(4)
        }
    }

    @ViewBuilder private var main: some View {
        if model.choosingProfile { ProfilePicker() } else { tabs }
    }

    @ViewBuilder private var screens: some View {
        #if DEBUG
        // Captures d'écran du README (simulateur) : « -demoScreen fiche ». Absent des .ipa.
        switch UserDefaults.standard.string(forKey: "demoScreen") {
        case "fiche": NavigationStack { DetailView(itemID: "movie:aurore") }
        case "dossiers": tabs.onAppear { tab = 2; model.choosingProfile = false }
        case "bibliotheque": tabs.onAppear { tab = 1; model.choosingProfile = false }
        case "accueil": tabs.onAppear { model.choosingProfile = false }
        default: main
        }
        #else
        main
        #endif
    }
}
