import XCTest
@testable import Core

final class DiscTests: XCTestCase {
    func testDiscWithoutBDMVFolderIsRecognised() {
        XCTAssertTrue(Library.isDisc("Films/Alien ³ BD-50/index.bdmv"))
        XCTAssertTrue(Library.isDisc("Films/Alien ³ BD-50/BDMV"))
        XCTAssertFalse(Library.isDisc("Films/index.mkv"))
        XCTAssertEqual(Library.streamFolder("Films/X/BDMV"), "Films/X/BDMV/STREAM")
        XCTAssertEqual(Library.streamFolder("Films/X/index.bdmv"), "Films/X/STREAM")
        XCTAssertEqual(Library.streamFolder("index.bdmv"), "STREAM")
    }

    func testDiscTitleComesFromTheMovieFolder() {
        for path in ["Films/Alien (1992) BD-50/index.bdmv", "Films/Alien (1992) BD-50/BDMV",
                     "Films/Alien (1992) BD-50/BDMV/index.bdmv"] {
            let parsed = FilenameParser.parse(path, category: .movies)
            XCTAssertEqual(parsed.title, "Alien", path)
            XCTAssertEqual(parsed.year, 1992, path)
        }
        XCTAssertEqual(FilenameParser.parse("Films/Alien ³ - The Legacy Cut BD-50/BDMV", category: .movies).title,
                       "Alien ³ - The Legacy Cut")
    }

    func testAddressPastedWithUserName() {
        let source = Source(name: "n", proto: .ftp, host: "ftp://moi@nas:21/Disque", path: "")
        XCTAssertEqual(source.url(for: "a.mkv")?.absoluteString, "ftp://nas:21/Disque/a.mkv")
    }
}
