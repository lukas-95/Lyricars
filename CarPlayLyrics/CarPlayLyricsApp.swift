import SwiftUI
import UIKit

@main
struct CarPlayLyricsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    /// The one place that chooses the music player and the lyrics service.
    @StateObject private var session = Self.makeSession()
    #if DEBUG
    @State private var startedDemo = false
    #endif
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            session.handleScene(active: phase == .active)
            #if DEBUG
            // The demo starts its own session, so it can be tested without tapping anything.
            if phase == .active, DemoConnector.isRequested, !startedDemo {
                startedDemo = true
                Task { await session.startSession() }
            }
            #endif
        }
    }

    private static func makeSession() -> LyricsSessionController {
        #if DEBUG
        if DemoConnector.isRequested {
            return LyricsSessionController(connector: DemoConnector(), lyricsClient: DemoLyrics())
        }
        #endif
        Task.detached(priority: .background) { LyricsCache.tidy() }
        return LyricsSessionController(connector: AppleMusicConnector(), lyricsClient: LRCLIBClient(fallback: LRCMuxClient()))
    }
}

/// SwiftUI views are already gone when iOS closes the app, so they cannot react to it. The app delegate can.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func applicationWillTerminate(_ application: UIApplication) {
        LiveActivityController.endAllBeforeExit()
    }
}
