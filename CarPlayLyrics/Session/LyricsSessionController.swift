import Foundation
import SwiftUI

@MainActor
final class LyricsSessionController: ObservableObject {
    @Published var isSignedIn = false
    @Published var isSessionActive = false
    @Published var track: NowPlayingTrack?
    @Published var syncedLines: [LyricLine] = []
    @Published var plainLines: [String] = []
    @Published var availability: LyricsAvailability = .missing
    @Published var position: LyricPosition = .empty
    @Published var statusMessage = "Sign in to Spotify to see lyrics."
    @Published var errorMessage: String?
    @Published var clientID: String = SettingsStore.clientID
    @Published var redirectURI: String = SettingsStore.redirectURI
    @Published var lyricOffsetMs: Int = SettingsStore.lyricOffsetMs

    let auth = SpotifyAuth()
    private lazy var player = SpotifyPlayerClient(auth: auth)
    private let lyricsClient = LRCLIBClient()
    private let audioKeeper = BackgroundAudioKeeper()
    private let liveActivity = LiveActivityController()

    private var pollTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?
    private var clock: PlaybackClock?
    private var loadedTrackID: String?
    private var pauseUntil: Date?
    private var lyricsFetchTrackID: String?

    init() {
        isSignedIn = auth.isSignedIn
        if isSignedIn {
            statusMessage = "Play a song in Spotify, then start the CarPlay session."
        }
    }

    func saveSettings() {
        SettingsStore.clientID = clientID
        SettingsStore.redirectURI = redirectURI
        SettingsStore.lyricOffsetMs = lyricOffsetMs
        redirectURI = SettingsStore.redirectURI
        clientID = SettingsStore.clientID
    }

