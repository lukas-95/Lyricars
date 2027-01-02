import XCTest
@testable import CarPlayLyrics

final class LyricSyncTests: XCTestCase {
    private let lines = [
        LyricLine(timeMs: 1_000, text: "First"),
        LyricLine(timeMs: 4_000, text: "Second"),
        LyricLine(timeMs: 8_000, text: "Third")
    ]

    func testBeforeFirstLineShowsUpcomingLineAsNext() {
        let position = LyricSync.position(lines: lines, progressMs: 200)
        XCTAssertNil(position.currentIndex)
        XCTAssertEqual(position.currentLine, "")
        XCTAssertEqual(position.nextLine, "First")
    }

    func testLineBecomesCurrentAtItsTimestamp() {
        let position = LyricSync.position(lines: lines, progressMs: 1_000)
        XCTAssertEqual(position.currentIndex, 0)
        XCTAssertEqual(position.currentLine, "First")
        XCTAssertEqual(position.nextLine, "Second")
    }

    func testHoldsLineUntilTheNextTimestamp() {
        let position = LyricSync.position(lines: lines, progressMs: 3_999)
        XCTAssertEqual(position.currentLine, "First")
        XCTAssertEqual(position.nextLine, "Second")
    }

    func testAdvancesOnTheNextTimestamp() {
        let position = LyricSync.position(lines: lines, progressMs: 4_000)
        XCTAssertEqual(position.currentIndex, 1)
        XCTAssertEqual(position.currentLine, "Second")
        XCTAssertEqual(position.nextLine, "Third")
    }

    func testLastLineHasNoNextLine() {
        let position = LyricSync.position(lines: lines, progressMs: 12_000)
        XCTAssertEqual(position.currentLine, "Third")
        XCTAssertEqual(position.nextLine, "")
    }

    func testEmptyTimestampDisplaysAsMusicalNote() {
        let position = LyricSync.position(
            lines: [LyricLine(timeMs: 0, text: "   "), LyricLine(timeMs: 2_000, text: "Sung")],
            progressMs: 500
        )
        XCTAssertEqual(position.currentLine, "♪")
        XCTAssertEqual(position.nextLine, "Sung")
    }

    func testUpcomingLinesFollowTheCurrentLineAndSkipBlanks() {
        let song = lines + [LyricLine(timeMs: 9_000, text: " "), LyricLine(timeMs: 10_000, text: "Fourth")]

        XCTAssertEqual(LyricSync.upcomingLines(in: song, after: 0, limit: 5), ["Second", "Third", "Fourth"])
        XCTAssertEqual(LyricSync.upcomingLines(in: song, after: 0, limit: 1), ["Second"])
        XCTAssertEqual(LyricSync.upcomingLines(in: song, after: 4, limit: 5), [])
        // Before the song's first line, that line is already on screen.
        XCTAssertEqual(LyricSync.upcomingLines(in: song, after: nil, limit: 1), ["Second"])
        XCTAssertEqual(LyricSync.upcomingLines(in: [], after: nil, limit: 5), [])
    }

    func testSmallerTextShowsMoreLines() {
        let counts = LyricTextSize.choices.map(LyricTextSize.upcomingLineCount)
        XCTAssertEqual(LyricTextSize.choices, [10, 12, 14, 16, 18, 20, 22, 24, 26])
        XCTAssertEqual(counts, [6, 5, 4, 3, 3, 2, 2, 2, 1])
    }

    func testClockInterpolatesOnlyWhilePlaying() {
        let captured = Date(timeIntervalSince1970: 1_000)
        let playing = PlaybackClock(
            progressMs: 10_000,
            durationMs: 30_000,
            isPlaying: true,
            capturedAt: captured,
            lyricOffsetMs: 0
        )
        let paused = PlaybackClock(
            progressMs: 10_000,
            durationMs: 30_000,
            isPlaying: false,
            capturedAt: captured,
            lyricOffsetMs: 0
        )

        XCTAssertEqual(playing.estimatedProgressMs(at: captured.addingTimeInterval(1.5)), 11_500)
        XCTAssertEqual(paused.estimatedProgressMs(at: captured.addingTimeInterval(1.5)), 10_000)
    }

    func testClockClampsToDurationAndAppliesOffset() {
        let captured = Date(timeIntervalSince1970: 50)
        let clock = PlaybackClock(
            progressMs: 9_500,
            durationMs: 10_000,
            isPlaying: true,
            capturedAt: captured,
            lyricOffsetMs: 400
        )
        XCTAssertEqual(clock.estimatedProgressMs(at: captured.addingTimeInterval(2)), 9_600)
    }

    func testOffsetChangesWhichLineIsCurrent() {
        let captured = Date(timeIntervalSince1970: 0)
        let clock = PlaybackClock(
            progressMs: 4_100,
            durationMs: 20_000,
            isPlaying: false,
            capturedAt: captured,
            lyricOffsetMs: 200
        )
        let progress = clock.estimatedProgressMs(at: captured)
        let position = LyricSync.position(lines: lines, progressMs: progress)
        XCTAssertEqual(progress, 3_900)
        XCTAssertEqual(position.currentLine, "First")
        XCTAssertEqual(position.nextLine, "Second")
    }

    func testEmptyLyricsReturnEmptyPosition() {
        XCTAssertEqual(LyricSync.position(lines: [], progressMs: 1_000), .empty)
    }
}
