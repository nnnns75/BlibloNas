import Foundation

public struct VideoFile: Codable, Hashable, Identifiable {
    public var sourceID: UUID
    /// Chemin relatif au dossier de la source.
    public var path: String
    /// Noms des fichiers de sous-titres voisins.
    public var subtitles: [String]
    public var addedAt: Date
    public var id: String { sourceID.uuidString + "/" + path }
    public var name: String { String(path.split(separator: "/").last ?? "") }

    public init(sourceID: UUID, path: String, subtitles: [String], addedAt: Date) {
        self.sourceID = sourceID
        self.path = path
        self.subtitles = subtitles
        self.addedAt = addedAt
    }
}

public struct Entry: Codable, Hashable, Identifiable {
    public var file: VideoFile
    public var season: Int?
    public var episode: Int?
    public var id: String { file.id }

    public init(file: VideoFile, season: Int?, episode: Int?) {
        self.file = file
        self.season = season
        self.episode = episode
    }
}

public struct Metadata: Codable, Hashable {
    public var title: String
    public var overview: String
    public var poster: URL?
    public var backdrop: URL?
    public var year: Int?
    public var tmdbID: Int?
    public var genres: [String]?
    public var cast: [String]?
    /// Nom de la saga TMDB à laquelle appartient un film.
    public var collection: String?
    public var japaneseAnimation: Bool?

    public init(title: String, overview: String, poster: URL?, backdrop: URL?, year: Int?, tmdbID: Int?) {
        self.title = title
        self.overview = overview
        self.poster = poster
        self.backdrop = backdrop
        self.year = year
        self.tmdbID = tmdbID
    }
}

public enum MediaKind: String, Codable, CaseIterable { case movie, series, anime }

public struct MediaItem: Codable, Hashable, Identifiable {
    public var id: String
    public var kind: MediaKind
    public var title: String
    public var year: Int?
    public var entries: [Entry]
    public var metadata: Metadata?
    /// Clé « saison-épisode ».
    public var episodeTitles: [String: String] = [:]
    /// Découpage en saisons donné par TMDB, pour la numérotation continue des animés.
    public var seasons: [SeasonInfo]?

    public func numbering(_ entry: Entry) -> (season: Int, episode: Int) {
        let episode = entry.episode ?? 0
        if let season = entry.season { return (season, episode) }
        if let seasons, let found = Library.locate(absolute: episode, in: seasons) { return found }
        return (1, episode)
    }

    public var displayTitle: String { metadata?.title ?? title }
    public var displayYear: Int? { metadata?.year ?? year }
    /// Type imposé par le dossier où se trouvent les fichiers.
    public var fixedKind: Bool?
    public mutating func classify() {
        if fixedKind != true, metadata?.japaneseAnimation == true { kind = .anime }
    }

    public var addedAt: Date { entries.map(\.file.addedAt).max() ?? .distantPast }
    public var isEpisodic: Bool { entries.contains { $0.episode != nil } }

    public func entry(after id: String) -> Entry? {
        guard isEpisodic, let i = entries.firstIndex(where: { $0.id == id }), i + 1 < entries.count else { return nil }
        // Une autre copie du même épisode n'est pas l'épisode suivant.
        let current = numbering(entries[i])
        return entries[(i + 1)...].first { numbering($0) != current }
    }

    /// Premier élément non vu, pour le bouton de lecture.
    public func upNext(_ watch: WatchStore) -> Entry? {
        entries.first { !watch.isWatched($0.id) } ?? entries.first
    }
}

public struct SeasonInfo: Codable, Hashable {
    public var number: Int
    public var episodes: Int
    public init(number: Int, episodes: Int) {
        self.number = number
        self.episodes = episodes
    }
}

public struct Saga: Identifiable {
    public var name: String
    public var movies: [MediaItem]
    public var id: String { name }
}

public enum Library {
    static let videoExtensions: Set<String> = ["mkv", "mp4", "m4v", "avi", "mov", "ts", "m2ts", "wmv", "mpg", "mpeg", "flv", "webm", "ogm", "iso"]
    static let subtitleExtensions: Set<String> = ["srt", "ass", "ssa", "vtt", "sub"]

