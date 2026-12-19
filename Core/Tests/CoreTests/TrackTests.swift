import XCTest
@testable import Core

final class TrackTests: XCTestCase {
    private let tracks = [Track(index: -1, name: "Disable"), Track(index: 1, name: "Track 1 - [English]"),
                          Track(index: 2, name: "Forced - [French]"), Track(index: 3, name: "Complets - [French]"),
                          Track(index: 4, name: "Track 4 - [Japanese]")]
    func testAudio() {
        XCTAssertEqual(TrackChooser.audio(tracks, language: .japanese), 4)
        XCTAssertNil(TrackChooser.audio(tracks, language: .german))
        XCTAssertNil(TrackChooser.audio(tracks, language: .original))
    }
    func testSubtitles() {
        XCTAssertEqual(TrackChooser.subtitle(tracks, language: .french, mode: .always), 3)
        XCTAssertEqual(TrackChooser.subtitle(tracks, language: .french, mode: .forcedOnly), 2)
        XCTAssertEqual(TrackChooser.subtitle(tracks, language: .french, mode: .off), -1)
        XCTAssertNil(TrackChooser.subtitle(tracks, language: .german, mode: .always))
    }
}
