import Foundation

enum SettingsStore {
    private static let clientIDKey = "spotifyClientID"
    private static let redirectKey = "spotifyRedirectURI"
    private static let offsetKey = "lyricOffsetMs"
    private static let songOffsetsKey = "songLyricOffsetsMs"
    private static let offlineKey = "offlineLyrics"
    private static let offlineCheckKey = "offlineLyricsCheckedAt"
    private static let textSizeKey = "lyricTextPoints"

    static var clientID: String {
        get {
            let saved = UserDefaults.standard.string(forKey: clientIDKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !saved.isEmpty { return saved }
            return AppConfig.bundledClientID
        }
        set {
            UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: clientIDKey)
        }
    }

    static var redirectURI: String {
        get {
            let saved = UserDefaults.standard.string(forKey: redirectKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !saved.isEmpty { return saved }
            return AppConfig.bundledRedirectURI
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(trimmed.isEmpty ? AppConfig.defaultRedirectURI : trimmed, forKey: redirectKey)
        }
    }

    static var lyricOffsetMs: Int {
        get { UserDefaults.standard.integer(forKey: offsetKey) }
        set { UserDefaults.standard.set(newValue, forKey: offsetKey) }
    }

    /// Timing set for single songs, by track ID. Kept apart from the saved lyrics, so deleting those does not lose it.
    static var songOffsetsMs: [String: Int] {
        get { UserDefaults.standard.dictionary(forKey: songOffsetsKey) as? [String: Int] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: songOffsetsKey) }
    }

    /// Off until the person turns it on.
    static var offlineLyrics: Bool {
        get { UserDefaults.standard.bool(forKey: offlineKey) }
        set { UserDefaults.standard.set(newValue, forKey: offlineKey) }
    }

    /// When all downloaded songs were last looked up.
    static var offlineLyricsCheckedAt: Date? {
        get { UserDefaults.standard.object(forKey: offlineCheckKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: offlineCheckKey) }
    }

    /// In points, always one of `LyricTextSize.choices`.
    static var textSize: Int {
        get {
            LyricTextSize.nearest(
                to: UserDefaults.standard.object(forKey: textSizeKey) as? Int ?? LyricTextSize.standard
            )
        }
        set { UserDefaults.standard.set(newValue, forKey: textSizeKey) }
    }
}
