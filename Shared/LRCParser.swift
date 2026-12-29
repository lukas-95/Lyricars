import Foundation

enum LRCParser {
    /// Parses LRC text into time-ordered lyric lines.
    /// Supports `[mm:ss]`, `[mm:ss.xx]`, `[mm:ss.xxx]`, repeated timestamps on one line,
    /// metadata tags, and an optional `[offset:±milliseconds]` tag.
    static func parse(_ raw: String) -> ParsedLyrics {
        let normalized = raw.replacingOccurrences(of: "\u{FEFF}", with: "")
        var offsetMs = 0
        var collected: [LyricLine] = []

        for rawLine in normalized.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }

            if let offset = parseOffset(line) {
                offsetMs = offset
                continue
            }

            let stamps = timestamps(in: line)
            if stamps.isEmpty { continue }

            let text = lyricText(from: line)
            for stamp in stamps {
                collected.append(LyricLine(timeMs: max(0, stamp + offsetMs), text: text))
            }
        }

        collected.sort { lhs, rhs in
            if lhs.timeMs == rhs.timeMs { return lhs.text < rhs.text }
            return lhs.timeMs < rhs.timeMs
        }

        return ParsedLyrics(lines: collected, offsetMs: offsetMs)
    }

    static func plainLines(from raw: String) -> [String] {
        raw.replacingOccurrences(of: "\u{FEFF}", with: "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func parseOffset(_ line: String) -> Int? {
        let pattern = #"^\[offset:\s*([+-]?\d+)\s*\]$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        guard let match = regex.firstMatch(in: line, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: line)
        else {
            return nil
        }
        return Int(line[valueRange])
    }

    private static func timestamps(in line: String) -> [Int] {
        let pattern = #"\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        let matches = regex.matches(in: line, options: [], range: range)
        return matches.compactMap { match in
            guard
                let minuteRange = Range(match.range(at: 1), in: line),
                let secondRange = Range(match.range(at: 2), in: line),
                let minutes = Int(line[minuteRange]),
                let seconds = Int(line[secondRange]),
                seconds < 60
            else {
                return nil
            }
            var fractionMs = 0
            if match.range(at: 3).location != NSNotFound,
               let fractionRange = Range(match.range(at: 3), in: line) {
                fractionMs = milliseconds(fromFraction: String(line[fractionRange]))
            }
            return ((minutes * 60) + seconds) * 1000 + fractionMs
        }
    }

    private static func milliseconds(fromFraction fraction: String) -> Int {
        switch fraction.count {
        case 1:
            return (Int(fraction) ?? 0) * 100
        case 2:
            return (Int(fraction) ?? 0) * 10
        default:
            let clipped = String(fraction.prefix(3))
            return Int(clipped) ?? 0
        }
    }

    private static func lyricText(from line: String) -> String {
        let pattern = #"\[[^\]]*\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return line.trimmingCharacters(in: .whitespaces)
        }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        let stripped = regex.stringByReplacingMatches(in: line, options: [], range: range, withTemplate: "")
        return stripped.trimmingCharacters(in: .whitespaces)
    }
}
