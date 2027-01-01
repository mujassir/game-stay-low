import SwiftUI

/// Who a report or a block is about (#66).
struct SafetyPerson: Equatable {
    /// Their public player ID.
    let id: String
    let name: String
}

extension View {
    /// Asks why, or whether, then reports or blocks. `report` and `block` say if it worked.
    /// `adding`: asks them to be friends, or accepts when they asked first.
    func playerSafetyAlerts(
        adding: Binding<SafetyPerson?> = .constant(nil),
        reporting: Binding<SafetyPerson?>,
        blocking: Binding<SafetyPerson?>,
        blockNote: String,
        report: @escaping (SafetyPerson, PlayerProfile.ReportReason) async -> Bool,
        block: @escaping (SafetyPerson) async -> Bool
    ) -> some View {
        modifier(PlayerSafetyAlerts(adding: adding, reporting: reporting, blocking: blocking, blockNote: blockNote, report: report, block: block))
    }
}

private struct PlayerSafetyAlerts: ViewModifier {
    @Binding var adding: SafetyPerson?
    @Binding var reporting: SafetyPerson?
    @Binding var blocking: SafetyPerson?
    let blockNote: String
    let report: (SafetyPerson, PlayerProfile.ReportReason) async -> Bool
    let block: (SafetyPerson) async -> Bool

    /// The report is in: thanks, and an offer to block them too.
    @State private var reported: SafetyPerson?
    @State private var failed = false
    /// What came of Add Friend.
    @State private var addNote: String?

    func body(content: Content) -> some View {
        content
            // One at a time, in one place: the thanks follows the report without a gap.
            .gamePrompt(asking) { ask in
                switch ask {
                case let .report(person):
                    return GamePrompt(
                        title: "Report \(person.name)", message: "What's wrong? They won't know you reported them.",
                        options: PlayerProfile.ReportReason.allCases.map { reason in
                            .init(reason.title, symbol: reason.symbol) {
                                Task {
                                    if await report(person, reason) { reported = person } else { failed = true }
                                }
                            }
                        },
                        choices: [.init("Cancel")]
                    )
                case let .reported(person):
                    return GamePrompt(
                        art: .symbol("checkmark", Color(hex: 0x48BD57)), title: "Report sent",
                        message: "Thanks, we'll look into it. You can also block \(person.name). \(blockNote)",
                        choices: [.init("Done"), .init("Block Too", role: .danger) { runBlock(person) }]
                    )
                case let .block(person):
                    return GamePrompt(
                        art: .symbol("hand.raised.fill", Color(hex: 0xF04B50)), title: "Block \(person.name)?",
                        message: "You won't be able to join each other's online games, find each other or be friends. \(blockNote)",
                        choices: [.init("Cancel"), .init("Block", role: .danger) { runBlock(person) }]
                    )
                case .failed:
                    return .note("That didn't work", PlayerProfile.shared.problem ?? "Try again in a moment.")
                case let .added(note):
                    return .note("Add Friend", note, art: .symbol("person.fill.badge.plus", HomeKey.friends.fill))
                }
            }
            .onChange(of: adding) { _, person in
                guard let person else { return }
                adding = nil
                add(person)
            }
    }

    private enum Ask {
        case report(SafetyPerson), reported(SafetyPerson), block(SafetyPerson), failed, added(String)
    }

    /// What is asked now. Closing it clears whichever it was.
    private var asking: Binding<Ask?> {
        Binding(
            get: {
                if let reporting { return .report(reporting) }
                if let reported { return .reported(reported) }
                if let blocking { return .block(blocking) }
                if failed { return .failed }
                return addNote.map(Ask.added)
            },
            set: { new in
                guard new == nil else { return }
                if reporting != nil {
                    reporting = nil
                } else if reported != nil {
                    reported = nil
                } else if blocking != nil {
                    blocking = nil
                } else if failed {
                    failed = false
                } else {
                    addNote = nil
                }
            }
        )
    }

    private func add(_ person: SafetyPerson) {
        Task {
            switch await PlayerProfile.shared.add(person.id) {
            case .friends: addNote = "You and \(person.name) are friends now."
            case .sent: addNote = "Request sent. You'll be friends once \(person.name) accepts."
            default: addNote = PlayerProfile.shared.problem ?? "That didn't work. Try again in a moment."
            }
        }
    }

    private func runBlock(_ person: SafetyPerson) {
        Task {
            if !(await block(person)) { failed = true }
        }
    }

}

