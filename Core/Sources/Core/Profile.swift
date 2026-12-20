import Foundation

/// Une personne qui regarde : surnom, avatar, et sa propre progression.
public struct Profile: Codable, Equatable, Identifiable {
    public static let maximum = 4
    /// Profil principal, le même sur tous les appareils. Il reprend les données d'avant les profils.
    public static let mainID = "principal"

    public var id: String
    public var name: String
    public var avatar: Int
    public var created: Date
    public var updated: Date
    public var deleted: Bool

    public init(id: String, name: String, avatar: Int, created: Date, updated: Date, deleted: Bool = false) {
        self.id = id
        self.name = name
        self.avatar = avatar
        self.created = created
        self.updated = updated
        self.deleted = deleted
    }

    public static var main: Profile {
        Profile(id: mainID, name: "Moi", avatar: 0, created: .distantPast, updated: .distantPast)
    }

    /// Profils à afficher : le principal d'abord, puis par ancienneté.
    public static func visible(_ all: [String: Profile]) -> [Profile] {
        let others = all.values.filter { $0.id != mainID && !$0.deleted }
            .sorted { ($0.created, $0.id) < ($1.created, $1.id) }
        return Array(([all[mainID] ?? main] + others).prefix(maximum))
    }

    /// Nom de la donnée enregistrée pour un profil.
    public static func key(_ name: String, for profile: String) -> String {
        profile == mainID ? name : name + "." + profile
    }
}
