import XCTest
@testable import CarPlayLyrics

@MainActor
final class OfflineLyricsSaverTests: XCTestCase {
    private func makeSaver(_ names: [String], _ lyrics: FakeLyrics) -> OfflineLyricsSaver {
        OfflineLyricsSaver(connector: PlayerWithDownloads(names: names), lyrics: lyrics, breakBetweenSongs: .zero, shortestCheck: .zero)
    }

    func testSavesEveryDownloadedSongAndCountsTimedLyrics() async {
        let lyrics = FakeLyrics()
        let saver = makeSaver(["timed", "none", "timed"], lyrics)

        await saver.saveAll()

        XCTAssertEqual(lyrics.asked, ["timed", "none", "timed"])
        XCTAssertEqual(saver.state, .finished(added: 2, timed: 2, total: 3))
    }

    func testCheckingAgainAsksOnlyForNewSongs() async {
        let lyrics = FakeLyrics(saved: ["old": .synced, "without lyrics": .missing])
        let saver = makeSaver(["old", "without lyrics", "timed"], lyrics)

        await saver.saveAll()

        XCTAssertEqual(lyrics.asked, ["timed"])
        XCTAssertEqual(saver.state, .finished(added: 1, timed: 2, total: 3))
    }

    func testCheckWithNothingNewSaysSo() async {
        let lyrics = FakeLyrics(saved: ["old": .synced])
        let saver = makeSaver(["old"], lyrics)

        await saver.saveAll()

        XCTAssertEqual(lyrics.asked, [])
        XCTAssertEqual(saver.state, .finished(added: 0, timed: 1, total: 1))
    }

    func testStopsWhenThereIsNoInternet() async {
        let lyrics = FakeLyrics()
        let saver = makeSaver(["offline", "offline", "offline", "timed"], lyrics)

        await saver.saveAll()

        XCTAssertEqual(lyrics.asked.count, 3)
        guard case .failed = saver.state else { return XCTFail("Expected a failure, got \(saver.state)") }
    }

    func testOneFailedSongDoesNotStopTheRest() async {
        let saver = makeSaver(["offline", "timed"], FakeLyrics())

        await saver.saveAll()

        XCTAssertEqual(saver.state, .finished(added: 1, timed: 1, total: 2))
    }

    func testNothingIsSavedUntilThePersonTurnsItOn() async throws {
        let (wasOn, checkedAt) = (SettingsStore.offlineLyrics, SettingsStore.offlineLyricsCheckedAt)
        defer { (SettingsStore.offlineLyrics, SettingsStore.offlineLyricsCheckedAt) = (wasOn, checkedAt) }
        SettingsStore.offlineLyrics = false
        SettingsStore.offlineLyricsCheckedAt = nil
        let lyrics = FakeLyrics()
        let saver = makeSaver(["timed"], lyrics)

        saver.refreshIfDue()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(lyrics.asked, [])

        saver.isOn = true
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(lyrics.asked, ["timed"])
        XCTAssertTrue(SettingsStore.offlineLyrics)
    }

    func testTidyKeepsTheMostRecentlyUsedSongs() throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        for age in 1...3 {
            let file = folder.appendingPathComponent("\(age).json")
            try Data().write(to: file)
            try files.setAttributes([.modificationDate: Date(timeIntervalSinceNow: Double(-age) * 60)], ofItemAtPath: file.path)
        }

        LyricsCache.tidy(folder, keeping: 2)

        XCTAssertEqual(try files.contentsOfDirectory(atPath: folder.path).sorted(), ["1.json", "2.json"])
    }
}

@MainActor
private struct PlayerWithDownloads: MusicConnector {
    let names: [String]
    let name = "Fake"
    let isSignedIn = true
    let canListDownloads = true

    func signIn() async throws {}
    func signOut() {}
    func currentlyPlaying() async throws -> NowPlayingTrack? { nil }

    func downloadedSongs() async -> [NowPlayingTrack] {
        names.map {
            NowPlayingTrack(id: $0, name: $0, artist: "", album: "", durationMs: 1_000, progressMs: 0, isPlaying: false)
        }
    }
}

private final class FakeLyrics: LyricsProviding {
    private(set) var asked: [String] = []
    private let saved: [String: LyricsAvailability]

    init(saved: [String: LyricsAvailability] = [:]) {
        self.saved = saved
    }

    func savedAvailability(for track: NowPlayingTrack) -> LyricsAvailability? {
        saved[track.name]
    }

    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics {
        asked.append(track.name)
        if track.name == "offline" { throw URLError(.notConnectedToInternet) }
        return FetchedLyrics(
            availability: track.name == "timed" ? .synced : .missing,
            syncedLines: [],
            plainLines: []
        )
    }
}
