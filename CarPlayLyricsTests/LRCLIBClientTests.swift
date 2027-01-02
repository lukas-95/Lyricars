import XCTest
@testable import CarPlayLyrics

final class LRCLIBClientTests: XCTestCase {
    private let client = LRCLIBClient()

    override func tearDown() {
        StubURLProtocol.uninstall()
        super.tearDown()
    }

    /// Lyrics are cached by track ID, so each test needs its own.
    private func makeTrack(
        name: String = "Song & Dance",
        artist: String = "Artist",
        album: String = "Album"
    ) -> NowPlayingTrack {
        NowPlayingTrack(
            id: "test-\(UUID().uuidString)",
            name: name,
            artist: artist,
            album: album,
            durationMs: 180_400,
            progressMs: 0,
            isPlaying: true
        )
    }

    func testExactMatchReturnsSyncedLyricsAndCachesThem() async throws {
        StubURLProtocol.install { _ in
            .init(200, #"{"duration":180,"syncedLyrics":"[00:01.00] One\n[00:02.00] Two","plainLyrics":"One\nTwo"}"#)
        }
        let track = makeTrack()

        let first = try await client.lyrics(for: track)
        let second = try await client.lyrics(for: track)

        XCTAssertEqual(first.availability, .synced)
        XCTAssertEqual(first.syncedLines, [
            LyricLine(timeMs: 1_000, text: "One"),
            LyricLine(timeMs: 2_000, text: "Two")
        ])
        XCTAssertEqual(second.syncedLines, first.syncedLines)
        XCTAssertEqual(StubURLProtocol.requests.count, 1, "The second lookup should use the cache")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.path(), "/api/get")
        XCTAssertEqual(request.queryFields, [
            "track_name": "Song & Dance",
            "artist_name": "Artist",
            "album_name": "Album",
            "duration": "180"
        ])
    }

    func testSearchPicksSyncedLyricsOfTheRightLength() async throws {
        StubURLProtocol.install { request in
            guard request.url?.path() == "/api/search" else { return .init(404) }
            return .init(200, """
            [
              {"duration": 240, "syncedLyrics": "[00:01.00] Wrong version"},
              {"duration": 180, "plainLyrics": "Right length, no timing"},
              {"duration": 181, "syncedLyrics": "[00:01.00] Right version"}
            ]
            """)
        }

        let lyrics = try await client.lyrics(for: makeTrack())

        XCTAssertEqual(lyrics.availability, .synced)
        XCTAssertEqual(lyrics.syncedLines.map(\.text), ["Right version"])
        XCTAssertEqual(StubURLProtocol.requests.compactMap { $0.url?.path() }, ["/api/get", "/api/search"])
    }

