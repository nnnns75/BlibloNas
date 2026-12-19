import Foundation

/// Un dossier du NAS ajouté par l'utilisateur. Le mot de passe n'en fait pas partie (trousseau).
public struct Source: Codable, Identifiable, Hashable {
    public enum Proto: String, Codable, CaseIterable, Identifiable {
        case smb, ftp, sftp
        public var id: String { rawValue }
        public var label: String { self == .smb ? "SMB (Samba)" : rawValue.uppercased() }
    }

    public var id: UUID
    public var name: String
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

    /// Adresse d'un élément, relatif au dossier de la source.
    public func url(for relative: String = "") -> URL? {
        var address = self.host.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = address.range(of: "://") { address = String(address[range.upperBound...]) }
        // Une adresse collée peut contenir un partage (« nas/Films ») ou un port (« nas:445 »).
        var pieces = address.replacingOccurrences(of: "\\", with: "/").split(separator: "/").map(String.init)
        guard !pieces.isEmpty else { return nil }
        var host = pieces.removeFirst()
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
