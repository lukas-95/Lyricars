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
                Text(state.isPlaying ? state.artistName : "Paused")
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

    private var carPlayBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(state.currentLine)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            if !state.nextLine.isEmpty {
                Text(state.nextLine)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Text(state.isPlaying ? state.trackName : "Paused · \(state.trackName)")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