/// Before anything goes to the server: what a profile is, and what others will see (#71).
struct MakeProfileView: View {
    @ObservedObject private var profile = PlayerProfile.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    /// Runs before the page closes.
    var onMade: () -> Void = {}
    /// From Home: ranks don't need a profile, and this is the way to them. Closes this page.
    var onRanks: ((LadderView.Tab) -> Void)?

    /// The name they typed themselves before, for games nearby, else a new one.
    @State private var name = NearbyMatch.shared.typedName ?? PlayerName.random()
    @FocusState private var isNaming: Bool
    @State private var findable = true
    @State private var saving = false
    @State private var problem: String?

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Make a Profile", tint: .orange)
                .padding(.top, 24)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Online games and friends need a player profile. No email or password.")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.controlLabel)

                    VStack(alignment: .leading, spacing: 6) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Name")
                                .font(.gameLabel(13))
                                .textCase(.uppercase)
                                .foregroundStyle(theme.mutedText)
                            TextField("", text: $name, prompt: Text("Your name").foregroundStyle(FieldWell.hint))
                                .font(.system(size: 17, weight: .semibold))
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .focused($isNaming)
                                .fieldWell()
                                .onChange(of: name) { _, new in
                                    if new.count > PlayerName.maxLength { name = String(new.prefix(PlayerName.maxLength)) }
                                }
                        }
                        // All of it opens the keyboard, not only the letters.
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { isNaming = true }
                        FindMeByNameRow(isOn: $findable)
                    }
                    .padding(16)
                    .background { GameCard() }

                    GetBackCard(providers: AccountLinks.shared.hasGameCenter ? [.gamecenter, .apple, .google] : [.apple, .google], isBusy: saving) { proof in
                        finish { try await PhonePlayers.shared.getBack(proof) }
                    }

                    if let onRanks {
                        RankCard { onRanks(.rank) }
                            .disabled(saving)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        fact("eye.fill", "Players in your online games see your name, avatar and player ID.")
                        fact("server.rack", "Our server keeps your profile, friends, blocks and who you played with in the last 30 days.")
                        fact("mic.fill", "Voice chat is live and never recorded.")
                        fact("trash.fill", "Delete your profile any time: tap your picture on Home.")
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
                    finish { try await profile.make(name: trimmed, findable: findable) }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .background(theme.sheetFill.ignoresSafeArea())
        .presentationCornerRadius(MenuInk.sheetCorner)
        .interactiveDismissDisabled(saving)
    }

    private func finish(_ work: @escaping () async throws -> Void) {
        problem = nil
        saving = true
        Task {
            do {
                try await work()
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

/// "…", or on a team the player's avatar and name, with Add Friend, Report and Block, for the lobby and the match results. Equal while the player and the
/// friendship are the same, so scores and other lobby updates don't rebuild it while it's
/// open: a rebuilt menu misses taps.
struct PlayerSafetyMenu: View, Equatable {
    let person: SafetyPerson
    let relation: PlayerProfile.Relation
    /// Report and Block are for online games: over Wi‑Fi they're in the room with you.
    let isOnline: Bool
    /// Shows the player instead of "…", with this avatar.
    var showsPlayer = false
    var avatar: String?
    /// With the player: a crown, and more room under the name for a button.
    var isLeader = false
    var tall = false
    /// Opens their profile, from a list of players.
    var onView: ((SafetyPerson) -> Void)?
    let onAdd: (SafetyPerson) -> Void
    let onReport: (SafetyPerson) -> Void
    let onBlock: (SafetyPerson) -> Void
    @Environment(\.appTheme) private var theme

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.person == b.person && a.relation == b.relation && a.isOnline == b.isOnline && a.avatar == b.avatar && a.showsPlayer == b.showsPlayer
            && a.isLeader == b.isLeader && a.tall == b.tall
    }

    var body: some View {
        Menu {
            if let onView {
                Button("View Profile", systemImage: "person.crop.circle") { onView(person) }
            }
            friendButton
            if isOnline {
                Divider()
                Button("Report", systemImage: "exclamationmark.bubble") { onReport(person) }
                Button("Block", systemImage: "hand.raised", role: .destructive) { onBlock(person) }
            }
        } label: {
            if !showsPlayer {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            } else {
                TeamFace(avatar: avatar, name: person.name, isLeader: isLeader, hasMenu: true, tall: tall)
                    .contentShape(Rectangle())
            }
        }
        // Add Friend stays first, Block last, also when it opens upwards.
        .menuOrder(.fixed)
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
            Button("Cancel Friend Request", systemImage: "person.badge.minus") {
                Haptics.ui()
                Task { await PlayerProfile.shared.remove(person.id) }
            }
        case .friends:
            Button("Friends", systemImage: "person.fill.checkmark") {}.disabled(true)
        }
    }
}
