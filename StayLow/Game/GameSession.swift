import Foundation
import Combine

enum DoubleSpeedMode: String, Equatable {
    /// Off — no 2×.
    case off
    /// Single-tap: active in lower 75%; leaving that range turns fully off (manual re-enable).
    case manual
    /// Double-tap / long-press: stays armed; reactivates automatically in the lower 75%.
    case auto
}

/// What the player's thumb is asking the ball to do.
enum MoveInput: Equatable {
    case none
    /// Tap sides: holding the left or right half.
    case left
    case right
    /// Slide: heading for a target that follows the thumb's movement.
    case slide
}

/// Bridge between SpriteKit and SwiftUI overlays.
@MainActor
final class GameSession: ObservableObject {
    @Published var state: GameState = .title
    /// Fell off the bottom, rather than touching the top. Set with `state` on death.
    var diedAtBottom = false
    @Published var elapsed: TimeInterval = 0
    @Published var score: Int = 0
    @Published var finalScore: Int = 0
    @Published var level: Int = 1
    @Published var barsCleared: Int = 0
    /// Race Sprints: rings collected or bars cleared toward the target.
    @Published var matchProgress: Int = 0
    /// Low Ground: seconds in the top third so far, while there.
    @Published var lowGroundTime: TimeInterval?
    @Published var rings: Int = 0
    @Published var blastCharge: Int = 0
    @Published var blastCapacity: Int = 50
    @Published var magnetRemaining: TimeInterval = 0
    @Published var magnetDuration: TimeInterval = 10
    @Published var slowdownRemaining: TimeInterval = 0
    @Published var slowdownDuration: TimeInterval = 10
    @Published var dangerHot: Bool = false
    @Published var showControlsHint: Bool = false
    @Published var countdownRemaining: TimeInterval = 0
    @Published var doubleSpeedMode: DoubleSpeedMode = .off
    @Published var canContinueFromDeath: Bool = false
    @Published var resumePrice = RingEconomy.resumePrice(resumesEver: 0, fullPriceInRun: 0)
    /// This Game Over's resume is free: the help after quick deaths in a row.
    @Published var freeResume = false
    /// A tip shown on Game Over with the free resume.
    @Published var helpTip: String?
    /// The run is Playground practice (#19): no score, nothing banked, free continues.
    @Published var isPlayground = false
    /// Playground: deaths so far this practice.
    @Published var playgroundDeaths = 0
    /// Playground: gems picked up this practice; never banked.
    @Published var playgroundGems = 0
    /// Practice with Auto Burst on: shows the ∞ badge on Burst.
    @Published var practiceAutoBurst = false
    /// The run is a Play Nearby match (#50); nil otherwise.
    @Published var matchMode: MatchMode?
    /// An opponent's attack is about to hit: its warning shows.
    @Published var incomingAttack: MatchAttack?

    var magnetActive: Bool { magnetRemaining > 0 }
    var slowdownActive: Bool { slowdownRemaining > 0 }
    var doubleSpeedEnabled: Bool { doubleSpeedMode != .off }

    weak var scene: GameScene?

    /// Height of the thumb strip below the playfield in the current run; 0 without it.
    /// Set when a run starts and kept until the next one, so the field never changes size mid-run.
    @Published private(set) var bottomInset: CGFloat = 0
    /// Bottom safe area of the screen; the strip covers it too.
    var safeAreaBottom: CGFloat = 0
    /// Strip height above the safe area, in game points (iPhone screen points).
    static let thumbStripHeight: CGFloat = GameLayout.thumbStripHeight
    /// Screen points per game point (ball, bars, saw): 1 on iPhone, larger on iPad (see `GameLayout`).
    @Published var worldScale: CGFloat = 1
    /// Screen points per HUD point (in-run HUD, buttons, thumb strip): 1 on iPhone.
    @Published var hudScale: CGFloat = 1
    /// Size of the home screen and the Game Over panel: 1 on iPhone, larger on iPad.
    @Published var menuScale: CGFloat = 1
    /// Strip height above the safe area, in screen points.
    var thumbStripHeightOnScreen: CGFloat { Self.thumbStripHeight * hudScale }

    /// Read by the scene as each run starts. In screen points.
    var nextRunBottomInset: CGFloat {
        AppSettings.shared.usesThumbStrip ? thumbStripHeightOnScreen + safeAreaBottom : 0
    }

    var blastReady: Bool { blastCharge >= blastCapacity }

    var isInRun: Bool {
        switch state {
        case .play, .paused, .countdown: return true
        default: return false
        }
    }

    func requestStart() {
        bottomInset = nextRunBottomInset
        scene?.startPlay()
    }

    /// Starts Playground practice with these options, and remembers them.
    func requestPlayground(_ options: PlaygroundOptions) {
        options.save()
        bottomInset = nextRunBottomInset
        scene?.startPlay(playground: options)
    }

    /// Starts a Play Nearby match run after `countdown` seconds.
    func requestMatch(seed: UInt64, mode: MatchMode, countdown: TimeInterval) {
        clearMove()
        bottomInset = nextRunBottomInset
        scene?.startMatch(seed: seed, mode: mode, countdown: countdown)
    }

    func requestPause() {
        scene?.pauseGame()
    }

    func requestResume() {
        scene?.resumeGame()
    }

    func requestContinueFromDeath() {
        scene?.resumeAfterDeath()
    }

    func requestBlast() {
        scene?.activateBlast()
    }

    func requestDoubleSpeedSingleTap() {
        scene?.doubleSpeedSingleTap()
    }

    func requestDoubleSpeedAuto() {
        scene?.doubleSpeedArmAuto()
    }

    func requestMenu() {
        clearMove()
        scene?.returnToTitle()
    }

    func setMove(left: Bool, right: Bool) {
        scene?.setMove(left: left, right: right)
    }

    func clearMove() {
        scene?.setMove(left: false, right: false)
    }

    func beginSlide() {
        scene?.beginSlide()
    }

    /// `dx` is in screen points.
    func slide(by dx: CGFloat) {
        scene?.slide(by: dx / worldScale)
    }

    func openGameCenter() {
        GameCenterManager.shared.presentDashboard()
    }

    func openGameCenterLeaderboards() {
        GameCenterManager.shared.presentLeaderboards()
    }
}
