import PhotosUI
import SwiftUI

/// A picture players can pick for themselves (#71). The relay keeps only the `id`.
struct PlayerAvatar: Identifiable {
    enum Art {
        /// An SF Symbol, white on a colour.
        case symbol(String, Color)
        /// A square picture in the asset catalog, named like the id.
        case picture
    }

    struct Group: Identifiable {
        let title: String
        let avatars: [PlayerAvatar]
        var id: String { title }
    }

    /// Kept by the relay, which takes only a to z, 20 at most. Never change or reuse one.
    let id: String
    /// For VoiceOver.
    let name: String
    let art: Art

    /// As the picker shows them, top to bottom.
    static let groups = [
        Group(title: "3D", avatars: toys),
        Group(title: "2D", avatars: flat),
        Group(title: "Objects", avatars: objects)
    ]

    static let all = groups.flatMap(\.avatars) + retired
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Nil when there is none, or this version of the app doesn't know it.
    static func known(_ id: String?) -> PlayerAvatar? { id.flatMap { byID[$0] } }

    private static let toys = [
        // Boys
        PlayerAvatar(id: "toyhero", name: "Hero", art: .picture),
        PlayerAvatar(id: "toycapboy", name: "Cap boy", art: .picture),
        PlayerAvatar(id: "toytieboy", name: "Boy with a tie", art: .picture),
        // Girls
        PlayerAvatar(id: "toygamergirl", name: "Gamer girl", art: .picture),
        PlayerAvatar(id: "toycasualgirl", name: "Casual girl", art: .picture),
        PlayerAvatar(id: "toyschoolgirl", name: "School girl", art: .picture),
        PlayerAvatar(id: "toyastronaut", name: "Astronaut girl", art: .picture),
        PlayerAvatar(id: "toyprincess", name: "Princess", art: .picture),
        // Men
        PlayerAvatar(id: "toysuitman", name: "Man in a suit", art: .picture),
        PlayerAvatar(id: "toycoolguy", name: "Cool guy", art: .picture),
        PlayerAvatar(id: "toyghutra", name: "Man in a ghutra", art: .picture),
        PlayerAvatar(id: "toychef", name: "Chef", art: .picture),
        PlayerAvatar(id: "toyfootballer", name: "Footballer", art: .picture),
        PlayerAvatar(id: "toygrandpa", name: "Grandpa", art: .picture),
        // Women
        PlayerAvatar(id: "toysuitwoman", name: "Woman in a suit", art: .picture),
        PlayerAvatar(id: "toyhijab", name: "Woman in hijab", art: .picture),
        PlayerAvatar(id: "toydoctor", name: "Doctor", art: .picture),
        PlayerAvatar(id: "toygrandma", name: "Grandma", art: .picture),
        // Heroes and legends
        PlayerAvatar(id: "toysuperhero", name: "Superhero", art: .picture),
        PlayerAvatar(id: "toyninja", name: "Ninja", art: .picture),
        PlayerAvatar(id: "toyknight", name: "Knight", art: .picture),
        PlayerAvatar(id: "toyviking", name: "Viking", art: .picture),
        PlayerAvatar(id: "toypirate", name: "Pirate", art: .picture),
        PlayerAvatar(id: "toyking", name: "King", art: .picture),
        PlayerAvatar(id: "toywitch", name: "Witch", art: .picture),
        // Robots, aliens and bosses
        PlayerAvatar(id: "toyrobot", name: "Robot", art: .picture),
        PlayerAvatar(id: "toyalien", name: "Alien", art: .picture),
        PlayerAvatar(id: "toyskull", name: "Skull boss", art: .picture),
        PlayerAvatar(id: "toyicequeen", name: "Ice queen boss", art: .picture)
    ]

    /// Out of the picker, still drawn for players who have them (1.5.4; Casual boy later).
    private static let retired = [
        PlayerAvatar(id: "toycasualboy", name: "Casual boy", art: .picture),
        PlayerAvatar(id: "toywarrior", name: "Warrior girl", art: .picture),
        PlayerAvatar(id: "toydemon", name: "Demon boss", art: .picture)
    ]

