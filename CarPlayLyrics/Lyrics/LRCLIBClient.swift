import Foundation

enum LRCLIBError: LocalizedError {
    case rateLimited(TimeInterval)
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .rateLimited:
            return String(localized: "The lyrics service asked the app to wait before requesting more songs.")
        case .http(let code):
            return String(localized: "Lyrics request failed (\(code)).")
        }
    }
}

extension LRCLIBError: ServiceError {
    var retryAfter: TimeInterval? {
        guard case .rateLimited(let seconds) = self else { return nil }
        return seconds
    }
}

/// A second place to look, used only for songs that LRCLIB does not have.
protocol LyricsFallback {
    func record(for track: NowPlayingTrack) async throws -> LRCLIBRecord?
}

final class LRCLIBClient: LyricsProviding {
    private let fallback: LyricsFallback?

    init(fallback: LyricsFallback? = nil) {
        self.fallback = fallback
    }

    /// A song without lyrics counts as new again after a week, because someone may have added them.
    private static let missLifetime: TimeInterval = 7 * 86_400
    /// Raise this when the search improves, so that songs it missed are looked up again.
    private static let searchVersion = 3

    func savedAvailability(for track: NowPlayingTrack) -> LyricsAvailability? {
        guard let cached = LyricsCache.load(trackID: track.id) else { return nil }
        if cached.availability == .missing {
            let isRecent = Date().timeIntervalSince(cached.savedAt) <= Self.missLifetime
            guard isRecent, cached.searchVersion == Self.searchVersion else { return nil }
        }
        return cached.availability
    }

    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics {
        // A song without lyrics is looked up again each time it plays, because someone may have added them.
        if let cached = LyricsCache.load(trackID: track.id), cached.availability != .missing {
            return materialize(cached)
        }

        if let record = try await getExact(track) {
            return store(record, for: track)
        }

        if let record = try await searchBest(track) {
            return store(record, for: track)
        }

        if let record = try await searchWithoutGuests(track) {
            return store(record, for: track)
        }

        if let record = try await searchByTitle(track) {
            return store(record, for: track)
        }

        do {
            if let record = try await fallback?.record(for: track) {
                return store(record, for: track)
            }
        } catch {
            try Task.checkCancellation()
            // The second place did not answer, so the song may still be there. Do not save a miss.
            return FetchedLyrics(availability: .missing, syncedLines: [], plainLines: [])
        }

        // Only `savedAvailability` uses this, so that checking for new songs skips this one.
        LyricsCache.save(CachedLyrics(
            trackID: track.id,
            availability: .missing,
            syncedLRC: nil,
            plainLyrics: nil,
            savedAt: Date(),
            searchVersion: Self.searchVersion
        ))
        return FetchedLyrics(availability: .missing, syncedLines: [], plainLines: [])
    }

    private func getExact(_ track: NowPlayingTrack) async throws -> LRCLIBRecord? {
        var components = URLComponents(url: AppConfig.lrclibGetURL, resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "track_name", value: track.name),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]
        if !track.album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: track.album))
        }
        let durationSeconds = max(1, Int((Double(track.durationMs) / 1000.0).rounded()))
        if durationSeconds <= 3600 {
            items.append(URLQueryItem(name: "duration", value: String(durationSeconds)))
        }
        components.queryItems = items
        guard let url = components.url else { return nil }

        let (data, http) = try await send(url)
        if http.statusCode == 404 { return nil }
        guard (200..<300).contains(http.statusCode) else {
            throw LRCLIBError.http(http.statusCode)
        }
        return try JSONDecoder().decode(LRCLIBRecord.self, from: data)
    }

    private func searchBest(_ track: NowPlayingTrack) async throws -> LRCLIBRecord? {
        best(try await search(name: track.name, artist: track.artist), for: track)
    }

    /// Music apps list every guest in the title and artist, and LRCLIB often lists only the main one.
    /// This looser search accepts only the same title by the same main artist.
    private func searchWithoutGuests(_ track: NowPlayingTrack) async throws -> LRCLIBRecord? {
        let name = SongName.withoutGuests(track.name)
        let artist = SongName.mainArtist(track.artist)
        guard name != track.name || artist != track.artist else { return nil }

        let matches = try await search(name: name, artist: artist).filter { record in
            guard let recordName = record.trackName, let recordArtist = record.artistName else { return false }
            return SongName.folded(SongName.withoutGuests(recordName)) == SongName.folded(name)
                && SongName.folded(recordArtist).contains(SongName.folded(artist))
        }
        return best(matches, for: track)
    }

    /// Names differ between services: "(Rancheira)" against "(Ao Vivo)", or one of two singers misspelled.
    /// This last search ignores text in brackets and asks for only one artist in common,
    /// so the length has to be almost the same.
    private func searchByTitle(_ track: NowPlayingTrack) async throws -> LRCLIBRecord? {
        let matches = try await search(name: SongName.withoutBrackets(track.name), artist: nil)
            .filter { $0.isSameSong(as: track) }
        return best(matches, for: track)
    }

    private func search(name: String, artist: String?) async throws -> [LRCLIBRecord] {
        var components = URLComponents(url: AppConfig.lrclibSearchURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: name)
        ] + (artist.map { [URLQueryItem(name: "artist_name", value: $0)] } ?? [])
        guard let url = components.url else { return [] }
        let (data, http) = try await send(url)
        guard (200..<300).contains(http.statusCode) else {
            throw LRCLIBError.http(http.statusCode)
        }
        return try JSONDecoder().decode([LRCLIBRecord].self, from: data)
    }

    private func best(_ records: [LRCLIBRecord], for track: NowPlayingTrack) -> LRCLIBRecord? {
        let durationSeconds = Double(track.durationMs) / 1000.0
        let ranked = records.sorted { lhs, rhs in
            score(lhs, durationSeconds: durationSeconds) > score(rhs, durationSeconds: durationSeconds)
        }
        return ranked.first { score($0, durationSeconds: durationSeconds) > 0 }
    }

    private func score(_ record: LRCLIBRecord, durationSeconds: Double) -> Int {
        var value = 0
        if let duration = record.duration, abs(duration - durationSeconds) <= 2.5 {
            value += 4
        } else if record.duration != nil {
            return 0
        }
        if let synced = record.syncedLyrics, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            value += 3
        } else if let plain = record.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            value += 1
        }
        if record.instrumental == true {
            value += 1
        }
        return value
    }

    private func store(_ record: LRCLIBRecord, for track: NowPlayingTrack) -> FetchedLyrics {
        let synced = record.syncedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines)
        let plain = record.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines)
        let availability: LyricsAvailability
        if record.instrumental == true && (synced?.isEmpty ?? true) && (plain?.isEmpty ?? true) {
            availability = .instrumental
        } else if let synced, !synced.isEmpty, !LRCParser.parse(synced).lines.isEmpty {
            availability = .synced
        } else if let plain, !plain.isEmpty {
            availability = .plainOnly
        } else {
            availability = .missing
        }

        let cached = CachedLyrics(
            trackID: track.id,
            availability: availability,
            syncedLRC: availability == .synced ? synced : nil,
            plainLyrics: plain,
            savedAt: Date(),
            timingMayBeOff: availability == .synced && record.mayBeAnotherRecording(of: track)
        )
        LyricsCache.save(cached)
        return materialize(cached)
    }

    private func materialize(_ cached: CachedLyrics) -> FetchedLyrics {
        let syncedLines = cached.syncedLRC.map { LRCParser.parse($0).lines } ?? []
        let plainLines = cached.plainLyrics.map { LRCParser.plainLines(from: $0) } ?? []
        return FetchedLyrics(
            availability: cached.availability,
            syncedLines: syncedLines,
            plainLines: plainLines,
            timingMayBeOff: cached.timingMayBeOff ?? false
        )
    }

    private func send(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.setValue(AppConfig.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw LRCLIBError.http(-1)
        }
        if http.statusCode == 429 {
            let retry = TimeInterval(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 2
            throw LRCLIBError.rateLimited(max(retry, 1))
        }
        return (data, http)
    }
}

