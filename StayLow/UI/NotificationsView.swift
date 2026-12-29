import SwiftUI

/// Home's bell: what waits for an answer, with its buttons, then what happened earlier (`Notices`).
/// The prompts in the middle of the screen ask as before; this is where to find the same things again.
struct NotificationsView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @ObservedObject private var notices = Notices.shared
    @Environment(\.appTheme) private var theme

    /// Game invites that can be joined now, and asks there is a place for.
    let invites: [PlayerProfile.GameInvite]
    let asks: [PlayerProfile.JoinAsk]
    let onJoin: (PlayerProfile.GameInvite) -> Void
    let onLetIn: (PlayerProfile.JoinAsk) -> Void
    /// The team page, with this friend invited.
    let onInvite: (PlayerProfile.Friend) -> Void
    let onLadder: () -> Void
    /// The Friends pages: report and block are there.
    let onRequests: () -> Void
    let onFindFriends: () -> Void
    let onBack: () -> Void

    /// Being answered: their buttons wait.
    @State private var busy: Set<String> = []
    /// Unread when the list opened. They keep their dot, though all are read now.
    @State private var fresh: Set<String> = []

    private static let inviteColor = HomeKey.arcade.fill
    private static let askColor = HomeKey.friends.fill
    private static let requestColor = HomeKey.practice.fill

    private var requests: [PlayerProfile.Friend] { profile.needsProfile ? [] : profile.received }
    private var waiting: Int { invites.count + asks.count + requests.count }

    var body: some View {
        VStack(spacing: 18) {
            PageHeader(title: "Notifications", tint: .gold, onBack: onBack)

            ScrollView {
                VStack(spacing: 16) {
                    if waiting > 0 { waitingCard }
                    if !notices.list.isEmpty { earlierCard }
                    if waiting == 0, notices.list.isEmpty { empty }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 16)
        .animation(.easeInOut(duration: 0.2), value: invites)
        .animation(.easeInOut(duration: 0.2), value: asks)
        .animation(.easeInOut(duration: 0.2), value: profile.people)
        .animation(.easeInOut(duration: 0.2), value: notices.list)
        .task(id: profile.me?.id) {
            guard !profile.needsProfile else { return }
            await profile.loadFriends()
        }
        .onAppear { read() }
        // What comes while the list is open is seen too.
        .onChange(of: notices.unread) { read() }
    }

    private func read() {
        fresh.formUnion(notices.list.filter { !$0.isRead }.map(\.id))
        notices.markRead()
    }

    // MARK: - Waiting for you

    private var waitingCard: some View {
        card("Waiting for you · \(waiting)", icon: "bell.badge.fill", color: theme.game.flame) {
            ForEach(invites) { invite in
                ask(
                    id: "game \(invite.id)", name: invite.name, avatar: invite.avatar, symbol: "gamecontroller.fill", color: Self.inviteColor,
                    text: "\(invite.name) invites you to play", detail: invite.friend == false ? "From your recent games" : "Online game",
                    no: "Decline", yes: "Join"
                ) { yes in
                    if yes { onJoin(invite) } else { profile.answered(invite, declined: true) }
                }
            }
            ForEach(asks) { ask in
                self.ask(
                    id: "join \(ask.id)", name: ask.name, avatar: ask.avatar, symbol: "person.fill.badge.plus", color: Self.askColor,
                    text: "\(ask.name) wants to join your team", detail: ask.friend ? nil : "From your recent games",
                    no: "Not Now", yes: "Let In"
                ) { yes in
                    if yes { onLetIn(ask) } else { _ = await profile.answer(ask, yes: false) }
                }
            }
            ForEach(requests) { request in
                ask(
                    id: "friend \(request.id)", name: request.name, avatar: request.avatar, symbol: "person.2.fill", color: Self.requestColor,
                    text: "\(request.name) wants to be friends", detail: PlayerProfile.formatted(request.id),
                    no: "Reject", yes: "Accept", more: onRequests
                ) { yes in
                    if yes { await profile.add(request.id) } else { await profile.remove(request.id) }
                }
            }
        }
    }

    /// Someone's question, with its two answers underneath.
    private func ask(
        id: String, name: String, avatar: String?, symbol: String, color: Color, text: String, detail: String?,
        no: String, yes: String, more: (() -> Void)? = nil, answer: @escaping (Bool) async -> Void
    ) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                face(avatar: avatar, name: name, symbol: symbol, color: color)
                words(text, detail)
                Spacer(minLength: 4)
                if let more {
                    Menu {
                        Button("See in Friends", systemImage: "person.2") {
                            Haptics.ui()
                            more()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(theme.controlLabel)
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("More for \(name)")
                }
            }
            HStack(spacing: 10) {
                answerKey(no, about: name, id: id) { await answer(false) }
                answerKey(yes, about: name, id: id, primary: true) { await answer(true) }
            }
        }
        .padding(.bottom, 4)
    }

    private func answerKey(_ title: String, about name: String, id: String, primary: Bool = false, action: @escaping () async -> Void) -> some View {
        Button {
            act(on: id, action)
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
        .disabled(busy.contains(id))
        .opacity(busy.contains(id) ? 0.5 : 1)
        .accessibilityLabel("\(title) \(name)")
    }

    private func act(on id: String, _ work: @escaping () async -> Void) {
        guard busy.insert(id).inserted else { return }
        Haptics.ui()
        Task {
            await work()
            busy.remove(id)
        }
    }

    // MARK: - Earlier

    private var earlierCard: some View {
        // The ages move on while the list is open.
        TimelineView(.periodic(from: .now, by: 60)) { time in
            card("Earlier", icon: "clock.fill", color: theme.game.softText) {
                ForEach(notices.list) { notice in
                    if notice.id != notices.list.first?.id { divider }
                    row(notice, now: time.date)
                }
            }
        }
    }

    private func row(_ notice: Notice, now: Date) -> some View {
        HStack(spacing: 10) {
            face(avatar: notice.avatar, name: notice.name, symbol: Self.symbol(notice.kind), color: Self.color(notice.kind), showsPlayer: notice.player != nil)
                .overlay(alignment: .topLeading) {
                    if fresh.contains(notice.id) {
                        Circle()
                            .fill(Color(red: 0.84, green: 0.12, blue: 0.17))
                            .frame(width: 10, height: 10)
                            .overlay { Circle().stroke(.white, lineWidth: 1.5) }
                            .offset(x: -2, y: -2)
                            .accessibilityLabel("New")
                    }
                }
            words(notice.text, [Notices.age(notice.at, now: now), notice.detail].compactMap { $0 }.joined(separator: " · "))
            Spacer(minLength: 4)
            action(for: notice)
        }
        .frame(minHeight: 48)
    }

    @ViewBuilder
    private func action(for notice: Notice) -> some View {
        switch notice.kind {
        case .friends, .missedInvite:
            // Only friends can be invited.
            if let friend = profile.friends.first(where: { $0.id == notice.player }) {
                pill(notice.kind == .friends ? "Invite" : "Invite Back", about: friend.shownName, fill: HomeKey.friends.fill, edge: HomeKey.friends.edge, text: HomeColors.ink) {
                    onInvite(friend)
                }
            }
        case .seasonEnded, .rankUp:
            pill("View", about: notice.text, fill: theme.game.key, edge: theme.game.keyEdge, text: theme.game.onKey, action: onLadder)
        }
    }

    private func pill(_ title: String, about: String, fill: Color, edge: Color, text: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Text(title)
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(text)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .padding(.top, 9)
                .padding(.bottom, 13)
                .background { MenuBox(fill: fill, edge: edge, radius: 13, depth: 4) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(about)")
    }

    private static func symbol(_ kind: Notice.Kind) -> String {
        switch kind {
        case .friends: return "person.2.fill"
        case .missedInvite: return "clock.badge.xmark.fill"
        case .seasonEnded: return "medal.fill"
        case .rankUp: return "shield.fill"
        }
    }

    private static func color(_ kind: Notice.Kind) -> Color {
        switch kind {
        case .friends: return HomeKey.map.fill
        case .missedInvite: return Color(hex: 0x8E9AB5)
        case .seasonEnded: return HomeKey.howToPlay.fill
        case .rankUp: return HomeKey.leaderboard.fill
        }
    }

    // MARK: - Pieces

    /// The player's picture with what it's about in the corner, or only that.
    private func face(avatar: String?, name: String, symbol: String, color: Color, showsPlayer: Bool = true) -> some View {
        Group {
            if showsPlayer {
                AvatarView(avatar: avatar, name: name, size: 40)
                    .overlay(alignment: .bottomTrailing) {
                        badge(symbol, color: color, size: 20)
                            .overlay { Circle().stroke(.white, lineWidth: 1.5) }
                            .offset(x: 4, y: 3)
                    }
            } else {
                badge(symbol, color: color, size: 40)
            }
        }
        .accessibilityHidden(true)
    }

    private func badge(_ symbol: String, color: Color, size: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background { Circle().fill(color) }
    }

    private func words(_ text: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .fixedSize(horizontal: false, vertical: true)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func card(_ title: String, icon: String, color: Color, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.gameLabel(13))
                    .tracking(0.3)
                    .textCase(.uppercase)
            }
            .foregroundStyle(color)
            rows()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background {
            GameCard(outline: color.opacity(0.55))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(color.opacity(0.06))
                        .allowsHitTesting(false)
                }
        }
    }

    private var empty: some View {
        VStack(spacing: 16) {
            Image(systemName: "bell.slash.fill")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(theme.mutedText)
                .padding(.top, 24)
                .accessibilityHidden(true)
            Text("Nothing new")
                .font(.gameLabel(17))
                .foregroundStyle(theme.controlLabel)
            Text("Game invites, friend requests and your medals show up here.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
            if !profile.needsProfile {
                Button {
                    Haptics.ui()
                    onFindFriends()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15, weight: .bold))
                        Text("Find Friends")
                            .font(.gameLabel(14))
                            .tracking(0.3)
                            .textCase(.uppercase)
                    }
                    .foregroundStyle(theme.primaryButtonText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(GameKeyStyle(fill: theme.game.accent, edge: theme.game.accentEdge, radius: 12, depth: 4))
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(theme.divider).frame(height: 1)
    }
}
