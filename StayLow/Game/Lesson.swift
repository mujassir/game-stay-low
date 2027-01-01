import CoreGraphics
import Foundation

/// One goal of Learn by playing: a guided practice on the real play screen, where a fall costs
/// nothing and says what went wrong. Nothing is banked or recorded. Design: Docs/how-to-play.md.
enum LessonStep: String, CaseIterable, Identifiable {
    case drop, stayLow, landLow, combo, burst, freePlay

    var id: String { rawValue }

    /// How many times, or bars, it takes. Free play counts seconds instead.
    var target: Int {
        switch self {
        case .drop: return 2
        case .stayLow: return 5
        case .landLow: return 3
        case .combo, .burst: return 1
        case .freePlay: return 0
        }
    }

    static let freePlaySeconds = 20

    /// `-lessonDemo <goal>`, in debug builds.
    static var demo: LessonStep? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "lessonDemo").flatMap(LessonStep.init)
        #else
        nil
        #endif
    }

    /// Bars to skip in one drop: the fewest that make a combo.
    static let barsToSkip = 2

    /// On the goal card.
    var title: String {
        switch self {
        case .drop: return "Drop to a lower bar"
        case .stayLow: return "Stay below the red line"
        case .landLow: return "Land in the green half"
        case .combo: return "Skip 2 bars in one drop"
        case .burst: return "Tap Burst"
        case .freePlay: return "Now try it all"
        }
    }

    /// Under it. One thumb slides; two thumbs hold a side.
    func hint(slides: Bool, rollsRight: Bool) -> String {
        switch self {
        case .drop:
            if slides { return "Slide your thumb to roll" }
            return rollsRight ? "Hold the right side to roll" : "Now hold the left side"
        case .stayLow: return "Bars rise. Keep dropping"
        case .landLow: return "Low landings pay double"
        case .combo: return "Look for a wide gap"
        case .burst: return "It clears every bar. Rings refill it"
        case .freePlay: return "No hints. Falling is free"
        }
    }

    /// Said once it's done.
    var praise: String {
        switch self {
        case .drop: return "Nice drops!"
        case .stayLow: return "You’re staying low!"
        case .landLow: return "Low pays double!"
        case .combo: return "That’s a combo!"
        case .burst: return "Boom!"
        case .freePlay: return "You’ve got it!"
        }
    }

    /// How long the praise stays.
    var praiseSeconds: TimeInterval { self == .drop ? 1 : 1.5 }

    /// What it taught, at the end.
    var learned: String? {
        switch self {
        case .drop: return "Roll off the edge to drop"
        case .stayLow: return "Drop before the red line"
        case .landLow: return "Land low for double points"
        case .combo: return "Skip bars for a combo"
        case .burst: return "Tap Burst when it’s full"
        case .freePlay: return nil
        }
    }
}

/// Where a lesson is, for the words over the play screen.
struct LessonProgress: Equatable {
    enum Phase: Equatable {
        case doing, praise
        /// Two thumbs or One thumb? Asked once the player has dropped.
        case controls
        /// Touched the red line or the saw: what went wrong, until Continue.
        case fell(atBottom: Bool)
        case finished
    }

    let steps: [LessonStep]
    /// Asks for the controls after the first goal.
    var asksControls = false
    var index = 0
    var phase = Phase.doing
    /// Done so far toward the goal.
    var count = 0
    /// Falls on this goal; each makes it easier.
    var falls = 0
    var secondsLeft = LessonStep.freePlaySeconds
    /// The way off the bar the ball is on.
    var rollsRight = true

    var step: LessonStep { steps[min(index, steps.count - 1)] }

    /// Goals already done.
    var done: Int {
        switch phase {
        case .doing, .fell: return index
        case .praise, .controls: return min(index + 1, steps.count)
        case .finished: return steps.count
        }
    }

    /// The game goes on; it stands still behind a card.
    var isMoving: Bool { phase == .doing || phase == .praise }

    /// The whole lesson, as new players get it.
    static let everything = LessonStep.allCases

    /// Bars rise slower after a fall.
    static func speedFactor(falls: Int) -> CGFloat { [1, 0.7, 0.5][min(falls, 2)] }
}
