import SwiftUI

/// Edit Player → Linked Accounts: what gets this profile back on a new phone. A row for each
/// kind of account, with Link or Remove.
struct AccountView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Account", tint: .blue)
                .padding(.top, 24)

            ScrollView {
                VStack(spacing: 14) {
                    Text("Link an account to get your player ID, name and friends back on a new phone.")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)

                    AccountRows(links: .shared, note: PlayerPlace.isFirst
                        ? "Levels, gems and ranks aren't part of this: iCloud keeps those."
                        : "Levels, gems and ranks aren't part of this: they stay on this phone.")
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            MenuButton(title: "Done", style: .primary) {
                Haptics.ui()
                dismiss()
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
    }
}

/// A row for each kind of account, with Link or Remove. Also for a profile still being made.
struct AccountRows: View {
    @ObservedObject var links: AccountLinks
    var note: String?
    @Environment(\.appTheme) private var theme

    @State private var busy: AccountLinks.Provider?
    @State private var removing: AccountLinks.Provider?
    @State private var conflict: AccountLinks.Conflict?
    @State private var enteringEmail = false
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 14) {
            if !links.isLoaded {
                if problem == nil {
                    ProgressView()
                        .tint(theme.mutedText)
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
            } else if links.isOff {
                Text("Linking accounts isn't available yet.")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.controlLabel)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(links.rows.enumerated()), id: \.element) { index, provider in
                        if index > 0 { Rectangle().fill(theme.divider).frame(height: 1) }
                        row(provider)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background { GameCard() }

                if let note {
                    Text(note)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                }
            }

            if let problem {
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if !links.isLoaded {
                    rowKey("Try Again", isMain: false, width: 120) { Task { await load() } }
                }
            }
        }
        .task { await load() }
        .sheet(item: $conflict) { conflict in
            AccountConflictView(links: links, conflict: conflict).environment(\.appTheme, theme)
        }
        .sheet(isPresented: $enteringEmail) {
            EmailLinkView(links: links) { got($0) }.environment(\.appTheme, theme)
        }
        .gamePrompt($removing) { provider in
            GamePrompt(
                art: .symbol(provider.symbol, Color(hex: 0xF04B50)), title: "Remove \(provider.title)?",
                message: links.links.count == 1
                    ? "Nothing else is linked: after this, only this phone has your profile."
                    : "It won't get your profile back any more. You can link it again.",
                choices: [.init("Cancel"), .init("Remove", role: .danger) { remove(provider) }]
            )
        }
    }

    /// The Google account's photo, if these are the accounts of the one playing and not a new profile's.
    private var photo: UIImage? { links === AccountLinks.shared ? PlayerProfile.shared.googlePhoto : nil }

    private func row(_ provider: AccountLinks.Provider) -> some View {
        let link = links.link(for: provider)
        return HStack(spacing: 12) {
            Group {
                if provider == .google, link != nil, let photo {
                    AvatarView(avatar: nil, name: "", size: 34, photo: photo)
                } else {
                    Image(systemName: provider.symbol)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(theme.controlLabel)
                }
            }
            .frame(width: 34)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.title)
                    .font(.gameLabel(16))
                    .foregroundStyle(theme.controlLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let label = link?.shownLabel {
                    Text(label)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.controlLabel.opacity(0.85))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text(link?.linkedText ?? "Not linked")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if busy == provider {
                ProgressView().tint(theme.mutedText).frame(width: 84, height: 38)
            } else {
                rowKey(link == nil ? "Link" : "Remove", isMain: link == nil) {
                    problem = nil
                    if link != nil {
                        askToRemove(provider)
                    } else if provider == .email {
                        enteringEmail = true
                    } else {
                        self.link(provider)
                    }
                }
                .accessibilityLabel((link == nil ? "Link " : "Remove ") + provider.title)
            }
        }
        .padding(.vertical, 10)
        .disabled(busy != nil)
        .accessibilityElement(children: .combine)
    }

    private func rowKey(_ title: String, isMain: Bool, width: CGFloat = 84, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Text(title)
                .font(.gameLabel(14))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(isMain ? theme.primaryButtonText : theme.game.onKey)
                .frame(width: width, height: 38)
        }
        .buttonStyle(GameKeyStyle(
            fill: isMain ? theme.game.accent : theme.game.key, edge: isMain ? theme.game.accentEdge : theme.game.keyEdge,
            radius: 12, depth: 4
        ))
    }

    private func link(_ provider: AccountLinks.Provider) {
        Task {
            await run(provider) {
                if case let .conflict(found) = try await links.link(provider) { got(found) }
            }
        }
    }

    private func load() async { await run(nil) { try await links.load() } }

    /// Two profiles on this phone can't be the same player.
    private func got(_ found: AccountLinks.Conflict) {
        if let other = PhonePlayers.shared.list.player(found.found.id, besides: links.owner) {
            problem = "\(other.name) on this phone already uses this \(found.provider.account). Use another one."
        } else {
            conflict = found
        }
    }

    /// Only one profile on a phone goes without an account.
    private func askToRemove(_ provider: AccountLinks.Provider) {
        if links.links.count == 1, let other = PhonePlayers.shared.list.unlinked(besides: links.owner) {
            problem = "\(other.name) on this phone has no account. Only one profile can go without."
        } else {
            removing = provider
        }
    }

    private func remove(_ provider: AccountLinks.Provider) {
        Task { await run(provider) { try await links.remove(provider) } }
    }

    private func run(_ provider: AccountLinks.Provider?, _ work: () async throws -> Void) async {
        busy = provider
        defer { busy = nil }
        do {
            try await work()
            problem = nil
        } catch is AccountLinks.Stopped {
        } catch is CancellationError {
        } catch {
            problem = error.localizedDescription
        }
    }
}

