import Foundation

struct FetchedLyrics {
    var availability: LyricsAvailability
    var syncedLines: [LyricLine]
    var plainLines: [String]
}

/// Everything the app needs from a lyrics service.
protocol LyricsProviding {
    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics
}
