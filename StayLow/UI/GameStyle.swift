import SwiftUI
import UIKit

// Arcade look of the menus: palette, fonts, raised keys, tiles and bank pills.

struct GamePalette {
    let canvas: Color
    let text: Color
    let softText: Color
    /// Lime Play key and its darker lip.
    let accent: Color
    let accentEdge: Color
    let onAccent: Color
    /// Lime for small icons, deep enough to read on the tile.
    let accentInk: Color
    /// Neutral tile face and lip.
    let key: Color
    let keyEdge: Color
    /// Face of a big button that can't be tapped yet.
    let keyOff: Color
    let gold: Color
    let gem: Color
    let flame: Color
    let sky: Color
    let glow: Color
    /// Cards. The menus' stay apart from their white keys at night.
    var card: Color?
    var cardEdge: Color?
    /// Words on a neutral key, when they aren't `text`.
    var keyText: Color?

    var onKey: Color { keyText ?? text }

    static let dark = GamePalette(
        canvas: Color(red: 0.043, green: 0.035, blue: 0.125),
        text: .white,
        softText: Color(red: 0.765, green: 0.741, blue: 0.910),
        accent: Color(red: 0.549, green: 1.0, blue: 0.149),
        accentEdge: Color(red: 0.298, green: 0.604, blue: 0.047),
        onAccent: Color(red: 0.063, green: 0.133, blue: 0.039),
        accentInk: Color(red: 0.549, green: 1.0, blue: 0.149),
        key: Color(red: 0.165, green: 0.141, blue: 0.349),
        keyEdge: Color(red: 0.094, green: 0.078, blue: 0.216),
        keyOff: Color(red: 0.130, green: 0.110, blue: 0.285),
        gold: Color(red: 1.0, green: 0.84, blue: 0.18),
        gem: Color(red: 0.796, green: 0.510, blue: 1.0),
        flame: Color(red: 1.0, green: 0.541, blue: 0.169),
        sky: Color(red: 0.310, green: 0.784, blue: 1.0),
        glow: Color(red: 0.357, green: 0.231, blue: 1.0)
    )

    static let light = GamePalette(
        canvas: Color(red: 0.949, green: 0.941, blue: 0.984),
        text: Color(red: 0.106, green: 0.078, blue: 0.251),
        softText: Color(red: 0.267, green: 0.231, blue: 0.439),
        accent: Color(red: 0.482, green: 0.878, blue: 0.118),
        accentEdge: Color(red: 0.271, green: 0.553, blue: 0.031),
        onAccent: Color(red: 0.063, green: 0.133, blue: 0.039),
        accentInk: Color(red: 0.231, green: 0.510, blue: 0.024),
        key: .white,
        keyEdge: Color(red: 0.776, green: 0.749, blue: 0.902),
        keyOff: Color(red: 0.882, green: 0.863, blue: 0.949),
        gold: Color(red: 0.580, green: 0.376, blue: 0.0),
        gem: Color(red: 0.541, green: 0.122, blue: 0.839),
        flame: Color(red: 0.851, green: 0.353, blue: 0.020),
        sky: Color(red: 0.043, green: 0.471, blue: 0.722),
        glow: Color(red: 0.725, green: 0.651, blue: 1.0)
    )

    static let menuDay = GamePalette(
        canvas: Color(hex: 0x8FE0FF),
        text: Color(hex: 0x1B1440), softText: Color(hex: 0x3A3456),
        accent: Color(hex: 0xFFD21F), accentEdge: Color(hex: 0xB87700), onAccent: Color(hex: 0x1B1440),
        accentInk: Color(hex: 0x2C7A12),
        key: Color(hex: 0xF1F5FD), keyEdge: Color(hex: 0xA3B2CE), keyOff: Color(hex: 0xE3E9F2),
        gold: Color(hex: 0x8F5B00), gem: Color(hex: 0x8A1FD6), flame: Color(hex: 0xC24E00), sky: Color(hex: 0x0B6CA6),
        glow: .white,
        card: .white, cardEdge: Color(hex: 0xDCE6F2)
    )

