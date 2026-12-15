import SwiftUI

@main
struct StayLowApp: App {
    @StateObject private var gameCenter = GameCenterManager.shared
    @StateObject private var session = GameSession()
    @StateObject private var leaderboard = LocalLeaderboard.shared
    @ObservedObject private var settings = AppSettings.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(gameCenter)
                .environmentObject(session)
                .environmentObject(settings)
                .environmentObject(leaderboard)
                .preferredColorScheme(settings.appearance.preferredColorScheme)
                .statusBarHidden(true)
                // Invite links: https://mujassir.com/staylow/join/?code=… or staylow://join?code=…
                .onOpenURL { url in
                    NearbyMatch.shared.openInviteLink(url)
                }
                .onAppear {
                    NearbyMatch.shared.session = session
                    gameCenter.authenticate()
                }
        }
    }
}
