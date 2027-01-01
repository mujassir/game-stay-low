import SwiftUI

/// The first time on Home without a profile: a name that's ready, and one tap makes it theirs.
/// Nothing is sent before Let's Go. No account is linked. Android: not yet.
struct WelcomeCard: View {
    /// They have a profile already, on another phone.
    let onGetBack: () -> Void
    let onClose: () -> Void

    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme

    /// The name they typed themselves before, for games nearby, else a new one.
    @State private var name = NearbyMatch.shared.typedName ?? PlayerName.random()
    @State private var saving = false
    /// Once the relay has made it.
    @State private var playerID: String?
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 14) {
            GameTitle(text: playerID == nil ? "Welcome!" : "You're In!", tint: .orange)
            AvatarView(avatar: nil, name: name, size: 76)
                .accessibilityHidden(true)
            nameRow
            if let playerID { done(playerID) } else { offer }
        }
        .padding(22)
        .frame(maxWidth: 360)
        .background { GameCard(radius: 26) }
        .overlay(alignment: .topTrailing) {
            if playerID == nil { closeKey }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("welcome-card")
    }

    private var nameRow: some View {
        HStack(spacing: 10) {
            Text(name)
                .font(.gameDisplay(24))
                .foregroundStyle(theme.controlLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityLabel("Your name: \(name)")
            if playerID == nil {
                Button {
                    Haptics.ui()
                    name = PlayerName.random()
                } label: {
                    Image(systemName: "dice.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(theme.game.onKey)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 12, depth: 4))
                .disabled(saving)
                .accessibilityLabel("Another name")
                .accessibilityIdentifier("welcome-dice")
            }
        }
    }

    @ViewBuilder
    private var offer: some View {
        Text("This is your player name. You can change it any time.")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(theme.softText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        if let problem {
            Text(problem)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        MenuButton(title: saving ? "Saving…" : "Let's Go", style: .primary, isEnabled: !saving) {
            Haptics.ui()
            go()
        }
        .accessibilityIdentifier("welcome-go")
        Button {
            Haptics.ui()
            onGetBack()
        } label: {
            Text("I already have a profile")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(theme.controlLabel)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(saving)
        Text("Our server keeps your profile. By tapping Let's Go you agree to the [Terms of Use](\(WebLinks.terms.absoluteString)). See also the [Privacy Policy](\(WebLinks.privacy.absoluteString)).")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(theme.mutedText)
            .tint(theme.game.gem)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func done(_ id: String) -> some View {
        VStack(spacing: 4) {
            Text("Your player ID")
                .font(.gameLabel(13))
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            Text(PlayerProfile.formatted(id))
                .font(.gameDisplay(30))
                .foregroundStyle(theme.game.accentInk)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.secondaryStrongFill) }
        .accessibilityElement(children: .combine)
        Text("Friends can find you with it. It's always on your profile.")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(theme.softText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        MenuButton(title: "Continue", style: .primary) {
            Haptics.ui()
            onClose()
        }
        .accessibilityIdentifier("welcome-continue")
    }

    /// Also while saving: nobody waits for the server to play.
    private var closeKey: some View {
        Button {
            Haptics.ui()
            onClose()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(theme.mutedText)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Not now")
        .accessibilityIdentifier("welcome-close")
    }

    private func go() {
        problem = nil
        saving = true
        Task {
            defer { saving = false }
            do {
                if try await profile.welcome(as: name) {
                    Haptics.celebrate()
                    withAnimation(.easeOut(duration: 0.2)) { playerID = profile.me?.id }
                } else {
                    // Offline: the name is theirs, the ID comes later.
                    onClose()
                }
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

/// From the welcome card: signing in with a linked account brings the profile to this phone.
struct GetBackView: View {
    /// Theirs is back.
    let onDone: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Your Profile", tint: .orange)
                .padding(.top, 24)
            ScrollView {
                GetBackCard(providers: AccountLinks.shared.hasGameCenter ? [.gamecenter, .apple, .google] : [.apple, .google], isBusy: busy) { getBack($0) }
                    .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            if let problem {
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            MenuButton(title: busy ? "Getting It…" : "Back", isEnabled: !busy) {
                Haptics.ui()
                dismiss()
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        .interactiveDismissDisabled(busy)
    }

    private func getBack(_ proof: AccountLinks.Proof) {
        problem = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                try await PhonePlayers.shared.getBack(proof)
                dismiss()
                onDone()
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}