    static let menuNight = GamePalette(
        canvas: Color(hex: 0x121A52),
        text: .white, softText: Color(hex: 0xE4E8FF),
        accent: Color(hex: 0xFFD21F), accentEdge: Color(hex: 0xB87700), onAccent: Color(hex: 0x1B1440),
        accentInk: Color(hex: 0x8CEB5C),
        key: Color(hex: 0xF1F5FD), keyEdge: Color(hex: 0xA3B2CE), keyOff: Color(hex: 0xC3CDDD),
        gold: Color(hex: 0xFFD62E), gem: Color(hex: 0xDDB0FF), flame: Color(hex: 0xFFA15C), sky: Color(hex: 0x7FD4FF),
        glow: Color(hex: 0x2C3F96),
        card: Color(hex: 0x26317D), cardEdge: Color(hex: 0x3D4A9E), keyText: Color(hex: 0x1B1440)
    )

    static func resolve(isLight: Bool) -> GamePalette {
        isLight ? .light : .dark
    }
}

extension Font {
    /// Wide, heavy system face for the logo, titles and buttons.
    static func gameDisplay(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black).width(.expanded)
    }

    /// Tile labels and counters.
    static func gameLabel(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy)
    }
}

extension AppTheme {
    var game: GamePalette {
        isOutlined ? (isLight ? .menuDay : .menuNight) : .resolve(isLight: isLight)
    }
}

extension UIFont {
    /// SpriteKit counterpart of `Font.gameDisplay`.
    static func gameDisplay(_ size: CGFloat) -> UIFont {
        .systemFont(ofSize: size, weight: .black, width: .expanded)
    }
}

/// Raised arcade key: the face sinks into a solid lip when pressed.
/// In the menus it has their white rim.
struct GameKeyStyle: ButtonStyle {
    let fill: Color
    let edge: Color
    var radius: CGFloat = 18
    var depth: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        Key(configuration: configuration, fill: fill, edge: edge, radius: radius, depth: depth)
    }

    private struct Key: View {
        @Environment(\.appTheme) private var theme
        let configuration: Configuration
        let fill: Color
        let edge: Color
        let radius: CGFloat
        let depth: CGFloat

        var body: some View {
            if theme.isOutlined {
                configuration.label
                    .offset(y: configuration.isPressed ? depth - 1 : 0)
                    .padding(.bottom, depth)
                    .background {
                        MenuBox(fill: fill, edge: edge, radius: radius, depth: depth, isPressed: configuration.isPressed, isKey: true)
                    }
                    .compositingGroup()
                    .contentShape(Rectangle())
                    .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            } else {
                plain
            }
        }

        private var plain: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return configuration.label
            .background { shape.fill(fill) }
            .offset(y: configuration.isPressed ? depth : 0)
            .background { shape.fill(edge).offset(y: depth) }
            .padding(.bottom, depth)
            // Fade face and lip as one when a caller dims a disabled key.
            .compositingGroup()
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
        }
    }
}

/// Icon over a label.
struct GameTile: View {
    let palette: GamePalette
    let title: String
    let icon: String
    let tint: Color
    var height: CGFloat = 92
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: height * 0.3, weight: .heavy))
                    .foregroundStyle(tint)
                    .frame(height: height * 0.34)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.gameLabel(13))
                    .textCase(.uppercase)
                    .foregroundStyle(palette.onKey)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: height)
        }
        .buttonStyle(GameKeyStyle(fill: palette.key, edge: palette.keyEdge))
    }
}

/// Ring and gem banks in capsules.
struct BankPills: View {
    @Environment(\.appTheme) private var theme

