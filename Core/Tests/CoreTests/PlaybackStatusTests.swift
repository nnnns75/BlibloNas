import XCTest
@testable import Core

final class PlaybackStatusTests: XCTestCase {
    func testStates() {
        XCTAssertEqual(PlaybackStatus.resolve(hasError: false, hasVideo: false, secondsElapsed: 3), .opening)
        XCTAssertEqual(PlaybackStatus.resolve(hasError: false, hasVideo: true, secondsElapsed: 30), .playing)
        XCTAssertEqual(PlaybackStatus.resolve(hasError: true, hasVideo: false, secondsElapsed: 1), .failed)
        XCTAssertEqual(PlaybackStatus.resolve(hasError: false, hasVideo: false, secondsElapsed: 20), .failed)
        XCTAssertEqual(PlaybackStatus.failed.message,
                       "Lecture impossible. Vérifiez l’adresse, le chemin, l’utilisateur et le mot de passe.")
    }
}
