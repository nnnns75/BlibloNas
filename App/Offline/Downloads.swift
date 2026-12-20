#if os(iOS)
import Core
import SwiftUI
import SyncKit

/// Vidéo gardée (ou en cours de copie) sur l'iPhone ou l'iPad.
struct Download: Codable, Identifiable {
    enum State: String, Codable { case waiting, running, paused, failed, done }

    var entry: Entry
    var item: MediaItem
    var state = State.waiting
    var received: Int64 = 0
    var total: Int64 = 0
    var message = ""
    /// Noms dans le dossier du téléchargement.
    var video = ""
    var subtitles: [String] = []
    var folder = UUID().uuidString
    var id: String { entry.id }
    var fraction: Double { total > 0 ? Double(received) / Double(total) : 0 }
}

/// Copie les vidéos du NAS (SMB) pour les voir sans réseau. Une à la fois.
@MainActor
final class Downloads: ObservableObject {
    @Published private(set) var list: [Download] = []
    private weak var model: AppModel?
    private var task: Task<Void, Never>?
    private var current: String?
    private let stop = StopFlag()

    nonisolated private static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Offline", isDirectory: true)
    }

    nonisolated private static var index: URL { root.appendingPathComponent("index.json") }

    nonisolated private static func load() -> [Download] {
        guard let data = try? Data(contentsOf: index) else { return [] }
        return (try? JSONDecoder().decode([Download].self, from: data)) ?? []
    }

    /// Vidéo et sous-titres locaux d'une entrée entièrement téléchargée.
    nonisolated static func local(_ id: String) -> (video: URL, subtitles: [URL])? {
        guard let record = load().first(where: { $0.id == id && $0.state == .done }) else { return nil }
        let folder = root.appendingPathComponent(record.folder)
        let video = folder.appendingPathComponent(record.video)
        guard FileManager.default.fileExists(atPath: video.path) else { return nil }
        return (video, record.subtitles.map { folder.appendingPathComponent($0) })
    }

    init() {
        list = Self.load()
        // Un téléchargement coupé par la fermeture de l'application repart.
        for i in list.indices where list[i].state == .running { list[i].state = .waiting }
    }

    func attach(_ model: AppModel) {
        self.model = model
        next()
    }

    func record(_ id: String) -> Download? { list.first { $0.id == id } }

    func canDownload(_ entry: Entry) -> Bool { model?.source(entry.file.sourceID)?.proto == .smb }

    func add(_ item: MediaItem, _ entry: Entry) {
        if let i = list.firstIndex(where: { $0.id == entry.id }) {
            guard list[i].state != .done else { return }
            list[i].state = .waiting
        } else {
            list.append(Download(entry: entry, item: item))
        }
        save()
        next()
    }

    func pause(_ id: String) {
        update(id) { $0.state = .paused }
        if current == id { stop.set() }
    }

    func remove(_ id: String) {
        if current == id { stop.set() }
        if let record = record(id) {
            try? FileManager.default.removeItem(at: Self.root.appendingPathComponent(record.folder))
        }
        list.removeAll { $0.id == id }
        save()
    }

    /// Au retour dans l'application : ceux que la mise en veille a coupés reprennent.
    func resume() {
        for i in list.indices where list[i].state == .failed { list[i].state = .waiting }
        next()
    }

    private func update(_ id: String, _ change: (inout Download) -> Void) {
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        change(&list[i])
        save()
    }

    private func save() {
        try? FileManager.default.createDirectory(at: Self.root, withIntermediateDirectories: true)
        var folder = Self.root
        var values = URLResourceValues()
        // Des films entiers n'ont rien à faire dans la sauvegarde iCloud.
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        try? JSONEncoder().encode(list).write(to: Self.index, options: .atomic)
    }

    private func next() {
        guard task == nil, model != nil, let record = list.first(where: { $0.state == .waiting }) else {
            UIApplication.shared.isIdleTimerDisabled = false
            return
        }
        current = record.id
        stop.reset()
        // L'écran reste allumé : iOS coupe la copie dès que l'application est endormie.
        UIApplication.shared.isIdleTimerDisabled = true
        update(record.id) { $0.state = .running; $0.message = "" }
        task = Task {
            do {
                try await copy(record)
                update(record.id) { $0.state = .done }
            } catch {
                update(record.id) {
                    // Mis en pause par l'utilisateur : on ne touche pas à l'état.
                    guard $0.state == .running else { return }
                    $0.state = .failed
                    $0.message = error is CancellationError ? "Interrompu." : error.localizedDescription
                }
            }
            task = nil
            current = nil
            next()
        }
    }

    private func copy(_ record: Download) async throws {
        guard let model, let source = model.source(record.entry.file.sourceID), source.proto == .smb,
              let full = source.url(), var server = URLComponents(url: full, resolvingAgainstBaseURL: false)
        else { throw SyncError("Le téléchargement demande un NAS en SMB.") }
        server.path = ""
        var parts = source.sharePath(record.entry.file.path).split(separator: "/").map(String.init)
        guard let url = server.url, parts.count > 1 else { throw SyncError("Chemin non reconnu.") }
        let share = parts.removeFirst()
        let nas = NASFiles(server: url, share: share, user: source.user, password: model.password(source))

        // Blu-ray en dossier : on copie le plus gros clip, c'est le film.
        if Library.isDisc(record.entry.file.path) {
            parts = source.sharePath(Library.streamFolder(record.entry.file.path)).split(separator: "/").map(String.init)
            parts.removeFirst()
            let clips = try await nas.files(in: parts.joined(separator: "/"))
                .filter { $0.name.lowercased().hasSuffix(".m2ts") }
            guard let main = clips.max(by: { $0.size < $1.size }) else { throw SyncError("Film introuvable sur le disque.") }
            parts.append(main.name)
        }
        let path = parts.joined(separator: "/")
        let name = parts.removeLast()
        let folder = Self.root.appendingPathComponent(record.folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let size = try await nas.files(in: parts.joined(separator: "/")).first { $0.name == name }?.size ?? 0
        let free = try folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage ?? Int64.max
        if size - record.received > free {
            throw SyncError("Pas assez de place sur l’appareil (\(size.formatted(.byteCount(style: .file))) nécessaires).")
        }

        var subtitles: [String] = []
        for subtitle in record.entry.file.subtitles where !Library.isDisc(record.entry.file.path) {
            let file = folder.appendingPathComponent(subtitle)
            try? await nas.download((parts + [subtitle]).joined(separator: "/"), to: file) { _, _ in true }
            if FileManager.default.fileExists(atPath: file.path) { subtitles.append(subtitle) }
        }
        update(record.id) { $0.video = name; $0.subtitles = subtitles; $0.total = size }

        // L'affiche aussi, pour l'écran hors ligne.
        if let poster = record.item.metadata?.poster, !poster.isFileURL,
           let data = try? await MetadataService.data(URLRequest(url: poster)) {
            let file = folder.appendingPathComponent("poster.jpg")
            try? data.write(to: file)
        }

        let stop = self.stop
        let id = record.id
        let step = Step()
        try await nas.download(path, to: folder.appendingPathComponent(name)) { received, total in
            // Une mise à jour de l'écran par tranche de 4 Mo suffit.
            if step.passed(received) {
                Task { @MainActor [weak self] in self?.update(id) { $0.received = received; $0.total = total } }
            }
            return !stop.isSet
        }
        update(id) { $0.received = $0.total }
    }

    /// Affiche enregistrée avec la vidéo.
    func poster(_ record: Download) -> URL? {
        let file = Self.root.appendingPathComponent(record.folder).appendingPathComponent("poster.jpg")
        return FileManager.default.fileExists(atPath: file.path) ? file : record.item.metadata?.poster
    }
}

private final class StopFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func set() { lock.lock(); value = true; lock.unlock() }
    func reset() { lock.lock(); value = false; lock.unlock() }
}

private final class Step: @unchecked Sendable {
    private var last: Int64 = 0
    func passed(_ received: Int64) -> Bool {
        guard received - last >= 4_000_000 else { return false }
        last = received
        return true
    }
}
#endif