    let rings: Int
    let gems: Int
    /// Change to pop the ring or gem pill, as a reward lands in it.
    var ringsBump = 0
    var gemsBump = 0
    /// Reports the pills' centers in this coordinate space, for rewards to fly to.
    var space: String?
    var onCenters: ((_ rings: CGPoint, _ gems: CGPoint) -> Void)?

    @State private var ringCenter: CGPoint = .zero
    @State private var gemCenter: CGPoint = .zero

    var body: some View {
        HStack(spacing: 10) {
            pill(ringIcon, rings, theme.game.gold, "Rings", bump: ringsBump) {
                ringCenter = $0
                onCenters?(ringCenter, gemCenter)
            }
            pill(gemIcon, gems, theme.game.gem, "Gems", bump: gemsBump) {
                gemCenter = $0
                onCenters?(ringCenter, gemCenter)
            }
        }
    }

    private var pillFill: Color {
        theme.isOutlined ? (theme.isLight ? .white : Color(hex: 0x1B1440)) : theme.game.key
    }

    @ViewBuilder
    private var ringIcon: some View {
        if theme.isOutlined { Image("home-ring").resizable().frame(width: 22, height: 22) } else { RingStyle.Icon(size: 18) }
    }

    @ViewBuilder
    private var gemIcon: some View {
        if theme.isOutlined { Image("home-gem").resizable().frame(width: 22, height: 22) } else { GemStyle.Icon(size: 19) }
    }

    private func pill(
        _ icon: some View, _ count: Int, _ tint: Color, _ name: String,
        bump: Int, onCenter: @escaping (CGPoint) -> Void
    ) -> some View {
        HStack(spacing: 7) {
            icon
            Text(count.formatted())
                .font(.gameLabel(16))
                .monospacedDigit()
                .foregroundStyle(theme.isOutlined ? theme.game.text : tint)
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText(value: Double(count)))
                .animation(.snappy(duration: 0.25), value: count)
        }
        .padding(.horizontal, theme.isOutlined ? 11 : 14)
        .frame(minHeight: theme.isOutlined ? 36 : 38)
        .background {
            if theme.isOutlined {
                MenuBox(fill: pillFill, edge: theme.game.keyEdge, radius: 20, depth: 3, shine: 0, isKey: true, rim: theme.cardRim).padding(.bottom, -3)
            } else {
                Capsule().fill(pillFill)
            }
        }
        .keyframeAnimator(initialValue: CGFloat(1), trigger: bump) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            CubicKeyframe(1.16, duration: 0.07)
            CubicKeyframe(1, duration: 0.22)
        }
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: space.map { .named($0) } ?? .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center in
            if space != nil { onCenter(center) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(count)")
    }
}

/// The menus: Home's place, standing still. Elsewhere a solid canvas with a soft violet glow.
struct GameBackdrop: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        if theme.isOutlined {
            Canvas { context, size in
                let place = HomePlace(colors: theme.isLight ? .day : .night)
                place.draw(context, size)
            }
            .accessibilityHidden(true)
        } else {
            glow
        }
    }

    private var glow: some View {
        ZStack {
            theme.game.canvas
            RadialGradient(
                colors: [theme.game.glow.opacity(0.4), .clear],
                center: UnitPoint(x: 0.5, y: 0.26),
                startRadius: 10,
                endRadius: 360
            )
        }
    }
}

/// Page or popup heading.
struct GameTitle: View {
    @Environment(\.appTheme) private var theme

    let text: String
    var size: CGFloat = 30
    var color: Color?
    /// Its colors in the menus, where titles are raised letters.
    var tint: TitleTint = .blue

    var body: some View {
        if theme.isOutlined {
            RaisedTitle(text: text, size: size, tint: tint)
        } else {
            plain
        }
    }

    private var plain: some View {
        Text(text)
            .font(.gameDisplay(size))
            .textCase(.uppercase)
            .foregroundStyle(color ?? theme.game.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Back at the top left of every menu page.
struct BackButton: View {
    @Environment(\.appTheme) private var theme

    var label = "Back"
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(theme.game.onKey)
                .frame(width: 48, height: 44)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 15, depth: 5))
        .accessibilityLabel(label)
    }
}

