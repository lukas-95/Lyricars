import SwiftUI
import WidgetKit

struct LyricsWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedLyricsSnapshot
}

struct LyricsWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricsWidgetEntry {
        LyricsWidgetEntry(date: Date(), snapshot: .idle)
    }

    func getSnapshot(in context: Context, completion: @escaping (LyricsWidgetEntry) -> Void) {
        completion(LyricsWidgetEntry(date: Date(), snapshot: SharedLyricsStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricsWidgetEntry>) -> Void) {
        let entry = LyricsWidgetEntry(date: Date(), snapshot: SharedLyricsStore.load())
        // The app reloads this timeline when the lyric line changes.
        // WidgetKit still decides how often CarPlay actually redraws it.
        let next = Date().addingTimeInterval(15)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct LyricsHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CarPlayLyricsWidget", provider: LyricsWidgetProvider()) { entry in
            LyricsWidgetView(snapshot: entry.snapshot)
                .containerBackground(for: .widget) {
                    Color.black
                }
        }
        .configurationDisplayName("CarPlay Lyrics")
        .description("Current and next lyric line while a session is running.")
        .supportedFamilies([.systemSmall])
    }
}

struct LyricsWidgetView: View {
    var snapshot: SharedLyricsSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snapshot.currentLine)
                .font(.headline)
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            if !snapshot.nextLine.isEmpty {
                Text(snapshot.nextLine)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Text(snapshot.isPlaying ? snapshot.trackName : snapshot.status)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
