import Foundation
import SwiftUI

/// Where the lyrics lookup for the current track stands. `availability` only
/// describes the song once this is `.loaded`.
enum LyricsLookup: Equatable {
    case loading
    case loaded
    case failed
}

@MainActor
final class LyricsSessionController: ObservableObject {
    @Published var isSignedIn = false
    @Published var isSessionActive = false
    @Published var track: NowPlayingTrack?
    @Published var syncedLines: [LyricLine] = []
    @Published var plainLines: [String] = []
    @Published var availability: LyricsAvailability = .missing
    @Published private(set) var lookup: LyricsLookup = .loading
    @Published var position: LyricPosition = .empty
    @Published var statusMessage = ""
    @Published var errorMessage: String?
    /// Without location access, iOS can freeze the lyrics while another app is open.
    @Published private(set) var isLocationRefused = false
    @Published var clientID: String = SettingsStore.clientID
    @Published var redirectURI: String = SettingsStore.redirectURI
    /// Used for every song without its own timing.
    @Published var lyricOffsetMs: Int = SettingsStore.lyricOffsetMs
    @Published private var songOffsetsMs = SettingsStore.songOffsetsMs {
        didSet { SettingsStore.songOffsetsMs = songOffsetsMs }
    }
    @Published private var timingMayBeOff = false
    @Published var textSize: Int = SettingsStore.textSize {
        didSet { SettingsStore.textSize = textSize }
    }

    let offlineSaver: OfflineLyricsSaver

    private let connector: MusicConnector
    private let lyricsClient: LyricsProviding
    private let audioKeeper = BackgroundAudioKeeper()
    private let locationKeeper = BackgroundLocationKeeper()
    private let liveActivity = LiveActivityController()

    private var pollTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?
    private var clock: PlaybackClock?
    private var loadedTrackID: String?
    private var pauseUntil: Date?
    private var lyricsFetchTrackID: String?
    /// Kept apart from `errorMessage` so a successful player check does not erase it.
    private var lyricsErrorMessage: String?

    init(connector: MusicConnector, lyricsClient: LyricsProviding) {
        self.connector = connector
        self.lyricsClient = lyricsClient
        offlineSaver = OfflineLyricsSaver(connector: connector, lyrics: lyricsClient)
        isSignedIn = connector.isSignedIn
        statusMessage = isSignedIn ? readyMessage : signedOutMessage
        liveActivity.endLeftovers()
        locationKeeper.onRefusalChange = { [weak self] refused in
            Task { @MainActor in self?.isLocationRefused = refused }
        }
    }

    /// The timing set for the current song only, which replaces the default.
    var songOffsetMs: Int? {
        get { track.flatMap { songOffsetsMs[$0.id] } }
        set {
            guard let track else { return }
            songOffsetsMs[track.id] = newValue
            updatePosition(at: Date())
        }
    }

    var currentOffsetMs: Int { songOffsetMs ?? lyricOffsetMs }

    /// The app cannot hear the singing. It only knows that the lyrics came from a slightly different entry.
    var showsTimingWarning: Bool { timingMayBeOff && songOffsetMs == nil }

    /// The connected player's name, for on-screen text.
    var playerName: String { connector.name }

    var needsClientID: Bool { connector.needsClientID }

    private var readyMessage: String {
        String(localized: "Play a song in \(playerName), then start the CarPlay session.")
    }

    private var signedOutMessage: String {
        String(localized: "Sign in to \(playerName) to see lyrics.")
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
            try await connector.signIn()
            isSignedIn = true
            statusMessage = readyMessage
            startLoops(includeLiveActivity: false)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        Task { await stopSession() }
        connector.signOut()
        isSignedIn = false
        track = nil
        clearLyrics()
        position = .empty
        statusMessage = signedOutMessage
    }

    func startSession() async {
        errorMessage = nil
        guard isSignedIn else {
            errorMessage = String(localized: "Sign in to \(playerName) first.")
            return
        }
        guard ActivityAuthorization.areEnabled else {
            errorMessage = String(localized: "Turn on Live Activities for Lyricars in iPhone Settings.")
            return
        }

        isSessionActive = true
        audioKeeper.start()
        await refreshOnce()
        do {
            try await liveActivity.start(state: currentActivityState())
        } catch {
            errorMessage = String(localized: "Could not start the Live Activity: \(error.localizedDescription)")
        }
        // After the Live Activity, which has to start before the permission question covers the app.
        locationKeeper.start()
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
        locationKeeper.stop()
        await liveActivity.end()
        SharedLyricsStore.save(.idle)
        statusMessage = isSignedIn
            ? String(localized: "Session stopped. Start it again before you drive.")
            : signedOutMessage
        if isSignedIn {
            startLoops(includeLiveActivity: false)
        }
    }

    func refreshOnce() async {
        await pollPlayer()
        updatePosition(at: Date())
        await pushLiveState()
    }

