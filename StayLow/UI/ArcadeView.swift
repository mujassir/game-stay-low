import SwiftUI

/// Home → Arcade: the endless game alone at the top, then everyone to play with. + on a player
/// makes an online game with them in it, on its own card above the list. Also where a player
/// out of an online match waits: then only that card, as nobody can join until the match is over.
struct ArcadeView: View {
    let best: Int
    let onNearby: () -> Void
    let onEnterCode: () -> Void
    let onFriends: (FriendsView.Page) -> Void
    let onSinglePlayer: () -> Void
    let onBack: () -> Void

    @ObservedObject private var profile = PlayerProfile.shared
    @ObservedObject private var match = NearbyMatch.shared
    @Environment(\.appTheme) private var theme

    private enum Tab: String, CaseIterable {
        case friends = "Friends"
        case recent = "Recently Played"
    }

    /// The one tapped; until then whichever has players.
    @State private var pickedTab: Tab?
    @State private var adding: SafetyPerson?
    @State private var reporting: SafetyPerson?
    @State private var blocking: SafetyPerson?
    @State private var pickingGame = false
    /// Asked first, as it leaves the game.
    @State private var askingToLeave = false
    @State private var afterLeaving: (() -> Void)?
    @State private var makingProfile = false
    @State private var madeProfile = false
    /// What the player wanted to do online, for after they make a profile.
    @State private var afterProfile: (() -> Void)?

    private var game: GamePalette { theme.game }

    private var tab: Tab {
        pickedTab ?? (profile.friendsLoaded && profile.friends.isEmpty && !profile.recentStrangers.isEmpty ? .recent : .friends)
    }

    private var inTeam: Bool {
        switch match.phase {
        case .hostLobby, .guestLobby, .joining: return true
        default: return match.inMatchLobby
        }
    }

    /// Few players to tap: a code reaches everyone else.
    private var offersCode: Bool {
        !inTeam && !match.isInMatch && (profile.needsProfile || profile.friendsLoaded)
            && profile.friends.count + profile.recentStrangers.count < 4
    }

