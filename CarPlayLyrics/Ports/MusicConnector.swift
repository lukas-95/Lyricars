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

    func signIn() async throws
    func signOut()

    /// Returns `nil` when nothing is playing.
    func currentlyPlaying() async throws -> NowPlayingTrack?
}