    /// Keeps the phone lyrics screen in sync while the app is open.
    /// The CarPlay session uses its own loops and keeps running after lock.
    func handleScene(active: Bool) {
        if active {
            guard isSignedIn else { return }
            offlineSaver.refreshIfDue()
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
                await self.pollPlayer()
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
        // A failed lookup is retried on every check, so keep the slower pace for the lyrics service.
        if let interval = connector.pollInterval, lookup != .failed { return interval }
        guard let track else { return AppConfig.idlePollInterval }
        return track.isPlaying ? AppConfig.playingPollInterval : AppConfig.pausedPollInterval
    }

    private func pollPlayer() async {
        if let pauseUntil, pauseUntil > Date() { return }
        do {
            let playing = try await connector.currentlyPlaying()
            pauseUntil = nil
            apply(playing)
            // The player answered, so only a lyrics error can still be current.
            errorMessage = lyricsErrorMessage
            if let playing {
                await loadLyricsIfNeeded(for: playing)
            }
        } catch {
            if let failure = error as? ServiceError {
                if let retryAfter = failure.retryAfter {
                    pauseUntil = Date().addingTimeInterval(retryAfter)
                }
                if failure.endsSignIn {
                    isSignedIn = connector.isSignedIn
                }
            }
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ playing: NowPlayingTrack?) {
        let previousID = track?.id
        let wasPaused = track?.isPlaying == false
        track = playing
        guard let playing else {
            clock = nil
            clearLyrics()
            position = .empty
            statusMessage = String(localized: "Nothing is playing on \(playerName).")
            return
        }

        clock = PlaybackClock(
            progressMs: playing.progressMs,
            durationMs: playing.durationMs,
            isPlaying: playing.isPlaying,
            capturedAt: Date(),
            lyricOffsetMs: currentOffsetMs
        )

        if previousID != playing.id {
            clearLyrics()
            updatePosition(at: Date())
            statusMessage = playing.isPlaying ? String(localized: "Loading lyrics…") : String(localized: "Paused")
        } else if !playing.isPlaying {
            statusMessage = String(localized: "Paused")
        } else if wasPaused {
            statusMessage = playingStatus
        }
    }

    /// What to say about the current track's lyrics while it plays.
    private var playingStatus: String {
        switch lookup {
        case .loading: return String(localized: "Loading lyrics…")
        case .failed: return String(localized: "Could not load lyrics")
        case .loaded:
            switch availability {
            case .synced: return String(localized: "Synced lyrics")
            case .plainOnly: return String(localized: "No synced lyrics")
            case .instrumental: return String(localized: "Instrumental")
            case .missing: return String(localized: "No lyrics found")
            }
        }
    }

    /// Forgets everything that belongs to the previous track.
    private func clearLyrics() {
        syncedLines = []
        plainLines = []
        availability = .missing
        timingMayBeOff = false
        lookup = .loading
        loadedTrackID = nil
        lyricsErrorMessage = nil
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
            timingMayBeOff = fetched.timingMayBeOff
            loadedTrackID = track.id
            lookup = .loaded
            lyricsErrorMessage = nil
            errorMessage = nil
            statusMessage = availability == .synced && !track.isPlaying ? String(localized: "Paused") : playingStatus
        } catch {
            if let retryAfter = (error as? ServiceError)?.retryAfter {
                pauseUntil = Date().addingTimeInterval(retryAfter)
            }
            // Restarting the loops cancels the lookup; the next poll retries it.
            if Task.isCancelled || error is CancellationError { return }
            // The song may have changed while this lookup was running.
            guard self.track?.id == track.id else { return }
            lookup = .failed
            lyricsErrorMessage = error.localizedDescription
            errorMessage = lyricsErrorMessage
            statusMessage = track.isPlaying ? String(localized: "Could not load lyrics") : String(localized: "Paused")
        }
    }

    private func updatePosition(at date: Date) {
        guard let clock else {
            position = .empty
            return
        }
        var liveClock = clock
        liveClock.lyricOffsetMs = currentOffsetMs
        let progress = liveClock.estimatedProgressMs(at: date)

        switch availability {
        case .synced:
            position = LyricSync.position(lines: syncedLines, progressMs: progress)
        case .plainOnly:
            position = LyricPosition(
                currentIndex: nil,
                currentLine: String(localized: "No synced lyrics"),
                nextLine: plainLines.first ?? ""
            )
        case .instrumental:
            position = LyricPosition(currentIndex: nil, currentLine: String(localized: "Instrumental"), nextLine: "")
        case .missing:
            if track != nil {
                position = LyricPosition(currentIndex: nil, currentLine: missingLyricsText, nextLine: "")
            } else {
                position = .empty
            }
        }
    }

    private var missingLyricsText: String {
        switch lookup {
        case .loading: return String(localized: "Loading lyrics…")
        case .loaded: return String(localized: "No lyrics found")
        case .failed: return String(localized: "Could not load lyrics")
        }
    }

    private func currentActivityState() -> LyricsActivityAttributes.ContentState {
        let current: String
        let next: String
        if track == nil {
            current = String(localized: "Nothing playing")
            next = String(localized: "Start \(playerName)")
        } else if availability == .synced {
            current = position.currentLine.isEmpty ? (position.nextLine.isEmpty ? "…" : position.nextLine) : position.currentLine
            next = position.currentLine.isEmpty ? "" : position.nextLine
        } else {
            current = position.currentLine
            next = position.nextLine
        }

        let status: String
        if let track, !track.isPlaying {
            status = String(localized: "Paused")
        } else {
            status = statusMessage
        }

        return LyricsActivityAttributes.ContentState(
            trackName: track?.name ?? "Lyricars",
            artistName: track?.artist ?? "",
            currentLine: current,
            nextLine: next,
            isPlaying: track?.isPlaying ?? false,
            status: status,
            isPaused: track?.isPlaying == false,
            textSize: textSize,
            upcomingLines: track != nil && availability == .synced
                ? LyricSync.upcomingLines(
                    in: syncedLines,
                    after: position.currentIndex,
                    limit: LyricTextSize.upcomingLineCount(points: textSize)
                )
                : []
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