    var body: some View {
        VStack(spacing: 18) {
            // Leaving mid-match stays here, for another game.
            PageHeader(title: "Arcade") { keepingTeam(match.inMatchLobby ? {} : onBack) }
                .overlay(alignment: .topTrailing) { if !match.inMatchLobby { menu } }

            ScrollView {
                VStack(spacing: 16) {
                    if !match.inMatchLobby { singlePlayerButton }
                    // Also as the page fades into the countdown.
                    if inTeam || match.phase == .playing {
                        TeamCard(match: match, adding: $adding, reporting: $reporting, blocking: $blocking, onLeave: { leavingFirst {} }) { pickingGame = true }
                            .transition(.scale(scale: 0.95).combined(with: .opacity))
                    } else if let problem = match.problem, problem != .permissionDenied {
                        problemCard(problem)
                    }
                    if !match.inMatchLobby { playersCard }
                    if offersCode { shareCodeButton }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 16)
        .animation(.easeInOut(duration: 0.25), value: match.phase)
        .animation(.easeInOut(duration: 0.2), value: match.members)
        .animation(.easeInOut(duration: 0.2), value: match.waitingFriends.map(\.id))
        .animation(.easeInOut(duration: 0.2), value: profile.asking)
        // Someone comes online and moves up.
        .animation(.easeInOut(duration: 0.25), value: profile.friends.map(\.id))
        .animation(.easeInOut(duration: 0.25), value: profile.recentStrangers.map(\.id))
        .task(id: profile.me?.id) {
            if profile.me == nil { await profile.load() }
            await profile.loadAll()
            await profile.followOnline(recent: true)
        }
        // Who's a friend already, for the menus: again when someone joins.
        .task(id: match.profileIDs) {
            if !match.profileIDs.isEmpty { await profile.loadFriends() }
        }
        .sheet(isPresented: $pickingGame) {
            GamePickerSheet(match: match).environment(\.appTheme, theme)
        }
        .sheet(isPresented: $makingProfile, onDismiss: {
            let next = afterProfile
            afterProfile = nil
            if madeProfile { next?() }
        }) {
            MakeProfileView { madeProfile = true }
                .environment(\.appTheme, theme)
        }
        .alert("Leave this game?", isPresented: $askingToLeave) {
            Button("Leave", role: .destructive) {
                match.leave()
                match.stopDiscovery()
                let next = afterLeaving
                afterLeaving = nil
                next?()
            }
            Button("Stay", role: .cancel) { afterLeaving = nil }
        } message: {
            Text(match.isHost && match.members.count > 1 ? "You're the leader, so the game ends for everyone."
                : match.inMatchLobby ? "You'll need a new invite to play with them again." : "You can join again with the code.")
        }
        .playerSafetyAlerts(
            adding: $adding,
            reporting: $reporting,
            blocking: $blocking,
            blockNote: !inTeam ? "" : match.isHost ? "They'll be taken off your team." : "If they're in this game, you'll leave it.",
            report: { person, reason in await profile.report(person.id, for: reason) },
            block: { person in
                guard await profile.block(person.id) else { return false }
                match.partWays(with: person.id)
                return true
            }
        )
    }

    /// Other screens and a run alone leave the team together: it's here on coming back, and the
    /// game starts wherever everyone is.
    private func keepingTeam(_ action: @escaping () -> Void) {
        if match.isInOnlineTeam { action() } else { leavingFirst(action) }
    }

    /// Another game, with one waiting, asks first.
    private func leavingFirst(_ action: @escaping () -> Void) {
        guard inTeam else {
            match.problem = nil
            action()
            return
        }
        afterLeaving = action
        askingToLeave = true
    }

    /// Online play needs a profile, so everyone in a room can be reported and blocked.
    private func online(_ action: @escaping () -> Void) {
        guard profile.needsProfile else {
            action()
            return
        }
        madeProfile = false
        afterProfile = action
        makingProfile = true
    }

    // MARK: - "…"

    private var menu: some View {
        let waiting = profile.received.count
        return Menu {
            Button("Join with Code", systemImage: "keyboard") { leavingFirst(onEnterCode) }
            Button("Share Game Code", systemImage: "square.and.arrow.up", action: shareCode)
            Divider()
            Button("Find Players", systemImage: "magnifyingglass") { onFriends(.find) }
            Button("All Friends", systemImage: "person.2") { onFriends(.friends) }
            Button(waiting > 0 ? "Friend Requests (\(waiting))" : "Friend Requests", systemImage: "envelope") { onFriends(.requests) }
            Button("Blocked Players", systemImage: "hand.raised") { onFriends(.blocked) }
            Divider()
            Button("Play Offline (Nearby)", systemImage: "wifi") { leavingFirst(onNearby) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(theme.controlLabel)
                .frame(width: 44, height: 44)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                    shape.fill(game.keyEdge).offset(y: 4)
                    shape.fill(game.key)
                }
                .overlay(alignment: .topTrailing) {
                    NotificationBadge(count: waiting)
                        .offset(x: 6, y: -6)
                }
        }
        .menuOrder(.fixed)
        .accessibilityLabel(waiting > 0 ? "More, \(waiting) friend request\(waiting == 1 ? "" : "s")" : "More")
    }

    // MARK: - The game code

    /// A game with only us in it, or the one we're in, and the share sheet.
    private func shareCode() {
        online { OnlineMatchmaker.shared.shareCode() }
    }

    private var shareCodeButton: some View {
        Button {
            Haptics.ui()
            shareCode()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .accessibilityHidden(true)
                Text("Share Game Code")
                    .font(.gameDisplay(17))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(game.onAccent)
            .frame(maxWidth: .infinity, minHeight: 58)
        }
        .buttonStyle(GameKeyStyle(fill: game.accent, edge: game.accentEdge, radius: 18, depth: 6))
        .accessibilityHint("Makes an online game and shares its code")
    }

    /// Why the last game ended or couldn't be joined.
    private func problemCard(_ problem: NearbyMatch.Problem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(problem.text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Haptics.ui()
                match.problem = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(theme.mutedText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(-10)
            .accessibilityLabel("Close")
        }
        .padding(16)
        .background { GameCard(outline: game.flame) }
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
            .overlay {
                // So it shows on a white card too.
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(game.keyEdge, lineWidth: 1.5)
            }
        }
        .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 12, depth: 4))
    }

