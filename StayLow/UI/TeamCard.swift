import SwiftUI

/// Arcade, in an online game between its matches: the game, who's in or invited, the code to share
/// (nobody can join while a match goes on) and Start or Ready. Everyone sees the same; only the
/// leader (the captain) can change the game and take players off.
struct TeamCard: View {
    @ObservedObject var match: NearbyMatch
    @Binding var adding: SafetyPerson?
    @Binding var reporting: SafetyPerson?
    @Binding var blocking: SafetyPerson?
    let onLeave: () -> Void
    let onChangeGame: () -> Void

    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    var body: some View {
        VStack(spacing: 8) {
            if case .joining = match.phase {
                HStack(spacing: 10) {
                    ProgressView().tint(theme.onTeam)
                    Text("Joining…")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(theme.onTeam)
                }
                .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                TeamGameRow(match: match, onChange: onChangeGame)
                TeamPlayers(match: match, adding: $adding, reporting: $reporting, blocking: $blocking)
                    .padding(.horizontal, 12)
                    .background { GameCard() }
                if !match.inMatchLobby { codeRow }
                note
                mainButton
                if match.isInOnlineTeam {
                    leaveKey
                }
            }
        }
        .padding(14)
        .background { MenuBox(fill: theme.teamFill, edge: theme.teamEdge, radius: 22, depth: 6, shine: 0.25).padding(.bottom, -6) }
        .padding(.bottom, 6)
    }

    // MARK: - Code

    private var codeRow: some View {
        HStack(spacing: 12) {
            if let code = match.joinCode ?? (match.relayHosting ? match.hostCode : nil) {
                Text(OnlineMatchmaker.formatted(code))
                    .font(.gameLabel(23))
                    .tracking(1.5)
                    .foregroundStyle(theme.onTeam)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .textSelection(.enabled)
                    .accessibilityLabel("Game code \(OnlineMatchmaker.formatted(code))")
                Spacer(minLength: 4)
                smallKey("Share", icon: "square.and.arrow.up") { OnlineMatchmaker.shared.shareCode() }
                    .accessibilityLabel("Share game code")
            } else if match.hostCode != nil {
                ProgressView()
                    .controlSize(.small)
                    .tint(theme.onTeam)
                Text("Getting your code…")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.onTeam)
                Spacer(minLength: 0)
            } else {
                // The room didn't open; the note says why.
                Text("No code yet")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.onTeam)
                Spacer(minLength: 4)
                smallKey("Try Again", icon: "arrow.clockwise") { OnlineMatchmaker.shared.createGame() }
            }
        }
        .frame(minHeight: 52)
        .padding(.leading, 2)
    }

    private func smallKey(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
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
            }
            .foregroundStyle(MenuInk.text)
            .padding(.horizontal, 16)
            .frame(minHeight: 42)
            .fixedSize()
        }
        .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 12, depth: 4))
    }

    private var leaveKey: some View {
        Button {
            Haptics.ui()
            onLeave()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(TitleTint.red.main)
                    .accessibilityHidden(true)
                Text("Leave Game")
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(MenuInk.text)
            .padding(.horizontal, 18)
            .frame(minHeight: 40)
            .fixedSize()
        }
        .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 12, depth: 4))
        .padding(.top, 2)
    }

    // MARK: - Start or Ready

    @ViewBuilder
    private var note: some View {
        if let text = match.problem?.text ?? match.friendsNote ?? hint {
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.onTeam)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 2)
        }
    }

    /// Why Start or Ready isn't the next thing to do.
    private var hint: String? {
        if match.reconnecting { return "Reconnecting…" }
        if match.inMatchLobby { return match.lobbyHint }
        if !match.isHost { return match.isReady ? "Waiting for \(match.hostName) to start." : nil }
        if match.members.count < 2 { return nil }
        if let needed = match.mode.requiredPlayers, match.members.count != needed {
            return "\(match.mode.title) needs \(needed) players (\(match.members.count)/\(needed))."
        }
        guard !match.notReady.isEmpty else { return nil }
        return "Waiting for \(match.notReady.map(\.name).formatted(.list(type: .and))) to tap Ready."
    }

    @ViewBuilder
    private var mainButton: some View {
        if match.inMatchLobby {
            let canTap = match.isHost ? match.canStartAgain : match.canRematch && !match.meWantsRematch
            bigKey(match.isHost ? "Start Game" : match.meWantsRematch ? "Ready ✓" : "Ready", primary: match.isHost || !match.meWantsRematch, isOff: !canTap && !match.meWantsRematch) { match.requestRematch() }
                .disabled(!canTap)
        } else if match.isHost {
            bigKey("Start Game", primary: true, isOff: !match.canStart) { match.startNow() }
                .disabled(!match.canStart)
        } else {
            bigKey(match.isReady ? "Ready ✓" : "Ready", primary: !match.isReady) { match.toggleReady() }
                .accessibilityHint(match.isReady ? "Tap again if you're not ready" : "Tells the leader you're ready")
        }
    }

    /// Orange, like Home's Friends key: pale until it can be tapped. White once you're ready.
    private func bigKey(_ title: String, primary: Bool, isOff: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Text(title)
                .font(.gameDisplay(18))
                .textCase(.uppercase)
                .foregroundStyle(MenuInk.text.opacity(isOff ? 0.65 : 1))
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(GameKeyStyle(
            fill: isOff ? Color(hex: 0xF3C196) : primary ? HomeKey.friends.fill : game.key,
            edge: isOff ? Color(hex: 0xB98456) : primary ? HomeKey.friends.edge : game.keyEdge,
            radius: 16, depth: 6
        ))
    }
}

