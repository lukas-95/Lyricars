import SwiftUI

struct RootView: View {
    @EnvironmentObject private var session: LyricsSessionController
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if session.isSignedIn {
                    NowPlayingView()
                } else {
                    SignInView()
                }
            }
            .navigationTitle("CarPlay Lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings") { showSettings = true }
                        .foregroundStyle(.white)
                }
            }
            .toolbarBackground(Color.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(session)
            }
        }
        .tint(.white)
    }
}
