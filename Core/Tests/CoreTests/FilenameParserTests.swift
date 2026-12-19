import XCTest
@testable import Core

final class FilenameParserTests: XCTestCase {
    private func check(_ path: String, _ title: String, year: Int? = nil, s: Int? = nil, e: Int? = nil,
                       anime: Bool = false, inAnime: Bool = false, line: UInt = #line) {
        let p = FilenameParser.parse(path, category: inAnime ? .anime : .auto)
        XCTAssertEqual(p.title, title, line: line)
        XCTAssertEqual(p.year, year, line: line)
        XCTAssertEqual(p.season, s, line: line)
        XCTAssertEqual(p.episode, e, line: line)
        XCTAssertEqual(p.isAnime, anime || inAnime, line: line)
    }
    func testMovies() {
        check("Le.Voyage.de.Chihiro.2001.1080p.BluRay.x265.mkv", "Le Voyage de Chihiro", year: 2001)
        check("2001 A Space Odyssey (1968).mkv", "2001 A Space Odyssey", year: 1968)
        check("1917.mkv", "1917")
        check("Toy Story 3.mkv", "Toy Story 3")
        check("vacances_ete.mp4", "vacances ete")
        check("Dune FRENCH 1080p.mkv", "Dune")
    }
    func testSeries() {
        check("Breaking.Bad.S02E05.FRENCH.720p.mkv", "Breaking Bad", s: 2, e: 5)
        check("Show 3x07.avi", "Show", s: 3, e: 7)
        check("Series/Dark/Saison 2/05 - Titre.mkv", "Dark", s: 2, e: 5)
        check("Series/Dark/Season 1/Dark S01E02.mkv", "Dark", s: 1, e: 2)
        check("Dark/S01E03.mkv", "Dark", s: 1, e: 3)
    }
    func testAnime() {
        check("[SubsPlease] Sousou no Frieren - 27 (1080p) [ABCD1234].mkv", "Sousou no Frieren", e: 27, anime: true)
        check("[Group] Mushoku Tensei S2 - 05 [1080p].mkv", "Mushoku Tensei", s: 2, e: 5, anime: true)
        check("Naruto/Episode 12.mkv", "Naruto", e: 12, inAnime: true)
        check("One Piece 1050.mkv", "One Piece", e: 1050, inAnime: true)
        check("[Group] Your Name (2016) [1080p].mkv", "Your Name", year: 2016, anime: true)
    }
}
