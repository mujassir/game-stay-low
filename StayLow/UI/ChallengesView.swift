import SwiftUI

/// Daily / Weekly / Overall challenges with progress and Claim buttons.
struct ChallengesView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var leaderboard: LocalLeaderboard
    @ObservedObject private var store = ChallengeStore.shared

    let onBack: () -> Void

    @State private var period: ChallengePeriod = .daily
    @State private var overallCategory: OverallCategory = .levels

    private static let space = "missions"
    /// Rewards on their way to the bank pills; the pills hold back what hasn't landed yet.
    @State private var flights: [RewardFlight] = []
    @State private var ringPill: CGPoint = .zero
    @State private var gemPill: CGPoint = .zero
    @State private var ringsBump = 0
    @State private var gemsBump = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func inFlight(_ kind: RewardFlight.Kind) -> Int {
        flights.filter { $0.kind == kind }.reduce(0) { $0 + $1.amount }
    }

    private var resetNote: String {
        switch period {
        case .daily: return "New missions at midnight."
        case .weekly: return "New missions every Monday."
        case .overall: return "Claim each one once."
        }
    }

    private var visibleChallenges: [Challenge] {
        switch period {
        case .daily, .weekly:
            return Challenge.list(period)
        case .overall:
            return Challenge.list(overall: overallCategory)
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Missions")

            BankPills(
                rings: leaderboard.totalRings - inFlight(.rings),
                gems: leaderboard.totalGems - inFlight(.gems),
                ringsBump: ringsBump,
                gemsBump: gemsBump,
                space: Self.space
            ) { rings, gems in
                ringPill = rings
                gemPill = gems
            }

            HStack(spacing: 8) {
                ForEach(ChallengePeriod.allCases) { tab in
                    periodTab(tab)
                }
            }

            if period == .overall {
                HStack(spacing: 6) {
                    ForEach(OverallCategory.allCases) { category in
                        overallTab(category)
                    }
                }
            }

            Text(resetNote)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.mutedText)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(visibleChallenges) { challenge in
                        ChallengeRow(
                            challenge: challenge,
                            value: store.value(challenge),
                            target: store.target(challenge),
                            maxLevel: store.progress.maxLevel,
                            isClaimed: store.isClaimed(challenge),
                            canClaim: store.canClaim(challenge),
                            space: Self.space
                        ) { buttonCenter in
                            let reward = challenge.reward
                            if store.claim(challenge) {
                                Haptics.blast()
                                launch(reward, from: buttonCenter)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .id("\(period.rawValue)-\(overallCategory.rawValue)")
            .frame(maxHeight: 520)

            MenuButton(title: "Back") {
                Haptics.ui()
                onBack()
            }
        }
        .padding(.vertical, 16)
        .coordinateSpace(name: Self.space)
        .overlay {
            ZStack {
                ForEach(flights) { flight in
                    RewardFlightView(
                        flight: flight,
                        to: flight.kind == .rings ? ringPill : gemPill
                    ) {
                        land(flight)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .onAppear { store.refresh() }
    }

    /// Sends the claimed reward flying from the button to its pill.
    private func launch(_ reward: ChallengeReward, from point: CGPoint) {
        guard !reduceMotion else { return }
        switch reward {
        case .rings(let count):
            flights += RewardFlight.burst(.rings, total: count, from: point)
        case .gems(let count):
            flights += RewardFlight.burst(.gems, total: count, from: point)
        }
    }

    private func land(_ flight: RewardFlight) {
        flights.removeAll { $0.id == flight.id }
        switch flight.kind {
        case .rings: ringsBump += 1
        case .gems: gemsBump += 1
        }
        Haptics.ring()
    }

    private func periodTab(_ tab: ChallengePeriod) -> some View {
        let selected = tab == period
        return Button {
            Haptics.ui()
            period = tab
        } label: {
            GameChip(text: tab.title, selected: selected)
                .overlay(alignment: .topTrailing) {
                    NotificationBadge(count: store.claimableCount(tab))
                        .offset(x: 6, y: -6)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func overallTab(_ category: OverallCategory) -> some View {
        let selected = category == overallCategory
        return Button {
            Haptics.ui()
            overallCategory = category
        } label: {
            GameChip(text: category.title, selected: selected, size: 12, height: 44)
                .overlay(alignment: .topTrailing) {
                    NotificationBadge(count: store.claimableCount(category))
                        .offset(x: 6, y: -6)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.accessibilityTitle)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Red count bubble; hidden at zero.
struct NotificationBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text("\(count)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .frame(minWidth: 22, minHeight: 22)
                .background(Capsule().fill(Color(red: 0.90, green: 0.18, blue: 0.20)))
                .accessibilityLabel("\(count) to claim")
        }
    }
}

private struct ChallengeRow: View {
    @Environment(\.appTheme) private var theme

    let challenge: Challenge
    let value: Int
    let target: Int
    let maxLevel: Int
    let isClaimed: Bool
    let canClaim: Bool
    let space: String
    /// Gets the Claim button's center, for the reward to fly from.
    let onClaim: (CGPoint) -> Void

    @State private var buttonCenter: CGPoint = .zero

    private var fraction: CGFloat {
        CGFloat(value) / CGFloat(max(1, target))
    }

    private var title: String {
        challenge.metric == .nextMaxLevel ? "\(challenge.title): reach level \(target)" : challenge.title
    }

    private var progressText: String {
        switch challenge.metric {
        case .playSeconds:
            if target >= 3600 {
                let hours = (Double(value) / 3600 * 10).rounded(.down) / 10
                return "\(hours.formatted()) / \(target / 3600) h"
            }
            if target > 60 {
                return "\(value / 60) / \(target / 60) min"
            }
            return "\(value) / \(target) s"
        case .consecutiveDays, .playDays, .daysSinceInstall:
            return "\(value) / \(target) days"
        case .nextMaxLevel:
            return "Today \(value) / \(target) · Max \(maxLevel)"
        case .beatMaxLevelTimes:
            return "\(value) / \(target) · Max \(maxLevel)"
        default:
            return "\(value.formatted()) / \(target.formatted())"
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)

                GameProgressBar(fraction: fraction, color: fraction >= 1 ? theme.game.accent : RingStyle.gold)

                HStack(spacing: 8) {
                    Text(progressText)
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(theme.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    rewardLabel
                }
            }

            claimButton
        }
        .padding(12)
        .background {
            GameCard(radius: 16, outline: canClaim ? theme.game.accentInk : .clear)
        }
    }

    private var rewardLabel: some View {
        HStack(spacing: 4) {
            switch challenge.reward {
            case .rings(let count):
                RingStyle.Icon(size: 14)
                Text(count.formatted())
            case .gems(let count):
                GemStyle.Icon(size: 15)
                Text(count.formatted())
            }
        }
        .font(.gameLabel(13))
        .foregroundStyle(theme.primaryText)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rewardDescription)
    }

    private var rewardDescription: String {
        switch challenge.reward {
        case .rings(let count): return "Reward \(count) rings"
        case .gems(let count): return "Reward \(count) gems"
        }
    }

    private var claimButton: some View {
        Button { onClaim(buttonCenter) } label: {
            Group {
                if isClaimed {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                } else {
                    Text("Claim")
                        .font(.gameLabel(12))
                        .tracking(0.3)
                        .textCase(.uppercase)
                }
            }
            .foregroundStyle(canClaim ? theme.primaryButtonText : theme.mutedText)
            .frame(width: 70, height: 44)
        }
        .buttonStyle(GameKeyStyle(
            fill: canClaim ? theme.game.accent : theme.secondaryStrongFill,
            edge: canClaim ? theme.game.accentEdge : .clear,
            radius: 12,
            depth: 4
        ))
        .disabled(!canClaim)
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .named(space))
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { buttonCenter = $0 }
        .accessibilityLabel(isClaimed ? "\(title), claimed" : "Claim \(title)")
    }
}
