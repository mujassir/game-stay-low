import SwiftUI

/// In a map level: the level, progress to the finish, and the ring share toward the stars.
struct LevelHUD: View {
    @Environment(\.appTheme) private var theme

    let level: Int
    let passed: Int
    let goal: Int
    let ringShare: Double
    let usedResume: Bool
    let usedBurst: Bool
    let feats: LevelFeats

    private var game: GamePalette { theme.game }
    private var starGoal: StarGoal? { LevelMap.level(level).starGoal }
    private var goalMet: Bool { starGoal?.isMet(feats) ?? true }

    var body: some View {
        VStack(spacing: 5) {
            Text(LevelMap.isBoss(level) ? "Boss · \(level)" : "Level \(level)")
                .font(.gameDisplay(13))
                .textCase(.uppercase)
                .foregroundStyle(LevelMap.isBoss(level) ? game.flame : game.text)
                .lineLimit(1)
            HStack(spacing: 6) {
                GameProgressBar(fraction: goal > 0 ? CGFloat(passed) / CGFloat(goal) : 0, color: game.accent)
                    .frame(width: 80)
                Text("\(passed)/\(goal)")
                    .font(.gameLabel(11))
                    .monospacedDigit()
                    .foregroundStyle(game.softText)
            }
            HStack(spacing: 6) {
                shareChip
                if usedResume {
                    usedMark("arrow.counterclockwise")
                }
                if usedBurst {
                    usedMark("burst.fill")
                }
                if let starGoal {
                    goalChip(starGoal)
                }
            }
        }
        .padding(.top, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var starsReached: Int {
        StarRating.stars(level: level, ringShare: ringShare, usedResume: usedResume, usedBurst: usedBurst, goalMet: goalMet)
    }

    /// The extra ★★★ goal: its progress, ticked when met, struck through when lost.
    private func goalChip(_ goal: StarGoal) -> some View {
        let met = goal.isMet(feats)
        let lost = goal.isLost(feats)
        return HStack(spacing: 3) {
            if met && !lost {
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .black))
            }
            Text(goal.chip(feats))
                .font(.gameLabel(11))
                .monospacedDigit()
                .strikethrough(lost)
        }
        .foregroundStyle(lost ? game.flame : met ? game.accentInk : game.softText)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background { Capsule().fill(game.key.opacity(0.8)) }
    }

    /// Rings collected as a share of those seen, with the 2- and 3-star marks.
    private var shareChip: some View {
        let percent = Int((ringShare * 100).rounded(.down))
        let color = starsReached == 3 ? game.gold : starsReached == 2 ? game.sky : game.softText
        return HStack(spacing: 4) {
            RingStyle.Icon(size: 11)
            Text("\(percent)%")
                .font(.gameLabel(11))
                .monospacedDigit()
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < starsReached ? "star.fill" : "star")
                    .font(.system(size: 8, weight: .heavy))
            }
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background { Capsule().fill(game.key.opacity(0.8)) }
    }

    /// A resume or Burst used: the third star is gone.
    private func usedMark(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(game.softText.opacity(0.6))
            .overlay {
                Rectangle()
                    .fill(game.flame)
                    .frame(width: 16, height: 2)
                    .rotationEffect(.degrees(-35))
            }
            .frame(width: 18, height: 18)
    }

    private var accessibilityText: String {
        var text = "Level \(level), \(passed) of \(goal) bars, \(Int(ringShare * 100)) percent of rings"
        if let starGoal {
            text += starGoal.isLost(feats) ? ", three star goal missed"
                : goalMet ? ", three star goal done" : ", three stars need \(starGoal.text)"
        }
        if usedResume || usedBurst { text += ", three stars no longer possible" }
        return text
    }
}

