import Foundation

public struct Track: Hashable, Identifiable {
    public var index: Int
    public var name: String
    public var id: Int { index }
    public init(index: Int, name: String) {
        self.index = index
        self.name = name
    }
}

public enum Language: String, Codable, CaseIterable, Identifiable {
    case original, french, english, japanese, spanish, german, italian, korean
    public var id: String { rawValue }

    public var label: String {
        ["original": "Piste d'origine", "french": "Français", "english": "Anglais", "japanese": "Japonais",
         "spanish": "Espagnol", "german": "Allemand", "italian": "Italien", "korean": "Coréen"][rawValue]!
    }

    public var code: String {
        ["original": "", "french": "fr", "english": "en", "japanese": "ja", "spanish": "es",
         "german": "de", "italian": "it", "korean": "ko"][rawValue]!
    }

    var aliases: Set<String> {
        switch self {
        case .original: return []
        case .french: return ["french", "français", "francais", "fr", "fre", "fra", "vf", "vff", "vfq", "vostfr"]
        case .english: return ["english", "anglais", "en", "eng"]
        case .japanese: return ["japanese", "japonais", "ja", "jpn", "jap", "日本語"]
        case .spanish: return ["spanish", "español", "espagnol", "es", "spa"]
        case .german: return ["german", "deutsch", "allemand", "de", "ger", "deu"]
        case .italian: return ["italian", "italiano", "italien", "it", "ita"]
        case .korean: return ["korean", "coréen", "ko", "kor"]
        }
    }

    public func matches(_ name: String) -> Bool {
        let lower = name.lowercased()
        // Nom de fichier du type « film.de ».
        if !code.isEmpty, lower.hasSuffix("." + code) { return true }
        // Ces codes sont aussi des mots courants.
        let words = lower.components(separatedBy: CharacterSet.letters.inverted)
        return !aliases.subtracting(["de", "en", "es", "it"]).isDisjoint(with: words)
    }
}

public enum SubtitleMode: String, Codable, CaseIterable, Identifiable {
    case always, forcedOnly, off
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .always: return "Toujours"
        case .forcedOnly: return "Forcés seulement"
        case .off: return "Aucun"
        }
    }
}

public enum TrackChooser {
    /// `nil` : ne rien changer.
    public static func audio(_ tracks: [Track], language: Language) -> Int? {
        tracks.first { $0.index >= 0 && language.matches($0.name) }?.index
    }

    /// `-1` désactive les sous-titres, `nil` ne change rien.
    public static func subtitle(_ tracks: [Track], language: Language, mode: SubtitleMode) -> Int? {
        if mode == .off { return -1 }
        let matching = tracks.filter { $0.index >= 0 && language.matches($0.name) }
        let forced = matching.filter { $0.name.lowercased().contains("forc") }
        if mode == .forcedOnly { return forced.first?.index ?? -1 }
        return (matching.first { !$0.name.lowercased().contains("forc") } ?? matching.first)?.index
    }
}
