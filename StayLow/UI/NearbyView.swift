import SwiftUI
import UIKit

/// Home → Multiplayer (#39): everyone nearby with a + to add them. The first to add
/// someone is the captain: they pick the game (Classic to begin with) and start it once
/// the team members are Ready.
struct NearbyView: View {
    /// What to do as soon as the page is open.
    enum Opening {
        case invite, enterCode
    }

    @ObservedObject var match: NearbyMatch
    var opening: Binding<Opening?> = .constant(nil)
    /// Opens the friends page (#71). Nil where there's no way to it, like over a match.
    var onFriends: (() -> Void)?
    let onBack: () -> Void

    @Environment(\.appTheme) private var theme
    @FocusState private var nameFocused: Bool
    /// The captain's game list, opened from the Game card.
    @State private var pickingGame = false
    @State private var enteringCode = false
    @State private var typedCode = ""
    @ObservedObject private var profile = PlayerProfile.shared
    @State private var makingProfile = false
    /// What the player wanted to do online, for after they make a profile.
    @State private var afterProfile: (() -> Void)?
    @State private var madeProfile = false
    @State private var reporting: SafetyPerson?
    @State private var blocking: SafetyPerson?
    /// What came of Add Friend in a player's "…" menu.
    @State private var addNote: String?

    private var game: GamePalette { theme.game }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                GameTitle(text: title)
                networkLabel
            }
            .padding(.horizontal, showsTopBack ? 52 : 0)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(alignment: .topLeading) {
                if showsTopBack { topBackButton }
            }

            ScrollView {
                VStack(spacing: 16) {
                    content
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity, alignment: .top)

            bottomButton
        }
        .padding(.vertical, 16)
        // The keyboard covers the bottom instead of pushing Back up under the thumb.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .animation(.easeInOut(duration: 0.2), value: match.phase)
        .animation(.easeInOut(duration: 0.2), value: match.players)
        .onAppear {
            restartIfIdle()
            runOpening()
        }
        .onChange(of: match.isLooking) { _, _ in runOpening() }
        .task { await profile.load() }
        // Who's a friend already, for the "…" menus: again when someone joins.
        .task(id: match.playerIDs) {
            if !match.playerIDs.isEmpty { await profile.loadFriends() }
        }
        .alert("Add Friend", isPresented: Binding(get: { addNote != nil }, set: { if !$0 { addNote = nil } }), presenting: addNote) { _ in
            Button("OK", role: .cancel) {}
        } message: { note in
            Text(note)
        }
        .sheet(isPresented: $makingProfile, onDismiss: {
            let next = afterProfile
            afterProfile = nil
            if madeProfile { next?() }
        }) {
            MakeProfileView { madeProfile = true }
                .environment(\.appTheme, theme)
        }
        .playerSafetyAlerts(
            reporting: $reporting,
            blocking: $blocking,
            blockNote: match.isHost ? "They'll be taken off your team." : "You'll leave this team.",
            report: { person, reason in await profile.report(person.id, for: reason) },
            block: { person in
                guard await profile.block(person.id) else { return false }
                match.partWays(with: person.id)
                return true
            }
        )
        .onChange(of: match.phase) { _, phase in
            if phase != .hostLobby { pickingGame = false }
            restartIfIdle()
        }
    }

    /// Opening the page, or coming back after a match or a lost connection: look again.
    /// Not when Local Network is off; the card says how to turn it on.
    private func restartIfIdle() {
        guard match.phase == .idle, match.problem != .permissionDenied else { return }
        match.startDiscovery()
    }

    /// Online play needs a profile, so everyone in a room can be reported and blocked: asks
    /// for one first, then goes on.
    private func online(_ action: @escaping () -> Void) {
        guard profile.needsProfile else {
            action()
            return
        }
        nameFocused = false
        madeProfile = false
        afterProfile = action
        makingProfile = true
    }

    private func enterCode() {
        online {
            typedCode = ""
            enteringCode = true
        }
    }

    /// Invite waits for the search for nearby players, so it goes on behind the new team.
    /// With Local Network off there's no search, and the invite works without it.
    private func runOpening() {
        guard let wanted = opening.wrappedValue else { return }
        switch wanted {
        case .invite:
            guard match.isLooking || match.phase != .discovering else { return }
            opening.wrappedValue = nil
            online { OnlineMatchmaker.shared.shareCode() }
        case .enterCode:
            opening.wrappedValue = nil
            enterCode()
        }
    }

    private var showingPicker: Bool { pickingGame && match.canPickGame }

    /// Out of the match, back on the team page while it goes on (or once it's over).
    private var inMatchLobby: Bool { match.isInMatch && match.lobbyOpen }

    private var title: String {
        if showingPicker { return "Pick a Game" }
        if inMatchLobby { return match.isHost ? "Battle Game" : "\(match.hostName)'s Team" }
        switch match.phase {
        case .setup: return "New Game"
        case .hostLobby: return "Battle Game"
        case .guestLobby: return "\(match.hostName)'s Team"
        case .joining: return "Joining"
        default: return "Multiplayer"
        }
    }

    /// Back at the top left, except on the list during a match: there, Exit is at the bottom.
    private var showsTopBack: Bool { inMatchLobby || !match.isInMatch }

    /// In a team or joining one, Back leaves it.
    private var backLeavesTeam: Bool {
        if inMatchLobby { return true }
        switch match.phase {
        case .hostLobby, .guestLobby, .joining: return true
        default: return false
        }
    }

    private var topBackButton: some View {
        BackButton(label: backLeavesTeam && !showingPicker ? "Leave team" : "Back") {
            nameFocused = false
            if showingPicker {
                pickingGame = false
            } else if backLeavesTeam {
                match.leave()
            } else if match.phase == .setup {
                match.cancelSetup()
            } else {
                match.stopDiscovery()
                match.problem = nil
                onBack()
            }
        }
    }

    /// Start Game for the captain, Ready for the team, Exit on the list during a match.
    @ViewBuilder
    private var bottomButton: some View {
        if showingPicker {
            EmptyView()
        } else if inMatchLobby {
            if match.isHost {
                MenuButton(title: "Start Game", style: .primary, isEnabled: canStartAgain) {
                    Haptics.ui()
                    match.requestRematch()
                }
            } else {
                MenuButton(
                    title: match.meWantsRematch ? "Ready ✓" : "Ready",
                    style: match.meWantsRematch ? .secondary : .primary,
                    isEnabled: match.canRematch && !match.meWantsRematch
                ) {
                    Haptics.ui()
                    match.requestRematch()
                }
            }
        } else if match.isInMatch {
            MenuButton(title: "Exit") {
                Haptics.ui()
                nameFocused = false
                // Out of the match, back to Home.
                match.exitToHome()
                onBack()
            }
        } else if match.phase == .hostLobby {
            MenuButton(title: "Start Game", style: .primary, isEnabled: match.canStart) {
                Haptics.ui()
                match.startNow()
            }
        } else if match.phase == .guestLobby {
            MenuButton(title: match.isReady ? "Ready ✓" : "Ready", style: match.isReady ? .secondary : .primary) {
                match.toggleReady()
            }
            .accessibilityHint(match.isReady ? "Tap again if you're not ready" : "Tells the captain you're ready")
        }
    }

    /// The Wi‑Fi or hotspot the phones are on.
    @ViewBuilder
    private var networkLabel: some View {
        if let name = match.networkName {
            HStack(spacing: 6) {
                Image(systemName: "wifi")
                    .accessibilityHidden(true)
                Text(name)
                    .lineLimit(1)
            }
            .font(.gameLabel(13))
            .foregroundStyle(theme.mutedText)
            .accessibilityLabel("Network \(name)")
        }
    }

    @ViewBuilder
    private var content: some View {
        if inMatchLobby {
            if showingPicker { gamePicker } else { matchLobby }
        } else {
            phaseContent
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch match.phase {
        case .setup:
            setup
        case .hostLobby:
            if pickingGame { gamePicker } else { hostLobby }
        case .guestLobby:
            guestLobby
        case let .joining(name):
            if match.joinCode != nil, name.hasPrefix("game ") {
                // Joined with a code: the captain's name comes with their lobby.
                waiting("Joining \(name)…", note: nil)
            } else {
                waiting("Joining \(name)'s game…", note: nil)
            }
        default:
            discovering
        }
    }

    // MARK: - Games and players

    private var discovering: some View {
        VStack(spacing: 16) {
            if let invite = match.linkInvite {
                linkInviteCard(invite)
            }

            if let problem = match.problem {
                problemCard(problem)
            }

            if match.isInMatch {
                matchCard
            }

            nameCard

            if let onFriends, !match.isInMatch {
                FriendsRow {
                    nameFocused = false
                    onFriends()
                }
            }

            if match.isInMatch, !match.canStartNewGame {
                hint("You're the captain: you can add players again once the others finish.")
            }

            playersCard(
                title: "Players nearby",
                players: match.players,
                empty: match.phase == .discovering ? "Looking for players…" : "Not looking right now.",
                askable: match.phase == .discovering || (match.isInMatch && match.canStartNewGame)
            )

            if !match.players.isEmpty, match.phase == .discovering {
                hint("Tap + to add a player. The first to add someone is the captain and picks the game.")
            }

            if match.players.isEmpty, match.problem != .permissionDenied {
                hint("Other phones show up here when Stay Low is open. Works on the same Wi‑Fi, on one phone's Personal Hotspot, or near each other with no network.")
            }

            if match.canInviteOnline {
                onlineCard
            }
        }
    }

    /// Opened from an invite link: join that captain's game, or not.
    private func linkInviteCard(_ invite: NearbyMatch.LinkInvite) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "envelope.open.fill")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(theme.game.accent)
            VStack(spacing: 4) {
                Text(invite.from.map { "\($0) invited you to race" } ?? "You're invited to race")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
                    .multilineTextAlignment(.center)
                Text("Game \(OnlineMatchmaker.formatted(invite.code)) · over the internet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
            onlineButton("Join", icon: "person.2.fill", primary: true) {
                online { match.joinLinkedGame() }
            }
            Button("Not now") {
                Haptics.ui()
                match.dismissLinkInvite()
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(theme.mutedText)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background { GameCard() }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(theme.game.accent, lineWidth: 2)
        }
    }

    /// Friends anywhere: an invite link for WhatsApp and the like, or a code from a friend.
    private var onlineCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Friends anywhere")
            // Codes and links go through the Stay Low relay: no sign-in needed (#62).
            Text("Play over the internet. Share a link on WhatsApp or Messages, or enter a friend's code.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            if let code = match.hostCode {
                HStack {
                    Text("Your code")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.mutedText)
                    Spacer()
                    if match.relayHosting {
                        Text(OnlineMatchmaker.formatted(code))
                            .font(.gameLabel(20))
                            .tracking(1.5)
                            .foregroundStyle(theme.controlLabel)
                            .textSelection(.enabled)
                    } else {
                        ProgressView()
                            .controlSize(.small)
                            .tint(theme.mutedText)
                    }
                }
                .padding(.vertical, 4)
            }
            onlineButton(
                match.hostCode == nil ? "Share Invite Link" : "Share Again",
                icon: "square.and.arrow.up",
                primary: true
            ) {
                online { OnlineMatchmaker.shared.shareCode() }
            }
            if match.hostCode == nil, !match.isHost {
                onlineButton("Enter Code", icon: "keyboard", primary: false) {
                    enterCode()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background { GameCard() }
        .alert("Join with Code", isPresented: $enteringCode) {
            TextField("Code", text: $typedCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Join") {
                OnlineMatchmaker.shared.join(code: typedCode)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter the code your friend shared, like UYU-234.")
        }
    }

    private func onlineButton(_ title: String, icon: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                Text(title)
                    .font(.gameLabel(14))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(primary ? theme.primaryButtonText : theme.controlLabel)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(
            fill: primary ? theme.game.accent : theme.game.key,
            edge: primary ? theme.game.accentEdge : theme.game.keyEdge,
            radius: 12,
            depth: 4
        ))
    }

    /// Your name, as others see it.
    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            label("Your name")
            TextField(
                "",
                text: $match.playerName,
                prompt: Text(match.displayName).foregroundStyle(theme.mutedText)
            )
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(theme.controlLabel)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .focused($nameFocused)
            .onSubmit { match.refreshAdvertisement() }
            .onChange(of: nameFocused) { _, focused in
                guard !focused else { return }
                match.refreshAdvertisement()
                Task { await PlayerProfile.shared.nameChanged() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GameCard() }
    }

    /// An open game nearby: who's in it, and Join.
    private func gameCard(_ nearbyGame: NearbyMatch.NearbyGame) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                label("\(nearbyGame.hostName)'s game · \(nearbyGame.mode.title)")
                Spacer()
                Text("\(nearbyGame.playerNames.count)/\(MatchRules.maxPlayers)")
                    .font(.gameLabel(13))
                    .foregroundStyle(theme.mutedText)
            }
            ForEach(Array(nearbyGame.playerNames.enumerated()), id: \.offset) { index, name in
                HStack(spacing: 10) {
                    PlayerDot(colorIndex: index)
                    Text(name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.controlLabel)
                        .lineLimit(1)
                    Spacer()
                    Text(index == 0 ? "Host" : "Joined")
                        .font(.gameLabel(12))
                        .tracking(0.3)
                        .textCase(.uppercase)
                        .foregroundStyle(index == 0 ? theme.mutedText : game.accentInk)
                }
            }
            MenuButton(title: nearbyGame.isFull ? "Full" : "Join", style: .primary, isEnabled: !nearbyGame.isFull) {
                Haptics.ui()
                nameFocused = false
                match.join(nearbyGame)
            }
        }
        .padding(16)
        .background { GameCard(outline: game.accent) }
        .accessibilityElement(children: .contain)
    }

    /// Players nearby. The host gets Ask to Join on each.
    private func playersCard(title: String, players: [NearbyMatch.NearbyPlayer], empty: String, askable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                label(title)
                Spacer()
                if match.phase == .discovering || match.phase == .hostLobby || match.isInMatch {
                    ProgressView()
                        .controlSize(.small)
                        .tint(theme.mutedText)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)

            if players.isEmpty {
                Text(empty)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 14)
            } else {
                ForEach(Array(players.enumerated()), id: \.element.id) { index, player in
                    if index > 0 {
                        Rectangle().fill(theme.divider).frame(height: 1)
                    }
                    playerRow(player, askable: askable)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background { GameCard() }
    }

    private func playerRow(_ player: NearbyMatch.NearbyPlayer, askable: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "iphone.radiowaves.left.and.right")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(game.sky)
                .accessibilityHidden(true)
            Text(player.name)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .lineLimit(1)
            Spacer()
            if askable, player.status == .free || player.status == .away {
                askButton(player)
            } else if let team = joinableTeam(player) {
                joinButton(team)
            } else if isWatchable(player) {
                watchButton(player)
            } else {
                Text(statusText(player))
                    .font(.gameLabel(12))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    /// A captain nearby whose team has room: Join it.
    private func joinableTeam(_ player: NearbyMatch.NearbyPlayer) -> NearbyMatch.NearbyGame? {
        guard match.phase == .discovering || (match.isInMatch && match.canStartNewGame),
              case .hosting = player.status,
              let team = match.games.first(where: { $0.id == player.id }), !team.isFull
        else { return nil }
        return team
    }

    private func joinButton(_ team: NearbyMatch.NearbyGame) -> some View {
        HStack(spacing: 8) {
            Text("Captain · \(team.mode.optionTitle)")
                .font(.gameLabel(12))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Button {
                Haptics.ui()
                nameFocused = false
                match.join(team)
            } label: {
                Text("Join")
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(game.onAccent)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(game.accent))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Joins \(team.hostName)'s team")
        }
    }

    /// Still playing in your match: Watch goes back to it.
    private func isWatchable(_ player: NearbyMatch.NearbyPlayer) -> Bool {
        match.phase == .playing && match.playersStillIn.contains { $0.id == player.id }
    }

    private func watchButton(_ player: NearbyMatch.NearbyPlayer) -> some View {
        HStack(spacing: 8) {
            Text("Playing")
                .font(.gameLabel(12))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            Button {
                Haptics.ui()
                match.showMatch()
            } label: {
                Text("Watch")
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(game.onAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(game.accent))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Goes back to watching \(player.name)")
        }
    }

    /// Your match, still going (or just over) under this page.
    private var matchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            label("Your match · \(match.mode.title)")
            ForEach(match.opponents) { player in
                HStack(spacing: 10) {
                    PlayerDot(colorIndex: player.colorIndex)
                    Text(player.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.controlLabel)
                        .lineLimit(1)
                    Spacer()
                    Text(matchStatus(player))
                        .font(.gameLabel(12))
                        .tracking(0.3)
                        .textCase(.uppercase)
                        .foregroundStyle(player.result == nil && !player.gone ? game.accentInk : theme.mutedText)
                    Text(match.mode.shown(score: player.score, progress: player.progress))
                        .font(.gameLabel(14))
                        .monospacedDigit()
                        .foregroundStyle(theme.controlLabel)
                }
                .accessibilityElement(children: .combine)
            }
            MenuButton(title: match.phase == .results ? "See Results" : "Watch", style: .primary) {
                Haptics.ui()
                nameFocused = false
                match.showMatch()
            }
        }
        .padding(16)
        .background { GameCard(outline: game.accent) }
    }

    private func matchStatus(_ player: NearbyMatch.Opponent) -> String {
        if player.gone { return "Left" }
        if player.result != nil { return "Out" }
        return "Playing"
    }

    private func statusText(_ player: NearbyMatch.NearbyPlayer) -> String {
        switch player.status {
        case .free: return "Looking"
        case .away: return "Home"
        case .settingUp: return "Starting a game"
        case let .hosting(_, count): return "Captain · \(count)/\(MatchRules.maxPlayers)"
        case let .inGame(hostID):
            if hostID == match.myID { return "Joined" }
            let host = match.players.first { $0.id == hostID }?.name
            return host.map { "In \($0)'s game" } ?? "In a game"
        case .playing: return "Playing"
        }
    }

    @ViewBuilder
    private func askButton(_ player: NearbyMatch.NearbyPlayer) -> some View {
        // A team member asks the captain; the captain asks the player.
        let viaCaptain = !match.isHost && match.phase == .guestLobby
        let state = viaCaptain ? (match.askedCaptain.contains(player.id) ? .asked : nil) : match.invites[player.id]
        if state == .asked {
            Text("Asked…")
                .font(.gameLabel(12))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
        } else {
            HStack(spacing: 8) {
                if state == .declined || state == .noAnswer {
                    Text(state == .declined ? "Said no" : "No answer")
                        .font(.gameLabel(12))
                        .tracking(0.3)
                        .textCase(.uppercase)
                        .foregroundStyle(theme.mutedText)
                }
                Button {
                    Haptics.ui()
                    nameFocused = false
                    if viaCaptain {
                        match.askCaptainToAdd(player)
                    } else {
                        match.add(player)
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(game.onAccent)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(game.accent))
                }
                .buttonStyle(.plain)
                .disabled(match.members.count >= MatchRules.maxPlayers)
                .accessibilityLabel("Add \(player.name)")
                .accessibilityHint(viaCaptain ? "Asks \(match.hostName) to invite them to the team"
                    : match.isHost ? "Asks them to join your team" : "Makes you captain and asks them to join")
            }
        }
    }

    // MARK: - New game

    private var setup: some View {
        VStack(spacing: 12) {
            modeSection("Survive", modes: MatchMode.survives, group: .survive, hint: "Last one standing wins.")
            modeSection("Sprint", modes: MatchMode.sprints, group: .sprint, hint: "Best score in a set time, or first to the target.")
            modeSection("Team", modes: MatchMode.teams, group: .team, hint: "Play together, or 2 v 2.")

            MenuButton(title: "Ready", style: .primary) {
                Haptics.ui()
                match.openGame()
            }

            hint("Ready opens your game so players nearby can join. You start it once they’re in.")
        }
    }

    /// One kind of mode, its buttons, and what the chosen one does.
    private func modeSection(_ title: String, modes: [MatchMode], group: MatchMode.Group, hint: String = "", onPick: (() -> Void)? = nil) -> some View {
        let active = match.mode.group == group
        return VStack(alignment: .leading, spacing: 10) {
            label(title)
            // Survive's names are long: two wider buttons a row, at the same text size.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: group == .survive ? 2 : 3), spacing: 8) {
                ForEach(modes) { mode in
                    modeChip(mode.optionTitle, selected: match.mode == mode, small: true) {
                        match.setMode(mode)
                        onPick?()
                    }
                }
            }
            if active {
                Text(match.mode.summary)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background { GameCard(outline: active ? game.accent : .clear) }
    }

    private func modeChip(_ title: String, selected: Bool, small: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Text(title)
                .font(.gameLabel(small ? 12 : 14))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(selected ? game.onAccent : theme.controlLabel)
                // Room at the sides, so long names like Sudden Death don't touch the edges.
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: small ? 40 : 44)
                // A white key on a white card: an outline shows its top and sides.
                .overlay {
                    if !selected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(game.keyEdge, lineWidth: 1.5)
                    }
                }
        }
        .buttonStyle(GameKeyStyle(
            fill: selected ? game.accent : game.key,
            edge: selected ? game.accentEdge : game.keyEdge,
            radius: 12,
            depth: 4
        ))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Lobbies

    private var hostLobby: some View {
        VStack(spacing: 12) {
            membersCard
            hint(startHint)

            if match.reconnecting {
                reconnectingLabel
            }

            Button {
                Haptics.ui()
                pickingGame = true
            } label: {
                gameInfoCard(note: "Tap to change the game.", showsChevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the list of games")

            if roomForMore {
                playersCard(
                    title: "Add players",
                    players: match.players.filter { player in
                        !match.members.contains { $0.id == player.id }
                    },
                    empty: "No one else nearby right now.",
                    askable: true
                )

                // A nearby team stays nearby: no internet invites once someone joined that way.
                if match.canInviteOnline, !match.hasNearbyMembers {
                    onlineCard
                }
            }
        }
    }

    /// The team can take another player: not full, and not at the game's size
    /// (2-player Tag Team with both in hides adding players for everyone).
    private var roomForMore: Bool {
        let size = match.mode.requiredPlayers ?? MatchRules.maxPlayers
        return match.members.count < size
    }

    /// The chosen game, the same card for the captain (tap to change) and the team.
    private func gameInfoCard(note: String, showsChevron: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                label("Game")
                Text(match.mode.title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
                Text(match.mode.summary)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(note)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(theme.mutedText)
                    .accessibilityHidden(true)
            }
        }
        .padding(16)
        .contentShape(Rectangle())
        .background { GameCard(outline: game.accent) }
        .animation(.easeInOut(duration: 0.2), value: match.mode)
    }

    /// The captain's list of games: tapping one picks it and goes back.
    private var gamePicker: some View {
        VStack(spacing: 12) {
            modeSection("Survive", modes: MatchMode.survives, group: .survive) { pickingGame = false }
            modeSection("Sprint", modes: MatchMode.sprints, group: .sprint) { pickingGame = false }
            modeSection("Team", modes: MatchMode.teams, group: .team) { pickingGame = false }
        }
    }

    private var startHint: String {
        if match.members.count < 2 {
            return "Add players below with +. Up to \(MatchRules.maxPlayers)."
        }
        if let needed = match.mode.requiredPlayers, match.members.count != needed {
            return "\(match.mode.title) needs \(needed) players (\(match.members.count)/\(needed))."
        }
        if !match.notReady.isEmpty {
            return "Waiting for \(match.notReady.map(\.name).formatted(.list(type: .and))) to tap Ready."
        }
        if match.mode == .tagTeam {
            return "Everyone's ready. Teams: 1st and 3rd against 2nd and 4th."
        }
        return "Everyone's ready."
    }

    private var guestLobby: some View {
        VStack(spacing: 12) {
            membersCard

            // The captain's pick; only they can change it.
            gameInfoCard(note: "\(match.hostName) picks the game.", showsChevron: false)

            hint(match.isReady
                ? "Waiting for \(match.hostName) to start. Tap again if you're not ready."
                : "Tap Ready when you are. \(match.hostName) starts the game.")

            if match.reconnecting {
                reconnectingLabel
            }

            // Anyone on the team can add players: the captain sends the ask.
            if roomForMore {
                playersCard(
                    title: "Add players",
                    players: match.players.filter { player in
                        !match.members.contains { $0.id == player.id }
                    },
                    empty: "No one else nearby right now.",
                    askable: true
                )
            }
        }
    }

    private func memberTag(_ index: Int) -> String {
        // The captain is always ready: they start the game.
        var role = "Ready"
        if index > 0, index < match.members.count {
            role = match.readyIDs.contains(match.members[index].id) ? "Ready" : "Not ready"
        }
        guard match.mode == .tagTeam else { return role }
        return "\(role) · Team \(MatchRules.team(ofIndex: index, mode: match.mode) + 1)"
    }

    private var membersCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                // 2-player Tag Team is always two: no count.
                label(match.mode == .tagDuo ? match.mode.title : "\(match.mode.title) · \(match.members.count)/\(MatchRules.maxPlayers)")
                Spacer()
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)

            ForEach(Array(match.members.enumerated()), id: \.element.id) { index, member in
                if index > 0 {
                    Rectangle().fill(theme.divider).frame(height: 1)
                }
                HStack(spacing: 10) {
                    NumberedBall(colorIndex: index, number: index + 1, isMe: member.id == match.myID)
                    Text(member.id == match.myID ? "\(member.name) (you)" : member.name)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(theme.controlLabel)
                        .lineLimit(1)
                    Spacer()
                    VoiceMemberButton(memberID: member.id, isMe: member.id == match.myID)
                    if inMatchLobby {
                        matchMemberTrailing(index, member)
                    } else {
                        Text(memberTag(index))
                            .font(.gameLabel(12))
                            .tracking(0.3)
                            .textCase(.uppercase)
                            .foregroundStyle(index == 0 || match.readyIDs.contains(member.id) ? game.accentInk : theme.mutedText)
                    }
                    safetyMenu(member)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 12)
                .accessibilityElement(children: .contain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background { GameCard(outline: game.accent) }
    }

    /// Asks a teammate to be friends, or accepts when they asked first.
    private func addFriend(_ person: SafetyPerson) {
        Task {
            switch await profile.add(person.id) {
            case .friends: addNote = "You and \(person.name) are friends now."
            case .sent: addNote = "Request sent. You'll be friends once \(person.name) accepts."
            default: addNote = profile.problem ?? "That didn't work. Try again in a moment."
            }
        }
    }

    /// Add, report or block a teammate. Online only: nearby players are in the room with you.
    @ViewBuilder
    private func safetyMenu(_ member: MatchPlayer) -> some View {
        if member.id != match.myID, let id = match.playerIDs[member.id] {
            PlayerSafetyMenu(
                person: SafetyPerson(id: id, name: member.name),
                relation: profile.relation(with: id),
                onAdd: addFriend,
                onReport: { reporting = $0 },
                onBlock: { blocking = $0 }
            )
            .equatable()
        }
    }

    // MARK: - Lobby during and after a match

    /// The team page again: the same game card, with Watch for anyone still playing.
    private var matchLobby: some View {
        VStack(spacing: 12) {
            membersCard
            hint(matchLobbyHint)

            if match.canPickGame {
                Button {
                    Haptics.ui()
                    pickingGame = true
                } label: {
                    gameInfoCard(note: "Tap to change the game.", showsChevron: true)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the list of games")
            } else {
                gameInfoCard(
                    note: match.isHost ? "You can change the game once the match is over." : "\(match.hostName) picks the game.",
                    showsChevron: false
                )
            }

            if match.reconnecting {
                reconnectingLabel
            }
        }
    }

    private var canStartAgain: Bool {
        match.phase == .results && match.canRematch && match.everyoneWantsRematch
    }

    private var matchLobbyHint: String {
        let stillIn = match.playersStillIn.map(\.name)
        if !stillIn.isEmpty {
            let names = stillIn.formatted(.list(type: .and))
            return match.isHost
                ? "\(names) still playing. Start the next game once they're out and Ready."
                : "\(names) still playing. Tap Ready for the next game."
        }
        if !match.canRematch {
            return match.isHost ? "No one left to play. Go back to add players." : "\(match.hostName) left the team."
        }
        let waiting = match.opponents.filter { !$0.gone && !$0.wantsRematch && $0.id != match.hostID }.map(\.name)
        if match.isHost {
            if !waiting.isEmpty {
                return "Waiting for \(waiting.formatted(.list(type: .and))) to tap Ready."
            }
            return "Everyone's ready."
        }
        return match.meWantsRematch
            ? "Waiting for \(match.hostName) to start."
            : "Tap Ready when you are. \(match.hostName) starts the game."
    }

    /// Playing + Watch, or Captain / Ready / Not ready / Left.
    @ViewBuilder
    private func matchMemberTrailing(_ index: Int, _ member: MatchPlayer) -> some View {
        let opponent = match.opponents.first { $0.id == member.id }
        if let opponent, opponent.result == nil, !opponent.gone, match.phase == .playing {
            HStack(spacing: 8) {
                Text("Playing")
                    .font(.gameLabel(12))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(game.accentInk)
                Button {
                    Haptics.ui()
                    match.showMatch()
                } label: {
                    Text("Watch")
                        .font(.gameLabel(13))
                        .tracking(0.3)
                        .textCase(.uppercase)
                        .foregroundStyle(game.onAccent)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(game.accent))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Watches \(member.name) play")
            }
        } else {
            let tag = matchMemberTag(member, opponent: opponent)
            Text(tag)
                .font(.gameLabel(12))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(tag == "Ready" ? game.accentInk : theme.mutedText)
        }
    }

    private func matchMemberTag(_ member: MatchPlayer, opponent: NearbyMatch.Opponent?) -> String {
        if member.id == match.hostID { return "Ready" }
        if member.id == match.myID { return match.meWantsRematch ? "Ready" : "Not ready" }
        guard let opponent else { return "Left" }
        if opponent.gone { return "Left" }
        return opponent.wantsRematch ? "Ready" : "Not ready"
    }

    private var reconnectingLabel: some View {
        Text("Reconnecting…")
            .font(.gameLabel(13))
            .textCase(.uppercase)
            .foregroundStyle(game.flame)
    }

    // MARK: - Ask to Join

    // MARK: - Shared

    private func problemCard(_ problem: NearbyMatch.Problem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(problemText(problem))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .fixedSize(horizontal: false, vertical: true)
            if problem == .permissionDenied {
                Button {
                    Haptics.ui()
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Open Settings")
                        .font(.gameLabel(14))
                        .tracking(0.3)
                        .textCase(.uppercase)
                        .foregroundStyle(game.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(GameKeyStyle(fill: game.accent, edge: game.accentEdge, radius: 12, depth: 4))

                Button {
                    Haptics.ui()
                    match.problem = nil
                    match.startDiscovery()
                } label: {
                    Text("Try Again")
                        .font(.gameLabel(14))
                        .tracking(0.3)
                        .textCase(.uppercase)
                        .foregroundStyle(theme.controlLabel)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 12, depth: 4))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background { GameCard(outline: game.flame) }
    }

    private func problemText(_ problem: NearbyMatch.Problem) -> String {
        switch problem {
        case .permissionDenied:
            return "Multiplayer needs Local Network. Turn it on in Settings → Stay Low → Local Network, then try again."
        case .versionMismatch:
            return "The phones have different versions of Stay Low. Update them all, then try again."
        case .connectionLost:
            return "The connection was lost. Make sure the phones are near each other and try again."
        case .hostLeft:
            return "The host left the game."
        case let .refused(message), let .failed(message):
            return message
        }
    }

    private func waiting(_ text: String, note: String?) -> some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(theme.mutedText)
            Text(text)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .multilineTextAlignment(.center)
            if let note {
                Text(note)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background { GameCard() }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(theme.mutedText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.gameLabel(13))
            .tracking(0.3)
            .textCase(.uppercase)
            .foregroundStyle(theme.mutedText)
    }
}