    // MARK: - Players

    private var playersCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            tabs

            if profile.needsProfile {
                emptyFriends("Make a player profile to play with friends.", button: "Make a Profile", icon: "person.crop.circle.badge.plus") { online {} }
            } else if tab == .friends ? !profile.friends.isEmpty : !profile.recentStrangers.isEmpty {
                switch tab {
                case .friends: rows(profile.friends, row: friendRow)
                case .recent: rows(profile.recentStrangers, row: recentRow)
                }
            } else if profile.friendsLoaded {
                switch tab {
                case .friends: emptyFriends("No friends yet. Add some to play together.", button: "Find Players", icon: "magnifyingglass") { onFriends(.find) }
                case .recent: note("Players from your online games show up here.")
                }
            } else if profile.problem != nil {
                emptyFriends("Couldn't load your friends.", button: "Open Friends", icon: "person.2.fill") { onFriends(.friends) }
            } else {
                ProgressView()
                    .tint(theme.mutedText)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .accessibilityLabel("Loading friends")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GameCard() }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases, id: \.self) { choice in
                let isOpen = tab == choice
                Button {
                    Haptics.ui()
                    withAnimation(.easeInOut(duration: 0.2)) { pickedTab = choice }
                } label: {
                    HStack(spacing: 5) {
                        Text(choice.rawValue)
                            .font(.gameLabel(12))
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if let count = count(choice) {
                            Text(count)
                                .font(.gameLabel(11))
                                .monospacedDigit()
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(isOpen ? game.accent.opacity(0.25) : game.softText.opacity(0.16)))
                                .fixedSize()
                        }
                    }
                    .foregroundStyle(isOpen ? game.accentInk : theme.mutedText)
                    .padding(.horizontal, 8)
                    // Recently Played is the longer one.
                    .frame(maxWidth: choice == .friends ? nil : .infinity, minHeight: 44)
                    .frame(minWidth: choice == .friends ? 118 : nil)
                        .background {
                            if isOpen {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(.white)
                                    .shadow(color: .black.opacity(0.1), radius: 3, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOpen ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(theme.secondaryStrongFill))
    }

    /// How many are on a tab; never more than "10+".
    private func count(_ tab: Tab) -> String? {
        guard profile.friendsLoaded, !profile.needsProfile else { return nil }
        return Self.countText(tab == .friends ? profile.friends.count : profile.recentStrangers.count)
    }

    static func countText(_ count: Int) -> String { count > 10 ? "10+" : "\(count)" }

    private func rows<Person: Identifiable>(_ people: [Person], row: @escaping (Person) -> some View) -> some View {
        ForEach(people) { person in
            if person.id != people.first?.id {
                Rectangle().fill(theme.divider).frame(height: 1)
            }
            row(person)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(theme.mutedText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 56)
    }

    /// + asks them into the game, as with a friend; "…" has Add Friend, Report and Block.
    private func recentRow(_ player: PlayerProfile.Recent) -> some View {
        HStack(spacing: 10) {
            AvatarView(avatar: player.avatar, name: player.name, size: 40, isOnline: player.online == true)
            VStack(alignment: .leading, spacing: 1) {
                Text(player.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.controlLabel)
                Text(player.date.formatted(.relative(presentation: .named, unitsStyle: .narrow)))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            .accessibilityValue(player.online == true ? "Online" : "")
            Spacer(minLength: 4)
            addButton(player.invitee, team: player.team)
            PlayerSafetyMenu(
                person: SafetyPerson(id: player.id, name: player.name),
                relation: profile.friendsLoaded ? profile.relation(with: player.id) : player.relation,
                isOnline: true,
                onAdd: { adding = $0 },
                onReport: { reporting = $0 },
                onBlock: { blocking = $0 }
            )
            .equatable()
            .padding(.trailing, -8)
        }
        .frame(minHeight: 52)
    }

    private func emptyFriends(_ text: String, button: String, icon: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Text(text)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            smallButton(button, icon: icon, action: action)
        }
        .padding(.bottom, 4)
    }

    private func friendRow(_ friend: PlayerProfile.Friend) -> some View {
        HStack(spacing: 10) {
            AvatarView(avatar: friend.avatar, name: friend.shownName, size: 40, isOnline: friend.online == true)
            Text(friend.shownName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .lineLimit(1)
                .accessibilityValue(friend.online == true ? "Online" : "")
            Spacer(minLength: 4)
            addButton(friend.invitee, team: friend.team)
        }
        .frame(minHeight: 52)
    }

    /// Someone in a team already, while we're in none: ask to join them.
    @ViewBuilder
    private func addButton(_ person: NearbyMatch.WaitingFriend, team: PlayerProfile.TeamState?) -> some View {
        if let team, !inTeam, !match.isInMatch { joinButton(person, team: team) } else { plusButton(person) }
    }

    /// The group with a + asks, the hourglass waits (and takes it back), and a lock shows a full team.
    private func joinButton(_ person: NearbyMatch.WaitingFriend, team: PlayerProfile.TeamState) -> some View {
        let asking = profile.asking.flatMap { $0.id == person.id ? $0 : nil }
        let isFull = asking == nil && team == .full
        return Button {
            Haptics.ui()
            if asking == nil { profile.askToJoin(person.id, name: person.name) } else { profile.stopAsking() }
        } label: {
            Image(systemName: asking == nil ? "person.3.fill" : "hourglass")
                .font(.system(size: asking == nil ? 14 : 17, weight: .bold))
                .foregroundStyle(isFull ? theme.mutedText : .white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(isFull ? game.softText.opacity(0.16) : asking == nil ? game.sky : game.gem))
                .overlay(alignment: .topTrailing) {
                    if asking == nil {
                        Image(systemName: isFull ? "lock.fill" : "plus")
                            .font(.system(size: isFull ? 9 : 10, weight: .black))
                            .foregroundStyle(isFull ? .white : game.onAccent)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(isFull ? game.softText : game.accent))
                            .offset(x: 4, y: -4)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isFull)
        .accessibilityLabel(isFull ? "\(person.name)'s team is full" : asking == nil ? "Ask to join \(person.name)'s team" : "Asked to join \(person.name)'s team")
        .accessibilityValue(asking?.waitsForMatch == true || asking == nil && team == .playing ? "In a match" : "")
        .accessibilityHint(asking == nil ? "" : "Takes the request back")
    }

    /// + asks them in, making the game first if there is none. A tick once they're asked or in;
    /// the leader's tick takes an invite back.
    private func plusButton(_ person: NearbyMatch.WaitingFriend) -> some View {
        let waiting = inTeam ? match.waitingFriends.first { $0.id == person.id } : nil
        let isIn = inTeam && (waiting != nil || match.isMember(person.id))
        let isOff = isIn ? !(match.isHost && waiting != nil) : inTeam && (match.openSeats == 0 || match.members.isEmpty)
        return Button {
            Haptics.ui()
            if let waiting {
                match.stopWaiting(for: waiting)
            } else {
                online { OnlineMatchmaker.shared.invite([person]) }
            }
        } label: {
            Image(systemName: isIn ? "checkmark" : "plus")
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(isIn ? .white : game.onAccent)
                .frame(width: 40, height: 40)
                .background(Circle().fill(isIn ? game.gem : game.accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff && !isIn ? 0.4 : 1)
        .accessibilityLabel(isIn ? "\(person.name) is in the game" : "Add \(person.name) to the game")
        .accessibilityAddTraits(isIn ? .isSelected : [])
    }

    // MARK: - Alone

    private var singlePlayerButton: some View {
        Button {
            Haptics.ui()
            keepingTeam(onSinglePlayer)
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
