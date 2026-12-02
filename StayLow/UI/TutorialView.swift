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

    private let pages = TutorialPage.all

    private var isLastPage: Bool { page == pages.count - 1 }

    private func advance() {
        withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
    }

    var body: some View {
        ZStack {
            theme.canvas
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("\(page + 1) / \(pages.count)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(theme.mutedText)
                    Spacer()
                    Button {
                        Haptics.ui()
                        onSkip()
                    } label: {
                        Text("Skip")
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .tracking(2)
                            .textCase(.uppercase)
                            .foregroundStyle(theme.softText)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(isLastPage ? 0 : 1)
                    .disabled(isLastPage)
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)

                TabView(selection: $page) {
                    ForEach(pages.indices, id: \.self) { index in
                        TutorialPageView(page: pages[index], welcomeBonus: welcomeBonus)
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

                HStack(spacing: 8) {
                    ForEach(pages.indices, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? theme.primaryText : theme.dimText.opacity(0.5))
                            .frame(width: index == page ? 20 : 7, height: 7)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: page)
                .padding(.bottom, 20)
                .accessibilityHidden(true)

                MenuButton(title: isLastPage ? finishTitle : "Next", style: .primary) {
                    Haptics.ui()
                    if isLastPage {
                        onBegin()
                    } else {
                        advance()
                    }
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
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
            body: "Bars rise forever and carry you up with them. Touch the red line at the top and it’s game over.",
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
            body: "Rings on bars are +25 each. Fall past several bars at once for a 2× to 6× combo. It only counts if you land safely.",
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

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)

            Group {
                switch page.art {
                case .rise: RiseArt()
                case .move: MoveArt()
                case .drop: DropArt()
                case .rings: RingsArt()
                case .powerUps: PowerUpsArt()
                }
            }
            .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text(page.title)
                    .font(.system(size: 26, weight: .semibold, design: .monospaced))
                    .tracking(3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.primaryText)
                    .multilineTextAlignment(.center)

                Text(page.body)
                    .font(.system(size: 14, weight: .regular, design: .monospaced))
                    .foregroundStyle(theme.softText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: 440)

            if page.art == .powerUps, let welcomeBonus {
                WelcomeBonusBadge(rings: welcomeBonus, gems: LocalLeaderboard.welcomeBonusGems)
                    .padding(.top, 34)
            }

            // Twice the space below as above: content sits in the upper part of the page.
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
    }
}

private struct WelcomeBonusBadge: View {
    @Environment(\.appTheme) private var theme
    let rings: Int
    let gems: Int

    private var gold: Color {
        Color(uiColor: PlayfieldTheme.resolve(isLight: theme.isLight).ring)
    }

    var body: some View {
        VStack(spacing: 8) {
            Text("Welcome Bonus")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .tracking(2.5)
                .textCase(.uppercase)
                .foregroundStyle(theme.primaryText)

            HStack(spacing: 10) {
                RingStyle.Icon(size: 26)
                Text("\(rings) Rings")
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(theme.primaryText)
            }

            HStack(spacing: 10) {
                GemStyle.Icon(size: 26)
                Text("\(gems) Gems")
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(theme.primaryText)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(gold.opacity(0.12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(gold.opacity(0.6), lineWidth: 1)
                }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Welcome bonus, \(rings) rings and \(gems) gems")
    }
}

// MARK: - Illustrations

/// Mini playfield: fixed 260×190 canvas that uses the in-game palette.
private struct Playfield<Content: View>: View {
    @Environment(\.appTheme) private var theme
    var showsGreenZone = false
    @ViewBuilder let content: (PlayfieldColors) -> Content

    static var size: CGSize { CGSize(width: 260, height: 190) }

    var body: some View {
        let colors = PlayfieldColors(isLight: theme.isLight)
        ZStack(alignment: .topLeading) {
            colors.background
            if showsGreenZone {
                colors.green.opacity(0.18)
                    .frame(height: Self.size.height * 0.36)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            colors.danger
                .frame(height: 6)
            content(colors)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(theme.panelStroke, lineWidth: 1)
        }
    }
}

private struct PlayfieldColors {
    let background: Color
    let ink: Color
    let green: Color
    let danger: Color
    let ring: Color

    init(isLight: Bool) {
        let p = PlayfieldTheme.resolve(isLight: isLight)
        background = Color(uiColor: p.background)
        ink = Color(uiColor: p.ink)
        green = Color(uiColor: p.green)
        danger = Color(uiColor: p.danger)
        ring = Color(uiColor: p.ring)
    }
}

/// Positions a view by its center within the playfield.
private extension View {
    func at(_ x: CGFloat, _ y: CGFloat) -> some View {
        position(x: x, y: y)
    }
}

private struct Bar: View {
    let color: Color
    var width: CGFloat = 90
    var body: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(color)
            .frame(width: width, height: 8)
    }
}

private struct Ball: View {
    let color: Color
    var body: some View {
        Circle().fill(color).frame(width: 20, height: 20)
    }
}

private struct ScoreTag: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
    }
}

private struct RiseArt: View {
    @State private var lift = false

    var body: some View {
        Playfield { c in
            ZStack {
                Group {
                    Bar(color: c.ink.opacity(0.4), width: 80).at(70, 58)
                    Bar(color: c.ink.opacity(0.7), width: 90).at(185, 104)
                    Bar(color: c.ink, width: 100).at(95, 156)
                    Ball(color: c.ink).at(95, 142)
                }
                .offset(y: lift ? -14 : 0)
                .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: lift)

                ForEach([40, 130, 220], id: \.self) { x in
                    Image(systemName: "chevron.up")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(c.ink.opacity(0.35))
                        .at(CGFloat(x), 28)
                }
                Text("DON’T TOUCH")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(c.danger)
                    .at(206, 17)
            }
            .frame(width: 260, height: 190)
        }
        .onAppear {
            lift = true
        }
    }
}

private struct MoveArt: View {
    @State private var right = false

    var body: some View {
        Playfield { c in
            ZStack {
                HStack(spacing: 0) {
                    c.ink.opacity(right ? 0.03 : 0.11)
                    c.ink.opacity(right ? 0.11 : 0.03)
                }
                Rectangle()
                    .fill(c.ink.opacity(0.25))
                    .frame(width: 1)
                    .at(130, 95)

                HoldHand(label: "LEFT", mirrored: false, pressed: !right, ink: c.ink)
                    .at(65, 58)
                HoldHand(label: "RIGHT", mirrored: true, pressed: right, ink: c.ink)
                    .at(195, 58)

                Bar(color: c.ink, width: 180).at(130, 150)
                Ball(color: c.ink).at(right ? 175 : 85, 136)
                Image(systemName: "arrow.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(c.ink.opacity(right ? 0 : 0.5))
                    .at(60, 136)
                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(c.ink.opacity(right ? 0.5 : 0))
                    .at(200, 136)
            }
            .frame(width: 260, height: 190)
            .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: right)
        }
        .onAppear { right = true }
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
                    .font(.system(size: 28))
                    .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                    .foregroundStyle(ink.opacity(pressed ? 0.85 : 0.22))
                    .scaleEffect(pressed ? 0.9 : 1)
            }
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1.5)
                .foregroundStyle(ink.opacity(pressed ? 0.7 : 0.3))
        }
    }
}

