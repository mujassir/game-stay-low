import SwiftUI
import UIKit

/// Learn by playing: the words, the hints and the end of a lesson, over the real play screen.
/// The game under it decides when a step is done (GameScene).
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
    /// Nil on the first launch.
    let onAgain: (() -> Void)?

    /// The last step's words leave the way free after a moment.
    @State private var isWordsAway = false

    private var slides: Bool { settings.controlStyle == .slide }
    private let theme = AppTheme.menuDay

    var body: some View {
        ZStack {
            if lesson.phase == .finished {
                finished
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            } else {
                teaching
            }
        }
        .environment(\.appTheme, theme)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: lesson)
        .animation(.easeOut(duration: 0.3), value: isWordsAway)
        .task(id: lesson) {
            isWordsAway = false
            if lesson.phase != .finished { UIAccessibility.post(notification: .announcement, argument: words) }
            guard lesson.step == .rise, lesson.phase == .doing else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { isWordsAway = true }
        }
    }

    private var words: String {
        lesson.phase == .praise ? lesson.step.praise : lesson.step.text(slides: slides)
    }

    private var teaching: some View {
        ZStack {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    HStack(spacing: 7) {
                        ForEach(lesson.steps.indices, id: \.self) { i in
                            if i < lesson.done {
                                MenuIcon("home-ring", size: 22).transition(.scale)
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
                    .accessibilityLabel("Step \(min(lesson.index + 1, lesson.steps.count)) of \(lesson.steps.count)")
                    Spacer(minLength: 0)
                    Text(session.score.formatted())
                        .font(.gameLabel(18))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(session.score)))
                        .foregroundStyle(MenuInk.text)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background { Capsule().fill(.white.opacity(0.75)) }
                        .accessibilityLabel("Score \(session.score)")
                    SkipKey(action: onSkip)
                }
                .padding(.top, 8)

                if lesson.step != .burst || lesson.phase == .praise, !isWordsAway {
                    LessonBubble(text: words, isPraise: lesson.phase == .praise)
                        .id(words)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)

            if lesson.phase == .doing {
                switch lesson.step {
                case .roll, .drop:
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

    /// Where the thumbs go. Touches pass through to the game.
    private var hands: some View {
        VStack {
            Spacer()
            HStack {
                if slides {
                    PulsingHand(symbol: "hand.point.up.left.fill", isOn: true, sways: true)
                        .frame(maxWidth: .infinity)
                } else {
                    PulsingHand(symbol: "arrow.left", isOn: false)
                    Spacer()
                    PulsingHand(symbol: "arrow.right", isOn: true)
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
            LessonBubble(text: words, isPraise: false)
            BobbingArrow()
                .frame(width: BurstButton.size)
                // In the strip, Burst has 2×'s place on its right.
                .padding(.horizontal, !hasStrip ? 0 : isOnRight ? 4 + BurstButton.size + 12 : 4)
        }
        .frame(maxWidth: .infinity, alignment: isOnRight ? .trailing : .leading)
        .padding(.horizontal, 14)
        .padding(.bottom, hasStrip ? GameSession.thumbStripHeight + 2 : 22 + 2 * BurstButton.size + 30)
        .allowsHitTesting(false)
    }

    // MARK: The end

    private var finished: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            if !reduceMotion {
                ConfettiBurst(colors: [theme.game.accent, theme.game.gold, theme.game.sky, theme.game.gem])
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            VStack(spacing: 16) {
                GameTitle(text: "You’re ready!", size: 30, tint: .green)
                LessonClipView(.combo)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(2)
                    .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.game.keyEdge) }
                if let bonus {
                    WelcomeBonusBadge(rings: bonus, gems: LocalLeaderboard.welcomeBonusGems)
                } else {
                    Text("Drop often, drop far, and land in the lower half.")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(theme.game.softText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: 10) {
                    MenuButton(title: finishTitle, style: .primary, size: 22) {
                        Haptics.ui()
                        onFinish()
                    }
                    if let onAgain {
                        MenuButton(title: "Play Again") {
                            Haptics.ui()
                            onAgain()
                        }
                    }
                }
            }
            .padding(20)
            .background { GameCard(radius: 24) }
            .frame(maxWidth: 380)
            .padding(.horizontal, 22)
        }
    }
}

/// The words over the play screen.
private struct LessonBubble: View {
    let text: String
    let isPraise: Bool

    var body: some View {
        Text(text)
            .font(.gameDisplay(17))
            .foregroundStyle(MenuInk.text)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background {
                MenuBox(fill: isPraise ? Color(hex: 0xFFD21F) : .white, edge: Color(hex: isPraise ? 0xB87700 : 0xA3B2CE), radius: 20, depth: 5, shine: 0)
                    .padding(.bottom, -5)
            }
            .frame(maxWidth: 310)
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
