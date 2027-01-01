import SwiftUI

/// Home → Play with Friends: everyone to play with. + on a player
/// makes an online game with them in it, on its own card above the list. Also where a player
/// out of an online match waits: then only that card, as nobody can join until the match is over.
struct ArcadeView: View {
    let onNearby: () -> Void
    let onEnterCode: () -> Void
    let onFriends: (FriendsView.Page) -> Void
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
    @State private var viewing: SafetyPerson?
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
            PageHeader(title: "Play with Friends", tint: .orange) { keepingTeam(match.inMatchLobby ? {} : onBack) }
                .overlay(alignment: .topTrailing) { if !match.inMatchLobby { menu } }
                .overlay(alignment: .top) { playerID }

            ScrollView {
                VStack(spacing: 16) {
                    // Also as the page fades into the countdown.
                    if inTeam || match.phase == .playing {
                        TeamCard(match: match, adding: $adding, reporting: $reporting, blocking: $blocking, onLeave: { leavingFirst {} }) { pickingGame = true }
                            .transition(.scale(scale: 0.95).combined(with: .opacity))
                    } else {
                        if let problem = match.problem, problem != .permissionDenied {
                            problemCard(problem)
                        }
                        if !match.isInMatch { bench }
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
        // Nothing here works without a profile, but Not Now still leads to Play Offline.
        .onAppear { if profile.needsProfile, !inTeam, !match.isInMatch { online {} } }
        .task(id: profile.me?.id) {
            if profile.me == nil { await profile.load() }
            await profile.loadAll()
            await profile.followOnline(recent: true)
        }
        // Who's a friend already, for the menus: again when someone joins.
        .task(id: match.profileIDs) {
            if !match.profileIDs.isEmpty { await profile.loadFriends() }
        }
        .playerSheet($viewing) { friend in
            online { OnlineMatchmaker.shared.invite([friend.invitee]) }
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
        .gamePrompt(isPresented: $askingToLeave) {
            GamePrompt(
                art: .symbol("rectangle.portrait.and.arrow.right", Color(hex: 0xF04B50)), title: "Leave this game?",
                message: match.isHost && match.members.count > 1 ? "You're the leader, so the game ends for everyone."
                    : match.inMatchLobby ? "You'll need a new invite to play with them again." : "You can join again with the code.",
                choices: [
                    .init("Stay") { afterLeaving = nil },
                    .init("Leave", role: .danger) {
                        match.leave()
                        match.stopDiscovery()
                        let next = afterLeaving
                        afterLeaving = nil
                        next?()
                    }
                ]
            )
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

    /// Between Back and the menu, for a friend to type in Find Players. A long press copies it.
    @ViewBuilder
    private var playerID: some View {
        if !profile.needsProfile, let id = profile.me?.id {
            VStack(spacing: 1) {
                Text("Player ID")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
                    .accessibilityHidden(true)
                Text(PlayerProfile.formatted(id))
                    .font(.gameLabel(17))
                    .monospacedDigit()
                    .tracking(0.6)
                    .foregroundStyle(theme.primaryText)
                    .textSelection(.enabled)
                    .accessibilityLabel("Player ID " + id.map(String.init).joined(separator: " "))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(height: 49)
            .padding(.horizontal, 58)
        }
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
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(game.onKey)
                .frame(width: 48, height: 44)
                .padding(.bottom, 5)
                .background { MenuBox(fill: game.key, edge: game.keyEdge, radius: 15) }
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
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .accessibilityHidden(true)
                Text("Share Game Code")
                    .font(.gameDisplay(14))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(game.onAccent)
            .frame(maxWidth: .infinity, minHeight: 42)
        }
        .buttonStyle(GameKeyStyle(fill: game.accent, edge: game.accentEdge, radius: 15, depth: 5))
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
            .foregroundStyle(game.onKey)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 12, depth: 4))
    }

    // MARK: - Players

    /// No team yet: you on your bar, and empty places. One of them makes a game and shares its code.
    private var bench: some View {
        HStack(alignment: .bottom, spacing: 8) {
            benchPlace("You") {
                AvatarView(avatar: profile.needsProfile ? nil : profile.me?.avatar, name: profile.me?.name ?? match.displayName, size: 54, photo: profile.photo)
                    .overlay { Circle().strokeBorder(MenuInk.rim, lineWidth: 2.5) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("You")
            ForEach(0..<3, id: \.self) { place in
                Button {
                    Haptics.ui()
                    shareCode()
                } label: {
                    benchPlace("Add") {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .black))
                            .foregroundStyle(MenuInk.text)
                            .frame(width: 54, height: 54)
                            .background { Circle().fill(.white.opacity(0.3)) }
                            .overlay {
                                Circle().strokeBorder(MenuInk.rim, style: StrokeStyle(lineWidth: 2.5, dash: [6, 5]))
                            }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add a player")
                .accessibilityHint("Makes an online game and shares its code")
                .accessibilityHidden(place > 0)
            }
        }
        .foregroundStyle(theme.onTeam)
        .padding(.horizontal, 14)
        .padding(.top, 13)
        .padding(.bottom, 17)
        .background { MenuBox(fill: theme.teamFill, edge: theme.teamEdge, radius: 22, depth: 7, shine: 0.25) }
    }

    private func benchPlace(_ name: String, @ViewBuilder _ player: () -> some View) -> some View {
        VStack(spacing: 5) {
            VStack(spacing: -7) {
                player().zIndex(1)
                MenuPlate(fill: Color(hex: 0xEAF6FF), edge: Color(hex: 0x6FA9CF))
                    .frame(maxWidth: 74)
                    .frame(height: 17)
            }
            Text(name).font(.gameLabel(14))
        }
        .frame(maxWidth: .infinity)
    }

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
        HStack(spacing: 8) {
            ForEach(Tab.allCases, id: \.self) { choice in
                let isOpen = tab == choice
                Button {
                    Haptics.ui()
                    withAnimation(.easeInOut(duration: 0.2)) { pickedTab = choice }
                } label: {
                    HStack(spacing: 5) {
                        Text(choice.rawValue)
                            .font(.gameLabel(14))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if let count = count(choice) {
                            Text("· " + count)
                                .font(.gameLabel(14))
                                .monospacedDigit()
                                .fixedSize()
                        }
                    }
                    .foregroundStyle(isOpen ? game.onAccent : game.onKey)
                    .padding(.horizontal, 8)
                    // Recently Played is the longer one; an iPad has room for two halves.
                    .frame(maxWidth: choice == .friends && UIDevice.current.userInterfaceIdiom != .pad ? nil : .infinity, minHeight: 41)
                    .frame(minWidth: choice == .friends ? 124 : nil)
                }
                .buttonStyle(GameKeyStyle(
                    fill: isOpen ? game.accent : game.key, edge: isOpen ? game.accentEdge : game.keyEdge, radius: 14
                ))
                .accessibilityAddTraits(isOpen ? .isSelected : [])
            }
        }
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
            ProfileTap(isOnline: player.online == true) {
                viewing = SafetyPerson(id: player.id, name: player.name)
            } label: {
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
                }
            }
            addButton(player.invitee, team: player.team)
            PlayerSafetyMenu(
                person: SafetyPerson(id: player.id, name: player.name),
                relation: profile.friendsLoaded ? profile.relation(with: player.id) : player.relation,
                isOnline: true,
                onView: { viewing = $0 },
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
            ProfileTap(isOnline: friend.online == true) {
                viewing = SafetyPerson(id: friend.id, name: friend.shownName)
            } label: {
                HStack(spacing: 10) {
                    AvatarView(avatar: friend.avatar, name: friend.shownName, size: 40, isOnline: friend.online == true)
                    Text(friend.shownName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(theme.controlLabel)
                        .lineLimit(1)
                }
            }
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
                .foregroundStyle(isFull ? Color(hex: 0x4F566B) : .white)
                .frame(width: 44, height: 38)
                .padding(.bottom, 4)
                .background {
                    MenuBox(
                        fill: Color(hex: isFull ? 0xE3E9F2 : asking == nil ? 0x1466D8 : 0x7A3CF0),
                        edge: Color(hex: isFull ? 0xA9B4C8 : asking == nil ? 0x0A3A86 : 0x45199C), radius: 14, depth: 4
                    )
                }
                .overlay(alignment: .topTrailing) {
                    if asking == nil {
                        Image(systemName: isFull ? "lock.fill" : "plus")
                            .font(.system(size: isFull ? 9 : 10, weight: .black))
                            .foregroundStyle(isFull ? .white : game.onAccent)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(isFull ? Color(hex: 0x4F566B) : game.accent))
                            .overlay { Circle().strokeBorder(MenuInk.rim, lineWidth: 1.5) }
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
                .foregroundStyle(MenuInk.text)
                .frame(width: 44, height: 38)
                .padding(.bottom, 4)
                .background {
                    MenuBox(
                        fill: isIn ? Color(hex: 0x7FDB4B) : game.accent, edge: isIn ? Color(hex: 0x3E8F1C) : game.accentEdge,
                        radius: 14, depth: 4
                    )
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff && !isIn ? 0.4 : 1)
        .accessibilityLabel(isIn ? "\(person.name) is in the game" : "Add \(person.name) to the game")
        .accessibilityAddTraits(isIn ? .isSelected : [])
    }
}
