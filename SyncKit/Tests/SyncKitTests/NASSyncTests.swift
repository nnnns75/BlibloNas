import Core
import XCTest
@testable import SyncKit

/// Contre un vrai serveur Samba : scripts/test-sync.sh.
final class NASSyncTests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment

    private func nas() throws -> NASSync {
        guard let host = env["SMB_HOST"] else { throw XCTSkip("pas de serveur Samba") }
        return NASSync(server: URL(string: "smb://\(host)")!, share: "Multimedia", user: "test", password: "secret")
    }

    private func data(_ path: String, at time: Double) -> SyncData {
        SyncData(watch: [path: WatchEntry(position: 100, duration: 1000, watched: false,
                                          updated: Date(timeIntervalSinceReferenceDate: time))])
    }

    func testTwoDevicesShareTheirProgress() async throws {
        let nas = try nas()
        try await nas.erase()
        let first = try await nas.sync(data("Multimedia/a.mkv", at: 1))
        XCTAssertEqual(Set(first.watch.keys), ["Multimedia/a.mkv"])
        // Deuxième appareil : il reçoit la première et ajoute la sienne (le fichier existe déjà).
        let second = try await nas.sync(data("Multimedia/é b.mkv", at: 2))
        XCTAssertEqual(Set(second.watch.keys), ["Multimedia/a.mkv", "Multimedia/é b.mkv"])
        let third = try await nas.sync(SyncData())
        XCTAssertEqual(third, second)
    }

    func testDamagedFileIsNotOverwritten() async throws {
        let nas = try nas()
        try await nas.erase()
        try await nas.writeRaw(Data("pas du JSON".utf8))
        do {
            _ = try await nas.sync(data("Multimedia/a.mkv", at: 1))
            XCTFail("aurait dû échouer")
        } catch {}
        let kept = try await nas.readRaw()
        XCTAssertEqual(kept, Data("pas du JSON".utf8))
    }

    func testWrongPasswordFails() async throws {
        var nas = try nas()
        nas.password = "faux"
        do {
            _ = try await nas.sync(SyncData())
            XCTFail("aurait dû échouer")
        } catch {}
    }
}