    private static let flat = [
        PlayerAvatar(id: "flatman", name: "Man", art: .picture),
        PlayerAvatar(id: "flatbeard", name: "Bearded man", art: .picture),
        PlayerAvatar(id: "flatcap", name: "Man in a cap", art: .picture),
        PlayerAvatar(id: "flatglasses", name: "Man in glasses", art: .picture),
        PlayerAvatar(id: "flatwoman", name: "Woman", art: .picture),
        PlayerAvatar(id: "flatcurly", name: "Woman with curly hair", art: .picture),
        PlayerAvatar(id: "flathijab", name: "Woman in hijab", art: .picture),
        PlayerAvatar(id: "flatgrandpa", name: "Grandpa", art: .picture),
        PlayerAvatar(id: "flatboy", name: "Boy", art: .picture),
        PlayerAvatar(id: "flatgirl", name: "Girl", art: .picture),
        PlayerAvatar(id: "flatgamer", name: "Gamer boy", art: .picture),
        PlayerAvatar(id: "flatbow", name: "Girl with a bow", art: .picture),
        PlayerAvatar(id: "flatskater", name: "Skater boy", art: .picture),
        PlayerAvatar(id: "flatredglasses", name: "Girl in glasses", art: .picture),
        PlayerAvatar(id: "flatbaby", name: "Baby", art: .picture),
        PlayerAvatar(id: "flatdino", name: "Dino kid", art: .picture),
        PlayerAvatar(id: "flatninja", name: "Ninja", art: .picture),
        PlayerAvatar(id: "flatpirate", name: "Pirate", art: .picture),
        PlayerAvatar(id: "flatknight", name: "Knight", art: .picture),
        PlayerAvatar(id: "flatwizard", name: "Wizard", art: .picture),
        PlayerAvatar(id: "flatastronaut", name: "Astronaut", art: .picture),
        PlayerAvatar(id: "flatking", name: "King", art: .picture),
        PlayerAvatar(id: "flatqueen", name: "Queen", art: .picture),
        PlayerAvatar(id: "flatrobot", name: "Robot", art: .picture),
        PlayerAvatar(id: "flathorned", name: "Horned boss", art: .picture),
        PlayerAvatar(id: "flatsaw", name: "Saw boss", art: .picture),
        PlayerAvatar(id: "flatice", name: "Ice boss", art: .picture),
        PlayerAvatar(id: "flatlava", name: "Lava boss", art: .picture),
        PlayerAvatar(id: "flatcyclops", name: "One-eyed boss", art: .picture),
        PlayerAvatar(id: "flatalien", name: "Alien boss", art: .picture),
        PlayerAvatar(id: "flatskull", name: "Skull boss", art: .picture),
        PlayerAvatar(id: "flatladyboss", name: "Lady boss", art: .picture)
    ]

    private static let objects = [
        PlayerAvatar(id: "cat", name: "Cat", art: .symbol("cat.fill", Color(red: 0.93, green: 0.45, blue: 0.13))),
        PlayerAvatar(id: "dog", name: "Dog", art: .symbol("dog.fill", Color(red: 0.55, green: 0.36, blue: 0.20))),
        PlayerAvatar(id: "hare", name: "Hare", art: .symbol("hare.fill", Color(red: 0.85, green: 0.27, blue: 0.55))),
        PlayerAvatar(id: "tortoise", name: "Tortoise", art: .symbol("tortoise.fill", Color(red: 0.16, green: 0.56, blue: 0.29))),
        PlayerAvatar(id: "bird", name: "Bird", art: .symbol("bird.fill", Color(red: 0.10, green: 0.51, blue: 0.86))),
        PlayerAvatar(id: "fish", name: "Fish", art: .symbol("fish.fill", Color(red: 0.04, green: 0.55, blue: 0.60))),
        PlayerAvatar(id: "lizard", name: "Lizard", art: .symbol("lizard.fill", Color(red: 0.37, green: 0.55, blue: 0.06))),
        PlayerAvatar(id: "ladybug", name: "Ladybug", art: .symbol("ladybug.fill", Color(red: 0.84, green: 0.16, blue: 0.20))),
        PlayerAvatar(id: "bear", name: "Bear", art: .symbol("teddybear.fill", Color(red: 0.68, green: 0.42, blue: 0.10))),
        PlayerAvatar(id: "paw", name: "Paw", art: .symbol("pawprint.fill", Color(red: 0.40, green: 0.33, blue: 0.78))),
        PlayerAvatar(id: "bolt", name: "Bolt", art: .symbol("bolt.fill", Color(red: 0.80, green: 0.53, blue: 0.0))),
        PlayerAvatar(id: "flame", name: "Flame", art: .symbol("flame.fill", Color(red: 0.90, green: 0.30, blue: 0.08))),
        PlayerAvatar(id: "star", name: "Star", art: .symbol("star.fill", Color(red: 0.55, green: 0.20, blue: 0.85))),
        PlayerAvatar(id: "crown", name: "Crown", art: .symbol("crown.fill", Color(red: 0.72, green: 0.47, blue: 0.0))),
        PlayerAvatar(id: "moon", name: "Moon", art: .symbol("moon.stars.fill", Color(red: 0.20, green: 0.22, blue: 0.55))),
        PlayerAvatar(id: "leaf", name: "Leaf", art: .symbol("leaf.fill", Color(red: 0.13, green: 0.60, blue: 0.43)))
    ]
}

