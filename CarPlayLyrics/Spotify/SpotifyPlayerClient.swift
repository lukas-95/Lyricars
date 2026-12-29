import Foundation

struct NowPlayingTrack: Equatable {
    var id: String
    var name: String
    var artist: String
    var album: String
    var durationMs: Int
    var progressMs: Int
    var isPlaying: Bool
}

enum SpotifyPlayerError: LocalizedError {
    case unauthorized
    case forbidden
    case rateLimited(retryAfter: TimeInterval, quotaExceeded: Bool)
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .unauthorized:
            return "Spotify sign-in expired. Sign in again."
        case .forbidden:
            return "Spotify refused this request. The developer-app owner needs Spotify Premium, and this account must be the owner or on that app’s allowlist."
        case .rateLimited(_, let quotaExceeded):
            return quotaExceeded
                ? "Spotify’s request quota is used up for now. Lyrics will resume after the wait Spotify asked for."
                : "Spotify asked the app to slow down. Waiting, then trying again."
        case .http(let code):
            return "Spotify request failed (\(code))."
        }
    }
}

final class SpotifyPlayerClient {
    private let auth: SpotifyAuth

    init(auth: SpotifyAuth) {
        self.auth = auth
    }

    /// Returns `nil` when Spotify reports that nothing is playing (HTTP 204).
    func currentlyPlaying() async throws -> NowPlayingTrack? {
        do {
            return try await requestCurrentlyPlaying(token: try await auth.validAccessToken())
        } catch SpotifyPlayerError.unauthorized {
            return try await requestCurrentlyPlaying(token: try await auth.validAccessToken(forceRefresh: true))
        }
    }

    private func requestCurrentlyPlaying(token: String) async throws -> NowPlayingTrack? {
        var request = URLRequest(url: AppConfig.spotifyCurrentlyPlayingURL)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(AppConfig.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SpotifyPlayerError.http(-1)
        }

        switch http.statusCode {
        case 200:
            return try decode(data)
        case 204:
            return nil
        case 401:
            throw SpotifyPlayerError.unauthorized
        case 403:
            throw SpotifyPlayerError.forbidden
        case 429:
            let retry = TimeInterval(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 5
            let reason = quotaReason(from: data)
            throw SpotifyPlayerError.rateLimited(retryAfter: max(retry, 1), quotaExceeded: reason == "QUOTA_EXCEEDED")
        default:
            throw SpotifyPlayerError.http(http.statusCode)
        }
    }

    private func decode(_ data: Data) throws -> NowPlayingTrack? {
        let payload = try JSONDecoder().decode(CurrentlyPlayingResponse.self, from: data)
        guard let item = payload.item, item.type == nil || item.type == "track" else {
            return nil
        }
        let artists = (item.artists ?? []).map(\.name).filter { !$0.isEmpty }
        return NowPlayingTrack(
            id: item.id ?? item.uri ?? item.name,
            name: item.name,
            artist: artists.joined(separator: ", "),
            album: item.album?.name ?? "",
            durationMs: item.durationMs ?? 0,
            progressMs: payload.progressMs ?? 0,
            isPlaying: payload.isPlaying ?? false
        )
    }

    private func quotaReason(from data: Data) -> String? {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let error = json?["error"] as? [String: Any]
        return error?["reason"] as? String
    }
}

private struct CurrentlyPlayingResponse: Decodable {
    var progressMs: Int?
    var isPlaying: Bool?
    var item: PlayingItem?

    enum CodingKeys: String, CodingKey {
        case progressMs = "progress_ms"
        case isPlaying = "is_playing"
        case item
    }
}

private struct PlayingItem: Decodable {
    var id: String?
    var uri: String?
    var name: String
    var durationMs: Int?
    var type: String?
    var artists: [PlayingArtist]?
    var album: PlayingAlbum?

    enum CodingKeys: String, CodingKey {
        case id, uri, name, type, artists, album
        case durationMs = "duration_ms"
    }
}

private struct PlayingArtist: Decodable {
    var name: String
}

private struct PlayingAlbum: Decodable {
    var name: String
}
