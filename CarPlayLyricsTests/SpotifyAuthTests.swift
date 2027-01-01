import XCTest
@testable import CarPlayLyrics

@MainActor
final class SpotifyAuthTests: XCTestCase {
    private var account: SpotifyTestAccount!
    private var auth: SpotifyAuth!

    override func setUp() async throws {
        account = SpotifyTestAccount()
        auth = SpotifyAuth()
    }

    override func tearDown() async throws {
        StubURLProtocol.uninstall()
        account.restore()
    }

    func testChallengeMatchesThePKCEStandardExample() {
        // RFC 7636, appendix B.
        XCTAssertEqual(
            PKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
            "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
        )
    }

    func testVerifierIsURLSafeAndDifferentEachTime() {
        let verifier = PKCE.makeVerifier()
        XCTAssertNotNil(verifier.wholeMatch(of: /[A-Za-z0-9_-]{43}/))
        XCTAssertNotEqual(verifier, PKCE.makeVerifier())
    }

    func testAsksToSignInWhenThereAreNoTokens() async {
        StubURLProtocol.install { _ in nil }
        XCTAssertFalse(auth.isSignedIn)
        do {
            _ = try await auth.validAccessToken()
            XCTFail("Expected an error")
        } catch SpotifyAuthError.needsSignIn {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testReusesATokenThatIsStillValid() async throws {
        StubURLProtocol.install { _ in nil }
        account.signIn(expiresIn: 3_600)

        let token = try await auth.validAccessToken()

        XCTAssertEqual(token, "old-access")
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testRefreshesATokenThatIsAboutToExpire() async throws {
        StubURLProtocol.install { _ in
            .init(200, #"{"access_token":"new-access","refresh_token":"new-refresh","expires_in":3600}"#)
        }
        account.signIn(refresh: "old+refresh&=", expiresIn: 30)

        let token = try await auth.validAccessToken()
        XCTAssertEqual(token, "new-access")
        XCTAssertEqual(KeychainStore.get(account: "refreshToken"), "new-refresh")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.formFields, [
            "grant_type": "refresh_token",
            "refresh_token": "old+refresh&=",
            "client_id": "test-client"
        ])

        // The new token is stored with its new expiry, so it is used without another refresh.
        let second = try await auth.validAccessToken()
        XCTAssertEqual(second, "new-access")
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
    }

    func testKeepsTheRefreshTokenWhenSpotifySendsNoNewOne() async throws {
        StubURLProtocol.install { _ in .init(200, #"{"access_token":"new-access","expires_in":3600}"#) }
        account.signIn(expiresIn: -10)

        _ = try await auth.validAccessToken()

        XCTAssertEqual(KeychainStore.get(account: "refreshToken"), "old-refresh")
    }

    func testSignsOutWhenSpotifyRevokedAccess() async {
        StubURLProtocol.install { _ in .init(400, #"{"error":"invalid_grant"}"#) }
        account.signIn(expiresIn: -10)
        do {
            _ = try await auth.validAccessToken()
            XCTFail("Expected an error")
        } catch SpotifyAuthError.needsSignIn {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertFalse(auth.isSignedIn)
        XCTAssertNil(KeychainStore.get(account: "accessToken"))
    }

    func testStaysSignedInWhenSpotifyIsDown() async {
        StubURLProtocol.install { _ in .init(503) }
        account.signIn(expiresIn: -10)
        do {
            _ = try await auth.validAccessToken()
            XCTFail("Expected an error")
        } catch SpotifyAuthError.tokenExchange {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(auth.isSignedIn)
    }
}
