import Foundation

/// Looks for timed lyrics in LRCMux, a free service that searches several lyrics sites.
/// It is unofficial and may stop working, so the app uses it only when LRCLIB has nothing.
struct LRCMuxClient: LyricsFallback {
    func record(for track: NowPlayingTrack) async throws -> LRCLIBRecord? {
        var components = URLComponents(url: AppConfig.lrcmuxGetURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: SongName.withoutGuests(track.name)),
            URLQueryItem(name: "artist_name", value: SongName.mainArtist(track.artist)),
            URLQueryItem(name: "duration", value: String(track.durationMs / 1000))
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue(AppConfig.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        if status == 404 { return nil }
        guard status == 200 else { throw LRCLIBError.http(status) }

        // It can answer with another version of the song, so check what it found.
        let record = try JSONDecoder().decode(LRCLIBRecord.self, from: data)
        guard record.isSameSong(as: track), !LRCParser.parse(record.syncedLyrics ?? "").lines.isEmpty else { return nil }
        return record
    }
}
