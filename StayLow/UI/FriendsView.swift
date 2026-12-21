import SwiftUI
import UIKit

/// Settings: the player's Stay Low name and ID, and the way to Friends (#71).
struct PlayerProfileCard: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    @State private var confirmingDelete = false
    @State private var deleting = false
    @State private var editing = false

    let onFriends: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                FriendsLabel(text: "Player")
                Spacer()
                if profile.me != nil, !profile.isDeleted {
                    Button {
                        Haptics.ui()
                        editing = true
                    } label: {
                        Label("Edit", systemImage: "pencil")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(theme.game.gem)
                            .frame(minWidth: 44, minHeight: 32, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit player card")
                }
            }
            .padding(.horizontal, 4)

            if profile.isDeleted {
                Text("You deleted your profile. Make a new one to have a player ID and friends.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                FriendsButton(title: "Make a Profile", icon: "person.crop.circle.badge.plus", primary: true) {
                    Task { await profile.createAgain() }
                }
            } else {
                PlayerIDPanel()

                FriendsButton(title: "Friends", icon: "person.2.fill", primary: true, badge: profile.received.count, action: onFriends)

                SettingsToggleRow(title: "Find me by name", isOn: Binding(
                    get: { profile.me?.findable ?? true },
                    set: { on in Task { await profile.setFindable(on) } }
                ))
                .disabled(profile.me == nil)

                Button("Delete Profile") {
                    Haptics.ui()
                    confirmingDelete = true
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.mutedText)
                .padding(.horizontal, 4)
                .frame(minHeight: 32)
                .disabled(profile.me == nil || deleting)
            }

            FriendsProblem()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .background { GameCard() }
        .task {
            await profile.load()
            await profile.loadFriends()
        }
        .sheet(isPresented: $editing) {
            EditPlayerView()
                .environment(\.appTheme, theme)
        }
        .alert("Delete your profile?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) {
                deleting = true
                Task {
                    await profile.delete()
                    deleting = false
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes your player ID and all your friends for good. Your scores, levels and gems stay on this phone.")
        }
    }
}

/// The player's name and ID, with Copy and Share.
private struct PlayerIDPanel: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let me = profile.me {
                let id = PlayerProfile.formatted(me.id)
                HStack(spacing: 10) {
                    AvatarView(avatar: me.avatar, name: me.name, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(me.name)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(theme.primaryText)
                            .lineLimit(1)
                        Text("Player ID")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(theme.mutedText)
                        Text(id)
                            .font(.gameLabel(20))
                            .tracking(1.5)
                            .foregroundStyle(theme.controlLabel)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .textSelection(.enabled)
                            .accessibilityLabel("Player ID " + me.id.map(String.init).joined(separator: " "))
                    }
                    Spacer(minLength: 0)
                    Button {
                        Haptics.ui()
                        UIPasteboard.general.string = id
                        copied = true
                    } label: {
                        icon(copied ? "checkmark" : "doc.on.doc")
                    }
                    .accessibilityLabel(copied ? "Copied" : "Copy player ID")
                    ShareLink(item: "Add me on Stay Low! My player ID is \(id). In the game, open Multiplayer, then Friends, tap … and Find Players.") {
                        icon("square.and.arrow.up")
                    }
                    .accessibilityLabel("Share player ID")
                }
                .buttonStyle(.plain)
                if me.nameRefused == true {
                    Text("That name isn't allowed, so other players see “\(me.name)”. Tap Edit in Settings to pick another.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if profile.problem == nil {
                ProgressView()
                    .tint(theme.mutedText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityLabel("Getting your player ID")
            }
        }
        .padding(.horizontal, 4)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(theme.controlLabel)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// Multiplayer: the way to Friends, with the number of requests waiting.
struct FriendsRow: View {
    @ObservedObject private var profile = PlayerProfile.shared
    let onOpen: () -> Void

    var body: some View {
        FriendsButton(title: "Friends", icon: "person.2.fill", primary: false, badge: profile.received.count, action: onOpen)
            .task { await profile.loadFriends() }
    }
}

/// Friends (#71): friends and recent players. The menu at the top right opens the rest:
/// finding players, requests, the player's own ID and blocked players.
struct FriendsView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    let onBack: () -> Void

    private enum Page {
        case friends, find, requests, me, blocked

        var title: String {
            switch self {
            case .friends: return "Friends"
            case .find: return "Find Players"
            case .requests: return "Requests"
            case .me: return "My Player ID"
            case .blocked: return "Blocked"
            }
        }
    }

    @State private var page: Page = .friends
    @State private var query = ""
    @State private var found: [PlayerProfile.Found]?
    @State private var searchProblem: String?
    @State private var searching = false
    /// Being answered, added or removed: their buttons wait.
    @State private var busy: Set<String> = []
    @State private var renaming: PlayerProfile.Friend?
    @State private var nickname = ""
    @State private var removing: PlayerProfile.Friend?
    @State private var reporting: Person?
    /// The report is in: thanks, and an offer to block them too.
    @State private var reported: Person?
    @State private var blocking: Person?
    @FocusState private var searchFocused: Bool

    /// Who a report or block is about, from any of the lists.
    private struct Person: Equatable {
        let id: String
        let name: String
    }

    private static let blockedRed = Color(red: 0.80, green: 0.16, blue: 0.24)

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 18) {
            GameTitle(text: page.title)
                .padding(.horizontal, 52)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topTrailing) {
                    if page == .friends, !profile.isDeleted { pageMenu }
                }
                .overlay(alignment: .topLeading) {
                    // At the top: the keyboard covers the bottom while searching.
                    if page != .friends { pageBack }
                }

