#if DEBUG
import Foundation

/// A made-up player for testing without a Spotify account. It makes no sound.
/// Launch a Debug build with `-demo` to use it.
///
/// It repeats one 90-second script: play, skip to another song, pause, resume.
@MainActor
final class DemoConnector: MusicConnector {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-demo")
    }

    let name = "Demo"
    private(set) var isSignedIn = true
    private let startedAt = Date()

    func signIn() async throws { isSignedIn = true }
    func signOut() { isSignedIn = false }

    func currentlyPlaying() async throws -> NowPlayingTrack? {
        Self.track(atSecond: Date().timeIntervalSince(startedAt))
    }

    static func track(atSecond second: TimeInterval) -> NowPlayingTrack {
        let time = second.truncatingRemainder(dividingBy: 90)
        if time < 40 {
            return song(1, progress: time, isPlaying: true)
        }
        // The first song is skipped before it ends. The second pauses from 0:20 for 10 seconds.
        let sinceSkip = time - 40
        if sinceSkip < 20 {
            return song(2, progress: sinceSkip, isPlaying: true)
        }
        if sinceSkip < 30 {
            return song(2, progress: 20, isPlaying: false)
        }
        return song(2, progress: sinceSkip - 10, isPlaying: true)
    }

    private static func song(_ number: Int, progress: TimeInterval, isPlaying: Bool) -> NowPlayingTrack {
        NowPlayingTrack(
            id: "demo:\(number)",
            name: "Demo song \(number)",
            artist: "Lyricars",
            album: "Demo",
            durationMs: 60_000,
            progressMs: Int(progress * 1000),
            isPlaying: isPlaying
        )
    }
}

/// A numbered line every 5 seconds, each naming its song and its time.
struct DemoLyrics: LyricsProviding {
    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics {
        let lines = stride(from: 0, to: 60, by: 5).map { second in
            LyricLine(
                timeMs: second * 1000,
                text: "\(track.name), line \(second / 5 + 1) at " + String(format: "0:%02d", second)
            )
        }
        return FetchedLyrics(availability: .synced, syncedLines: lines, plainLines: [])
    }
}
#endif
