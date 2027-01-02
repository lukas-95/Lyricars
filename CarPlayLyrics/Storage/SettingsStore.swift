import Foundation

enum SettingsStore {
    private static let clientIDKey = "spotifyClientID"
    private static let redirectKey = "spotifyRedirectURI"
    private static let offsetKey = "lyricOffsetMs"
    private static let textSizeKey = "lyricTextSize"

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

    static var textSize: LyricTextSize {
        get { UserDefaults.standard.string(forKey: textSizeKey).flatMap(LyricTextSize.init) ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: textSizeKey) }
    }
}
