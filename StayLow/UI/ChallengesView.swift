import SwiftUI

/// Daily / Weekly / Global challenges with progress and Claim buttons.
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
    @State private var claimAllCenter: CGPoint = .zero
    @State private var ringsBump = 0
    @State private var gemsBump = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func inFlight(_ kind: RewardFlight.Kind) -> Int {
        flights.filter { $0.kind == kind }.reduce(0) { $0 + $1.amount }
    }

    private var resetNote: String {
        switch period {
        case .daily: return "New missions at midnight"
        case .weekly: return "New missions every Monday"
        case .overall: return "Claim each one once"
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
        VStack(spacing: 14) {
            PageHeader(title: "Missions", tint: .blue, onBack: onBack) {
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
            }

            HStack(spacing: 10) {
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

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(visibleChallenges) { challenge in
                        if challenge.id != visibleChallenges.first?.id {
                            Rectangle()
                                .fill(theme.divider)
                                .frame(height: 2)
                                .padding(.horizontal, 14)
                        }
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
                .padding(.bottom, 4)
                .modifier(Notepad(title: resetNote))
                .padding(.bottom, 10)
            }
            .id("\(period.rawValue)-\(overallCategory.rawValue)")
            .frame(maxHeight: .infinity, alignment: .top)

            claimAllButton
        }
        .padding(.vertical, 8)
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

    /// Every finished mission, in the other tabs too.
    private var claimAllButton: some View {
        let count = store.claimableCount
        return MenuButton(title: count > 0 ? "Claim all · \(count)" : "Claim all", style: .primary, isEnabled: count > 0, greysOut: true) {
            let paid = store.claimAll()
            Haptics.blast()
            if paid.rings > 0 { launch(.rings(paid.rings), from: claimAllCenter) }
            if paid.gems > 0 { launch(.gems(paid.gems), from: claimAllCenter) }
        }
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .named(Self.space))
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { claimAllCenter = $0 }
        .accessibilityIdentifier("missions-claim-all")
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
            GameChip(text: tab.title, selected: selected, size: 15, picked: (HomeKey.missions.fill, HomeKey.missions.edge, .white))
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
            GameChip(text: category.title, selected: selected, size: 13, height: 40, picked: (HomeKey.missions.fill, HomeKey.missions.edge, .white))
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
    @Environment(\.appTheme) private var theme
    let count: Int
    var meaning = "to claim"

    var body: some View {
        if count > 0 {
            Text("\(count)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .frame(minWidth: 22, minHeight: 22)
                .background(Capsule().fill(Color(red: 0.84, green: 0.12, blue: 0.17)))
                .background { if theme.isOutlined { Capsule().fill(.white).padding(-2) } }
                .accessibilityLabel("\(count) \(meaning)")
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
        HStack(alignment: .center, spacing: 10) {
            checkBox
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)

                BallTrack(fraction: fraction)
                    .accessibilityHidden(true)

                HStack(spacing: 8) {
                    Text(progressText)
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if canClaim { rewardLabel(16) }
                }
            }

            Group {
                if canClaim {
                    claimButton
                } else {
                    rewardLabel(23)
                        .opacity(isClaimed ? 0.45 : 1)
                }
            }
            .frame(width: 78)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .opacity(isClaimed ? 0.75 : 1)
    }

    private var checkBox: some View {
        let isDone = canClaim || isClaimed
        return MenuBox(
            fill: isDone ? Color(hex: 0x4FC45E) : theme.isLight ? Color(hex: 0xD5DDEC) : theme.secondaryStrongFill,
            edge: Color(hex: isDone ? 0x1F7A34 : theme.isLight ? 0x97A4B8 : 0x3D4A9E),
            radius: 15, depth: 3, shine: 0.3, rim: theme.cardRim
        )
            .frame(width: 30, height: 32)
            .overlay {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .black))
                        .foregroundStyle(.white)
                        .offset(y: -1.5)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(isClaimed ? "Claimed" : canClaim ? "Done" : "Not done yet")
    }

    private func rewardLabel(_ size: CGFloat) -> some View {
        HStack(spacing: 5) {
            switch challenge.reward {
            case .rings(let count):
                MenuIcon("home-ring", size: size)
                Text(count.formatted())
            case .gems(let count):
                MenuIcon("home-gem", size: size)
                Text(count.formatted())
            }
        }
        .font(.gameLabel(size > 20 ? 17 : 14))
        .foregroundStyle(theme.primaryText)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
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
            Text("Claim")
                .font(.gameLabel(15))
                .foregroundStyle(theme.game.onAccent)
                .frame(width: 78, height: 42)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.accent, edge: theme.game.accentEdge, radius: 14, depth: 5))
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .named(space))
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { buttonCenter = $0 }
        .accessibilityLabel("Claim \(title)")
    }
}

/// A spiral notepad: a red top with the rings, and the list on its paper.
private struct Notepad: ViewModifier {
    @Environment(\.appTheme) private var theme
    let title: String

    private static let red: CGFloat = 46

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.gameLabel(14))
                .foregroundStyle(.white)
                .padding(.top, 8)
                .frame(maxWidth: .infinity)
                .frame(height: Self.red)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .background {
            GameCard()
                .overlay(alignment: .top) {
                    let shape = UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous)
                    shape.fill(LinearGradient(colors: [Color(hex: 0xE5525B), Color(hex: 0xCF3540)], startPoint: .top, endPoint: .bottom))
                        .padding(.bottom, 3)
                        .background { shape.fill(Color(hex: 0xA9252F)) }
                        .frame(height: Self.red)
                        .padding(MenuInk.width)
                }
        }
        .overlay(alignment: .top) {
            HStack {
                ForEach(0..<7, id: \.self) { index in
                    if index > 0 { Spacer(minLength: 0) }
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0xF6F8FF), Color(hex: 0xC3CCE2), Color(hex: 0x97A2C0)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 8, height: 25)
                        .background(alignment: .bottom) { Circle().fill(Color(hex: 0x8E1B25)).frame(width: 9, height: 9).offset(y: 3) }
                }
            }
            .padding(.horizontal, 30)
            .offset(y: -15)
            .accessibilityHidden(true)
        }
        .padding(.top, 16)
    }
}
