import ActivityKit
import Foundation
import WidgetKit

@MainActor
final class LiveActivityController {
    private var activity: Activity<LyricsActivityAttributes>?
    private var lastState: LyricsActivityAttributes.ContentState?

    var isActive: Bool {
        activity != nil
    }

    func start(state: LyricsActivityAttributes.ContentState) async throws {
        await endAll()
        let attributes = LyricsActivityAttributes(sessionName: "CarPlay Lyrics")
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(180))
        activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
        lastState = state
    }

    func update(state: LyricsActivityAttributes.ContentState) async {
        guard let activity else { return }
        guard state != lastState else { return }
        lastState = state
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(180))
        await activity.update(content)
        WidgetCenter.shared.reloadTimelines(ofKind: "CarPlayLyricsWidget")
    }

    func end() async {
        guard let activity else { return }
        let finalState = lastState ?? LyricsActivityAttributes.ContentState(
            trackName: "CarPlay Lyrics",
            artistName: "",
            currentLine: "Session ended",
            nextLine: "",
            isPlaying: false,
            status: "Stopped"
        )
        await activity.end(
            ActivityContent(state: finalState, staleDate: nil),
            dismissalPolicy: .immediate
        )
        self.activity = nil
        lastState = nil
        WidgetCenter.shared.reloadTimelines(ofKind: "CarPlayLyricsWidget")
    }

    private func endAll() async {
        for existing in Activity<LyricsActivityAttributes>.activities {
            await existing.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
        lastState = nil
    }
}
