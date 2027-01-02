import AuthenticationServices
import Foundation
import UIKit

struct SpotifyTokens: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
}

enum SpotifyAuthError: LocalizedError {
    case missingClientID
    case cancelled
    case invalidCallback
    case stateMismatch
    case tokenExchange(String)
    case needsSignIn

    var errorDescription: String? {
        switch self {
        case .missingClientID:
            return String(localized: "Add your Spotify Client ID in Settings first.")
        case .cancelled:
            return String(localized: "Spotify sign-in was cancelled.")
        case .invalidCallback:
            return String(localized: "Spotify returned an unexpected sign-in response.")
        case .stateMismatch:
            return String(localized: "Spotify sign-in could not be verified. Try again.")
        case .tokenExchange(let message):
            return message
        case .needsSignIn:
            return String(localized: "Sign in to Spotify again.")
        }
    }
}

@MainActor
final class SpotifyAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let accessAccount = "accessToken"
    private let refreshAccount = "refreshToken"
    private let expiryAccount = "expiresAt"
    private var session: ASWebAuthenticationSession?

    var isSignedIn: Bool {
        KeychainStore.get(account: refreshAccount) != nil
    }

    func signIn() async throws {
        let clientID = SettingsStore.clientID
        guard !clientID.isEmpty else { throw SpotifyAuthError.missingClientID }

        let redirectURI = SettingsStore.redirectURI
        let verifier = PKCE.makeVerifier()
        let challenge = PKCE.challenge(for: verifier)
        let state = PKCE.makeState()

        var components = URLComponents(url: AppConfig.spotifyAuthorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "scope", value: AppConfig.spotifyScopes),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge)
        ]
        guard let authorizeURL = components.url else { throw SpotifyAuthError.invalidCallback }
        guard let scheme = URL(string: redirectURI)?.scheme, !scheme.isEmpty else {
            throw SpotifyAuthError.tokenExchange("The redirect URI needs a URL scheme, for example carplaylyrics://callback.")
        }

        let callback = try await startSession(url: authorizeURL, scheme: scheme)
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let error = items.first(where: { $0.name == "error" })?.value {
            throw SpotifyAuthError.tokenExchange(String(localized: "Spotify sign-in failed: \(error)"))
        }
        guard items.first(where: { $0.name == "state" })?.value == state else {
            throw SpotifyAuthError.stateMismatch
        }
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            throw SpotifyAuthError.invalidCallback
        }

        let tokens = try await exchangeCode(code, verifier: verifier, clientID: clientID, redirectURI: redirectURI)
        store(tokens)
    }

    func signOut() {
        KeychainStore.delete(account: accessAccount)
        KeychainStore.delete(account: refreshAccount)
        KeychainStore.delete(account: expiryAccount)
    }

    func validAccessToken(forceRefresh: Bool = false) async throws -> String {
        guard let refresh = KeychainStore.get(account: refreshAccount) else {
            throw SpotifyAuthError.needsSignIn
        }
        if !forceRefresh,
           let access = KeychainStore.get(account: accessAccount),
           let expiryRaw = KeychainStore.get(account: expiryAccount),
           let expiry = ISO8601DateFormatter().date(from: expiryRaw),
           expiry.timeIntervalSinceNow > 60 {
            return access
        }
        let tokens = try await refreshTokens(refreshToken: refresh)
        store(tokens)
        return tokens.accessToken
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return window
        }
        if let scene = scenes.first {
            return scene.windows.first ?? ASPresentationAnchor(windowScene: scene)
        }
        preconditionFailure("Spotify sign-in needs an active window.")
    }

    private func startSession(url: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { callback, error in
                if let error {
                    let nsError = error as NSError
                    if nsError.domain == ASWebAuthenticationSessionErrorDomain,
                       nsError.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        continuation.resume(throwing: SpotifyAuthError.cancelled)
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                guard let callback else {
                    continuation.resume(throwing: SpotifyAuthError.invalidCallback)
                    return
                }
                continuation.resume(returning: callback)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                continuation.resume(throwing: SpotifyAuthError.tokenExchange(String(localized: "Could not open the Spotify sign-in page.")))
            }
        }
    }

    private func exchangeCode(_ code: String, verifier: String, clientID: String, redirectURI: String) async throws -> SpotifyTokens {
        try await tokenRequest([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "client_id": clientID,
            "code_verifier": verifier
        ], existingRefreshToken: nil)
    }

    private func refreshTokens(refreshToken: String) async throws -> SpotifyTokens {
        let clientID = SettingsStore.clientID
        guard !clientID.isEmpty else { throw SpotifyAuthError.missingClientID }
        do {
            return try await tokenRequest([
                "grant_type": "refresh_token",
                "refresh_token": refreshToken,
                "client_id": clientID
            ], existingRefreshToken: refreshToken)
        } catch let error as SpotifyAuthError {
            if case .needsSignIn = error {
                signOut()
            }
            throw error
        }
    }

    private func tokenRequest(_ fields: [String: String], existingRefreshToken: String?) async throws -> SpotifyTokens {
        var request = URLRequest(url: AppConfig.spotifyTokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody(fields)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        if status == 400, (json?["error"] as? String) == "invalid_grant" {
            throw SpotifyAuthError.needsSignIn
        }
        guard (200..<300).contains(status),
              let access = json?["access_token"] as? String,
              let expiresIn = json?["expires_in"] as? Int
        else {
            let message = (json?["error_description"] as? String)
                ?? (json?["error"] as? String)
                ?? String(localized: "Spotify token request failed (\(status)).")
            throw SpotifyAuthError.tokenExchange(message)
        }

        let refresh = (json?["refresh_token"] as? String) ?? existingRefreshToken
        guard let refresh, !refresh.isEmpty else {
            throw SpotifyAuthError.tokenExchange(String(localized: "Spotify did not return a refresh token."))
        }

        return SpotifyTokens(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: Date().addingTimeInterval(TimeInterval(expiresIn))
        )
    }

    private func store(_ tokens: SpotifyTokens) {
        KeychainStore.set(tokens.accessToken, account: accessAccount)
        KeychainStore.set(tokens.refreshToken, account: refreshAccount)
        KeychainStore.set(ISO8601DateFormatter().string(from: tokens.expiresAt), account: expiryAccount)
    }

    private func formBody(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+"))
        let body = fields.map { key, value in
            let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(encodedKey)=\(encodedValue)"
        }.joined(separator: "&")
        return Data(body.utf8)
    }
}
