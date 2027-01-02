import Foundation

struct FetchedLyrics {
    var availability: LyricsAvailability
    var syncedLines: [LyricLine]
    var plainLines: [String]
    /// The lyrics may belong to another recording, so their timing may not fit.
    var timingMayBeOff = false
}

/// Everything the app needs from a lyrics service.
protocol LyricsProviding {
    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics
    /// What the iPhone already knows about the song's lyrics, without the network.
    /// `nil` means the song is new and worth looking up.
    func savedAvailability(for track: NowPlayingTrack) -> LyricsAvailability?
}

extension LyricsProviding {
    func savedAvailability(for track: NowPlayingTrack) -> LyricsAvailability? { nil }
}
