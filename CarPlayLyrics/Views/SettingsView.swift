import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var session: LyricsSessionController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if session.needsClientID {
                    Section("Spotify developer app") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Client ID")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextField("Paste the Client ID", text: $session.clientID)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Redirect URI")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextField("Redirect URI", text: $session.redirectURI)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        Text("Register this exact redirect URI in the Spotify dashboard: \(AppConfig.defaultRedirectURI)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("CarPlay text size") {
                    Picker("CarPlay text size", selection: $session.textSize) {
                        Text("Small").tag(LyricTextSize.small)
                        Text("Medium").tag(LyricTextSize.medium)
                        Text("Large").tag(LyricTextSize.large)
                    }
                    .pickerStyle(.segmented)
                    Text("Changes the lyrics on the CarPlay Dashboard right away. Long lines shrink to fit.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Lyric timing") {
                    Stepper(value: $session.lyricOffsetMs, in: -2000...2000, step: 100) {
                        Text("Offset \(session.lyricOffsetMs) ms")
                    }
                    Text("If lyrics show up too early, raise the offset. If they show up late, lower it. Car Bluetooth and wireless CarPlay can add a short delay.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Account") {
                    if session.isSignedIn {
                        Button("Sign out of \(session.playerName)", role: .destructive) {
                            session.signOut()
                            dismiss()
                        }
                    } else {
                        Text("Not signed in")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("CarPlay") {
                    Text("This app does not appear as a CarPlay audio app. After you start a session, the Live Activity shows on the CarPlay Dashboard. You can also add the Lyricars widget in Settings → General → CarPlay → your car → Widgets.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        session.saveSettings()
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
