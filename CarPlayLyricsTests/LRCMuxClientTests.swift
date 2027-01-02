import XCTest
@testable import CarPlayLyrics

final class LRCMuxClientTests: XCTestCase {
    private let client = LRCLIBClient(fallback: LRCMuxClient())
    private let track = NowPlayingTrack(
        id: "test-\(UUID().uuidString)",
        name: "Castelhana",
        artist: "Wilson Paim",
        album: "Album",
        durationMs: 196_600,
        progressMs: 0,
        isPlaying: true
    )

    override func tearDown() {
        StubURLProtocol.uninstall()
        super.tearDown()
    }

    /// LRCLIB has nothing, and LRCMux gives this answer.
    private func install(_ answer: StubURLProtocol.Response) {
        StubURLProtocol.install { request in
            if request.url?.host == "api.lrcmux.dev" { return answer }
            return request.url?.path() == "/api/search" ? .init(200, "[]") : .init(404)
        }
    }

    private func found(duration: Int) -> StubURLProtocol.Response {
        .init(200, """
        {"id": 0, "trackName": "CASTELHANA", "artistName": "Wilson Paim", "duration": \(duration),
         "instrumental": false, "plainLyrics": "One", "syncedLyrics": "[00:17.26]One"}
        """)
    }

    func testSongMissingInLRCLIBComesFromLRCMux() async throws {
        install(found(duration: 196))

        let lyrics = try await client.lyrics(for: track)

        XCTAssertEqual(lyrics.syncedLines, [LyricLine(timeMs: 17_260, text: "One")])
        XCTAssertEqual(StubURLProtocol.requests.last?.queryFields, [
            "track_name": "Castelhana", "artist_name": "Wilson Paim", "duration": "196"
        ])
    }

    func testAnotherVersionIsRefused() async throws {
        install(found(duration: 204))

        let lyrics = try await client.lyrics(for: track)

        XCTAssertEqual(lyrics.availability, .missing)
        XCTAssertEqual(client.savedAvailability(for: track), .missing)
    }

    func testFailureIsNotRememberedAsAMiss() async throws {
        install(.init(503))

        let lyrics = try await client.lyrics(for: track)

        XCTAssertEqual(lyrics.availability, .missing)
        XCTAssertNil(client.savedAvailability(for: track))
    }

    func testLRCMuxIsNotAskedWhenLRCLIBHasTheSong() async throws {
        StubURLProtocol.install { _ in .init(200, #"{"duration":196,"syncedLyrics":"[00:01.00] One"}"#) }

        _ = try await client.lyrics(for: track)

        XCTAssertEqual(StubURLProtocol.requests.compactMap { $0.url?.host }, ["lrclib.net"])
    }
}
