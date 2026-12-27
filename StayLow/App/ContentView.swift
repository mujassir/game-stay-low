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
        .alert(
            "Game Center",
            isPresented: Binding(
                get: { gameCenter.statusMessage != nil },
                set: { if !$0 { gameCenter.statusMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                gameCenter.statusMessage = nil
            }
        } message: {
            Text(gameCenter.statusMessage ?? "")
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