private struct DropArt: View {
    @State private var fallen = false

    var body: some View {
        Playfield(showsGreenZone: true) { c in
            ZStack {
                Bar(color: c.ink.opacity(0.7), width: 100).at(80, 60)
                Bar(color: c.ink, width: 110).at(160, 166)

                Circle()
                    .stroke(c.ink.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    .frame(width: 20, height: 20)
                    .at(122, 46)
                Image(systemName: "arrow.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(c.ink.opacity(0.4))
                    .at(148, 96)

                Ball(color: c.ink)
                    .at(140, fallen ? 152 : 46)
                    .opacity(fallen ? 1 : 0.9)

                ScoreTag(text: "+200", color: c.green)
                    .at(210, 140)
                    .opacity(fallen ? 1 : 0)
                ScoreTag(text: "+100", color: c.ink.opacity(0.55))
                    .at(40, 38)
            }
            .frame(width: 260, height: 190)
            .animation(.easeIn(duration: 0.9).delay(0.3).repeatForever(autoreverses: false), value: fallen)
        }
        .onAppear { fallen = true }
    }
}

private struct RingsArt: View {
    var body: some View {
        Playfield { c in
            ZStack {
                Bar(color: c.ink.opacity(0.35), width: 70).at(190, 56)
                Bar(color: c.ink.opacity(0.35), width: 70).at(60, 92)
                Bar(color: c.ink.opacity(0.35), width: 70).at(200, 128)
                Bar(color: c.ink, width: 130).at(105, 168)

                ForEach(0..<3, id: \.self) { i in
                    RingStyle.Icon(size: 16)
                        .at(130 + CGFloat(i) * 22, 154)
                }
                Ball(color: c.ink).at(70, 154)

                Image(systemName: "arrow.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(c.ink.opacity(0.35))
                    .at(130, 110)

                Text("3× COMBO")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(c.green)
                    .at(130, 28)
                ScoreTag(text: "+25", color: c.ring).at(214, 158)
            }
            .frame(width: 260, height: 190)
        }
    }
}

private struct PowerUpsArt: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(spacing: 12) {
            PowerUpRow(
                icon: AnyView(
                    ZStack {
                        Circle().stroke(RingStyle.gold, lineWidth: 3).frame(width: 30, height: 30)
                        Image(systemName: "burst.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(RingStyle.gold)
                    }
                ),
                title: "Burst",
                detail: "Rings fill it. Tap when it blinks to clear every bar."
            )
            PowerUpRow(
                icon: AnyView(
                    ZStack {
                        Circle().stroke(Color(uiColor: PlayfieldTheme.dark.green), lineWidth: 2.5)
                            .frame(width: 30, height: 30)
                        Text("2×")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color(uiColor: PlayfieldTheme.dark.green))
                    }
                ),
                title: "2×",
                detail: "Bottom-left. Faster rise, double points down low."
            )
            PowerUpRow(
                icon: AnyView(
                    Image(uiImage: MagnetStyle.makeImage(side: 32)).resizable().frame(width: 32, height: 32)
                ),
                title: "Magnet",
                detail: "From level 5. Bars you skip give up their rings."
            )
            PowerUpRow(
                icon: AnyView(
                    Image(uiImage: SlowdownStyle.makeImage(side: 32)).resizable().frame(width: 32, height: 32)
                ),
                title: "Slowdown",
                detail: "From level 10. Slows the game for 10 seconds."
            )
        }
        .padding(16)
        .frame(width: 300)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(theme.panelFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(theme.panelStroke, lineWidth: 1)
                }
        }
    }
}

private struct PowerUpRow: View {
    @Environment(\.appTheme) private var theme
    let icon: AnyView
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            icon.frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.primaryText)
                Text(detail)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(theme.softText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

#Preview {
    TutorialView(onSkip: {}, onBegin: {})
        .environment(\.appTheme, .dark)
}