// MARK: - Getting a profile back

/// Played before, with an account linked: signing in there brings the profile to this phone. `onProof` takes it from there.
struct GetBackCard: View {
    let providers: [AccountLinks.Provider]
    let isBusy: Bool
    let onProof: (AccountLinks.Proof) -> Void
    @Environment(\.appTheme) private var theme

    @State private var asking: AccountLinks.Provider?
    @State private var problem: String?

    var body: some View {
        FormCard(title: "Played before?", note: nil) {
            Text("Sign in with the account you linked to get your player ID, name and friends back.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.softText)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(providers) { key($0) }
            if let problem {
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func key(_ provider: AccountLinks.Provider) -> some View {
        Button {
            Haptics.ui()
            ask(provider)
        } label: {
            HStack(spacing: 8) {
                if asking == provider {
                    ProgressView().tint(theme.game.onKey)
                } else {
                    Image(systemName: provider.symbol)
                        .font(.system(size: 16, weight: .bold))
                        .accessibilityHidden(true)
                }
                Text(provider == .apple ? provider.title : "Sign in with \(provider.title)")
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(theme.game.onKey)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 12, depth: 4))
        .disabled(isBusy || asking != nil)
    }

    private func ask(_ provider: AccountLinks.Provider) {
        asking = provider
        problem = nil
        Task {
            defer { asking = nil }
            do {
                onProof(try await AccountLinks.shared.prove(provider))
            } catch is AccountLinks.Stopped {
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

// MARK: - Email

/// The address, then the 6-digit code sent to it.
private struct EmailLinkView: View {
    @ObservedObject var links: AccountLinks
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool

    /// The address already has another profile: the Account page asks what to do.
    let onConflict: (AccountLinks.Conflict) -> Void

    @State private var email = ""
    @State private var code = ""
    /// Where the code went: the second step.
    @State private var sentTo: String?
    @State private var working = false
    @State private var problem: String?

    private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canGoOn: Bool { !working && (sentTo == nil ? AccountLinks.looksLikeEmail(address) : code.count == 6) }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Email", tint: .blue)
                .padding(.top, 24)

            Text(sentTo.map { "Type the 6-digit code sent to \($0). It works for 10 minutes." }
                ?? "We send a code to your address to check it's yours. The address itself isn't kept.")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Group {
                if sentTo == nil {
                    TextField("", text: $email, prompt: Text("you@example.com").foregroundStyle(FieldWell.hint))
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .font(.system(size: 18, weight: .semibold))
                        .accessibilityLabel("Email address")
                } else {
                    TextField("", text: $code, prompt: Text("000000").foregroundStyle(FieldWell.hint))
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .tracking(4)
                        .onChange(of: code) { _, new in
                            let digits = String(new.filter(\.isNumber).prefix(6))
                            if digits != new { code = digits }
                        }
                        .accessibilityLabel("Code")
                }
            }
            .multilineTextAlignment(.center)
            .autocorrectionDisabled()
            .focused($typing)
            .submitLabel(.done)
            .onSubmit { if canGoOn { goOn() } }
            .fieldWell()

            if sentTo != nil {
                Button("Use another address") {
                    Haptics.ui()
                    sentTo = nil
                    code = ""
                    problem = nil
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.mutedText)
                .frame(minHeight: 44)
                .disabled(working)
            }

            if let problem {
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            HStack(spacing: 12) {
                MenuButton(title: "Cancel", isEnabled: !working) {
                    Haptics.ui()
                    dismiss()
                }
                MenuButton(title: working ? "Wait…" : sentTo == nil ? "Send Code" : "Link", style: .primary, isEnabled: canGoOn) {
                    Haptics.ui()
                    goOn()
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        .interactiveDismissDisabled(working)
        .onAppear { typing = true }
    }

    private func goOn() {
        problem = nil
        working = true
        Task {
            defer { working = false }
            do {
                if sentTo == nil {
                    try await links.sendCode(to: address)
                    sentTo = address
                    // The code's field is a new one: it's there a moment later.
                    try? await Task.sleep(for: .milliseconds(150))
                    typing = true
                } else {
                    let outcome = try await links.linkEmail(code: code)
                    dismiss()
                    if case let .conflict(found) = outcome { onConflict(found) }
                }
            } catch {
                problem = error.localizedDescription
                code = ""
            }
        }
    }
}

// MARK: - The account already has a profile

/// The account belongs to another profile: use that one here, join the two, or leave it.
struct AccountConflictView: View {
    @ObservedObject var links: AccountLinks = .shared
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let conflict: AccountLinks.Conflict

    private enum Question: String, Identifiable {
        case useFound, join

        var id: String { rawValue }
    }

    @State private var asking: Question?
    /// Settled: what to say before the page closes.
    @State private var done: String?
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        Group {
            if let done { allSet(done) } else { choosing }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        .interactiveDismissDisabled()
    }

    private func allSet(_ text: String) -> some View {
        VStack(spacing: 16) {
            GameTitle(text: "All Set", tint: .green)
                .padding(.top, 24)
            Spacer(minLength: 0)
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64, weight: .bold))
                .foregroundStyle(Color(hex: 0x48BD57))
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.controlLabel)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            MenuButton(title: "OK", style: .primary) {
                Haptics.ui()
                dismiss()
            }
        }
    }

    private var choosing: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Profile Found", tint: .orange)
                .padding(.top, 24)

            ScrollView {
                VStack(spacing: 14) {
                    Text("This \(conflict.provider.account) already has a Stay Low profile.")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    card("Found", conflict.found, outline: Color(hex: 0xFF9433))
                    card("On this phone", conflict.mine, outline: .clear)
                    Text("Levels, gems and ranks on this phone stay as they are.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            if let problem {
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                MenuButton(title: working ? "Wait…" : "Use Found Profile", style: .primary, isEnabled: !working) {
                    Haptics.ui()
                    asking = .useFound
                }
                MenuButton(title: "Join Both Into One", isEnabled: !working) {
                    Haptics.ui()
                    asking = .join
                }
                Button("Not Now") {
                    Haptics.ui()
                    links.notNow(conflict)
                    dismiss()
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.mutedText)
                .frame(minHeight: 44)
                .disabled(working)
            }
        }
        .gamePrompt($asking) { question in
            switch question {
            case .useFound:
                return GamePrompt(
                    art: .symbol("arrow.left.arrow.right", Color(hex: 0xFF9433)), title: "Use \(conflict.found.name) here?",
                    message: Self.useFoundWarning(conflict.mine),
                    choices: [.init("Cancel"), .init("Use It", role: conflict.mine.goes == true ? .danger : .main) { settle(.useFound) }]
                )
            case .join:
                return GamePrompt(
                    art: .symbol("person.2.fill", Color(hex: 0x2F7BEC)), title: "Which name and ID stay?",
                    message: "Friends of both are kept. The other player ID is gone for good.",
                    options: [
                        .init(Self.label(conflict.found)) { settle(.join(keep: .found)) },
                        .init(Self.label(conflict.mine)) { settle(.join(keep: .mine)) }
                    ],
                    choices: [.init("Cancel")]
                )
            }
        }
    }

    /// What using the found profile does to the one on this phone.
    static func useFoundWarning(_ mine: AccountLinks.Card) -> String {
        let id = PlayerProfile.formatted(mine.id)
        guard mine.goes == true else {
            return "This phone leaves \(mine.name) (\(id)). That profile stays for your other phones and linked accounts."
        }
        let friends = mine.friends == 0 ? "" : " and its \(mine.friends) friend\(mine.friends == 1 ? "" : "s")"
        return "\(mine.name) (\(id))\(friends) will be deleted for good: nothing else leads to that profile."
    }

    static func label(_ card: AccountLinks.Card) -> String {
        "\(card.name) · \(PlayerProfile.formatted(card.id))"
    }

    /// What to say once it's settled.
    static func doneText(_ me: PlayerProfile.Me, leftOut: Int) -> String {
        let now = "You are \(me.name) (\(PlayerProfile.formatted(me.id))) on this phone now."
        guard leftOut > 0 else { return now }
        return now + " \(leftOut) friend\(leftOut == 1 ? "" : "s") didn't fit on the list."
    }

    private func settle(_ choice: AccountLinks.Choice) {
        problem = nil
        working = true
        Task {
            defer { working = false }
            do {
                let (me, leftOut) = try await links.settle(conflict, choice)
                done = Self.doneText(me, leftOut: leftOut)
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func card(_ title: String, _ card: AccountLinks.Card, outline: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.gameLabel(13))
                .tracking(0.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            HStack(spacing: 12) {
                AvatarView(avatar: card.avatar, name: card.name, size: 50)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.name)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                        .lineLimit(1)
                    Text(PlayerProfile.formatted(card.id) + " · \(card.friends) friend\(card.friends == 1 ? "" : "s")")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.mutedText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background { GameCard(outline: outline) }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Simulator checks

extension View {
    /// `-accountDemo page | conflict | edit | profiles | new` opens the Account, Profile Found, Edit Player,
    /// Profiles or New Profile page at launch, with made-up links. Nothing in a release build.
    func accountDemo() -> some View {
        #if DEBUG
        return modifier(AccountDemo())
        #else
        return self
        #endif
    }
}

#if DEBUG
private struct AccountDemo: ViewModifier {
    @Environment(\.appTheme) private var theme
    @State private var page = UserDefaults.standard.string(forKey: "accountDemo")

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { page != nil }, set: { if !$0 { page = nil } })) {
            Group {
                if page == "conflict" {
                    AccountConflictView(conflict: AccountLinks.demoConflict(.gamecenter))
                } else if page == "edit" {
                    EditPlayerView()
                } else if page == "profiles" {
                    ProfilesView()
                } else if page == "new" {
                    NewProfileView()
                } else {
                    AccountView()
                }
            }
            .environment(\.appTheme, theme)
        }
    }
}
#endif
