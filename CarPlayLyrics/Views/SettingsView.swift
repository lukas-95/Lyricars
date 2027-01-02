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
                    LabeledContent("Font size", value: "\(session.textSize) pt")
                        .monospacedDigit()
                    FontSizeBar(points: $session.textSize)
                    Text("The font is San Francisco, Apple's system font. Smaller text shows more lines of the song at once. A line too long for the card is shown smaller than the size you pick.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if session.isSignedIn, session.offlineSaver.isAvailable {
                    OfflineLyricsSection(saver: session.offlineSaver)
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

private struct OfflineLyricsSection: View {
    @ObservedObject var saver: OfflineLyricsSaver
    @State private var savedBytes = 0
    @State private var askToDelete = false

    var body: some View {
        Section("Offline lyrics") {
            Toggle("Save lyrics of downloaded songs", isOn: $saver.isOn)
            switch saver.state {
            case .saving(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1))) {
                    Text(total == 0 ? "Looking for new songs…" : "New songs: \(done) of \(total)")
                }
            case .idle, .finished, .failed:
                if saver.isOn {
                    Button("Check for new songs") { saver.start() }
                }
            }
            if savedBytes > 0 {
                Button("Delete saved lyrics (\(Int64(savedBytes).formatted(.byteCount(style: .file))))", role: .destructive) {
                    askToDelete = true
                }
                .confirmationDialog("Delete all saved lyrics?", isPresented: $askToDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        saver.deleteAll()
                        savedBytes = LyricsCache.sizeInBytes()
                    }
                }
            }
            Text(note)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .onAppear { savedBytes = LyricsCache.sizeInBytes() }
        .onChange(of: isSaving) { savedBytes = LyricsCache.sizeInBytes() }
    }

    private var isSaving: Bool {
        if case .saving = saver.state { return true }
        return false
    }

    private var note: String {
        switch saver.state {
        case .idle:
            return "For trips without internet. Download the songs in the Music app first, then turn this on while you are online. The lyrics of songs you play are always saved."
        case .saving:
            return "Keep Lyricars open until it finishes."
        case .finished(_, _, total: 0):
            return "No downloaded songs found. Download them in the Music app first."
        case .finished(let added, let timed, let total):
            let news = added == 0 ? "No new lyrics to save." : "Saved lyrics of \(added) new \(added == 1 ? "song" : "songs")."
            return "\(news) \(timed) of \(total) downloaded songs have timed lyrics on this iPhone. The others have none in the lyrics service, or could not be loaded."
        case .failed(let message):
            return message
        }
    }
}

/// A bar with one dot per font size. Tap a dot or its number to jump to it, or drag along the bar.
private struct FontSizeBar: View {
    @Binding var points: Int
    private let choices = LyricTextSize.choices

    var body: some View {
        GeometryReader { proxy in
            let step = proxy.size.width / CGFloat(choices.count)
            ZStack(alignment: .top) {
                Capsule()
                    .fill(.secondary.opacity(0.4))
                    .frame(height: 3)
                    .padding(.horizontal, step / 2)
                    .padding(.top, 12.5)
                HStack(spacing: 0) {
                    ForEach(choices, id: \.self) { choice in
                        let isChosen = choice == points
                        VStack(spacing: 4) {
                            Circle()
                                .fill(isChosen ? Color.accentColor : Color.gray)
                                .frame(width: isChosen ? 24 : 10, height: isChosen ? 24 : 10)
                                .frame(height: 28)
                            Text("\(choice)")
                                .font(.system(size: 13, weight: isChosen ? .bold : .regular))
                                .foregroundStyle(isChosen ? .primary : .secondary)
                        }
                        .frame(width: step)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    let index = min(max(Int(value.location.x / step), 0), choices.count - 1)
                    if choices[index] != points { points = choices[index] }
                }
            )
        }
        .frame(height: 52)
        .sensoryFeedback(.selection, trigger: points)
        .accessibilityElement()
        .accessibilityLabel("Font size")
        .accessibilityValue("\(points) points")
        .accessibilityAdjustableAction { direction in
            let index = choices.firstIndex(of: points) ?? 0
            switch direction {
            case .increment: points = choices[min(index + 1, choices.count - 1)]
            case .decrement: points = choices[max(index - 1, 0)]
            @unknown default: break
            }
        }
    }
}
