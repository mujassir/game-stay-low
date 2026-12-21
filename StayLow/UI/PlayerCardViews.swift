import SwiftUI

/// A picture players can pick for themselves (#71). The relay keeps only the `id`.
struct PlayerAvatar: Identifiable {
    let id: String
    let symbol: String
    let color: Color

    static let all: [PlayerAvatar] = [
        PlayerAvatar(id: "cat", symbol: "cat.fill", color: Color(red: 0.93, green: 0.45, blue: 0.13)),
        PlayerAvatar(id: "dog", symbol: "dog.fill", color: Color(red: 0.55, green: 0.36, blue: 0.20)),
        PlayerAvatar(id: "hare", symbol: "hare.fill", color: Color(red: 0.85, green: 0.27, blue: 0.55)),
        PlayerAvatar(id: "tortoise", symbol: "tortoise.fill", color: Color(red: 0.16, green: 0.56, blue: 0.29)),
        PlayerAvatar(id: "bird", symbol: "bird.fill", color: Color(red: 0.10, green: 0.51, blue: 0.86)),
        PlayerAvatar(id: "fish", symbol: "fish.fill", color: Color(red: 0.04, green: 0.55, blue: 0.60)),
        PlayerAvatar(id: "lizard", symbol: "lizard.fill", color: Color(red: 0.37, green: 0.55, blue: 0.06)),
        PlayerAvatar(id: "ladybug", symbol: "ladybug.fill", color: Color(red: 0.84, green: 0.16, blue: 0.20)),
        PlayerAvatar(id: "bear", symbol: "teddybear.fill", color: Color(red: 0.68, green: 0.42, blue: 0.10)),
        PlayerAvatar(id: "paw", symbol: "pawprint.fill", color: Color(red: 0.40, green: 0.33, blue: 0.78)),
        PlayerAvatar(id: "bolt", symbol: "bolt.fill", color: Color(red: 0.80, green: 0.53, blue: 0.0)),
        PlayerAvatar(id: "flame", symbol: "flame.fill", color: Color(red: 0.90, green: 0.30, blue: 0.08)),
        PlayerAvatar(id: "star", symbol: "star.fill", color: Color(red: 0.55, green: 0.20, blue: 0.85)),
        PlayerAvatar(id: "crown", symbol: "crown.fill", color: Color(red: 0.72, green: 0.47, blue: 0.0)),
        PlayerAvatar(id: "moon", symbol: "moon.stars.fill", color: Color(red: 0.20, green: 0.22, blue: 0.55)),
        PlayerAvatar(id: "leaf", symbol: "leaf.fill", color: Color(red: 0.13, green: 0.60, blue: 0.43))
    ]
}

/// The picked avatar, or the name's first letter when there is none (or this version of
/// the app doesn't know it).
struct AvatarView: View {
    @Environment(\.appTheme) private var theme
    let avatar: String?
    let name: String
    let size: CGFloat

    var body: some View {
        let picked = PlayerAvatar.all.first { $0.id == avatar }
        Circle()
            .fill(picked?.color ?? theme.secondaryStrongFill)
            .frame(width: size, height: size)
            .overlay {
                if let picked {
                    Image(systemName: picked.symbol)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.white)
                        .frame(width: size * 0.58, height: size * 0.58)
                } else {
                    Text(name.prefix(1).uppercased())
                        .font(.system(size: size * 0.45, weight: .bold))
                        .foregroundStyle(theme.controlLabel)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Settings → Edit: the player's name, avatar and gender. Nothing changes until Save.
struct EditPlayerView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool

    @State private var name = PlayerProfile.shared.me?.name ?? ""
    @State private var avatar = PlayerProfile.shared.me?.avatar
    @State private var gender = PlayerProfile.shared.me?.gender
    @State private var saving = false
    @State private var problem: String?

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Edit Player")
                .padding(.top, 24)

            ScrollView {
                VStack(spacing: 16) {
                    AvatarView(avatar: avatar, name: trimmed, size: 88)
                    nameCard
                    avatarCard
                    genderCard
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
    }

    private func save() {
        nameFocused = false
        problem = nil
        saving = true
        Task {
            do {
                try await profile.saveCard(name: trimmed, avatar: avatar, gender: gender)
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
                .frame(minHeight: 36)
                .onChange(of: name) { _, new in
                    if new.count > 24 { name = String(new.prefix(24)) }
                }
        }
    }

    private var avatarCard: some View {
        card("Avatar", note: nil) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                ForEach(PlayerAvatar.all) { choice in
                    let isPicked = avatar == choice.id
                    Button {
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
                    .accessibilityLabel(choice.id.capitalized)
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                }
            }
        }
    }

    private var genderCard: some View {
        card("Gender", note: "Optional. Only your friends see it.") {
            HStack(spacing: 8) {
                genderChip("Not set", nil)
                ForEach(PlayerProfile.Gender.allCases) { genderChip($0.title, $0) }
            }
        }
    }

    private func genderChip(_ title: String, _ value: PlayerProfile.Gender?) -> some View {
        let isPicked = gender == value
        return Button {
            Haptics.ui()
            gender = value
        } label: {
            Text(title)
                .font(.gameLabel(13))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isPicked ? theme.appearanceSelectedText : theme.appearanceIdleText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isPicked ? theme.appearanceSelectedFill : theme.appearanceIdleFill)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func card(_ title: String, note: String?, @ViewBuilder content: () -> some View) -> some View {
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background { GameCard() }
    }
}
