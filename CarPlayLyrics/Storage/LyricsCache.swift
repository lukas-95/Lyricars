import Foundation

struct CachedLyrics: Codable {
    var trackID: String
    var availability: LyricsAvailability
    var syncedLRC: String?
    var plainLyrics: String?
    var savedAt: Date
    /// Which search found nothing, for songs without lyrics.
    var searchVersion: Int?
    /// Missing in songs saved by older versions.
    var timingMayBeOff: Bool?
}

/// Lyrics saved on the iPhone, so songs play with lyrics without internet.
enum LyricsCache {
    /// About 30 MB of lyrics. The songs not played for the longest time go first.
    private static let songLimit = 5_000

    static func load(trackID: String) -> CachedLyrics? {
        let url = fileURL(for: trackID)
        guard let data = try? Data(contentsOf: url) else { return nil }
        // Marks the song as recently used for `tidy`.
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return try? JSONDecoder().decode(CachedLyrics.self, from: data)
    }

    static func save(_ entry: CachedLyrics) {
        guard let data = try? JSONEncoder().encode(entry) else { return }
        try? data.write(to: fileURL(for: entry.trackID), options: [.atomic])
    }

    static func deleteAll() {
        tidy(directory, keeping: 0)
    }

    static func sizeInBytes() -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey]
        )) ?? []
        return files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }

    static func tidy() {
        tidy(directory, keeping: songLimit)
    }

    static func tidy(_ folder: URL, keeping limit: Int) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        guard files.count > limit else { return }
        let newestFirst = files
            .map { (url: $0, used: (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) }
            .sorted { $0.used > $1.used }
        for file in newestFirst.dropFirst(limit) {
            try? FileManager.default.removeItem(at: file.url)
        }
    }

    /// iOS empties the Caches folder when space is low, which could happen in the middle of a trip.
    /// Application Support stays until the app is deleted.
    private static let directory: URL = {
        let files = FileManager.default
        let base = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var folder = base.appendingPathComponent("Lyrics", isDirectory: true)
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        // The lyrics can be downloaded again, so they do not belong in an iCloud backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)

        // Older versions saved lyrics in Caches.
        let old = files.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lyrics", isDirectory: true)
        for file in (try? files.contentsOfDirectory(at: old, includingPropertiesForKeys: nil)) ?? [] {
            try? files.moveItem(at: file, to: folder.appendingPathComponent(file.lastPathComponent))
        }
        try? files.removeItem(at: old)
        return folder
    }()

    private static func fileURL(for trackID: String) -> URL {
        let safe = trackID.replacingOccurrences(of: "/", with: "_")
        return directory.appendingPathComponent("\(safe).json")
    }
}
