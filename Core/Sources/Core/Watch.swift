import Foundation

public struct WatchEntry: Codable, Hashable {
    public var position: Double
    public var duration: Double
    public var watched: Bool
    public var updated: Date
}

public struct WatchStore: Codable {
    public private(set) var entries: [String: WatchEntry] = [:]
    public init() {}

    public mutating func record(_ id: String, position: Double, duration: Double, at date: Date = Date()) {
        // Durée inconnue ou tout début : on ne touche à rien.
        guard duration > 0, position >= 30 else { return }
        if position / duration >= 0.92 {
            entries[id] = WatchEntry(position: 0, duration: duration, watched: true, updated: date)
        } else {
            entries[id] = WatchEntry(position: position, duration: duration,
                                     watched: entries[id]?.watched ?? false, updated: date)
        }
    }

    public mutating func setWatched(_ id: String, _ watched: Bool, at date: Date = Date()) {
        entries[id] = watched ? WatchEntry(position: 0, duration: 0, watched: true, updated: date) : nil
    }

    public mutating func setWatched(_ ids: [String], _ watched: Bool, at date: Date = Date()) {
        var copy = self
        ids.forEach { copy.setWatched($0, watched, at: date) }
        self = copy
    }

    /// Oublie la position sans toucher à la marque « vu ».
    public mutating func restart(_ id: String) {
        entries[id]?.position = 0
    }

    /// Les chemins ont changé de base : la progression suit les fichiers.
    public mutating func move(from old: String, to new: String) {
        for (id, entry) in entries where id.hasPrefix(old) && !id.hasPrefix(new) {
            entries[id] = nil
            entries[new + id.dropFirst(old.count)] = entry
        }
    }

    public func resumePosition(_ id: String) -> Double { entries[id]?.position ?? 0 }
    public func isWatched(_ id: String) -> Bool { entries[id]?.watched ?? false }
    public func progress(_ id: String) -> Double {
        guard let e = entries[id], e.duration > 0 else { return 0 }
        return e.position / e.duration
    }
    public func updated(_ id: String) -> Date? { entries[id]?.updated }
}
