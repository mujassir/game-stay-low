import SwiftUI

extension View {
    /// Another player's profile, while `person` is set.
    func playerSheet(_ person: Binding<SafetyPerson?>, onPlay: @escaping (PlayerProfile.Friend) -> Void) -> some View {
        modifier(PlayerSheet(person: person, onPlay: onPlay))
    }
}

private struct PlayerSheet: ViewModifier {
    @Binding var person: SafetyPerson?
    let onPlay: (PlayerProfile.Friend) -> Void
    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { person != nil }, set: { if !$0 { person = nil } })) {
            if let person {
                PlayerView(person: person, onPlay: onPlay).environment(\.appTheme, theme)
            }
        }
    }
}

/// A player's picture and name in a list: a tap shows their profile.
struct ProfileTap<Label: View>: View {
    let isOnline: Bool
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            label
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isOnline ? "Online" : "")
        .accessibilityHint("Shows their profile")
    }
}

/// Another player's profile: what the relay tells of them, and all that can be done with them.
struct PlayerView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let person: SafetyPerson
    let onPlay: (PlayerProfile.Friend) -> Void

    /// As the list had them, for when they leave it while this is open.
    @State private var avatar: String?
    @State private var busy = false
    @State private var renaming: PlayerProfile.Friend?
    @State private var nickname = ""
    @State private var removing: PlayerProfile.Friend?
    @State private var adding: SafetyPerson?
    @State private var reporting: SafetyPerson?
    @State private var blocking: SafetyPerson?

    init(person: SafetyPerson, onPlay: @escaping (PlayerProfile.Friend) -> Void) {
        self.person = person
        self.onPlay = onPlay
        let profile = PlayerProfile.shared
        _avatar = State(initialValue: profile.people.first { $0.id == person.id }?.avatar ?? profile.recent.first { $0.id == person.id }?.avatar)
    }

    private var friend: PlayerProfile.Friend? { profile.friends.first { $0.id == person.id } }
    /// Of others than friends, only this list says who's online.
    private var recent: PlayerProfile.Recent? { profile.recent.first { $0.id == person.id } }
    private var name: String { friend?.shownName ?? recent?.name ?? person.name }
    private var isOnline: Bool? { friend == nil ? recent?.online : friend?.online }
    private var status: String? { PlayerProfile.status(online: isOnline, team: friend == nil ? recent?.team : friend?.team) }
    /// In a team already, the + in the list asks them in.
    private var canPlay: Bool {
        let match = NearbyMatch.shared
        return !match.isInMatch && !match.isInOnlineTeam && match.phase != .hostLobby && match.phase != .guestLobby
    }

    private var shown: SafetyPerson { SafetyPerson(id: person.id, name: name) }

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Player", tint: .orange) { dismiss() }
                .padding(.top, 16)

            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 6) {
                        AvatarView(avatar: friend?.avatar ?? recent?.avatar ?? avatar, name: name, size: 104, isOnline: isOnline == true)
                            .padding(.bottom, 4)
                        Text(name)
                            .font(.gameDisplay(24))
                            .foregroundStyle(theme.primaryText)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        if let status {
                            Text(status)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(theme.mutedText)
                        }
                    }
                    facts
                    keys
                    safety
                }
                .padding(.vertical, 2)
                .padding(.bottom, 16)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        .animation(.easeInOut(duration: 0.2), value: profile.people)
        .gamePrompt($renaming) { friend in
            GamePrompt(
                art: .symbol("pencil", HomeKey.friends.fill), title: "Nickname",
                message: "Only you see it. Leave it empty to show \(friend.name).",
                field: .init(text: $nickname, placeholder: friend.name),
                choices: [
                    .init("Cancel"),
                    .init("Save", role: .main) { act { await profile.edit(friend.id, nickname: nickname) } }
                ]
            )
        }
        .gamePrompt($removing) { friend in
            GamePrompt(
                art: .symbol("person.fill.xmark", Color(hex: 0xF04B50)), title: "Remove friend?",
                message: "You and \(friend.shownName) won't be friends any more.",
                choices: [
                    .init("Cancel"),
                    .init("Remove", role: .danger) { act { await profile.remove(friend.id) } }
                ]
            )
        }
        .playerSafetyAlerts(
            adding: $adding,
            reporting: $reporting,
            blocking: $blocking,
            blockNote: NearbyMatch.shared.isMember(person.id)
                ? (NearbyMatch.shared.isHost ? "They'll be taken off your team." : "You'll leave this team.") : "",
            report: { person, reason in await profile.report(person.id, for: reason) },
            block: { person in
                guard await profile.block(person.id) else { return false }
                NearbyMatch.shared.partWays(with: person.id)
                dismiss()
                return true
            }
        )
    }

    private var facts: some View {
        VStack(spacing: 10) {
            if let friend, friend.nickname != nil {
                fact("Name") { Text(friend.name) }
                divider
            }
            fact("Player ID") {
                Text(PlayerProfile.formatted(person.id))
                    .monospacedDigit()
                    .textSelection(.enabled)
                    .accessibilityLabel(person.id.map(String.init).joined(separator: " "))
            }
            if let recent {
                divider
                fact("Last played together") {
                    Text(recent.date.formatted(.relative(presentation: .named, unitsStyle: .narrow)))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background { GameCard() }
    }

    private func fact(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.mutedText)
            Spacer(minLength: 0)
            value()
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .lineLimit(1)
        }
    }

    private var divider: some View {
        Rectangle().fill(theme.divider).frame(height: 1)
    }

    @ViewBuilder
    private var keys: some View {
        if let friend {
            if canPlay {
                MenuButton(title: "Play Together", style: .primary) {
                    Haptics.ui()
                    dismiss()
                    onPlay(friend)
                }
            }
            HStack(spacing: 12) {
                smallKey("Nickname", icon: "pencil") {
                    nickname = friend.nickname ?? ""
                    renaming = friend
                }
                smallKey(friend.pinned ? "Unpin" : "Pin to Top", icon: friend.pinned ? "pin.slash" : "pin") {
                    act { await profile.edit(friend.id, pinned: !friend.pinned) }
                }
            }
        } else {
            switch profile.relation(with: person.id) {
            case .sent:
                Text("You asked to be friends.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                MenuButton(title: "Cancel Request", isEnabled: !busy) {
                    Haptics.ui()
                    act { await profile.remove(person.id) }
                }
            case .received:
                MenuButton(title: "Accept Friend Request", style: .primary) {
                    Haptics.ui()
                    adding = shown
                }
            default:
                MenuButton(title: "Add Friend", style: .primary) {
                    Haptics.ui()
                    adding = shown
                }
            }
        }
    }

    private var safety: some View {
        HStack(spacing: 0) {
            if let friend { link("Remove") { removing = friend } }
            link("Report") { reporting = shown }
            link("Block", color: Color(hex: 0xF04B50)) { blocking = shown }
        }
    }

    private func link(_ title: String, color: Color? = nil, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(color ?? theme.mutedText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    private func smallKey(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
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
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(theme.game.onKey)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 12, depth: 4))
        .disabled(busy)
        .opacity(busy ? 0.5 : 1)
    }

    private func act(_ work: @escaping () async -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            await work()
            busy = false
        }
    }
}
