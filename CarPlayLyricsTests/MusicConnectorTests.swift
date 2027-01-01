import XCTest
@testable import CarPlayLyrics

/// Runs the session with a made-up player, to show that it does not depend on Spotify.
@MainActor
final class MusicConnectorTests: XCTestCase {
    private var connector: OtherPlayer!
    private var session: LyricsSessionController!

    override func setUp() async throws {
        connector = OtherPlayer()
        session = LyricsSessionController(connector: connector, lyricsClient: OneLineLyrics())
    }

    func testAnotherPlayersSongShowsItsLyrics() async {
        connector.result = .success(NowPlayingTrack(
            id: "other:1",
            name: "Song",
            artist: "Artist",
            album: "Album",
            durationMs: 200_000,
            progressMs: 10_000,
            isPlaying: true
        ))

        await session.refreshOnce()

        XCTAssertEqual(session.track?.id, "other:1")
        XCTAssertEqual(session.position.currentLine, "A line")
    }

    func testResumingTheSameSongClearsPaused() async {
        var song = NowPlayingTrack(
            id: "other:1",
            name: "Song",
            artist: "Artist",
            album: "Album",
            durationMs: 200_000,
            progressMs: 10_000,
            isPlaying: true
        )
        for (isPlaying, status) in [(true, "Synced lyrics"), (false, "Paused"), (true, "Synced lyrics")] {
            song.isPlaying = isPlaying
            connector.result = .success(song)
            await session.refreshOnce()
            XCTAssertEqual(session.statusMessage, status)
        }
    }

    func testMessagesNameTheConnectedPlayer() async {
        XCTAssertEqual(session.statusMessage, "Play a song in Other Player, then start the CarPlay session.")

        connector.result = .success(nil)
        await session.refreshOnce()

        XCTAssertEqual(session.statusMessage, "Nothing is playing on Other Player.")
    }

    func testSessionWaitsWhenThePlayerAsksItTo() async {
        connector.result = .failure(OtherPlayerError(retryAfter: 60))

        await session.refreshOnce()
        await session.refreshOnce()

        XCTAssertEqual(connector.checks, 1)
        XCTAssertEqual(session.errorMessage, "Other Player failed.")
        XCTAssertTrue(session.isSignedIn)
    }

    func testRejectedSignInReturnsToTheSignedOutState() async {
        connector.result = .failure(OtherPlayerError(endsSignIn: true))
        connector.isSignedIn = false

        await session.refreshOnce()

        XCTAssertFalse(session.isSignedIn)
        XCTAssertEqual(session.errorMessage, "Other Player failed.")
    }

    func testSpotifyErrorsTellTheSessionWhatToDo() {
        XCTAssertEqual(SpotifyPlayerError.rateLimited(retryAfter: 7, quotaExceeded: false).retryAfter, 7)
        XCTAssertTrue(SpotifyPlayerError.unauthorized.endsSignIn)
        XCTAssertFalse(SpotifyPlayerError.forbidden.endsSignIn)
        XCTAssertNil(SpotifyPlayerError.http(500).retryAfter)
    }
}

private struct OtherPlayerError: ServiceError {
    var retryAfter: TimeInterval?
    var endsSignIn = false
    var errorDescription: String? { "Other Player failed." }
}

@MainActor
private final class OtherPlayer: MusicConnector {
    let name = "Other Player"
    var isSignedIn = true
    var result: Result<NowPlayingTrack?, Error> = .success(nil)
    private(set) var checks = 0

    func signIn() async throws {}
    func signOut() {}

    func currentlyPlaying() async throws -> NowPlayingTrack? {
        checks += 1
        return try result.get()
    }
}

private struct OneLineLyrics: LyricsProviding {
    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics {
        FetchedLyrics(
            availability: .synced,
            syncedLines: [LyricLine(timeMs: 0, text: "A line")],
            plainLines: []
        )
    }
}
