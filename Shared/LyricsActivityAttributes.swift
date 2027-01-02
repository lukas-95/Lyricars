import ActivityKit
import Foundation

/// How big the lyrics are on the CarPlay Dashboard. Smaller text leaves room for more lines.
enum LyricTextSize: String, Codable, CaseIterable {
    case extraSmall
    case small
    case medium
    case large
    case extraLarge

    var points: Double {
        switch self {
        case .extraSmall: return 11
        case .small: return 14
        case .medium: return 18
        case .large: return 24
        case .extraLarge: return 34
        }
    }

    /// The most rows of text that fit in the CarPlay card at this size.
    var rows: Int {
        switch self {
        case .extraSmall: return 6
        case .small: return 5
        case .medium: return 4
        case .large: return 3
        case .extraLarge: return 2
        }
    }

    /// How many lyric lines to send after the current one. CarPlay shows those that fit.
    var upcomingLineCount: Int { rows - 1 }

    var label: String {
        switch self {
        case .extraSmall: return "XS"
        case .small: return "S"
        case .medium: return "M"
        case .large: return "L"
        case .extraLarge: return "XL"
        }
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
        /// Sent with each update, because the widget cannot read the app's settings without an App Group.
        var textSize: LyricTextSize = .medium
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
        currentLine: "Start a session on iPhone",
        nextLine: "Lyrics appear here while music plays",
        isPlaying: false,
        status: "Idle",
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
