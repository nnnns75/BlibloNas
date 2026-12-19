import XCTest
@testable import Core

final class ServicesTests: XCTestCase {
    func testTMDBKeyKinds() {
        let v3 = TMDB.search("Dune", movie: true, year: 2021, key: "abc")
        XCTAssertTrue(v3.url!.absoluteString.contains("search/movie?"))
        XCTAssertTrue(v3.url!.absoluteString.contains("api_key=abc"))
        XCTAssertTrue(v3.url!.absoluteString.contains("language=fr-FR"))
        let v4 = TMDB.search("Dune", movie: false, year: nil, key: "eyJxyz")
        XCTAssertFalse(v4.url!.absoluteString.contains("api_key"))
        XCTAssertEqual(v4.value(forHTTPHeaderField: "Authorization"), "Bearer eyJxyz")
    }
    func testTMDBDecodePrefersExactTitleAndYear() throws {
        let json = #"{"results":[{"id":1,"title":"Dune, le mot","release_date":"1999-01-01"},{"id":2,"title":"Dune","original_title":"Dune","release_date":"2021-09-15","poster_path":"/p.jpg","overview":"o"}]}"#
        let m = try TMDB.best(Data(json.utf8), title: "dune", year: 2021)
        XCTAssertEqual(m?.tmdbID, 2)
        XCTAssertEqual(m?.poster?.absoluteString, "https://image.tmdb.org/t/p/w500/p.jpg")
        XCTAssertEqual(m?.year, 2021)
    }
    func testAniListDecode() throws {
        let json = #"{"data":{"Page":{"media":[{"title":{"romaji":"Sousou no Frieren","english":null},"coverImage":{"extraLarge":"https://x/c.jpg"},"bannerImage":null,"description":"A<br>B","startDate":{"year":2023}}]}}}"#
        let m = try AniList.best(Data(json.utf8))
        XCTAssertEqual(m?.title, "Sousou no Frieren")
        XCTAssertEqual(m?.overview, "A\nB")
        XCTAssertEqual(m?.poster?.absoluteString, "https://x/c.jpg")
    }
    func testOpenSubtitles() throws {
        let r = OpenSubtitles.search("Dark", season: 1, episode: 2, language: "fr", key: "k")
        XCTAssertEqual(r.url?.absoluteString, "https://api.opensubtitles.com/api/v1/subtitles?episode_number=2&languages=fr&query=dark&season_number=1")
        XCTAssertEqual(r.value(forHTTPHeaderField: "Api-Key"), "k")
        let json = #"{"data":[{"attributes":{"release":"Dark.S01E02","language":"fr","download_count":5,"files":[{"file_id":42}]}}]}"#
        XCTAssertEqual(try OpenSubtitles.results(Data(json.utf8)).map(\.fileID), [42])
    }
}
