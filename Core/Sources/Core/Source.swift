import Foundation

/// Un dossier du NAS ajouté par l'utilisateur. Le mot de passe n'en fait pas partie (trousseau).
public struct Source: Codable, Identifiable, Hashable {
    public enum Proto: String, Codable, CaseIterable, Identifiable {
        case smb, ftp, sftp
        public var id: String { rawValue }
        public var label: String { self == .smb ? "SMB (Samba)" : rawValue.uppercased() }
    }

    /// Ce qu'un dossier contient. « auto » devine d'après les noms de fichiers.
    public enum Category: String, Codable, CaseIterable, Identifiable {
        case movies, series, anime, auto
        public var id: String { rawValue }
        /// « auto » ne reste que pour les réglages d’avant les dossiers typés.
        public static let choices: [Category] = [.movies, .series, .anime]
        public var label: String {
            switch self {
            case .movies: return "Films"
            case .series: return "Séries"
            case .anime: return "Mangas"
            case .auto: return "Ancien réglage (à retirer puis rajouter)"
            }
        }
    }

    /// Dossier à analyser, relatif à `path`.
    public struct Folder: Codable, Hashable, Identifiable {
        public var path: String
        public var category: Category
        public var id: String { path }
        public init(path: String, category: Category) {
            self.path = path
            self.category = category
        }
    }

    public var id: UUID
    public var name: String
    /// Vide ou absent : tout `path` est analysé.
    public var folders: [Folder]?
    public var proto: Proto
    public var host: String
    public var port: Int?
    public var path: String
    public var user: String
    public var isAnime: Bool

    public init(id: UUID = UUID(), name: String, proto: Proto, host: String, path: String,
                port: Int? = nil, user: String = "", isAnime: Bool = false) {
        self.id = id
        self.name = name
        self.proto = proto
        self.host = host
        self.path = path
        self.port = port
        self.user = user
        self.isAnime = isAnime
    }

    private static func trimmed(_ path: String) -> String {
        path.split(separator: "/").joined(separator: "/")
    }

    /// Dossiers d'où part l'analyse, sans ceux déjà contenus dans un autre.
    public var scanRoots: [String] {
        let paths = (folders ?? []).map { Self.trimmed($0.path) }
        if paths.isEmpty { return [""] }
        var roots: [String] = []
        for path in paths.sorted(by: { $0.count < $1.count })
        where !roots.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) {
            roots.append(path)
        }
        return roots.sorted()
    }

    /// Le dossier le plus précis l'emporte.
    public func category(of file: String) -> Category {
        let matches = (folders ?? []).filter {
            let folder = Self.trimmed($0.path)
            return folder.isEmpty || file.hasPrefix(folder + "/")
        }
        if let best = matches.max(by: { Self.trimmed($0.path).count < Self.trimmed($1.path).count }) {
            return best.category
        }
        return isAnime ? .anime : .auto
    }

    /// Adresse d'un élément, relatif au dossier de la source.
    public func url(for relative: String = "") -> URL? {
        var address = self.host.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = address.range(of: "://") { address = String(address[range.upperBound...]) }
        // Une adresse collée peut contenir un partage (« nas/Films ») ou un port (« nas:445 »).
        var pieces = address.replacingOccurrences(of: "\\", with: "/").split(separator: "/").map(String.init)
        guard !pieces.isEmpty else { return nil }
        var host = pieces.removeFirst()
        // « utilisateur@nas » : le nom se saisit dans son propre champ.
        if let at = host.lastIndex(of: "@") { host = String(host[host.index(after: at)...]) }
        var port = self.port
        let halves = host.split(separator: ":")
        if halves.count == 2, let number = Int(halves[1]) {
            host = String(halves[0])
            port = port ?? number
        }
        let parts = (pieces + [path, relative]).joined(separator: "/").replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/").map(String.init)
        let encoded = parts.compactMap { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) }
        var components = URLComponents()
        components.scheme = proto.rawValue
        components.host = host
        components.port = port
        components.percentEncodedPath = "/" + encoded.joined(separator: "/")
        return components.url
    }
}
