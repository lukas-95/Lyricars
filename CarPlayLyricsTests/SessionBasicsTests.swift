import XCTest
@testable import CarPlayLyrics

@MainActor
final class SessionBasicsTests: XCTestCase {
    private var account: SpotifyTestAccount!

    override func setUp() async throws {
        account = SpotifyTestAccount()
    }

    override func tearDown() async throws {
        StubURLProtocol.uninstall()
        account.restore()
    }

    private func makeController() -> LyricsSessionController {
        let controller = LyricsSessionController(connector: SpotifyConnector(), lyricsClient: LRCLIBClient())
        controller.lyricOffsetMs = 0
        return controller
    }

    /// Spotify reports one song, two seconds in, and LRCLIB has synced lyrics for it.
    private func installSong(isPlaying: Bool, acceptedToken: String = "old-access") {
        let trackID = "test-\(UUID().uuidString)"
        StubURLProtocol.install { request in
            switch request.url?.host {
            case "accounts.spotify.com":
                return .init(200, #"{"access_token":"new-access","expires_in":3600}"#)
            case "api.spotify.com":
                guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(acceptedToken)" else {
                    return .init(401)
                }
                return .init(200, """
                {"is_playing": \(isPlaying), "progress_ms": 2000, "item": {
                  "id": "\(trackID)", "type": "track", "name": "Song", "duration_ms": 900000,
                  "artists": [{"name": "One"}, {"name": "Two"}], "album": {"name": "Album"}}}
                """)
            case "lrclib.net":
                // The second line is ten minutes away, so a slow test run cannot reach it.
                return .init(200, #"{"syncedLyrics":"[00:01.00] First\n[10:00.00] Second"}"#)
            default:
                return nil
            }
        }
    }

    func testSessionDoesNotStartWhenSignedOut() async {
        StubURLProtocol.install { _ in nil }
        let controller = makeController()

        await controller.startSession()

        XCTAssertFalse(controller.isSignedIn)
        XCTAssertFalse(controller.isSessionActive)
        XCTAssertEqual(controller.errorMessage, "Sign in to Spotify first.")
    }

    func testPlayingSongShowsTheCurrentAndNextLine() async {
        account.signIn()
        installSong(isPlaying: true)
        let controller = makeController()

        await controller.refreshOnce()

        XCTAssertNil(controller.errorMessage)
        XCTAssertEqual(controller.track?.name, "Song")
        XCTAssertEqual(controller.track?.artist, "One, Two")
        XCTAssertEqual(controller.position.currentLine, "First")
        XCTAssertEqual(controller.position.nextLine, "Second")
        XCTAssertEqual(controller.statusMessage, "Synced lyrics")
    }

    func testPausedSongKeepsItsLineAndSaysPaused() async {
        account.signIn()
        installSong(isPlaying: false)
        let controller = makeController()

        await controller.refreshOnce()

        XCTAssertEqual(controller.position.currentLine, "First")
        XCTAssertEqual(controller.statusMessage, "Paused")
    }

    func testNothingPlayingShowsNoLyrics() async {
        account.signIn()
        StubURLProtocol.install { _ in .init(204) }
        let controller = makeController()

        await controller.refreshOnce()

        XCTAssertNil(controller.track)
        XCTAssertEqual(controller.position, .empty)
        XCTAssertEqual(controller.statusMessage, "Nothing is playing on Spotify.")
    }

    func testRejectedTokenIsRefreshedAndTheSongStillLoads() async {
        account.signIn()
        installSong(isPlaying: true, acceptedToken: "new-access")
        let controller = makeController()

        await controller.refreshOnce()

        XCTAssertNil(controller.errorMessage)
        XCTAssertEqual(controller.track?.name, "Song")
        XCTAssertEqual(KeychainStore.get(account: "accessToken"), "new-access")
    }

    func testChosenTextSizeIsRemembered() {
        let saved = SettingsStore.textSize
        defer { SettingsStore.textSize = saved }

        makeController().textSize = 10
        XCTAssertEqual(makeController().textSize, 10)

        makeController().textSize = 20
        XCTAssertEqual(makeController().textSize, 20)

        SettingsStore.textSize = 200
        XCTAssertEqual(makeController().textSize, 26)
        SettingsStore.textSize = 25
        XCTAssertEqual(LyricTextSize.choices.contains(makeController().textSize), true)
    }

    func testSignOutClearsTheSongAndTheTokens() async {
        account.signIn()
        installSong(isPlaying: true)
        let controller = makeController()
        await controller.refreshOnce()
        XCTAssertNotNil(controller.track)

        controller.signOut()

        XCTAssertFalse(controller.isSignedIn)
        XCTAssertNil(controller.track)
        XCTAssertTrue(controller.syncedLines.isEmpty)
        XCTAssertNil(KeychainStore.get(account: "refreshToken"))
    }
}
