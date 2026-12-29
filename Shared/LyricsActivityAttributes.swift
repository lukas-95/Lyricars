import ActivityKit
import Foundation

struct LyricsActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var trackName: String
        var artistName: String
        var currentLine: String
        var nextLine: String
        var isPlaying: Bool
        var status: String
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
        trackName: "CarPlay Lyrics",
        artistName: "",
        currentLine: "Start a session on iPhone",
        nextLine: "Lyrics appear here while Spotify plays",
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
