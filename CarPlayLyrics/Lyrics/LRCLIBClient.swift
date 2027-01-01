import Foundation

enum LRCLIBError: LocalizedError {
    case rateLimited(TimeInterval)
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .rateLimited:
            return "The lyrics service asked the app to wait before requesting more songs."
        case .http(let code):
            return "Lyrics request failed (\(code))."
        }
    }
}

extension LRCLIBError: ServiceError {
    var retryAfter: TimeInterval? {
        guard case .rateLimited(let seconds) = self else { return nil }
        return seconds
    }
}

final class LRCLIBClient: LyricsProviding {
    func lyrics(for track: NowPlayingTrack) async throws -> FetchedLyrics {
        if let cached = LyricsCache.load(trackID: track.id) {
            return materialize(cached)
        }

        if let record = try await getExact(track) {
            return store(record, trackID: track.id)
        }

        if let record = try await searchBest(track) {
            return store(record, trackID: track.id)
        }

        let missing = CachedLyrics(
            trackID: track.id,
            availability: .missing,
            syncedLRC: nil,
            plainLyrics: nil,
            savedAt: Date()
        )
        LyricsCache.save(missing)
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
        var components = URLComponents(url: AppConfig.lrclibSearchURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: track.name),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]
        guard let url = components.url else { return nil }
        let (data, http) = try await send(url)
        guard (200..<300).contains(http.statusCode) else {
            throw LRCLIBError.http(http.statusCode)
        }
        let records = try JSONDecoder().decode([LRCLIBRecord].self, from: data)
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

    private func store(_ record: LRCLIBRecord, trackID: String) -> FetchedLyrics {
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
            trackID: trackID,
            availability: availability,
            syncedLRC: availability == .synced ? synced : nil,
            plainLyrics: plain,
            savedAt: Date()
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
            plainLines: plainLines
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

private struct LRCLIBRecord: Decodable {
    var id: Int?
    var trackName: String?
    var artistName: String?
    var albumName: String?
    var duration: Double?
    var instrumental: Bool?
    var plainLyrics: String?
    var syncedLyrics: String?
}
