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
                    ProgressView().tint(theme.mutedText)
                    Text("Joining…")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(theme.controlLabel)
                }
                .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                gameRow
                players
                Rectangle().fill(game.gem.opacity(0.2)).frame(height: 1)
                if !match.inMatchLobby { codeRow }
                note
                mainButton
                if match.isInOnlineTeam {
                    Button("Leave Game") {
                        Haptics.ui()
                        onLeave()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
                    .frame(minWidth: 120, minHeight: 36)
                    .contentShape(Rectangle())
                    .padding(.bottom, -8)
                }
            }
        }
        .padding(14)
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

    // MARK: - The game

    @ViewBuilder
    private var gameRow: some View {
        if match.canPickGame || (match.isHost && !match.inMatchLobby) {
            Button {
                Haptics.ui()
                onChangeGame()
            } label: {
                gameLabel(match.mode.summary) {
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
            gameLabel(match.isHost ? "You can change the game once the match is over." : "\(match.hostName) picks the game.") { EmptyView() }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.45)))
                .accessibilityElement(children: .combine)
        }
    }

    private func gameLabel(_ detail: String, @ViewBuilder trailing: () -> some View) -> some View {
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
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Players

    private var players: some View {
        VStack(spacing: 0) {
            ForEach(Array(match.members.enumerated()), id: \.element.id) { index, member in
                HStack(spacing: 8) {
                    name(of: member)
                    if index == 0 {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(game.gold)
                            .accessibilityLabel("Leader")
                    }
                    Spacer(minLength: 4)
                    let isGone = match.inMatchLobby && match.lobbyTag(for: member) == "Left"
                    if !isGone { VoiceMemberButton(memberID: member.id, isMe: member.id == match.myID) }
                    if match.inMatchLobby {
                        afterMatch(member)
                    } else {
                        let isReady = index == 0 || match.readyIDs.contains(member.id)
                        if match.isHost, !isReady {
                            notify(member, index)
                        } else {
                            status(teamed(isReady ? "Ready" : "Joined", index), strong: isReady)
                        }
                    }
                    if match.canRemovePlayers, member.id != match.myID, !isGone {
                        removeButton("Remove \(member.name) from the game") { match.remove(member) }
                    }
                }
                .frame(minHeight: 48)
                .accessibilityElement(children: .contain)
            }
            ForEach(match.waitingFriends.filter { !match.isMember($0.id) }) { friend in
                HStack(spacing: 10) {
                    AvatarView(avatar: friend.avatar, name: friend.name, size: 38)
                        .opacity(0.5)
                    nameText(friend.name)
                        .opacity(0.65)
                    Spacer(minLength: 4)
                    status("Waiting", strong: false)
                    if match.isHost {
                        removeButton("Take back the invite to \(friend.name)") { match.stopWaiting(for: friend) }
                    }
                }
                .frame(minHeight: 48)
                .accessibilityElement(children: .contain)
            }
        }
    }

    /// Still in the match, with Watch, or how they stand for the next one.
    @ViewBuilder
    private func afterMatch(_ member: MatchPlayer) -> some View {
        if match.phase == .playing, match.playersStillIn.contains(where: { $0.id == member.id }) {
            status("Playing", strong: true)
            pill("Watch") { match.showMatch() }
                .accessibilityLabel("Watch \(member.name) play")
        } else {
            let tag = match.lobbyTag(for: member)
            status(tag, strong: tag == "Ready")
        }
    }

    /// Captain: not Ready yet. Notify shows them that we're waiting, whatever screen they're on.
    @ViewBuilder
    private func notify(_ member: MatchPlayer, _ index: Int) -> some View {
        if match.nudged.contains(member.id) {
            status(teamed("Notified", index), strong: false)
        } else {
            if match.mode == .tagTeam { status("Team \(MatchRules.team(ofIndex: index, mode: match.mode) + 1)", strong: false) }
            pill("Notify", icon: "bell.fill") { match.remindToReady(member) }
                .accessibilityLabel("Notify \(member.name) to get ready")
        }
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
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(Capsule().fill(game.accent))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 2 v 2: which side they're on.
    private func teamed(_ status: String, _ index: Int) -> String {
        guard match.mode == .tagTeam else { return status }
        return "\(status) · Team \(MatchRules.team(ofIndex: index, mode: match.mode) + 1)"
    }

    /// Someone else's opens Add Friend, Report and Block.
    @ViewBuilder
    private func name(of member: MatchPlayer) -> some View {
        if member.id == match.myID {
            HStack(spacing: 10) {
                AvatarView(avatar: profile.needsProfile ? nil : profile.me?.avatar, name: member.name, size: 38)
                nameText("\(member.name) (you)")
            }
        } else if let id = match.profileID(of: member.id) {
            PlayerSafetyMenu(
                person: SafetyPerson(id: id, name: member.name),
                relation: profile.relation(with: id),
                isOnline: true,
                showsPlayer: true,
                avatar: member.avatar,
                onAdd: { adding = $0 },
                onReport: { reporting = $0 },
                onBlock: { blocking = $0 }
            )
            .equatable()
        } else {
            HStack(spacing: 10) {
                AvatarView(avatar: member.avatar, name: member.name, size: 38)
                nameText(member.name)
            }
        }
    }

    private func nameText(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(theme.controlLabel)
            .lineLimit(1)
    }

    private func status(_ text: String, strong: Bool) -> some View {
        Text(text)
            .font(.gameLabel(12))
            .textCase(.uppercase)
            .foregroundStyle(strong ? game.accentInk : theme.mutedText)
            .lineLimit(1)
            .fixedSize()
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
                .background(Circle().fill(.white.opacity(0.6)))
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, -6)
        .accessibilityLabel(title)
    }

    // MARK: - Code

    private var codeRow: some View {
        HStack(spacing: 12) {
            if let code = match.joinCode ?? (match.relayHosting ? match.hostCode : nil) {
                Text(OnlineMatchmaker.formatted(code))
                    .font(.gameLabel(23))
                    .tracking(1.5)
                    .foregroundStyle(theme.controlLabel)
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
                    .tint(theme.mutedText)
                Text("Getting your code…")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                Spacer(minLength: 0)
            } else {
                // The room didn't open; the note says why.
                Text("No code yet")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.mutedText)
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
            .foregroundStyle(theme.controlLabel)
            .padding(.horizontal, 16)
            .frame(minHeight: 42)
            .fixedSize()
        }
        .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 12, depth: 4))
    }

    // MARK: - Start or Ready

    @ViewBuilder
    private var note: some View {
        if let text = match.problem?.text ?? match.friendsNote ?? hint {
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(match.problem == nil ? theme.mutedText : theme.controlLabel)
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
            bigKey(match.isHost ? "Start Game" : match.meWantsRematch ? "Ready ✓" : "Ready", primary: match.isHost || !match.meWantsRematch) { match.requestRematch() }
                .disabled(!canTap)
                .opacity(canTap || match.meWantsRematch ? 1 : 0.45)
        } else if match.isHost {
            bigKey("Start Game", primary: true) { match.startNow() }
                .disabled(!match.canStart)
                .opacity(match.canStart ? 1 : 0.45)
        } else {
            bigKey(match.isReady ? "Ready ✓" : "Ready", primary: !match.isReady) { match.toggleReady() }
                .accessibilityHint(match.isReady ? "Tap again if you're not ready" : "Tells the leader you're ready")
        }
    }

    private func bigKey(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Text(title)
                .font(.gameDisplay(18))
                .textCase(.uppercase)
                .foregroundStyle(primary ? game.onAccent : theme.controlLabel)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(GameKeyStyle(fill: primary ? game.accent : game.key, edge: primary ? game.accentEdge : game.keyEdge, radius: 16, depth: 6))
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
                GameTitle(text: "Pick a Game", size: 22)
                section("Survive", .survive, MatchMode.survives)
                section("Sprint", .sprint, MatchMode.sprints)
                section("Team", .team, MatchMode.teams)
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(red: 0.95, green: 0.94, blue: 0.99).ignoresSafeArea())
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
                            .foregroundStyle(isPicked ? game.onAccent : theme.controlLabel)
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
