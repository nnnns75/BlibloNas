import Foundation

/// Marque datée (favori ajouté ou retiré).
public struct Mark: Codable, Equatable {
    public var on: Bool
    public var updated: Date
    public init(on: Bool, updated: Date) {
        self.on = on
        self.updated = updated
    }
}

/// Contenu du fichier de synchronisation posé sur le NAS.
/// Les vidéos y sont désignées par leur chemin dans le NAS, identique sur tous les appareils.
public struct SyncData: Codable, Equatable {
    public var watch: [String: WatchEntry]
    public var favorites: [String: Mark]
    /// Liste des profils, dans le fichier du profil principal seulement.
    public var profiles: [String: Profile]?

    /// Chemins masqués, communs à tous les profils (fichier du profil principal).
    public var hidden: [String: Mark]?

    public init(watch: [String: WatchEntry] = [:], favorites: [String: Mark] = [:], profiles: [String: Profile]? = nil,
                hidden: [String: Mark]? = nil) {
        self.hidden = hidden
        self.watch = watch
        self.favorites = favorites
        self.profiles = profiles
    }

    /// Pour chaque élément, le changement le plus récent l'emporte.
    public func merged(with other: SyncData) -> SyncData {
        let people = (profiles ?? [:]).merging(other.profiles ?? [:]) { $1.updated > $0.updated ? $1 : $0 }
        let masked = (hidden ?? [:]).merging(other.hidden ?? [:]) { $1.updated > $0.updated ? $1 : $0 }
        return SyncData(watch: watch.merging(other.watch) { $1.updated > $0.updated ? $1 : $0 },
                 favorites: favorites.merging(other.favorites) { $1.updated > $0.updated ? $1 : $0 },
                        profiles: people.isEmpty ? nil : people,
                        hidden: masked.isEmpty ? nil : masked)
    }
}

extension Source {
    /// Chemin complet sur le serveur, partage compris.
    public func sharePath(_ relative: String = "") -> String {
        (url(for: relative)?.path ?? "").split(separator: "/").joined(separator: "/")
    }

    /// Partage qui reçoit le fichier de synchronisation : le même sur chaque appareil réglé pareil.
    public var syncShare: String? {
        sharePath(scanRoots.first ?? "").split(separator: "/").first.map(String.init)
    }
}

extension WatchStore {
    private func localPrefix(_ source: Source) -> String { source.id.uuidString + "/" }

    public func exported(for source: Source) -> [String: WatchEntry] {
        let prefix = localPrefix(source)
        var result: [String: WatchEntry] = [:]
        for (id, entry) in entries where id.hasPrefix(prefix) {
            result[source.sharePath(String(id.dropFirst(prefix.count)))] = entry
        }
        return result
    }

    public mutating func absorb(_ remote: [String: WatchEntry], for source: Source) {
        let base = source.sharePath()
        var incoming: [String: WatchEntry] = [:]
        for (path, entry) in remote {
            if base.isEmpty {
                incoming[localPrefix(source) + path] = entry
            } else if path.hasPrefix(base + "/") {
                incoming[localPrefix(source) + path.dropFirst(base.count + 1)] = entry
            }
        }
        merge(incoming)
    }
}
