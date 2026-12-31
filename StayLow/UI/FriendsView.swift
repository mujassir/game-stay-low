import SwiftUI
import UIKit

/// The top of Settings: the player's name and ID, with Edit, Friends and Share ID (#71).
struct PlayerProfileCard: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    @State private var editing = false
    @State private var makingProfile = false

    let onFriends: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if profile.needsProfile {
                Text(profile.isDeleted
                    ? "You deleted your profile. Make a new one to have a player ID and friends."
                    : "Make a profile to have a player ID, add friends and play online.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
                FriendsButton(title: "Make a Profile", icon: "person.crop.circle.badge.plus", primary: true) {
                    makingProfile = true
                }
            } else {
                if let me = profile.me {
                    player(me)
                } else if profile.problem == nil {
                    ProgressView()
                        .tint(theme.mutedText)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .accessibilityLabel("Getting your player ID")
                }
                HStack(spacing: 12) {
                    FriendsButton(title: "Friends", icon: "home-friends", primary: true, badge: profile.received.count, action: onFriends)
                    if let me = profile.me { shareKey(PlayerProfile.formatted(me.id)) }
                }
            }

            FriendsProblem()
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 18)
        .background { GameCard() }
        .task {
            await profile.load()
            await profile.loadFriends()
        }
        .sheet(isPresented: $makingProfile) {
            MakeProfileView().environment(\.appTheme, theme)
        }
        .sheet(isPresented: $editing) {
            EditPlayerView()
                .environment(\.appTheme, theme)
        }
    }

    @ViewBuilder
    private func player(_ me: PlayerProfile.Me) -> some View {
        HStack(spacing: 12) {
            AvatarView(avatar: me.avatar, name: me.name, size: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(me.name)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                Text(PlayerProfile.formatted(me.id))
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .accessibilityLabel("Player ID " + me.id.map(String.init).joined(separator: " "))
            }
            Spacer(minLength: 0)
            Button {
                Haptics.ui()
                editing = true
            } label: {
                MenuIcon("pencil", size: 25)
                    .frame(width: 46, height: 42)
            }
            .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 15))
            .accessibilityLabel("Edit player card")
        }
        if me.nameRefused == true {
            Text("That name isn't allowed, so other players see “\(me.name)”. Tap the pencil to pick another.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The share sheet has Copy too.
    private func shareKey(_ id: String) -> some View {
        ShareLink(item: "Add me on Stay Low! My player ID is \(id). In the game, open Play with Friends (Arcade in older versions), tap … and Find Players.") {
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .bold))
                Text("Share ID")
                    .font(.gameLabel(14))
                    .tracking(0.3)
                    .textCase(.uppercase)
            }
            .foregroundStyle(theme.game.onKey)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 12, depth: 4))
        .accessibilityLabel("Share player ID")
    }
}