    public static func isVideo(_ name: String) -> Bool {
        videoExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// Dossiers techniques (corbeille et vignettes QNAP, fichiers cachés).
    public static func isJunk(_ name: String) -> Bool {
        name.hasPrefix(".") || name.hasPrefix("@")
    }

    public static func subtitles(for video: String, in names: [String]) -> [String] {
        let stem = (video as NSString).deletingPathExtension + "."
        return names.filter { $0.hasPrefix(stem) && subtitleExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
    }

    /// Fichier masqué, lui-même ou par l'un des dossiers qui le contiennent.
    public static func isHidden(_ path: String, by hidden: Set<String>) -> Bool {
        hidden.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    /// Blu-ray en dossier : le « fichier » désigne le dossier BDMV, ou « index.bdmv » quand le
    /// disque a été copié sans ce dossier.
    public static func isDisc(_ path: String) -> Bool {
        let last = path.split(separator: "/").last?.uppercased()
        return last == "BDMV" || last == "INDEX.BDMV"
    }

    /// Dossier des clips d'un disque.
    public static func streamFolder(_ disc: String) -> String {
        var parts = disc.split(separator: "/").map(String.init)
        if parts.last?.uppercased() == "INDEX.BDMV" { parts.removeLast() }
        return (parts + ["STREAM"]).joined(separator: "/")
    }

    /// Le film principal d'un disque est le plus gros clip (ou le plus long, faute de taille).
    public static func mainClip(_ clips: [(name: String, weight: Double)]) -> String? {
        clips.filter { $0.weight > 0 }.max { $0.weight < $1.weight }?.name
    }

    public static func normalize(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    public static func build(_ files: [VideoFile], sources: [Source], previous: [MediaItem]) -> [MediaItem] {
        let old = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let bySource = Dictionary(sources.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var items: [String: MediaItem] = [:]
        for file in files {
            let category = bySource[file.sourceID]?.category(of: file.path) ?? .auto
            let p = FilenameParser.parse(file.path, category: category)
            let kind: MediaKind
            switch category {
            case .movies: kind = .movie
            case .series: kind = .series
            case .anime: kind = .anime
            case .auto: kind = p.isAnime ? .anime : (p.episode != nil ? .series : .movie)
            }
            var key = "\(kind.rawValue):\(normalize(p.title))"
            if p.episode == nil { key += ":\(p.year ?? 0)" }
            var item = items[key] ?? MediaItem(id: key, kind: kind, title: p.title, year: p.year, entries: [],
                                               metadata: old[key]?.metadata,
                                               episodeTitles: old[key]?.episodeTitles ?? [:], seasons: old[key]?.seasons)
            if category != .auto { item.fixedKind = true }
            item.entries.append(Entry(file: file, season: p.season, episode: p.episode))
            items[key] = item
        }
        return items.values.map { item in
            var item = item
            item.entries.sort {
                ($0.season ?? 1, $0.episode ?? 0, $0.file.path) < ($1.season ?? 1, $1.episode ?? 0, $1.file.path)
            }
            item.classify()
            return item
        }.sorted { normalize($0.title) < normalize($1.title) }
    }

    /// Ajoute aux fichiers trouvés ceux des dossiers devenus illisibles pendant l'analyse.
    public static func merge(scanned: [VideoFile], previous: [VideoFile], failedFolders: [String]) -> [VideoFile] {
        let found = Set(scanned.map(\.id))
        return scanned + previous.filter { file in
            !found.contains(file.id) && failedFolders.contains { file.path.hasPrefix($0 + "/") }
        }
    }

    /// Films qui se suivent : au moins deux titres d'une même collection, dans l'ordre de sortie.
    public static func sagas(_ items: [MediaItem]) -> [Saga] {
        let movies = items.filter { $0.kind == .movie && $0.metadata?.collection != nil }
        return Dictionary(grouping: movies) { $0.metadata?.collection ?? "" }
            .filter { $0.value.count > 1 }
            .map { Saga(name: $0.key, movies: $0.value.sorted { ($0.displayYear ?? 0) < ($1.displayYear ?? 0) }) }
            .sorted { normalize($0.name) < normalize($1.name) }
    }

    /// Convertit une numérotation continue (épisode 27) en saison et épisode.
    public static func locate(absolute: Int, in seasons: [SeasonInfo]) -> (season: Int, episode: Int)? {
        var left = absolute
        for s in seasons.filter({ $0.number > 0 }).sorted(by: { $0.number < $1.number }) {
            if left <= s.episodes { return (s.number, left) }
            left -= s.episodes
        }
        return nil
    }
}
