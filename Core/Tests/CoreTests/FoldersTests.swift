import XCTest
@testable import Core

final class FoldersTests: XCTestCase {
    private let id = UUID()

    private func source(_ folders: [Source.Folder]) -> Source {
        var s = Source(id: id, name: "NAS", proto: .smb, host: "nas", path: "")
        s.folders = folders
        return s
    }

    private func file(_ path: String) -> VideoFile {
        VideoFile(sourceID: id, path: path, subtitles: [], addedAt: Date())
    }

    func testScanRootsKeepOnlyChosenFoldersWithoutNesting() {
        let s = source([.init(path: "/Public/Films/", category: .movies),
                        .init(path: "Public/Films/Mangas", category: .anime),
                        .init(path: "Video/Series", category: .series)])
        XCTAssertEqual(s.scanRoots, ["Public/Films", "Video/Series"])
        XCTAssertEqual(source([]).scanRoots, [""])
    }

    func testMostSpecificFolderGivesTheCategory() {
        let s = source([.init(path: "Public/Films", category: .movies),
                        .init(path: "Public/Films/Mangas", category: .anime)])
        XCTAssertEqual(s.category(of: "Public/Films/Dune.mkv"), .movies)
        XCTAssertEqual(s.category(of: "Public/Films/Mangas/Akira.mkv"), .anime)
        XCTAssertEqual(s.category(of: "Public/Filmsbis/x.mkv"), .auto)
    }

    func testOldSavedSourceStillDecodes() throws {
        let json = #"{"id":"\#(id.uuidString)","name":"a","proto":"smb","host":"h","path":"p","user":"","isAnime":true}"#
        let s = try JSONDecoder().decode(Source.self, from: Data(json.utf8))
        XCTAssertEqual(s.scanRoots, [""])
        XCTAssertEqual(s.category(of: "x.mkv"), .anime)
    }

    func testMovieFolderNeverMakesEpisodesNorAnime() {
        let s = source([.init(path: "Films", category: .movies)])
        var items = Library.build([file("Films/Star Wars Episode 1 (1999).mkv")], sources: [s], previous: [])
        XCTAssertEqual(items[0].kind, .movie)
        XCTAssertEqual(items[0].title, "Star Wars Episode 1")
        var metadata = Metadata(title: "x", overview: "", poster: nil, backdrop: nil, year: nil, tmdbID: 1)
        metadata.japaneseAnimation = true
        items[0].metadata = metadata
        items[0].classify()
        XCTAssertEqual(items[0].kind, .movie)
    }

    func testSeriesAndAnimeFoldersReadBareNumbers() {
        let s = source([.init(path: "Series", category: .series), .init(path: "Mangas", category: .anime)])
        let items = Library.build([file("Series/Dark/01.mkv"), file("Series/Dark/02.mkv"), file("Mangas/Naruto/05.mkv")],
                                  sources: [s], previous: [])
        XCTAssertEqual(items.map(\.title), ["Dark", "Naruto"])
        XCTAssertEqual(items.map(\.kind), [.series, .anime])
        XCTAssertEqual(items[0].entries.map(\.episode), [1, 2])
    }

    func testBlurayFolderTakesTheMovieName() {
        let s = source([.init(path: "Films", category: .movies)])
        let items = Library.build([file("Films/Dune (2021)/BDMV"), file("Films/Alien (1979)/Disc 1/BDMV")],
                                  sources: [s], previous: [])
        XCTAssertEqual(items.map(\.title), ["Alien", "Dune"])
        XCTAssertEqual(items.map(\.year), [1979, 2021])
        XCTAssertTrue(Library.isDisc("Films/Dune (2021)/BDMV"))
        XCTAssertTrue(Library.isDisc("bdmv"))
        XCTAssertFalse(Library.isDisc("Films/a.mkv"))
    }

    func testMainClipIsTheLongest() {
        XCTAssertEqual(Library.mainClip([("00000.m2ts", 30), ("00800.m2ts", 7200), ("00001.m2ts", 600)]), "00800.m2ts")
        XCTAssertNil(Library.mainClip([("00000.m2ts", 0)]))
        XCTAssertNil(Library.mainClip([]))
    }

    func testWatchFollowsAFileWhoseBasePathMoved() {
        var watch = WatchStore()
        watch.setWatched("S/a.mkv", true)
        watch.setWatched("T/b.mkv", true)
        watch.move(from: "S/", to: "S/Public/")
        XCTAssertTrue(watch.isWatched("S/Public/a.mkv"))
        XCTAssertFalse(watch.isWatched("S/a.mkv"))
        XCTAssertTrue(watch.isWatched("T/b.mkv"))
    }
}

final class CategoryChoiceTests: XCTestCase {
    func testOnlyThreeCategoriesAreOffered() {
        XCTAssertEqual(Source.Category.choices.map(\.label), ["Films", "Séries", "Mangas"])
    }
}
