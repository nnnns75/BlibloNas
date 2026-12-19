import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private func url(_ base: String, _ query: [String: String]) -> URL {
    var c = URLComponents(string: base)!
    c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
    return c.url!
}

public enum TMDB {
    private static let api = "https://api.themoviedb.org/3/"

    /// Accepte la clé courte (v3) comme le jeton d'accès (v4).
    private static func request(_ path: String, _ query: [String: String], key: String) -> URLRequest {
        var query = query.merging(["language": "fr-FR"]) { a, _ in a }
        let token = key.hasPrefix("eyJ")
        if !token { query["api_key"] = key }
        var r = URLRequest(url: url(api + path, query))
        if token { r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        return r
    }

    public static func search(_ title: String, movie: Bool, year: Int?, key: String) -> URLRequest {
        var q = ["query": title]
        if let year { q[movie ? "year" : "first_air_date_year"] = String(year) }
        return request(movie ? "search/movie" : "search/tv", q, key: key)
    }

    public static func details(id: Int, movie: Bool, key: String) -> URLRequest {
        request("\(movie ? "movie" : "tv")/\(id)", ["append_to_response": "credits"], key: key)
    }

    public static func season(_ id: Int, _ number: Int, key: String) -> URLRequest {
        request("tv/\(id)/season/\(number)", [:], key: key)
    }

    private struct Results: Decodable {
        struct Result: Decodable {
            var id: Int
            var title, name, original_title, original_name, overview, poster_path, backdrop_path, release_date, first_air_date: String?
        }
        var results: [Result]
    }

    private static func image(_ path: String?, _ size: String) -> URL? {
        path.flatMap { URL(string: "https://image.tmdb.org/t/p/\(size)\($0)") }
    }

    private static func metadata(_ r: Results.Result) -> Metadata {
        let date = r.release_date ?? r.first_air_date ?? ""
        return Metadata(title: r.title ?? r.name ?? "", overview: r.overview ?? "",
                        poster: image(r.poster_path, "w500"), backdrop: image(r.backdrop_path, "w1280"),
                        year: Int(date.prefix(4)), tmdbID: r.id)
    }

    public static func candidates(_ data: Data) throws -> [Metadata] {
        try JSONDecoder().decode(Results.self, from: data).results.map(metadata)
    }

    public static func best(_ data: Data, title: String, year: Int?) throws -> Metadata? {
        let results = try JSONDecoder().decode(Results.self, from: data).results
        let wanted = Library.normalize(title)
        func score(_ r: Results.Result) -> Int {
            let names = [r.title, r.name, r.original_title, r.original_name].compactMap { $0 }.map(Library.normalize)
            let y = Int((r.release_date ?? r.first_air_date ?? "").prefix(4))
            return (names.contains(wanted) ? 2 : 0) + (year != nil && y == year ? 1 : 0)
        }
        // À score égal, le classement de TMDB (popularité) départage.
        return results.enumerated().max { (score($0.element), -$0.offset) < (score($1.element), -$1.offset) }
            .map { metadata($0.element) }
    }

    public struct Details {
        public var genres: [String]
        public var cast: [String]
        public var seasons: [SeasonInfo]
        public var collection: String?
        public var japaneseAnimation: Bool
    }

    public static func details(_ data: Data) throws -> Details {
        struct Show: Decodable {
            struct G: Decodable { var id: Int?; var name: String }
            struct Col: Decodable { var name: String }
            var original_language: String?
            var belongs_to_collection: Col?
            struct C: Decodable { var cast: [P] }
            struct P: Decodable { var name: String; var character: String? }
            struct S: Decodable { var season_number, episode_count: Int }
            var genres: [G]?
            var credits: C?
            var seasons: [S]?
        }
        let show = try JSONDecoder().decode(Show.self, from: data)
        return Details(
            genres: (show.genres ?? []).map(\.name),
            cast: (show.credits?.cast ?? []).prefix(10).map { p in
                p.character.map { $0.isEmpty ? p.name : "\(p.name) (\($0))" } ?? p.name
            },
            seasons: (show.seasons ?? []).map { SeasonInfo(number: $0.season_number, episodes: $0.episode_count) },
            collection: show.belongs_to_collection?.name,
            japaneseAnimation: show.original_language == "ja" && (show.genres ?? []).contains { $0.id == 16 })
    }

    public static func episodeTitles(_ data: Data) throws -> [Int: String] {
        struct Season: Decodable {
            struct E: Decodable { var episode_number: Int; var name: String }
            var episodes: [E]
        }
        let list = try JSONDecoder().decode(Season.self, from: data).episodes
        return Dictionary(list.map { ($0.episode_number, $0.name) }, uniquingKeysWith: { a, _ in a })
    }
}

public enum AniList {
    public static func search(_ title: String) -> URLRequest {
        let query = "query($s:String){Page(perPage:5){media(search:$s,type:ANIME){title{romaji english}coverImage{extraLarge}bannerImage description(asHtml:false)startDate{year}}}}"
        var r = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["query": query, "variables": ["s": title]])
        return r
    }

