import Core
import SwiftUI
import SyncKit

struct PlaybackPrefs: Codable, Equatable {
    var audio = Language.french
    var subtitles = Language.french
    var mode = SubtitleMode.forcedOnly
    var animeAudio = Language.japanese
    var animeSubtitles = Language.french
    var animeMode = SubtitleMode.always
    var subtitleSize = 16
    var subtitleColor = 16_777_215
    var subtitleBackground = false
    var autoNext = true
    var skipBack = 15
    var skipForward = 30
}

/// Choix fait pendant la lecture, repris pour le reste de la série.
struct TrackMemory: Codable {
    var audio: String?
    var subtitle: String?
}

struct PlayRequest: Identifiable {
    let id = UUID()
    let item: MediaItem?
    let entry: Entry
    var fromStart = false
}

@MainActor
final class AppModel: ObservableObject {
    @Published var sources: [Source] = [] { didSet { save(sources, "sources") } }
    @Published private(set) var items: [MediaItem] = []
    @Published var watch = WatchStore() {
        didSet {
            save(watch, mine("watch"))
            // Pendant la lecture, la synchronisation suit son propre rythme.
            if watch != oldValue, playing == nil, !loadingProfile { scheduleSync() }
        }
    }
    @Published var favorites: Set<String> = [] {
        didSet {
            save(favorites, mine("favorites"))
            guard !applyingSync, !loadingProfile else { return }
            for id in favorites.symmetricDifference(oldValue) { favoriteDates[id] = Date() }
            scheduleSync()
        }
    }
    private var favoriteDates: [String: Date] = [:] { didSet { save(favoriteDates, mine("favoriteDates")) } }
    @Published var syncEnabled = true {
        didSet {
            save(syncEnabled, "syncEnabled")
            scheduleSync()
        }
    }
    @Published private(set) var syncStatus = ""
    private var applyingSync = false
    private var loadingProfile = false
    @Published private(set) var profiles: [String: Profile] = [:] { didSet { save(profiles, "profiles") } }
    @Published private(set) var profileID = Profile.mainID {
        didSet { UserDefaults.standard.set(profileID, forKey: "profileID") }
    }
    /// L'écran « Qui regarde ? » est affiché.
    @Published var choosingProfile = true
    private var syncing = false
    private var syncAgain = false
    private var syncTask: Task<Void, Never>?
    @Published var prefs = PlaybackPrefs() { didSet { save(prefs, mine("prefs")) } }
    @Published private(set) var scanning = false
    @Published var status = ""
    @Published var playing: PlayRequest?
    /// Vidéo entamée en attente du choix « reprendre » ou « depuis le début ».
    @Published var resumeChoice: PlayRequest?
    @Published var tmdbKey = "" { didSet { Keychain.set("tmdb", tmdbKey) } }
    @Published var subtitlesKey = "" { didSet { Keychain.set("opensubtitles", subtitlesKey) } }

    /// Clés fournies à la compilation (vides si les secrets n'existent pas).
    private static func builtIn(_ name: String) -> String {
        let key = Bundle.main.object(forInfoDictionaryKey: name) as? String ?? ""
        return key.hasPrefix("$") ? "" : key
    }
    /// Une clé saisie dans les réglages l'emporte.
    var effectiveTMDBKey: String { tmdbKey.isEmpty ? Self.builtIn("TMDBKey") : tmdbKey }
    var effectiveSubtitlesKey: String { subtitlesKey.isEmpty ? Self.builtIn("OpenSubtitlesKey") : subtitlesKey }

    /// Fichiers et dossiers à ne pas afficher, désignés par leur chemin sur le NAS.
    @Published private(set) var hidden: [String: Mark] = [:] { didSet { save(hidden, "hidden") } }

    var memory: [String: TrackMemory] = [:] { didSet { save(memory, mine("memory")) } }
    private var manual: [String: Metadata] = [:] { didSet { save(manual, "manual") } }
    private var files: [VideoFile] = []
    private var started = false
    private var rescanNeeded = false
    private(set) var lastScanFailed = false

    private struct Cache: Codable {
        var files: [VideoFile]
        var items: [MediaItem]
    }

