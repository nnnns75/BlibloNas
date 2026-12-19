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

final class ClassificationTests: XCTestCase {
    private let src = Source(name: "n", proto: .smb, host: "h", path: "p")
    private func items(_ paths: [String]) -> [MediaItem] {
        Library.build(paths.map { VideoFile(sourceID: src.id, path: $0, subtitles: [], addedAt: Date(timeIntervalSince1970: 0)) },
                      sources: [src], previous: [])
    }
    private func meta(_ year: Int, saga: String?, japanese: Bool = false) -> Metadata {
        var m = Metadata(title: "t\(year)", overview: "", poster: nil, backdrop: nil, year: year, tmdbID: 1)
        m.collection = saga
        m.japaneseAnimation = japanese
        return m
    }
    func testDetailsGiveSagaAndJapaneseAnimation() throws {
        let d = #"{"genres":[{"id":16,"name":"Animation"}],"original_language":"ja","belongs_to_collection":{"name":"Saga X"}}"#
        let details = try TMDB.details(Data(d.utf8))
        XCTAssertEqual(details.collection, "Saga X")
        XCTAssertTrue(details.japaneseAnimation)
    }
    func testSagasNeedTwoMoviesAndSortByYear() {
        var list = items(["A.mkv", "B.mkv", "C.mkv"])
        list[0].metadata = meta(2003, saga: "S")
        list[1].metadata = meta(2001, saga: "S")
        list[2].metadata = meta(2002, saga: "Seule")
        let sagas = Library.sagas(list)
        XCTAssertEqual(sagas.map(\.name), ["S"])
        XCTAssertEqual(sagas[0].movies.map(\.displayYear), [2001, 2003])
    }
    func testJapaneseAnimationBecomesAnimeAndSurvivesRescan() {
        var first = items(["Show S01E01.mkv"])
        first[0].metadata = meta(2020, saga: nil, japanese: true)
        first[0].classify()
        XCTAssertEqual(first[0].kind, .anime)
        let second = Library.build(first[0].entries.map(\.file), sources: [src], previous: first)
        XCTAssertEqual(second[0].kind, .anime)
    }
}

final class ReviewFixTests: XCTestCase {
    private let src = Source(name: "n", proto: .smb, host: "h", path: "p")
    private func file(_ p: String) -> VideoFile {
        VideoFile(sourceID: src.id, path: p, subtitles: [], addedAt: Date(timeIntervalSince1970: 0))
    }
    func testUnreadableFoldersKeepTheirPreviousFiles() {
        let kept = Library.merge(scanned: [file("a.mkv")], previous: [file("S/b.mkv"), file("Sx/c.mkv"), file("old.mkv")],
                                 failedFolders: ["S"])
        XCTAssertEqual(kept.map(\.path), ["a.mkv", "S/b.mkv"])
    }
    func testInterruptionIsNotTheEnd() {
        XCTAssertFalse(PlaybackStatus.isRealEnd(position: 1200, duration: 6000))
        XCTAssertTrue(PlaybackStatus.isRealEnd(position: 5950, duration: 6000))
        XCTAssertTrue(PlaybackStatus.isRealEnd(position: 100, duration: 0))
        XCTAssertNotNil(PlaybackStatus.interrupted.message)
    }
    func testPastedAddresses() {
        func url(_ host: String) -> String? { Source(name: "n", proto: .smb, host: host, path: "F").url()?.absoluteString }
        XCTAssertEqual(url("nas:445"), "smb://nas:445/F")
        XCTAssertEqual(url("192.0.2.4/Share"), "smb://192.0.2.4/Share/F")
        XCTAssertEqual(url("\\\\NAS\\Share"), "smb://NAS/Share/F")
    }
    func testRestartAndBatchWatched() {
        var w = WatchStore()
        w.record("a", position: 500, duration: 1000)
        w.restart("a")
        XCTAssertEqual(w.resumePosition("a"), 0)
        w.setWatched(["a", "b"], true)
        XCTAssertTrue(w.isWatched("a") && w.isWatched("b"))
    }
    func testDuplicateCopiesAreSkippedByAutoNext() {
        let item = Library.build(["D/S01E01 720p.mkv", "D/S01E01 1080p.mkv", "D/S01E02.mkv"].map(file),
                                 sources: [src], previous: [])[0]
        XCTAssertEqual(item.entry(after: item.entries[0].id)?.episode, 2)
    }
    func testOrdinaryWordsAreNotLanguages() {
        XCTAssertFalse(Language.german.matches("Commentaire de l'auteur - [French]"))
        XCTAssertFalse(Language.english.matches("Version en français"))
        XCTAssertTrue(Language.german.matches("film.de"))
        XCTAssertTrue(Language.french.matches("film.fr"))
    }
}
