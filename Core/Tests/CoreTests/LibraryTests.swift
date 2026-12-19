import XCTest
@testable import Core

final class LibraryTests: XCTestCase {
    private let src = Source(name: "n", proto: .smb, host: "h", path: "p")
    private func file(_ path: String) -> VideoFile {
        VideoFile(sourceID: src.id, path: path, subtitles: [], addedAt: Date(timeIntervalSince1970: 0))
    }
    func testGroupsEpisodesAndSortsThem() {
        let items = Library.build([file("Dark/S01E02.mkv"), file("Dark/S01E01.mkv"), file("Dune (2021).mkv")],
                                  sources: [src], previous: [])
        XCTAssertEqual(items.map(\.title), ["Dark", "Dune"])
        XCTAssertEqual(items.map(\.kind), [.series, .movie])
        XCTAssertEqual(items[0].entries.map(\.episode), [1, 2])
    }
    func testKeepsMetadataAcrossRescans() {
        var first = Library.build([file("Dune (2021).mkv")], sources: [src], previous: [])
        first[0].metadata = Metadata(title: "Dune : Première partie", overview: "o", poster: nil, backdrop: nil, year: 2021, tmdbID: 7)
        let second = Library.build([file("Dune (2021).mkv")], sources: [src], previous: first)
        XCTAssertEqual(second[0].metadata?.tmdbID, 7)
        XCTAssertEqual(second[0].displayTitle, "Dune : Première partie")
    }
    func testAbsoluteNumbering() {
        let seasons = [SeasonInfo(number: 0, episodes: 3), SeasonInfo(number: 1, episodes: 12), SeasonInfo(number: 2, episodes: 12)]
        XCTAssertEqual(Library.locate(absolute: 15, in: seasons)?.season, 2)
        XCTAssertEqual(Library.locate(absolute: 15, in: seasons)?.episode, 3)
        XCTAssertNil(Library.locate(absolute: 99, in: seasons))
    }
    func testVideoAndJunkFilter() {
        XCTAssertTrue(Library.isVideo("a.MKV"))
        XCTAssertFalse(Library.isVideo("a.srt"))
        XCTAssertTrue(Library.isJunk("@Recycle"))
        XCTAssertTrue(Library.isJunk(".@__thumb"))
        XCTAssertFalse(Library.isJunk("Films"))
        XCTAssertEqual(Library.subtitles(for: "a.mkv", in: ["a.fr.srt", "a.ass", "b.srt", "a.mkv"]), ["a.fr.srt", "a.ass"])
    }
}
