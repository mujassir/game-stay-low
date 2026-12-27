import SwiftUI

/// The winner's moment before the results: confetti and a big "You Win!" that pops in.
struct WinCelebration: View {
    /// Why: "Last One Standing".
    let reason: String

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
                PlaceTrophy(place: 1, size: 84)
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
                GameTitle(text: "You Win!", size: 52, color: game.accent, tint: .gold)
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
                Text(reason)
                    .font(.gameLabel(17))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.controlLabel)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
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
