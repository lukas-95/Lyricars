import ActivityKit
import Foundation

/// The font size of the lyrics on the CarPlay Dashboard, in points. Smaller text leaves room for more lines.
enum LyricTextSize {
    /// The top is 26 because CarPlay had to draw 34 point text at about 26 to fit a short line.
    static let choices = Array(stride(from: 10, through: 26, by: 2))
    static let standard = 14

    /// The choice closest to any number, such as one saved by an older version.
    static func nearest(to points: Int) -> Int {
        choices.min { abs($0 - points) < abs($1 - points) } ?? standard
    }

    /// How many lyric lines to send after the current one. CarPlay shows those that fit.
    /// The biggest card leaves 88 points of height for text, and a row takes about 1.2 times the font size.
    static func upcomingLineCount(points: Int) -> Int {
        max(0, 880 / (points * 12) - 1)
    }
}

struct LyricsActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var trackName: String
        var artistName: String
        var currentLine: String
        var nextLine: String
        var isPlaying: Bool
        var status: String
        /// The status text is translated, so the card asks this instead.
        var isPaused = false
        /// Sent with each update, because the widget cannot read the app's settings without an App Group.
        var textSize = LyricTextSize.standard
        /// The lines after `currentLine`, for CarPlay.
        var upcomingLines: [String] = []
    }

    var sessionName: String
}

struct SharedLyricsSnapshot: Codable, Equatable {
    var trackName: String
    var artistName: String
    var currentLine: String
    var nextLine: String
    var isPlaying: Bool
    var status: String
    var updatedAt: Date

    static let idle = SharedLyricsSnapshot(
        trackName: "Lyricars",
        artistName: "",
        currentLine: String(localized: "Start a session on iPhone"),
        nextLine: String(localized: "Lyrics appear here while music plays"),
        isPlaying: false,
        status: String(localized: "Idle"),
        updatedAt: Date(timeIntervalSince1970: 0)
    )
}

enum SharedLyricsStore {
    private static let fileName = "lyrics-snapshot.json"

    static func save(_ snapshot: SharedLyricsSnapshot) {
        guard let url = fileURL() else { return }
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: url, options: [.atomic])
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: url.path
            )
        } catch {
            // The Live Activity does not depend on this file. The widget does.
        }
    }

    static func load() -> SharedLyricsSnapshot {
        guard let url = fileURL(),
              let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(SharedLyricsSnapshot.self, from: data)
        else {
            return .idle
        }
        return snapshot
    }

    private static func fileURL() -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroupID)?
            .appendingPathComponent(fileName)
    }
}