/// The team's game. The leader taps it to change it.
struct TeamGameRow: View {
    @ObservedObject var match: NearbyMatch
    let onChange: () -> Void
    /// Its keys are white, day and night.
    private let theme = AppTheme.menuDay

    private var game: GamePalette { theme.game }

    var body: some View {
        if match.canPickGame || (match.isHost && !match.inMatchLobby) {
            Button {
                Haptics.ui()
                onChange()
            } label: {
                label(match.mode.summary) {
                    HStack(spacing: 4) {
                        Text("Change")
                            .font(.gameLabel(12))
                            .textCase(.uppercase)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(game.gem)
                    .fixedSize()
                }
            }
            .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 14, depth: 4))
            .accessibilityHint("Opens the list of games")
        } else {
            label(match.isHost ? "You can change the game once the match is over." : "\(match.hostName) picks the game.") { EmptyView() }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.6)))
                .accessibilityElement(children: .combine)
        }
    }

    private func label(_ detail: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 11) {
            Image(systemName: match.mode.group.icon)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(game.accentInk)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(match.mode.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(detail)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                // The special bars the match will have, from everyone's career and season.
                if let bars = match.barsNote {
                    Text("Bars: \(bars)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(game.accentInk)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("lobby-bars")
                }
            }
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

/// Everyone in the team and the friends invited, for Arcade and Play Nearby: how each one stands
/// is under their name, and the voice button and ✕ have their own columns.
struct TeamPlayers: View {
    @ObservedObject var match: NearbyMatch
    @Binding var adding: SafetyPerson?
    @Binding var reporting: SafetyPerson?
    @Binding var blocking: SafetyPerson?

    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme

    private var game: GamePalette { theme.game }

    /// What's under a player's name.
    private struct Standing {
        var text: String?
        /// When it's more than the text.
        var spoken: String?
        var isStrong = false
        var button: Button?

        enum Button { case notify, watch }
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(match.members.enumerated()), id: \.element.id) { index, member in
                if index > 0 { divider }
                row(member, index)
            }
            ForEach(match.waitingFriends.filter { !match.isMember($0.id) }) { friend in
                divider
                HStack(spacing: 0) {
                    TeamFace(avatar: friend.avatar, name: friend.name)
                        .overlay(alignment: .bottomLeading) { under(Standing(text: friend.status.title, spoken: friend.status.spoken)) }
                        .opacity(0.55)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if match.isHost {
                        removeButton("Take back the invite to \(friend.name)") { match.stopWaiting(for: friend) }
                    }
                }
                .frame(minHeight: 62)
                .accessibilityElement(children: .contain)
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(theme.divider).frame(height: 1)
    }

    private func row(_ member: MatchPlayer, _ index: Int) -> some View {
        let isMe = member.id == match.myID
        let isGone = match.inMatchLobby && match.lobbyTag(for: member) == "Left"
        let standing = standing(of: member, index)
        return HStack(spacing: 0) {
            face(of: member, isLeader: index == 0, tall: standing.button != nil)
                .overlay(alignment: .bottomLeading) { under(standing, member) }
                .opacity(isGone ? 0.55 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !isGone {
                VoiceMemberButton(memberID: member.id, isMe: isMe)
                if match.canRemovePlayers {
                    if isMe {
                        // Keeps the voice buttons in one column.
                        Color.clear.frame(width: 34, height: 1)
                    } else {
                        removeButton("Remove \(member.name) from the \(match.isOnlineGame ? "game" : "team")") { match.remove(member) }
                    }
                }
            }
        }
        .frame(minHeight: 62)
        .accessibilityElement(children: .contain)
    }

    /// Someone else's opens Add Friend, Report and Block; a friend's opens nothing (#107).
    @ViewBuilder
    private func face(of member: MatchPlayer, isLeader: Bool, tall: Bool) -> some View {
        if member.id == match.myID {
            TeamFace(avatar: profile.needsProfile ? nil : profile.me?.avatar, name: "\(member.name) (you)", photo: profile.photo, isLeader: isLeader, tall: tall)
        } else if let id = match.profileID(of: member.id), profile.relation(with: id) != .friends {
            PlayerSafetyMenu(
                person: SafetyPerson(id: id, name: member.name),
                relation: profile.relation(with: id),
                isOnline: match.isOnlineGame || match.playerIDs[member.id] != nil,
                showsPlayer: true,
                avatar: member.avatar,
                isLeader: isLeader,
                tall: tall,
                onAdd: { adding = $0 },
                onReport: { reporting = $0 },
                onBlock: { blocking = $0 }
            )
            .equatable()
        } else {
            TeamFace(avatar: member.avatar, name: member.name, isLeader: isLeader, tall: tall)
        }
    }

    private func standing(of member: MatchPlayer, _ index: Int) -> Standing {
        if match.inMatchLobby {
            if match.phase == .playing, match.playersStillIn.contains(where: { $0.id == member.id }) {
                return Standing(text: "Playing", isStrong: true, button: .watch)
            }
            let tag = match.lobbyTag(for: member)
            return Standing(text: tag, isStrong: tag == "Ready")
        }
        // 2 v 2: which side they're on.
        let team = match.mode == .tagTeam ? "Team \(MatchRules.team(ofIndex: index, mode: match.mode) + 1)" : nil
        func teamed(_ text: String) -> String { [text, team].compactMap { $0 }.joined(separator: " · ") }
        // The captain is always ready: they start the game.
        if index == 0 || match.readyIDs.contains(member.id) { return Standing(text: teamed("Ready"), isStrong: true) }
        // Captain, online: Notify shows them that we're waiting, whatever screen they're on.
        guard match.isHost, match.isOnlineGame else { return Standing(text: teamed("Joined")) }
        return match.nudged.contains(member.id) ? Standing(text: teamed("Notified")) : Standing(text: team, button: .notify)
    }

    /// Over the room `TeamFace` leaves under the name, so a button there isn't part of the menu.
    private func under(_ standing: Standing, _ member: MatchPlayer? = nil) -> some View {
        HStack(spacing: 8) {
            if let text = standing.text {
                HStack(spacing: 4) {
                    if text.hasPrefix("Ready") {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .heavy))
                            .accessibilityHidden(true)
                    }
                    Text(text)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .accessibilityLabel(standing.spoken ?? text)
                }
                .foregroundStyle(standing.isStrong ? game.accentInk : theme.mutedText)
                .allowsHitTesting(false)
            }
            if let member, let button = standing.button {
                switch button {
                case .notify:
                    pill("Notify", icon: "bell.fill") { match.remindToReady(member) }
                        .accessibilityLabel("Notify \(member.name) to get ready")
                case .watch:
                    pill("Watch") { match.showMatch() }
                        .accessibilityLabel("Watch \(member.name) play")
                }
            }
        }
        .fixedSize()
        .frame(height: TeamFace.underHeight(tall: standing.button != nil))
        .padding(.leading, TeamFace.textInset)
    }

    private func pill(_ title: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.system(size: 11, weight: .bold)) }
                Text(title)
                    .font(.gameLabel(12))
                    .textCase(.uppercase)
                    .lineLimit(1)
            }
            .foregroundStyle(game.onAccent)
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Capsule().fill(game.accent))
            // Easier to hit than it looks.
            .padding(9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-9)
    }

    private func removeButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            withAnimation(.easeInOut(duration: 0.2), action)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(theme.mutedText)
                .frame(width: 28, height: 28)
                .background(Circle().fill(theme.secondaryStrongFill))
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, -6)
        .accessibilityLabel(title)
    }
}

