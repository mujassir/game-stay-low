import SwiftUI
import UIKit

/// Five-page illustrated walkthrough. Shown on first launch (with a welcome bonus on
/// the last page) and replayable from How to Play. The last page's button starts the run.
struct TutorialView: View {
    @Environment(\.appTheme) private var theme

    /// Rings shown as a welcome bonus on the last page (first run only); nil hides it.
    var welcomeBonus: Int? = nil
    /// Last page's button label: "Let’s Begin" on first run, "Back" when replayed.
    var finishTitle: String = "Let’s Begin"
    let onSkip: () -> Void
    let onBegin: () -> Void

    @State private var page = 0
    /// The power-up demo playing over the last page.
    @State private var demo: PowerUpDemo?

    private let pages = TutorialPage.all

    private var isLastPage: Bool { page == pages.count - 1 }

    private func advance() {
        withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
    }

    var body: some View {
        ZStack {
            GameBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    if page > 0 {
                        BackButton(label: "Previous page") {
                            withAnimation(.easeInOut(duration: 0.25)) { page -= 1 }
                        }
                    }
                    Spacer()
                    Button {
                        Haptics.ui()
                        onSkip()
                    } label: {
                        Text("Skip")
                            .font(.gameLabel(15))
                            .foregroundStyle(theme.game.onKey)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 15, depth: 5))
                    .opacity(isLastPage ? 0 : 1)
                    .disabled(isLastPage)
                }
                .frame(minHeight: 49)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                GameTitle(text: "How to Play", size: 32, tint: .gold)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                TabView(selection: $page) {
                    ForEach(pages.indices, id: \.self) { index in
                        TutorialPageView(page: pages[index], welcomeBonus: welcomeBonus) { chosen in
                            withAnimation(.easeInOut(duration: 0.25)) { demo = chosen }
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .contentShape(Rectangle())
                // Tap anywhere on a page for the next one; the last page only finishes via its button.
                .onTapGesture {
                    guard !isLastPage else { return }
                    Haptics.ui()
                    advance()
                }

                // Rings for the pages so far.
                HStack(spacing: 7) {
                    ForEach(pages.indices, id: \.self) { index in
                        if index <= page {
                            MenuIcon("home-ring", size: 24)
                        } else {
                            Circle().fill(.white)
                                .overlay { Circle().strokeBorder(MenuInk.line, lineWidth: 3) }
                                .frame(width: 14, height: 14)
                                .frame(width: 24)
                        }
                    }
                }
                .frame(height: 24)
                .animation(.easeOut(duration: 0.2), value: page)
                .padding(.bottom, 14)
                .accessibilityElement()
                .accessibilityLabel("Page \(page + 1) of \(pages.count)")

                MenuButton(title: isLastPage ? finishTitle : "Next", style: .primary, size: 24) {
                    Haptics.ui()
                    if isLastPage {
                        onBegin()
                    } else {
                        advance()
                    }
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
            .accessibilityHidden(demo != nil)

            if let demo {
                PowerUpDemoView(demo: demo) {
                    withAnimation(.easeInOut(duration: 0.25)) { self.demo = nil }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
    }
}

// MARK: - Pages

private struct TutorialPage {
    let title: String
    let body: String
    let art: Art

    enum Art {
        case rise, move, drop, rings, powerUps
    }

    static let all: [TutorialPage] = [
        TutorialPage(
            title: "Stay low",
            body: "Bars rise forever and carry you up with them. Touch the red line at the top or the saw at the bottom and it’s game over.",
            art: .rise
        ),
        TutorialPage(
            title: "Hold to move",
            body: "Hold the left or right half of the screen to roll that way. Let go to stop.",
            art: .move
        ),
        TutorialPage(
            title: "Walk off to drop",
            body: "Roll off the edge of a bar to fall to a lower one. Each landing is +100, or +200 in the green zone.",
            art: .drop
        ),
        TutorialPage(
            title: "Rings and combos",
            body: "Rings are +25 each, and +100 for all 3 or 4 on a bar. Fall past several bars for a combo, double from the lower half. Land safely to keep it.",
            art: .rings
        ),
        TutorialPage(
            title: "Power-ups",
            body: "Use these to get out of trouble and score bigger.",
            art: .powerUps
        )
    ]
}

private struct TutorialPageView: View {
    @Environment(\.appTheme) private var theme
    let page: TutorialPage
    var welcomeBonus: Int? = nil
    var onWatch: (PowerUpDemo) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)

            if page.art == .powerUps {
                PowerUpsArt(onWatch: onWatch)
                VStack(spacing: 6) {
                    words
                    if let welcomeBonus {
                        WelcomeBonusBadge(rings: welcomeBonus, gems: LocalLeaderboard.welcomeBonusGems)
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 24)
            } else {
                // The scene over its words, on one card.
                VStack(spacing: 0) {
                    Group {
                        switch page.art {
                        case .rise: RiseArt()
                        case .move: MoveArt()
                        case .drop: DropArt()
                        case .rings, .powerUps: RingsArt()
                        }
                    }
                    .accessibilityHidden(true)
                    Rectangle().fill(MenuInk.line).frame(height: MenuInk.width)
                    VStack(spacing: 8) { words }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 18)
                }
                .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                .padding(MenuInk.width)
                .background { GameCard(radius: 22) }
                .padding(.horizontal, 16)
                .frame(maxWidth: 420)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var words: some View {
        Text(page.title)
            .font(.gameDisplay(22))
            .foregroundStyle(theme.primaryText)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
        // The welcome bonus takes the text's place.
        if welcomeBonus == nil || page.art != .powerUps {
            Text(page.body)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct WelcomeBonusBadge: View {
    @Environment(\.appTheme) private var theme
    let rings: Int
    let gems: Int

    var body: some View {
        VStack(spacing: 8) {
            Text("Welcome Bonus")
                .font(.gameDisplay(13))
                .textCase(.uppercase)
                .foregroundStyle(theme.primaryText)

            HStack(spacing: 20) {
                HStack(spacing: 8) {
                    MenuIcon("home-ring", size: 28)
                    Text("\(rings)").foregroundStyle(theme.game.gold)
                }
                HStack(spacing: 8) {
                    MenuIcon("home-gem", size: 28)
                    Text("\(gems)").foregroundStyle(theme.game.gem)
                }
            }
            .font(.gameDisplay(24))
            .monospacedDigit()
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .background { GameCard(outline: Color(hex: 0xF7B500)) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Welcome bonus, \(rings) rings and \(gems) gems")
    }
}

// MARK: - Illustrations

/// The ball's colour, as in the game: orange at every height.
private enum BallTint {
    static let orange = BallStyle.orange
}

/// Mini playfield: a 260×190 canvas, drawn to the width it gets.
private struct Playfield<Content: View>: View {
    @Environment(\.appTheme) private var theme
    var showsGreenZone = false
    @ViewBuilder let content: (PlayfieldColors) -> Content

    private static var size: CGSize { CGSize(width: 260, height: 190) }

    var body: some View {
        GeometryReader { geo in
            scene
                .scaleEffect(geo.size.width / Self.size.width, anchor: .topLeading)
        }
        .aspectRatio(Self.size, contentMode: .fit)
    }

    private var scene: some View {
        let colors = PlayfieldColors()
        return ZStack(alignment: .topLeading) {
            colors.background
            if showsGreenZone {
                colors.green.opacity(0.18)
                    .frame(height: Self.size.height * 0.36)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            LinearGradient(colors: [colors.danger.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 40)
            content(colors)
            colors.danger
                .frame(height: 11)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }
}

/// The lesson's place is always a sunny day.
private struct PlayfieldColors {
    let background = LinearGradient(colors: [Color(hex: 0xA9E6FF), Color(hex: 0xDDF6FF)], startPoint: .top, endPoint: .bottom)
    let ink = MenuInk.text
    let green = Color(hex: 0x2C8A2A)
    let danger = Color(hex: 0xFF4D57)
}

/// Positions a view by its center within the playfield.
private extension View {
    func at(_ x: CGFloat, _ y: CGFloat) -> some View {
        position(x: x, y: y)
    }
}

/// Pill bar with the in-game shadow. Its ball sits 18 points above its center.
private struct Bar: View {
    let color: Color
    var width: CGFloat = 90
    var strength: Double = 1
    var body: some View {
        MenuBox(fill: Color(hex: 0x8CC6E4), edge: Color(hex: 0x5E9FC4), radius: 6.5, depth: 2.5, shine: 0)
            .frame(width: width, height: 13)
            .opacity(strength)
    }
}

private struct Ball: View {
    let tint: UIColor
    var body: some View {
        MenuIcon("ball", size: 25)
    }
}

/// Streaks above a falling ball, as on the app icon.
private struct FallStreaks: View {
    let color: Color
    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            Capsule().frame(width: 3, height: 14)
            Capsule().frame(width: 3, height: 22).padding(.bottom, 5)
            Capsule().frame(width: 3, height: 14)
        }
        .foregroundStyle(color)
    }
}

private struct ScoreTag: View {
    let text: String
    let color: Color
    var size: CGFloat = 14
    var body: some View {
        Text(text)
            .font(.gameDisplay(size))
            .foregroundStyle(color)
            .fixedSize()
    }
}

private struct RiseArt: View {
    // Drawn once. Its lower edge sits under the frame.
    private static let saw = SawStyle.stripImage(width: 260, height: 28)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lift = false

    var body: some View {
        Playfield { c in
            ZStack {
                Group {
                    Bar(color: c.ink, width: 80, strength: 0.35).at(64, 82)
                    Bar(color: c.ink, width: 86, strength: 0.6).at(188, 118)
                    Bar(color: c.ink, width: 112).at(100, 156)
                    Ball(tint: BallTint.orange).at(100, 138)
                }
                .offset(y: lift ? -16 : 0)
                .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: lift)

                ForEach([60, 130, 200], id: \.self) { x in
                    Image(systemName: "chevron.up")
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(c.danger.opacity(0.5))
                        .at(CGFloat(x), 48)
                }
                Text("Don’t touch")
                    .font(.gameLabel(11))
                    .textCase(.uppercase)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(c.danger) }
                    .at(130, 27)

                Image(uiImage: Self.saw)
                    .at(130, 176)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            lift = true
        }
    }
}

private struct MoveArt: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var right = false

    var body: some View {
        Playfield { c in
            ZStack {
                HStack(spacing: 0) {
                    theme.game.accent.opacity(right ? 0 : 0.28)
                    theme.game.accent.opacity(right ? 0.28 : 0)
                }
                Capsule()
                    .fill(c.ink.opacity(0.18))
                    .frame(width: 2, height: 110)
                    .at(130, 78)

                HoldHand(label: "Left", mirrored: false, pressed: !right, ink: theme.game.text)
                    .at(68, 72)
                HoldHand(label: "Right", mirrored: true, pressed: right, ink: theme.game.text)
                    .at(192, 72)

                Bar(color: c.ink, width: 190).at(130, 164)
                Ball(tint: BallTint.orange).at(right ? 178 : 82, 146)
                Image(systemName: "arrow.left")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(theme.game.accentInk.opacity(right ? 0 : 1))
                    .at(54, 146)
                Image(systemName: "arrow.right")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(theme.game.accentInk.opacity(right ? 1 : 0))
                    .at(206, 146)
            }
            .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: right)
        }
        .onAppear {
            guard !reduceMotion else { return }
            right = true
        }
    }
}

/// One thumb per screen half; the pressed one is solid with a touch ripple.
private struct HoldHand: View {
    let label: String
    let mirrored: Bool
    let pressed: Bool
    let ink: Color

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(ink.opacity(pressed ? 0.14 : 0))
                    .frame(width: 46, height: 46)
                    .offset(x: mirrored ? 6 : -6, y: -8)
                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: 30))
                    .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                    .foregroundStyle(ink.opacity(pressed ? 1 : 0.25))
                    .scaleEffect(pressed ? 0.9 : 1)
            }
            Text(label)
                .font(.gameLabel(12))
                .textCase(.uppercase)
                .foregroundStyle(ink.opacity(pressed ? 1 : 0.45))
        }
    }
}

private struct DropArt: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fallen = false

    var body: some View {
        Playfield(showsGreenZone: true) { c in
            ZStack {
                Bar(color: c.ink, width: 110, strength: 0.6).at(78, 76)
                Bar(color: c.ink, width: 120).at(162, 166)

                Circle()
                    .stroke(c.ink.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    .frame(width: 22, height: 22)
                    .at(112, 58)
                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(c.ink.opacity(0.4))
                    .at(134, 58)

                ZStack {
                    FallStreaks(color: c.ink.opacity(0.25))
                        .offset(y: -30)
                        .opacity(fallen ? 0 : 1)
                    Ball(tint: BallTint.orange).opacity(fallen ? 0 : 1)
                    Ball(tint: BallTint.orange).opacity(fallen ? 1 : 0)
                }
                .at(162, fallen ? 148 : 76)

                ScoreTag(text: "+100", color: c.ink.opacity(0.6)).at(48, 54)
                ScoreTag(text: "+200", color: c.green, size: 18)
                    .at(216, 140)
                    .opacity(fallen ? 1 : 0)
            }
            .animation(.easeIn(duration: 0.9).delay(0.3).repeatForever(autoreverses: false), value: fallen)
        }
        .onAppear {
            guard !reduceMotion else { return }
            fallen = true
        }
    }
}

private struct RingsArt: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        Playfield { c in
            ZStack {
                Bar(color: c.ink, width: 74, strength: 0.35).at(202, 58)
                Bar(color: c.ink, width: 74, strength: 0.35).at(58, 92)
                Bar(color: c.ink, width: 74, strength: 0.35).at(202, 126)

                FallStreaks(color: c.ink.opacity(0.25)).at(130, 70)
                ScoreTag(text: "3x Combo", color: c.green, size: 16).at(130, 110)
                Bar(color: c.ink, width: 170).at(130, 168)
                Ball(tint: BallTint.orange).at(130, 150)
                ForEach(0..<2, id: \.self) { i in
                    MenuIcon("home-ring", size: 18).at(72 + CGFloat(i) * 24, 148)
                    MenuIcon("home-ring", size: 18).at(164 + CGFloat(i) * 24, 148)
                }
                ScoreTag(text: "+25", color: theme.game.gold).at(230, 148)
            }
        }
    }
}

private struct PowerUpsArt: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    let onWatch: (PowerUpDemo) -> Void

