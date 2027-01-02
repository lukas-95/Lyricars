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
        let attributes = LyricsActivityAttributes(sessionName: "Lyricars")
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
            trackName: "Lyricars",
            artistName: "",
            currentLine: String(localized: "Session ended"),
            nextLine: "",
            isPlaying: false,
            status: String(localized: "Stopped")
        )
        await activity.end(
            ActivityContent(state: finalState, staleDate: nil),
            dismissalPolicy: .immediate
        )
        self.activity = nil
        lastState = nil
        WidgetCenter.shared.reloadTimelines(ofKind: "CarPlayLyricsWidget")
    }

    /// Clears lyrics left on CarPlay by an earlier run that iOS stopped without warning.
    func endLeftovers() {
        // Listed now, so a Live Activity that starts a moment later is safe.
        let leftovers = Activity<LyricsActivityAttributes>.activities
        Task {
            for existing in leftovers {
                await existing.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    /// Clears the lyrics while the app is closing. It waits, because iOS stops the app as soon as this returns.
    nonisolated static func endAllBeforeExit() {
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            for existing in Activity<LyricsActivityAttributes>.activities {
                await existing.end(nil, dismissalPolicy: .immediate)
            }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 2)
    }

    private func endAll() async {
        for existing in Activity<LyricsActivityAttributes>.activities {
            await existing.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
        lastState = nil
    }
}