    func testSearchWithOnlyOtherVersionsFindsNoLyrics() async throws {
        StubURLProtocol.install { request in
            guard request.url?.path() == "/api/search" else { return .init(404) }
            return .init(200, #"[{"duration": 240, "syncedLyrics": "[00:01.00] Wrong version"}]"#)
        }

        let lyrics = try await client.lyrics(for: makeTrack())

        XCTAssertEqual(lyrics.availability, .missing)
        XCTAssertTrue(lyrics.syncedLines.isEmpty)
    }

    func testSongWithGuestsIsFoundByItsTitleAndMainArtist() async throws {
        StubURLProtocol.install { request in
            guard request.url?.path() == "/api/search" else { return .init(404) }
            guard request.queryFields == ["track_name": "Geme Baixo", "artist_name": "MC Jvila"] else {
                return .init(200, "[]")
            }
            return .init(200, """
            [
              {"trackName": "Geme Baixo", "artistName": "Someone Else", "duration": 180,
               "syncedLyrics": "[00:01.00] Wrong artist"},
              {"trackName": "Geme Baixo (Remix)", "artistName": "MC Jvila", "duration": 180,
               "syncedLyrics": "[00:01.00] Wrong version"},
              {"trackName": "GEME BAIXO (feat. Galdino)", "artistName": "Mc Jvila, Menor MC", "duration": 181,
               "syncedLyrics": "[00:01.00] Right song"}
            ]
            """)
        }

        let lyrics = try await client.lyrics(for: makeTrack(
            name: "Geme Baixo (feat. DJ JOAO PEREIRA, Galdino & Honaiser)",
            artist: "MC Jvila, Menor MC, DJ Dael & G.A"
        ))

        XCTAssertEqual(lyrics.syncedLines.map(\.text), ["Right song"])
        XCTAssertFalse(lyrics.timingMayBeOff)
    }

    func testLastSearchAcceptsOtherBracketsAndOneSharedArtist() async throws {
        StubURLProtocol.install { request in
            guard request.url?.path() == "/api/search" else { return .init(404) }
            guard request.queryFields == ["track_name": #"Os "Loco" Lá Da Fronteira"#] else { return .init(200, "[]") }
            return .init(200, """
            [
              {"trackName": "Os Loco Lá da Fronteira", "artistName": "Someone Else", "duration": 180.4,
               "syncedLyrics": "[00:01.00] Wrong artist"},
              {"trackName": "Os Loco Lá da Fronteira", "artistName": "César Oliveira & Rogério Melo", "duration": 182,
               "syncedLyrics": "[00:01.00] Wrong length"},
              {"trackName": "Os “Loco” La da Fronteira (Ao Vivo)", "artistName": "Cezar Oliveira & Rogério Melo",
               "duration": 180, "syncedLyrics": "[00:01.00] Right song"}
            ]
            """)
        }

        let lyrics = try await client.lyrics(for: makeTrack(
            name: #"Os "Loco" Lá Da Fronteira (Rancheira)"#,
            artist: "César Oliveira & Rogério Melo"
        ))

        XCTAssertEqual(lyrics.syncedLines.map(\.text), ["Right song"])
        XCTAssertTrue(lyrics.timingMayBeOff)
    }

    func testMissesOfAnOlderSearchCountAsNew() {
        let track = makeTrack()
        LyricsCache.save(CachedLyrics(
            trackID: track.id, availability: .missing, syncedLRC: nil, plainLyrics: nil, savedAt: Date()
        ))
        XCTAssertNil(client.savedAvailability(for: track))
    }

    func testGuestsAreRemovedButVersionsStay() {
        XCTAssertEqual(SongName.withoutGuests("Aquecimento Toda Hora (feat. MC Marcelly)"), "Aquecimento Toda Hora")
        XCTAssertEqual(SongName.withoutGuests("Song (feat. Guest) [Remix]"), "Song [Remix]")
        XCTAssertEqual(SongName.withoutGuests("Song ft. Guest"), "Song")
        XCTAssertEqual(SongName.withoutGuests("Evidências (Ao Vivo)"), "Evidências (Ao Vivo)")
        XCTAssertEqual(SongName.mainArtist("DENNIS, LUDMILLA, Mc Gorran & Mc Nito"), "DENNIS")
        XCTAssertEqual(SongName.mainArtist("Artist"), "Artist")
    }

    func testSongWithoutLyricsIsLookedUpAgain() async throws {
        let track = makeTrack()
        StubURLProtocol.install { request in
            request.url?.path() == "/api/search" ? .init(200, "[]") : .init(404)
        }
        let first = try await client.lyrics(for: track)
        XCTAssertEqual(first.availability, .missing)
        XCTAssertEqual(client.savedAvailability(for: track), .missing)

        // Older versions of the app saved the miss for good.
        LyricsCache.save(CachedLyrics(
            trackID: track.id, availability: .missing, syncedLRC: nil, plainLyrics: nil, savedAt: .distantPast
        ))
        XCTAssertNil(client.savedAvailability(for: track), "An old miss counts as new")
        StubURLProtocol.install { _ in .init(200, #"{"duration":180,"syncedLyrics":"[00:01.00] Added later"}"#) }
        let second = try await client.lyrics(for: track)
        XCTAssertEqual(second.syncedLines.map(\.text), ["Added later"])
    }

    func testUntimedLyricsArePlainOnly() async throws {
        StubURLProtocol.install { _ in .init(200, #"{"syncedLyrics":"","plainLyrics":"One\n\nTwo"}"#) }

        let lyrics = try await client.lyrics(for: makeTrack())

        XCTAssertEqual(lyrics.availability, .plainOnly)
        XCTAssertEqual(lyrics.plainLines, ["One", "Two"])
    }

    func testInstrumentalTrack() async throws {
        StubURLProtocol.install { _ in .init(200, #"{"instrumental":true,"syncedLyrics":null,"plainLyrics":null}"#) }

        let lyrics = try await client.lyrics(for: makeTrack())

        XCTAssertEqual(lyrics.availability, .instrumental)
    }
}
