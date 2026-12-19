import Foundation

/// Emplacement d'un fichier sur un partage SMB. `path` = « partage/dossier/fichier ».
public struct SMBLocation {
    private let host: String
    private let path: String

    public init(host: String, path: String) {
        self.host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        self.path = path.replacingOccurrences(of: "\\", with: "/")
    }

    public var url: URL? {
        let parts = path.split(separator: "/").map(String.init)
        guard !host.isEmpty, !parts.isEmpty else { return nil }
        let encoded = parts.compactMap { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) }
        var components = URLComponents()
        components.scheme = "smb"
        components.host = host
        components.percentEncodedPath = "/" + encoded.joined(separator: "/")
        return components.url
    }
}
