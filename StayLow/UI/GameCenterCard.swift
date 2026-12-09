import SwiftUI

/// Settings section for Game Center: who is signed in, their place on the board,
/// and a button into Game Center (or a nudge to sign in).
struct GameCenterCard: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var gameCenter: GameCenterManager

    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Game Center")
                    .font(.gameLabel(14))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.controlLabel)
                Spacer()
                status
            }

            HStack(spacing: 12) {
                avatar
                VStack(alignment: .leading, spacing: 3) {
                    Text(gameCenter.isAuthenticated ? gameCenter.localPlayerName : "Not signed in")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            // Best time stays hidden: the board still holds points from the first build.
            if gameCenter.isAuthenticated, let rank = gameCenter.survivalRank {
                stat("World rank", "#\(rank.formatted())", icon: "trophy.fill", tint: theme.game.gold)
                    .transition(.opacity)
            }

            if gameCenter.isAuthenticated, !gameCenter.achievements.isEmpty {
                achievementsRow
                    .transition(.opacity)
            }

            Button {
                Haptics.ui()
                onOpen()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text(gameCenter.isAuthenticated ? "Open Game Center" : "Sign In")
                        .font(.gameLabel(14))
                        .tracking(0.3)
                        .textCase(.uppercase)
                }
                .foregroundStyle(theme.primaryButtonText)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(GameKeyStyle(fill: theme.game.accent, edge: theme.game.accentEdge, radius: 12, depth: 4))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background { GameCard() }
        .animation(.easeOut(duration: 0.2), value: gameCenter.survivalRank)
        .animation(.easeOut(duration: 0.2), value: gameCenter.achievements)
        .animation(.easeOut(duration: 0.2), value: gameCenter.isAuthenticated)
        .task(id: gameCenter.isAuthenticated) {
            await gameCenter.refreshPlayerDetails()
        }
    }

    private var achievementsRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Achievements")
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(theme.mutedText)
                Spacer()
                Text("\(gameCenter.achievements.filter(\.earned).count) of \(gameCenter.achievements.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
            }
            Button {
                Haptics.ui()
                gameCenter.presentAchievements()
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(badgePreview) { badge in
                        AchievementBadgeView(badge: badge)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens your achievements in Game Center")
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme.secondaryStrongFill.opacity(0.6))
        }
    }

    /// Badges in the row: earned first, then the next locked ones, at most `maxBadges`.
    /// Each badge is 50 points wide, so showing all of them would push the card, and the
    /// whole Settings page, wider than the screen. The rest are a tap away in Game Center.
    private var badgePreview: [AchievementBadge] {
        let earned = gameCenter.achievements.filter(\.earned)
        let locked = gameCenter.achievements.filter { !$0.earned }
        return Array((earned + locked).prefix(Self.maxBadges))
    }

    /// Fits the narrowest iPhone (375 points) with room to spare.
    private static let maxBadges = 4

    private var subtitle: String {
        guard gameCenter.isAuthenticated else {
            return "Sign in to Game Center in your iPhone Settings to join the world leaderboard."
        }
        let alias = gameCenter.localPlayerAlias
        return alias.isEmpty || alias == gameCenter.localPlayerName ? "Signed in" : "@\(alias)"
    }

    private var status: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(gameCenter.isAuthenticated ? theme.game.accent : theme.mutedText.opacity(0.5))
                .frame(width: 8, height: 8)
            Text(gameCenter.isAuthenticated ? "Connected" : "Offline")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.mutedText)
        }
    }

    private var avatar: some View {
        ZStack {
            Circle().fill(theme.secondaryStrongFill)
            if let photo = gameCenter.playerPhoto {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(theme.game.keyEdge, lineWidth: 2) }
        .accessibilityHidden(true)
    }

    private func stat(_ title: String, _ value: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(theme.mutedText)
                Text(value)
                    .font(.gameLabel(16))
                    .monospacedDigit()
                    .foregroundStyle(theme.primaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme.secondaryStrongFill.opacity(0.6))
        }
        .accessibilityElement(children: .combine)
    }
}

/// A round badge: the achievement's own art when earned, a locked medal when not.
private struct AchievementBadgeView: View {
    @Environment(\.appTheme) private var theme
    let badge: AchievementBadge

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(badge.earned ? theme.game.gold.opacity(0.22) : theme.game.key)
                if let image = badge.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .clipShape(Circle())
                } else {
                    Image(systemName: badge.earned ? "medal.fill" : "lock.fill")
                        .font(.system(size: badge.earned ? 24 : 18, weight: .bold))
                        .foregroundStyle(badge.earned ? theme.game.gold : theme.mutedText.opacity(0.6))
                }
            }
            .frame(width: 50, height: 50)
            .overlay {
                Circle().strokeBorder(badge.earned ? theme.game.gold : theme.game.keyEdge, lineWidth: badge.earned ? 2.5 : 1.5)
            }
            .saturation(badge.earned ? 1 : 0)
            Text(badge.title)
                .font(.system(size: 11, weight: .bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(badge.earned ? theme.primaryText : theme.mutedText)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.title), \(badge.earned ? "earned" : "locked"). \(badge.detail)")
    }
}
