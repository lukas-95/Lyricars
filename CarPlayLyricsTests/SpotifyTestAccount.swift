import Foundation
@testable import CarPlayLyrics

/// Puts a made-up Spotify sign-in in the Keychain, and puts back what was there before.
/// Without the restore, running the tests on a simulator you use would sign you out.
struct SpotifyTestAccount {
    private static let accounts = ["accessToken", "refreshToken", "expiresAt"]

    private let savedTokens: [String: String]
    private let savedClientID: String

    init() {
        savedTokens = Self.accounts.reduce(into: [:]) { $0[$1] = KeychainStore.get(account: $1) }
        savedClientID = SettingsStore.clientID
        Self.accounts.forEach(KeychainStore.delete)
        SettingsStore.clientID = "test-client"
    }

    func signIn(access: String = "old-access", refresh: String = "old-refresh", expiresIn: TimeInterval = 3_600) {
        KeychainStore.set(access, account: "accessToken")
        KeychainStore.set(refresh, account: "refreshToken")
        KeychainStore.set(
            ISO8601DateFormatter().string(from: Date().addingTimeInterval(expiresIn)),
            account: "expiresAt"
        )
    }

    func restore() {
        for account in Self.accounts {
            if let value = savedTokens[account] {
                KeychainStore.set(value, account: account)
            } else {
                KeychainStore.delete(account: account)
            }
        }
        SettingsStore.clientID = savedClientID
    }
}
