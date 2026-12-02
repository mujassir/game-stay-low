import SwiftUI

/// Daily / Weekly / Overall challenges with progress and Claim buttons.
struct ChallengesView: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject private var store = ChallengeStore.shared

    let onBack: () -> Void

    @State private var period: ChallengePeriod = .daily

    private var resetNote: String {
        switch period {
        case .daily: return "New missions at midnight."
        case .weekly: return "New missions every Monday."
        case .overall: return "Claim each one once."
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Missions")
                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                .tracking(3)
                .textCase(.uppercase)
                .foregroundStyle(theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(spacing: 8) {
                ForEach(ChallengePeriod.allCases) { tab in
                    tabButton(tab)
                }
            }

            Text(resetNote)
                .font(.system(size: 12, weight: .regular, design: .monospaced))
                .foregroundStyle(theme.mutedText)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(Challenge.list(period)) { challenge in
                        ChallengeRow(
                            challenge: challenge,
                            value: store.value(challenge),
                            target: store.target(challenge),
                            maxLevel: store.progress.maxLevel,
                            isClaimed: store.isClaimed(challenge),
                            canClaim: store.canClaim(challenge)
                        ) {
                            if store.claim(challenge) {
                                Haptics.blast()
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .id(period)
            .frame(maxHeight: 520)

            MenuButton(title: "Back") {
                Haptics.ui()
                onBack()
            }
        }
        .padding(.vertical, 16)
        .onAppear { store.refresh() }
    }

    private func tabButton(_ tab: ChallengePeriod) -> some View {
        let selected = tab == period
        return Button {
            Haptics.ui()
            period = tab
        } label: {
            Text(tab.title)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .tracking(1)
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(selected ? theme.appearanceSelectedText : theme.appearanceIdleText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(selected ? theme.appearanceSelectedFill : theme.appearanceIdleFill)
                }
                .overlay(alignment: .topTrailing) {
                    NotificationBadge(count: store.claimableCount(tab))
                        .offset(x: 6, y: -6)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
    let onClaim: () -> Void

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
        default:
            return "\(value.formatted()) / \(target.formatted())"
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.divider)
                        Capsule()
                            .fill(fraction >= 1 ? Color.green : RingStyle.gold)
                            .frame(width: geo.size.width * fraction)
                    }
                }
                .frame(height: 6)
                .accessibilityHidden(true)

                HStack(spacing: 8) {
                    Text(progressText)
                        .font(.system(size: 12, weight: .regular, design: .monospaced))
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
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.panelFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(canClaim ? RingStyle.gold : theme.panelStroke, lineWidth: canClaim ? 1.5 : 1)
                }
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
        .font(.system(size: 13, weight: .bold, design: .monospaced))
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
        Button(action: onClaim) {
            Group {
                if isClaimed {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                } else {
                    Text("Claim")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .textCase(.uppercase)
                }
            }
            .foregroundStyle(canClaim ? theme.primaryButtonText : theme.mutedText)
            .frame(width: 70, height: 44)
            .background {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(canClaim ? theme.primaryButtonFill : theme.secondaryStrongFill)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canClaim)
        .accessibilityLabel(isClaimed ? "\(title), claimed" : "Claim \(title)")
    }
}
