import SwiftUI

@main
struct StayLowApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
                .preferredColorScheme(.light)
                .statusBarHidden(true)
                // Invite links: https://staylow.io/join/?code=… or staylow://join?code=…,
                // and https://mujassir.com/staylow/join/?code=… from older versions.
                .onOpenURL { url in
                    NearbyMatch.shared.openInviteLink(url)
                }
                .onAppear {
                    NearbyMatch.shared.session = session
                    gameCenter.authenticate()
                    ProgressStore.shared.appBecameActive()
                }
        }
    }
}
