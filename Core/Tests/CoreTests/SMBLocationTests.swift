import XCTest
@testable import Core

final class SMBLocationTests: XCTestCase {
    func testEncodesSpecialCharacters() {
        let u = SMBLocation(host: "nas.local", path: "Films/Été #1 [HD].mkv").url
        XCTAssertEqual(u?.absoluteString, "smb://nas.local/Films/%C3%89t%C3%A9%20%231%20%5BHD%5D.mkv")
    }

    func testToleratesLeadingSlashAndBackslashes() {
        XCTAssertEqual(SMBLocation(host: " nas.local ", path: "\\Films\\a.mkv").url?.absoluteString,
                       "smb://nas.local/Films/a.mkv")
    }

    func testRejectsEmpty() {
        XCTAssertNil(SMBLocation(host: "", path: "Films/a.mkv").url)
        XCTAssertNil(SMBLocation(host: "nas.local", path: "").url)
    }
}
