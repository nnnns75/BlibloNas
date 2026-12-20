import Foundation

public struct ParsedName: Equatable {
    public var title: String
    public var year: Int?
    public var season: Int?
    public var episode: Int?
    public var isAnime: Bool
}

/// Devine titre, année, saison et épisode à partir d'un chemin relatif.
public enum FilenameParser {
    private static let noise = "2160p|1080p|720p|576p|480p|4k|uhd|bluray|blu-ray|bd-?(?:25|50|66|100)|bdrip|brrip|webrip|web-dl|webdl|web|hdtv|dvdrip|hdrip|remux|x264|x265|h264|h265|hevc|avc|10bit|hdr|dv|aac|ac3|eac3|dts|truehd|atmos|multi|multisub|french|truefrench|vostfr|vff|vfq|vf2|vf|proper|repack|extended|remastered"

    public static func parse(_ path: String, category: Source.Category = .auto) -> ParsedName {
        let animeFolder = category == .anime
        var parts = path.split(separator: "/").map(String.init)
        var name = parts.popLast() ?? path
        // Un Blu-ray en dossier porte le nom du dossier qui le contient, pas « BDMV ».
        if Library.isDisc(path) {
            name = parts.popLast() ?? name
            // « …/BDMV/index.bdmv » : remonter encore d'un cran.
            if name.uppercased() == "BDMV" { name = parts.popLast() ?? name }
            if name.range(of: #"^(disc|disque|cd|bd) ?\d+$"#, options: [.regularExpression, .caseInsensitive]) != nil {
                name = parts.popLast() ?? name
            }
        } else if let dot = name.lastIndex(of: "."), name.distance(from: dot, to: name.endIndex) <= 5 {
            name = String(name[..<dot])
        }
        let fansub = name.hasPrefix("[")
        let year = firstGroups(#"[\(\[]((?:19|20)\d\d)[\)\]]"#, name).flatMap { Int($0[0]) }
        // Les blocs entre crochets ou parenthèses (groupe, qualité, somme de contrôle) sont retirés.
        var text = name.replacingOccurrences(of: #"\[[^\]]*\]|\([^\)]*\)"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"[._\s]+"#, with: " ", options: .regularExpression)

        var season: Int?
        var episode: Int?
        var cut: String.Index?
        func take(_ pattern: String, _ apply: ([String]) -> Void) {
            guard category != .movies, episode == nil, let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let whole = Range(match.range, in: text) else { return }
            apply((1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
            cut = whole.lowerBound
        }
        take(#"\bS(\d{1,2}) ?E(\d{1,4})"#) { season = Int($0[0]); episode = Int($0[1]) }
        take(#"\b(\d{1,2})x(\d{2,3})\b"#) { season = Int($0[0]); episode = Int($0[1]) }
        take(#"\bS(\d{1,2}) *- *(\d{1,4})\b"#) { season = Int($0[0]); episode = Int($0[1]) }
        take(#"\b(?:episode|épisode|ep) ?(\d{1,4})\b"#) { episode = Int($0[0]) }
        take(#" - (\d{1,4})(?:v\d)?\b"#) { episode = Int($0[0]) }

        let folderSeason = parts.last.flatMap { firstGroups(#"^(?:saison|season|s) ?0*(\d{1,2})$"#, $0) }.flatMap { Int($0[0]) }
        if folderSeason != nil || animeFolder || category == .series {
            // Dans un dossier de saison ou d'animés, un numéro nu désigne l'épisode.
            take(#"^ *(\d{1,4})\b"#) { episode = Int($0[0]) }
            if animeFolder || category == .series { take(#" (\d{1,4}) *$"#) { episode = Int($0[0]) } }
        }
        if episode != nil, season == nil { season = folderSeason }

        var title = cut.map { String(text[..<$0]) } ?? text
        var movieYear = year
        if let range = title.range(of: #"(?i)(?<=\S )(\#(noise))\b.*$"#, options: .regularExpression) {
            title.removeSubrange(range)
        }
        if movieYear == nil, let range = title.range(of: #"(?<=\S )(19|20)\d\d\b *$"#, options: .regularExpression) {
            movieYear = Int(title[range].trimmingCharacters(in: .whitespaces))
            title.removeSubrange(range)
        }
        title = clean(title)

        if episode != nil {
            var folders = parts
            if folderSeason != nil { folders.removeLast() }
            // Le dossier de la série fait foi quand le nom du fichier ne donne pas de titre.
            if let folder = folders.last, title.isEmpty || folderSeason != nil {
                title = clean(folder.replacingOccurrences(of: "[._]+", with: " ", options: .regularExpression))
            }
        }
        if title.isEmpty { title = name }
        return ParsedName(title: title, year: movieYear, season: season, episode: episode,
                          isAnime: animeFolder || fansub)
    }

    private static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " -–"))
    }

    private static func firstGroups(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
}
