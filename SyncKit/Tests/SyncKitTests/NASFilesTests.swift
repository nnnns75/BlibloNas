import XCTest
@testable import SyncKit

/// Contre un vrai serveur Samba : scripts/test-sync.sh.
final class NASFilesTests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private let content = Data((0..<40_000_000).map { UInt8($0 % 251) })

    private func nas() throws -> NASFiles {
        guard let host = env["SMB_HOST"] else { throw XCTSkip("pas de serveur Samba") }
        return NASFiles(server: URL(string: "smb://\(host)")!, share: "Multimedia", user: "test", password: "secret")
    }

    private func local() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    private func upload(_ nas: NASFiles, _ name: String) async throws {
        try await nas.upload(content, to: name)
    }

    func testDownloadsAWholeFileAndReportsProgress() async throws {
        let nas = try nas()
        try await upload(nas, "film é.mkv")
        let file = local()
        let last = Box()
        try await nas.download("film é.mkv", to: file) { done, total in
            last.value = (done, total)
            return true
        }
        XCTAssertEqual(try Data(contentsOf: file), content)
        XCTAssertEqual(last.value.0, Int64(content.count))
        XCTAssertEqual(last.value.1, Int64(content.count))
    }

    func testStopsOnRequestThenResumes() async throws {
        let nas = try nas()
        try await upload(nas, "long.mkv")
        let file = local()
        do {
            try await nas.download("long.mkv", to: file) { done, _ in done < 1 }
            XCTFail("aurait dû être interrompu")
        } catch is CancellationError {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let partial = try Data(contentsOf: NASFiles.partial(file))
        XCTAssertGreaterThan(partial.count, 0)
        XCTAssertLessThan(partial.count, content.count)

        let first = Box()
        try await nas.download("long.mkv", to: file) { done, total in
            if first.value.1 == 0 { first.value = (done, total) }
            return true
        }
        XCTAssertGreaterThan(first.value.0, Int64(partial.count), "n'a pas repris où il en était")
        XCTAssertEqual(try Data(contentsOf: file), content)
    }

    func testListingGivesSizes() async throws {
        let nas = try nas()
        try await upload(nas, "taille.mkv")
        let found = try await nas.files(in: "").first { $0.name == "taille.mkv" }
        XCTAssertEqual(found?.size, Int64(content.count))
    }

    func testMissingFileFails() async throws {
        let nas = try nas()
        do {
            try await nas.download("absent.mkv", to: local()) { _, _ in true }
            XCTFail("aurait dû échouer")
        } catch {}
    }
}

private final class Box: @unchecked Sendable { var value: (Int64, Int64) = (0, 0) }