/// The picked avatar, or the name's first letter when there is none (or this version of
/// the app doesn't know it).
struct AvatarView: View {
    @Environment(\.appTheme) private var theme
    let avatar: String?
    let name: String
    let size: CGFloat
    /// The player's own, on their own phone: shown instead of the avatar.
    var photo: UIImage?
    /// A small green dot: they have the game open now.
    var isOnline = false

    var body: some View {
        face
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(alignment: .bottomTrailing) {
                if isOnline {
                    let dot = max(11, size * 0.27)
                    Circle()
                        .fill(Color(red: 0.13, green: 0.77, blue: 0.29))
                        .frame(width: dot, height: dot)
                        .padding(2)
                        .background(Circle().fill(.white))
                        .offset(x: 2, y: 2)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var face: some View {
        if let photo {
            Image(uiImage: photo)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
        } else if let picked = PlayerAvatar.known(avatar) {
            switch picked.art {
            case .picture:
                Image(picked.id)
                    .resizable()
                    .interpolation(.high)
            case let .symbol(symbol, color):
                color.overlay {
                    Image(systemName: symbol)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.white)
                        .frame(width: size * 0.58, height: size * 0.58)
                }
            }
        } else {
            theme.secondaryStrongFill.overlay {
                Text(name.prefix(1).uppercased())
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
            }
        }
    }
}

/// The last row of a name card, under a line.
struct FindMeByNameRow: View {
    @Environment(\.appTheme) private var theme
    @Binding var isOn: Bool

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.divider).frame(height: 1)
            SettingsToggleRow(title: "Find me by name", isOn: $isOn)
                // Its own side padding, so it lines up with the name.
                .padding(.horizontal, -4)
        }
        .padding(.top, 4)
        .padding(.bottom, -8)
    }
}

