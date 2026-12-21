import SwiftUI

/// Home → Arcade: the endless game, alone at the top, then with friends.
struct ArcadeView: View {
    let best: Int
    let onMultiplayer: () -> Void
    let onInvite: () -> Void
    let onEnterCode: () -> Void
    let onFriends: () -> Void
    let onSinglePlayer: () -> Void
    let onBack: () -> Void

    @ObservedObject private var profile = PlayerProfile.shared
    @ObservedObject private var match = NearbyMatch.shared
    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    var body: some View {
        VStack(spacing: 18) {
            PageHeader(title: "Arcade", onBack: onBack)

            ScrollView {
                VStack(spacing: 16) {
                    singlePlayerButton
                    togetherCard
                    FriendsRow(onOpen: onFriends)
                    gamesRow
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 16)
    }

    // MARK: - With friends

    private var togetherCard: some View {
        VStack(spacing: 16) {
            seats

            VStack(spacing: 6) {
                Text("Play Together")
                    .font(.gameDisplay(24))
                    .textCase(.uppercase)
                    .foregroundStyle(game.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text("Up to \(MatchRules.maxPlayers) players, nearby or online.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(game.softText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                Haptics.ui()
                onMultiplayer()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 18, weight: .bold))
                        .accessibilityHidden(true)
                    Text("Multiplayer")
                        .font(.gameDisplay(20))
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(game.onAccent)
                .frame(maxWidth: .infinity, minHeight: 62)
            }
            .buttonStyle(GameKeyStyle(fill: game.accent, edge: game.accentEdge, radius: 20, depth: 7))

            HStack(spacing: 12) {
                smallButton("Invite", icon: "square.and.arrow.up", action: onInvite)
                    .accessibilityHint("Shares a link to your game")
                smallButton("Enter Code", icon: "keyboard", action: onEnterCode)
                    .accessibilityHint("Joins a friend's game")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.91, green: 0.88, blue: 0.99), Color(red: 0.85, green: 0.81, blue: 0.97)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(game.gem.opacity(0.25), lineWidth: 1.5)
                }
        }
    }

    /// The player, and a place for each friend: tapping one invites.
    private var seats: some View {
        HStack(spacing: 12) {
            AvatarView(avatar: profile.me?.avatar, name: match.displayName, size: 56)
                .padding(3)
                .overlay { Circle().strokeBorder(game.gem.opacity(0.7), lineWidth: 3) }
            ForEach(1..<MatchRules.maxPlayers, id: \.self) { _ in
                Button {
                    Haptics.ui()
                    onInvite()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(game.softText)
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(.white.opacity(0.45)))
                        .overlay {
                            Circle().strokeBorder(game.softText.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        // The Invite button says the same.
        .accessibilityHidden(true)
    }

    private func smallButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.gameLabel(13))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(theme.controlLabel)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 12, depth: 4))
    }

    // MARK: - What there is to play

    private var gamesRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Games to play together")
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            gameLine("Survive", "Last one standing wins.", icon: "shield.fill", color: game.accentInk)
            gameLine("Sprint", "Best score, or first to the target.", icon: "stopwatch.fill", color: game.gold)
            gameLine("Tag Team", "Rescue your partner with rings.", icon: "person.2.fill", color: game.gem)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GameCard() }
    }

    private func gameLine(_ title: String, _ text: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
                Text(text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Alone

    private var singlePlayerButton: some View {
        Button {
            Haptics.ui()
            onSinglePlayer()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "person.fill")
                    .font(.system(size: 16, weight: .bold))
                    .accessibilityHidden(true)
                Text("Single Player")
                    .font(.gameLabel(15))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                if best > 0 {
                    HStack(spacing: 5) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 12, weight: .bold))
                            .accessibilityHidden(true)
                        Text("Best \(best.formatted())")
                            .font(.gameLabel(13))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .foregroundStyle(game.gold)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(theme.mutedText)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(theme.controlLabel)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 16, depth: 6))
        .accessibilityHint("The endless game. Stay down as long as you can.")
    }
}
