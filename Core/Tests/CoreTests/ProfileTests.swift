import XCTest
@testable import Core

final class ProfileTests: XCTestCase {
    private func at(_ t: Double) -> Date { Date(timeIntervalSinceReferenceDate: t) }

    private func profile(_ id: String, _ name: String, created: Double = 0, updated: Double = 0,
                         deleted: Bool = false) -> Profile {
        Profile(id: id, name: name, avatar: 1, created: at(created), updated: at(updated), deleted: deleted)
    }

    func testMainProfileFirstAndAtMostFour() {
        let all = [profile("e", "E", created: 5), profile("b", "B", created: 2), profile(Profile.mainID, "Moi", created: 9),
                   profile("c", "C", created: 3), profile("d", "D", created: 4), profile("x", "X", created: 1, deleted: true)]
        let shown = Profile.visible(Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) }))
        XCTAssertEqual(shown.map(\.name), ["Moi", "B", "C", "D"])
    }

    func testMainProfileAlwaysExists() {
        XCTAssertEqual(Profile.visible([:]).map(\.id), [Profile.mainID])
    }

    func testStorageKeysKeepExistingDataForMainProfile() {
        XCTAssertEqual(Profile.key("watch", for: Profile.mainID), "watch")
        XCTAssertEqual(Profile.key("watch", for: "b"), "watch.b")
    }

    func testRenamingAndDeletingTravelThroughSync() {
        let mine = SyncData(profiles: ["b": profile("b", "Ancien", updated: 1)])
        let theirs = SyncData(profiles: ["b": profile("b", "Nouveau", updated: 2),
                                         "c": profile("c", "C", updated: 1, deleted: true)])
        let merged = mine.merged(with: theirs)
        XCTAssertEqual(merged.profiles?["b"]?.name, "Nouveau")
        XCTAssertEqual(merged.profiles?["c"]?.deleted, true)
        XCTAssertNil(SyncData().merged(with: SyncData()).profiles)
    }
}
