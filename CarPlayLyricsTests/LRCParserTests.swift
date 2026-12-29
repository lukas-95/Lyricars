import XCTest
@testable import CarPlayLyrics

final class LRCParserTests: XCTestCase {
    func testParsesMinuteSecondAndFraction() {
        let parsed = LRCParser.parse("""
        [00:17.12] I feel your breath
        [01:02.5] upon my neck
        [02:03] The clock won't stop
        """)

        XCTAssertEqual(parsed.lines.count, 3)
        XCTAssertEqual(parsed.lines[0], LyricLine(timeMs: 17_120, text: "I feel your breath"))
        XCTAssertEqual(parsed.lines[1], LyricLine(timeMs: 62_500, text: "upon my neck"))
        XCTAssertEqual(parsed.lines[2], LyricLine(timeMs: 123_000, text: "The clock won't stop"))
    }

    func testParsesMillisecondFractionAndRepeatedTimestamps() {
        let parsed = LRCParser.parse("[00:10.250][00:12.250] Same line twice")
        XCTAssertEqual(parsed.lines.map(\.timeMs), [10_250, 12_250])
        XCTAssertEqual(parsed.lines.map(\.text), ["Same line twice", "Same line twice"])
    }

    func testIgnoresMetadataAndAppliesOffset() {
        let parsed = LRCParser.parse("""
        [ar:Borislav Slavov]
        [ti:I Want to Live]
        [al:Baldur's Gate 3]
        [offset:500]
        [00:10.00] First line
        [00:12.00]
        """)

        XCTAssertEqual(parsed.offsetMs, 500)
        XCTAssertEqual(parsed.lines.count, 2)
        XCTAssertEqual(parsed.lines[0].timeMs, 10_500)
        XCTAssertEqual(parsed.lines[0].text, "First line")
        XCTAssertEqual(parsed.lines[1].timeMs, 12_500)
        XCTAssertEqual(parsed.lines[1].text, "")
    }

    func testSortsOutOfOrderLinesAndSkipsBlankInput() {
        let parsed = LRCParser.parse("""
        [00:20.00] Later

        [00:05.00] Earlier
        not a lyric line
        """)
        XCTAssertEqual(parsed.lines.map(\.text), ["Earlier", "Later"])
    }

    func testNegativeOffsetDoesNotGoBelowZero() {
        let parsed = LRCParser.parse("""
        [offset:-800]
        [00:00.20] Too early
        """)
        XCTAssertEqual(parsed.lines.first?.timeMs, 0)
    }

    func testPlainLinesDropEmptyRows() {
        let lines = LRCParser.plainLines(from: "Hello\n\n  World  \n")
        XCTAssertEqual(lines, ["Hello", "World"])
    }
}
