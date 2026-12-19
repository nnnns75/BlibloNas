import XCTest
@testable import Core

final class WatchTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 0)
    func testResumeAndWatched() {
        var w = WatchStore()
        w.record("a", position: 10, duration: 1000, at: t)
        XCTAssertEqual(w.resumePosition("a"), 0)
        w.record("a", position: 500, duration: 1000, at: t)
        XCTAssertEqual(w.resumePosition("a"), 500)
        XCTAssertEqual(w.progress("a"), 0.5)
        w.record("a", position: 950, duration: 1000, at: t)
        XCTAssertTrue(w.isWatched("a"))
        XCTAssertEqual(w.resumePosition("a"), 0)
    }
    func testUnknownDurationKeepsPreviousState() {
        var w = WatchStore()
        w.record("a", position: 500, duration: 1000, at: t)
        w.record("a", position: 0, duration: 0, at: t)
        XCTAssertEqual(w.resumePosition("a"), 500)
    }
}
