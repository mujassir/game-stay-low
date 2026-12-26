import SwiftUI

/// Minutes and seconds until `date`, as "m:ss".
private func countdown(to date: Date, now: Date) -> String {
    let seconds = max(0, Int(date.timeIntervalSince(now).rounded(.up)))
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

/// Hearts left and the time to the next one, on the map.
struct HeartsBadge: View {
    @ObservedObject private var store = HeartsStore.shared
    @Environment(\.appTheme) private var theme

    var body: some View {
        let game = theme.game
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let hearts = store.hearts.settled(now: context.date)
            HStack(spacing: 5) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(game.flame)
                Text("\(hearts.count)")
                    .font(.gameLabel(15))
                    .monospacedDigit()
                    .foregroundStyle(game.text)
                if let next = hearts.nextHeart(now: context.date) {
                    Text(countdown(to: next, now: context.date))
                        .font(.gameLabel(13))
                        .monospacedDigit()
                        .foregroundStyle(game.softText)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background { Capsule().fill(game.key) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText(hearts, now: context.date))
        }
    }

    private func accessibilityText(_ hearts: Hearts, now: Date) -> String {
        var text = "\(hearts.count) of \(Hearts.max) hearts"
        if let next = hearts.nextHeart(now: now) {
            text += ", next in \(countdown(to: next, now: now))"
        }
        return text
    }
}

/// One line for the level fail screen: hearts left for a retry, and when the next comes back.
struct HeartsLeftLine: View {
    @ObservedObject private var store = HeartsStore.shared
    @Environment(\.appTheme) private var theme

    var body: some View {
        let game = theme.game
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let hearts = store.hearts.settled(now: context.date)
            let next = hearts.nextHeart(now: context.date)
            HStack(spacing: 5) {
                Image(systemName: hearts.count > 0 ? "heart.fill" : "heart.slash.fill")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(game.flame)
                Text(hearts.count == 1 ? "1 heart left" : hearts.count == 0 ? "No hearts left" : "\(hearts.count) hearts left")
                    .font(.gameLabel(14))
                    .foregroundStyle(game.text)
                if let next {
                    Text("· next in \(countdown(to: next, now: context.date))")
                        .font(.gameLabel(13))
                        .monospacedDigit()
                        .foregroundStyle(game.softText)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background { Capsule().fill(game.key) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(next.map { "\(hearts.count) of \(Hearts.max) hearts left, next in \(countdown(to: $0, now: context.date))" }
                                ?? "\(hearts.count) of \(Hearts.max) hearts left")
        }
    }
}

/// Shown when a level needs a heart and none are left: wait, refill with gems, or play Arcade.
struct OutOfHeartsSheet: View {
    @ObservedObject private var notifications = GameNotifications.shared
    @ObservedObject private var store = HeartsStore.shared
    @ObservedObject private var leaderboard = LocalLeaderboard.shared
    @Environment(\.appTheme) private var theme

    let onPlayArcade: () -> Void
    let onClose: () -> Void

    var body: some View {
        let game = theme.game
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let hearts = store.hearts.settled(now: context.date)
            VStack(spacing: 14) {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(game.softText)
                            .frame(width: 36, height: 36)
                            .background { Circle().fill(game.key) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }

                Image(systemName: hearts.count > 0 ? "heart.fill" : "heart.slash.fill")
                    .font(.system(size: 44, weight: .heavy))
                    .foregroundStyle(game.flame)

                Text(hearts.count > 0 ? "Hearts are back" : "Out of hearts")
                    .font(.gameDisplay(22))
                    .textCase(.uppercase)
                    .foregroundStyle(game.text)

                if let next = hearts.nextHeart(now: context.date), hearts.count == 0 {
                    Text("Next heart in \(countdown(to: next, now: context.date))")
                        .font(.gameLabel(15))
                        .monospacedDigit()
                        .foregroundStyle(game.softText)
                } else {
                    Text("\(hearts.count) of \(Hearts.max) hearts")
                        .font(.gameLabel(15))
                        .foregroundStyle(game.softText)
                }

                Text("New levels from Zone 2 cost a heart. Pass the level and you get it back. Replays are free.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(game.softText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 10) {
                    if hearts.count > 0 {
                        MenuButton(title: "Back to the map", style: .primary, action: onClose)
                    } else {
                        Button {
                            Haptics.ui()
                            if store.buyRefill() {
                                Haptics.celebrate()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text("Refill")
                                    .font(.gameDisplay(16))
                                    .textCase(.uppercase)
                                Image(systemName: "diamond.fill")
                                    .font(.system(size: 13, weight: .heavy))
                                    .foregroundStyle(game.gem)
                                Text("\(Hearts.refillGems)")
                                    .font(.gameDisplay(16))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(theme.primaryButtonText)
                            .frame(maxWidth: .infinity, minHeight: 54)
                        }
                        .buttonStyle(GameKeyStyle(fill: game.accent, edge: game.accentEdge))
                        .opacity(canRefill ? 1 : 0.38)
                        .disabled(!canRefill)
                        .accessibilityLabel("Refill hearts for \(Hearts.refillGems) gems")

                        if !canRefill {
                            Text("You have \(leaderboard.totalGems) gems")
                                .font(.gameLabel(12))
                                .foregroundStyle(game.softText)
                        }
                    }
                    MenuButton(title: "Play Arcade", action: onPlayArcade)
                    if hearts.count == 0 { notifyRow }
                }
            }
            .padding(18)
            .frame(maxWidth: 420)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(theme.panelFill)
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(theme.panelStroke, lineWidth: 2)
                    }
                    .shadow(color: theme.panelShadow, radius: 20, y: 8)
            }
        }
    }

    @ViewBuilder
    private var notifyRow: some View {
        let game = theme.game
        if notifications.isOn(.hearts) {
            Label("We'll tell you when they're full", systemImage: "bell.fill")
                .font(.gameLabel(13))
                .foregroundStyle(game.softText)
                .frame(minHeight: 44)
        } else {
            Button {
                Haptics.ui()
                notifications.set(.hearts, on: true)
            } label: {
                Label("Tell me when hearts are full", systemImage: "bell")
                    .font(.gameLabel(14))
                    .foregroundStyle(game.text)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var canRefill: Bool {
        leaderboard.totalGems >= Hearts.refillGems
    }
}
