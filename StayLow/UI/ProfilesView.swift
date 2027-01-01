import SwiftUI

/// Everyone who plays on this phone, a card each, and one more to add someone while there is room.
struct ProfilesView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var match = NearbyMatch.shared

    /// As they were when the page opened.
    private let list: PhoneProfiles
    /// The card in the middle: a player's id, or `newCard`.
    @State private var shown: String?
    @State private var adding = false
    /// Who plays next, once they have left the team.
    @State private var leavingFor: PhoneProfile?

    private static let newCard = "new"

    init() {
        list = PhonePlayers.shared.list
        _shown = State(initialValue: list.playing)
    }

    private var cards: [String] { list.all.map(\.id) + (list.hasRoom ? [Self.newCard] : []) }
    private var player: PhoneProfile? { list.all.first { $0.id == shown } }

    var body: some View {
        VStack(spacing: 16) {
            PageHeader(title: "Profiles", tint: .blue) { dismiss() }
                .padding(.horizontal, 16)
                .padding(.top, 16)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 14) {
                    ForEach(cards, id: \.self) { id in
                        card(id)
                            .containerRelativeFrame(.horizontal)
                            .id(id)
                    }
                }
                .scrollTargetLayout()
            }
            .safeAreaPadding(.horizontal, 48)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $shown, anchor: .center)
            .scrollIndicators(.hidden)
            .frame(maxHeight: .infinity)

            HStack(spacing: 4) {
                ForEach(cards, id: \.self) { dot($0) }
            }

            // As high on every card, so nothing jumps.
            ZStack {
                if let player, player.id == list.playing {
                    Text("Playing now")
                        .font(.gameLabel(16))
                        .foregroundStyle(theme.mutedText)
                } else if let player {
                    MenuButton(title: "Play as \(player.name)", style: .primary) {
                        Haptics.ui()
                        play(player)
                    }
                }
            }
            .frame(maxWidth: 420, minHeight: 60)
            .padding(.horizontal, 28)
            .padding(.bottom, 16)
        }
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        .sheet(isPresented: $adding) {
            NewProfileView().environment(\.appTheme, theme)
        }
        .gamePrompt($leavingFor) { player in
            GamePrompt(
                art: .symbol("rectangle.portrait.and.arrow.right", Color(hex: 0xF04B50)), title: "Leave this game?",
                message: "\(player.name) plays from here on.",
                choices: [.init("Stay"), .init("Leave", role: .danger) { PhonePlayers.shared.play(player.id) }]
            )
        }
    }

    /// Their game would go on without them.
    private func play(_ player: PhoneProfile) {
        if match.isInMatch || match.isInOnlineTeam || match.phase == .hostLobby || match.phase == .guestLobby {
            leavingFor = player
        } else {
            PhonePlayers.shared.play(player.id)
        }
    }

    private func dot(_ id: String) -> some View {
        let isShown = id == shown
        return Button {
            withAnimation(.easeInOut(duration: 0.25)) { shown = id }
        } label: {
            Capsule()
                .fill(isShown ? theme.game.accent : theme.mutedText.opacity(0.6))
                .frame(width: isShown ? 28 : 10, height: 10)
                .padding(.horizontal, 5)
                .frame(minHeight: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Show " + (list.all.first { $0.id == id }?.name ?? "Add a profile"))
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    @ViewBuilder
    private func card(_ id: String) -> some View {
        if let player = list.all.first(where: { $0.id == id }) {
            PlayerCard(player: player)
        } else {
            Button {
                Haptics.ui()
                adding = true
            } label: {
                VStack(spacing: 20) {
                    Image(systemName: "plus")
                        .font(.system(size: 60, weight: .bold))
                        .foregroundStyle(theme.primaryButtonText)
                        .frame(width: 128, height: 128)
                        .background {
                            ZStack {
                                Circle().fill(theme.game.accentEdge).offset(y: 6)
                                Circle().fill(theme.game.accent)
                            }
                        }
                    Text("Add a profile")
                        .font(.gameLabel(18))
                        .foregroundStyle(theme.controlLabel)
                }
                .frame(maxWidth: .infinity, minHeight: 400)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
                    shape.fill(theme.controlLabel.opacity(0.06))
                        .overlay { shape.strokeBorder(theme.mutedText, style: StrokeStyle(lineWidth: 3, dash: [12, 10])) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add a profile")
        }
    }
}

private struct PlayerCard: View {
    @Environment(\.appTheme) private var theme
    let player: PhoneProfile
    @State private var photo: UIImage?

    var body: some View {
        VStack(spacing: 10) {
            AvatarView(avatar: player.avatar, name: player.name, size: 150, photo: photo)
                .onAppear { photo = OwnPhoto.read(from: PlayerPlace.defaults(of: player.id))?.image }
            Text(player.name)
                .font(.gameDisplay(24))
                .foregroundStyle(theme.controlLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Label(player.linked ? "Account linked" : "Only on this phone", systemImage: player.linked ? "checkmark" : "iphone")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.mutedText)
            HStack(alignment: .top, spacing: 4) {
                fact("Level", player.level, icon: nil)
                fact("Rings", player.rings, icon: "home-ring")
                fact("Gems", player.gems, icon: "home-gem")
            }
            .padding(.top, 8)
            // Saved before the career was a number: shown again once they play.
            if player.rank.hasPrefix("Career") {
                Text("\(player.season) · \(player.rank)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background { Capsule().fill(theme.controlLabel.opacity(0.1)) }
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background { GameCard(radius: 26) }
        .accessibilityElement(children: .combine)
    }

    private func fact(_ name: String, _ value: Int, icon: String?) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                if let icon { MenuIcon(icon, size: 18) }
                Text(value.formatted())
                    .font(.gameLabel(17))
                    .monospacedDigit()
                    .foregroundStyle(theme.controlLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(height: 22)
            Text(name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.mutedText)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - A new one

/// Name and picture, filled in already. Then, if someone else here has no account, one of the two gets one.
@MainActor
struct NewProfileView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isNaming: Bool

    @State private var name = PlayerName.random()
    @State private var avatar = PlayerAvatar.groups.first?.avatars.randomElement()?.id
    @State private var photo: OwnPhoto?
    @State private var busy = false
    @State private var problem: String?
    /// Who has no account, once Create found someone.
    @State private var unlinked: PhoneProfile?
    /// Linking the new one instead: the relay knows them from here on.
    @State private var draft: ProfileDraft?

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: unlinked == nil ? "New Profile" : "Link One", tint: .orange)
                .padding(.top, 24)

            ScrollView {
                VStack(spacing: 16) {
                    if let unlinked { linkOne(unlinked) } else { form }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)

            if let problem {
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                MenuButton(title: unlinked == nil ? "Cancel" : "Back", isEnabled: !busy) {
                    Haptics.ui()
                    back()
                }
                if unlinked == nil {
                    MenuButton(title: busy ? "Creating…" : "Create", style: .primary, isEnabled: !busy && !trimmed.isEmpty) {
                        Haptics.ui()
                        isNaming = false
                        create()
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        // A profile made for linking has to be taken back first.
        .interactiveDismissDisabled(busy || draft != nil)
    }

    @ViewBuilder private var form: some View {
        AvatarKey(avatar: $avatar, photo: $photo, name: trimmed)
            .disabled(busy)
        FormCard(title: "Name", note: "Starts from level 1. Nothing is shared with the other profiles on this phone.") {
            TextField("", text: $name, prompt: Text("Your name").foregroundStyle(FieldWell.hint))
                .font(.system(size: 17, weight: .semibold))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isNaming)
                .fieldWell()
                .accessibilityLabel("Name")
                .onChange(of: name) { _, new in
                    if new.count > PlayerName.maxLength { name = String(new.prefix(PlayerName.maxLength)) }
                }
        }
        // Game Center is the first player's.
        GetBackCard(providers: [.apple, .google], isBusy: busy) { proof in
            work { try await PhonePlayers.shared.addBack(proof) }
        }
        Text("By making a profile you agree to the [Terms of Use](\(WebLinks.terms.absoluteString)): no offensive names, abuse or cheating. See also the [Privacy Policy](\(WebLinks.privacy.absoluteString)).")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(theme.mutedText)
            .tint(theme.game.gem)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Only one goes without an account

    @ViewBuilder
    private func linkOne(_ other: PhoneProfile) -> some View {
        if let draft {
            intro(draft.me.name, draft.me.avatar, photo?.image, "\(other.name) has no account, so \(draft.me.name) needs one.")
            LinkedAccounts(links: draft.links) { start(linked: true) }
                .disabled(busy)
        } else if other.id == PhonePlayers.shared.playing, other.playerID != nil {
            intro(other.name, other.avatar, PlayerProfile.shared.photo, "Only one profile on a phone can go without an account. Link \(other.name), and \(trimmed) can start right away.")
            LinkedAccounts(links: .shared) { start(linked: false) }
                .disabled(busy)
            MenuButton(title: busy ? "Wait…" : "Link \(trimmed) instead", isEnabled: !busy, action: linkNewOne)
        } else {
            // Only the one playing can be linked from here.
            intro(trimmed, avatar, photo?.image, "Only one profile on a phone can go without an account, and that is \(other.name). Link \(trimmed) to start.")
            MenuButton(title: busy ? "Wait…" : "Link \(trimmed)", style: .primary, isEnabled: !busy, action: linkNewOne)
        }
    }

    private func intro(_ name: String, _ avatar: String?, _ photo: UIImage?, _ text: String) -> some View {
        VStack(spacing: 14) {
            AvatarView(avatar: avatar, name: name, size: 88, photo: photo)
            Text(text)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(theme.controlLabel)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background { GameCard() }
    }

    // MARK: Steps

    private func create() {
        work {
            if let other = try await PhonePlayers.shared.findUnlinked() {
                unlinked = other
            } else {
                try await add(linked: false)
            }
        }
    }

    private func linkNewOne() {
        Haptics.ui()
        work { draft = try await ProfileDraft.make(name: trimmed, avatar: avatar) }
    }

    /// Whoever needed an account has one.
    private func start(linked: Bool) {
        work { try await add(linked: linked) }
    }

    private func add(linked: Bool) async throws {
        let new: ProfileDraft
        if let draft { new = draft } else { new = try await ProfileDraft.make(name: trimmed, avatar: avatar) }
        // Else it may have one from the Google account just linked.
        if let photo { new.setPhoto(photo) }
        guard !PhonePlayers.shared.add(new, linked: linked) else { return }
        await new.drop()
        draft = nil
        problem = PhonePlayers.noRoom
    }

    private func back() {
        problem = nil
        if let draft {
            work {
                await draft.drop()
                self.draft = nil
            }
        } else if unlinked != nil {
            unlinked = nil
        } else {
            dismiss()
        }
    }

    private func work(_ what: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        problem = nil
        Task {
            defer { busy = false }
            do {
                try await what()
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

/// The accounts to link, until there is one.
private struct LinkedAccounts: View {
    @ObservedObject var links: AccountLinks
    let onLinked: () -> Void

    var body: some View {
        AccountRows(links: links)
            .onChange(of: links.links.isEmpty) { _, none in
                if !none { onLinked() }
            }
    }
}
