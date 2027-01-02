import Foundation

struct FetchedLyrics {
    var availability: LyricsAvailability
    var syncedLines: [LyricLine]
    var plainLines: [String]
}

/// Everything the app needs from a lyrics service.
protocol LyricsProviding {
    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics
    /// Whether the song's lyrics are on the iPhone already, so no network is needed.
    func hasSavedLyrics(for track: NowPlayingTrack) -> Bool
}

extension LyricsProviding {
    func hasSavedLyrics(for track: NowPlayingTrack) -> Bool { false }
}
