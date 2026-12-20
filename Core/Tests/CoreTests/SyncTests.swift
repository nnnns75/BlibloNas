import XCTest
@testable import Core

final class SyncTests: XCTestCase {
    private let tv = UUID(), phone = UUID()
    private func at(_ t: Double) -> Date { Date(timeIntervalSinceReferenceDate: t) }

    private func source(_ id: UUID, host: String = "nas", path: String = "") -> Source {
        var s = Source(id: id, name: "NAS", proto: .smb, host: host, path: path)
        s.folders = [.init(path: "Multimedia/Films", category: .movies)]
        return s
    }

    func testSharePathIsTheSameOnEveryDevice() {
        XCTAssertEqual(source(tv).sharePath("Multimedia/Films/a b.mkv"), "Multimedia/Films/a b.mkv")
        XCTAssertEqual(source(phone, host: "192.168.1.2", path: "Multimedia").sharePath("Films/a b.mkv"),
                       "Multimedia/Films/a b.mkv")
        XCTAssertEqual(source(tv).syncShare, "Multimedia")
    }

    func testProgressTravelsBetweenDevices() {
        var onTV = WatchStore()
        onTV.record(tv.uuidString + "/Multimedia/Films/a.mkv", position: 600, duration: 6000, at: at(10))
        let remote = SyncData(watch: onTV.exported(for: source(tv)), favorites: [:])

        var onPhone = WatchStore()
        let other = source(phone, path: "Multimedia")
        onPhone.absorb(remote.watch, for: other)
        XCTAssertEqual(onPhone.resumePosition(phone.uuidString + "/Films/a.mkv"), 600)
    }

    func testMostRecentChangeWinsIncludingUnmarking() {
        let id = tv.uuidString + "/Multimedia/Films/a.mkv"
        var older = WatchStore()
        older.setWatched(id, true, at: at(10))
        var newer = older
        newer.setWatched(id, false, at: at(20))
        older.absorb(newer.exported(for: source(tv)), for: source(tv))
        XCTAssertFalse(older.isWatched(id))
        newer.absorb(["Multimedia/Films/a.mkv": WatchEntry(position: 0, duration: 0, watched: true, updated: at(10))],
                     for: source(tv))
        XCTAssertFalse(newer.isWatched(id))
        XCTAssertNil(newer.updated(id), "une vidéo remise à « non vu » n'est plus « commencée »")
    }

    func testRestartIsNotUndoneBySync() {
        let id = "S/a.mkv"
        var watch = WatchStore()
        watch.record(id, position: 600, duration: 6000, at: at(10))
        let before = watch
        watch.restart(id, at: at(20))
        var merged = watch
        merged.merge(before)
        XCTAssertEqual(merged.resumePosition(id), 0)
    }

    func testMergeKeepsBothSidesAndNewestFavorite() {
        let a = SyncData(watch: ["x": WatchEntry(position: 50, duration: 100, watched: false, updated: at(1))],
                         favorites: ["f": Mark(on: true, updated: at(1)), "g": Mark(on: true, updated: at(9))])
        let b = SyncData(watch: ["y": WatchEntry(position: 60, duration: 100, watched: false, updated: at(2))],
                         favorites: ["f": Mark(on: false, updated: at(5)), "g": Mark(on: false, updated: at(2))])
        let merged = a.merged(with: b)
        XCTAssertEqual(Set(merged.watch.keys), ["x", "y"])
        XCTAssertEqual(merged.favorites.filter { $0.value.on }.map(\.key), ["g"])
        XCTAssertEqual(merged, b.merged(with: a))
    }
}
