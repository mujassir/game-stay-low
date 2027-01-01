import Foundation
import UIKit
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
    @Published var shieldRemaining: TimeInterval = 0
    /// Lives left, the one in play included; 0 in runs without them.
    @Published var lives = 0
    @Published var dangerHot: Bool = false
    @Published var showControlsHint: Bool = false
    @Published var countdownRemaining: TimeInterval = 0
    @Published var doubleSpeedMode: DoubleSpeedMode = .off
    @Published var canContinueFromDeath: Bool = false
    @Published var resumePrice = RingEconomy.resumePrice(resumesEver: 0, fullPriceInRun: 0)
    /// This Game Over's resume is free: the help after quick deaths in a row.
    @Published var freeResume = false
    /// A tip shown on Game Over with the free resume.
    @Published var helpTip: NewPlayerHelp.Tip?
    /// The run is Playground practice (#19): no score, nothing banked, free continues.
    @Published var isPlayground = false
    /// Learn by playing: the step being taught; nil outside a lesson.
    @Published var lesson: LessonProgress?
    /// Playground: deaths so far this practice.
    @Published var playgroundDeaths = 0
    /// Playground: gems picked up this practice; never banked.
    @Published var playgroundGems = 0
    /// Practice with Auto Burst on: shows the ∞ badge on Burst.
    @Published var practiceAutoBurst = false
    /// The run is a Play Nearby match (#50); nil otherwise.
    @Published var matchMode: MatchMode?
    /// The room behind the run: the match's own, or the one for playing alone.
    @Published private(set) var room = ArcadeRoom.solo
    /// An opponent's attack is about to hit: its warning shows.
    @Published var incomingAttack: MatchAttack?
    /// The map level being played; nil in Arcade, Practice and matches.
    @Published var mapLevel: Int?
    /// Map level: bars to clear, and how many are passed so far.
    @Published var levelGoal = 0
    @Published var levelBarsPassed = 0
    /// Map level: rings that appeared and were collected, for the ring share.
    @Published var levelRingsAppeared = 0
    @Published var levelRingsCollected = 0
    /// Map level: rings left on skipped bars, counted at 50% toward the stars.
    @Published var levelRingsSkipped = 0
    /// Map level: a resume or Burst rules out the third star.
    @Published var levelUsedResume = false
    @Published var levelUsedBurst = false
    /// Map level: what the run did so far toward an extra ★★★ goal.
    @Published var levelFeats = LevelFeats()
    /// Arcade: a bar type the player is meeting for the first time; its card shows for a moment.
    @Published var newBar: BarKind?
    /// Arcade: the hurdle that ended the run, for Game Over.
    @Published var deathBar: BarKind?
    /// Arcade: the ability lent for this run (the day's free taste).
    @Published var runTaste: Ability?
    /// Arcade: what the run on Game Over would add to the career and the season.
    @Published var ladderReward: LadderReward?
    /// The last map level passed, until the next run starts.
    @Published var levelResult: LevelResult?

    var levelRingShare: Double {
        StarRating.share(collected: levelRingsCollected, appeared: levelRingsAppeared, skipped: levelRingsSkipped)
    }

    var magnetActive: Bool { magnetRemaining > 0 }
    var slowdownActive: Bool { slowdownRemaining > 0 }
    var shieldActive: Bool { shieldRemaining > 0 }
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
        LastPlayed.mode = .arcade
        levelResult = nil
        publish(\.room, .solo)
        bottomInset = nextRunBottomInset
        scene?.startPlay()
    }

    /// Starts a map level, taking a heart if it costs one.
    /// False, and nothing starts, when it costs a heart and none are left.
    @discardableResult
    func requestLevel(_ number: Int) -> Bool {
        guard HeartsStore.shared.charge(number) else { return false }
        LastPlayed.mode = .map
        levelResult = nil
        bottomInset = nextRunBottomInset
        scene?.startLevel(LevelMap.level(number))
        return true
    }

    /// Starts Playground practice with these options, and remembers them.
    func requestPlayground(_ options: PlaygroundOptions) {
        options.save()
        publish(\.room, .solo)
        bottomInset = nextRunBottomInset
        scene?.startPlay(playground: options)
    }

    /// Starts Learn by playing: these steps on the real play screen, with nothing banked.
    func requestLesson(_ steps: [LessonStep], at index: Int = 0) {
        publish(\.room, .solo)
        bottomInset = nextRunBottomInset
        // The whole lesson asks how to steer, once the player has tried it.
        scene?.startLesson(steps, asksControls: steps == LessonProgress.everything, at: index)
    }

    /// The lesson's controls question is answered: on to the next goal with them.
    func pickLessonControls(_ style: ControlStyle) {
        guard let lesson, lesson.phase == .controls else { return }
        AppSettings.shared.controlStyle = style
        bottomInset = nextRunBottomInset
        scene?.startLesson(lesson.steps, at: lesson.index + 1)
    }

    func continueLesson() {
        clearMove()
        scene?.continueLesson()
    }

    /// Practice on one kind of bar, with an ability lent or not (Skills: Try it, Practice).
    func requestSkillPractice(_ skills: RunSkills) {
        scene?.nextPracticeSkills = skills
        publish(\.room, .solo)
        bottomInset = nextRunBottomInset
        scene?.startPlay(playground: PlaygroundOptions())
    }

    /// Starts a Play Nearby match run after `countdown` seconds.
    func requestMatch(seed: UInt64, mode: MatchMode, bars: Int = 0, countdown: TimeInterval) {
        clearMove()
        bottomInset = nextRunBottomInset
        // The team may start while this player has a sheet or a question open somewhere.
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.rootViewController?.dismiss(animated: false) }
        }
        publish(\.room, .match(seed: seed))
        scene?.startMatch(seed: seed, mode: mode, bars: bars, countdown: countdown)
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

    /// Sets a value only if it's new: @Published redraws even when nothing changed.
    func publish<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<GameSession, Value>, _ value: Value) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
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

/// What Home's Play button starts: the mode played last (Arcade until a map level is played).
/// Kept in iCloud too, so a reinstall picks up where the player left off.
@MainActor
enum LastPlayed {
    enum Mode: String {
        case map, arcade
    }

    private static let key = "home.lastPlayed.v1"

    static var mode: Mode {
        get {
            if let local = UserDefaults.player.string(forKey: key).flatMap(Mode.init) {
                return local
            }
            if PlayerPlace.isFirst, let cloud = NSUbiquitousKeyValueStore.default.string(forKey: key).flatMap(Mode.init) {
                return cloud
            }
            // A reinstall before iCloud says: map progress means the map was being played.
            return MapProgressStore.shared.progress.levelsPassed > 0 ? .map : .arcade
        }
        set {
            UserDefaults.player.set(newValue.rawValue, forKey: key)
            if PlayerPlace.isFirst { NSUbiquitousKeyValueStore.default.set(newValue.rawValue, forKey: key) }
        }
    }
}
