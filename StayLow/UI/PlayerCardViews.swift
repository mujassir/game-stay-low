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
        PlayerAvatar(id: "toycasualboy", name: "Casual boy", art: .picture),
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

    /// Out of the picker, still drawn for players who have them (1.5.4).
    private static let retired = [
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
        if let picked = PlayerAvatar.known(avatar) {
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

/// Settings → the pencil: the player's name, avatar and whether others find them by name.
/// Nothing changes until Save. Delete Profile is here too.
struct EditPlayerView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool

    @State private var name = PlayerProfile.shared.me?.name ?? ""
    @State private var avatar = PlayerProfile.shared.me?.avatar
    @State private var findable = PlayerProfile.shared.me?.findable ?? true
    @State private var saving = false
    @State private var confirmingDelete = false
    @State private var problem: String?

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Edit Player", tint: .orange)
                .padding(.top, 24)

            ScrollView {
                VStack(spacing: 16) {
                    AvatarView(avatar: avatar, name: trimmed, size: 88)
                    nameCard
                    avatarCard
                    Button("Delete Profile") {
                        Haptics.ui()
                        confirmingDelete = true
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
                    .frame(minHeight: 44)
                    .disabled(saving)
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
        .background(theme.panelFill.ignoresSafeArea())
        .interactiveDismissDisabled(saving)
        .gamePrompt(isPresented: $confirmingDelete) {
            GamePrompt(
                art: .symbol("trash.fill", Color(hex: 0xF04B50)), title: "Delete your profile?",
                message: "This removes your player ID and all your friends for good. Your scores, levels and gems stay on this phone.",
                choices: [.init("Cancel"), .init("Delete", role: .danger) { delete() }]
            )
        }
    }

    private func delete() {
        nameFocused = false
        problem = nil
        saving = true
        Task {
            await profile.delete()
            saving = false
            if profile.isDeleted { dismiss() } else { problem = profile.problem }
        }
    }

    private func save() {
        nameFocused = false
        problem = nil
        saving = true
        Task {
            do {
                try await profile.saveCard(name: trimmed, avatar: avatar, findable: findable)
                dismiss()
            } catch {
                problem = error.localizedDescription
            }
            saving = false
        }
    }

    private var nameCard: some View {
        card("Name", note: "Other players see this name.") {
            TextField("", text: $name, prompt: Text("Your name").foregroundStyle(theme.mutedText))
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($nameFocused)
                .tint(theme.cursor)
                .frame(minHeight: 36)
                .onChange(of: name) { _, new in
                    if new.count > 24 { name = String(new.prefix(24)) }
                }
        } footer: {
            FindMeByNameRow(isOn: $findable)
        }
    }

    private var avatarCard: some View {
        card("Avatar", note: nil) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(PlayerAvatar.groups) { group in
                    Text(group.title)
                        .font(.gameLabel(16))
                        .foregroundStyle(theme.controlLabel)
                        .padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                        ForEach(group.avatars) { avatarButton($0) }
                    }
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

    private func card(_ title: String, note: String?, @ViewBuilder content: () -> some View, @ViewBuilder footer: () -> some View = { EmptyView() }) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            content()
            if let note {
                Text(note)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
            footer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background { GameCard() }
    }
}
