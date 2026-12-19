import XCTest
@testable import Core

final class ExtrasTests: XCTestCase {
    func testSFTPURL() {
        XCTAssertEqual(Source(name: "n", proto: .sftp, host: "h", path: "a").url()?.absoluteString, "sftp://h/a")
    }
    func testNextEpisode() {
        let src = Source(name: "n", proto: .smb, host: "h", path: "p")
        let files = ["D/S01E01.mkv", "D/S01E02.mkv", "D/S02E01.mkv"].map {
            VideoFile(sourceID: src.id, path: $0, subtitles: [], addedAt: Date(timeIntervalSince1970: 0))
        }
        let item = Library.build(files, sources: [src], previous: [])[0]
        XCTAssertEqual(item.entry(after: item.entries[1].id)?.season, 2)
        XCTAssertNil(item.entry(after: item.entries[2].id))
        var w = WatchStore()
        XCTAssertEqual(item.upNext(w)?.episode, 1)
        w.setWatched(item.entries[0].id, true)
        XCTAssertEqual(item.upNext(w)?.episode, 2)
    }
    func testCandidatesAndDetails() throws {
        let json = #"{"results":[{"id":1,"name":"A","first_air_date":"2001-02-03"},{"id":2,"name":"B"}]}"#
        XCTAssertEqual(try TMDB.candidates(Data(json.utf8)).map(\.title), ["A", "B"])
        let d = #"{"genres":[{"name":"Drame"}],"credits":{"cast":[{"name":"X","character":"Y"}]},"seasons":[{"season_number":1,"episode_count":2}]}"#
        let details = try TMDB.details(Data(d.utf8))
        XCTAssertEqual(details.genres, ["Drame"])
        XCTAssertEqual(details.cast, ["X (Y)"])
        XCTAssertEqual(details.seasons, [SeasonInfo(number: 1, episodes: 2)])
        XCTAssertTrue(TMDB.details(id: 5, movie: true, key: "k").url!.absoluteString.contains("movie/5?"))
    }
}

final class NumberingTests: XCTestCase {
    func testNumbering() {
        let src = Source(name: "n", proto: .smb, host: "h", path: "p", isAnime: true)
        let file = VideoFile(sourceID: src.id, path: "T 15.mkv", subtitles: [], addedAt: Date(timeIntervalSince1970: 0))
        var item = Library.build([file], sources: [src], previous: [])[0]
        XCTAssertEqual(item.numbering(item.entries[0]).season, 1)
        XCTAssertEqual(item.numbering(item.entries[0]).episode, 15)
        item.seasons = [SeasonInfo(number: 1, episodes: 12), SeasonInfo(number: 2, episodes: 12)]
        XCTAssertEqual(item.numbering(item.entries[0]).season, 2)
        XCTAssertEqual(item.numbering(item.entries[0]).episode, 3)
        XCTAssertEqual(Library.build([file], sources: [src], previous: [item])[0].seasons?.count, 2)
    }
}
