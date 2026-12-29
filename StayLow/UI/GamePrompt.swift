import SwiftUI

/// A question in the game's own look, where iOS would show an alert: spending gems, something that
/// can't be undone, a word to type, one of a few to pick, or only OK. Shown with `gamePrompt`.
struct GamePrompt {
    enum Role {
        case plain, main, danger
    }

    struct Choice: Identifiable {
        let title: String
        var role = Role.plain
        /// A price, shown after the title with a gem.
        var gems: Int?
        /// With a symbol when it's one of the rows to pick from.
        var symbol: String?
        let action: () -> Void

        var id: String { title }

        init(_ title: String, role: Role = .plain, gems: Int? = nil, symbol: String? = nil, action: @escaping () -> Void = {}) {
            self.title = title
            self.role = role
            self.gems = gems
            self.symbol = symbol
            self.action = action
        }

        /// Read by VoiceOver.
        var spoken: String { gems.map { "\(title) for \($0) gem\($0 == 1 ? "" : "s")" } ?? title }
    }

    enum Art {
        case symbol(String, Color)
        case gem
    }

    struct Field {
        let text: Binding<String>
        let placeholder: String
        /// A room code: capitals, as it's written.
        var isCode = false
    }

    var art: Art?
    let title: String
    var message: String?
    /// The gems the player has, with the price: shown as before and after.
    var balance: (have: Int, price: Int)?
    var field: Field?
    /// Rows to pick one from, above the keys.
    var options: [Choice] = []
    /// The keys, side by side: the one that changes nothing first.
    var choices: [Choice]

    /// One key that only closes it.
    static func note(_ title: String, _ message: String, art: Art? = nil, onClose: @escaping () -> Void = {}) -> GamePrompt {
        GamePrompt(art: art, title: title, message: message, choices: [Choice("OK", role: .main, action: onClose)])
    }

    /// What's left after buying. Never below nothing: the buying itself refuses.
    static func left(have: Int, price: Int) -> Int { max(0, have - price) }
}

extension View {
    /// Asks while `item` is set, and clears it when a key is tapped, before the key's action runs.
    func gamePrompt<Item>(_ item: Binding<Item?>, prompt: @escaping (Item) -> GamePrompt) -> some View {
        modifier(GamePromptCover(item: item, prompt: prompt))
    }

    func gamePrompt(isPresented: Binding<Bool>, prompt: @escaping () -> GamePrompt) -> some View {
        gamePrompt(Binding<Bool?>(get: { isPresented.wrappedValue ? true : nil }, set: { if $0 == nil { isPresented.wrappedValue = false } })) { _ in prompt() }
    }
}

/// Over everything, sheets too, without iOS's slide: the card comes in by itself.
private struct GamePromptCover<Item>: ViewModifier {
    @Binding var item: Item?
    let prompt: (Item) -> GamePrompt

    @Environment(\.appTheme) private var theme
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .onChange(of: item != nil, initial: true) { _, asks in
                guard asks != isShown else { return }
                var plain = Transaction()
                plain.disablesAnimations = true
                withTransaction(plain) { isShown = asks }
            }
            .fullScreenCover(isPresented: $isShown, onDismiss: { item = nil }) {
                Group {
                    if let item {
                        GamePromptView(prompt: prompt(item)) { self.item = nil }
                    }
                }
                .environment(\.appTheme, theme)
                .presentationBackground(.clear)
            }
    }
}

private struct GamePromptView: View {
    let prompt: GamePrompt
    let close: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false
    @FocusState private var typing: Bool

    private static let danger = (fill: Color(hex: 0xF04B50), edge: Color(hex: 0x841019))

