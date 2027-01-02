import Foundation
import MediaPlayer

enum AppleMusicError: ServiceError {
    case accessRefused

    var endsSignIn: Bool { true }

    var errorDescription: String? {
        "Allow Lyricars to use Apple Music in iPhone Settings → Apps → Lyricars → Media & Apple Music."
    }
}

/// Reads what the iPhone's Music app is playing. It needs no account, Client ID or network.
/// It never plays, pauses or skips anything.
@MainActor
final class AppleMusicConnector: MusicConnector {
    private static let signedOutKey = "appleMusicSignedOut"

    let name = "Apple Music"
    /// The iPhone answers at once, so check often: a skip or a pause shows sooner.
    let pollInterval: TimeInterval? = 0.5

    /// iOS keeps the permission, so signing out is only remembered here.
    var isSignedIn: Bool {
        MPMediaLibrary.authorizationStatus() == .authorized
            && !UserDefaults.standard.bool(forKey: Self.signedOutKey)
    }

    func signIn() async throws {
        let status = await withCheckedContinuation { continuation in
            // iOS may answer on any thread.
            MPMediaLibrary.requestAuthorization { @Sendable status in continuation.resume(returning: status) }
        }
        guard status == .authorized else { throw AppleMusicError.accessRefused }
        UserDefaults.standard.set(false, forKey: Self.signedOutKey)
    }

    func signOut() {
        UserDefaults.standard.set(true, forKey: Self.signedOutKey)
    }

    func currentlyPlaying() async throws -> NowPlayingTrack? {
        guard MPMediaLibrary.authorizationStatus() == .authorized else { throw AppleMusicError.accessRefused }
        let player = MPMusicPlayerController.systemMusicPlayer
        guard let item = player.nowPlayingItem, let title = item.title, !title.isEmpty else { return nil }
        return NowPlayingTrack(
            id: Self.trackID(storeID: item.playbackStoreID, persistentID: item.persistentID),
            name: title,
            artist: item.artist ?? "",
            album: item.albumTitle ?? "",
            durationMs: Self.milliseconds(item.playbackDuration),
            progressMs: Self.milliseconds(player.currentPlaybackTime),
            isPlaying: player.playbackState == .playing
        )
    }

    /// Songs that are not from the Apple Music catalog have no store ID, or "0".
    nonisolated static func trackID(storeID: String, persistentID: UInt64) -> String {
        storeID.isEmpty || storeID == "0" ? "apple:library:\(persistentID)" : "apple:\(storeID)"
    }

    /// The player reports "not a number" while it has no position yet.
    nonisolated static func milliseconds(_ seconds: TimeInterval) -> Int {
        seconds.isFinite ? max(0, Int((seconds * 1000).rounded())) : 0
    }
}