enum SongName {
    /// "Song (feat. Guest)" becomes "Song". Version words such as Remix or Ao Vivo stay.
    static func withoutGuests(_ title: String) -> String {
        let guests = #"(?:feat\.?|ft\.?|featuring|part\.)\s"#
        let cleaned = title
            .replacingOccurrences(
                of: #"\s*[(\[]"# + guests + #"[^)\]]*[)\]]"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .replacingOccurrences(
                of: #"\s+(?:feat\.|ft\.|featuring\s|part\.\s).*$"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? title : cleaned
    }

    /// "Song (Live) [Remix]" becomes "Song".
    static func withoutBrackets(_ title: String) -> String {
        let cleaned = withoutGuests(title)
            .replacingOccurrences(of: #"\s*[(\[][^)\]]*[)\]]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? title : cleaned
    }

    /// "One, Two & Three" becomes "One", "Two" and "Three".
    static func artists(_ artist: String) -> [String] {
        artist
            .replacingOccurrences(
                of: #",|\s&\s|\s(?:feat|ft)\.?\s"#,
                with: "\n",
                options: [.regularExpression, .caseInsensitive]
            )
            .components(separatedBy: "\n")
    }

    /// Only letters and digits, so quotes, accents and capitals do not matter.
    static func key(_ text: String) -> String {
        folded(text).filter { $0.isLetter || $0.isNumber }
    }

    /// "One, Two & Three" becomes "One".
    static func mainArtist(_ artist: String) -> String {
        let first = artist.replacingOccurrences(
            of: #"(?:,|\s&\s|\s(?:feat|ft)\.?\s).*$"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        ).trimmingCharacters(in: .whitespaces)
        return first.isEmpty ? artist : first
    }

    /// For comparing names without caring about capitals, accents or outer spaces.
    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespaces)
    }
}

struct LRCLIBRecord: Decodable {
    var id: Int?
    var trackName: String?
    var artistName: String?
    var albumName: String?
    var duration: Double?
    var instrumental: Bool?
    var plainLyrics: String?
    var syncedLyrics: String?

    /// Other version words in the title, such as "(Ao Vivo)", or a length more than 1 second apart.
    func mayBeAnotherRecording(of track: NowPlayingTrack) -> Bool {
        if let trackName,
           SongName.key(SongName.withoutGuests(trackName)) != SongName.key(SongName.withoutGuests(track.name)) {
            return true
        }
        guard let duration else { return false }
        return abs(duration - Double(track.durationMs) / 1000) > 1
    }

    /// The same title without brackets, one artist in common and almost the same length.
    func isSameSong(as track: NowPlayingTrack) -> Bool {
        guard let trackName, let artistName, let duration else { return false }
        let title = SongName.key(SongName.withoutBrackets(track.name))
        let artists = Set(SongName.artists(track.artist).map(SongName.key)).subtracting([""])
        return !title.isEmpty
            && SongName.key(SongName.withoutBrackets(trackName)) == title
            && !artists.isDisjoint(with: SongName.artists(artistName).map(SongName.key))
            && abs(duration - Double(track.durationMs) / 1000) <= 1
    }
}
