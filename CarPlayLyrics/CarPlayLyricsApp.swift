import SwiftUI

@main
struct CarPlayLyricsApp: App {
    @StateObject private var session = LyricsSessionController()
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
