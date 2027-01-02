import XCTest
@testable import CarPlayLyrics

@MainActor
final class SongChangeTests: XCTestCase {
    private var player: FakePlayer!
    private var lyrics: FakeLyrics!
    private var session: LyricsSessionController!

    override func setUp() async throws {
        SettingsStore.songOffsetsMs = [:]
        player = FakePlayer()
        lyrics = FakeLyrics()
        session = LyricsSessionController(connector: player, lyricsClient: lyrics)
    }

    func testSkipClearsOldLinesWhileNewLyricsLoad() async {
        await playFirstSong()

        var duringLookup: (lines: [LyricLine], position: LyricPosition, lookup: LyricsLookup)?
        lyrics.handler = { [session] _ in
            duringLookup = (session!.syncedLines, session!.position, session!.lookup)
            return Self.synced("New line")
        }
        player.result = .success(Self.track("second"))
        await session.refreshOnce()

        XCTAssertEqual(duringLookup?.lines, [])
        XCTAssertEqual(duringLookup?.position.currentLine, "Loading lyrics…")
        XCTAssertEqual(duringLookup?.lookup, .loading)
        XCTAssertEqual(session.syncedLines.map(\.text), ["New line"])
        XCTAssertEqual(session.position.currentLine, "New line")
    }

    func testSkipClearsOldPlainLines() async {
        lyrics.handler = { _ in
            FetchedLyrics(availability: .plainOnly, syncedLines: [], plainLines: ["Old line"])
        }
        player.result = .success(Self.track("first"))
        await session.refreshOnce()
        XCTAssertEqual(session.plainLines, ["Old line"])

        lyrics.handler = { _ in throw LRCLIBError.http(500) }
        player.result = .success(Self.track("second"))
        await session.refreshOnce()

        XCTAssertEqual(session.plainLines, [])
        XCTAssertEqual(session.availability, .missing)
    }

    func testFailedLookupShowsErrorAndNoOldLines() async {
        await playFirstSong()

        lyrics.handler = { _ in throw LRCLIBError.http(503) }
        player.result = .success(Self.track("second"))
        await session.refreshOnce()

        XCTAssertEqual(session.syncedLines, [])
        XCTAssertEqual(session.lookup, .failed)
        XCTAssertEqual(session.errorMessage, "Lyrics request failed (503).")
        XCTAssertEqual(session.statusMessage, "Could not load lyrics")
        XCTAssertEqual(session.position.currentLine, "Could not load lyrics")
    }

    func testErrorStaysDuringRetryAndClearsOnSuccess() async {
        lyrics.handler = { _ in throw LRCLIBError.http(503) }
        player.result = .success(Self.track("first"))
        await session.refreshOnce()

        var errorDuringRetry: String?
        lyrics.handler = { [session] _ in
            errorDuringRetry = session!.errorMessage
            return Self.synced("Found it")
        }
        await session.refreshOnce()

        XCTAssertEqual(errorDuringRetry, "Lyrics request failed (503).")
        XCTAssertNil(session.errorMessage)
        XCTAssertEqual(session.lookup, .loaded)
        XCTAssertEqual(session.position.currentLine, "Found it")
    }

    func testSkipClearsPreviousSongsError() async {
        lyrics.handler = { _ in throw LRCLIBError.http(503) }
        player.result = .success(Self.track("first"))
        await session.refreshOnce()
        XCTAssertNotNil(session.errorMessage)

        var errorDuringLookup: String? = "not called"
        lyrics.handler = { [session] _ in
            errorDuringLookup = session!.errorMessage
            return Self.synced("New line")
        }
        player.result = .success(Self.track("second"))
        await session.refreshOnce()

        XCTAssertNil(errorDuringLookup)
        XCTAssertNil(session.errorMessage)
    }

    func testLateFailureForSkippedSongIsIgnored() async {
        player.result = .success(Self.track("first"))
        lyrics.handler = { [session, player] track in
            guard track.id == "first" else { return Self.synced("New line") }
            // The song changes while the first lookup is still waiting.
            player!.result = .success(Self.track("second"))
            await session!.refreshOnce()
            throw LRCLIBError.http(503)
        }
        await session.refreshOnce()

        XCTAssertEqual(session.track?.id, "second")
        XCTAssertNil(session.errorMessage)
        XCTAssertEqual(session.lookup, .loaded)
        XCTAssertEqual(session.syncedLines.map(\.text), ["New line"])
    }