/// Friends (#71): friends and recent players. The menu at the top right opens the rest:
/// finding players, requests and blocked players.
struct FriendsView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    /// Play Together: the team page, with this friend invited.
    let onPlay: (PlayerProfile.Friend) -> Void
    let onBack: () -> Void
    /// Where it opened: Back leaves from here.
    private let first: Page

    init(page: Page = .friends, onPlay: @escaping (PlayerProfile.Friend) -> Void, onBack: @escaping () -> Void) {
        first = page
        self.onPlay = onPlay
        self.onBack = onBack
        _page = State(initialValue: page)
    }

    enum Page {
        case friends, find, requests, blocked

        var title: String {
            switch self {
            case .friends: return "Friends"
            case .find: return "Find Players"
            case .requests: return "Requests"
            case .blocked: return "Blocked"
            }
        }
    }

    @State private var page: Page
    @State private var query = ""
    @State private var found: [PlayerProfile.Found]?
    @State private var searchProblem: String?
    @State private var searching = false
    /// Being answered, added or removed: their buttons wait.
    @State private var busy: Set<String> = []
    @State private var renaming: PlayerProfile.Friend?
    @State private var nickname = ""
    @State private var removing: PlayerProfile.Friend?
    @State private var reporting: SafetyPerson?
    @State private var blocking: SafetyPerson?
    @State private var viewing: SafetyPerson?
    @State private var makingProfile = false
    @FocusState private var searchFocused: Bool

    private static let blockedRed = Color(red: 0.80, green: 0.16, blue: 0.24)

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 18) {
            PageHeader(title: page.title, tint: .orange, backLabel: page == first ? "Back" : "Back to Friends") {
                searchFocused = false
                if page == first { onBack() } else { page = .friends }
            }
            .overlay(alignment: .topTrailing) {
                if page == .friends, !profile.needsProfile { pageMenu }
            }

            ScrollView {
                VStack(spacing: 16) {
                    if profile.needsProfile {
                        emptyNote("Make a player profile to add friends and play online.")
                        FriendsButton(title: "Make a Profile", icon: "person.crop.circle.badge.plus", primary: true) {
                            makingProfile = true
                        }
                    } else {
                        sections
                    }
                    FriendsProblem()
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
            .refreshable { await profile.loadAll() }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 16)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .animation(.easeInOut(duration: 0.2), value: page)
        .animation(.easeInOut(duration: 0.2), value: profile.people)
        .animation(.easeInOut(duration: 0.2), value: found)
        .animation(.easeInOut(duration: 0.2), value: profile.recent)
        .task(id: profile.me?.id) {
            if profile.me == nil { await profile.load() }
            await profile.loadAll()
            await profile.followOnline(recent: true)
        }
        .task(id: trimmed) { await search() }
        .gamePrompt($renaming) { friend in
            GamePrompt(
                art: .symbol("pencil", HomeKey.friends.fill), title: "Nickname",
                message: "Only you see it. Leave it empty to show \(friend.name).",
                field: .init(text: $nickname, placeholder: friend.name),
                choices: [
                    .init("Cancel"),
                    .init("Save", role: .main) {
                        act(on: friend.id) { await profile.edit(friend.id, nickname: nickname) }
                    }
                ]
            )
        }
        .gamePrompt($removing) { friend in
            GamePrompt(
                art: .symbol("person.fill.xmark", Color(hex: 0xF04B50)), title: "Remove friend?",
                message: "You and \(friend.shownName) won't be friends any more.",
                choices: [
                    .init("Cancel"),
                    .init("Remove", role: .danger) {
                        act(on: friend.id) { await profile.remove(friend.id) }
                    }
                ]
            )
        }
        .playerSafetyAlerts(
            reporting: $reporting,
            blocking: $blocking,
            blockNote: "",
            report: { person, reason in await profile.report(person.id, for: reason) },
            block: { person in await profile.block(person.id) }
        )
        .playerSheet($viewing, onPlay: onPlay)
        .sheet(isPresented: $makingProfile, onDismiss: { Task { await profile.loadAll() } }) {
            MakeProfileView().environment(\.appTheme, theme)
        }
    }

    @ViewBuilder
    private var sections: some View {
        switch page {
        case .friends:
            friendsList
            recentList
        case .find:
            searchCard
        case .requests:
            requests
            sentList
            if profile.friendsLoaded, profile.received.isEmpty, profile.sent.isEmpty {
                emptyNote("No friend requests right now.")
            }
        case .blocked:
            blockedList
            if profile.friendsLoaded, profile.blocked.isEmpty {
                emptyNote("You haven't blocked anyone. To block a player, tap … next to their name.")
            }
        }
    }

    /// "…" at the top right, with a red count while requests wait.
    private var pageMenu: some View {
        let waiting = profile.received.count
        return Menu {
            Button("Find Players", systemImage: "magnifyingglass") { open(.find) }
            Button(waiting > 0 ? "Friend Requests (\(waiting))" : "Friend Requests", systemImage: "envelope") { open(.requests) }
            Button("Blocked Players", systemImage: "hand.raised") { open(.blocked) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(theme.game.onKey)
                .frame(width: 48, height: 44)
                .padding(.bottom, 5)
                .background { MenuBox(fill: theme.game.key, edge: theme.game.keyEdge, radius: 15) }
                .overlay(alignment: .topTrailing) {
                    if waiting > 0 {
                        Text("\(waiting)")
                            .font(.gameLabel(12))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(.red))
                            .offset(x: 6, y: -6)
                    }
                }
        }
        .accessibilityLabel(waiting > 0 ? "More, \(waiting) friend request\(waiting == 1 ? "" : "s")" : "More")
    }

    private func open(_ page: Page) {
        Haptics.ui()
        self.page = page
        if page == .find { searchFocused = true }
    }

    private func emptyNote(_ text: String) -> some View {
        note(text)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
    }

    private func act(on id: String, _ work: @escaping () async -> Void) {
        guard busy.insert(id).inserted else { return }
        Haptics.ui()
        Task {
            await work()
            busy.remove(id)
        }
    }

    // MARK: - Search

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(theme.mutedText)
                    .accessibilityHidden(true)
                TextField("", text: $query, prompt: Text("Name or player ID").foregroundStyle(theme.mutedText))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.controlLabel)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($searchFocused)
                    .tint(theme.cursor)
                if searching {
                    ProgressView()
                        .controlSize(.small)
                        .tint(theme.mutedText)
                } else if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(theme.mutedText)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .frame(minHeight: 44)

            if let searchProblem {
                note(searchProblem)
            } else if let found = found?.filter({ player in !profile.blocked.contains { $0.id == player.id } }) {
                if found.isEmpty {
                    note("No players found. Names can hide from search; a player ID always works.")
                }
                ForEach(found) { player in
                    divider
                    // The ID on every row: names aren't unique.
                    row(name: player.name, avatar: player.avatar, id: player.id) { relationButton(player.id, player.relation) }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background { SectionCard(color: theme.game.sky) }
    }

    /// A moment after the last letter, so typing a name is one search.
    private func search() async {
        searchProblem = nil
        guard trimmed.count >= 2, !profile.needsProfile else {
            found = nil
            searching = false
            return
        }
        searching = true
        do {
            try await Task.sleep(for: .milliseconds(400))
            if profile.me == nil { await profile.load() }
            let players = try await profile.search(trimmed)
            try Task.checkCancellation()
            found = players
            searching = false
        } catch {
            // Cancelled: a newer search is on, and has the page now.
            guard !Task.isCancelled else { return }
            found = nil
            searchProblem = error.localizedDescription
            searching = false
        }
    }

    /// Add, Accept, or how things stand. The friends list knows better than an older answer.
    @ViewBuilder
    private func relationButton(_ id: String, _ earlier: PlayerProfile.Relation) -> some View {
        switch profile.friendsLoaded ? profile.people.first(where: { $0.id == id })?.state ?? .none : earlier {
        case .none:
            pill("Add", primary: true, id: id) { await profile.add(id) }
        case .received:
            pill("Accept", primary: true, id: id) { await profile.add(id) }
        case .sent:
            status("Asked")
        case .friends:
            status("Friends")
        }
    }

    // MARK: - Lists

    @ViewBuilder
    private var requests: some View {
        if !profile.received.isEmpty {
            card("Friend requests", icon: "envelope.fill", color: theme.game.flame, profile.received) { friend in
                VStack(spacing: 8) {
                    row(name: friend.name, avatar: friend.avatar, id: friend.id) {
                        moreMenu(SafetyPerson(id: friend.id, name: friend.name)) {}
                    }
                    HStack(spacing: 10) {
                        answerKey("Reject", friend) { await profile.remove(friend.id) }
                        answerKey("Accept", friend, primary: true) { await profile.add(friend.id) }
                    }
                }
                .padding(.bottom, 4)
            }
        }
    }

    @ViewBuilder
    private var friendsList: some View {
        if !profile.friends.isEmpty {
            list("Your friends", icon: "person.2.fill", color: theme.game.accentInk, profile.friends) { friend in
                if friend.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.mutedText)
                        .accessibilityLabel("Pinned")
                }
                moreMenu(SafetyPerson(id: friend.id, name: friend.shownName)) {
                    viewButton(SafetyPerson(id: friend.id, name: friend.shownName))
                    Button("Play Together", systemImage: "gamecontroller") {
                        Haptics.ui()
                        onPlay(friend)
                    }
                    Divider()
                    friendActions(friend)
                }
            }
        } else if profile.friendsLoaded {
            emptyNote("No friends yet. Find players by name, or swap player IDs with a friend.")
            FriendsButton(title: "Find Players", icon: "magnifyingglass", primary: true) { open(.find) }
        }
    }

    @ViewBuilder
    private var sentList: some View {
        if !profile.sent.isEmpty {
            list("Waiting for an answer", icon: "hourglass", color: theme.game.softText, profile.sent) { friend in
                pill("Cancel", primary: false, id: friend.id) { await profile.remove(friend.id) }
            }
        }
    }

    /// Online games only: over Wi‑Fi the relay doesn't know who played.
    @ViewBuilder
    private var recentList: some View {
        let recent = profile.recentStrangers
        if !recent.isEmpty {
            card("Recently played", icon: "clock.fill", color: theme.game.gold, recent) { player in
                row(name: player.name, avatar: player.avatar, detail: player.date.formatted(.relative(presentation: .named, unitsStyle: .narrow)), id: player.id, isOnline: player.online == true, opens: true) {
                    relationButton(player.id, player.relation)
                    moreMenu(SafetyPerson(id: player.id, name: player.name)) {
                        viewButton(SafetyPerson(id: player.id, name: player.name))
                        if profile.relation(with: player.id) == .sent {
                            Button("Cancel Request", systemImage: "person.badge.minus") {
                                act(on: player.id) { await profile.remove(player.id) }
                            }
                            Divider()
                        } else if profile.relation(with: player.id) == .none {
                            // Only friends can be invited.
                            Button("Add Friend", systemImage: "person.badge.plus") {
                                act(on: player.id) { await profile.add(player.id) }
                            }
                            Divider()
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var blockedList: some View {
        if !profile.blocked.isEmpty {
            card("Blocked players", icon: "hand.raised.fill", color: Self.blockedRed, profile.blocked) { player in
                row(name: player.name, avatar: player.avatar, id: player.id) {
                    pill("Unblock", primary: false, id: player.id) { await profile.unblock(player.id) }
                }
            }
        }
    }

    @ViewBuilder
    private func friendActions(_ friend: PlayerProfile.Friend) -> some View {
        Button(friend.pinned ? "Unpin" : "Pin to Top", systemImage: friend.pinned ? "pin.slash" : "pin") {
            act(on: friend.id) { await profile.edit(friend.id, pinned: !friend.pinned) }
        }
        Button("Nickname", systemImage: "pencil") {
            nickname = friend.nickname ?? ""
            renaming = friend
        }
        Button("Remove Friend", systemImage: "person.badge.minus", role: .destructive) {
            removing = friend
        }
        Divider()
    }

    /// "…": what's special to the list, then Report and Block.
    private func moreMenu(_ person: SafetyPerson, @ViewBuilder first: () -> some View) -> some View {
        Menu {
            first()
            Button("Report", systemImage: "exclamationmark.bubble") { reporting = person }
            Button("Block", systemImage: "hand.raised", role: .destructive) { blocking = person }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(theme.controlLabel)
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .disabled(busy.contains(person.id))
        .accessibilityLabel("More for \(person.name)")
    }

    private func viewButton(_ person: SafetyPerson) -> some View {
        Button("View Profile", systemImage: "person.crop.circle") {
            Haptics.ui()
            viewing = person
        }
    }

    private func list(_ title: String, icon: String, color: Color, _ people: [PlayerProfile.Friend], @ViewBuilder trailing: @escaping (PlayerProfile.Friend) -> some View) -> some View {
        card(title, icon: icon, color: color, people) { friend in
            row(name: friend.shownName, avatar: friend.avatar, detail: friend.nickname == nil ? nil : friend.name, id: friend.id, isOnline: friend.online == true, opens: friend.state == .friends) { trailing(friend) }
        }
    }

    private func card<Item: Identifiable>(_ title: String, icon: String, color: Color, _ items: [Item], @ViewBuilder row: @escaping (Item) -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FriendsLabel(text: title, icon: icon, color: color)
            ForEach(items) { item in
                if item.id != items.first?.id { divider }
                row(item)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background { SectionCard(color: color) }
    }

    /// `opens`: a tap on the picture or the name shows their profile.
    private func row(name: String, avatar: String?, detail: String? = nil, id: String, isOnline: Bool = false, opens: Bool = false, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 8) {
            if opens {
                ProfileTap(isOnline: isOnline) {
                    viewing = SafetyPerson(id: id, name: name)
                } label: {
                    player(name: name, avatar: avatar, detail: detail, id: id, isOnline: isOnline)
                }
            } else {
                player(name: name, avatar: avatar, detail: detail, id: id, isOnline: isOnline)
                Spacer(minLength: 4)
            }
            trailing()
        }
        .frame(minHeight: 48)
    }

    private func player(name: String, avatar: String?, detail: String?, id: String, isOnline: Bool) -> some View {
        HStack(spacing: 8) {
            AvatarView(avatar: avatar, name: name, size: 36, isOnline: isOnline)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.controlLabel)
                Text([detail, PlayerProfile.formatted(id)].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            .accessibilityValue(isOnline ? "Online" : "")
        }
    }

    private func pill(_ title: String, primary: Bool, id: String, action: @escaping () async -> Void) -> some View {
        Button {
            act(on: id, action)
        } label: {
            Text(title)
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(primary ? theme.game.onAccent : theme.game.onKey)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .padding(.top, 9)
                .padding(.bottom, 13)
                .background {
                    MenuBox(
                        fill: primary ? theme.game.accent : theme.game.key, edge: primary ? theme.game.accentEdge : theme.game.keyEdge,
                        radius: 13, depth: 4
                    )
                }
        }
        .buttonStyle(.plain)
        .disabled(busy.contains(id))
        .opacity(busy.contains(id) ? 0.5 : 1)
    }

    private func answerKey(_ title: String, _ friend: PlayerProfile.Friend, primary: Bool = false, action: @escaping () async -> Void) -> some View {
        Button {
            act(on: friend.id, action)
        } label: {
            Text(title)
                .font(.gameLabel(14))
                .textCase(.uppercase)
                .foregroundStyle(primary ? theme.game.onAccent : theme.game.onKey)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(
            fill: primary ? theme.game.accent : theme.game.key, edge: primary ? theme.game.accentEdge : theme.game.keyEdge, radius: 12, depth: 4
        ))
        .disabled(busy.contains(friend.id))
        .opacity(busy.contains(friend.id) ? 0.5 : 1)
        .accessibilityLabel("\(title) \(friend.name)")
    }

    private func status(_ text: String) -> some View {
        Text(text)
            .font(.gameLabel(12))
            .tracking(0.3)
            .textCase(.uppercase)
            .foregroundStyle(theme.mutedText)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(theme.mutedText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var divider: some View {
        Rectangle().fill(theme.divider).frame(height: 1)
    }
}

/// What went wrong with the last call, if anything did.
private struct FriendsProblem: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme

    var body: some View {
        if let problem = profile.problem {
            HStack(spacing: 8) {
                Text(problem)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Try again") {
                    Haptics.ui()
                    Task {
                        await profile.load()
                        await profile.loadFriends()
                    }
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(theme.controlLabel)
            }
            .padding(.horizontal, 4)
        }
    }
}

private struct FriendsLabel: View {
    @Environment(\.appTheme) private var theme
    let text: String
    /// With an icon and its section's color on the Friends page.
    var icon: String?
    var color: Color?

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
        }
        .foregroundStyle(color ?? theme.mutedText)
    }
}

/// A Friends page section: outlined in its color, with a hint of it behind.
private struct SectionCard: View {
    let color: Color

    var body: some View {
        GameCard(outline: color.opacity(0.55))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(color.opacity(0.06))
                    .allowsHitTesting(false)
            }
    }
}

private struct FriendsButton: View {
    @Environment(\.appTheme) private var theme
    let title: String
    let icon: String
    let primary: Bool
    var badge = 0
    let action: () -> Void

    /// Home's orange Friends key.
    private var isFriends: Bool { icon == HomeKey.friends.icon }

    var body: some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 8) {
                if icon.hasPrefix("home-") {
                    MenuIcon(icon, size: 28)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .bold))
                }
                Text(title)
                    .font(.gameLabel(14))
                    .tracking(0.3)
                    .textCase(.uppercase)
                if badge > 0 {
                    Text("\(badge)")
                        .font(.gameLabel(12))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.red))
                        .accessibilityLabel("\(badge) friend request\(badge == 1 ? "" : "s")")
                }
            }
            .foregroundStyle(primary ? theme.primaryButtonText : theme.game.onKey)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(
            fill: isFriends ? HomeKey.friends.fill : primary ? theme.game.accent : theme.game.key,
            edge: isFriends ? HomeKey.friends.edge : primary ? theme.game.accentEdge : theme.game.keyEdge,
            radius: 12,
            depth: 4
        ))
    }
}
