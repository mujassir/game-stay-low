import SwiftUI
import SpriteKit
import UIKit

struct ContentView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var gameCenter: GameCenterManager
    @Environment(\.colorScheme) private var colorScheme

    private var theme: AppTheme {
        AppTheme.resolve(colorScheme: colorScheme)
    }

    var body: some View {
        ZStack {
            PlayBackdrop(
                zone: session.mapLevel.map(LevelMap.zoneNumber(ofLevel:)),
                room: session.state == .title ? nil : session.room,
                isLight: colorScheme == .light
            )
                .ignoresSafeArea()

            GameCanvasView(session: session)
                .ignoresSafeArea()

            GameOverlayView()
        }
        .background(theme.canvas.ignoresSafeArea())
        // Before the theme is set, so the demo pages get it too.
        .accountDemo()
        .environment(\.appTheme, theme)
        .onChange(of: session.state, initial: true) { _, state in
            switch state {
            case .play, .countdown: SoundManager.shared.play(.game)
            case .dead: SoundManager.shared.playDeath(atBottom: session.diedAtBottom)
            case .title, .paused, .cleared: SoundManager.shared.play(.menu)
            }
        }
        .onChange(of: session.level, initial: true) { _, level in
            SoundManager.shared.setGameLevel(level)
        }
        .gamePrompt($gameCenter.statusMessage) { message in
            .note("Game Center", message)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            session.clearMove()
            if session.state == .play {
                session.requestPause()
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(GameCenterManager.shared)
        .environmentObject(GameSession())
        .environmentObject(AppSettings.shared)
        .environmentObject(LocalLeaderboard.shared)
}
