import XCTest
@testable import Core

final class SourceTests: XCTestCase {
    func testEncodesSpecialCharacters() {
        let s = Source(name: "n", proto: .smb, host: " nas.local ", path: "\\Films\\")
        XCTAssertEqual(s.url(for: "Été #1 [HD].mkv")?.absoluteString,
                       "smb://nas.local/Films/%C3%89t%C3%A9%20%231%20%5BHD%5D.mkv")
    }
    func testFTPWithPortAndRoot() {
        XCTAssertEqual(Source(name: "n", proto: .ftp, host: "nas.local", path: "", port: 2121).url()?.absoluteString,
                       "ftp://nas.local:2121/")
    }
    func testRejectsEmptyHost() {
        XCTAssertNil(Source(name: "n", proto: .smb, host: "  ", path: "Films").url())
    }
    func testAcceptsPastedScheme() {
        XCTAssertEqual(Source(name: "n", proto: .smb, host: "smb://192.0.2.4/", path: "F").url()?.absoluteString,
                       "smb://192.0.2.4/F")
    }
}
