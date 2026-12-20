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

    /// Cherche le film dans BDMV/STREAM. En SMB, le plus gros fichier, connu en une requête ;
    /// sinon le plus long, en ouvrant les clips un à un. Le résultat est gardé pour la fois suivante.
    static func mainClip(_ source: Source, disc: String, password: String,
                         progress: (String) -> Void) async -> String? {
        let key = source.id.uuidString + "/" + disc
        var saved = UserDefaults.standard.dictionary(forKey: "discClipsBySize") as? [String: String] ?? [:]
        if let clip = saved[key] { return clip }
        if source.proto == .smb, let name = await largestClip(source, disc: disc, password: password) {
            let path = disc + "/STREAM/" + name
            saved[key] = path
            UserDefaults.standard.set(saved, forKey: "discClipsBySize")
            return path
        }

        guard let top = try? await list(source, disc, password: password),
              let stream = top.first(where: { $0.isDirectory && $0.name.uppercased() == "STREAM" }) else { return nil }
        let folder = disc + "/" + stream.name
        guard let entries = try? await list(source, folder, password: password) else { return nil }
        let names = entries.filter { !$0.isDirectory && $0.name.lowercased().hasSuffix(".m2ts") }.map(\.name)
        var clips: [(name: String, weight: Double)] = []
        for (n, name) in names.enumerated() {
            if Task.isCancelled { return nil }
            progress("Recherche du film principal : \(n + 1)/\(names.count)")
            guard names.count > 1 else {
                clips.append((name, 1))
                break
            }
            clips.append((name, await duration(source, folder + "/" + name, password: password)))
        }
        guard let best = Library.mainClip(clips) else { return nil }
        let path = folder + "/" + best
        saved[key] = path
        UserDefaults.standard.set(saved, forKey: "discClipsBySize")
        return path
    }

    private static func largestClip(_ source: Source, disc: String, password: String) async -> String? {
        guard let full = source.url(), var server = URLComponents(url: full, resolvingAgainstBaseURL: false) else { return nil }
        server.path = ""
        var parts = source.sharePath(disc + "/STREAM").split(separator: "/").map(String.init)
        guard let url = server.url, parts.count > 1 else { return nil }
        let share = parts.removeFirst()
        let nas = NASFiles(server: url, share: share, user: source.user, password: password)
        guard let files = try? await nas.files(in: parts.joined(separator: "/")) else { return nil }
        let clips = files.filter { $0.name.lowercased().hasSuffix(".m2ts") }
        return Library.mainClip(clips.map { (name: $0.name, weight: Double($0.size)) })
    }

    private static func duration(_ source: Source, _ path: String, password: String) async -> Double {
        guard let url = source.url(for: path) else { return 0 }
        let made: VLCMedia? = VLCMedia(url: url)
        guard let media = made else { return 0 }
        vlcCredentials(user: source.user, password: password).forEach { media.addOption($0) }
        _ = media.parse(options: VLCMediaParsingOptions(rawValue: 0x01), timeout: 8000)
        for _ in 0..<90 {
            let status = media.parsedStatus
            if status == .done || status == .failed || status == .timeout { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        let length = Double(media.length.intValue) / 1000
        media.parseStop()
        return length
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
            let disc = entries.first { $0.isDirectory && Library.isDisc($0.name) }
            if let disc {
                let path = folder.isEmpty ? disc.name : folder + "/" + disc.name
                var file = VideoFile(sourceID: source.id, path: path, subtitles: [], addedAt: Date())
                if let date = known[file.id] { file.addedAt = date }
                files.append(file)
            }
            for entry in entries where disc == nil || !(entry.isDirectory && ["BDMV", "CERTIFICATE"].contains(entry.name.uppercased())) {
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