    func testCancelledLookupIsNotShownAsAnError() async {
        player.result = .success(Self.track("first"))
        lyrics.handler = { _ in throw CancellationError() }
        await session.refreshOnce()

        XCTAssertNil(session.errorMessage)
        XCTAssertEqual(session.lookup, .loading)
    }

    func testSameSongKeepsItsLinesWithoutAnotherLookup() async {
        await playFirstSong()
        await session.refreshOnce()

        XCTAssertEqual(session.syncedLines.map(\.text), ["Old line"])
        XCTAssertEqual(lyrics.requestedIDs, ["first"])
    }

    func testSongTimingReplacesTheDefaultOnlyForThatSong() async {
        lyrics.handler = { _ in
            FetchedLyrics(
                availability: .synced,
                syncedLines: [LyricLine(timeMs: 0, text: "One"), LyricLine(timeMs: 12_000, text: "Two")],
                plainLines: [],
                timingMayBeOff: true
            )
        }
        session.lyricOffsetMs = 200
        // Songs play from 10 seconds, so line two shows only when the lyrics come earlier.
        player.result = .success(Self.track("first"))
        await session.refreshOnce()
        XCTAssertEqual(session.currentOffsetMs, 200)
        XCTAssertTrue(session.showsTimingWarning)
        XCTAssertEqual(session.position.currentLine, "One")

        session.songOffsetMs = -4_000
        XCTAssertEqual(session.position.currentLine, "Two")
        XCTAssertFalse(session.showsTimingWarning)

        player.result = .success(Self.track("second"))
        await session.refreshOnce()
        XCTAssertEqual(session.currentOffsetMs, 200)
        XCTAssertEqual(session.position.currentLine, "One")

        // The song keeps its timing when the app opens again.
        session = LyricsSessionController(connector: player, lyricsClient: lyrics)
        player.result = .success(Self.track("first"))
        await session.refreshOnce()
        XCTAssertEqual(session.songOffsetMs, -4_000)

        // Zero is a choice too. Only nil goes back to the default.
        session.lyricOffsetMs = 200
        session.songOffsetMs = 0
        XCTAssertEqual(session.currentOffsetMs, 0)
        session.songOffsetMs = nil
        XCTAssertEqual(session.currentOffsetMs, 200)
    }

    private func playFirstSong() async {
        lyrics.handler = { _ in Self.synced("Old line") }
        player.result = .success(Self.track("first"))
        await session.refreshOnce()
        XCTAssertEqual(session.position.currentLine, "Old line")
    }

    private nonisolated static func synced(_ text: String) -> FetchedLyrics {
        FetchedLyrics(
            availability: .synced,
            syncedLines: [LyricLine(timeMs: 0, text: text)],
            plainLines: []
        )
    }

    private nonisolated static func track(_ id: String) -> NowPlayingTrack {
        NowPlayingTrack(
            id: id,
            name: id,
            artist: "Artist",
            album: "Album",
            durationMs: 200_000,
            progressMs: 10_000,
            isPlaying: true
        )
    }
}

@MainActor
private final class FakePlayer: MusicConnector {
    let name = "Test Player"
    var isSignedIn = true
    var result: Result<NowPlayingTrack?, Error> = .success(nil)

    func currentlyPlaying() async throws -> NowPlayingTrack? {
        try result.get()
    }

    func signIn() async throws {}
    func signOut() {}
}

@MainActor
private final class FakeLyrics: LyricsProviding {
    var handler: @MainActor (NowPlayingTrack) async throws -> FetchedLyrics = { _ in
        FetchedLyrics(availability: .missing, syncedLines: [], plainLines: [])
    }
    private(set) var requestedIDs: [String] = []

    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics {
        requestedIDs.append(track.id)
        return try await handler(track)
    }
}
