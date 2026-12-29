import Foundation

struct CachedLyrics: Codable {
    var trackID: String
    var availability: LyricsAvailability
    var syncedLRC: String?
    var plainLyrics: String?
    var savedAt: Date
}

enum LyricsCache {
    static func load(trackID: String) -> CachedLyrics? {
        let url = fileURL(for: trackID)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CachedLyrics.self, from: data)
    }

    static func save(_ entry: CachedLyrics) {
        let url = fileURL(for: entry.trackID)
        guard let data = try? JSONEncoder().encode(entry) else { return }
        try? FileManager.default.createDirectory(at: directory(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic])
    }

    private static func directory() -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Lyrics", isDirectory: true)
    }

    private static func fileURL(for trackID: String) -> URL {
        let safe = trackID.replacingOccurrences(of: "/", with: "_")
        return directory().appendingPathComponent("\(safe).json")
    }
}
