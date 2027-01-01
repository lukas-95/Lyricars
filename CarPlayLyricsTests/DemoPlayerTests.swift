import XCTest
@testable import CarPlayLyrics

@MainActor
final class DemoPlayerTests: XCTestCase {
    func testScriptSkipsPausesResumesAndRepeats() {
        XCTAssertEqual(DemoConnector.track(atSecond: 39).id, "demo:1")

        let afterSkip = DemoConnector.track(atSecond: 41)
        XCTAssertEqual(afterSkip.id, "demo:2")
        XCTAssertEqual(afterSkip.progressMs, 1_000)

        let paused = DemoConnector.track(atSecond: 65)
        XCTAssertFalse(paused.isPlaying)
        XCTAssertEqual(paused.progressMs, 20_000)

        let resumed = DemoConnector.track(atSecond: 71)
        XCTAssertTrue(resumed.isPlaying)
        XCTAssertEqual(resumed.progressMs, 21_000)

        XCTAssertEqual(DemoConnector.track(atSecond: 91), DemoConnector.track(atSecond: 1))
    }

    func testLinesNameTheirSongAndTime() async throws {
        let lyrics = try await DemoLyrics().lyrics(for: DemoConnector.track(atSecond: 0))

        XCTAssertEqual(lyrics.syncedLines.count, 12)
        XCTAssertEqual(lyrics.syncedLines[2], LyricLine(timeMs: 10_000, text: "Demo song 1, line 3 at 0:10"))
    }
}
