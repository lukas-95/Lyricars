import SwiftUI

@main
struct CarPlayLyricsApp: App {
    /// The one place that chooses the music player and the lyrics service.
    @StateObject private var session = LyricsSessionController(
        connector: SpotifyConnector(),
        lyricsClient: LRCLIBClient()
    )
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            session.handleScene(active: phase == .active)
        }
    }
}
