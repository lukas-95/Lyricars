import Foundation

/// Connects the app to Spotify.
@MainActor
final class SpotifyConnector: MusicConnector {
    let name = "Spotify"
    let needsClientID = true

    private let auth: SpotifyAuth
    private let player: SpotifyPlayerClient

    init() {
        let auth = SpotifyAuth()
        self.auth = auth
        player = SpotifyPlayerClient(auth: auth)
    }

    var isSignedIn: Bool { auth.isSignedIn }

    func signIn() async throws {
        try await auth.signIn()
    }

    func signOut() {
        auth.signOut()
    }

    func currentlyPlaying() async throws -> NowPlayingTrack? {
        try await player.currentlyPlaying()
    }
}

extension SpotifyPlayerError: ServiceError {
    var retryAfter: TimeInterval? {
        guard case .rateLimited(let seconds, _) = self else { return nil }
        return seconds
    }

    var endsSignIn: Bool {
        guard case .unauthorized = self else { return false }
        return true
    }
}
