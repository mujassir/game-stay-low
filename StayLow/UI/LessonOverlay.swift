import SwiftUI
import UIKit

/// Learn by playing: the goal, the hints, what went wrong after a fall and the end of a lesson,
/// over the real play screen. The game under it decides when a goal is done (GameScene).
struct LessonOverlay: View {
    @EnvironmentObject private var session: GameSession
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let lesson: LessonProgress
    /// The welcome gift, on the first launch.
    let bonus: Int?
    let finishTitle: String
    let onSkip: () -> Void
    let onFinish: () -> Void
    /// The second key at the end; nil on the first launch.
    let other: (title: String, action: () -> Void)?

    private var slides: Bool { settings.controlStyle == .slide }
    private let theme = AppTheme.menuDay

    var body: some View {
        ZStack {
            switch lesson.phase {
            case .doing, .praise:
                teaching
            case .controls:
                card { controls }
            case .fell(let atBottom):
                card { fell(atBottom: atBottom) }
            case .finished:
                card(confetti: true) { finished }
            }
        }
        .environment(\.appTheme, theme)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: lesson.phase)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: lesson.index)
        .onChange(of: Spoken(index: lesson.index, phase: lesson.phase, right: lesson.step == .drop && lesson.rollsRight), initial: true) { _, _ in
            UIAccessibility.post(notification: lesson.isMoving ? .announcement : .screenChanged, argument: lesson.isMoving ? words : nil)
        }
    }

    private struct Spoken: Equatable {
        let index: Int
        let phase: LessonProgress.Phase
        let right: Bool
    }

    private var hint: String { lesson.step.hint(slides: slides, rollsRight: lesson.rollsRight) }

    private var words: String {
        lesson.phase == .praise ? lesson.step.praise : "\(lesson.step.title). \(hint)"
    }

    // MARK: Playing

    private var teaching: some View {
        ZStack {
            if lesson.step == .stayLow, lesson.phase == .doing, lesson.count < 2 {
                RisingArrows().allowsHitTesting(false)
            }
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    if lesson.steps.count > 1 { goalDots }
                    Spacer(minLength: 0)
                    if lesson.step == .freePlay {
                        Text(session.score.formatted())
                            .font(.gameLabel(18))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(session.score)))
                            .foregroundStyle(MenuInk.text)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background { Capsule().fill(.white.opacity(0.75)) }
                            .accessibilityLabel("Score \(session.score)")
                    }
                    SkipKey(action: onSkip)
                }
                .padding(.top, 8)

                goalCard
                    // The ball is behind it, near the red line.
                    .opacity(session.dangerHot && lesson.phase == .doing ? 0.25 : 1)
                    .animation(.easeOut(duration: 0.2), value: session.dangerHot)
                    .allowsHitTesting(false)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)

            if lesson.phase == .doing {
                switch lesson.step {
                case .drop:
                    hands.transition(.opacity)
                case .stayLow where lesson.count < 2:
                    hands.transition(.opacity)
                case .burst:
                    burstHint.transition(.scale(scale: 0.8).combined(with: .opacity))
                default:
                    EmptyView()
                }
            }
        }
        .modifier(HUDScale(scale: session.hudScale))
    }

    private var goalDots: some View {
        HStack(spacing: 7) {
            ForEach(lesson.steps.indices, id: \.self) { i in
                if i < lesson.done {
                    MenuIcon("home-ring", size: 32).frame(width: 22, height: 22).transition(.scale)
                } else {
                    Circle().fill(.white)
                        .overlay { Circle().strokeBorder(Color(hex: 0xA9B4CC), lineWidth: 2.5) }
                        .frame(width: 14, height: 14)
                        .frame(width: 22)
                }
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 36)
        .background { Capsule().fill(.white.opacity(0.75)) }
        .accessibilityElement()
        .accessibilityLabel("Goal \(min(lesson.index + 1, lesson.steps.count)) of \(lesson.steps.count)")
    }

    private var goalCard: some View {
        let isPraise = lesson.phase == .praise
        return VStack(alignment: .leading, spacing: 5) {
            Text(isPraise ? lesson.step.praise : lesson.step.title)
                .font(.gameDisplay(18))
                .foregroundStyle(MenuInk.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            HStack(spacing: 10) {
                Text(hint)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MenuInk.text.opacity(0.8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if lesson.step == .freePlay {
                    Text("\(lesson.secondsLeft) sec")
                        .font(.gameLabel(16))
                        .monospacedDigit()
                        .foregroundStyle(MenuInk.text)
                } else {
                    HStack(spacing: 5) {
                        ForEach(0..<lesson.step.target, id: \.self) { i in
                            Circle().fill(i < lesson.count ? Color(hex: 0x4CC23A) : .white)
                                .overlay { Circle().strokeBorder(Color(hex: i < lesson.count ? 0x2A7A1C : 0xA9B4CC), lineWidth: 2.5) }
                                .frame(width: 17, height: 17)
                        }
                    }
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: lesson.count)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background {
            MenuBox(fill: isPraise ? Color(hex: 0xFFD21F) : .white, edge: Color(hex: isPraise ? 0xB87700 : 0xA3B2CE), radius: 20, depth: 5, shine: 0)
                .padding(.bottom, -5)
        }
        .frame(maxWidth: 400)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
        .accessibilityValue(lesson.step == .freePlay ? "\(lesson.secondsLeft) seconds left" : "\(lesson.count) of \(lesson.step.target)")
    }

    /// Where the thumbs go. Touches pass through to the game.
    private var hands: some View {
        VStack {
            Spacer()
            HStack {
                if slides {
                    PulsingHand(symbol: "hand.point.up.left.fill", isOn: true, sways: true)
                        .frame(maxWidth: .infinity)
                } else {
                    PulsingHand(symbol: "arrow.left", isOn: !lesson.rollsRight)
                    Spacer()
                    PulsingHand(symbol: "arrow.right", isOn: lesson.rollsRight)
                }
            }
            .padding(.horizontal, 62)
        }
        // Over the thumb strip, not in it; clear of the buttons' place.
        .padding(.bottom, slides ? 26 : 74)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var isOnRight: Bool {
        session.bottomInset > 0 ? settings.buttonsOnRight : slides
    }

    /// Points at the Burst button (GameOverlayView draws it in its usual place).
    private var burstHint: some View {
        let hasStrip = session.bottomInset > 0
        return VStack(alignment: isOnRight ? .trailing : .leading, spacing: 4) {
            Spacer()
            LessonBubble(text: "Full! Tap it")
            BobbingArrow()
                .frame(width: BurstButton.size)
                // In the strip, Burst has 2×'s place on its right.
                .padding(.horizontal, !hasStrip ? 0 : isOnRight ? 4 + BurstButton.size + 12 : 4)
        }
        .frame(maxWidth: .infinity, alignment: isOnRight ? .trailing : .leading)
        .padding(.horizontal, 14)
        .padding(.bottom, hasStrip ? GameSession.thumbStripHeight + 2 : 22 + 2 * BurstButton.size + 30)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Cards

    private func card(confetti: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        ZStack {
            // Takes the touches meant for the game.
            Color.black.opacity(0.42).ignoresSafeArea()
            if confetti, !reduceMotion {
                ConfettiBurst(colors: [theme.game.accent, theme.game.gold, theme.game.sky, theme.game.gem])
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            VStack(spacing: 15, content: content)
                .padding(20)
                .background { GameCard(radius: 24) }
                .frame(maxWidth: 380)
                .padding(.horizontal, 22)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
        }
        .modifier(MenuScale(scale: session.menuScale))
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
    }

    private func say(_ text: String, size: CGFloat = 17) -> some View {
        Text(text)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(theme.game.text)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var controls: some View {
        GameTitle(text: "Nice drops!", size: 28, tint: .green)
        say("How do you want to play?")
        ForEach(ControlStyle.allCases) { style in
            ControlChoice(style: style, isPicked: settings.controlStyle == style) {
                Haptics.ui()
                session.pickLessonControls(style)
            }
        }
        say("You can change it any time in Settings.", size: 15)
    }

    @ViewBuilder
    private func fell(atBottom: Bool) -> some View {
        GameTitle(text: atBottom ? "Too low!" : "Too high!", size: 32, tint: .red)
        say(atBottom
            ? "You dropped onto the saw. Wait for a bar to rise below you."
            : "The bar carried you into the red line. Roll off the edge sooner.")
        Text(lesson.falls < 3 ? "We’ll slow the bars for you" : "Take your time. Falling is free")
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Color(hex: 0x1F5E14))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xDDF6D3)) }
        MenuButton(title: "Continue", style: .primary, size: 20) {
            Haptics.ui()
            session.continueLesson()
        }
        Button {
            Haptics.ui()
            onSkip()
        } label: {
            Text("Skip lesson")
                .font(.gameLabel(16))
                .foregroundStyle(Color(hex: 0x1457B8))
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var finished: some View {
        GameTitle(text: lesson.steps.contains(.freePlay) ? "You’re ready!" : "Well done!", size: 30, tint: .green)
        VStack(alignment: .leading, spacing: 10) {
            // All of it: dropping is in every line already.
            ForEach(lesson.steps.filter { $0.learned != nil && ($0 != .drop || lesson.steps.count < 4) }) { step in
                HStack(spacing: 11) {
                    MenuIcon("check", size: 28)
                    Text(step.learned ?? "")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(theme.game.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        if let bonus {
            WelcomeBonusBadge(rings: bonus, gems: LocalLeaderboard.welcomeBonusGems)
        }
        VStack(spacing: 10) {
            MenuButton(title: finishTitle, style: .primary, size: 22) {
                Haptics.ui()
                onFinish()
            }
            if let other {
                MenuButton(title: other.title) {
                    Haptics.ui()
                    other.action()
                }
            }
        }
    }
}

/// Two thumbs or One thumb, with a small picture of each.
private struct ControlChoice: View {
    @Environment(\.appTheme) private var theme
    let style: ControlStyle
    let isPicked: Bool
    let action: () -> Void

    private var text: String {
        if isPicked { return style == .slide ? "Slide it. You’re using this now." : "Hold a side. You’re using this now." }
        return style == .slide ? "Slide it. The ball follows." : "Hold the left or right side."
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                picture
                VStack(alignment: .leading, spacing: 3) {
                    Text(style.title).font(.gameDisplay(17)).foregroundStyle(MenuInk.text)
                    Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(MenuInk.text.opacity(0.8))
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(hex: isPicked ? 0xFFF1B8 : 0xEEF4FB))
                    .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(hex: isPicked ? 0xF7B500 : 0xA9B4CC), lineWidth: 2.5) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(style.title). \(text)")
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }

    private var picture: some View {
        HStack(spacing: 6) {
            if style == .slide {
                Image(systemName: "chevron.left")
                Circle().fill(Color(hex: 0xFFD21F)).frame(width: 26, height: 26)
                Image(systemName: "chevron.right")
            } else {
                thumb("arrow.left", .white)
                Rectangle().fill(MenuInk.text.opacity(0.35)).frame(width: 2, height: 36)
                thumb("arrow.right", Color(hex: 0xFFD21F))
            }
        }
        .font(.system(size: 14, weight: .black))
        .foregroundStyle(MenuInk.text)
        .frame(width: 84, height: 60)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xBDEBFF)) }
    }

    private func thumb(_ symbol: String, _ fill: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .black))
            .frame(width: 27, height: 27)
            .background { Circle().fill(fill) }
    }
}

/// The bars carry the ball up.
private struct RisingArrows: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.graphics) private var graphics

    var body: some View {
        TimelineView(.animation(minimumInterval: graphics.pictureInterval, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0.5 : timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                ForEach(0..<3, id: \.self) { i in
                    let share = (time / 2.4 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
                    Image(systemName: "arrow.up")
                        .font(.system(size: 30, weight: .black))
                        .foregroundStyle(.white.opacity(0.9 * sin(share * .pi)))
                        .position(x: geo.size.width * [0.12, 0.88, 0.5][i], y: geo.size.height * (0.85 - 0.5 * share))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Words that point at something on the play screen.
private struct LessonBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.gameDisplay(17))
            .foregroundStyle(MenuInk.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background {
                MenuBox(fill: .white, edge: Color(hex: 0xA3B2CE), radius: 18, depth: 5, shine: 0)
                    .padding(.bottom, -5)
            }
    }
}

private struct PulsingHand: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.graphics) private var graphics
    let symbol: String
    let isOn: Bool
    var sways = false

    var body: some View {
        TimelineView(.animation(minimumInterval: graphics.pictureInterval, paused: reduceMotion || !isOn)) { timeline in
            let time = reduceMotion ? 0.3 : timeline.date.timeIntervalSinceReferenceDate
            let pulse = (time / 1.1).truncatingRemainder(dividingBy: 1)
            ZStack {
                if isOn {
                    Circle().fill(Color(hex: 0xFFD21F).opacity(0.75 * (1 - pulse)))
                        .frame(width: 64 + 40 * pulse, height: 64 + 40 * pulse)
                }
                Circle().fill(Color(hex: 0xEAF0FA))
                    .overlay { Circle().strokeBorder(MenuInk.rim, lineWidth: 2.5) }
                    .background { Circle().fill(Color(hex: 0x8FA3C0)).offset(y: 3) }
                    .opacity(isOn ? 1 : 0.5)
                    .frame(width: 62, height: 62)
                    .scaleEffect(isOn ? 1 - 0.07 * sin(pulse * .pi) : 1)
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .black))
                    .foregroundStyle(MenuInk.text.opacity(isOn ? 1 : 0.5))
            }
            .frame(width: 104, height: 104)
            .offset(x: sways ? 44 * sin(time * 2.4) : 0)
        }
        .frame(width: 64, height: 64)
    }
}

private struct BobbingArrow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.graphics) private var graphics

    var body: some View {
        TimelineView(.animation(minimumInterval: graphics.pictureInterval, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Image(systemName: "arrow.down")
                .font(.system(size: 28, weight: .black))
                .foregroundStyle(MenuInk.text)
                .shadow(color: .white, radius: 0, x: 0, y: 0)
                .offset(y: 5 * sin(time * 6))
        }
        .accessibilityHidden(true)
    }
}

struct WelcomeBonusBadge: View {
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
