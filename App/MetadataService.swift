import Core
import Foundation

/// Affiches et résumés : TMDB, puis AniList pour les animés.
enum MetadataService {
    static func data(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return data
    }

    static func enrich(_ item: MediaItem, key: String) async -> MediaItem {
        var item = item
        if item.metadata == nil {
            let movie = !item.isEpisodic
            if !key.isEmpty, let raw = try? await data(TMDB.search(item.title, movie: movie, year: item.year, key: key)) {
                item.metadata = try? TMDB.best(raw, title: item.title, year: item.year)
            }
            if item.metadata == nil, item.kind == .anime, let raw = try? await data(AniList.search(item.title)) {
                item.metadata = try? AniList.best(raw)
            }
        }
        return await details(item, key: key)
    }

    /// Genres, distribution, saisons et titres d'épisodes.
    static func details(_ item: MediaItem, key: String) async -> MediaItem {
        var item = item
        guard !key.isEmpty, let id = item.metadata?.tmdbID else { return item }
        if item.metadata?.genres == nil,
           let raw = try? await data(TMDB.details(id: id, movie: !item.isEpisodic, key: key)),
           let details = try? TMDB.details(raw) {
            item.metadata?.genres = details.genres
            item.metadata?.cast = details.cast
            item.metadata?.collection = details.collection
            item.metadata?.japaneseAnimation = details.japaneseAnimation
            item.classify()
            if !details.seasons.isEmpty { item.seasons = details.seasons }
        }
        guard item.isEpisodic else { return item }
        for season in Set(item.entries.map { item.numbering($0).season }) {
            if item.episodeTitles.keys.contains(where: { $0.hasPrefix("\(season)-") }) { continue }
            if let raw = try? await data(TMDB.season(id, season, key: key)),
               let titles = try? TMDB.episodeTitles(raw) {
                for (number, title) in titles { item.episodeTitles["\(season)-\(number)"] = title }
            }
        }
        return item
    }

    static func candidates(_ title: String, item: MediaItem, key: String) async -> [Metadata] {
        var found: [Metadata] = []
        if !key.isEmpty, let raw = try? await data(TMDB.search(title, movie: !item.isEpisodic, year: nil, key: key)) {
            found += (try? TMDB.candidates(raw)) ?? []
        }
        if item.kind == .anime, let raw = try? await data(AniList.search(title)) {
            found += (try? AniList.candidates(raw)) ?? []
        }
        return found
    }
}
