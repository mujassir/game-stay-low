import CoreGraphics
import Foundation

/// One step of Learn by playing: the real play screen, with bars set out for one move.
/// Nothing is banked or recorded, and the ball comes back after a fall.
enum LessonStep: String, CaseIterable, Identifiable {
    case roll, drop, rings, combo, burst, rise

    var id: String { rawValue }

    /// Bars to pass in the last step.
    static let barsToPass = 5
    /// Bars to fall past in one drop.
    static let barsToSkip = 3

    /// What to do. One thumb slides; two thumbs hold a side.
    func text(slides: Bool) -> String {
        switch self {
        case .roll: return slides ? "Slide your thumb. The ball follows." : "Hold the right side. The ball rolls right."
        case .drop: return "Roll off the edge to drop."
        case .rings: return "Drop, then roll through all the rings."
        case .combo: return "Now fall past three bars in one drop."
        case .burst: return "Burst is full. Tap it to clear all bars."
        case .rise: return "Now the bars rise. Keep dropping and stay low."
        }
    }

    /// Said once it's done.
    var praise: String {
        switch self {
        case .roll: return "That’s it!"
        case .drop: return "Nice! Every landing scores."
        case .rings: return "All of them! That’s a Sweep: +100."
        case .combo: return "3x Combo! +900."
        case .burst: return "Boom! Rings fill it again."
        case .rise: return "You’ve got it!"
        }
    }

    /// How long the praise stays.
    var praiseSeconds: TimeInterval {
        switch self {
        case .roll: return 0.7
        case .drop: return 1.1
        case .rings, .burst: return 1.5
        case .combo: return 1.8
        case .rise: return 0.8
        }
    }
}

/// Where a lesson is, for the words over the play screen.
struct LessonProgress: Equatable {
    enum Phase { case doing, praise, finished }

    let steps: [LessonStep]
    var index = 0
    var phase = Phase.doing

    var step: LessonStep { steps[min(index, steps.count - 1)] }
    /// Steps already done.
    var done: Int { phase == .doing ? index : min(index + 1, steps.count) }

    static let everything = LessonStep.allCases
}
