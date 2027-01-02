import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var session: LyricsSessionController
    @Environment(\.dismiss) private var dismiss

    private var textSizeValue: Binding<Double> {
        Binding(
            get: { Double(session.textSize) },
            set: { session.textSize = Int($0.rounded()) }
        )
    }

    private var textSizeRange: ClosedRange<Double> {
        Double(LyricTextSize.range.lowerBound)...Double(LyricTextSize.range.upperBound)
    }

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
                    LabeledContent("Font size", value: "\(session.textSize) pt")
                        .monospacedDigit()
                    Slider(value: textSizeValue, in: textSizeRange, step: 1) {
                        Text("Font size")
                    } minimumValueLabel: {
                        Text("\(LyricTextSize.range.lowerBound)")
                    } maximumValueLabel: {
                        Text("\(LyricTextSize.range.upperBound)")
                    }
                    .accessibilityValue("\(session.textSize) points")
                    Text("The font is San Francisco, Apple's system font. Smaller text shows more lines of the song at once. A line too long for the card is shown smaller than the size you pick.")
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
