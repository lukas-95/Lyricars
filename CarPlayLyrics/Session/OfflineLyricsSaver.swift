import Foundation
import UIKit

/// Saves the lyrics of every song downloaded on the iPhone, for trips without internet.
/// It does nothing until the person turns it on in Settings.
@MainActor
final class OfflineLyricsSaver: ObservableObject {
    enum State: Equatable {
        case idle
        case saving(done: Int, total: Int)
        /// `added` songs got lyrics this time. `timed` of all `total` downloaded songs have timed lyrics.
        case finished(added: Int, timed: Int, total: Int)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published var isOn = SettingsStore.offlineLyrics {
        didSet {
            guard isOn != oldValue else { return }
            SettingsStore.offlineLyrics = isOn
            if isOn { start() } else { cancel() }
        }
    }

    private let connector: MusicConnector
    private let lyrics: LyricsProviding
    /// LRCLIB is free and run by volunteers, so ask for one song at a time with a short break.
    private let breakBetweenSongs: Duration
    /// A check with nothing new ends in an instant. Showing it for a moment tells the person that it ran.
    private let shortestCheck: Duration
    private var task: Task<Void, Never>?

    init(
        connector: MusicConnector,
        lyrics: LyricsProviding,
        breakBetweenSongs: Duration = .seconds(1),
        shortestCheck: Duration = .seconds(1)
    ) {
        self.connector = connector
        self.lyrics = lyrics
        self.breakBetweenSongs = breakBetweenSongs
        self.shortestCheck = shortestCheck
    }

    var isAvailable: Bool { connector.canListDownloads }

    /// Picks up songs downloaded since the last time, at most once a day.
    func refreshIfDue() {
        guard isOn, isAvailable, connector.isSignedIn else { return }
        if let last = SettingsStore.offlineLyricsCheckedAt, Date().timeIntervalSince(last) < 86_400 { return }
        start()
    }

    func deleteAll() {
        isOn = false
        LyricsCache.deleteAll()
        SettingsStore.offlineLyricsCheckedAt = nil
        state = .idle
    }

    func start() {
        // Turned off and on again quickly: let the cancelled run end first.
        guard task == nil || task?.isCancelled == true else { return }
        let previous = task
        task = Task { [weak self] in
            await previous?.value
            await self?.saveAll()
            if !Task.isCancelled { self?.task = nil }
        }
    }

    func cancel() {
        task?.cancel()
    }

    /// Looks up only the songs that are not saved yet, so stopping and starting again continues where it was.
    func saveAll() async {
        if Task.isCancelled { return }
        let started = ContinuousClock.now
        state = .saving(done: 0, total: 0)
        // iOS would pause the download when the screen locks.
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }

        let songs = await connector.downloadedSongs()
        var newSongs: [NowPlayingTrack] = []
        var timed = 0
        for (index, song) in songs.enumerated() {
            switch lyrics.savedAvailability(for: song) {
            case nil: newSongs.append(song)
            case .synced: timed += 1
            default: break
            }
            // Keeps the screen responsive with a big library.
            if index % 50 == 0 { await Task.yield() }
        }

        var added = 0
        var failuresInARow = 0
        for (index, song) in newSongs.enumerated() {
            if Task.isCancelled { break }
            state = .saving(done: index, total: newSongs.count)
            do {
                let found = try await fetch(song).availability
                if found == .synced { timed += 1 }
                if found != .missing { added += 1 }
                failuresInARow = 0
            } catch {
                if Task.isCancelled { break }
                failuresInARow += 1
                if failuresInARow == 3 {
                    state = .failed(String(localized: "Could not reach the lyrics service. Songs saved so far are kept. Check the internet and try again."))
                    return
                }
            }
            try? await Task.sleep(for: breakBetweenSongs)
        }
        try? await Task.sleep(until: started + shortestCheck)
        if Task.isCancelled {
            state = .idle
        } else {
            SettingsStore.offlineLyricsCheckedAt = Date()
            state = .finished(added: added, timed: timed, total: songs.count)
        }
    }

    private func fetch(_ song: NowPlayingTrack) async throws -> FetchedLyrics {
        do {
            return try await lyrics.lyrics(for: song)
        } catch {
            guard let wait = (error as? ServiceError)?.retryAfter else { throw error }
            try await Task.sleep(for: .seconds(wait))
            return try await lyrics.lyrics(for: song)
        }
    }
}
