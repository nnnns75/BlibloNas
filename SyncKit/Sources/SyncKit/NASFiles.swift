import AMSMB2
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Lecture de fichiers d'un partage SMB, pour les garder sur l'appareil.
public struct NASFiles {
    public var server: URL
    public var share: String
    public var user: String
    public var password: String

    public init(server: URL, share: String, user: String, password: String) {
        self.server = server
        self.share = share
        self.user = user
        self.password = password
    }

    /// Fichier en cours d'écriture, repris au prochain essai.
    public static func partial(_ file: URL) -> URL {
        file.appendingPathExtension("part")
    }

    public func files(in folder: String) async throws -> [(name: String, size: Int64)] {
        try await connected { client in
            try await client.contentsOfDirectory(atPath: folder).compactMap {
                guard let name = $0[.nameKey] as? String else { return nil }
                return (name, Self.size($0))
            }
        }
    }

    /// `progress(reçu, total)` rend `false` pour arrêter : la partie déjà reçue est gardée.
    public func download(_ path: String, to file: URL,
                         progress: @escaping @Sendable (Int64, Int64) -> Bool) async throws {
        let partial = Self.partial(file)
        try await connected { client in
            let total = Self.size(try await client.attributesOfItem(atPath: path))
            if !FileManager.default.fileExists(atPath: partial.path) {
                guard FileManager.default.createFile(atPath: partial.path, contents: nil) else {
                    throw SyncError("Écriture impossible sur l’appareil.")
                }
            }
            let handle = try FileHandle(forWritingTo: partial)
            defer { try? handle.close() }
            var done = Int64(try handle.seekToEnd())
            if done > total {
                try handle.truncate(atOffset: 0)
                done = 0
            }
            if done < total {
                let writer = Writer(handle: handle, done: done)
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    client.contents(atPath: path, offset: done, fetchedData: { _, _, data in
                        do {
                            try writer.handle.write(contentsOf: data)
                        } catch {
                            writer.failure = error
                            return false
                        }
                        writer.done += Int64(data.count)
                        return progress(writer.done, total)
                    }, completionHandler: { error in
                        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                    })
                }
                if let failure = writer.failure { throw failure }
                done = writer.done
            }
            if done < total { throw CancellationError() }
        }
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: partial, to: file)
    }

    private static func size(_ attributes: [URLResourceKey: Any]) -> Int64 {
        let value = attributes[.fileSizeKey]
        return (value as? Int64) ?? (value as? Int).map(Int64.init) ?? (value as? NSNumber)?.int64Value ?? 0
    }

    private func connected<T>(_ work: (SMB2Manager) async throws -> T) async throws -> T {
        let credential = user.isEmpty ? nil : URLCredential(user: user, password: password, persistence: .forSession)
        guard let client = SMB2Manager(url: server, credential: credential) else {
            throw SyncError("Adresse du NAS non reconnue.")
        }
        client.timeout = 30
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

    // Pour les tests.
    func upload(_ data: Data, to path: String) async throws {
        try await connected { client in
            try? await client.removeFile(atPath: path)
            try await client.write(data: data, toPath: path, progress: nil)
        }
    }

    private final class Writer: @unchecked Sendable {
        let handle: FileHandle
        var done: Int64
        var failure: Error?
        init(handle: FileHandle, done: Int64) {
            self.handle = handle
            self.done = done
        }
    }
}
