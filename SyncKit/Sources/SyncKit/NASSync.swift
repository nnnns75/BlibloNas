import AMSMB2
import Core
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct SyncError: LocalizedError {
    public let errorDescription: String?
    public init(_ message: String) { errorDescription = message }
}

/// Lit, fusionne et réécrit le fichier de synchronisation à la racine d'un partage SMB.
public struct NASSync {
    /// Un fichier par profil ; celui du profil principal porte aussi la liste des profils.
    public var file: String

    public static func fileName(suffix: String = "") -> String {
        ".bliblonas-sync\(suffix.isEmpty ? "" : "-" + suffix).json"
    }

    public var server: URL
    public var share: String
    public var user: String
    public var password: String

    public init(server: URL, share: String, user: String, password: String, file: String = NASSync.fileName()) {
        self.server = server
        self.share = share
        self.user = user
        self.password = password
        self.file = file
    }

    /// Rend la fusion de `local` et de ce que contient le NAS, et l'y enregistre.
    public func sync(_ local: SyncData) async throws -> SyncData {
        try await connected { client in
            var remote = SyncData()
            let exists = try await self.exists(client)
            if exists {
                let data = try await self.read(client)
                guard let decoded = try? JSONDecoder().decode(SyncData.self, from: data) else {
                    // Mieux vaut s'arrêter que d'écraser la progression des autres appareils.
                    throw SyncError("Fichier de synchronisation illisible sur le NAS (\(self.file)).")
                }
                remote = decoded
            }
            let merged = remote.merged(with: local)
            if !exists || merged != remote {
                try await self.write(try JSONEncoder().encode(merged), client)
            }
            return merged
        }
    }

    private func connected<T>(_ work: (SMB2Manager) async throws -> T) async throws -> T {
        let credential = user.isEmpty ? nil : URLCredential(user: user, password: password, persistence: .forSession)
        guard let client = SMB2Manager(url: server, credential: credential) else {
            throw SyncError("Adresse du NAS non reconnue.")
        }
        client.timeout = 15
        try await client.connectShare(name: share)
        do {
            let result = try await work(client)
            try? await client.disconnectShare()
            return result
        } catch {
            try? await client.disconnectShare()
            throw error
        }
    }

    private func exists(_ client: SMB2Manager) async throws -> Bool {
        try await client.contentsOfDirectory(atPath: "")
            .contains { $0[.nameKey] as? String == file }
    }

    private func read(_ client: SMB2Manager) async throws -> Data {
        let data: Data = try await client.contents(atPath: file, range: Range<UInt64>?.none, progress: nil)
        return data
    }

    /// Écrit à côté puis renomme : un appareil coupé en route ne laisse pas un fichier tronqué.
    private func write(_ data: Data, _ client: SMB2Manager) async throws {
        let temporary = file + "." + UUID().uuidString
        try await client.write(data: data, toPath: temporary, progress: nil)
        if try await exists(client) { try await client.removeFile(atPath: file) }
        try await client.moveItem(atPath: temporary, toPath: file)
    }

    // Pour les tests.
    func erase() async throws {
        try await connected { client in
            if try await self.exists(client) { try await client.removeFile(atPath: file) }
        }
    }

    func writeRaw(_ data: Data) async throws {
        try await connected { try await self.write(data, $0) }
    }

    func readRaw() async throws -> Data {
        try await connected { try await self.read($0) }
    }
}