    func signIn() async {
        errorMessage = nil
        saveSettings()
        do {
            try await auth.signIn()
            isSignedIn = true
            statusMessage = "Play a song in Spotify, then start the CarPlay session."
            startLoops(includeLiveActivity: false)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        Task { await stopSession() }
        auth.signOut()
        isSignedIn = false
        track = nil
        syncedLines = []
        plainLines = []
        position = .empty
        statusMessage = "Sign in to Spotify to see lyrics."
    }

    func startSession() async {
        errorMessage = nil
        guard isSignedIn else {
            errorMessage = "Sign in to Spotify first."
            return
        }
        guard ActivityAuthorization.areEnabled else {
            errorMessage = "Turn on Live Activities for CarPlay Lyrics in iPhone Settings."
            return
        }

        isSessionActive = true
        audioKeeper.start()
        await refreshOnce()
        do {
            try await liveActivity.start(state: currentActivityState())
        } catch {
            errorMessage = "Could not start the Live Activity: \(error.localizedDescription)"
        }
        startLoops(includeLiveActivity: true)
        publishSnapshot()
    }

    func stopSession() async {
        isSessionActive = false
        pollTask?.cancel()
        tickTask?.cancel()
        pollTask = nil
        tickTask = nil
        audioKeeper.stop()
        await liveActivity.end()
        SharedLyricsStore.save(.idle)
        statusMessage = isSignedIn
            ? "Session stopped. Start it again before you drive."
            : "Sign in to Spotify to see lyrics."
        if isSignedIn {
            startLoops(includeLiveActivity: false)
        }
    }

    func refreshOnce() async {
        await pollSpotify()
        updatePosition(at: Date())
        await pushLiveState()
    }

    /// Keeps the phone lyrics screen in sync while the app is open.
    /// The CarPlay session uses its own loops and keeps running after lock.
    func handleScene(active: Bool) {
        if active {
            guard isSignedIn else { return }
            if isSessionActive {
                Task { await refreshOnce() }
            } else {
                startLoops(includeLiveActivity: false)
            }
        } else if !isSessionActive {
            pollTask?.cancel()
            tickTask?.cancel()
            pollTask = nil
            tickTask = nil
        }
    }

    private func startLoops(includeLiveActivity: Bool = true) {
        pollTask?.cancel()
        tickTask?.cancel()

        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                if includeLiveActivity {
                    guard self.isSessionActive else { break }
                } else if !self.isSignedIn {
                    break
                }
                await self.pollSpotify()
                let delay = self.nextPollDelay()
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }

        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                if includeLiveActivity {
                    guard self.isSessionActive else { break }
                } else if !self.isSignedIn {
                    break
                }
                self.updatePosition(at: Date())
                if includeLiveActivity || self.isSessionActive {
                    await self.pushLiveState()
                }
                try? await Task.sleep(nanoseconds: UInt64(AppConfig.displayTickInterval * 1_000_000_000))
            }
        }
    }

    private func nextPollDelay() -> TimeInterval {
        if let pauseUntil, pauseUntil > Date() {
            return pauseUntil.timeIntervalSinceNow
        }
        guard let track else { return AppConfig.idlePollInterval }
        return track.isPlaying ? AppConfig.playingPollInterval : AppConfig.pausedPollInterval
    }

    private func pollSpotify() async {
        if let pauseUntil, pauseUntil > Date() { return }
        do {
            let playing = try await player.currentlyPlaying()
            pauseUntil = nil
            apply(playing)
            if let playing {
                await loadLyricsIfNeeded(for: playing)
            }
            errorMessage = nil
        } catch let error as SpotifyPlayerError {
            switch error {
            case .unauthorized:
                errorMessage = error.localizedDescription
                isSignedIn = auth.isSignedIn
            case .rateLimited(let retryAfter, _):
                pauseUntil = Date().addingTimeInterval(retryAfter)
                errorMessage = error.localizedDescription
            case .forbidden, .http:
                errorMessage = error.localizedDescription
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ playing: NowPlayingTrack?) {
        let previousID = track?.id
        track = playing
        guard let playing else {
            clock = nil
            syncedLines = []
            plainLines = []
            availability = .missing
            loadedTrackID = nil
            position = .empty
            statusMessage = "Nothing is playing on Spotify."
            return
        }

        clock = PlaybackClock(
            progressMs: playing.progressMs,
            durationMs: playing.durationMs,
            isPlaying: playing.isPlaying,
            capturedAt: Date(),
            lyricOffsetMs: lyricOffsetMs
        )

        if previousID != playing.id {
            statusMessage = playing.isPlaying ? "Loading lyrics…" : "Paused"
        } else if !playing.isPlaying {
            statusMessage = "Paused"
        }
    }

    private func loadLyricsIfNeeded(for track: NowPlayingTrack) async {
        if loadedTrackID == track.id { return }
        if lyricsFetchTrackID == track.id { return }
        lyricsFetchTrackID = track.id
        defer { lyricsFetchTrackID = nil }

        do {
            let fetched = try await lyricsClient.lyrics(for: track)
            guard self.track?.id == track.id else { return }
            availability = fetched.availability
            syncedLines = fetched.syncedLines
            plainLines = fetched.plainLines
            loadedTrackID = track.id
            switch fetched.availability {
            case .synced:
                statusMessage = track.isPlaying ? "Synced lyrics" : "Paused"
            case .plainOnly:
                statusMessage = "No synced lyrics"
            case .instrumental:
                statusMessage = "Instrumental"
            case .missing:
                statusMessage = "No lyrics found"
            }
        } catch let error as LRCLIBError {
            if case .rateLimited(let retry) = error {
                pauseUntil = Date().addingTimeInterval(retry)
            }
            errorMessage = error.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func updatePosition(at date: Date) {
        guard let clock else {
            position = .empty
            return
        }
        var liveClock = clock
        liveClock.lyricOffsetMs = lyricOffsetMs
        let progress = liveClock.estimatedProgressMs(at: date)

        switch availability {
        case .synced:
            position = LyricSync.position(lines: syncedLines, progressMs: progress)
        case .plainOnly:
            position = LyricPosition(
                currentIndex: nil,
                currentLine: "No synced lyrics",
                nextLine: plainLines.first ?? ""
            )
        case .instrumental:
            position = LyricPosition(currentIndex: nil, currentLine: "Instrumental", nextLine: "")
        case .missing:
            if track != nil {
                position = LyricPosition(currentIndex: nil, currentLine: "No lyrics found", nextLine: "")
            } else {
                position = .empty
            }
        }
    }

    private func currentActivityState() -> LyricsActivityAttributes.ContentState {
        let current: String
        let next: String
        if track == nil {
            current = "Nothing playing"
            next = "Start Spotify"
        } else if availability == .synced {
            current = position.currentLine.isEmpty ? (position.nextLine.isEmpty ? "…" : position.nextLine) : position.currentLine
            next = position.currentLine.isEmpty ? "" : position.nextLine
        } else {
            current = position.currentLine
            next = position.nextLine
        }

        let status: String
        if let track, !track.isPlaying {
            status = "Paused"
        } else {
            status = statusMessage
        }

        return LyricsActivityAttributes.ContentState(
            trackName: track?.name ?? "CarPlay Lyrics",
            artistName: track?.artist ?? "",
            currentLine: current,
            nextLine: next,
            isPlaying: track?.isPlaying ?? false,
            status: status
        )
    }

    private func pushLiveState() async {
        publishSnapshot()
        guard isSessionActive else { return }
        await liveActivity.update(state: currentActivityState())
    }

    private func publishSnapshot() {
        let state = currentActivityState()
        SharedLyricsStore.save(
            SharedLyricsSnapshot(
                trackName: state.trackName,
                artistName: state.artistName,
                currentLine: state.currentLine,
                nextLine: state.nextLine,
                isPlaying: state.isPlaying,
                status: state.status,
                updatedAt: Date()
            )
        )
    }
}

enum ActivityAuthorization {
    static var areEnabled: Bool {
        ActivityKitAvailability.areActivitiesEnabled
    }
}