    private var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("library.json")
    }

    init() {
        sources = load("sources") ?? []
        hidden = load("hidden") ?? [:]
        profiles = load("profiles") ?? [:]
        let last = UserDefaults.standard.string(forKey: "profileID") ?? Profile.mainID
        profileID = Profile.visible(profiles).contains { $0.id == last } ? last : Profile.mainID
        loadProfile()
        syncEnabled = load("syncEnabled") ?? true
        manual = load("manual") ?? [:]
        tmdbKey = Keychain.get("tmdb")
        subtitlesKey = Keychain.get("opensubtitles")
        if let data = try? Data(contentsOf: cacheURL), let cache = try? JSONDecoder().decode(Cache.self, from: data) {
            files = cache.files
            items = cache.items
        }
    }

    // MARK: Éléments masqués

    var hiddenPaths: Set<String> { Set(hidden.filter(\.value.on).keys) }

    func isHidden(_ source: Source, _ path: String) -> Bool {
        Library.isHidden(source.sharePath(path), by: hiddenPaths)
    }

    func hide(_ source: Source, _ path: String) {
        setHidden([source.sharePath(path)], true)
    }

    func hide(_ entries: [Entry]) {
        setHidden(entries.compactMap { e in source(e.file.sourceID)?.sharePath(e.file.path) }, true)
    }

    func unhide(_ path: String) {
        setHidden([path], false)
        // Les affiches des titres revenus sont à reprendre.
        Task { await scan() }
    }

    private func setHidden(_ paths: [String], _ on: Bool) {
        for path in paths where !path.isEmpty { hidden[path] = Mark(on: on, updated: Date()) }
        rebuild()
        scheduleSync()
    }

    // MARK: Profils

    var visibleProfiles: [Profile] { Profile.visible(profiles) }
    var profile: Profile { visibleProfiles.first { $0.id == profileID } ?? .main }

    private func mine(_ name: String) -> String { Profile.key(name, for: profileID) }

    private func loadProfile() {
        loadingProfile = true
        defer { loadingProfile = false }
        watch = load(mine("watch")) ?? WatchStore()
        favoriteDates = load(mine("favoriteDates")) ?? [:]
        favorites = load(mine("favorites")) ?? []
        prefs = load(mine("prefs")) ?? PlaybackPrefs()
        memory = load(mine("memory")) ?? [:]
    }

    func choose(profile id: String) {
        if id != profileID {
            profileID = id
            loadProfile()
        }
        choosingProfile = false
        scheduleSync(after: 0)
    }

    func save(profile: Profile) {
        var changed = profile
        changed.name = changed.name.trimmingCharacters(in: .whitespaces)
        changed.updated = Date()
        profiles[changed.id] = changed
        scheduleSync()
    }

    func delete(profile id: String) {
        guard id != Profile.mainID, var gone = profiles[id] else { return }
        gone.deleted = true
        gone.updated = Date()
        profiles[id] = gone
        forget(id)
        scheduleSync()
    }

    private func forget(_ id: String) {
        for name in ["watch", "favorites", "favoriteDates", "prefs", "memory"] {
            UserDefaults.standard.removeObject(forKey: Profile.key(name, for: id))
        }
        if profileID == id {
            profileID = Profile.mainID
            loadProfile()
            choosingProfile = true
        }
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func saveCache() {
        try? JSONEncoder().encode(Cache(files: files, items: items)).write(to: cacheURL, options: .atomic)
    }

    func password(_ source: Source) -> String { Keychain.get(source.id.uuidString) }
    func source(_ id: UUID) -> Source? { sources.first { $0.id == id } }

    /// Au lancement : tvOS peut avoir vidé le cache, on reconstruit alors la bibliothèque.
    func start() async {
        guard !started else { return }
        started = true
        if files.isEmpty, !sources.isEmpty { await scan() }
    }

    func scan() async {
        guard !scanning else {
            rescanNeeded = true
            return
        }
        scanning = true
        defer { scanning = false }
        repeat {
            rescanNeeded = false
            await scanOnce()
        } while rescanNeeded
    }

    private func scanOnce() async {
        var all: [VideoFile] = []
        var errors: [String] = []
        for source in sources {
            let previous = files.filter { $0.sourceID == source.id }
            do {
                all += try await NetworkBrowser.videos(source, password: password(source), previous: previous) {
                    status = "\(source.name) : \($0) vidéos"
                }
            } catch {
                // NAS éteint : on garde ce qu'on connaissait.
                all += previous
                errors.append(source.name)
            }
        }
        let existing = Set(sources.map(\.id))
        files = all.filter { existing.contains($0.sourceID) }
        lastScanFailed = !errors.isEmpty
        rebuild()
        await enrichAll()
        status = errors.isEmpty ? "" : "Injoignable : " + errors.joined(separator: ", ")
    }

    private func rebuild() {
        let masked = hiddenPaths
        let shown = files.filter { file in
            guard let source = source(file.sourceID) else { return true }
            return !Library.isHidden(source.sharePath(file.path), by: masked)
        }
        var built = Library.build(shown, sources: sources, previous: items)
        for i in built.indices {
            if let chosen = manual[built[i].id] {
                built[i].metadata = chosen
                built[i].classify()
            }
        }
        items = built
        saveCache()
    }

    private func enrichAll() async {
        let ids = items.map(\.id)
        for (n, id) in ids.enumerated() {
            guard let item = items.first(where: { $0.id == id }) else { continue }
            status = "Affiches et informations : \(n + 1)/\(ids.count)"
            let enriched = await MetadataService.enrich(item, key: effectiveTMDBKey)
            // Un choix manuel fait entre-temps l'emporte.
            if manual[id] == nil, enriched != item, let i = items.firstIndex(where: { $0.id == id }) { items[i] = enriched }
            if n % 20 == 19 { saveCache() }
        }
        saveCache()
    }

    func refreshMetadata() async {
        guard !scanning else { return }
        for i in items.indices where manual[items[i].id] == nil {
            items[i].metadata = nil
            items[i].episodeTitles = [:]
        }
        scanning = true
        await enrichAll()
        scanning = false
        status = ""
        if rescanNeeded { await scan() }
    }

    func choose(_ metadata: Metadata, for id: String) async {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].metadata = metadata
        items[i].episodeTitles = [:]
        items[i].seasons = nil
        let enriched = await MetadataService.details(items[i], key: effectiveTMDBKey)
        guard let j = items.firstIndex(where: { $0.id == id }) else { return }
        items[j] = enriched
        manual[id] = enriched.metadata
        saveCache()
    }

    func addOrUpdate(_ source: Source, password: String) {
        Keychain.set(source.id.uuidString, password)
        if let i = sources.firstIndex(where: { $0.id == source.id }) {
            let base = sources[i].path.split(separator: "/").joined(separator: "/")
            if !base.isEmpty, source.path.isEmpty {
                watch.move(from: source.id.uuidString + "/", to: source.id.uuidString + "/" + base + "/")
                for j in files.indices where files[j].sourceID == source.id {
                    files[j].path = base + "/" + files[j].path
                }
                rebuild()
            }
            sources[i] = source
        } else {
            sources.append(source)
        }
        Task { await scan() }
    }

    func remove(_ source: Source) {
        Keychain.set(source.id.uuidString, "")
        sources.removeAll { $0.id == source.id }
        files.removeAll { $0.sourceID == source.id }
        rebuild()
    }

    // MARK: Synchronisation entre appareils

    /// Regroupe les changements rapprochés en un seul envoi.
    func scheduleSync(after seconds: Double = 2) {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if !Task.isCancelled { await self?.syncNow() }
        }
    }

    func syncNow() async {
        guard !syncing else {
            syncAgain = true
            return
        }
        syncing = true
        defer { syncing = false }
        repeat {
            syncAgain = false
            await syncOnce()
        } while syncAgain
    }

    private func syncOnce() async {
        guard syncEnabled else { return }
        let smb = sources.filter { $0.proto == .smb && $0.syncShare != nil }
        guard !smb.isEmpty else {
            syncStatus = sources.isEmpty ? "" : "La synchronisation demande un NAS en SMB et un dossier choisi."
            return
        }
        var errors: [String] = []
        let active = profileID
        for source in smb {
            guard let share = source.syncShare, let full = source.url(),
                  var server = URLComponents(url: full, resolvingAgainstBaseURL: false) else { continue }
            server.path = ""
            guard let url = server.url else { continue }
            var nas = NASSync(server: url, share: share, user: source.user, password: password(source))
            do {
                // La liste des profils d'abord : un profil créé ailleurs apparaît ici.
                var shared = active == Profile.mainID ? local(for: source) : SyncData()
                shared.profiles = profiles
                shared.hidden = hidden
                let answer = try await nas.sync(shared)
                apply(profiles: answer.profiles ?? [:])
                apply(hidden: answer.hidden ?? [:])
                guard active == profileID else { return }
                if active == Profile.mainID {
                    apply(answer, from: source)
                } else {
                    nas.file = NASSync.fileName(suffix: active)
                    let merged = try await nas.sync(local(for: source))
                    guard active == profileID else { return }
                    apply(merged, from: source)
                }
            } catch {
                errors.append("\(source.name) : \(error.localizedDescription)")
            }
        }
        syncStatus = errors.isEmpty
            ? "Synchronisé à \(Date().formatted(date: .omitted, time: .shortened))"
            : errors.joined(separator: "\n")
    }

    private func local(for source: Source) -> SyncData {
        let marks = favorites.union(favoriteDates.keys).map { id in
            (id, Mark(on: favorites.contains(id), updated: favoriteDates[id] ?? .distantPast))
        }
        return SyncData(watch: watch.exported(for: source), favorites: Dictionary(uniqueKeysWithValues: marks))
    }

    private func apply(profiles remote: [String: Profile]) {
        let merged = profiles.merging(remote) { $1.updated > $0.updated ? $1 : $0 }
        guard merged != profiles else { return }
        let removed = merged.values.filter { $0.deleted && profiles[$0.id]?.deleted == false }.map(\.id)
        profiles = merged
        removed.forEach(forget)
    }

    private func apply(hidden remote: [String: Mark]) {
        let merged = hidden.merging(remote) { $1.updated > $0.updated ? $1 : $0 }
        guard merged != hidden else { return }
        hidden = merged
        rebuild()
    }

    private func apply(_ data: SyncData, from source: Source) {
        // Fusion avec l'état actuel : rien de ce qui a changé pendant l'échange n'est perdu.
        var updated = watch
        updated.absorb(data.watch, for: source)
        if updated != watch { watch = updated }

        var chosen = favorites
        var dates = favoriteDates
        for (id, mark) in data.favorites where mark.updated > (dates[id] ?? .distantPast) || dates[id] == nil {
            if mark.on { chosen.insert(id) } else { chosen.remove(id) }
            dates[id] = mark.updated
        }
        applyingSync = true
        if chosen != favorites { favorites = chosen }
        applyingSync = false
        if dates != favoriteDates { favoriteDates = dates }
    }

    /// Films qui n'appartiennent pas à une saga affichée.
    var standaloneMovies: [MediaItem] {
        let grouped = Set(Library.sagas(items).flatMap { $0.movies.map(\.id) })
        return items.filter { $0.kind == .movie && !grouped.contains($0.id) }
    }

    func item(forFile id: String) -> MediaItem? {
        items.first { $0.entries.contains { $0.id == id } }
    }

    func play(_ item: MediaItem?, _ entry: Entry) {
        let request = PlayRequest(item: item, entry: entry)
        if watch.resumePosition(entry.id) > 0 {
            resumeChoice = request
        } else {
            playing = request
        }
    }

    /// Films et épisodes commencés, et épisode suivant des séries en cours.
    var continueWatching: [(item: MediaItem, entry: Entry)] {
        items.compactMap { item -> (MediaItem, Entry, Date)? in
            let touched = item.entries.compactMap { e in watch.updated(e.id).map { (e, $0) } }
            guard let last = touched.max(by: { $0.1 < $1.1 }) else { return nil }
            if watch.resumePosition(last.0.id) > 0 { return (item, last.0, last.1) }
            guard watch.isWatched(last.0.id), let next = item.entry(after: last.0.id),
                  !watch.isWatched(next.id) else { return nil }
            return (item, next, last.1)
        }
        .sorted { $0.2 > $1.2 }
        .map { ($0.0, $0.1) }
    }
}
