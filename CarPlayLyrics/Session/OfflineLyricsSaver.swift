import Foundation
import UIKit

/// Saves the lyrics of every song downloaded on the iPhone, for trips without internet.
@MainActor
final class OfflineLyricsSaver: ObservableObject {
    enum State: Equatable {
        case idle
        case saving(done: Int, total: Int)
        case finished(timed: Int, total: Int)
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    private let connector: MusicConnector
    private let lyrics: LyricsProviding
    /// LRCLIB is free and run by volunteers, so ask for one song at a time with a short break.
    private let breakBetweenSongs: Duration
    private var task: Task<Void, Never>?

    init(connector: MusicConnector, lyrics: LyricsProviding, breakBetweenSongs: Duration = .milliseconds(300)) {
        self.connector = connector
        self.lyrics = lyrics
        self.breakBetweenSongs = breakBetweenSongs
    }

    var isAvailable: Bool { connector.canListDownloads }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            await self?.saveAll()
            self?.task = nil
        }
    }

    func cancel() {
        task?.cancel()
    }

    /// Songs saved earlier are skipped quickly, so stopping and starting again continues where it was.
    func saveAll() async {
        state = .saving(done: 0, total: 0)
        // iOS would pause the download when the screen locks.
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }

        let songs = await connector.downloadedSongs()
        var timed = 0
        var failuresInARow = 0
        for (index, song) in songs.enumerated() {
            if Task.isCancelled { break }
            state = .saving(done: index, total: songs.count)
            let wasSaved = lyrics.hasSavedLyrics(for: song)
            do {
                if try await fetch(song).availability == .synced { timed += 1 }
                failuresInARow = 0
            } catch {
                if Task.isCancelled { break }
                failuresInARow += 1
                if failuresInARow == 3 {
                    state = .failed("Could not reach the lyrics service. Songs saved so far are kept. Check the internet and try again.")
                    return
                }
            }
            if !wasSaved { try? await Task.sleep(for: breakBetweenSongs) }
        }
        state = Task.isCancelled ? .idle : .finished(timed: timed, total: songs.count)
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