/// A team member's avatar and name, with room under the name for how they stand.
struct TeamFace: View {
    let avatar: String?
    let name: String
    var photo: UIImage?
    var isLeader = false
    var hasMenu = false
    var tall = false

    @Environment(\.appTheme) private var theme

    private static let size: CGFloat = 42
    /// Where the name starts.
    static let textInset: CGFloat = size + 11

    static func underHeight(tall: Bool) -> CGFloat { tall ? 26 : 18 }

    var body: some View {
        HStack(spacing: Self.textInset - Self.size) {
            AvatarView(avatar: avatar, name: name, size: Self.size, photo: photo)
            VStack(alignment: .leading, spacing: tall ? 3 : 1) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                    if isLeader {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(theme.game.gold)
                            .accessibilityLabel("Leader")
                    }
                    if hasMenu {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .opacity(0.55)
                    }
                }
                Color.clear.frame(width: 1, height: Self.underHeight(tall: tall))
            }
        }
        .foregroundStyle(theme.controlLabel)
    }
}

/// The leader's list of games: one tap picks, and everyone sees it.
struct GamePickerSheet: View {
    @ObservedObject var match: NearbyMatch
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    private var game: GamePalette { theme.game }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                GameTitle(text: "Pick a Game", size: 28, tint: .orange)
                section("Survive", .survive, MatchMode.survives)
                section("Sprint", .sprint, MatchMode.sprints)
                section("Team", .team, MatchMode.teams)
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationBackground(theme.sheetFill)
        .presentationDetents([.height(500), .large])
        .presentationDragIndicator(.visible)
        // Not the captain any more, or the game began.
        .onChange(of: match.canPickGame) { _, can in if !can { dismiss() } }
    }

    private func section(_ title: String, _ group: MatchMode.Group, _ modes: [MatchMode]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: group.icon)
                    .font(.system(size: 14, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.gameLabel(14))
                    .textCase(.uppercase)
            }
            .foregroundStyle(theme.mutedText)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 10) {
                ForEach(modes) { mode in
                    let isPicked = match.mode == mode
                    Button {
                        Haptics.ui()
                        match.setMode(mode)
                        dismiss()
                    } label: {
                        Text(mode.optionTitle)
                            .font(.gameLabel(12))
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(isPicked ? game.onAccent : theme.game.onKey)
                            .padding(.horizontal, 6)
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(GameKeyStyle(fill: isPicked ? game.accent : game.key, edge: isPicked ? game.accentEdge : game.keyEdge, radius: 12, depth: 4))
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                    .accessibilityHint(mode.summary)
                }
            }
        }
    }
}

extension MatchMode.Group {
    var icon: String {
        switch self {
        case .survive: return "shield.fill"
        case .sprint: return "timer"
        case .team: return "person.2.fill"
        }
    }
}
