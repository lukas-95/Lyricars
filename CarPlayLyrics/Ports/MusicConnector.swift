import Foundation

/// The song a music player reports, whichever player it is.
struct NowPlayingTrack: Equatable {
    /// Lyrics are cached by this ID, so it must not clash with another connector's IDs.
    /// Spotify uses its bare track ID. New connectors should add a prefix, such as `apple:123`.
    var id: String
    var name: String
    var artist: String
    var album: String
    var durationMs: Int
    var progressMs: Int
    var isPlaying: Bool
}

/// Everything the app needs from a music player. To support another player, write one type
/// that conforms to this and pass it to the session in `CarPlayLyricsApp`.
@MainActor
protocol MusicConnector {
    /// The player's name as people know it, used in on-screen text.
    var name: String { get }
    var isSignedIn: Bool { get }
    /// Seconds between checks for a player that answers without the network.
    /// `nil` uses the slower pace that suits a web service.
    var pollInterval: TimeInterval? { get }
    /// Whether the person has to enter a Client ID in Settings before signing in.
    var needsClientID: Bool { get }

    /// Whether `downloadedSongs()` works with this player.
    var canListDownloads: Bool { get }

    func signIn() async throws
    func signOut()

    /// Returns `nil` when nothing is playing.
    func currentlyPlaying() async throws -> NowPlayingTrack?

    /// The songs that play without internet. Their IDs must match those of `currentlyPlaying()`.
    func downloadedSongs() async -> [NowPlayingTrack]
}

extension MusicConnector {
    var pollInterval: TimeInterval? { nil }
    var needsClientID: Bool { false }
    var canListDownloads: Bool { false }
    func downloadedSongs() async -> [NowPlayingTrack] { [] }
}
