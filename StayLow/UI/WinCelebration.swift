import SwiftUI

/// The winner's moment before the results: confetti and a big "You Win!" that pops in.
struct WinCelebration: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let game = theme.game
        ZStack {
            if !reduceMotion {
                ConfettiBurst(colors: [game.accent, game.gold, game.sky, game.gem, game.flame])
                    .ignoresSafeArea()
            }
            VStack(spacing: 6) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.3), Color(red: 0.96, green: 0.64, blue: 0.08)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
                GameTitle(text: "You Win!", size: 52, color: game.accent)
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
            }
            .scaleEffect(shown ? 1 : 0.3)
            .opacity(shown ? 1 : 0)
            .rotationEffect(.degrees(shown ? 0 : -8))
        }
        .allowsHitTesting(false)
        .onAppear {
            Haptics.celebrate()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { shown = true }
        }
    }
}