/// After the finish bar: the stars land one by one, then the rings, the boss rewards and the buttons.
struct LevelCompletePanel: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var leaderboard: LocalLeaderboard

    let result: LevelResult
    let onNext: () -> Void
    let onReplay: () -> Void
    let onMap: () -> Void

    @State private var shownStars = 0
    @State private var showsRewards = false
    @State private var showsButtons = false

    private var game: GamePalette { theme.game }
    private var level: MapLevel { LevelMap.level(result.level) }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: level.isBoss ? "Boss beaten!" : "Level \(result.level) passed", size: 26, color: level.isBoss ? game.flame : game.accentInk)

            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: i < shownStars ? "star.fill" : "star")
                        .font(.system(size: 44, weight: .heavy))
                        .foregroundStyle(i < shownStars ? game.gold : game.softText.opacity(0.35))
                        .scaleEffect(i < shownStars ? 1 : 0.85)
                        .offset(y: i == 1 ? -8 : 0)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(result.stars) of 3 stars")

            VStack(spacing: 4) {
                Text("Rings \(Int((result.ringShare * 100).rounded(.down)))%")
                    .font(.gameLabel(16))
                    .monospacedDigit()
                    .foregroundStyle(game.gold)
                if let missed = StarRating.missedReason(level: result.level, ringShare: result.ringShare, usedResume: result.usedResume, usedBurst: result.usedBurst, goal: result.starGoal, feats: result.feats) {
                    Text(missed)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(game.softText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .opacity(showsRewards ? 1 : 0)

            if hasRewards {
                VStack(spacing: 6) {
                    if result.reward.doubled {
                        rewardRow("Boss ×2", rewardText(rings: result.reward.extraRings, gems: result.reward.extraGems))
                    }
                    if result.reward.bonusGems > 0 {
                        rewardRow("Bonus", "+\(result.reward.bonusGems) gems")
                    }
                    if result.reward.newStarRings > 0 {
                        rewardRow("New stars", "+\(result.reward.newStarRings) rings")
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity)
                .background { GameCard(radius: 14) }
                .opacity(showsRewards ? 1 : 0)
                .scaleEffect(showsRewards ? 1 : 0.9)
            }

            BankPills(rings: leaderboard.totalRings, gems: leaderboard.totalGems)
                .opacity(showsRewards ? 1 : 0)

            VStack(spacing: 12) {
                MenuButton(title: "Next", style: .primary, action: onNext)
                HStack(spacing: 12) {
                    MenuButton(title: "Replay", action: onReplay)
                    MenuButton(title: "Map", action: onMap)
                }
            }
            .opacity(showsButtons ? 1 : 0)
            .allowsHitTesting(showsButtons)
        }
        .task { await reveal() }
    }

    private var hasRewards: Bool {
        result.reward.doubled || result.reward.bonusGems > 0 || result.reward.newStarRings > 0
    }

    private func rewardText(rings: Int, gems: Int) -> String {
        var parts: [String] = []
        if rings > 0 { parts.append("+\(rings) rings") }
        if gems > 0 { parts.append("+\(gems) gems") }
        return parts.isEmpty ? "nothing collected" : parts.joined(separator: ", ")
    }

    private func rewardRow(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name)
                .font(.gameLabel(13))
                .textCase(.uppercase)
                .foregroundStyle(game.softText)
            Spacer()
            Text(value)
                .font(.gameLabel(15))
                .monospacedDigit()
                .foregroundStyle(game.gem)
        }
        .accessibilityElement(children: .combine)
    }

    private func reveal() async {
        guard !reduceMotion else {
            shownStars = result.stars
            showsRewards = true
            showsButtons = true
            return
        }
        try? await Task.sleep(for: .milliseconds(450))
        for star in 1...result.stars {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { shownStars = star }
            Haptics.ring()
            try? await Task.sleep(for: .milliseconds(320))
        }
        withAnimation(.easeOut(duration: 0.35)) { showsRewards = true }
        if result.reward.bonusGems > 0 || result.stars == 3 {
            Haptics.celebrate()
        }
        try? await Task.sleep(for: .milliseconds(400))
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { showsButtons = true }
    }
}
