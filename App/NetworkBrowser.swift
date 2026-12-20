import Core
import Foundation
import SyncKit
import VLCKitSPM

struct RemoteEntry: Identifiable, Hashable {
    let name: String
    let isDirectory: Bool
    var id: String { name }
}

struct BrowseError: LocalizedError {
    var errorDescription: String? { "Connexion impossible. Vérifiez l’adresse, le dossier, l’utilisateur et le mot de passe." }
}

func vlcCredentials(user: String, password: String) -> [String] {
    guard !user.isEmpty else { return [] }
    return ["smb", "ftp", "sftp"].flatMap { [":\($0)-user=\(user)", ":\($0)-pwd=\(password)"] }
}

/// Liste les dossiers d'un partage au moyen de VLC (SMB, FTP, SFTP).
@MainActor
enum NetworkBrowser {
    static func list(_ source: Source, _ relative: String, password: String) async throws -> [RemoteEntry] {
        guard let url = source.url(for: relative) else { throw BrowseError() }
        let made: VLCMedia? = VLCMedia(url: url)
        guard let media = made else { throw BrowseError() }
        vlcCredentials(user: source.user, password: password).forEach { media.addOption($0) }
        // Par défaut VLC masque les fichiers .srt et .ass dans les listes.
        media.addOption(":ignore-filetypes=nfo")
        media.addOption(":sub-autodetect-file=0")
        _ = media.parse(options: VLCMediaParsingOptions(rawValue: 0x01), timeout: 20000)

        var done = false
        for _ in 0..<250 {
            let status = media.parsedStatus
            if status == .done { done = true; break }
            if status == .failed || status == .timeout { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard done, let list = media.subitems else {
            media.parseStop()
            throw BrowseError()
        }

        var entries: [RemoteEntry] = []
        for i in 0..<Int(list.count) {
            guard let child = list.media(at: numericCast(i)), let childURL = child.url else { continue }
            let name = childURL.lastPathComponent
            if Library.isJunk(name) { continue }
            entries.append(RemoteEntry(name: name, isDirectory: child.mediaType == .directory))
        }
        return entries.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// Le film d'un Blu-ray : le plus gros clip de son dossier STREAM. VLC ne donne pas la durée
    /// d'un fichier en réseau, seule la taille permet de choisir. Retenu pour la fois suivante.
    static func mainClip(_ source: Source, disc: String, password: String) async throws -> String {
        let key = source.id.uuidString + "/" + disc
        var saved = UserDefaults.standard.dictionary(forKey: "discClipsBySize") as? [String: String] ?? [:]
        if let clip = saved[key] { return clip }

        let folder = Library.streamFolder(disc)
        guard source.proto == .smb, let full = source.url(),
              var server = URLComponents(url: full, resolvingAgainstBaseURL: false) else {
            throw SyncError("les disques en dossier demandent un NAS en SMB.")
        }
        server.path = ""
        var parts = source.sharePath(folder).split(separator: "/").map(String.init)
        guard let url = server.url, parts.count > 1 else { throw SyncError("chemin non reconnu : \(folder)") }
        let share = parts.removeFirst()
        let nas = NASFiles(server: url, share: share, user: source.user, password: password)
        let clips = try await nas.files(in: parts.joined(separator: "/")).filter { $0.name.lowercased().hasSuffix(".m2ts") }
        guard let best = Library.mainClip(clips.map { (name: $0.name, weight: Double($0.size)) }) else {
            throw SyncError("aucun fichier .m2ts dans \(folder)")
        }
        let path = folder + "/" + best
        saved[key] = path
        UserDefaults.standard.set(saved, forKey: "discClipsBySize")
        return path
    }

    /// Tous les fichiers vidéo d'une source, sous-dossiers compris.
    static func videos(_ source: Source, password: String, previous: [VideoFile],
                       progress: (Int) -> Void) async throws -> [VideoFile] {
        let known = Dictionary(previous.map { ($0.id, $0.addedAt) }, uniquingKeysWith: { a, _ in a })
        var queue = source.scanRoots
        var files: [VideoFile] = []
        var listed = false
        var failed: [String] = []
        var failuresInARow = 0
        while !queue.isEmpty {
            let folder = queue.removeFirst()
            let entries: [RemoteEntry]
            do {
                entries = try await list(source, folder, password: password)
            } catch {
                // Un sous-dossier illisible ne doit pas annuler toute l'analyse.
                if !listed && queue.isEmpty { throw error }
                failed.append(folder)
                failuresInARow += 1
                // Plusieurs échecs de suite : le NAS ne répond plus.
                if failuresInARow >= 5 { throw error }
                continue
            }
            listed = true
            failuresInARow = 0
            let names = entries.filter { !$0.isDirectory }.map(\.name)
            // Blu-ray en dossier : un seul film, on ne descend pas dans ses milliers de clips.
            // « BDMV », ou « index.bdmv » quand le disque a été copié sans ce dossier.
            let disc = entries.first { Library.isDisc($0.name) && ($0.isDirectory == ($0.name.uppercased() == "BDMV")) }
            if let disc {
                let path = folder.isEmpty ? disc.name : folder + "/" + disc.name
                var file = VideoFile(sourceID: source.id, path: path, subtitles: [], addedAt: Date())
                if let date = known[file.id] { file.addedAt = date }
                files.append(file)
            }
            let inside = ["BDMV", "CERTIFICATE", "STREAM", "PLAYLIST", "CLIPINF", "BACKUP", "AUXDATA", "BDJO", "JAR", "META"]
            for entry in entries where disc == nil || !(entry.isDirectory && inside.contains(entry.name.uppercased())) {
                let path = folder.isEmpty ? entry.name : folder + "/" + entry.name
                if entry.isDirectory {
                    if path.split(separator: "/").count < 8 { queue.append(path) }
                } else if Library.isVideo(entry.name) {
                    var file = VideoFile(sourceID: source.id, path: path,
                                         subtitles: Library.subtitles(for: entry.name, in: names), addedAt: Date())
                    if let date = known[file.id] { file.addedAt = date }
                    files.append(file)
                }
            }
            progress(files.count)
        }
        return Library.merge(scanned: files, previous: previous, failedFolders: failed)
    }
}
