import Foundation

/// Values Lucas can change without hunting through the Xcode project.
/// The Spotify Client ID is entered in the app (or in SpotifyConfig.plist).
/// It is not a secret, but this project never ships one.
enum AppConfig {
    static let displayName = "Lyricars"
    static let urlScheme = "carplaylyrics"
    static let defaultRedirectURI = "carplaylyrics://callback"
    static let appGroupID = "group.com.lucas.carplaylyrics"
    static let userAgent = "CarPlayLyrics/1.0 (personal sideload; lyrics from https://lrclib.net)"

    static let spotifyAuthorizeURL = URL(string: "https://accounts.spotify.com/authorize")!
    static let spotifyTokenURL = URL(string: "https://accounts.spotify.com/api/token")!
    static let spotifyCurrentlyPlayingURL = URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!
    static let spotifyScopes = "user-read-currently-playing user-read-playback-state"

    static let lrclibGetURL = URL(string: "https://lrclib.net/api/get")!
    static let lrclibSearchURL = URL(string: "https://lrclib.net/api/search")!
    static let lrcmuxGetURL = URL(string: "https://api.lrcmux.dev/compat/lrclib/api/get")!

    /// Poll Spotify while a song is playing. Lyric lines are interpolated locally between polls.
    static let playingPollInterval: TimeInterval = 2.5
    static let pausedPollInterval: TimeInterval = 5
    static let idlePollInterval: TimeInterval = 6
    static let displayTickInterval: TimeInterval = 0.25

    static var bundledClientID: String {
        plistString("ClientID")
    }

    static var bundledRedirectURI: String {
        let value = plistString("RedirectURI")
        return value.isEmpty ? defaultRedirectURI : value
    }

    private static func plistString(_ key: String) -> String {
        guard
            let url = Bundle.main.url(forResource: "SpotifyConfig", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let value = plist[key] as? String
        else {
            return ""
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
