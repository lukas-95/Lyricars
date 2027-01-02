import SwiftUI

struct SignInView: View {
    @EnvironmentObject private var session: LyricsSessionController
    @State private var isSigningIn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Text("Lyrics for the car")
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            Text("Connect \(session.playerName) so this app can see the song you are playing. The current line and the next line then show on the Lock Screen and on CarPlay.")
                .font(.body)
                .foregroundStyle(Color.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)

            if session.needsClientID, session.clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Open Settings and paste your Spotify Client ID before signing in.")
                    .font(.callout)
                    .foregroundStyle(Color.orange)
            }

            if let error = session.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(Color.red.opacity(0.9))
            }

            Button {
                isSigningIn = true
                Task {
                    await session.signIn()
                    isSigningIn = false
                }
            } label: {
                Text(isSigningIn ? String(localized: "Signing in…") : signInTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.white)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .disabled(isSigningIn)

            Spacer()
        }
        .padding(24)
    }

    private var signInTitle: String {
        session.needsClientID
            ? String(localized: "Sign in with \(session.playerName)")
            : String(localized: "Connect \(session.playerName)")
    }
}
