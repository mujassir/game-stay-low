import SwiftUI

/// Who a report or a block is about (#66).
struct SafetyPerson: Equatable {
    /// Their public player ID.
    let id: String
    let name: String
}

extension View {
    /// Asks why, or whether, then reports or blocks. `report` and `block` say if it worked.
    func playerSafetyAlerts(
        reporting: Binding<SafetyPerson?>,
        blocking: Binding<SafetyPerson?>,
        blockNote: String,
        report: @escaping (SafetyPerson, PlayerProfile.ReportReason) async -> Bool,
        block: @escaping (SafetyPerson) async -> Bool
    ) -> some View {
        modifier(PlayerSafetyAlerts(reporting: reporting, blocking: blocking, blockNote: blockNote, report: report, block: block))
    }
}

private struct PlayerSafetyAlerts: ViewModifier {
    @Binding var reporting: SafetyPerson?
    @Binding var blocking: SafetyPerson?
    let blockNote: String
    let report: (SafetyPerson, PlayerProfile.ReportReason) async -> Bool
    let block: (SafetyPerson) async -> Bool

    /// The report is in: thanks, and an offer to block them too.
    @State private var reported: SafetyPerson?
    @State private var failed = false

    func body(content: Content) -> some View {
        content
            .alert("Report player", isPresented: isShowing($reporting), presenting: reporting) { person in
                ForEach(PlayerProfile.ReportReason.allCases) { reason in
                    Button(reason.title) {
                        Task {
                            if await report(person, reason) { reported = person } else { failed = true }
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { person in
                Text("What's wrong with \(person.name)? They won't know you reported them.")
            }
            .alert("Report sent", isPresented: isShowing($reported), presenting: reported) { person in
                Button("Block Too", role: .destructive) { runBlock(person) }
                Button("Done", role: .cancel) {}
            } message: { person in
                Text("Thanks, we'll look into it. You can also block \(person.name). \(blockNote)")
            }
            .alert("Block player?", isPresented: isShowing($blocking), presenting: blocking) { person in
                Button("Block", role: .destructive) { runBlock(person) }
                Button("Cancel", role: .cancel) {}
            } message: { person in
                Text("You and \(person.name) won't be able to join each other's online games, find each other or be friends. \(blockNote)")
            }
            .alert("That didn't work", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(PlayerProfile.shared.problem ?? "Try again in a moment.")
            }
    }

    private func runBlock(_ person: SafetyPerson) {
        Task {
            if !(await block(person)) { failed = true }
        }
    }

    private func isShowing(_ person: Binding<SafetyPerson?>) -> Binding<Bool> {
        Binding(get: { person.wrappedValue != nil }, set: { if !$0 { person.wrappedValue = nil } })
    }
}

/// Before anything goes to the server: what a profile is, and what others will see (#71).
struct MakeProfileView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    /// Runs before the page closes.
    var onMade: () -> Void = {}

    @State private var name = NearbyMatch.shared.displayName
    @State private var findable = false
    @State private var saving = false
    @State private var problem: String?

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Make a Profile")
                .padding(.top, 24)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Online games and friends need a player profile. No email or password.")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.controlLabel)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name")
                            .font(.gameLabel(13))
                            .textCase(.uppercase)
                            .foregroundStyle(theme.mutedText)
                        TextField("", text: $name, prompt: Text("Your name").foregroundStyle(theme.mutedText))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(theme.controlLabel)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .frame(minHeight: 36)
                            .onChange(of: name) { _, new in
                                if new.count > PlayerName.maxLength { name = String(new.prefix(PlayerName.maxLength)) }
                            }
                    }
                    .padding(16)
                    .background { GameCard() }

                    SettingsToggleRow(title: "Find me by name", isOn: $findable)

                    VStack(alignment: .leading, spacing: 8) {
                        fact("eye.fill", "Players in your online games see your name, avatar and player ID.")
                        fact("server.rack", "Our server keeps your profile, friends, blocks and who you played with in the last 30 days.")
                        fact("mic.fill", "Voice chat is live and never recorded.")
                        fact("trash.fill", "Delete your profile any time in Settings.")
                    }

                    Text("By making a profile you agree to the [Terms of Use](\(WebLinks.terms.absoluteString)): no offensive names, abuse or cheating. See also the [Privacy Policy](\(WebLinks.privacy.absoluteString)).")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .tint(theme.game.gem)
                }
                .fixedSize(horizontal: false, vertical: true)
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
                MenuButton(title: "Not Now", isEnabled: !saving) {
                    Haptics.ui()
                    dismiss()
                }
                MenuButton(title: saving ? "Saving…" : "Make It", style: .primary, isEnabled: !saving && !trimmed.isEmpty) {
                    Haptics.ui()
                    make()
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.panelFill.ignoresSafeArea())
        .interactiveDismissDisabled(saving)
    }

    private func make() {
        problem = nil
        saving = true
        Task {
            do {
                try await profile.make(name: trimmed, findable: findable)
                onMade()
                dismiss()
            } catch {
                problem = error.localizedDescription
            }
            saving = false
        }
    }

    private func fact(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 14, weight: .medium))
        }
        .foregroundStyle(theme.softText)
    }
}

/// "…" with Add Friend, Report and Block, for the lobby. Equal while the player and the
/// friendship are the same, so scores and other lobby updates don't rebuild it while it's
/// open: a rebuilt menu misses taps.
struct PlayerSafetyMenu: View, Equatable {
    let person: SafetyPerson
    let relation: PlayerProfile.Relation
    let onAdd: (SafetyPerson) -> Void
    let onReport: (SafetyPerson) -> Void
    let onBlock: (SafetyPerson) -> Void
    @Environment(\.appTheme) private var theme

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.person == b.person && a.relation == b.relation
    }

    var body: some View {
        Menu {
            friendButton
            Divider()
            Button("Report", systemImage: "exclamationmark.bubble") { onReport(person) }
            Button("Block", systemImage: "hand.raised", role: .destructive) { onBlock(person) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(theme.controlLabel)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More for \(person.name)")
    }

    @ViewBuilder
    private var friendButton: some View {
        switch relation {
        case .none:
            Button("Add Friend", systemImage: "person.badge.plus") { onAdd(person) }
        case .received:
            Button("Accept Friend Request", systemImage: "person.badge.plus") { onAdd(person) }
        case .sent:
            Button("Friend Request Sent", systemImage: "hourglass") {}.disabled(true)
        case .friends:
            Button("Friends", systemImage: "person.fill.checkmark") {}.disabled(true)
        }
    }
}