/// The top of a menu page: Back, what goes at the right (the bank, or a "…" key), and the title below.
struct PageHeader<Trailing: View>: View {
    let title: String
    let tint: TitleTint
    let backLabel: String
    let onBack: () -> Void
    let trailing: Trailing

    init(
        title: String, tint: TitleTint, backLabel: String = "Back",
        onBack: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.tint = tint
        self.backLabel = backLabel
        self.onBack = onBack
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                BackButton(label: backLabel, action: onBack)
                Spacer(minLength: 0)
                trailing
            }
            .frame(minHeight: 49)
            GameTitle(text: title, size: 33, tint: tint)
        }
    }
}

/// Tab or option chip.
struct GameChip: View {
    @Environment(\.appTheme) private var theme

    let text: String
    let selected: Bool
    var size: CGFloat = 14
    var height: CGFloat = 44
    /// The chosen chip's colors in the menus: yellow, or the page's own.
    var picked: (fill: Color, edge: Color, text: Color)?

    /// Depth of the key's bottom edge.
    private static let lip: CGFloat = 3

    var body: some View {
        if theme.isOutlined {
            Text(text)
                .font(.gameLabel(size))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(.horizontal, 7)
                .foregroundStyle(selected ? picked?.text ?? theme.game.onAccent : theme.game.onKey)
                .frame(maxWidth: .infinity, minHeight: height)
                .padding(.bottom, 4)
                .background {
                    MenuBox(
                        fill: selected ? picked?.fill ?? theme.game.accent : theme.game.key,
                        edge: selected ? picked?.edge ?? theme.game.accentEdge : theme.game.keyEdge,
                        radius: 13, depth: 4, isKey: true
                    )
                }
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.15), value: selected)
        } else {
            plain
        }
    }

    private var plain: some View {
        Text(text)
            .font(.gameLabel(size))
            .textCase(.uppercase)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 4)
            .foregroundStyle(selected ? theme.appearanceSelectedText : theme.game.text)
            .frame(maxWidth: .infinity, minHeight: height - Self.lip)
            .background {
                // A raised key, like the menu buttons, so unselected chips still read as buttons.
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                ZStack {
                    shape
                        .fill(selected ? theme.game.accentEdge : theme.game.keyEdge)
                        .offset(y: Self.lip)
                    shape
                        .fill(selected ? theme.appearanceSelectedFill : theme.game.key)
                        .overlay {
                            shape.strokeBorder(selected ? Color.clear : theme.game.keyEdge, lineWidth: 1.5)
                        }
                }
            }
            .padding(.bottom, Self.lip)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.15), value: selected)
    }
}

/// Card behind a list, row or stat; an optional outline marks it as active.
struct GameCard: View {
    @Environment(\.appTheme) private var theme

    var radius: CGFloat = 18
    var outline: Color = .clear

    var body: some View {
        if theme.isOutlined {
            // The lip hangs below, so what's on the card keeps its padding.
            MenuBox(
                fill: theme.game.card ?? theme.game.key,
                edge: outline == .clear ? theme.game.cardEdge ?? theme.game.keyEdge : outline,
                radius: radius + 4, depth: 5, shine: 0, rim: theme.cardRim
            )
            .padding(.bottom, -5)
        } else {
            plain
        }
    }

    private var plain: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(theme.game.key)
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(outline, lineWidth: 2)
            }
    }
}

struct GameProgressBar: View {
    @Environment(\.appTheme) private var theme

    let fraction: CGFloat
    let color: Color

    var body: some View {
        if theme.isOutlined {
            BallTrack(fraction: fraction, ball: 19)
                .accessibilityHidden(true)
        } else {
            plain
        }
    }

    private var plain: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.divider)
                Capsule()
                    .fill(color)
                    .frame(width: geo.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}