    public static func best(_ data: Data) throws -> Metadata? { try candidates(data).first }

    public static func candidates(_ data: Data) throws -> [Metadata] {
        struct Response: Decodable {
            struct D: Decodable { var Page: P }
            struct P: Decodable { var media: [M] }
            struct M: Decodable {
                struct T: Decodable { var romaji, english: String? }
                struct C: Decodable { var extraLarge: String? }
                struct Y: Decodable { var year: Int? }
                var title: T
                var coverImage: C?
                var bannerImage, description: String?
                var startDate: Y?
            }
            var data: D
        }
        return try JSONDecoder().decode(Response.self, from: data).data.Page.media.map { m in
            let overview = (m.description ?? "")
                .replacingOccurrences(of: "<br>", with: "\n")
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            return Metadata(title: m.title.english ?? m.title.romaji ?? "", overview: overview,
                            poster: m.coverImage?.extraLarge.flatMap(URL.init(string:)),
                            backdrop: m.bannerImage.flatMap(URL.init(string:)), year: m.startDate?.year, tmdbID: nil)
        }
    }
}

public struct SubtitleResult: Identifiable, Hashable {
    public var fileID: Int
    public var release: String
    public var downloads: Int
    public var id: Int { fileID }
}

public enum OpenSubtitles {
    private static let api = "https://api.opensubtitles.com/api/v1/"

    private static func request(_ url: URL, key: String) -> URLRequest {
        var r = URLRequest(url: url)
        r.setValue(key, forHTTPHeaderField: "Api-Key")
        r.setValue("BlibloNas v1.0", forHTTPHeaderField: "User-Agent")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        return r
    }

    public static func search(_ title: String, season: Int?, episode: Int?, language: String, key: String) -> URLRequest {
        // Le service demande des paramètres triés et en minuscules.
        var q = ["query": title.lowercased(), "languages": language]
        if let season { q["season_number"] = String(season) }
        if let episode { q["episode_number"] = String(episode) }
        return request(url(api + "subtitles", q), key: key)
    }

    public static func download(_ fileID: Int, key: String) -> URLRequest {
        var r = request(URL(string: api + "download")!, key: key)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["file_id": fileID])
        return r
    }

    public static func results(_ data: Data) throws -> [SubtitleResult] {
        struct Response: Decodable {
            struct Item: Decodable {
                struct A: Decodable {
                    struct F: Decodable { var file_id: Int }
                    var release: String?
                    var download_count: Int?
                    var files: [F]
                }
                var attributes: A
            }
            var data: [Item]
        }
        return try JSONDecoder().decode(Response.self, from: data).data.compactMap { item in
            item.attributes.files.first.map {
                SubtitleResult(fileID: $0.file_id, release: item.attributes.release ?? "Sous-titres",
                               downloads: item.attributes.download_count ?? 0)
            }
        }
    }

    public static func link(_ data: Data) throws -> URL {
        struct Response: Decodable { var link: URL }
        return try JSONDecoder().decode(Response.self, from: data).link
    }
}
