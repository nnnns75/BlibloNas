import XCTest
@testable import Core

final class HiddenTests: XCTestCase {
    func testAHiddenFolderHidesWhatItContains() {
        let hidden: Set<String> = ["Disque/Films/Bonus", "Disque/Films/a.mkv"]
        XCTAssertTrue(Library.isHidden("Disque/Films/a.mkv", by: hidden))
        XCTAssertTrue(Library.isHidden("Disque/Films/Bonus/x/y.mkv", by: hidden))
        XCTAssertFalse(Library.isHidden("Disque/Films/Bonus 2/y.mkv", by: hidden))
        XCTAssertFalse(Library.isHidden("Disque/Films/b.mkv", by: hidden))
    }

    func testHidingAndShowingAgainTravelThroughSync() {
        let old = Mark(on: true, updated: Date(timeIntervalSinceReferenceDate: 1))
        let new = Mark(on: false, updated: Date(timeIntervalSinceReferenceDate: 2))
        let merged = SyncData(hidden: ["p": old]).merged(with: SyncData(hidden: ["p": new]))
        XCTAssertEqual(merged.hidden?["p"], new)
        XCTAssertNil(SyncData().merged(with: SyncData()).hidden)
    }
}