            ScrollView {
                VStack(spacing: 16) {
                    if profile.isDeleted {
                        FriendsButton(title: "Make a Profile", icon: "person.crop.circle.badge.plus", primary: true) {
                            Task { await profile.createAgain() }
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

            if page == .friends {
                MenuButton(title: "Back") {
                    Haptics.ui()
                    onBack()
                }
            }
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
        }
        .task(id: trimmed) { await search() }
        .alert("Nickname", isPresented: isShowing($renaming), presenting: renaming) { friend in
            TextField(friend.name, text: $nickname)
            Button("Save") {
                act(on: friend.id) { await profile.edit(friend.id, nickname: nickname) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { friend in
            Text("Only you see it. Leave it empty to show \(friend.name).")
        }
        .alert("Remove friend?", isPresented: isShowing($removing), presenting: removing) { friend in
            Button("Remove", role: .destructive) {
                act(on: friend.id) { await profile.remove(friend.id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { friend in
            Text("You and \(friend.shownName) won't be friends any more.")
        }
        .alert("Report player", isPresented: isShowing($reporting), presenting: reporting) { person in
            ForEach(PlayerProfile.ReportReason.allCases) { reason in
                Button(reason.title) {
                    act(on: person.id) {
                        if await profile.report(person.id, for: reason) { reported = person }
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { person in
            Text("What's wrong with \(person.name)? They won't know you reported them.")
        }
        .alert("Report sent", isPresented: isShowing($reported), presenting: reported) { person in
            Button("Block Too", role: .destructive) {
                act(on: person.id) { await profile.block(person.id) }
            }
            Button("Done", role: .cancel) {}
        } message: { person in
            Text("Thanks, we'll look into it. You can also block \(person.name).")
        }
        .alert("Block player?", isPresented: isShowing($blocking), presenting: blocking) { person in
            Button("Block", role: .destructive) {
                act(on: person.id) { await profile.block(person.id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { person in
            Text("\(person.name) won't be able to find you or send you friend requests. If you're friends, that ends too.")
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
        case .me:
            PlayerIDPanel()
                .padding(12)
                .background { SectionCard(color: theme.game.gem) }
            emptyNote("Friends can find you with this ID.")
        case .blocked:
            blockedList
            if profile.friendsLoaded, profile.blocked.isEmpty {
                emptyNote("You haven't blocked anyone. To block a player, tap … next to their name.")
            }
        }
    }

    private var pageBack: some View {
        Button {
            Haptics.ui()
            searchFocused = false
            page = .friends
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(theme.controlLabel)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 12, depth: 4))
        .accessibilityLabel("Back to Friends")
    }

    /// "…" at the top right, with a red count while requests wait.
    private var pageMenu: some View {
        let waiting = profile.received.count
        return Menu {
            Button("Find Players", systemImage: "magnifyingglass") { open(.find) }
            Button(waiting > 0 ? "Friend Requests (\(waiting))" : "Friend Requests", systemImage: "envelope") { open(.requests) }
            Button("My Player ID", systemImage: "person.text.rectangle") { open(.me) }
            Button("Blocked Players", systemImage: "hand.raised") { open(.blocked) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(theme.controlLabel)
                .frame(width: 44, height: 44)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.game.keyEdge)
                        .offset(y: 4)
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.game.key)
                }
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

    private func isShowing<Item>(_ item: Binding<Item?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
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
        guard trimmed.count >= 2, !profile.isDeleted else {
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
            list("Friend requests", icon: "envelope.fill", color: theme.game.flame, profile.received) { friend in
                pill("Accept", primary: true, id: friend.id) { await profile.add(friend.id) }
                moreMenu(Person(id: friend.id, name: friend.name)) {
                    Button("Decline", systemImage: "xmark") {
                        act(on: friend.id) { await profile.remove(friend.id) }
                    }
                    Divider()
                }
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
                moreMenu(Person(id: friend.id, name: friend.shownName)) { friendActions(friend) }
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
        if !profile.recent.isEmpty {
            card("Recently played", icon: "clock.fill", color: theme.game.gold, profile.recent) { player in
                row(name: player.name, avatar: player.avatar, detail: player.date.formatted(.relative(presentation: .named, unitsStyle: .narrow)), id: player.id) {
                    relationButton(player.id, player.relation)
                    moreMenu(Person(id: player.id, name: player.name)) {}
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
    private func moreMenu(_ person: Person, @ViewBuilder first: () -> some View) -> some View {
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
        .disabled(busy.contains(person.id))
        .accessibilityLabel("More for \(person.name)")
    }

    private func list(_ title: String, icon: String, color: Color, _ people: [PlayerProfile.Friend], @ViewBuilder trailing: @escaping (PlayerProfile.Friend) -> some View) -> some View {
        card(title, icon: icon, color: color, people) { friend in
            row(name: friend.shownName, avatar: friend.avatar, detail: friend.nickname == nil ? friend.gender?.title : friend.name, id: friend.id) { trailing(friend) }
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

    private func row(name: String, avatar: String?, detail: String? = nil, id: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 8) {
            AvatarView(avatar: avatar, name: name, size: 36)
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
            Spacer(minLength: 4)
            trailing()
        }
        .frame(minHeight: 48)
    }

    private func pill(_ title: String, primary: Bool, id: String, action: @escaping () async -> Void) -> some View {
        Button {
            act(on: id, action)
        } label: {
            Text(title)
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(primary ? theme.game.onAccent : theme.controlLabel)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(primary ? theme.game.accent : theme.secondaryStrongFill))
        }
        .buttonStyle(.plain)
        .disabled(busy.contains(id))
        .opacity(busy.contains(id) ? 0.5 : 1)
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

    var body: some View {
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
}
