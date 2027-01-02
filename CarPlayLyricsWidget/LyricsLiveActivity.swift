import ActivityKit
import SwiftUI
import WidgetKit

struct LyricsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricsActivityAttributes.self) { context in
            LiveActivityLockScreenView(state: context.state)
                .activityBackgroundTint(Color.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.isPlaying ? "Playing" : "Paused")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.artistName)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.currentLine)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        if !context.state.nextLine.isEmpty {
                            Text(context.state.nextLine)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: "quote.bubble.fill")
                    .foregroundStyle(.white)
            } compactTrailing: {
                Text(context.state.currentLine)
                    .font(.caption2)
                    .lineLimit(1)
                    .foregroundStyle(.white)
            } minimal: {
                Image(systemName: "quote.bubble.fill")
                    .foregroundStyle(.white)
            }
        }
        .supplementalActivityFamilies([.small])
    }
}

struct LiveActivityLockScreenView: View {
    @Environment(\.activityFamily) private var activityFamily
    var state: LyricsActivityAttributes.ContentState

    var body: some View {
        if activityFamily == .small {
            carPlayBody
        } else {
            lockScreenBody
        }
    }

    private var lockScreenBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(state.trackName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                Spacer()
                Text(state.isPlaying ? state.artistName : String(localized: "Paused"))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Text(state.currentLine)
                .font(.title2.bold())
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            if !state.nextLine.isEmpty {
                Text(state.nextLine)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(2)
            }
        }
        .padding(16)
    }

    private var textPoints: CGFloat { CGFloat(state.textSize) }

    /// CarPlay fixes the card's size (240x100 points at most), so the chosen text size decides how many
    /// lines of the song fit. The current line comes first, and only whole lines follow it.
    private var carPlayBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .vertical) {
                ForEach(Array((0...state.upcomingLines.count).reversed()), id: \.self) { count in
                    carPlayLines(upcoming: count)
                }
                shrunkCurrentLine
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if state.isPaused {
                Label("Paused", systemImage: "pause.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func carPlayLines(upcoming count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(state.currentLine)
                .font(.system(size: textPoints, weight: .bold))
                .foregroundStyle(.white.opacity(state.isPlaying ? 1 : 0.6))
            ForEach(0..<count, id: \.self) { index in
                Text(state.upcomingLines[index])
                    .font(.system(size: textPoints, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// For a line too long for the card at the chosen size.
    private var shrunkCurrentLine: some View {
        Text(state.currentLine)
            .font(.system(size: textPoints, weight: .bold))
            .foregroundStyle(.white.opacity(state.isPlaying ? 1 : 0.6))
            .lineLimit(max(3, LyricTextSize.upcomingLineCount(points: state.textSize) + 1))
            .minimumScaleFactor(min(1, 13 / textPoints))
    }
}
