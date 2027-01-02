import Foundation

struct LyricLine: Equatable, Hashable, Codable, Sendable {
    var timeMs: Int
    var text: String
}

struct ParsedLyrics: Equatable, Sendable {
    var lines: [LyricLine]
    var offsetMs: Int
}

enum LyricsAvailability: String, Codable, Equatable, Sendable {
    case synced
    case plainOnly
    case instrumental
    case missing
}

struct LyricPosition: Equatable, Sendable {
    /// Index of the line currently being sung. `nil` before the first timestamp.
    var currentIndex: Int?
    var currentLine: String
    var nextLine: String

    static let empty = LyricPosition(currentIndex: nil, currentLine: "", nextLine: "")
}

struct PlaybackClock: Equatable, Sendable {
    var progressMs: Int
    var durationMs: Int
    var isPlaying: Bool
    var capturedAt: Date
    /// Positive values delay the lyrics (use this when lines appear too early).
    var lyricOffsetMs: Int

    func estimatedProgressMs(at date: Date) -> Int {
        var progress = progressMs
        if isPlaying {
            let elapsedMs = Int((date.timeIntervalSince(capturedAt) * 1000).rounded())
            progress += max(0, elapsedMs)
        }
        if durationMs > 0 {
            progress = min(progress, durationMs)
        }
        progress -= lyricOffsetMs
        return max(0, progress)
    }
}

enum LyricSync {
    /// Picks the current and next lyric line for a playback position.
    /// A line becomes current at its timestamp and stays current until the next timestamp.
    static func position(lines: [LyricLine], progressMs: Int) -> LyricPosition {
        guard !lines.isEmpty else { return .empty }

        if progressMs < lines[0].timeMs {
            return LyricPosition(
                currentIndex: nil,
                currentLine: "",
                nextLine: displayText(lines[0].text)
            )
        }

        var index = 0
        for (candidate, line) in lines.enumerated() {
            if line.timeMs <= progressMs {
                index = candidate
            } else {
                break
            }
        }

        let nextIndex = index + 1
        let nextText = nextIndex < lines.count ? displayText(lines[nextIndex].text) : ""
        return LyricPosition(
            currentIndex: index,
            currentLine: displayText(lines[index].text),
            nextLine: nextText
        )
    }

    /// The sung lines after the current one. Before the first timestamp the first line counts as current,
    /// because that is the line shown. Long lines are cut, since iOS limits a Live Activity update to 4 KB.
    static func upcomingLines(in lines: [LyricLine], after currentIndex: Int?, limit: Int) -> [String] {
        lines.dropFirst((currentIndex ?? 0) + 1)
            .lazy
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(limit)
            .map { String($0.prefix(120)) }
    }

    static func displayText(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "♪" : trimmed
    }
}