/// Home → your picture: the player's name, avatar and whether others find them by name.
/// Nothing changes until Save, but the photo: only this phone has it, and getting it again means Google's page again. Log Out and Delete Profile are here too.
struct EditPlayerView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @ObservedObject private var links = AccountLinks.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var showingAccount = false
    @State private var showingProfiles = false
    /// Where to go, with changes not saved yet.
    @State private var leavingTo: Page?

    @State private var name = PlayerProfile.shared.me?.name ?? ""
    @State private var avatar = PlayerProfile.shared.me?.avatar
    @State private var findable = PlayerProfile.shared.me?.findable ?? true
    @State private var saving = false
    @State private var confirmingDelete = false
    /// Asking about logging out: whether an account is linked, so they can come back.
    @State private var loggingOut: Bool?
    @State private var problem: String?

    /// Career or Season was tapped: closes this page and opens that one.
    var onRanks: (LadderView.Tab) -> Void = { _ in }

    private enum Page {
        case profiles, account, ranks(LadderView.Tab)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isChanged: Bool {
        guard let me = profile.me else { return false }
        return trimmed != me.name || avatar != me.avatar || findable != me.findable
    }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Edit Player", size: 26, tint: .orange)
                .padding(.horizontal, 54)
                .frame(maxWidth: .infinity, minHeight: 48)
                .overlay(alignment: .trailing) { profilesKey }
                .padding(.top, 20)

            ScrollView {
                VStack(spacing: 16) {
                    AvatarKey(avatar: $avatar, photo: Binding { profile.ownPhoto } set: { profile.setPhoto($0) }, name: trimmed)
                        .disabled(saving)
                    if let id = playerID {
                        HStack(spacing: 6) {
                            Text("ID")
                                .font(.gameLabel(12))
                                .foregroundStyle(theme.mutedText)
                            Text(PlayerProfile.formatted(id))
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .tracking(1)
                                .foregroundStyle(theme.controlLabel)
                                .textSelection(.enabled)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background {
                            Capsule().fill(theme.controlLabel.opacity(0.1))
                                .overlay { Capsule().strokeBorder(theme.controlLabel.opacity(0.3), lineWidth: 1.5) }
                        }
                        .padding(.top, -6)
                        .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Player ID " + id.map(String.init).joined(separator: " "))
                    }
                    RankCards { open(.ranks($0)) }
                        .disabled(saving)
                    nameCard
                    // Not where the relay links none. Shown until it says so: with no answer, the page says why.
                    if !links.isOff { accountCard }
                    VStack(spacing: 10) {
                        leaveKey("Log Out", symbol: "rectangle.portrait.and.arrow.right", color: theme.controlLabel) { askToLogOut() }
                        leaveKey("Delete Profile", symbol: "trash.fill", color: Self.deleteRed) { confirmingDelete = true }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            if let problem {
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                MenuButton(title: "Cancel", isEnabled: !saving) {
                    Haptics.ui()
                    dismiss()
                }
                MenuButton(title: saving ? "Saving…" : "Save", style: .primary, isEnabled: !saving && !trimmed.isEmpty) {
                    Haptics.ui()
                    save()
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        .interactiveDismissDisabled(saving)
        .task { try? await links.load() }
        .sheet(isPresented: $showingAccount) {
            AccountView().environment(\.appTheme, theme)
        }
        .sheet(isPresented: $showingProfiles) {
            ProfilesView().environment(\.appTheme, theme)
        }
        .gamePrompt($leavingTo) { page in
            GamePrompt(
                art: .symbol("pencil", Color(hex: 0xFF9433)), title: "Save your changes?",
                choices: [
                    .init("Don't Save") {
                        name = profile.me?.name ?? name
                        avatar = profile.me?.avatar
                        findable = profile.me?.findable ?? findable
                        Task {
                            // Once the question is gone.
                            try? await Task.sleep(for: .milliseconds(300))
                            show(page)
                        }
                    },
                    .init("Save", role: .main) { save(then: page) }
                ]
            )
        }
        // A linked account brought another profile here: that one's name, not the one we left.
        .onChange(of: profile.me?.id) {
            name = profile.me?.name ?? name
            avatar = profile.me?.avatar
            findable = profile.me?.findable ?? findable
        }
        .gamePrompt($loggingOut) { logOutPrompt(linked: $0) }
        .gamePrompt(isPresented: $confirmingDelete) {
            GamePrompt(
                art: .symbol("trash.fill", Color(hex: 0xF04B50)), title: "Delete your profile?",
                message: others > 0
                    ? "This removes \(profile.me?.name ?? "this player") from this phone for good: player ID, friends, levels, rings and gems. The other profiles stay."
                    : "This removes your player ID and all your friends for good. Your scores, levels and gems stay on this phone.",
                choices: [.init("Cancel"), .init("Delete", role: .danger) { delete() }]
            )
        }
    }

    /// Other than deleting, the profile lives on: with an account linked, logging in brings it back.
    private func logOutPrompt(linked: Bool) -> GamePrompt {
        let name = profile.me?.name ?? "This player"
        let progress = others > 0
            ? "Levels, rings and gems of this profile are erased from this phone."
            : "Your levels, rings and gems stay on this phone."
        return GamePrompt(
            art: .symbol(linked ? "rectangle.portrait.and.arrow.right" : "exclamationmark.triangle.fill", Self.deleteRed),
            title: linked ? "Log out?" : "Log out for good?",
            message: linked
                ? "\(name) leaves this phone. Your linked account gets the player ID, name and friends back. \(progress)"
                : "\(name) has no linked account, so there is no way to get this profile back: the player ID and friends are lost. \(progress)",
            choices: [.init("Cancel"), .init("Log Out", role: .danger) { logOut() }]
        )
    }

    /// Other profiles on this phone.
    private var others: Int { PhonePlayers.shared.list.all.count - 1 }

    /// Asks first when something here isn't saved.
    private func open(_ page: Page) {
        nameFocused = false
        if isChanged, !trimmed.isEmpty { leavingTo = page } else { show(page) }
    }

    private func show(_ page: Page) {
        switch page {
        case .profiles: showingProfiles = true
        case .account: showingAccount = true
        case let .ranks(tab): onRanks(tab)
        }
    }

    private var profilesKey: some View {
        Button {
            Haptics.ui()
            open(.profiles)
        } label: {
            Image(systemName: "person.2.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(theme.primaryButtonText)
                .frame(width: 48, height: 44)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.accent, edge: theme.game.accentEdge, radius: 14, depth: 4))
        .disabled(saving)
        .accessibilityLabel("Profiles")
    }

    private func askToLogOut() {
        nameFocused = false
        problem = nil
        saving = true
        Task {
            defer { saving = false }
            do {
                loggingOut = try await links.canComeBack()
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func logOut() {
        problem = nil
        saving = true
        Task {
            defer { saving = false }
            // Read first: they are gone from the list after.
            let isAlone = others == 0
            do {
                try await PhonePlayers.shared.logOut()
                if isAlone { dismiss() }
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func delete() {
        nameFocused = false
        problem = nil
        saving = true
        Task {
            await profile.delete()
            saving = false
            if !profile.isDeleted {
                problem = profile.problem
            } else if others > 0 {
                PhonePlayers.shared.removeCurrent()
            } else {
                PhonePlayers.shared.setLinked(false, of: links.owner)
                dismiss()
            }
        }
    }

    private func save(then page: Page? = nil) {
        nameFocused = false
        problem = nil
        saving = true
        Task {
            do {
                try await profile.saveCard(name: trimmed, avatar: avatar, findable: findable)
                if let page { show(page) } else { dismiss() }
            } catch {
                problem = error.localizedDescription
            }
            saving = false
        }
    }

    private var nameCard: some View {
        FormCard(title: "Name", note: "Other players see this name.") {
            TextField("", text: $name, prompt: Text("Your name").foregroundStyle(FieldWell.hint))
                .font(.system(size: 17, weight: .semibold))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($nameFocused)
                .fieldWell()
                .onChange(of: name) { _, new in
                    if new.count > 24 { name = String(new.prefix(24)) }
                }
        } footer: {
            FindMeByNameRow(isOn: $findable)
        }
    }

    private var playerID: String? {
        #if DEBUG
        // Simulator checks: `-accountDemo edit` shows the page without a profile.
        if profile.me == nil, UserDefaults.standard.string(forKey: "accountDemo") != nil { return "HAF648" }
        #endif
        return profile.me?.id
    }

    private static let deleteRed = Color(hex: 0xF04B50)

    private func leaveKey(_ title: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .bold))
                Text(title)
                    .font(.gameLabel(14))
                    .tracking(0.3)
                    .textCase(.uppercase)
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background {
                // Round ends where the keys have them.
                let shape = MenuShape(radius: 14, isKey: theme.isOutlined)
                shape.fill(color.opacity(0.12))
                    .overlay { shape.stroke(color.opacity(0.55), lineWidth: 1.5) }
            }
        }
        .buttonStyle(.plain)
        .disabled(saving)
    }

    private var accountCard: some View {
        FormCard(title: "Account", note: "Gets your player ID, name and friends back on a new phone.") {
            Button {
                Haptics.ui()
                open(.account)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .font(.system(size: 15, weight: .bold))
                    Text(links.links.isEmpty ? "Link an Account" : "Linked Accounts")
                        .font(.gameLabel(14))
                        .tracking(0.3)
                        .textCase(.uppercase)
                    if !links.links.isEmpty {
                        Text("\(links.links.count)")
                            .font(.gameLabel(13))
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(HomeColors.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(GameKeyStyle(fill: HomeKey.friends.fill, edge: HomeKey.friends.edge, radius: 12, depth: 4))
            .disabled(saving)
            .accessibilityLabel(links.links.isEmpty ? "Link an account" : "Linked accounts, \(links.links.count)")
        }
    }
}

/// The player's picture with a pencil on it: a tap opens the pictures to choose from.
struct AvatarKey: View {
    @Environment(\.appTheme) private var theme
    @Binding var avatar: String?
    @Binding var photo: OwnPhoto?
    let name: String
    @State private var picking = false

    var body: some View {
        Button {
            Haptics.ui()
            picking = true
        } label: {
            AvatarView(avatar: avatar, name: name, size: 88, photo: photo?.image)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "pencil")
                        .font(.system(size: 15, weight: .black))
                        .foregroundStyle(theme.primaryButtonText)
                        .frame(width: 28, height: 28)
                        .background { Circle().fill(theme.game.accent) }
                        .padding(2)
                        .background { Circle().fill(.white) }
                        .offset(x: 4, y: 2)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change avatar")
        .sheet(isPresented: $picking) {
            AvatarPickerView(avatar: $avatar, photo: $photo, name: name).environment(\.appTheme, theme)
        }
    }
}

/// Every picture to choose from, with the chosen one on top. The page it came from saves the choice.
private struct AvatarPickerView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Binding var avatar: String?
    @Binding var photo: OwnPhoto?
    let name: String
    @State private var fetching = false
    @State private var choosing = false
    @State private var chosen: PhotosPickerItem?
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Choose Avatar", size: 26, tint: .orange)
                .padding(.top, 24)
            if let photo {
                HStack(spacing: 28) {
                    face("You see", photo: photo.image)
                    face("Others see", photo: nil)
                }
            } else {
                AvatarView(avatar: avatar, name: name, size: 88)
            }
            ScrollView {
                VStack(spacing: 16) {
                    photoCard
                    AvatarCard(avatar: $avatar)
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            MenuButton(title: "Done", style: .primary, isEnabled: !fetching) {
                Haptics.ui()
                dismiss()
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        .interactiveDismissDisabled(fetching)
        // The system's own page: the game only gets the one picture, so it asks for no permission.
        .photosPicker(isPresented: $choosing, selection: $chosen, matching: .images, preferredItemEncoding: .compatible)
        .onChange(of: chosen) { _, item in
            guard let item else { return }
            chosen = nil
            fetch { try await Self.photo(item) }
        }
    }

    private static func photo(_ item: PhotosPickerItem) async throws -> OwnPhoto {
        guard let data = try? await item.loadTransferable(type: Data.self), let image = OwnPhoto.square(data) else { throw Unreadable() }
        return OwnPhoto(image: image)
    }

    private struct Unreadable: LocalizedError {
        var errorDescription: String? { "Couldn't open that photo. Try another one." }
    }

    private func face(_ title: String, photo: UIImage?) -> some View {
        VStack(spacing: 6) {
            AvatarView(avatar: avatar, name: name, size: 88, photo: photo)
            Text(title)
                .font(.gameLabel(13))
                .foregroundStyle(theme.mutedText)
        }
        .accessibilityElement(children: .combine)
    }

    private var photoCard: some View {
        FormCard(title: "Your Photo", note: "Only you see it, on this phone. Other players see your avatar.") {
            if fetching {
                photoKey("Wait…", symbol: "hourglass") {}
            } else if photo != nil {
                photoKey("Remove photo", symbol: "xmark") { photo = nil }
            } else {
                photoKey("Choose from my photos", symbol: "photo.fill") {
                    problem = nil
                    choosing = true
                }
                photoKey("Use my Google photo", symbol: "person.crop.circle.fill") {
                    fetch { OwnPhoto(image: try await GoogleSignIn.photo(), isGoogle: true) }
                }
            }
        } footer: {
            if let problem {
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func photoKey(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .bold))
                Text(title)
                    .font(.gameLabel(14))
                    .tracking(0.3)
                    .textCase(.uppercase)
            }
            .foregroundStyle(HomeColors.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(fill: HomeKey.friends.fill, edge: HomeKey.friends.edge, radius: 12, depth: 4))
        .disabled(fetching)
    }

    private func fetch(_ get: @escaping () async throws -> OwnPhoto) {
        fetching = true
        problem = nil
        Task {
            defer { fetching = false }
            do {
                photo = try await get()
            } catch is AccountLinks.Stopped {
                // The player closed Google's page.
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

/// Picks an avatar, group by group.
struct AvatarCard: View {
    @Environment(\.appTheme) private var theme
    @Binding var avatar: String?
    /// Groups shown open: the first one, and the one the player's avatar is in.
    @State private var openGroups: Set<String>

    init(avatar: Binding<String?>) {
        _avatar = avatar
        _openGroups = State(initialValue: Self.groupsOpenAtFirst(avatar: avatar.wrappedValue))
    }

    /// Which avatar groups start open.
    static func groupsOpenAtFirst(avatar: String?) -> Set<String> {
        var open = Set(PlayerAvatar.groups.prefix(1).map(\.id))
        if let group = PlayerAvatar.groups.first(where: { $0.avatars.contains { $0.id == avatar } }) { open.insert(group.id) }
        return open
    }

    var body: some View {
        FormCard(title: "Avatar") {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(PlayerAvatar.groups) { group in
                    let isOpen = openGroups.contains(group.id)
                    Button {
                        Haptics.ui()
                        withAnimation(.easeOut(duration: 0.2)) {
                            if isOpen { openGroups.remove(group.id) } else { openGroups.insert(group.id) }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Text(group.title)
                                .font(.gameLabel(16))
                                .foregroundStyle(theme.controlLabel)
                            Text("\(group.avatars.count)")
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(theme.mutedText)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(theme.mutedText)
                                .rotationEffect(.degrees(isOpen ? 180 : 0))
                        }
                        .frame(minHeight: 40)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(group.title) avatars")
                    .accessibilityValue(isOpen ? "Open" : "Closed")
                    .accessibilityAddTraits(.isHeader)
                    if isOpen {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                            ForEach(group.avatars) { avatarButton($0) }
                        }
                        .padding(.bottom, 6)
                    }
                    if group.id != PlayerAvatar.groups.last?.id { Rectangle().fill(theme.divider).frame(height: 1) }
                }
            }
        }
    }

    private func avatarButton(_ choice: PlayerAvatar) -> some View {
        let isPicked = avatar == choice.id
        return Button {
            Haptics.ui()
            // Tap again to go back to the first letter.
            avatar = isPicked ? nil : choice.id
        } label: {
            AvatarView(avatar: choice.id, name: "", size: 52)
                .padding(4)
                .overlay {
                    Circle().strokeBorder(isPicked ? theme.controlLabel : .clear, lineWidth: 3)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.name)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

/// A white card of a form, with its name on top.
struct FormCard<Content: View, Footer: View>: View {
    @Environment(\.appTheme) private var theme
    let title: String
    var note: String?
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    init(title: String, note: String? = nil, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer = { EmptyView() }) {
        self.title = title
        self.note = note
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            content
            if let note {
                Text(note)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background { GameCard() }
    }
}

/// Where the player types: a white well with dark letters, plain to see on a day or night card.
struct FieldWell: ViewModifier {
    static let hint = Color(hex: 0x8C95AB)

    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(HomeColors.ink)
            .tint(HomeColors.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    // By day the card is white too: the well is a shade off it.
                    .fill(theme.isLight ? Color(hex: 0xF1F5FB) : .white)
                    .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: theme.isLight ? 0x8FA2C4 : 0xA3B2CE), lineWidth: 2) }
            }
    }
}

extension View {
    func fieldWell() -> some View { modifier(FieldWell()) }
}