    // Drawn once: a new image on every update would cross-fade.
    private static let magnet = MagnetStyle.makeImage(side: 40)
    private static let slowdown = SlowdownStyle.makeImage(side: 60)
    private static let burstInk = Color(red: 0.62, green: 0.26, blue: 0)
    private static func gradient(_ top: Color, _ bottom: Color) -> AnyShapeStyle {
        AnyShapeStyle(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
    }

    var body: some View {
        Grid(horizontalSpacing: 14, verticalSpacing: 30) {
            GridRow {
                PowerUpTile(
                    title: "Burst",
                    onTap: { onWatch(.burst) },
                    detail: "Fill it with rings, tap to clear every bar.",
                    tag: "Button",
                    tint: Color(red: 0.95, green: 0.48, blue: 0.02),
                    edge: Color(red: 0.70, green: 0.34, blue: 0),
                    fill: Self.gradient(Color(red: 1.0, green: 0.90, blue: 0.36), Color(red: 1.0, green: 0.56, blue: 0.06))
                ) {
                    BurstShape().fill(.white)
                        .shadow(color: Self.burstInk.opacity(0.7), radius: 0, y: 2)
                        .frame(width: 32, height: 32)
                        .scaleEffect(pulse ? 1.15 : 0.95)
                }
                PowerUpTile(
                    title: "2×",
                    onTap: { onWatch(.doubleSpeed) },
                    detail: "Faster rise. Double points down low.",
                    tag: "Button",
                    tint: theme.game.accentInk,
                    edge: theme.game.accentEdge,
                    fill: AnyShapeStyle(theme.game.accent)
                ) {
                    VStack(spacing: 0) {
                        Image(systemName: "forward.fill").font(.system(size: 15, weight: .black))
                            .offset(x: pulse ? 3 : -2)
                        Text("2×").font(.gameLabel(18))
                    }
                    .foregroundStyle(theme.game.onAccent)
                }
            }
            GridRow {
                PowerUpTile(
                    title: "Magnet",
                    onTap: { onWatch(.magnet) },
                    detail: "Pulls in all rings above the ball.",
                    tag: "From level 3",
                    tint: Color(uiColor: MagnetStyle.red),
                    edge: Color(red: 0.62, green: 0.08, blue: 0.10),
                    fill: Self.gradient(Color(red: 1.0, green: 0.80, blue: 0.78), Color(red: 0.98, green: 0.60, blue: 0.58))
                ) {
                    Image(uiImage: Self.magnet).resizable().frame(width: 38, height: 38)
                        .rotationEffect(.degrees(pulse ? 10 : -10))
                }
                PowerUpTile(
                    title: "Slowdown",
                    onTap: { onWatch(.slowdown) },
                    detail: "Slows the game for 10 seconds.",
                    tag: "From level 10",
                    tint: Color(uiColor: SlowdownStyle.cyanDeep),
                    edge: Color(uiColor: SlowdownStyle.cyanDeep),
                    fill: AnyShapeStyle(Color(uiColor: SlowdownStyle.cyan))
                ) {
                    Image(uiImage: Self.slowdown).resizable().frame(width: 52, height: 52)
                        .offset(x: pulse ? 1.5 : -1.5)
                }
            }
        }
        .frame(maxWidth: 350)
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// Raised tile with the power-up's round key standing out of the top.
private struct PowerUpTile<Icon: View>: View {
    @Environment(\.appTheme) private var theme
    let title: String
    let onTap: () -> Void
    let detail: String
    let tag: String
    let tint: Color
    let edge: Color
    let fill: AnyShapeStyle
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        Button {
            Haptics.ui()
            onTap()
        } label: {
            tile
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(tag). \(detail)")
        .accessibilityHint("Plays a short demo.")
        .accessibilityAddTraits(.isButton)
    }

    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 4) {
            icon()
                .frame(width: 58, height: 58)
                .background {
                    Circle().fill(fill)
                        .overlay { Circle().strokeBorder(MenuInk.line, lineWidth: 3) }
                        .background { Circle().fill(edge).overlay { Circle().strokeBorder(MenuInk.line, lineWidth: 3) }.offset(y: 4) }
                }
                .padding(.bottom, 6)
                .padding(.top, -20)
            Text(title)
                .font(.gameDisplay(15))
                .textCase(.uppercase)
                .foregroundStyle(theme.game.text)
            Text(tag)
                .font(.gameLabel(10))
                .textCase(.uppercase)
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background { Capsule().fill(tint.opacity(0.12)) }
            Text(detail)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.game.softText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 140)
        .background { GameCard(radius: 18) }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(tint)
                .padding(8)
        }
        .contentShape(shape)
    }
}

#Preview {
    TutorialView(onSkip: {}, onBegin: {})
        .environment(\.appTheme, .dark)
}