    var body: some View {
        ZStack {
            Color.black.opacity(isIn ? 0.5 : 0)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            card
                .frame(maxWidth: 340)
                .padding(.horizontal, 28)
                .scaleEffect(isIn || reduceMotion ? 1 : 0.9)
                .opacity(isIn ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { isIn = true }
            if prompt.field != nil { typing = true }
        }
    }

    private var card: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                if let art = prompt.art {
                    picture(art)
                        .padding(.bottom, 4)
                        .accessibilityHidden(true)
                }
                Text(prompt.title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(theme.controlLabel)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let balance = prompt.balance { self.balance(balance.have, balance.price) }
                if let message = prompt.message, !message.isEmpty {
                    Text(message)
                        .font(.system(size: 15, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(theme.mutedText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let field = prompt.field { self.field(field) }
            if !prompt.options.isEmpty {
                VStack(spacing: 8) {
                    ForEach(prompt.options) { option($0) }
                }
            }
            HStack(spacing: 10) {
                ForEach(prompt.choices) { key($0) }
            }
        }
        .padding(20)
        .background { GameCard(radius: 22) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            // The first key changes nothing.
            if let first = prompt.choices.first { tap(first) }
        }
    }

    @ViewBuilder
    private func picture(_ art: GamePrompt.Art) -> some View {
        switch art {
        case let .symbol(name, color):
            Image(systemName: name)
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background {
                    // A round key in its colour, with a darker lip.
                    ZStack {
                        Circle().fill(color).overlay { Circle().fill(.black.opacity(0.3)) }.offset(y: 4)
                        Circle().fill(color)
                    }
                }
                .padding(.bottom, 4)
        case .gem:
            MenuIcon("home-gem", size: 60)
        }
    }

    /// The gems now, and after.
    private func balance(_ have: Int, _ price: Int) -> some View {
        let left = GamePrompt.left(have: have, price: price)
        return HStack(spacing: 8) {
            gems(have)
            Image(systemName: "arrow.right")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(theme.mutedText)
            gems(left)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("You have \(have) gem\(have == 1 ? "" : "s"). \(left) left after.")
    }

    private func gems(_ count: Int) -> some View {
        HStack(spacing: 5) {
            MenuIcon("home-gem", size: 20)
            Text(count.formatted())
                .font(.gameLabel(15))
                .monospacedDigit()
                .foregroundStyle(HomeColors.ink)
        }
        .padding(.leading, 7)
        .padding(.trailing, 11)
        .frame(height: 28)
        .background { MenuBox(fill: .white, edge: Color(hex: 0xA3B2CE), radius: 14, depth: 3, shine: 0, isKey: true, rim: .white).padding(.bottom, -3) }
    }

    private func field(_ field: GamePrompt.Field) -> some View {
        TextField("", text: field.text, prompt: Text(field.placeholder).foregroundStyle(theme.mutedText))
            .font(.system(size: field.isCode ? 22 : 18, weight: .semibold, design: field.isCode ? .rounded : .default))
            .tracking(field.isCode ? 2 : 0)
            .multilineTextAlignment(.center)
            .foregroundStyle(HomeColors.ink)
            .textInputAutocapitalization(field.isCode ? .characters : .words)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .focused($typing)
            .tint(theme.cursor)
            .onSubmit {
                if let main = prompt.choices.first(where: { $0.role == .main }) { tap(main) }
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(.white)
                    .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: 0xA3B2CE), lineWidth: 2) }
            }
            .accessibilityLabel(field.placeholder)
    }

    private func option(_ choice: GamePrompt.Choice) -> some View {
        Button {
            tap(choice)
        } label: {
            HStack(spacing: 10) {
                if let symbol = choice.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Self.danger.fill)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                }
                Text(choice.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.game.onKey)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 12, depth: 3))
    }

    private func key(_ choice: GamePrompt.Choice) -> some View {
        let fill: Color, edge: Color, text: Color
        switch choice.role {
        case .plain: (fill, edge, text) = (theme.game.key, theme.game.keyEdge, theme.game.onKey)
        case .main: (fill, edge, text) = (theme.game.accent, theme.game.accentEdge, theme.game.onAccent)
        case .danger: (fill, edge, text) = (Self.danger.fill, Self.danger.edge, .white)
        }
        return Button {
            tap(choice)
        } label: {
            HStack(spacing: 5) {
                Text(choice.title)
                    .font(.gameLabel(15))
                    .tracking(0.3)
                    .textCase(.uppercase)
                if let gems = choice.gems {
                    MenuIcon("home-gem", size: 20)
                    Text(gems.formatted())
                        .font(.gameLabel(15))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(GameKeyStyle(fill: fill, edge: edge, radius: 14, depth: 4))
        .accessibilityLabel(choice.spoken)
    }

    /// Closed first, as an alert is: the action may ask the next thing.
    private func tap(_ choice: GamePrompt.Choice) {
        Haptics.ui()
        typing = false
        close()
        choice.action()
    }
}
