import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject private var session: LyricsSessionController

    var body: some View {
        VStack(spacing: 0) {
            header
            if session.availability == .synced {
                SongTimingBar()
                    .id(session.track?.id)
            }
            Divider().overlay(Color.white.opacity(0.12))
            lyrics
            controls
        }
        .background(Color.black)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(session.track?.name ?? String(localized: "Nothing playing"))
                .font(.title2.bold())
                .foregroundStyle(.white)
                .lineLimit(2)
            Text(session.track?.artist ?? String(localized: "Play a song in \(session.playerName)"))
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.65))
            Text(session.statusMessage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(session.track?.isPlaying == false ? Color.orange : Color.white.opacity(0.55))
            if let error = session.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Color.red.opacity(0.9))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var lyrics: some View {
        if session.availability == .synced, !session.syncedLines.isEmpty {
            syncedLyrics
        } else if session.availability == .plainOnly {
            plainLyrics
        } else {
            VStack(spacing: 12) {
                Spacer()
                Text(emptyTitle)
                    .font(.title.bold())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(emptyDetail)
                    .font(.body)
                    .foregroundStyle(Color.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding(24)
        }
    }

    private var syncedLyrics: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(session.syncedLines.enumerated()), id: \.offset) { index, line in
                        let isCurrent = session.position.currentIndex == index
                        Text(LyricSync.displayText(line.text))
                            .font(isCurrent ? .title.bold() : .title3.weight(.medium))
                            .foregroundStyle(isCurrent ? Color.white : Color.white.opacity(0.38))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(index)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .onChange(of: session.position.currentIndex) { _, index in
                guard let index else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(index, anchor: .center)
                }
            }
        }
    }

    private var plainLyrics: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("No synced lyrics")
                    .font(.headline)
                    .foregroundStyle(Color.orange)
                Text("These lyrics are not timed, so they cannot follow the song on CarPlay.")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.65))
                ForEach(Array(session.plainLines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.title3)
                        .foregroundStyle(Color.white.opacity(0.86))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(20)
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    if session.isSessionActive {
                        await session.stopSession()
                    } else {
                        await session.startSession()
                    }
                }
            } label: {
                Text(session.isSessionActive ? "Stop CarPlay lyrics" : "Start CarPlay lyrics")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(session.isSessionActive ? Color.white.opacity(0.14) : Color.white)
                    .foregroundStyle(session.isSessionActive ? Color.white : Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            Text(session.isSessionActive
                 ? "Leave this session running. Lock the iPhone; lyrics keep updating."
                 : "Start this before you drive so lyrics can appear on CarPlay.")
                .font(.caption)
                .foregroundStyle(Color.white.opacity(0.55))
                .multilineTextAlignment(.center)
            if session.isSessionActive, session.isLocationRefused {
                Text("Lyrics can freeze while another app is open. To prevent it, allow location for Lyricars in iPhone Settings. Your location is never saved or sent.")
                    .font(.caption)
                    .foregroundStyle(Color.orange)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(20)
        .background(Color.black)
    }

    private var emptyTitle: String {
        switch session.availability {
        case .instrumental: return String(localized: "Instrumental")
        case .missing:
            if session.track == nil { return String(localized: "Waiting for \(session.playerName)") }
            switch session.lookup {
            case .loading: return String(localized: "Loading lyrics…")
            case .loaded: return String(localized: "No lyrics found")
            case .failed: return String(localized: "Could not load lyrics")
            }
        case .plainOnly: return String(localized: "No synced lyrics")
        case .synced: return String(localized: "Waiting for \(session.playerName)")
        }
    }

    private var emptyDetail: String {
        if session.track == nil {
            return String(localized: "Open \(session.playerName) and play a song. This screen follows along.")
        }
        if session.availability == .instrumental {
            return String(localized: "This track is marked as instrumental.")
        }
        switch session.lookup {
        case .loading: return String(localized: "Looking for the lyrics of this song.")
        case .loaded: return String(localized: "No lyrics service has this song yet.")
        case .failed: return String(localized: "The app will keep trying while this song plays.")
        }
    }
}

/// A small flag that opens the timing of the current song.
private struct SongTimingBar: View {
    @EnvironmentObject private var session: LyricsSessionController
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isOpen.toggle() }
            } label: {
                Label(title, systemImage: session.songOffsetMs != nil || session.showsTimingWarning ? "flag.fill" : "flag")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .contentShape(Rectangle())
            }

            if isOpen {
                HStack(spacing: 12) {
                    step("Earlier", by: -100)
                    Text(verbatim: "\(session.currentOffsetMs) ms")
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                    step("Later", by: 100)
                }
                Text("Lyrics late? Tap Earlier. This changes only this song.")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.55))
                if session.songOffsetMs != nil {
                    Button("Use the default (\(String(session.lyricOffsetMs)) ms)") {
                        session.songOffsetMs = nil
                    }
                    .font(.caption.weight(.semibold))
                }
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    /// Orange only while the timing is in doubt. A song with its own timing is settled.
    private var color: Color {
        if session.showsTimingWarning { return .orange }
        return session.songOffsetMs != nil ? .white : .white.opacity(0.55)
    }

    private var title: String {
        if let offset = session.songOffsetMs { return String(localized: "This song: \(String(offset)) ms") }
        return session.showsTimingWarning
            ? String(localized: "Timing may be off")
            : String(localized: "Adjust timing")
    }

    private func step(_ title: LocalizedStringKey, by change: Int) -> some View {
        Button {
            session.songOffsetMs = min(max(session.currentOffsetMs + change, -5_000), 5_000)
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonRepeatBehavior(.enabled)
    }
}
