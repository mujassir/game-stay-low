import SpriteKit
import UIKit

final class GameScene: SKScene {
    weak var session: GameSession?
    /// Screen points per game point: 1 on iPhone, larger on iPad (see `GameLayout`).
    var worldScale: CGFloat = 1

    private enum Constants {
        static let barGap: CGFloat = 78
        static let barHeight: CGFloat = 12
        static let ballRadius: CGFloat = 12.1 // +10% from 11
        static let landPoints = 100
        static let ringPoints = 25
        /// Collision radius — half of the shared HUD-style glyph size.
        static let ringRadius: CGFloat = RingStyle.gameSize * 0.5
        static let ringHover: CGFloat = 26
        /// Center-to-center distance between rings on a bar.
        static let ringSpacing: CGFloat = 20
        static let ringGold = SKColor(red: 1.0, green: 0.84, blue: 0.18, alpha: 1)
        /// Max collectible rings that can sit on one bar.
        static let maxRingsPerBar = 4
        /// Points for each bar skipped in one drop; the last value repeats.
        static let skipPoints = [200, 300, 400, 500]
        /// Drops started in the lower half pay double.
        static let lowerSkipMul = 2
        /// Touching every ring of a bar that has at least this many.
        static let sweepPoints = 100
        static let sweepMinRings = 3
        static let barsPerLevel = 20
        /// Burst fill costs escalate: 50 → 100 → 150 (cap).
        static let blastCapacities = [50, 100, 150]
        /// Saw along the bottom edge; touching it ends the run.
        static let sawHeight: CGFloat = 28
        /// A little above the bottom edge — temporary catch platform after a blast.
        static let virtualFloorInset: CGFloat = 52
        static let magnetDuration: TimeInterval = 10
        static let magnetMinLevel = 5
        static let magnetSpawnChance: CGFloat = 0.10
        static let levelUpsPerMagnet = 2
        static let magnetSize: CGFloat = 22
        /// Min horizontal gap between magnet center and any ring center.
        static let magnetRingClearance: CGFloat = 28
        static let topDeathLine: CGFloat = 8
        static let slowdownDuration: TimeInterval = 10
        static let slowdownMinLevel = 10
        static let slowdownSpawnChance: CGFloat = 0.10
        /// Play time from one Slowdown appearing until the next may appear.
        static let slowdownSpawnInterval: TimeInterval = 30
        static let slowdownHover: CGFloat = 18
        static let slowdownHoverAboveRings: CGFloat = 48
        static let slowdownSize: CGFloat = 30
        static let slowdownRingClearance: CGFloat = 28
        /// Active Slowdown subtracts this many level-steps of rise speed.
        static let slowdownLevelSteps = 5
        /// Approximate riseSpeed gained per level (~elapsed growth).
        static let speedPerLevel: CGFloat = 20
        /// Rare gem pickup — sits in the ring row, at most one on screen.
        static let gemSpawnChance: CGFloat = 0.05
        static let gemSize: CGFloat = 22
        static let gemRingClearance: CGFloat = 22
        /// Top horizontal speed, the same in both control styles so scores stay fair.
        static let moveSpeed: CGFloat = 260
        /// Slide: ball movement per point of thumb movement.
        static let slideGain: CGFloat = 2
        /// Slide: thumb movement back against the ball's heading that turns it round.
        static let slideReverseDistance: CGFloat = 3
    }

    private var playfield = PlayfieldTheme.dark
    private var isLightTheme = false

    private var gameState: GameState = .title {
        didSet { wake() }
    }
    /// How long nothing on the playfield has moved.
    private var stillTime: TimeInterval = 0
    /// We stopped the view: nothing moves, so no frame is drawn. Saves battery in the menus.
    private var isResting = false
    private var diedAtBottom = false
    private var lastUpdateTime: TimeInterval = 0
    private var elapsed: TimeInterval = 0
    private var score: Int = 0
    private var barsCleared: Int = 0
    /// The part of `barsCleared` that a later start level skipped.
    private var skippedBars = 0
    private var ringsCollected: Int = 0
    private var blastCharge: Int = 0
    /// Times Burst has been used this run — drives 50 / 100 / 150 fill cost.
    private var blastUses: Int = 0
    private var blastCapacity: Int {
        let index = min(blastUses, Constants.blastCapacities.count - 1)
        return Int((Double(Constants.blastCapacities[index]) * runSkills.handling.burstCost).rounded())
    }
    private var skipStreak: Int = 0
    /// Rings already pushed into the lifetime bank this run.
    private var ringsBanked: Int = 0
    /// Extra rings from the Ring Doubler this run; banked with the rest.
    private var bonusRings: Int = 0
    /// Rings this run counts toward the bank: collected plus the doubler's.
    private var ringsEarned: Int { ringsCollected + bonusRings }
    /// Rise speed a head start adds for the whole run.
    private var headStartSpeed: CGFloat = 0
    /// Looks worn this run, read at its start so one running out mid-run waits for the next.
    private var runBurstStyle = BurstStyle.classic
    private var runLandingStyle = LandingStyle.classic
    private var runBarStyle = BarStyle.classic
    /// Score / achievements still need writing when the player leaves game over.
    private var runNeedsFinalize = false
    /// Skip combo points stay here until a safe land; discarded on death.
    private var pendingSkipScore: Int = 0
    /// Sprint, Chain Leap, One Life and Biggest Drop for Game Center.
    private var runStats = RunStats()
    /// Whether the drop started in the lower half, set when the ball leaves a bar.
    private var dropStartedLow = false
    private var animTime: TimeInterval = 0
    private var virtualFloorActive = false
    private var onVirtualFloor = false
    private var virtualFloorY: CGFloat = 0
    private var magnetRemaining: TimeInterval = 0
    private var slowdownRemaining: TimeInterval = 0
    /// Counts down from each Slowdown appearance, collected or not. Kept through Resume.
    private var slowdownSpawnWait: TimeInterval = 0
    /// Lives left, the one being played included; 0 in runs without them.
    private var lives = 0
    /// Lives lost so far in this run.
    private var livesLost = 0
    /// Seconds until the ball is back after losing a life. The bars keep rising.
    private var awayLeft: TimeInterval = 0
    /// The next ball dropping in: how long it has been falling, and from how far above its bar. Only drawn.
    private var drop: (time: TimeInterval, height: CGFloat)?
    /// Seconds of Shield left. The first hit ends it.
    private var shieldRemaining: TimeInterval = 0
    private let bubbleNode = SKSpriteNode(texture: ShieldStyle.bubbleTexture)
    /// Arcade played alone. Map levels have hearts, Practice deaths are free, and matches have their own rules.
    private var hasLives: Bool { playground == nil && match == nil && mapLevel == nil }
    /// Overrides the screen flash colour until the flash ends.
    private var flashColor: SKColor?
    private var doubleSpeedMode: DoubleSpeedMode = .off

    private var level: Int {
        (barsCleared + levelBonusBars) / Constants.barsPerLevel + 1
    }
    /// Gentle first runs (#32): bars rise slower and level 2 comes sooner.
    private var gentleRun = false
    private var levelBonusBars: Int { gentleRun ? NewPlayerHelp.gentleLevelBonusBars : 0 }
    /// Set for a Playground run (#19): no score kept, nothing banked or recorded, free continues.
    private var playground: PlaygroundOptions?
    private var isPlayground: Bool { playground != nil }
    /// A map level being played; nil in Arcade, Practice and matches.
    private var mapLevel: MapLevel?
    /// Learn by playing: a Practice run with bars set out one step at a time.
    private var lesson: LessonRunState?
    /// Map levels: what decides the third star, and the ring share.
    private var levelUsedResume = false
    private var levelUsedBurst = false
    private var levelRingsAppeared = 0
    /// Rings still on bars the ball skipped; they count at 50% toward the stars.
    private var levelRingsSkipped = 0
    private var levelSkippedBars: Set<UUID> = []
    /// What this level run did toward an extra ★★★ goal: combos, full bars, landings.
    private var levelFeats = LevelFeats()
    /// Special bars already counted as landed on.
    private var levelLandedBars: Set<UUID> = []
    /// Gems credited this run, for a boss's double.
    private var levelGemsFound = 0
    /// Course bars passed so far: landed on, skipped or burst.
    private var levelBarsPassed = 0
    /// The gold finish bar is on its way; no bars come after it.
    private var finishSpawned = false
    /// Bosses: seconds until the saw's next rise.
    private var sawWaveWait: TimeInterval = 0
    /// Playground: deaths so far this practice.
    private var playgroundDeaths = 0
    /// Playground: gems picked up this practice, shown in the HUD but never banked.
    private var playgroundGems = 0
    /// After a few quick deaths in a row: this Game Over offers a free resume and a tip.
    private var freeResumeOffered = false
    private var helpTip: NewPlayerHelp.Tip?
    private var riseSpeed: CGFloat = 70
    /// The course: bar N's size, place and pickups come from this seed (#39).
    private var courseSeed: UInt64 = 0
    /// Bars made from the course so far this run.
    private var courseBarIndex = 0
    /// Gap roll of the last bar made, for the space to the next one.
    private var lastGapRoll: Double = 0.5
    private static let gravity: CGFloat = 1600

    /// A Play Nearby match run (#50): seeded course, no pause, resume or Shop boosts.
    private struct MatchRun {
        let seed: UInt64
        let mode: MatchMode
        /// The match's bar level, 0 to 5: which special bars it has.
        let bars: Int
    }
    private var match: MatchRun?
    /// The match this scene plays in; tests have one for each phone.
    var matchEngine = NearbyMatch.shared
    /// Low Ground: seconds in a row in the top third.
    private var highTime: TimeInterval = 0
    /// Sudden Death: speed-ups announced so far.
    private var suddenDeathSteps = 0
    /// Another player's ball: a solid colour of its own, drawn a little behind live.
    private final class Ghost {
        let node: SKSpriteNode
        var track = GhostTrack()
        /// Their bar isn't on this screen: how many bars on the one standing in for it is.
        var standIn: Int?
        /// How far to one side of its place on their screen it is here: screens of different widths
        /// have their bars a little apart. By the bar it was measured at; nil bar: sitting on one.
        var shift: (bar: Int?, x: CGFloat, y: CGFloat)?
        /// The shift it left the last bar with, to go from on the way down.
        var shiftStart: (x: CGFloat, y: CGFloat)?
        /// Where it was drawn last, in the track's terms.
        var last: CGPoint?

        init(color: UIColor) {
            node = SKSpriteNode(texture: BallStyle.texture(color))
        }

        func forget() {
            track = GhostTrack()
            standIn = nil
            shift = nil
            shiftStart = nil
            last = nil
            node.isHidden = true
        }
    }
    private var ghosts: [String: Ghost] = [:]
    /// Out of a match with others still in: the course keeps rising at the shared pace
    /// (seconds since GO) so their balls have something to move over.
    private var spectateClock: TimeInterval?
    /// An attack on its way: its warning is showing.
    private var incomingAttack: MatchAttack?
    private var attackWarningLeft: TimeInterval = 0
    private var speedSpikeLeft: TimeInterval = 0
    private var sawCreepLeft: TimeInterval = 0
    /// How far the saw has risen, eased in and out.
    private var sawRaise: CGFloat = 0
    /// Not on map levels, nor in matches: only some players own it, and it doubles the score.
    private var allowsDoubleSpeed: Bool { mapLevel == nil && match == nil }
    /// 2× effect applies only while armed and the ball is in the lower 75%.
    private var doubleSpeedActive: Bool {
        doubleSpeedMode != .off && allowsDoubleSpeed && isInDoubleSpeedZone
    }
    private var scoreMul: Int { doubleSpeedActive ? 2 : 1 }
    /// Tag Team: the partner is in the run too, so points count ×1.2.
    private var teamBonusOn = false

    /// Points for a pickup, land or skip: 2× in double speed, ×1.2 in Tag Team while
    /// both partners are in.
    private func points(_ base: Int) -> Int {
        let doubled = base * scoreMul
        guard match?.mode.isTeam == true, teamBonusOn else { return doubled }
        return Int((Double(doubled) * MatchRules.bothInBonus).rounded())
    }
    private var speedMul: CGFloat { doubleSpeedActive ? 2 : 1 }
    private var shake: CGFloat = 0
    private var flash: CGFloat = 0
    private var deadTimer: TimeInterval = 0
    private var nextBarY: CGFloat = 0
    /// Matches: where this run's start bar began, and how far the course has risen since.
    /// Bars sit at the same course depth on every phone, whatever its screen height.
    private var courseStartY: CGFloat = 0
    private var courseScroll: CGFloat = 0
    /// Bars keep this far from the sides; ghosts map across the space in between.
    private static let barMargin: CGFloat = 20
    /// Play not yet sent to ChallengeStore.
    private var pendingPlay = PlayDelta()
    /// Resumes in this run at the current price tier; each one doubles the next.
    private var resumesUsed = 0
    private var resumePrice: RingEconomy.ResumePrice {
        RingEconomy.resumePrice(
            resumesEver: LocalLeaderboard.shared.resumesEver,
            fullPriceInRun: resumesUsed
        )
    }
    private var countdownRemaining: TimeInterval = 0

    private var moveInput: MoveInput = .none
    /// Slide: where the ball is heading. Moved by the thumb, clamped between the walls.
    private var slideTargetX: CGFloat = 0
    /// Slide: how far the thumb has moved back against the ball's heading.
    private var slideReverse: CGFloat = 0
    /// Height of the strip below the playfield, fixed for the whole run.
    private var bottomInset: CGFloat = 0
    /// Prototype y (down from the top) of the playfield's bottom edge.
    private var playHeight: CGFloat { size.height - bottomInset }

    private static let resumeDelay: TimeInterval = 3.0

    private let worldNode = SKNode()
    private let ballNode = SKSpriteNode(
        color: .clear,
        size: CGSize(width: Constants.ballRadius * 2, height: Constants.ballRadius * 2)
    )
    private let dangerLine = SKShapeNode()
    private let dangerWash = SKShapeNode()
    private let sawNode = SKNode()
    private let flashNode = SKSpriteNode(color: .white, size: .zero)
    private let virtualFloorNode = SKShapeNode()
    /// Learn by playing: the pale ball that shows the move.
    private lazy var lessonGuideNode: SKSpriteNode = {
        let node = SKSpriteNode(texture: BallStyle.texture(BallStyle.orange))
        node.size = ballNode.size
        node.zPosition = 9.5
        return node
    }()
    /// Learn by playing: rises with the bars, so the pale ball keeps its place among them.
    private let lessonGuideHolder = SKNode()
    /// Learn by playing: the lower half, lit while the goal is to land in it.
    private let lessonHalfNode = SKNode()

    private var bars: [BarData] = []
    private var barNodes: [SKShapeNode] = []
    private var onBar: BarData?

    /// Arcade hurdles and the ball's handling this run (#31). `.none` gives the game as it
    /// was: map levels, lessons, matches and plain practice use it.
    private var runSkills = RunSkills.none
    #if DEBUG
    private var demoStarted = false
    /// The bar the demo ball is walking off, and which way.
    private var demoLeaving: (bar: SKShapeNode, input: MoveInput)?
    #endif
    /// Asked as a single Arcade run starts; replaced in tests.
    var arcadeSkills: () -> RunSkills = { ProgressStore.shared.beginArcadeRun() }
    /// The course of a run that isn't a match or a map level; replaced in tests.
    var newCourseSeed: () -> UInt64 = { Course.newSeed() }
    /// Skills for the next practice run only (Try it, Practice on a bar).
    var nextPracticeSkills: RunSkills?
    /// Bars and handling for the bars picked on the Practice page.
    var practiceSkills: (Set<BarKind>) -> RunSkills = { ProgressStore.shared.practiceSkills(picked: $0) }
    /// Safe landings on each hurdle this run, toward bar mastery.
    private var runLandings: [BarKind: Int] = [:]
    /// The hurdle the ball last touched, and when; a death soon after is put down to it.
    private var lastHurdleTouch: (bar: BarKind, at: TimeInterval)?
    /// Seconds the ball still slides after an ice bar, and is still slow after a sticky one.
    private var iceLeft: TimeInterval = 0
    private var stickyLeft: TimeInterval = 0
    /// Off a hot bar in time: the ball is faster for a while.
    private var boostLeft: TimeInterval = 0
    private var boostTime: TimeInterval { Handling.hotBoostTime(at: rampShare(.hot)) }
    /// How long they last at this level.
    private var iceTime: TimeInterval { effectTime(from: .ice) }
    private var stickyTime: TimeInterval { effectTime(from: .sticky) }
    /// While a bouncy bar's throw lasts: its speeds against the bars, and the bars' own speed last frame.
    private var jellyFlight: (up: CGFloat, side: CGFloat, rise: CGFloat)?
    private let heatNode = BallHeatNode(ballRadius: Constants.ballRadius)
    /// How hot the ball looks: 1 is when a hot bar burns it.
    private var ballHeat: CGFloat = 0
    private weak var flamesNode: SKNode?
    private let iceNode = BallEffectNode(.ice, ballRadius: Constants.ballRadius)
    private let stickyNode = BallEffectNode(.sticky, ballRadius: Constants.ballRadius)
    private let fireNode = BallEffectNode(.fire, ballRadius: Constants.ballRadius)
    /// The hurdle that ended the run.
    private var deathBar: BarKind?
    /// The level when the run's first Resume was used; nil before one.
    private var levelAtFirstResume: Int?
    /// Hurdles already checked this run for the "new bar" card.
    private var announcedBars: Set<BarKind> = []
    /// A hot bar burned the ball this frame.
    private var hotBurned = false
    /// The ability lent for this run, if any.
    var currentTaste: Ability? { runSkills.taste }
    private var crumbleTime: TimeInterval {
        match == nil ? runSkills.handling.crumbleTime(at: rampShare(.crumbling)) : Handling.matchCrumbleTime
    }
    private var hotTime: TimeInterval {
        match == nil ? runSkills.handling.hotTime(at: rampShare(.hot)) : Handling.matchHotTime
    }
    private func effectTime(from kind: BarKind) -> TimeInterval { runSkills.handling.effectTime(at: rampShare(kind)) }

    /// How far along `kind` is from its gentlest (0) to its hardest (1).
    private func rampShare(_ kind: BarKind) -> Double {
        if let mapLevel, let hurdle = kind.hurdle { return BarRamp.share(mapLevel: mapLevel.number, hurdle: hurdle) }
        return BarRamp.share(level: level, from: kind.fromLevel)
    }
    private var usesArcadeHurdles: Bool { mapLevel == nil && !runSkills.plan.allowed.isEmpty }
    private static let hotColor = SKColor(red: 0.95, green: 0.31, blue: 0.32, alpha: 1)
    private static let sawBarColor = SKColor(red: 0.84, green: 0.14, blue: 0.18, alpha: 1)

    private var ballX: CGFloat = 0
    private var ballY: CGFloat = 0
    private var ballVX: CGFloat = 0
    private var ballVY: CGFloat = 0

    private struct RingData {
        let node: SKSpriteNode
        let localX: CGFloat
    }

    private struct BarData {
        let id: UUID
        var x: CGFloat
        var y: CGFloat
        var w: CGFloat
        let h: CGFloat
        let node: SKShapeNode
        let shadow: SKShapeNode
        var rings: [RingData]
        /// Collecting all of its rings by touch pays the Sweep.
        var sweepable: Bool
        var magnetNode: SKSpriteNode?
        var magnetLocalX: CGFloat
        var hasMagnet: Bool
        var slowdownNode: SKSpriteNode?
        var slowdownLocalX: CGFloat
        var hasSlowdown: Bool
        var gemNode: SKSpriteNode?
        var gemLocalX: CGFloat
        var hasGem: Bool
        var scored: Bool
        /// Matches: the bar's place in the shared course (-1 for the start bar), so other
        /// phones can draw a ball on the same bar. Nil for bars only this phone has.
        var courseIndex: Int? = nil
        /// Map levels: how the bar behaves; nil is a plain bar.
        var hurdle: Hurdle? = nil
        /// The gold bar that ends a map level.
        var isFinish = false
        /// Moving bars: the middle of the swing and how far it goes.
        var baseX: CGFloat = 0
        var moveAmp: CGFloat = 0
        /// Moving and blinking bars: where in the cycle the bar starts.
        var phase: CGFloat = 0
        /// Conveyor: -1 pushes left, 1 right.
        var direction: CGFloat = 1
        /// Crumbling: seconds left once the ball has landed.
        var crumbleLeft: TimeInterval? = nil
        /// Blinking: false while faded out; the ball falls through. A ghost bar never is.
        var solid = true
        /// Instead of a blinking bar everywhere but in matches: nothing to stand on, the ball goes straight through.
        var isGhost = false
        /// The ball has been through it.
        var ghostIsSpent = false
        /// Bouncy: how it throws the ball, and to which side (-1 left, 1 right).
        var jelly = JellyThrow.up
        var jellySide: CGFloat = 0
        /// Arcade: the bar's type; `plain` in map levels, which use `hurdle` alone.
        var kind = BarKind.plain
        /// Hot: seconds left while the ball stays on it; nil when the ball is off.
        var hotLeft: TimeInterval? = nil
        /// Saw: the end of the bar above that sticks out past the blades, and which side it is on.
        var openEdge: CGFloat = 0
        /// Saw bars: where a ball that missed the bar above comes down, on the open side; `openEdge` when none can.
        var fallsFrom: CGFloat = 0
        var opensRight = true
        /// A Life or a Shield waiting on the bar, and where.
        var saving: Lives.Pickup? = nil
        var savingNode: SKSpriteNode? = nil
        var savingLocalX: CGFloat = 0
        /// The ball dropped through it when its Shield broke at the top line: it can't be landed on again.
        var passed = false
    }

    override func didMove(to view: SKView) {
        // Clear: the playfield colour, or a map zone's scene, is drawn behind the view (PlayBackdrop).
        backgroundColor = .clear
        view.allowsTransparency = true
        view.preferredFramesPerSecond = framesPerSecond
        NotificationCenter.default.addObserver(self, selector: #selector(wake), name: UIApplication.didBecomeActiveNotification, object: nil)
        anchorPoint = .zero
        addChild(worldNode)

        ballNode.zPosition = 10
        ballNode.name = "ball"
        worldNode.addChild(ballNode)

        bubbleNode.size = CGSize(width: Lives.bubbleSize, height: Lives.bubbleSize)
        // Behind the ball, so the ball keeps its colour.
        bubbleNode.zPosition = 9.5
        bubbleNode.isHidden = true
        worldNode.addChild(bubbleNode)
        heatNode.zPosition = 10.35
        worldNode.addChild(heatNode)
        for node in [iceNode, stickyNode, fireNode] {
            node.zPosition = 10.2
            worldNode.addChild(node)
        }

        dangerLine.fillColor = playfield.danger.withAlphaComponent(0.5)
        dangerLine.strokeColor = .clear
        dangerLine.zPosition = 5
        addChild(dangerLine)

        dangerWash.fillColor = playfield.danger.withAlphaComponent(0.08)
        dangerWash.strokeColor = .clear
        dangerWash.zPosition = 4
        addChild(dangerWash)

        // In front of the bars and the ball: bars rise out from behind it.
        sawNode.zPosition = 11
        addChild(sawNode)

        flashNode.alpha = 0
        flashNode.zPosition = 100
        flashNode.anchorPoint = .zero
        addChild(flashNode)

        virtualFloorNode.fillColor = Constants.ringGold.withAlphaComponent(0.85)
        virtualFloorNode.strokeColor = Constants.ringGold
        virtualFloorNode.lineWidth = 1
        virtualFloorNode.zPosition = 3
        virtualFloorNode.alpha = 0
        virtualFloorNode.isHidden = true
        worldNode.addChild(virtualFloorNode)

        Haptics.prepare()
        layoutChrome()
        recoverSavedRun()
        setupTitle()
        publishSession()
    }

    /// How often a run is drawn (`Graphics`). Set on the view too: SpriteView keeps the first one.
    var framesPerSecond = 60 {
        didSet { if framesPerSecond != oldValue { view?.preferredFramesPerSecond = framesPerSecond } }
    }

    /// Draws frames again: at once if resting, and for a moment more before the next rest.
    @objc private func wake() {
        stillTime = 0
        // Drawing isn't allowed in the background; `didBecomeActive` calls again.
        guard isResting, UIApplication.shared.applicationState != .background else { return }
        isResting = false
        view?.isPaused = false
    }

    /// Stops the view once nothing on the playfield moves: behind the menus and while paused.
    /// SpriteView's own `isPaused` does nothing once the scene runs.
    private func restIfStill(dt: TimeInterval) {
        let wait: TimeInterval
        switch gameState {
        case .title, .paused: wait = 0.5
        // Its flash, rays and pieces finish first.
        case .cleared: wait = 4
        case .countdown, .play, .dead: return
        }
        #if DEBUG
        // The demo starts by itself from the title.
        if demoBars != nil, gameState == .title { return }
        #endif
        stillTime += dt
        guard stillTime >= wait else { return }
        isResting = true
        view?.isPaused = true
    }

    override func didChangeSize(_ oldSize: CGSize) {
        wake()
        layoutChrome()
        flashNode.size = size
        if gameState == .title {
            setupTitle()
        }
    }

    private func layoutChrome() {
        dangerLine.path = CGPath(rect: CGRect(x: 0, y: size.height - 3, width: size.width, height: 3), transform: nil)
        dangerWash.path = CGPath(rect: CGRect(x: 0, y: size.height - 36, width: size.width, height: 36), transform: nil)
        layoutSaw()
        flashNode.size = size
        flashNode.position = .zero
        layoutVirtualFloor()
    }

    private func layoutSaw() {
        sawNode.removeAllChildren()
        sawNode.position = CGPoint(x: 0, y: bottomInset)
        guard size.width > 0 else { return }
        let spins = !UIAccessibility.isReduceMotionEnabled
        for (i, x) in SawStyle.bladeCenters(width: size.width).enumerated() {
            let blade = SKSpriteNode(texture: SawStyle.bladeTexture)
            blade.size = CGSize(width: SawStyle.bladeSide, height: SawStyle.bladeSide)
            blade.position = CGPoint(x: x, y: Constants.sawHeight - SawStyle.bladeSide / 2)
            // Neighbors face and turn opposite ways.
            let facing: CGFloat = i.isMultiple(of: 2) ? 1 : -1
            blade.xScale *= facing
            if spins {
                blade.run(.repeatForever(.rotate(byAngle: -2 * .pi * facing, duration: 5)))
            }
            sawNode.addChild(blade)
        }
        let base = SKSpriteNode(texture: SawStyle.baseTexture(width: size.width))
        base.size = CGSize(width: size.width, height: SawStyle.baseHeight)
        base.anchorPoint = .zero
        base.zPosition = 1
        sawNode.addChild(base)
    }

    private var ballMinX: CGFloat { Constants.ballRadius + 4 }
    private var ballMaxX: CGFloat { size.width - Constants.ballRadius - 4 }

    /// Reach of the saw teeth, measured from the top of the screen.
    private var sawTop: CGFloat { playHeight - Constants.sawHeight - sawRaise }

    private func layoutVirtualFloor() {
        virtualFloorY = playHeight - Constants.virtualFloorInset
        let h: CGFloat = 5
        let skY = size.height - virtualFloorY - h / 2
        virtualFloorNode.path = CGPath(
            rect: CGRect(x: 0, y: -h / 2, width: size.width, height: h),
            transform: nil
        )
        virtualFloorNode.position = CGPoint(x: 0, y: skY)
    }

    func applyTheme(isLight: Bool) {
        guard isLightTheme != isLight else { return }
        wake()
        isLightTheme = isLight
        playfield = PlayfieldTheme.resolve(isLight: isLight)
        dangerLine.fillColor = playfield.danger.withAlphaComponent(0.5)
        dangerWash.fillColor = playfield.danger.withAlphaComponent(0.08)
        for i in bars.indices {
            applyBarAppearance(&bars[i])
            if bars[i].isFinish {
                bars[i].node.enumerateChildNodes(withName: Self.finishInkName) { node, _ in
                    (node as? SKSpriteNode)?.color = self.playfield.ink
                }
            }
        }
        virtualFloorNode.fillColor = Constants.ringGold.withAlphaComponent(0.85)
        virtualFloorNode.strokeColor = Constants.ringGold
        syncBallNode()
    }

    // MARK: - Setup

    private func removeNodes(of bar: BarData) {
        bar.node.removeFromParent()
        bar.shadow.removeFromParent()
        for ring in bar.rings {
            ring.node.removeFromParent()
        }
        bar.magnetNode?.removeFromParent()
        bar.slowdownNode?.removeFromParent()
        bar.gemNode?.removeFromParent()
        bar.savingNode?.removeFromParent()
    }

    private func clearBars() {
        for bar in bars {
            removeNodes(of: bar)
        }
        bars.removeAll()
        barNodes.removeAll()
        onBar = nil
    }

    private func makeMagnetNode() -> SKSpriteNode {
        let node = SKSpriteNode(texture: MagnetStyle.gameTexture())
        node.size = CGSize(width: Constants.magnetSize, height: Constants.magnetSize)
        node.zPosition = 9
        node.name = "magnet"
        worldNode.addChild(node)
        return node
    }

    private func makeSlowdownNode() -> SKSpriteNode {
        let node = SKSpriteNode(texture: SlowdownStyle.gameTexture())
        node.size = CGSize(width: Constants.slowdownSize, height: Constants.slowdownSize)
        node.zPosition = 9
        node.name = "slowdown"
        worldNode.addChild(node)
        return node
    }

    private func makeGemNode() -> SKSpriteNode {
        let node = SKSpriteNode(texture: GemStyle.gameTexture())
        node.size = CGSize(width: Constants.gemSize, height: Constants.gemSize)
        node.zPosition = 9
        node.name = "gem"
        worldNode.addChild(node)
        return node
    }

    private func makeSavingNode(_ pickup: Lives.Pickup) -> SKSpriteNode {
        let side = pickup == .life ? Lives.lifeSize : Lives.shieldSize
        let node = SKSpriteNode(texture: pickup == .life ? ShieldStyle.lifeTexture : ShieldStyle.shieldTexture)
        node.size = CGSize(width: side, height: side)
        node.zPosition = 9
        node.name = pickup == .life ? "life" : "shield"
        worldNode.addChild(node)
        return node
    }

    /// The Life or Shield on a new bar: by its place in the course, so a seed always has them on the same bars.
    private func savingPickup(courseIndex: Int?, roll: Double) -> Lives.Pickup? {
        guard let index = courseIndex, hasLives || (isPlayground && lesson == nil) else { return nil }
        if hasLives, Lives.hasLife(seed: courseSeed, index: index) { return .life }
        if playground?.shieldOften == true {
            let comes = index % 2 == 0 && shieldRemaining <= 0 && !bars.contains { $0.saving == .shield }
                && CGFloat(roll) < PlaygroundOptions.oftenChance
            return comes ? .shield : nil
        }
        return Lives.hasShield(seed: courseSeed, index: index) ? .shield : nil
    }

    private func shouldSpawnGem(roll: Double) -> Bool {
        // None in matches.
        guard match == nil else { return false }
        guard !bars.contains(where: { $0.hasGem }) else { return false }
        if let mapLevel, !mapLevel.gems { return false }
        let chance = playground?.gemsOften == true ? PlaygroundOptions.oftenChance : Constants.gemSpawnChance
        return CGFloat(roll) < chance
    }

    private var magnetPickupOnScreen: Bool {
        bars.contains { $0.hasMagnet }
    }

    private var slowdownPickupOnScreen: Bool {
        bars.contains { $0.hasSlowdown }
    }

    private func shouldSpawnMagnet(roll: Double) -> Bool {
        let often = playground?.magnetOften == true
        guard often || (mapLevel.map(\.magnets) ?? (level >= Constants.magnetMinLevel)) else { return false }
        guard magnetRemaining <= 0 else { return false }
        guard !magnetPickupOnScreen else { return false }
        return CGFloat(roll) < (often ? PlaygroundOptions.oftenChance : Constants.magnetSpawnChance)
    }

    private func shouldSpawnSlowdown(roll: Double) -> Bool {
        let often = playground?.slowdownOften == true
        guard often || (mapLevel.map(\.slowdowns) ?? (level >= Constants.slowdownMinLevel)) else { return false }
        guard slowdownRemaining <= 0 else { return false }
        guard !slowdownPickupOnScreen else { return false }
        guard often || slowdownSpawnWait <= 0 else { return false }
        return CGFloat(roll) < (often ? PlaygroundOptions.oftenChance : Constants.slowdownSpawnChance)
    }

    private func makeBarNode(width: CGFloat) -> (SKShapeNode, SKShapeNode) {
        let node = SKShapeNode(rectOf: CGSize(width: width, height: Constants.barHeight), cornerRadius: Constants.barHeight / 2)
        node.zPosition = 2

        let shadow = SKShapeNode(rectOf: CGSize(width: width, height: Constants.barHeight), cornerRadius: Constants.barHeight / 2)
        shadow.strokeColor = .clear
        shadow.zPosition = 1
        styleBar(node, shadow: shadow)

        worldNode.addChild(node)
        worldNode.addChild(shadow)
        return (node, shadow)
    }

    private func makeRingNode() -> SKSpriteNode {
        // Exact same drawing as the top HUD ring (SwiftUI → texture).
        let node = SKSpriteNode(texture: RingStyle.gameTexture())
        node.size = CGSize(width: RingStyle.gameSize, height: RingStyle.gameSize)
        node.zPosition = 8
        node.name = "ring"
        worldNode.addChild(node)
        return node
    }

    /// 0–4 rings; most bars carry several.
    private func rollRingCount(forWidth w: CGFloat, roll: Double) -> Int {
        if playground?.manyRings == true {
            return w >= 120 ? Constants.maxRingsPerBar : 3
        }
        if roll < 0.10 { return 0 }
        if roll < 0.32 { return 1 }
        if roll < 0.60 { return 2 }
        if roll < 0.82 { return 3 }
        return w >= 120 ? Constants.maxRingsPerBar : 3
    }

    private func makeRings(count: Int, barWidth w: CGFloat) -> [RingData] {
        guard count > 0 else { return [] }
        var rings: [RingData] = []
        rings.reserveCapacity(count)
        // Tight group in the middle of the bar, whatever its width.
        let firstX = w * 0.5 - CGFloat(count - 1) * Constants.ringSpacing * 0.5
        for i in 0..<count {
            let localX = firstX + CGFloat(i) * Constants.ringSpacing
            rings.append(RingData(node: makeRingNode(), localX: min(w - 8, max(8, localX))))
        }
        return rings
    }

    private func addBar(
        x: CGFloat,
        y: CGFloat,
        w: CGFloat,
        scored: Bool = false,
        ringCount: Int? = nil,
        rolls: BarRolls = .none,
        courseIndex: Int? = nil,
        hurdle: Hurdle? = nil,
        isFinish: Bool = false,
        kind: BarKind = .plain
    ) -> BarData {
        let (node, shadow) = makeBarNode(width: w)
        // Nothing to fetch from a saw bar's blades.
        let bare = scored || kind == .saw
        let count = ringCount ?? (bare ? 0 : rollRingCount(forWidth: w, roll: rolls.rings))
        var rings = makeRings(count: count, barWidth: w)
        // At most one of Life, Shield, magnet, slowdown and gem, checked in that order.
        let saving = bare ? nil : savingPickup(courseIndex: courseIndex, roll: rolls.pick)
        let spawnMagnet = !bare && saving == nil && shouldSpawnMagnet(roll: rolls.magnet)
        let spawnSlowdown = !bare && saving == nil && !spawnMagnet && shouldSpawnSlowdown(roll: rolls.slowdown)
        if spawnSlowdown { slowdownSpawnWait = Constants.slowdownSpawnInterval }
        let spawnGem = !bare && saving == nil && !spawnMagnet && !spawnSlowdown && shouldSpawnGem(roll: rolls.gem)
        let savingLocalX = saving == nil ? w * 0.5 : giftSlotX(barWidth: w, rings: rings)
        if saving != nil {
            dropRings(&rings, coveredAt: savingLocalX)
        }
        let gemLocalX = spawnGem ? giftSlotX(barWidth: w, rings: rings) : w * 0.5
        if spawnGem {
            dropRings(&rings, coveredAt: gemLocalX)
        }
        let magnetLocalX = spawnMagnet
            ? giftSlotX(barWidth: w, rings: rings)
            : w * 0.5
        if spawnMagnet {
            dropRings(&rings, coveredAt: magnetLocalX)
        }
        let slowdownLocalX = spawnSlowdown
            ? giftSlotX(barWidth: w, rings: rings, avoidX: [])
            : w * 0.5
        var bar = BarData(
            id: UUID(),
            x: x,
            y: y,
            w: w,
            h: Constants.barHeight,
            node: node,
            shadow: shadow,
            rings: rings,
            sweepable: rings.count >= Constants.sweepMinRings,
            magnetNode: spawnMagnet ? makeMagnetNode() : nil,
            magnetLocalX: magnetLocalX,
            hasMagnet: spawnMagnet,
            slowdownNode: spawnSlowdown ? makeSlowdownNode() : nil,
            slowdownLocalX: slowdownLocalX,
            hasSlowdown: spawnSlowdown,
            gemNode: spawnGem ? makeGemNode() : nil,
            gemLocalX: gemLocalX,
            hasGem: spawnGem,
            scored: scored
        )
        bar.courseIndex = courseIndex
        bar.hurdle = hurdle
        bar.kind = kind
        bar.isFinish = isFinish
        bar.saving = saving
        bar.savingNode = saving.map { makeSavingNode($0) }
        bar.savingLocalX = savingLocalX
        if hurdle != nil || isFinish {
            setUpHurdle(&bar, rolls: rolls)
        }
        if kind == .saw {
            addBlades(to: bar)
        }
        // Matches keep the blinking bar: Android and older versions play the same course.
        if hurdle == .blinking, match == nil {
            bar.isGhost = true
            bar.solid = false
        }
        if HurdleStyle.draws(hurdle) || bar.kind == .hot || bar.isGhost {
            addHurdleLook(to: bar)
        }
        if mapLevel != nil {
            levelRingsAppeared += bar.rings.count
        }
        applyBarAppearance(&bar)
        positionBar(&bar)
        bars.append(bar)
        return bar
    }

    /// A saw bar's striped body, and its blades standing half out of the top.
    private func addBlades(to bar: BarData) {
        let body = SKSpriteNode(texture: SawStyle.barTexture(width: bar.w, height: bar.h))
        body.size = CGSize(width: bar.w, height: bar.h)
        body.zPosition = 0.5
        bar.node.addChild(body)
        let spins = !UIAccessibility.isReduceMotionEnabled
        for (i, x) in SawStyle.barBladeCenters(width: bar.w).enumerated() {
            let blade = SKSpriteNode(texture: SawStyle.bladeTexture)
            blade.size = CGSize(width: SawStyle.barBladeSide, height: SawStyle.barBladeSide)
            blade.position = CGPoint(x: x - bar.w / 2, y: bar.h / 2)
            // Behind the bar, in front of its shadow.
            blade.zPosition = -0.5
            let facing: CGFloat = i.isMultiple(of: 2) ? 1 : -1
            blade.xScale *= facing
            if spins {
                blade.run(.repeatForever(.rotate(byAngle: -2 * .pi * facing, duration: 5)))
            }
            bar.node.addChild(blade)
        }
    }

    /// Map levels: the hurdle's motion, its marks and the finish label.
    private func setUpHurdle(_ bar: inout BarData, rolls: BarRolls) {
        bar.phase = CGFloat(rolls.side) * 2 * .pi
        bar.direction = rolls.side < 0.5 ? -1 : 1
        if bar.isFinish {
            addFinishPlaque(to: bar)
            addFinishScene(to: bar)
            return
        }
        switch bar.hurdle {
        case .moving?:
            let margin = Self.barMargin
            bar.moveAmp = max(0, min(64, (size.width - bar.w - 2 * margin) / 2))
            bar.baseX = min(max(bar.x, margin + bar.moveAmp), size.width - bar.w - margin - bar.moveAmp)
            bar.x = bar.baseX + bar.moveAmp * sin(bar.phase)
        case .bouncy? where match == nil:
            let stage = mapLevel.map { JellyThrow.stage(mapLevel: $0.number) } ?? JellyThrow.stage(level: level)
            aimJelly(&bar, JellyThrow.pick(stage: stage, roll: rolls.side))
        default:
            break
        }
    }

    /// Which side a bouncy bar throws to, by the bar right above it. Straight up when there is no good side.
    private func aimJelly(_ bar: inout BarData, _ wanted: JellyThrow) {
        guard wanted != .up, let above = bars.filter({ $0.y < bar.y }).max(by: { $0.y < $1.y }), !above.isFinish else { return }
        // A moving bar by the middle of its swing.
        let aboveX = above.moveAmp > 0 ? above.baseX : above.x
        let middle = bar.x + bar.w / 2
        if wanted == .onto, above.solid, above.kind != .saw {
            let up = CGFloat(Handling.standard.bounceSpeed * JellyThrow.ontoLift)
            let gap = bar.y - above.y
            // Where the ball is when it comes down to the bar above.
            let time = (up + max(0, up * up - 2 * Self.gravity * gap).squareRoot()) / Self.gravity
            let reach = up * CGFloat(JellyThrow.slope) * time
            let lands = [CGFloat(-1), 1].first { middle + $0 * reach > aboveX && middle + $0 * reach < aboveX + above.w }
            bar.jelly = .onto
            bar.jellySide = lands ?? (aboveX + above.w / 2 < middle ? -1 : 1)
            return
        }
        // Room for the ball between the bar and the wall, and nothing over it.
        let room = 3 * Constants.ballRadius
        let sides = [(CGFloat(-1), bar.x, bar.x - room), (1, size.width - bar.x - bar.w, bar.x + bar.w + room)].filter { _, free, x in
            free >= room && !(x > aboveX && x < aboveX + above.w)
        }
        guard let side = sides.max(by: { $0.1 < $1.1 }) else { return }
        bar.jelly = .aside
        bar.jellySide = side.0
    }

    /// The bouncy bar throws the ball, always as high above the bar, however fast the bars rise.
    private func throwOff(_ bar: BarData) {
        var kind = bar.jelly
        var up = CGFloat(runSkills.handling.bounceSpeed)
        // The most that keeps the ball off the top line.
        let free = ballY - Constants.ballRadius - Constants.topDeathLine - 12
        let most = max(100, (2 * Self.gravity * max(0, free)).squareRoot() - riseSpeed)
        if kind == .onto { up *= CGFloat(JellyThrow.ontoLift) }
        if up > most {
            // No room for a throw to the side.
            kind = .up
            up = min(CGFloat(runSkills.handling.bounceSpeed), most)
        }
        jellyFlight = (up, kind == .up ? 0 : bar.jellySide * up * CGFloat(JellyThrow.slope), riseSpeed)
        ballVY = -up - riseSpeed
    }

    /// A throw ends when the ball is back at the height it was thrown from, or on something.
    private func updateJellyFlight(dt: CGFloat) {
        guard let flight = jellyFlight else { return }
        guard onBar == nil, !onVirtualFloor, ballVY + flight.rise < flight.up else {
            jellyFlight = nil
            return
        }
        // The bars changed speed (2x, Slowdown): the throw keeps its height above them.
        ballVY -= riseSpeed - flight.rise
        jellyFlight?.rise = riseSpeed
        ballX += flight.side * dt
        // The thumb steers from there.
        slideTargetX = min(max(slideTargetX + flight.side * dt, ballMinX), ballMaxX)
    }

    private static let ghostName = "ghost", ghostLitName = "ghostLit"
    private static let warmName = "warm", glowName = "glow"
    private static let cracksName = "cracks", jellyName = "jelly"
    private static let trailNames = ["trail0", "trail1"], leftArrowsName = "arrowsLeft", rightArrowsName = "arrowsRight"

    /// The conveyor's belt, the cracked rock or the jelly, over the bar's own shape.
    private func addHurdleLook(to bar: BarData) {
        let moves = !UIAccessibility.isReduceMotionEnabled
        let top = bar.h / 2
        @discardableResult
        func add(_ image: UIImage, y: CGFloat, z: CGFloat) -> SKSpriteNode {
            let node = SKSpriteNode(texture: HurdleStyle.texture(image), size: image.size)
            node.position = CGPoint(x: 0, y: y)
            node.zPosition = z
            bar.node.addChild(node)
            return node
        }
        if bar.isGhost {
            let y = top - HurdleStyle.plainHeight / 2
            let sheet = add(HurdleStyle.ghost(width: bar.w, isLit: false), y: y, z: 0.4)
            sheet.name = Self.ghostName
            if moves {
                let away = SKAction.group([.fadeAlpha(to: 0.6, duration: 0.9), .moveTo(y: y - 1.5, duration: 0.9)])
                let back = SKAction.group([.fadeAlpha(to: 1, duration: 0.9), .moveTo(y: y + 1.5, duration: 0.9)])
                away.timingMode = .easeInEaseOut
                back.timingMode = .easeInEaseOut
                sheet.run(.repeatForever(.sequence([away, back])))
            }
            let lit = add(HurdleStyle.ghost(width: bar.w, isLit: true), y: y, z: 0.5)
            lit.name = Self.ghostLitName
            lit.alpha = 0
            return
        }
        if bar.kind == .hot {
            let y = top - HurdleStyle.lavaHeight / 2
            add(HurdleStyle.lavaRock(width: bar.w), y: y, z: 0.4)
            let warm = add(HurdleStyle.lavaCracks(width: bar.w, isHot: false), y: y, z: 0.5)
            warm.name = Self.warmName
            let glow = add(HurdleStyle.lavaCracks(width: bar.w, isHot: true), y: y, z: 0.6)
            glow.name = Self.glowName
            showHeat(0, of: bar)
            return
        }
        switch bar.hurdle {
        case .moving?:
            add(HurdleStyle.movingBody(width: bar.w), y: 0, z: 0.4)
            let trail = HurdleStyle.trail(width: bar.w)
            for (index, name) in Self.trailNames.enumerated() where moves {
                let piece = add(trail, y: 0, z: 0.3 - 0.1 * CGFloat(index))
                piece.name = name
                piece.alpha = 0
            }
            let x = bar.w / 2 - HurdleStyle.arrowsInset - HurdleStyle.arrowsSize.width / 2
            for (name, side) in [(Self.leftArrowsName, -1), (Self.rightArrowsName, 1)] as [(String, CGFloat)] {
                let arrows = add(HurdleStyle.arrows(pointingRight: side > 0), y: 0, z: 0.5)
                arrows.position.x = side * x
                arrows.name = name
            }
        case .icy?:
            add(HurdleStyle.iceBody(width: bar.w), y: 0, z: 0.4)
            guard moves else { break }
            let shine = SKSpriteNode(texture: HurdleStyle.shineTexture, size: HurdleStyle.shineSize)
            // Stays inside the round ends, so nothing has to cut it off.
            let reach = max(0, bar.w / 2 - 16)
            shine.position = CGPoint(x: -reach, y: 0)
            shine.zPosition = 0.5
            shine.alpha = 0
            let run = SKAction.moveTo(x: reach, duration: 1.1)
            run.timingMode = .easeInEaseOut
            shine.run(.repeatForever(.sequence([
                .moveTo(x: -reach, duration: 0),
                .group([run, .sequence([.fadeIn(withDuration: 0.2), .wait(forDuration: 0.7), .fadeOut(withDuration: 0.2)])]),
                .wait(forDuration: 0.9)
            ])))
            bar.node.addChild(shine)
        case .conveyor?:
            let middle = top - HurdleStyle.conveyorHeight / 2
            add(HurdleStyle.conveyorBody(width: bar.w), y: middle, z: 0.4)
            let run = HurdleStyle.beltRun(width: bar.w)
            let edge = HurdleStyle.conveyorHeight / 2 - HurdleStyle.beltInset - HurdleStyle.cleatHeight / 2
            // The top runs the way it pushes, and the bottom comes back.
            for (strip, height, y, way) in [
                (HurdleStyle.Strip.cleats, HurdleStyle.cleatHeight, edge, bar.direction),
                (.cleats, HurdleStyle.cleatHeight, -edge, -bar.direction),
                (.arrows, HurdleStyle.arrowHeight, 0, bar.direction)
            ] {
                let turn = HurdleStyle.beltFrames(strip, run: run)
                let node = SKSpriteNode(texture: turn[0], size: CGSize(width: run, height: height))
                node.position = CGPoint(x: 0, y: middle + y)
                node.zPosition = 0.5
                // The arrows are drawn pointing right.
                let mirrored = strip == .arrows && way < 0
                if mirrored { node.xScale = -1 }
                if moves {
                    let frames = way > 0 || mirrored ? turn : turn.reversed()
                    node.run(.repeatForever(.animate(with: frames, timePerFrame: 1 / HurdleStyle.beltSpeed)))
                }
                bar.node.addChild(node)
            }
            for side in [-1, 1] as [CGFloat] {
                let roller = SKSpriteNode(texture: HurdleStyle.rollerTexture, size: CGSize(width: HurdleStyle.rollerSide, height: HurdleStyle.rollerSide))
                roller.position = CGPoint(x: side * (bar.w - HurdleStyle.conveyorHeight) / 2, y: middle)
                roller.zPosition = 0.6
                if moves { roller.run(.repeatForever(.rotate(byAngle: -2 * .pi * bar.direction, duration: 0.8))) }
                bar.node.addChild(roller)
            }
        case .crumbling?:
            let y = top - HurdleStyle.rockHeight / 2
            add(HurdleStyle.rockBar(width: bar.w, broken: false), y: y, z: 0.4)
            let cracks = add(HurdleStyle.rockBar(width: bar.w, broken: true), y: y, z: 0.5)
            cracks.name = Self.cracksName
            cracks.alpha = 0
        case .bouncy?:
            add(HurdleStyle.tray(width: bar.w), y: top - HurdleStyle.bouncyHeight + HurdleStyle.trayHeight / 2, z: 0.5)
            let jelly = add(HurdleStyle.jelly(width: bar.w), y: top - HurdleStyle.jellyHeight, z: 0.4)
            jelly.anchorPoint = CGPoint(x: 0.5, y: 0)
            jelly.name = Self.jellyName
            if match == nil {
                let isHard = bar.jelly == .onto
                let arrow = SKSpriteNode(texture: HurdleStyle.texture(HurdleStyle.jellyArrow(isHard: isHard)), size: HurdleStyle.jellyArrowSize)
                arrow.position = CGPoint(x: 0, y: HurdleStyle.jellyHeight / 2)
                arrow.zPosition = 0.05
                arrow.zRotation = .pi / 2 - bar.jellySide * .pi / 4
                jelly.addChild(arrow)
            }
        case .sticky?:
            add(HurdleStyle.goo(width: bar.w), y: top - HurdleStyle.gooHeight / 2, z: 0.5)
            for (index, place) in HurdleStyle.dripPlaces(width: bar.w).enumerated() {
                let drip = SKSpriteNode(texture: HurdleStyle.dripTexture, size: HurdleStyle.dripSize)
                drip.anchorPoint = CGPoint(x: 0.5, y: 1)
                drip.position = CGPoint(x: place.x - bar.w / 2, y: top - HurdleStyle.gooHeight + HurdleStyle.dripOverlap)
                drip.zPosition = 0.6
                drip.yScale = place.scale
                if moves {
                    // Each stretches and draws back in its own time.
                    let long = SKAction.scaleY(to: place.scale * 1.35, duration: 0.9 + 0.2 * Double(index % 3))
                    let short = SKAction.scaleY(to: place.scale * 0.8, duration: 0.7)
                    long.timingMode = .easeInEaseOut
                    short.timingMode = .easeInEaseOut
                    drip.run(.repeatForever(.sequence([long, short])))
                }
                bar.node.addChild(drip)
            }
        default:
            break
        }
    }

    /// The ball went through a ghost bar: it lights up, then all but disappears.
    private func spendGhost(at index: Int) {
        bars[index].ghostIsSpent = true
        let bar = bars[index]
        // It counts like a landing: on the bar's page, and for a level's goal.
        if bar.kind != .plain {
            runLandings[bar.kind, default: 0] += 1
            lastHurdleTouch = (bar.kind, elapsed)
        }
        if mapLevel != nil { levelFeats.landings[.blinking, default: 0] += 1 }
        Haptics.leaveBar()
        let sheet = bar.node.childNode(withName: Self.ghostName)
        sheet?.removeAllActions()
        sheet?.run(.fadeAlpha(to: 0.22, duration: 0.45))
        bar.node.childNode(withName: Self.ghostLitName)?.run(.sequence([
            .fadeIn(withDuration: 0.05), .wait(forDuration: 0.14), .fadeOut(withDuration: 0.35)
        ]))
    }

    /// A hot bar's cracks: orange by half the time, white-hot when it burns.
    private func showHeat(_ heat: CGFloat, of bar: BarData) {
        bar.node.childNode(withName: Self.warmName)?.alpha = min(1, 0.35 + 1.3 * heat)
        bar.node.childNode(withName: Self.glowName)?.alpha = max(0, min(1, (heat - 0.4) / 0.5))
    }

    /// A moving bar's trail and arrows, from its speed: `share` is -1 at full speed left, 1 at full speed right.
    private func showMotion(of bar: BarData, share: CGFloat) {
        for (name, reach) in zip(Self.trailNames, HurdleStyle.trailReach) {
            guard let piece = bar.node.childNode(withName: name) else { continue }
            piece.position.x = -share * reach
            piece.alpha = abs(share) * (reach == HurdleStyle.trailReach[0] ? 0.45 : 0.25)
        }
        // The way it is going is bright; at each turn they change over.
        bar.node.childNode(withName: Self.leftArrowsName)?.alpha = 0.65 - 0.35 * share
        bar.node.childNode(withName: Self.rightArrowsName)?.alpha = 0.65 + 0.35 * share
    }

    /// The bouncy bar's jelly gives under the ball, then wobbles until it is still.
    private func wobbleJelly(of bar: BarData) {
        guard !UIAccessibility.isReduceMotionEnabled, let jelly = bar.node.childNode(withName: Self.jellyName) else { return }
        // Wider as it gets lower.
        let steps: [(CGFloat, CGFloat, TimeInterval)] = [(1.04, 0.6, 0.06), (0.97, 1.3, 0.11), (1.025, 0.8, 0.10), (0.985, 1.14, 0.10), (1.01, 0.93, 0.09), (1, 1, 0.09)]
        jelly.run(.sequence(steps.map { width, height, time in
            let action = SKAction.scaleX(to: width, y: height, duration: time)
            action.timingMode = .easeInEaseOut
            return action
        }), withKey: "bounce")
    }

    /// Stones off a crumbling bar: thrown a little, then falling. Few while it cracks, many when it breaks.
    private func dropRocks(from bar: BarData, count: Int, breaking: Bool) {
        let y = size.height - bar.y - bar.h / 2
        for index in 0..<count {
            let side = breaking ? CGFloat.random(in: 8...19) : CGFloat.random(in: 4...7)
            let rock = SKSpriteNode(texture: HurdleStyle.rockTextures.randomElement(), size: CGSize(width: side, height: side))
            let share = breaking ? (CGFloat(index) + CGFloat.random(in: 0.2...0.8)) / CGFloat(count) : CGFloat.random(in: 0.08...0.92)
            let start = CGPoint(x: bar.x + bar.w * share, y: breaking ? y + CGFloat.random(in: -4...4) : y - 8)
            rock.position = start
            rock.zRotation = CGFloat.random(in: 0...(2 * .pi))
            rock.zPosition = breaking ? 20 : 1.5
            worldNode.addChild(rock)
            let vx = breaking ? (share - 0.5) * 150 + CGFloat.random(in: -45...45) : CGFloat.random(in: -14...14)
            let vy = breaking ? CGFloat.random(in: 20...170) : 0
            let life = breaking ? TimeInterval.random(in: 0.65...0.95) : 0.5
            let fall = SKAction.customAction(withDuration: life) { node, t in
                node.position = CGPoint(x: start.x + vx * t, y: start.y + vy * t - 450 * t * t)
            }
            rock.run(.sequence([
                .group([
                    fall,
                    .rotate(byAngle: CGFloat.random(in: -7...7), duration: life),
                    .sequence([.wait(forDuration: life * 0.6), .fadeOut(withDuration: life * 0.4)])
                ]),
                .removeFromParent()
            ]))
        }
        guard breaking else { return }
        for _ in 0..<max(4, Int(bar.w / 28)) {
            let dust = SKShapeNode(circleOfRadius: CGFloat.random(in: 5...9))
            dust.fillColor = SKColor(red: 0.76, green: 0.63, blue: 0.48, alpha: 0.5)
            dust.strokeColor = .clear
            dust.position = CGPoint(x: bar.x + CGFloat.random(in: 0...bar.w), y: y)
            dust.zPosition = 19
            worldNode.addChild(dust)
            dust.run(.sequence([
                .group([
                    .moveBy(x: CGFloat.random(in: -18...18), y: CGFloat.random(in: -6...16), duration: 0.5),
                    .scale(to: 2.2, duration: 0.5),
                    .fadeOut(withDuration: 0.5)
                ]),
                .removeFromParent()
            ]))
        }
    }

    /// Finish line: a glossy gold bar with a white FINISH plate in its middle,
    /// so the word reads on any zone background.
    private func addFinishPlaque(to bar: BarData) {
        let ink = UIColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1)
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false

        // Shine along the top of the bar.
        let shineSize = CGSize(width: max(1, bar.w - 16), height: 2.5)
        let shineImage = UIGraphicsImageRenderer(size: shineSize, format: format).image { _ in
            UIColor.white.withAlphaComponent(0.7).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: shineSize), cornerRadius: 1.25).fill()
        }
        let shine = SKSpriteNode(texture: SKTexture(image: shineImage), size: shineSize)
        shine.position = CGPoint(x: 0, y: Constants.barHeight / 2 - 3.5)
        shine.zPosition = 1
        bar.node.addChild(shine)

        // The plate.
        let plateSize = CGSize(width: 96, height: 26)
        let line: CGFloat = 2
        let plateImage = UIGraphicsImageRenderer(size: plateSize, format: format).image { _ in
            let rect = CGRect(origin: .zero, size: plateSize).insetBy(dx: line / 2, dy: line / 2)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 7)
            UIColor.white.setFill()
            path.fill()
            ink.setStroke()
            path.lineWidth = line
            path.stroke()
            let text = NSAttributedString(string: "FINISH", attributes: [
                .font: UIFont.gameDisplay(14),
                .foregroundColor: ink
            ])
            let textSize = text.size()
            text.draw(at: CGPoint(x: (plateSize.width - textSize.width) / 2,
                                  y: (plateSize.height - textSize.height) / 2))
        }
        let plate = SKSpriteNode(texture: SKTexture(image: plateImage), size: plateSize)
        plate.zPosition = 2
        bar.node.addChild(plate)
    }

    /// Past the finish: checkered flags standing on both ends of the bar, and home below it,
    /// a house between two flags in the empty space where no more bars come.
    private func addFinishScene(to bar: BarData) {
        let ink = UIColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1)
        func symbol(_ name: String, pointSize: CGFloat, colors: [UIColor]) -> SKSpriteNode? {
            let config = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .bold)
            guard let symbol = UIImage(systemName: name, withConfiguration: config)?
                .withTintColor(colors.first ?? ink, renderingMode: .alwaysOriginal) else { return nil }
            // Drawn into a bitmap: SpriteKit would otherwise show a symbol in black, whatever its tint.
            let format = UIGraphicsImageRendererFormat.default()
            format.opaque = false
            let image = UIGraphicsImageRenderer(size: symbol.size, format: format).image { _ in
                symbol.draw(at: .zero)
            }
            let node = SKSpriteNode(texture: SKTexture(image: image), size: image.size)
            node.zPosition = 1
            return node
        }
        // Flags are drawn white and tinted with the theme's ink, so they stay visible in dark mode too.
        func tintWithInk(_ node: SKSpriteNode) {
            node.name = Self.finishInkName
            node.color = playfield.ink
            node.colorBlendFactor = 1
        }
        let half = bar.w / 2
        // Flags on the bar's ends, leaning out like a finish gate.
        for side in [-1.0, 1.0] as [CGFloat] {
            guard let flag = symbol("flag.checkered", pointSize: 22, colors: [.white]) else { continue }
            tintWithInk(flag)
            flag.anchorPoint = CGPoint(x: 0.15, y: 0)
            flag.xScale = side < 0 ? 1 : -1
            flag.position = CGPoint(x: side * (half - 26), y: Constants.barHeight / 2)
            bar.node.addChild(flag)
        }
        // Home below the line.
        let homeY: CGFloat = -78
        // A gold house over a dark copy of itself, so it reads on pale and dark zone backgrounds.
        if let shadow = symbol("house.fill", pointSize: 46, colors: [ink.withAlphaComponent(0.85)]),
           let house = symbol("house.fill", pointSize: 42, colors: [Constants.ringGold]) {
            shadow.position = CGPoint(x: 0, y: homeY - 2)
            bar.node.addChild(shadow)
            house.position = CGPoint(x: 0, y: homeY - 1)
            house.zPosition = 2
            bar.node.addChild(house)
        }
        for side in [-1.0, 1.0] as [CGFloat] {
            guard let flag = symbol("flag.checkered.2.crossed", pointSize: 28, colors: [.white]) else { continue }
            tintWithInk(flag)
            flag.position = CGPoint(x: side * 74, y: homeY - 8)
            bar.node.addChild(flag)
        }
    }

    private static let finishInkName = "finishInk"

    private func addBarLabel(_ text: String, to bar: BarData, size fontSize: CGFloat, y: CGFloat) {
        let label = SKLabelNode()
        var attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.gameDisplay(fontSize),
            .foregroundColor: bar.isFinish ? Constants.ringGold : SKColor(white: 0.1, alpha: 0.75)
        ]
        if bar.isFinish {
            // A dark edge keeps the gold word readable on pale and dark zone backgrounds alike.
            attributes[.strokeColor] = SKColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1)
            attributes[.strokeWidth] = -5
        }
        label.attributedText = NSAttributedString(string: text, attributes: attributes)
        label.horizontalAlignmentMode = .center
        label.verticalAlignmentMode = .baseline
        label.position = CGPoint(x: 0, y: y)
        label.zPosition = 1
        bar.node.addChild(label)
    }

    /// Outline for coloured bars on map levels: the zone backgrounds are close in tone to many bar colours,
    /// and a dark edge stands out on every zone, from Frost to Boss Rush.
    private static let mapBarEdge = SKColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1)

    private func applyBarAppearance(_ bar: inout BarData) {
        styleBar(bar.node, shadow: bar.shadow)
        guard let fill = Self.hurdleColor(bar) else {
            // A coloured bar style (Neon, Wood, Ice, Candy) on a zone background.
            if mapLevel != nil, runBarStyle != .classic {
                bar.node.strokeColor = Self.mapBarEdge
                bar.node.lineWidth = 2.5
                bar.shadow.fillColor = SKColor.black.withAlphaComponent(0.25)
            }
            return
        }
        // Bars with their own drawing need nothing under it.
        let drawn = HurdleStyle.draws(bar.hurdle) || bar.kind == .hot || bar.isGhost
        bar.node.fillColor = drawn ? .clear : fill
        bar.node.strokeColor = drawn ? .clear : Self.mapBarEdge
        bar.node.lineWidth = 2.5
        // Under a see-through bar it would show as a grey block.
        bar.shadow.fillColor = bar.hurdle == .bouncy || bar.isGhost ? .clear : SKColor.black.withAlphaComponent(bar.isFinish ? 0.3 : 0.25)
    }

    private static func hurdleColor(_ bar: BarData) -> SKColor? {
        if bar.isFinish { return Constants.ringGold }
        if bar.kind == .hot { return hotColor }
        if bar.kind == .saw { return sawBarColor }
        return bar.hurdle?.color
    }

    /// Colors from the bar style worn this run.
    private func styleBar(_ node: SKShapeNode, shadow: SKShapeNode) {
        let colors = runBarStyle.colors(isLight: isLightTheme, ink: playfield.ink)
        node.fillColor = colors.fill
        node.strokeColor = colors.edge
        node.lineWidth = colors.edgeWidth
        shadow.fillColor = colors.fill.withAlphaComponent(0.15)
    }

    /// Crowded bar: drop any ring a gem or magnet in the ring row would cover.
    private func dropRings(_ rings: inout [RingData], coveredAt x: CGFloat) {
        rings.removeAll { ring in
            guard abs(ring.localX - x) < Constants.gemRingClearance else { return false }
            ring.node.removeFromParent()
            return true
        }
    }

    /// Pick a horizontal slot on the bar that stays clear of ring centers and other gifts.
    private func giftSlotX(barWidth w: CGFloat, rings: [RingData], avoidX: [CGFloat] = []) -> CGFloat {
        let margin = max(12, w * 0.14)
        let minX = margin
        let maxX = max(minX + 1, w - margin)
        let clearance = Constants.magnetRingClearance

        if rings.isEmpty && avoidX.isEmpty {
            return w * 0.5
        }

        // Candidate slots: ends + midpoints between sorted rings.
        var candidates: [CGFloat] = [minX, maxX, w * 0.5]
        let sorted = rings.map(\.localX).sorted()
        if sorted.count >= 2 {
            for i in 0..<(sorted.count - 1) {
                candidates.append((sorted[i] + sorted[i + 1]) * 0.5)
            }
        }
        if let first = sorted.first, let last = sorted.last {
            candidates.append(first - clearance)
            candidates.append(last + clearance)
        }

        let clamped = candidates.map { min(maxX, max(minX, $0)) }
        // Prefer the slot with the largest gap to the nearest ring / gift.
        let best = clamped.max(by: { a, b in
            minObstacleDistance(a, rings: rings, avoidX: avoidX)
                < minObstacleDistance(b, rings: rings, avoidX: avoidX)
        }) ?? (w * 0.5)

        // If still too close, shove to the freer end.
        if minObstacleDistance(best, rings: rings, avoidX: avoidX) < clearance {
            let leftClear = minObstacleDistance(minX, rings: rings, avoidX: avoidX)
            let rightClear = minObstacleDistance(maxX, rings: rings, avoidX: avoidX)
            return leftClear >= rightClear ? minX : maxX
        }
        return best
    }

    private func minObstacleDistance(_ x: CGFloat, rings: [RingData], avoidX: [CGFloat]) -> CGFloat {
        var best = rings.reduce(CGFloat.greatestFiniteMagnitude) { partial, ring in
            min(partial, abs(ring.localX - x))
        }
        for other in avoidX {
            best = min(best, abs(other - x))
        }
        return best
    }

    private func positionBar(_ bar: inout BarData) {
        // SpriteKit Y grows upward; bar.y is top-of-bar in screen-ish coords matching prototype (y from top? No)
        // Prototype uses canvas with y increasing downward. We store prototype-style y (from top of screen).
        let skY = size.height - bar.y - bar.h / 2
        let jitter: CGFloat = bar.crumbleLeft != nil && !UIAccessibility.isReduceMotionEnabled ? CGFloat.random(in: -1.5...1.5) : 0
        bar.node.position = CGPoint(x: bar.x + bar.w / 2 + jitter, y: skY)
        bar.shadow.position = CGPoint(x: bar.x + bar.w / 2, y: skY - 2.5)
        let ringProtoY = bar.y - Constants.ringHover
        let ringSKYbase = size.height - ringProtoY
        for (index, ring) in bar.rings.enumerated() {
            let phase = Double(bar.id.hashValue % 1000) * 0.01 + Double(index) * 0.7
            let bob = sin(animTime * 4.2 + phase) * 3.0
            ring.node.position = CGPoint(x: bar.x + ring.localX, y: ringSKYbase + CGFloat(bob))
        }
        if let magnet = bar.magnetNode, bar.hasMagnet {
            let phase = Double(bar.id.hashValue % 1000) * 0.01 + 1.3
            let bob = sin(animTime * 3.6 + phase) * 2.5
            let magnetProtoY = bar.y - Constants.ringHover
            let magnetSKY = size.height - magnetProtoY
            magnet.position = CGPoint(x: bar.x + bar.magnetLocalX, y: magnetSKY + CGFloat(bob))
        }
        if let gem = bar.gemNode, bar.hasGem {
            let phase = Double(bar.id.hashValue % 1000) * 0.01 + 0.5
            let bob = sin(animTime * 3.8 + phase) * 3.0
            gem.position = CGPoint(x: bar.x + bar.gemLocalX, y: ringSKYbase + CGFloat(bob))
        }
        if let node = bar.savingNode, let saving = bar.saving {
            let phase = Double(bar.id.hashValue % 1000) * 0.01 + 0.9
            let bob = saving == .life ? sin(animTime * 3.8 + phase) * 3.0 : sin(animTime * 3.4 + phase) * 2.5
            node.position = CGPoint(x: bar.x + bar.savingLocalX, y: ringSKYbase + CGFloat(bob))
        }
        if let slowdown = bar.slowdownNode, bar.hasSlowdown {
            let phase = Double(bar.id.hashValue % 1000) * 0.01 + 2.1
            let bob = sin(animTime * 3.4 + phase) * 2.5
            let hover = bar.rings.isEmpty ? Constants.slowdownHover : Constants.slowdownHoverAboveRings
            let slowProtoY = bar.y - hover
            let slowSKY = size.height - slowProtoY
            slowdown.position = CGPoint(x: bar.x + bar.slowdownLocalX, y: slowSKY + CGFloat(bob))
        }
    }

    /// Bottom half of the screen (prototype y grows downward).
    private var isInBonusZone: Bool {
        ballY > playHeight * 0.5
    }

    /// Lower 75% of the screen — 2× stays on until the ball enters the top 25%.
    private var isInDoubleSpeedZone: Bool {
        ballY > playHeight * 0.25
    }

    /// Single tap: off → manual (needs lower 75%); manual/auto → off.
    func doubleSpeedSingleTap() {
        guard gameState == .play, awayLeft <= 0, allowsDoubleSpeed else { return }
        switch doubleSpeedMode {
        case .off:
            guard isInDoubleSpeedZone else {
                Haptics.ui()
                return
            }
            doubleSpeedMode = .manual
            Haptics.start()
        case .manual, .auto:
            doubleSpeedMode = .off
            Haptics.ui()
        }
        publishSession()
    }

    /// Double tap / long press: arm auto mode (or turn off if already auto).
    func doubleSpeedArmAuto() {
        guard gameState == .play, awayLeft <= 0, allowsDoubleSpeed else { return }
        if doubleSpeedMode == .auto {
            doubleSpeedMode = .off
            Haptics.ui()
        } else {
            doubleSpeedMode = .auto
            Haptics.start()
        }
        publishSession()
    }

    private func syncBallNode() {
        let lift = drop.map { Lives.dropHeight(at: $0.time, from: $0.height) } ?? 0
        let skY = size.height - ballY + lift
        ballNode.position = CGPoint(x: ballX, y: skY)
        ballNode.texture = magnetRemaining > 0 ? BallStyle.magnetTexture : BallStyle.texture(ballFillColor())
        syncBubble()
        syncBallEffects()
    }

    /// The coat and half circle for ice, goo and fire. The newest one gives the coat; the half circles sit one over the other.
    private func syncBallEffects() {
        let shown = !ballNode.isHidden && awayLeft <= 0
        // Outside the Shield's bubble when there is one.
        var radius = shieldRemaining > 0 ? Lives.bubbleSize / 2 + 3 : Constants.ballRadius + 6.4
        heatNode.position = ballNode.position
        // The last ball falls burning; one with lives left is gone at once, and the flames stay where it was.
        if gameState == .dead, shown {
            flamesNode?.position = CGPoint(x: ballNode.position.x, y: ballNode.position.y - Constants.ballRadius)
        }
        heatNode.show(heat: shown ? ballHeat : 0)
        // On the hot bar itself the ball shows its heat.
        let boost = ridingBar?.kind == .hot ? 0 : boostLeft
        let effects = [(iceNode, iceLeft / iceTime), (stickyNode, stickyLeft / stickyTime), (fireNode, boost / boostTime)]
        let newest = effects.max { $0.1 < $1.1 }?.0
        for (node, share) in effects {
            node.position = ballNode.position
            node.show(share: shown ? CGFloat(share) : 0, radius: radius, showsCoat: node === newest)
            if shown, share > 0 { radius += 5 }
        }
        fireNode.blow(ballVX / (Constants.moveSpeed * CGFloat(Handling.hotBoost)))
    }

    /// The Shield around the ball. It blinks when it is about to run out; without motion it only turns fainter.
    private func syncBubble() {
        bubbleNode.isHidden = shieldRemaining <= 0 || awayLeft > 0
        guard !bubbleNode.isHidden else { return }
        bubbleNode.position = ballNode.position
        if shieldRemaining >= Lives.shieldWarning {
            bubbleNode.alpha = 1
        } else if UIAccessibility.isReduceMotionEnabled {
            bubbleNode.alpha = 0.55
        } else {
            bubbleNode.alpha = shieldRemaining.truncatingRemainder(dividingBy: 0.4) < 0.2 ? 0.3 : 1
        }
    }

    /// One orange ball at every height (it used to change colour from red to green by height).
    private func ballFillColor() -> SKColor {
        BallStyle.orange
    }

    /// `a` to `b` by a roll in 0..<1.
    private func lerp(_ a: CGFloat, _ b: CGFloat, _ roll: Double) -> CGFloat {
        a + CGFloat(roll) * (b - a)
    }

    /// The course's next bar. Its place is a share of the free width, so screens of
    /// different widths get the same layout, scaled.
    private func makeBar(y: CGFloat, minW: CGFloat? = nil, maxW: CGFloat? = nil) -> BarData {
        let index = courseBarIndex
        let rolls = Course.rolls(seed: courseSeed, barIndex: index)
        courseBarIndex += 1
        lastGapRoll = rolls.gap
        let sawHere = mapLevel?.hasSaw(at: index) ?? false
        // Plain above and below a saw bar.
        let plain = mapLevel.map { sawHere || $0.hasSaw(at: index - 1) || $0.hasSaw(at: index + 1) } ?? true
        // Under a ghost bar comes a plain one that catches the ball.
        let ghost = bars.max { $0.y < $1.y }.flatMap { $0.isGhost ? $0 : nil }
        let hurdle = plain || ghost != nil ? nil : mapLevel.flatMap { LevelMap.pick($0.hurdles, roll: rolls.hurdle) }
        if hurdle == .side {
            // Stuck to a wall, leaving one open lane.
            let w = lerp(size.width * 0.52, size.width * 0.66, rolls.width)
            let x = rolls.side < 0.5 ? 0 : size.width - w
            return addBar(x: x, y: y, w: w, rolls: rolls, courseIndex: index, hurdle: hurdle)
        }
        var kind = sawHere ? BarKind.saw : .plain
        if usesArcadeHurdles, index % 2 == 1 {
            // Odd bars only, with the share doubled on them, so every hurdle has a plain bar
            // right under it. By the bar's place in the course, so a seed gives the same bars.
            let barLevel = index / Constants.barsPerLevel + 1
            kind = runSkills.plan.kind(at: barLevel, roll: rolls.hurdle / 2, pick: rolls.pick)
        }
        if kind == .saw {
            // A bar with a Life on it is one to land on.
            let life = hasLives && Lives.hasLife(seed: courseSeed, index: index)
            if !life, let saw = addSawBar(y: y, rolls: rolls, index: index) { return saw }
            kind = .plain
        }
        // Matches keep one size: Android and older versions play the same course.
        let narrow = NarrowBars.widths(at: match == nil ? rampShare(.narrow) : 0)
        var w = kind == .narrow
            ? lerp(CGFloat(narrow.lowerBound), CGFloat(narrow.upperBound), rolls.width)
            : lerp(minW ?? mapLevel?.minBarWidth ?? 100, maxW ?? mapLevel?.maxBarWidth ?? 190, rolls.width)
        let margin = Self.barMargin
        let maxX = max(margin + 1, size.width - w - margin)
        var barX = lerp(margin, maxX, rolls.x)
        if kind == .plain { (barX, w) = underSaw(barX, width: w) }
        if let ghost {
            // Under all of it, but for what a ball can steer on the way down.
            let steer = CGFloat(SawBars.steer)
            w = max(w, ghost.w - 2 * steer)
            barX = min(max(barX, ghost.x + ghost.w - steer - w), ghost.x + steer)
        }
        return addBar(x: barX, y: y, w: w, rolls: rolls, courseIndex: index, hurdle: hurdle ?? kind.hurdle, kind: kind)
    }

    /// A saw bar from one wall to just inside the far end of the bar above. That end is the only way down:
    /// dropping straight off it always clears the blades, and the other end is over them. Nil when there is no
    /// plain bar above to place it by.
    private func addSawBar(y: CGFloat, rolls: BarRolls, index: Int) -> BarData? {
        let lowest = bars.sorted { $0.y > $1.y }
        guard let above = lowest.first,
              above.kind == .plain, above.hurdle == nil, !above.isFinish else { return nil }
        let end = above.x + above.w
        let roomRight = size.width - end
        var opensRight = min(above.x, roomRight) >= CGFloat(SawBars.sideRoom) ? rolls.side >= 0.5 : roomRight >= above.x
        // From the bar before, a side bar for one, the ball must reach the bar above or the open side.
        let steer = CGFloat(SawBars.steer)
        let before = lowest.count > 1 ? drops(from: lowest[1]) : []
        if let first = before.min(), let last = before.max() {
            if opensRight, last < above.x - steer { opensRight = false }
            if !opensRight, first > end + steer { opensRight = true }
        }
        let clearance = CGFloat(SawBars.clearance)
        let left = opensRight ? 0 : above.x + clearance
        let right = opensRight ? end - clearance : size.width
        _ = addBar(x: left, y: y, w: right - left, ringCount: 0, courseIndex: index, kind: .saw)
        let last = bars.count - 1
        bars[last].opensRight = opensRight
        let edge = opensRight ? end : above.x
        bars[last].openEdge = edge
        let reached = before.contains { $0 >= above.x - steer && $0 <= end + steer }
        let past = reached ? [] : before.filter { opensRight ? $0 > end : $0 < above.x }
        bars[last].fallsFrom = past.min { abs($0 - edge) < abs($1 - edge) } ?? edge
        return bars[last]
    }

    /// Where a ball can leave a bar: past its ends, unless a wall or blades are there.
    private func drops(from bar: BarData) -> [CGFloat] {
        if bar.kind == .saw { return [bar.openEdge] }
        let x = bar.hurdle == .moving ? bar.baseX : bar.x
        return [x - 1, x + bar.w + 1].filter { $0 > ballMinX && $0 < ballMaxX }
    }

    /// Where a bar `width` wide goes instead of `x` when the one above is a saw bar: under its open side.
    private func underSaw(_ x: CGFloat, width: CGFloat) -> (CGFloat, CGFloat) {
        guard let saw = bars.max(by: { $0.y < $1.y }), saw.kind == .saw else { return (x, width) }
        let inside = CGFloat(SawBars.landingInside)
        let reach = CGFloat(SawBars.landingReach)
        let placed = saw.opensRight
            ? min(max(x, saw.openEdge + reach - width), saw.openEdge - inside)
            : max(min(x, saw.openEdge - reach), saw.openEdge + inside - width)
        let left = max(Self.barMargin, min(placed, size.width - Self.barMargin - width))
        // A ball that could not reach the bar above falls past it: the bar below comes to meet it.
        if saw.opensRight { return (left, max(width, saw.fallsFrom - reach - left)) }
        let start = min(left, saw.fallsFrom + reach)
        return (start, left + width - start)
    }

    /// Falling onto a saw bar's blades ends the run. Its sides and underside are harmless.
    private func hitsSaw(prevBottom: CGFloat) -> Bool {
        guard ballVY >= 0 else { return false }
        let teeth = CGFloat(SawBars.teeth)
        guard let saw = bars.first(where: {
            $0.kind == .saw && $0.y < sawTop && ballX > $0.x && ballX < $0.x + $0.w
                && prevBottom <= $0.y + $0.h && ballY + Constants.ballRadius >= $0.y - teeth
        }) else { return false }
        ballY = saw.y - teeth - Constants.ballRadius
        if shieldRemaining > 0 {
            // As off the saw below: thrown back up, to come down on the bar above or past the open side.
            breakShield()
            ballVY = -Lives.shieldBounce
            syncBallNode()
            return true
        }
        lastHurdleTouch = (.saw, elapsed)
        syncBallNode()
        kill(atBottom: false)
        return true
    }

    /// The gold bar that ends a map level: the whole width, so the ball can't miss it.
    private func addFinishBar(y: CGFloat) {
        finishSpawned = true
        _ = addBar(x: 0, y: y, w: size.width, ringCount: 0, isFinish: true)
    }

    private func setupTitle() {
        clearBars()
        elapsed = 0
        score = 0
        barsCleared = 0
        skippedBars = 0
        ringsCollected = 0
        ringsBanked = 0
        bonusRings = 0
        headStartSpeed = 0
        gentleRun = false
        freeResumeOffered = false
        helpTip = nil
        playground = nil
        match = nil
        mapLevel = nil
        endLesson()
        spectateClock = nil
        removeGhosts()
        clearAttacks()
        playgroundDeaths = 0
        blastCharge = 0
        blastUses = 0
        skipStreak = 0
        pendingSkipScore = 0
        runStats = RunStats()
        magnetRemaining = 0
        slowdownRemaining = 0
        clearLives()
        doubleSpeedMode = .off
        riseSpeed = 70
        shake = 0
        flash = 0
        animTime = 0
        hideVirtualFloor(animated: false)
        gameState = .title
        if bottomInset != 0 {
            bottomInset = 0
            layoutChrome()
        }

        // The menu shows an empty playfield; resetGame() brings the ball back.
        ballNode.isHidden = true
        ballX = size.width / 2
        ballY = size.height - 120
        ballVX = 0
        ballVY = 0
        slideTargetX = ballX
        syncBallNode()
        worldNode.position = .zero
        publishSession()
    }

    func startPlay(playground options: PlaygroundOptions? = nil) {
        finalizeRunIfNeeded()
        Haptics.start()
        playground = options
        match = nil
        mapLevel = nil
        endLesson()
        spectateClock = nil
        removeGhosts()
        playgroundDeaths = 0
        playgroundGems = 0
        resetGame()
        // Fresh runs start immediately — no countdown delay.
        moveInput = .none
        countdownRemaining = 0
        gameState = .play
        lastUpdateTime = 0
        if !isPlayground {
            pendingPlay.rounds += 1
        }
        publishSession()
    }

    /// Starts a map level: its own seed, speed, bars and hurdles, ending at the gold finish bar.
    func startLevel(_ level: MapLevel) {
        finalizeRunIfNeeded()
        Haptics.start()
        playground = nil
        match = nil
        endLesson()
        spectateClock = nil
        removeGhosts()
        playgroundDeaths = 0
        playgroundGems = 0
        mapLevel = level
        resetGame()
        moveInput = .none
        countdownRemaining = 0
        gameState = .play
        lastUpdateTime = 0
        pendingPlay.rounds += 1
        spawnComboPopup(
            level.isBoss ? "BOSS · LEVEL \(level.number)" : "LEVEL \(level.number)",
            fontSize: 28,
            fill: level.isBoss ? playfield.danger : playfield.ink,
            at: CGPoint(x: size.width / 2, y: courseStartY - 90)
        )
        publishSession()
    }

    /// Starts a Play Nearby match run on the shared course, after a countdown both phones share.
    func startMatch(seed: UInt64, mode: MatchMode, bars: Int = 0, countdown: TimeInterval) {
        endRunEarly()
        playground = nil
        mapLevel = nil
        endLesson()
        match = MatchRun(seed: seed, mode: mode, bars: bars)
        highTime = 0
        suddenDeathSteps = 0
        spectateClock = nil
        for ghost in ghosts.values {
            ghost.forget()
        }
        playgroundDeaths = 0
        playgroundGems = 0
        resetGame()
        // Missions and play time count; the round is counted now, like a run.
        pendingPlay.rounds += 1
        beginCountdown(duration: countdown)
    }

    /// The other players in the coming match, each with their colour.
    func prepareGhosts(_ players: [(id: String, colorIndex: Int)]) {
        removeGhosts()
        for player in players {
            let ghost = Ghost(color: BallStyle.playerColor(player.colorIndex))
            ghost.node.size = ballNode.size
            ghost.node.zPosition = 9
            ghost.node.isHidden = true
            worldNode.addChild(ghost.node)
            ghosts[player.id] = ghost
        }
    }

    /// A player's ball at `time` on their clock: x is a share of that bar's width and y is points
    /// from its top, drawn on this phone's copy of the bar. A ball on no shared bar isn't drawn:
    /// there is nothing here for it to sit on.
    /// `screen`: the same ball as shares of the sender's track and play height, to find a bar
    /// for it when theirs isn't on this screen, e.g. after a Burst moved one phone ahead.
    func receiveGhost(id: String, time: TimeInterval, x: CGFloat, y: CGFloat, bar index: Int?, screen: CGPoint? = nil) {
        guard match != nil, let ghost = ghosts[id], let index, x.isFinite, y.isFinite else { return }
        let resting = abs(y + Constants.ballRadius) < 1
        func bar(_ index: Int) -> BarData? {
            bars.first { $0.courseIndex == index && $0.y > 0 && $0.y - Constants.ballRadius < playHeight }
        }
        var anchor = bar(index)
        if anchor != nil || (!resting && bars.contains { $0.courseIndex == index }) {
            ghost.standIn = nil
            anchor = anchor ?? bars.first { $0.courseIndex == index }
        } else {
            // Not here: only while it sits on a bar, on the one about as high on this screen.
            guard resting, let screen else { return }
            if let shift = ghost.standIn { anchor = bar(index + shift) }
            if anchor == nil {
                let height = screen.y * playHeight + Constants.ballRadius
                anchor = bars.filter { $0.courseIndex != nil && $0.y > 0 && $0.y < playHeight }
                    .min { abs($0.y - height) < abs($1.y - height) }
                ghost.standIn = anchor?.courseIndex.map { $0 - index }
            }
        }
        guard let anchor else { return }
        let place = CGPoint(x: anchor.x + (resting ? min(1, max(0, x)) : min(3, max(-2, x))) * anchor.w,
                            y: anchor.y + (resting ? -Constants.ballRadius : y) + courseScroll)
        let sample = GhostTrack.Sample(
            time: time,
            x: screen.map { evenOut(ghost, place, screen: $0, resting: resting, bar: index, barY: anchor.y) } ?? place.x,
            y: place.y,
            bar: resting ? (anchor.x - 1)...(anchor.x + anchor.w + 1) : nil
        )
        ghost.track.add(sample, at: matchEngine.services.now())
    }

    /// Between two bars the ball goes from one bar's shift to the next one's bit by bit, rather
    /// than jump sideways as the next bar becomes the one it's measured from.
    private func evenOut(_ ghost: Ghost, _ place: CGPoint, screen: CGPoint, resting: Bool, bar index: Int, barY: CGFloat) -> CGFloat {
        let plain = Self.barMargin + screen.x * max(1, size.width - 2 * Self.barMargin)
        var shift = place.x - plain
        if !resting, let from = ghost.shift {
            if from.bar != index { ghost.shiftStart = (from.x, from.y) }
            let start = ghost.shiftStart ?? (from.x, from.y)
            let end = barY - Constants.ballRadius + courseScroll
            let share = min(1, max(0, (place.y - start.y) / max(1, end - start.y)))
            shift = start.x + (shift - start.x) * share
        } else {
            ghost.shiftStart = nil
        }
        ghost.shift = (resting ? nil : index, shift, place.y)
        return plain + shift
    }

    func hideGhost(id: String) {
        ghosts[id]?.forget()
    }

    /// The match is over: the course stops.
    func stopSpectating() {
        spectateClock = nil
    }

    private func updateSpectate(dt: TimeInterval) {
        guard let clock = spectateClock else { return }
        let now = clock + dt
        spectateClock = now
        // The plain rise every phone has at this time; no one's 2× or slowdown.
        let speed = min(400, 70 + CGFloat(now) * 1.8) * (match?.mode.riseFactor(elapsed: now) ?? 1)
        for i in bars.indices {
            bars[i].y -= speed * CGFloat(dt)
            positionBar(&bars[i])
        }
        nextBarY -= speed * CGFloat(dt)
        courseScroll += speed * CGFloat(dt)
        ensureBars()
    }

    private func removeGhosts() {
        for ghost in ghosts.values {
            ghost.node.removeFromParent()
        }
        ghosts = [:]
    }

    /// The opponent's full Burst: a warning first, then the effect.
    func receiveAttack(_ attack: MatchAttack) {
        guard match != nil, gameState == .play || gameState == .countdown else { return }
        incomingAttack = attack
        attackWarningLeft = MatchAttack.warning
        Haptics.ui()
        publishSession()
    }

    /// Our full Burst went to a player (named when there are several).
    func noteAttackSent(_ attack: MatchAttack, to name: String?) {
        guard match != nil, gameState == .play else { return }
        spawnComboPopup(
            name.map { "\(attack.title) → \($0)!" } ?? "\(attack.title) sent!",
            fontSize: 20,
            fill: playfield.green,
            at: CGPoint(x: size.width / 2, y: size.height * 0.62)
        )
    }

    private func clearAttacks() {
        incomingAttack = nil
        attackWarningLeft = 0
        speedSpikeLeft = 0
        sawCreepLeft = 0
        if sawRaise != 0 {
            sawRaise = 0
            sawNode.position.y = bottomInset
        }
    }

    private func updateAttacks(dt: TimeInterval) {
        if let attack = incomingAttack {
            attackWarningLeft -= dt
            if attackWarningLeft <= 0 {
                incomingAttack = nil
                attackWarningLeft = 0
                apply(attack)
            }
        }
        speedSpikeLeft = max(0, speedSpikeLeft - dt)
        sawCreepLeft = max(0, sawCreepLeft - dt)
        // The saw eases up and back down instead of jumping.
        let target: CGFloat = sawCreepLeft > 0 ? MatchAttack.sawRise : 0
        if sawRaise != target {
            let step = CGFloat(dt) * MatchAttack.sawRise * 2
            sawRaise = target > sawRaise ? min(target, sawRaise + step) : max(target, sawRaise - step)
            sawNode.position.y = bottomInset + sawRaise
        }
    }

    private func apply(_ attack: MatchAttack) {
        Haptics.leaveBar()
        switch attack {
        case .speedSpike:
            speedSpikeLeft = MatchAttack.duration
        case .sawCreep:
            sawCreepLeft = MatchAttack.duration
        case .coldBars:
            // The next bars below the ball lose their rings.
            let below = bars.indices
                .filter { bars[$0].y > ballY && !bars[$0].rings.isEmpty }
                .sorted { bars[$0].y < bars[$1].y }
                .prefix(MatchAttack.coldBarCount)
            for i in below {
                for ring in bars[i].rings {
                    ring.node.run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent()]))
                }
                bars[i].rings = []
                bars[i].sweepable = false
            }
        }
    }

    /// Away from the match for too long: this player loses.
    func forfeitMatch() {
        guard match != nil, gameState == .play || gameState == .countdown else { return }
        gameState = .play
        kill(atBottom: false, forfeit: true)
    }

    private func updateGhosts() {
        guard !ghosts.isEmpty else { return }
        let now = matchEngine.services.now()
        let course = bars.filter { $0.solid && !$0.passed && $0.kind != .saw }.map {
            GhostTrack.Bar(left: $0.x, right: $0.x + $0.w, top: $0.y + courseScroll, height: $0.h, ballRadius: Constants.ballRadius)
        }
        for ghost in ghosts.values {
            guard match != nil, let place = ghost.track.place(at: now, bars: course, across: ballMinX...max(ballMinX, ballMaxX)) else {
                ghost.node.isHidden = true
                ghost.last = nil
                continue
            }
            // Never through a bar, also one only this phone has (after a Burst).
            if let last = ghost.last, place.y > last.y, crossesBar(from: last, to: place) {
                ghost.track.hideForNow(at: now)
                ghost.node.isHidden = true
                ghost.last = nil
                continue
            }
            ghost.last = place
            // Back onto this phone's course: the same bar, wherever it is on this screen.
            // Hidden by choice; while watching there's nothing else to see.
            ghost.node.isHidden = !matchEngine.showsOthers && spectateClock == nil
            ghost.node.position = CGPoint(x: min(ballMaxX, max(ballMinX, place.x)), y: size.height - (place.y - courseScroll))
        }
    }

    /// Whether the way down between two places (as in `GhostTrack`) goes through a bar.
    private func crossesBar(from: CGPoint, to: CGPoint) -> Bool {
        bars.contains { bar in
            let top = bar.y + courseScroll
            guard from.y < top, to.y >= top else { return false }
            let x = from.x + (to.x - from.x) * (top - from.y) / (to.y - from.y)
            return x > bar.x && x < bar.x + bar.w
        }
    }

    /// Tells the match about the ball, about 15 times a second (the match keeps the pace).
    private func reportMatchBall() {
        guard match != nil else { return }
        // By the bar it's on (or the next one below): every phone has that bar, whatever
        // its screen size. Else by the course, which phones share too.
        let current = onBar.flatMap { on in bars.first { $0.id == on.id } }
        let below = bars
            .filter { $0.courseIndex != nil && $0.y >= ballY }
            .min { $0.y < $1.y }
        var bar: Int?
        let x: CGFloat
        let y: CGFloat
        if let anchor = current?.courseIndex != nil ? current : below, let index = anchor.courseIndex {
            bar = index
            // On the bar a Burst made, which only this phone has: as if on the next one.
            let own = current.flatMap { $0.courseIndex == nil ? $0 : nil }
            let bar = own ?? anchor
            x = bar.w > 0 ? (ballX - bar.x) / bar.w : 0.5
            y = own != nil ? -Constants.ballRadius : ballY - anchor.y
        } else {
            let track = max(1, size.width - 2 * Self.barMargin)
            x = (ballX - Self.barMargin) / track
            y = ballY + courseScroll - courseStartY
        }
        let score = score
        let level = level
        let progress = matchProgress
        let elapsed = elapsed
        let anchorBar = bar
        let track = max(1, size.width - 2 * Self.barMargin)
        let screenX = (ballX - Self.barMargin) / track
        let screenY = ballY / max(1, playHeight)
        Task { @MainActor in
            matchEngine.localBall(x: x, y: y, bar: anchorBar, score: score, level: level, progress: progress,
                                         elapsed: elapsed, screenX: screenX, screenY: screenY)
        }
    }

    /// Race Sprints: rings collected or bars cleared this run.
    private var matchProgress: Int {
        switch match?.mode {
        case .rings100?, .tagDuo?, .tagTeam?: return ringsCollected
        case .bars100?: return barsCleared
        case .score10k?: return score
        default: return 0
        }
    }

    /// Race Sprint: someone else reached the target first, so this run is over.
    func endMatchRace() {
        guard match != nil, gameState == .play || gameState == .countdown else { return }
        endMatchTimeUp()
    }

    /// Everyone else is out (2 v 2: the other team). The run ends here as the winner.
    func endMatchLastStanding() {
        guard match != nil, gameState == .play || gameState == .countdown else { return }
        spawnComboPopup("Last one standing!", fontSize: 24, fill: playfield.danger, at: CGPoint(x: size.width / 2, y: size.height * 0.6))
        endMatchTimeUp(finished: true)
    }

    /// A timed Sprint is up, or a race is over. The run ends like a death, without the crash.
    private func endMatchTimeUp(finished: Bool = false) {
        diedAtBottom = false
        gameState = .dead
        deadTimer = 0
        onBar = nil
        moveInput = .none
        discardPendingSkipScore()
        flushPlay()
        magnetRemaining = 0
        slowdownRemaining = 0
        doubleSpeedMode = .off
        hideVirtualFloor(animated: false)
        clearAttacks()
        Haptics.ui()
        finishMatchRun(atBottom: false, forfeit: false, finished: finished)
    }

    /// Tag Team: down. The course keeps rising while the partner tries a rescue;
    /// with no partner left in, the run ends here.
    private func goDownInMatch(atBottom: Bool) {
        spectateClock = elapsed
        let result = MatchRunResult(score: score, elapsed: elapsed, atBottom: atBottom, progress: matchProgress)
        Task { @MainActor in
            if !matchEngine.localDown(result) {
                self.finishMatchRun(atBottom: atBottom, forfeit: false)
            }
            self.publishSession()
        }
    }

    /// Tag Team: no rescue in time. The run ends where it went down.
    func endDownedRun() {
        guard match != nil, gameState == .dead, !runNeedsFinalize else { return }
        finishMatchRun(atBottom: diedAtBottom, forfeit: false)
    }

    /// Tag Team: the partner collected the rings. Back on a safe bar, at the shared pace.
    func reviveInMatch() {
        guard match != nil, gameState == .dead else { return }
        if let clock = spectateClock {
            elapsed = clock
        }
        spectateClock = nil
        Haptics.start()
        placeBallAfterContinue()
        doubleSpeedMode = .off
        magnetRemaining = 0
        slowdownRemaining = 0
        discardPendingSkipScore()
        skipStreak = 0
        shake = 0
        flash = 0
        deadTimer = 0
        highTime = 0
        beginCountdown()
        publishSession()
    }

    /// Tag Team: whether the partner is in the run, for the ×1.2 bonus.
    func setTeamBonus(_ on: Bool) {
        teamBonusOn = on
    }

    /// Tag Team: a magnet or slowdown picked up goes to the partner too, at half the time.
    private func shareAssist(_ assist: MatchAssist, seconds: TimeInterval) {
        guard match?.mode.isTeam == true else { return }
        Task { @MainActor in
            matchEngine.localAssist(assist, seconds: seconds)
        }
    }

    /// Tag Team: the partner picked up a magnet or slowdown and shared it.
    func receiveAssist(_ assist: MatchAssist, seconds: TimeInterval, from name: String?) {
        guard match?.mode.isTeam == true, gameState == .play || gameState == .countdown else { return }
        switch assist {
        case .magnet: magnetRemaining = max(magnetRemaining, seconds)
        case .slowdown: slowdownRemaining = max(slowdownRemaining, seconds)
        }
        spawnComboPopup(
            name.map { "\(assist.title) from \($0)!" } ?? "\(assist.title) from your partner!",
            fontSize: 20,
            fill: playfield.green,
            at: CGPoint(x: size.width / 2, y: size.height * 0.62)
        )
        Haptics.ui()
        publishSession()
    }

    /// Tag Team: our rings brought the partner back.
    func notePartnerRescued() {
        guard match != nil, gameState == .play else { return }
        spawnComboPopup("Partner rescued!", fontSize: 22, fill: playfield.green, at: CGPoint(x: size.width / 2, y: size.height * 0.62))
        Haptics.ui()
    }

    /// Tag Team: the partner is down. A nudge to go get rings.
    func notePartnerDown() {
        guard match != nil, gameState == .play else { return }
        spawnComboPopup("Partner down! Get rings!", fontSize: 20, fill: playfield.danger, at: CGPoint(x: size.width / 2, y: size.height * 0.62))
        Haptics.ui()
    }

    /// Banks the rings and tells the match the run is over.
    private func finishMatchRun(atBottom: Bool, forfeit: Bool, finished: Bool = false) {
        runNeedsFinalize = true
        spectateClock = spectateClock ?? elapsed
        let ringsToBank = max(0, ringsEarned - ringsBanked)
        ringsBanked = ringsEarned
        let result = MatchRunResult(
            score: score,
            elapsed: elapsed,
            atBottom: atBottom,
            forfeit: forfeit,
            progress: matchProgress,
            finished: finished
        )
        Task { @MainActor in
            if ringsToBank > 0 {
                LocalLeaderboard.shared.recordRings(ringsToBank)
            }
            matchEngine.localRunEnded(result)
            self.publishSession()
        }
    }

    /// Sends play since the last call to the challenges.
    private func flushPlay() {
        // Playground counts toward nothing: no missions, rounds or play time.
        guard !isPlayground else {
            pendingPlay = PlayDelta()
            return
        }
        guard pendingPlay.seconds > 0 || pendingPlay.rounds > 0 else { return }
        // Best score and level stay Arcade's.
        pendingPlay.score = mapLevel == nil ? score : 0
        pendingPlay.level = mapLevel == nil ? level : 0
        pendingPlay.gameRings = ringsCollected
        let delta = pendingPlay
        pendingPlay = PlayDelta()
        Task { @MainActor in
            ChallengeStore.shared.record(delta)
        }
    }

    func pauseGame() {
        // No pause in a match: the other phone keeps playing.
        guard gameState == .play, match == nil else { return }
        moveInput = .none
        gameState = .paused
        flushPlay()
        // The app may be closed while paused: keep the run's rings and result.
        if !isPlayground {
            bankUnbankedRings()
            saveRunResult()
        }
        Haptics.ui()
        publishSession()
    }

    func resumeGame() {
        guard gameState == .paused else { return }
        Haptics.ui()
        beginCountdown()
    }

    /// Quitting mid-run (Pause → Main Menu, or a team's match starting) records the run like a
    /// game over does.
    private func endRunEarly() {
        if !isPlayground, gameState == .paused || gameState == .play || gameState == .countdown {
            runNeedsFinalize = true
        }
        finalizeRunIfNeeded()
    }

    func returnToTitle() {
        endRunEarly()
        moveInput = .none
        countdownRemaining = 0
        setupTitle()
        publishSession()
    }

    /// Game-over continue — spends banked rings or gems (doubling per resume in a run) and revives on a safe bar.
    @discardableResult
    func resumeAfterDeath() -> Bool {
        guard gameState == .dead, match == nil else { return false }
        if isPlayground || freeResumeOffered {
            // The quick-deaths help: free, and it doesn't raise the next price.
            freeResumeOffered = false
            helpTip = nil
        } else {
            let price = resumePrice
            guard LocalLeaderboard.shared.payResume(price) else { return false }
            // A new tier starts at its own base price.
            resumesUsed = resumePrice.tier == price.tier ? resumesUsed + 1 : 0
        }

        if mapLevel != nil {
            levelUsedResume = true
        }
        if levelAtFirstResume == nil {
            levelAtFirstResume = level
        }
        // A Resume buys one more life, not a new set.
        if hasLives { lives = 1 }
        Haptics.start()
        placeBallAfterContinue()
        doubleSpeedMode = .off
        magnetRemaining = 0
        slowdownRemaining = 0
        discardPendingSkipScore()
        skipStreak = 0
        shake = 0
        flash = 0
        deadTimer = 0
        beginCountdown()
        publishSession()
        return true
    }

    /// A saw bar this near under the ball can't be steered past in time: it comes back as a plain one.
    private func clearSaw(under y: CGFloat, gaps: Double) {
        let end = y + Constants.barGap * CGFloat(gaps)
        guard let i = bars.firstIndex(where: { $0.kind == .saw && $0.y > y && $0.y < end }) else { return }
        let saw = bars.remove(at: i)
        removeNodes(of: saw)
        _ = addBar(x: saw.x, y: saw.y, w: saw.w, ringCount: 0, courseIndex: saw.courseIndex)
    }

    private func placeBallAfterContinue() {
        hideVirtualFloor(animated: false)

        // Always spawn a fresh rescue bar on-screen in the safe lower band.
        // Picking the "lowest" existing bar often placed the ball below the screen → instant kill.
        // It replaces the nearest bar and takes over its slot, so it never overlaps the
        // existing bars and the normal vertical spacing is kept.
        let targetY = playHeight * 0.72
        // A finish bar the rescue bar would replace or sit under comes again after it.
        if let finish = bars.firstIndex(where: \.isFinish), bars[finish].y <= targetY + Constants.barGap {
            removeNodes(of: bars[finish])
            bars.remove(at: finish)
            finishSpawned = false
        }
        var rescueY = targetY
        if let nearest = bars.indices.min(by: { abs(bars[$0].y - targetY) < abs(bars[$1].y - targetY) }),
           abs(bars[nearest].y - targetY) <= Constants.barGap {
            rescueY = bars[nearest].y
            removeNodes(of: bars[nearest])
            bars.remove(at: nearest)
        }
        // The ball is moved below these bars, not dropped past them: retire them without
        // points or level progress, or each would count as a skip on the next frame.
        for i in bars.indices where bars[i].y < rescueY {
            bars[i].scored = true
        }
        clearSaw(under: rescueY, gaps: SawBars.rescueGaps)
        let rescueW: CGFloat = 200
        let rescueX = size.width * 0.5 - rescueW * 0.5
        let rescue = addBar(
            x: rescueX,
            y: rescueY,
            w: rescueW,
            scored: true,
            ringCount: 0
        )

        ballX = size.width * 0.5
        ballY = rescueY - Constants.ballRadius
        iceLeft = 0
        ballHeat = 0
        stickyLeft = 0
        boostLeft = 0
        ballVX = 0
        ballVY = 0
        onBar = rescue
        onVirtualFloor = false
        slideTargetX = ballX
        // A finish bar taken out above can leave the next place higher than the ball, and no bar
        // comes after the finish: it must go below the lowest bar (#79).
        if let lowest = bars.map(\.y).max() {
            nextBarY = max(nextBarY, lowest + Constants.barGap)
        }
        ensureBars()
        syncBallNode()
        worldNode.position = .zero
    }

    private func beginCountdown(duration: TimeInterval = GameScene.resumeDelay) {
        moveInput = .none
        countdownRemaining = duration
        gameState = .countdown
        // Avoid a huge dt spike when leaving pause/menus.
        lastUpdateTime = 0
        publishSession()
    }

    private func resetGame() {
        let shop = ShopStore.shared
        runBurstStyle = shop.burstStyle
        runLandingStyle = shop.landingStyle
        runBarStyle = shop.barStyle
        clearBars()
        courseSeed = match?.seed ?? mapLevel?.seed ?? newCourseSeed()
        if let match {
            // Everyone has the same bars and the same handling: no abilities, the Standard ball.
            runSkills = RunSkills(plan: .match(level: match.bars, mode: match.mode))
            #if DEBUG
            if demoBars != nil {
                // A recording: the bars a match has after bar 80, from the start.
                let plan = runSkills.plan
                runSkills.plan = HurdlePlan(
                    allowed: plan.allowed, startLevel: plan.startLevel.mapValues { _ in 1 }, fixedShare: plan.maxShare
                )
            }
            #endif
        } else if mapLevel != nil {
            runSkills = .none
        } else if let playground {
            runSkills = nextPracticeSkills ?? practiceSkills(playground.bars)
        } else {
            runSkills = arcadeSkills()
        }
        nextPracticeSkills = nil
        runLandings = [:]
        lastHurdleTouch = nil
        iceLeft = 0
        ballHeat = 0
        stickyLeft = 0
        boostLeft = 0
        deathBar = nil
        levelAtFirstResume = nil
        announcedBars = []
        hotBurned = false
        levelUsedResume = false
        levelUsedBurst = false
        levelRingsAppeared = 0
        levelGemsFound = 0
        levelBarsPassed = 0
        levelRingsSkipped = 0
        levelSkippedBars = []
        levelFeats = LevelFeats()
        levelLandedBars = []
        finishSpawned = false
        sawWaveWait = Self.sawWaveInterval
        courseBarIndex = 0
        elapsed = 0
        score = 0
        barsCleared = 0
        skippedBars = 0
        ringsCollected = 0
        ringsBanked = 0
        bonusRings = 0
        headStartSpeed = 0
        gentleRun = false
        freeResumeOffered = false
        helpTip = nil
        runNeedsFinalize = false
        blastCharge = 0
        blastUses = 0
        resumesUsed = 0
        skipStreak = 0
        pendingSkipScore = 0
        runStats = RunStats()
        magnetRemaining = 0
        slowdownRemaining = 0
        slowdownSpawnWait = 0
        clearLives()
        lives = hasLives ? Lives.start : 0
        doubleSpeedMode = .off
        riseSpeed = 70
        shake = 0
        flash = 0
        deadTimer = 0
        animTime = 0
        clearAttacks()
        hideVirtualFloor(animated: false)
        // The playfield's size is fixed for the run; a new choice waits for the next one.
        // The session's strip height is in screen points.
        bottomInset = (session?.bottomInset ?? 0) / worldScale
        layoutChrome()

        // A quarter of the way up, so the first bars below the ball are on screen from the start
        // and a first move off the starter bar has somewhere to land.
        let startY = min(playHeight - 110, playHeight * 0.75)
        courseStartY = startY
        courseScroll = 0
        // Starter bar is already under the ball — no land bonus for it.
        let startBar = addBar(x: size.width / 2 - 100, y: startY, w: 200, scored: true, ringCount: 0, courseIndex: -1)

        // Only bars below the ball at start — nothing between the ball and the top.
        // Rising lower bars fill the playfield as the run goes on.
        for i in 1...10 {
            _ = makeBar(y: startY + CGFloat(i) * Constants.barGap)
        }

        nextBarY = startY + 11 * Constants.barGap

        ballX = size.width / 2
        ballY = startY - Constants.ballRadius
        ballVX = 0
        ballVY = 0
        ballNode.isHidden = false
        onBar = startBar
        slideTargetX = ballX
        syncBallNode()
        worldNode.position = .zero

        // Head start (Shop): the level's bars and rise speed; score and time start at zero.
        if let playground {
            // Playground: its own start level; Shop boosts and the gentle start stay unused.
            let startLevel = max(1, playground.startLevel)
            skippedBars = (startLevel - 1) * Constants.barsPerLevel
            barsCleared = skippedBars
            headStartSpeed = CGFloat(startLevel - 1) * Constants.speedPerLevel
            if playground.burstAlwaysFull {
                blastCharge = blastCapacity
            }
            return
        }
        // Matches start level with no Shop boosts or gentle start, so both phones race the same.
        guard match == nil else { return }
        ShopStore.shared.startRun()
        // Map levels set their own speed: no head start or gentle start.
        guard mapLevel == nil else { return }
        gentleRun = NewPlayerHelp.isGentle(roundsPlayed: ChallengeStore.shared.progress.overall.rounds)
        if let headStart = ShopStore.shared.takeHeadStart() {
            // A head start replaces the gentle start.
            gentleRun = false
            skippedBars = (headStart.level - 1) * Constants.barsPerLevel
            barsCleared = skippedBars
            headStartSpeed = CGFloat(headStart.level - 1) * Constants.speedPerLevel
            spawnComboPopup(
                "Head start: Level \(headStart.level)",
                fontSize: 24,
                fill: playfield.green,
                at: CGPoint(x: size.width / 2, y: startY - 80)
            )
        }
    }

    // MARK: - Update

    override func update(_ currentTime: TimeInterval) {
        if lastUpdateTime == 0 {
            lastUpdateTime = currentTime
        }
        let dt = min(0.033, currentTime - lastUpdateTime)
        lastUpdateTime = currentTime
        animTime += dt
        sawNode.isPaused = gameState == .paused
        for bar in bars where bar.kind == .saw { bar.node.isPaused = gameState == .paused }

        if shake > 0 {
            shake = max(0, shake - CGFloat(dt) * 30)
            worldNode.position = CGPoint(
                x: CGFloat.random(in: -shake...shake),
                y: CGFloat.random(in: -shake...shake)
            )
        } else {
            worldNode.position = .zero
        }

        if flash > 0 {
            flash = max(0, flash - CGFloat(dt) * 1.5)
            flashNode.alpha = flash * 0.3
            flashNode.color = flashColor ?? playfield.ink
        } else {
            flashNode.alpha = 0
            flashColor = nil
        }

        #if DEBUG
        runDemo()
        #endif

        switch gameState {
        case .title, .paused, .cleared:
            break
        case .countdown:
            // Keep the ball locked to its bar so a continue revive can’t drift into a kill zone.
            if var riding = onBar,
               let idx = bars.firstIndex(where: { $0.node === riding.node }) {
                riding = bars[idx]
                onBar = riding
                ballY = riding.y - Constants.ballRadius
                syncBallNode()
            } else if onVirtualFloor {
                ballY = virtualFloorY - Constants.ballRadius
                syncBallNode()
            }
            countdownRemaining = max(0, countdownRemaining - dt)
            if countdownRemaining <= 0 {
                countdownRemaining = 0
                gameState = .play
                Haptics.start()
            }
        case .dead:
            deadTimer += dt
            ballVY += 900 * CGFloat(dt)
            ballY += ballVY * CGFloat(dt)
            syncBallNode()
            if match != nil, spectateClock != nil {
                updateSpectate(dt: dt)
            }
        case .play:
            updatePlay(dt: CGFloat(dt))
        }

        updateGhosts()
        publishSession()
        restIfStill(dt: dt)
    }

    private func updatePlay(dt: CGFloat) {
        // A card of the lesson is up: the game stands still behind it.
        guard lesson?.progress.isMoving != false else { return }
        elapsed += TimeInterval(dt)
        if let limit = match?.mode.timeLimit, elapsed >= limit {
            elapsed = limit
            endMatchTimeUp()
            return
        }
        if let target = match?.mode.target, matchProgress >= target {
            endMatchTimeUp(finished: true)
            return
        }
        if match?.mode == .suddenDeath {
            let steps = Int(elapsed / MatchRules.suddenDeathStep)
            if steps > suddenDeathSteps {
                suddenDeathSteps = steps
                spawnComboPopup("Faster!", fontSize: 26, fill: playfield.danger, at: CGPoint(x: size.width / 2, y: size.height * 0.6))
                Haptics.ui()
            }
        }
        if match?.mode == .lowGround {
            if ballY < playHeight * MatchRules.lowGroundZone {
                highTime += TimeInterval(dt)
                if highTime >= MatchRules.lowGroundLimit {
                    highTime = 0
                    kill(atBottom: false)
                    return
                }
            } else {
                highTime = 0
            }
        }
        if match != nil {
            updateAttacks(dt: TimeInterval(dt))
        } else if mapLevel?.sawWaves == true {
            updateSawWaves(dt: TimeInterval(dt))
            updateAttacks(dt: TimeInterval(dt))
        }
        runStats.noteTime(elapsed: elapsed, bankedScore: score)
        pendingPlay.seconds += Double(dt)
        if pendingPlay.seconds >= 2 {
            flushPlay()
        }

        // Manual 2×: leaving the lower 75% fully disables (must re-tap).
        // Auto 2×: stays armed and reactivates when the ball is back in the lower 75%.
        if doubleSpeedMode == .manual && !isInDoubleSpeedZone {
            doubleSpeedMode = .off
        }
        // Map levels: the top quarter is the same line 2× uses.
        if mapLevel != nil, !levelFeats.wentHigh, !isInDoubleSpeedZone {
            levelFeats.wentHigh = true
        }

        var baseSpeed = min(400, 70 + headStartSpeed + CGFloat(elapsed) * 1.8)
        if let mapLevel {
            baseSpeed = min(mapLevel.maxSpeed, mapLevel.startSpeed + CGFloat(elapsed) * mapLevel.speedRamp)
        }
        if gentleRun {
            baseSpeed *= NewPlayerHelp.gentleRiseFactor
        }
        if usesArcadeHurdles, match == nil {
            // A little slower while a new bar type starts, so two kinds of difficulty don't arrive together.
            baseSpeed = max(70, baseSpeed - CGFloat(runSkills.plan.easedSteps(at: level)) * Constants.speedPerLevel)
        }
        if slowdownRemaining > 0 {
            let reduction = CGFloat(Constants.slowdownLevelSteps) * Constants.speedPerLevel
            riseSpeed = max(min(70, baseSpeed), baseSpeed - reduction)
        } else {
            riseSpeed = baseSpeed
        }
        // 2× only accelerates rising bars — ball move / fall stay at normal speed.
        riseSpeed *= speedMul
        if let mode = match?.mode {
            riseSpeed *= mode.riseFactor(elapsed: elapsed)
        }
        if speedSpikeLeft > 0 {
            riseSpeed *= MatchAttack.speedFactor
        }
        if lesson != nil {
            riseSpeed = lessonRiseSpeed
            lessonGuideHolder.position.y += riseSpeed * dt
        }

        for i in bars.indices {
            bars[i].y -= riseSpeed * dt
            positionBar(&bars[i])
        }
        nextBarY -= riseSpeed * dt
        courseScroll += riseSpeed * dt
        if awayLeft > 0 {
            awayLeft = max(0, awayLeft - TimeInterval(dt))
            ensureBars()
            if awayLeft <= 0 { comeBack() }
            return
        }
        if mapLevel != nil || usesArcadeHurdles {
            updateHurdles(dt: dt)
            if hotBurned {
                hotBurned = false
                let burnedAt = CGPoint(x: ballX, y: size.height - ballY - Constants.ballRadius)
                kill(atBottom: false)
                // Not when an Auto Burst saved it.
                if gameState != .play || awayLeft > 0 {
                    let flames = BallHeatNode.flames(ballRadius: Constants.ballRadius)
                    flames.position = burnedAt
                    flames.zPosition = 30
                    worldNode.addChild(flames)
                    flamesNode = flames
                }
                return
            }
        }
        let riding = ridingBar
        if let riding, riding.kind != .plain {
            lastHurdleTouch = (riding.kind, elapsed)
        }

        // Constant horizontal speed while held — acceleration felt "stuck" then suddenly fast.
        var moveSpeed = Constants.moveSpeed * CGFloat(runSkills.handling.speedFactor)
        // Everyone in a match has the same handling, whichever app they play on: there it ends with the bar.
        let lasts = match == nil
        iceLeft = riding?.hurdle == .icy ? (lasts ? iceTime : 0) : max(0, iceLeft - TimeInterval(dt))
        stickyLeft = riding?.hurdle == .sticky ? (lasts ? stickyTime : 0) : max(0, stickyLeft - TimeInterval(dt))
        if riding?.hurdle == .sticky || stickyLeft > 0 {
            moveSpeed *= 0.5
        }
        // It starts as the ball leaves the bar.
        let isOnHot = riding?.kind == .hot
        boostLeft = isOnHot ? (lasts ? boostTime : 0) : max(0, boostLeft - TimeInterval(dt))
        if boostLeft > 0, !isOnHot {
            moveSpeed *= CGFloat(Handling.hotBoost)
        }
        let targetVX: CGFloat
        switch moveInput {
        case .left:
            targetVX = -moveSpeed
        case .right:
            targetVX = moveSpeed
        case .slide:
            // Heads for the thumb's target at up to the same top speed; stops on it.
            let wanted = dt > 0 ? (slideTargetX - ballX) / dt : 0
            targetVX = min(max(wanted, -moveSpeed), moveSpeed)
        case .none:
            targetVX = 0
        }
        if riding?.hurdle == .icy || iceLeft > 0 {
            // Ice: slow to start and stop; with no thumb the ball keeps sliding.
            if moveInput == .none {
                ballVX *= max(0, 1 - CGFloat(runSkills.handling.iceFriction) * dt)
            } else {
                let step = CGFloat(runSkills.handling.iceAnswer) * dt
                ballVX += min(max(targetVX - ballVX, -step), step)
            }
        } else {
            ballVX = targetVX
        }
        ballX += ballVX * dt
        if riding?.hurdle == .conveyor, let riding {
            ballX += riding.direction * CGFloat(runSkills.handling.conveyorPush) * dt
        }
        updateJellyFlight(dt: dt)

        let minX = ballMinX
        let maxX = ballMaxX
        if ballX < minX {
            ballX = minX
            ballVX = 0
        } else if ballX > maxX {
            ballX = maxX
            ballVX = 0
        }

        if onVirtualFloor {
            ballY = virtualFloorY - Constants.ballRadius
            ballVY = 0
            if let pickup = tryPickupFromVirtualFloor() {
                hideVirtualFloor(animated: true)
                onBar = pickup
                Haptics.land()
                if let idx = bars.firstIndex(where: { $0.id == pickup.id }) {
                    commitSafeLanding(at: idx)
                } else {
                    bankPendingSkipScore()
                    skipStreak = 0
                }
            }
        } else if var riding = onBar {
            // Find matching bar by identity of node
            if let idx = bars.firstIndex(where: { $0.node === riding.node }) {
                riding = bars[idx]
                onBar = riding
                ballY = riding.y - Constants.ballRadius
                if ballX < riding.x - 1 || ballX > riding.x + riding.w + 1 {
                    leaveBar()
                    ballVY = 40
                    Haptics.leaveBar()
                }
            } else {
                leaveBar()
            }
        } else {
            let prevBottom = ballY + Constants.ballRadius
            ballVY += Self.gravity * dt
            if ballVY > 780 { ballVY = 780 }
            ballY += ballVY * dt
            let currBottom = ballY + Constants.ballRadius

            if virtualFloorActive,
               ballVY >= 0,
               prevBottom <= virtualFloorY + 4,
               currBottom >= virtualFloorY {
                ballY = virtualFloorY - Constants.ballRadius
                ballVY = 0
                onVirtualFloor = true
            } else {
                if hitsSaw(prevBottom: prevBottom) { return }
                let landedID = tryLand(dt: dt, prevBottom: prevBottom)
                if landedID != nil, virtualFloorActive {
                    hideVirtualFloor(animated: true)
                }
                // Score fall-through skips into pending first, then bank on land.
                scoreSkippedBars(prevBottom: prevBottom, currBottom: currBottom, landedID: landedID)
                if let landedID,
                   let idx = bars.firstIndex(where: { $0.id == landedID }) {
                    commitSafeLanding(at: idx)
                }
            }
        }

        // Gift timers tick in real time (not accelerated by 2×).
        if magnetRemaining > 0 {
            magnetRemaining = max(0, magnetRemaining - TimeInterval(dt))
        }
        if slowdownRemaining > 0 {
            slowdownRemaining = max(0, slowdownRemaining - TimeInterval(dt))
        }
        if slowdownSpawnWait > 0 {
            slowdownSpawnWait = max(0, slowdownSpawnWait - TimeInterval(dt))
        }
        shieldRemaining = max(0, shieldRemaining - TimeInterval(dt))
        updateDrop(dt: TimeInterval(dt))

        // Bars that rise fully above the ball without being used count as skips.
        scoreBarsPassedAbove()
        // Safe on a platform → lock in any pending skip combo points.
        if onBar != nil || onVirtualFloor {
            bankPendingSkipScore()
        }
        collectNearbyRings()
        collectNearbyMagnets()
        pullRingsAboveBall()
        collectNearbySlowdowns()
        collectNearbyGems()
        collectNearbySavings()

        syncBallNode()

        if lesson != nil {
            updateLesson(dt: TimeInterval(dt))
            guard gameState == .play else { return }
        }

        if ballY + Constants.ballRadius >= sawTop {
            if shieldRemaining > 0 {
                bounceOffSaw()
            } else {
                kill(atBottom: true)
                return
            }
        }

        // Top of screen in prototype coords is y near 0
        if ballY - Constants.ballRadius <= Constants.topDeathLine {
            if shieldRemaining > 0 {
                dropThroughTop()
            } else {
                kill(atBottom: false)
                return
            }
        }

        ensureBars()
        reportMatchBall()
    }

    /// The bar the ball is riding, as it is now.
    private var ridingBar: BarData? {
        guard let onBar, !onVirtualFloor else { return nil }
        return bars.first { $0.node === onBar.node }
    }

    /// Map levels: moving, blinking and crumbling bars.
    private func updateHurdles(dt: CGFloat) {
        // Off the hot bar the ball cools in a moment. Only its look: the bar's own time starts again at once.
        ballHeat = max(0, ballHeat - dt / 0.35)
        var broken: [Int] = []
        for i in bars.indices {
            let isRidden = onBar.map { $0.node === bars[i].node } ?? false
            let kind = bars[i].kind
            if kind != .plain, !announcedBars.contains(kind), bars[i].y < playHeight {
                // On screen for the first time ever: its card shows once.
                announcedBars.insert(kind)
                // A match has the blinking bar, not the ghost the card tells of.
                if !(kind == .blinking && match != nil), ProgressStore.shared.meet(kind) {
                    session?.newBar = kind
                }
            }
            if kind == .hot {
                let limit = hotTime
                if isRidden {
                    let left = (bars[i].hotLeft ?? limit) - TimeInterval(dt)
                    bars[i].hotLeft = left
                    let heat = CGFloat(max(0, min(1, 1 - left / limit)))
                    showHeat(heat, of: bars[i])
                    ballHeat = heat
                    if left <= 0 {
                        if shieldRemaining > 0 {
                            // The Shield takes the burn, and the bar starts heating again.
                            breakShield()
                            bars[i].hotLeft = nil
                            showHeat(0, of: bars[i])
                            ballHeat = 0
                        } else {
                            hotBurned = true
                        }
                    }
                } else if bars[i].hotLeft != nil {
                    bars[i].hotLeft = nil
                    showHeat(0, of: bars[i])
                }
            }
            switch bars[i].hurdle {
            case .moving?:
                if isRidden {
                    // Brake: the bar swings slower under the ball.
                    bars[i].phase -= 1.6 * dt * CGFloat(1 - runSkills.handling.movingRideFactor)
                }
                let x = bars[i].baseX + bars[i].moveAmp * sin(CGFloat(animTime) * 1.6 + bars[i].phase)
                let dx = x - bars[i].x
                bars[i].x = x
                positionBar(&bars[i])
                let fastest = bars[i].moveAmp * 1.6 * dt
                showMotion(of: bars[i], share: fastest > 0 ? max(-1, min(1, dx / fastest)) : 0)
                if isRidden {
                    ballX += dx
                    slideTargetX += dx
                }
            case .blinking? where bars[i].isGhost:
                if !bars[i].ghostIsSpent, onBar == nil,
                   ballX > bars[i].x - 2, ballX < bars[i].x + bars[i].w + 2,
                   ballY + Constants.ballRadius >= bars[i].y, ballY - Constants.ballRadius <= bars[i].y + bars[i].h {
                    spendGhost(at: i)
                }
            case .blinking?:
                // 2.4 s a beat: solid for 1.6 s, then gone for 0.8 s.
                let beat = (CGFloat(animTime) + bars[i].phase / (2 * .pi) * 2.4).truncatingRemainder(dividingBy: 2.4)
                let solid = beat < 1.6
                if solid != bars[i].solid {
                    bars[i].solid = solid
                    bars[i].node.alpha = solid ? 1 : 0.18
                    bars[i].shadow.alpha = solid ? 1 : 0
                    if !solid, isRidden {
                        leaveBar()
                        ballVY = 40
                        Haptics.leaveBar()
                    }
                }
                if !solid, beat > 2.1 {
                    // A blink before it comes back.
                    bars[i].node.alpha = 0.45
                }
            case .crumbling?:
                guard let left = bars[i].crumbleLeft else { break }
                let next = left - TimeInterval(dt)
                bars[i].crumbleLeft = next
                let limit = crumbleTime
                let cracked = CGFloat(max(0, min(1, 1 - next / limit)))
                // Half cracked at the first touch, so it is seen at once.
                bars[i].node.childNode(withName: Self.cracksName)?.alpha = 0.5 + 0.5 * cracked
                if !UIAccessibility.isReduceMotionEnabled, CGFloat.random(in: 0..<1) < 14 * dt {
                    dropRocks(from: bars[i], count: 1, breaking: false)
                }
                if next <= 0 {
                    broken.append(i)
                }
            default:
                break
            }
        }
        for i in broken.reversed() {
            let bar = bars[i]
            if onBar.map({ $0.node === bar.node }) ?? false {
                leaveBar()
                ballVY = 40
                Haptics.leaveBar()
            }
            if !UIAccessibility.isReduceMotionEnabled {
                dropRocks(from: bar, count: max(8, Int(bar.w / 9)), breaking: true)
                scatterRings(of: bar, delay: 0)
            }
            removeNodes(of: bar)
            bars.remove(at: i)
        }
    }

    /// Seconds between a boss's saw rises.
    private static let sawWaveInterval: TimeInterval = 9

    /// Bosses: the saw rises for a few seconds, then sinks back, over and over.
    private func updateSawWaves(dt: TimeInterval) {
        sawWaveWait -= dt
        guard sawWaveWait <= 0 else { return }
        sawWaveWait = Self.sawWaveInterval
        sawCreepLeft = MatchAttack.duration
        spawnComboPopup("Saw rising!", fontSize: 20, fill: playfield.danger, at: CGPoint(x: size.width / 2, y: playHeight * 0.7))
        Haptics.leaveBar()
    }

    /// The finish bar was reached: stars, rewards and the result screen.
    private func completeLevel() {
        guard let level = mapLevel, gameState == .play else { return }
        gameState = .cleared
        moveInput = .none
        bankPendingSkipScore()
        flushPlay()
        magnetRemaining = 0
        slowdownRemaining = 0
        doubleSpeedMode = .off
        clearAttacks()
        hideVirtualFloor(animated: false)
        runNeedsFinalize = false
        let ringsToBank = max(0, ringsEarned - ringsBanked)
        ringsBanked = ringsEarned
        let share = StarRating.share(collected: ringsCollected, appeared: levelRingsAppeared, skipped: levelRingsSkipped)
        let runRings = ringsEarned
        let runGems = levelGemsFound
        let usedResume = levelUsedResume
        let usedBurst = levelUsedBurst
        let feats = levelFeats
        flash = 1
        flashColor = Constants.ringGold
        Haptics.celebrate()
        if !UIAccessibility.isReduceMotionEnabled {
            let origin = CGPoint(x: ballX, y: size.height - ballY)
            spawnShockwave(at: origin, color: Constants.ringGold, width: 12, delay: 0)
            spawnBurstRays(at: origin, colors: [Constants.ringGold, playfield.green, playfield.ink])
        }
        Task { @MainActor in
            if ringsToBank > 0 {
                LocalLeaderboard.shared.recordRings(ringsToBank)
            }
            // A pass gives the try's heart back.
            HeartsStore.shared.refundIfCharged(level.number)
            let result = MapProgressStore.shared.recordPass(
                level: level,
                ringShare: share,
                runRings: runRings,
                runGems: runGems,
                usedResume: usedResume,
                usedBurst: usedBurst,
                feats: feats
            )
            let map = MapProgressStore.shared.progress
            ProgressStore.shared.recordMap(stars: map.totalStars, levelsPassed: map.levelsPassed)
            self.session?.levelResult = result
            self.publishSession()
        }
        publishSession()
    }

    private func tryPickupFromVirtualFloor() -> BarData? {
        for i in bars.indices {
            let bar = bars[i]
            guard bar.solid, bar.kind != .saw else { continue }
            let withinX = ballX > bar.x - 2 && ballX < bar.x + bar.w + 2
            // Rising bar meets the virtual catch line under the ball.
            if withinX,
               bar.y <= virtualFloorY + 8,
               bar.y >= virtualFloorY - 20 {
                ballY = bar.y - Constants.ballRadius
                ballVY = 0
                return bars[i]
            }
        }
        return nil
    }

    private func collectNearbyRings() {
        let collectR = Constants.ballRadius + Constants.ringRadius + 4
        let collectR2 = collectR * collectR
        for i in bars.indices {
            guard !bars[i].rings.isEmpty else { continue }
            let ringY = bars[i].y - Constants.ringHover
            // Walk indices backward so removals stay safe.
            for r in bars[i].rings.indices.reversed() {
                let ringX = bars[i].x + bars[i].rings[r].localX
                let dx = ballX - ringX
                let dy = ballY - ringY
                if dx * dx + dy * dy <= collectR2 {
                    collectRing(barIndex: i, ringIndex: r)
                }
            }
        }
    }

    private func collectRing(barIndex: Int, ringIndex: Int, playHaptic: Bool = true) {
        guard bars.indices.contains(barIndex),
              bars[barIndex].rings.indices.contains(ringIndex) else { return }
        let ringNode = bars[barIndex].rings[ringIndex].node
        bars[barIndex].rings.remove(at: ringIndex)
        // A ring on a skipped bar picked up later (a magnet): it counts in full, not at 50%.
        if levelSkippedBars.contains(bars[barIndex].id) {
            levelRingsSkipped = max(0, levelRingsSkipped - 1)
        }
        score += points(Constants.ringPoints)
        awardRingPickup(playHaptic: playHaptic)
        if bars[barIndex].sweepable, bars[barIndex].rings.isEmpty {
            bars[barIndex].sweepable = false
            score += points(Constants.sweepPoints)
            if mapLevel != nil { levelFeats.fullBars += 1 }
        }

        let pop = SKAction.group([
            SKAction.scale(to: 1.55, duration: 0.12),
            SKAction.fadeOut(withDuration: 0.14)
        ])
        ringNode.run(SKAction.sequence([pop, SKAction.removeFromParent()]))
    }

    /// Counts the ring itself; its points are for touching it, so the caller adds those.
    private func awardRingPickup(playHaptic: Bool) {
        ringsCollected += 1
        if !isPlayground, ShopStore.shared.isActive(.rings) {
            bonusRings += 1
        }
        // Missions and Burst count the ring itself, not the doubler's extra.
        pendingPlay.rings += 1
        if blastCharge < blastCapacity {
            blastCharge += 1
        }
        SoundManager.shared.playPickup()
        if playHaptic {
            Haptics.ring()
        }
    }

    /// While the magnet is active, every bar on screen above the ball gives up its rings:
    /// all of them at pickup, then each bar as the ball drops below it.
    private func pullRingsAboveBall() {
        guard magnetRemaining > 0 else { return }
        let ballTop = ballY - Constants.ballRadius
        for i in bars.indices where bars[i].y > 0 && bars[i].y + bars[i].h < ballTop {
            vacuumRingsOnBar(at: i)
        }
    }

    /// Magnet vacuum: rings fly toward the ball, then vanish. They pay no points.
    private func vacuumRingsOnBar(at index: Int) {
        guard bars.indices.contains(index), !bars[index].rings.isEmpty else { return }
        let pulled = bars[index].rings
        bars[index].rings.removeAll()
        bars[index].sweepable = false
        // Rings on a bar already counted as skipped (at 50%) now count in full, not 150%.
        if levelSkippedBars.contains(bars[index].id) {
            levelRingsSkipped = max(0, levelRingsSkipped - pulled.count)
        }

        for (offset, ring) in pulled.enumerated() {
            awardRingPickup(playHaptic: false)
            animateRingMagnetPull(ring.node, stagger: TimeInterval(offset) * 0.045)
        }
        Haptics.ring()
    }

    private func animateRingMagnetPull(_ node: SKSpriteNode, stagger: TimeInterval) {
        node.removeAllActions()
        node.zPosition = 40
        let start = node.position
        let duration: CGFloat = 0.38

        let wait = SKAction.wait(forDuration: stagger)
        let pull = SKAction.customAction(withDuration: duration) { [weak self] n, elapsed in
            guard let self else { return }
            let u = min(1, CGFloat(elapsed) / duration)
            // Ease-in so they accelerate into the ball.
            let e = u * u * u
            let target = self.ballNode.position
            n.position = CGPoint(
                x: start.x + (target.x - start.x) * e,
                y: start.y + (target.y - start.y) * e
            )
            n.setScale(1.0 - 0.65 * e)
            n.zRotation = CGFloat(elapsed) * 10
        }
        let fade = SKAction.sequence([
            SKAction.wait(forDuration: duration * 0.55),
            SKAction.fadeOut(withDuration: duration * 0.45)
        ])
        node.run(SKAction.sequence([
            wait,
            SKAction.group([pull, fade]),
            SKAction.removeFromParent()
        ]))
    }

    private func collectNearbyMagnets() {
        // Like rings and gems: the ball has to touch it.
        let collectR = Constants.ballRadius + Constants.magnetSize * 0.5 + 4
        for i in bars.indices where bars[i].hasMagnet {
            let dx = ballX - (bars[i].x + bars[i].magnetLocalX)
            let dy = ballY - (bars[i].y - Constants.ringHover)
            if dx * dx + dy * dy <= collectR * collectR {
                collectMagnet(at: i)
            }
        }
    }

    private func collectMagnet(at index: Int) {
        guard bars.indices.contains(index), bars[index].hasMagnet else { return }
        bars[index].hasMagnet = false
        let node = bars[index].magnetNode
        bars[index].magnetNode = nil
        magnetRemaining = Constants.magnetDuration
        pendingPlay.magnets += 1
        shareAssist(.magnet, seconds: Constants.magnetDuration)
        SoundManager.shared.playPickup()
        Haptics.start()

        guard let node else { return }
        let pop = SKAction.group([
            SKAction.scale(to: 1.6, duration: 0.14),
            SKAction.fadeOut(withDuration: 0.16)
        ])
        node.run(SKAction.sequence([pop, SKAction.removeFromParent()]))
    }

    private func collectNearbySlowdowns() {
        let collectR = Constants.ballRadius + Constants.slowdownSize + 14
        let collectR2 = collectR * collectR
        for i in bars.indices {
            guard bars[i].hasSlowdown else { continue }
            if let riding = onBar, riding.node === bars[i].node {
                collectSlowdown(at: i)
                continue
            }
            let hover = bars[i].rings.isEmpty ? Constants.slowdownHover : Constants.slowdownHoverAboveRings
            let giftX = bars[i].x + bars[i].slowdownLocalX
            let giftY = bars[i].y - hover
            let dx = ballX - giftX
            let dy = ballY - giftY
            if dx * dx + dy * dy <= collectR2 {
                collectSlowdown(at: i)
            }
        }
    }

    private func collectSlowdown(at index: Int) {
        guard bars.indices.contains(index), bars[index].hasSlowdown else { return }
        bars[index].hasSlowdown = false
        let node = bars[index].slowdownNode
        bars[index].slowdownNode = nil
        slowdownRemaining = Constants.slowdownDuration
        shareAssist(.slowdown, seconds: Constants.slowdownDuration)
        SoundManager.shared.playPickup()
        Haptics.start()

        guard let node else { return }
        let pop = SKAction.group([
            SKAction.scale(to: 1.6, duration: 0.14),
            SKAction.fadeOut(withDuration: 0.16)
        ])
        node.run(SKAction.sequence([pop, SKAction.removeFromParent()]))
    }

    private func collectNearbySavings() {
        for i in bars.indices {
            guard let pickup = bars[i].saving else { continue }
            let reach = Constants.ballRadius + (pickup == .life ? Lives.lifeSize : Lives.shieldSize) * 0.5 + 4
            let y = bars[i].y - Constants.ringHover
            let dx = ballX - (bars[i].x + bars[i].savingLocalX)
            let dy = ballY - y
            guard dx * dx + dy * dy <= reach * reach else { continue }
            bars[i].saving = nil
            let node = bars[i].savingNode
            bars[i].savingNode = nil
            let words: String
            switch pickup {
            case .life where lives < Lives.most:
                lives += 1
                words = "+1 life"
            case .life:
                score += Lives.fullPoints
                words = "+\(Lives.fullPoints)"
            case .shield:
                shieldRemaining = Lives.shieldSeconds
                words = "Shield!"
            }
            spawnComboPopup(words, fontSize: 22, fill: playfield.green, at: CGPoint(x: ballX, y: y))
            SoundManager.shared.playPickup()
            Haptics.start()
            let pop = SKAction.group([SKAction.scale(to: 1.7, duration: 0.18), SKAction.fadeOut(withDuration: 0.2)])
            node?.run(SKAction.sequence([pop, SKAction.removeFromParent()]))
        }
    }

    // MARK: - Shield and lives

    private func clearLives() {
        lives = 0
        livesLost = 0
        awayLeft = 0
        drop = nil
        shieldRemaining = 0
    }

    private func breakShield() {
        shieldRemaining = 0
        drop = nil
        Haptics.blast()
        let popping = SKSpriteNode(texture: ShieldStyle.bubbleTexture)
        popping.size = bubbleNode.size
        popping.position = CGPoint(x: ballX, y: size.height - ballY)
        popping.zPosition = 24
        worldNode.addChild(popping)
        let still = UIAccessibility.isReduceMotionEnabled
        let pop = SKAction.group([SKAction.scale(to: still ? 1 : 1.7, duration: 0.25), SKAction.fadeOut(withDuration: 0.25)])
        popping.run(SKAction.sequence([pop, SKAction.removeFromParent()]))
        if !still {
            spawnBurstRays(at: popping.position, colors: [ShieldStyle.green, .white, ShieldStyle.edge])
        }
    }

    /// The saw would have ended it: the ball is thrown up instead, to land on a bar.
    private func bounceOffSaw() {
        breakShield()
        leaveBar()
        ballY = sawTop - Constants.ballRadius - 1
        ballVY = -Lives.shieldBounce
        syncBallNode()
    }

    /// The top line would have ended it: the ball falls through its bar, and any right under it.
    private func dropThroughTop() {
        breakShield()
        leaveBar()
        ballY = Constants.topDeathLine + Constants.ballRadius + 1
        ballVY = 40
        for i in bars.indices where bars[i].y < ballY + Constants.ballRadius + Constants.barGap * 0.75 {
            bars[i].passed = true
            // Not a skip: no points for it.
            bars[i].scored = true
        }
        // There is no time to steer past a saw bar right under them.
        clearSaw(under: ballY, gaps: SawBars.dropGaps)
        syncBallNode()
    }

    private func loseLife() {
        lives -= 1
        livesLost += 1
        // From here on the run isn't on one life: the One Life board and the career's levels with no Resume stop here.
        runStats.noteDeath(bankedScore: score)
        if levelAtFirstResume == nil { levelAtFirstResume = level }
        awayLeft = Lives.awaySeconds
        onBar = nil
        ballVX = 0
        ballVY = 0
        // The thumb still steers: it may be down the whole time.
        discardPendingSkipScore()
        magnetRemaining = 0
        slowdownRemaining = 0
        doubleSpeedMode = .off
        hideVirtualFloor(animated: false)
        shake = 12
        flash = 0.45
        let hit = CGPoint(x: ballX, y: size.height - ballY)
        spawnBurst(at: hit, count: 24)
        ballNode.isHidden = true
        syncBubble()
        syncBallEffects()
        spawnComboPopup(
            lives == 1 ? "Last life" : "\(lives) lives left", fontSize: 28, fill: playfield.danger,
            at: CGPoint(x: size.width / 2, y: playHeight * 0.42)
        )
        Haptics.death()
        SoundManager.shared.playLifeLost()
        publishSession()
    }

    private func comeBack() {
        shieldRemaining = Lives.returnShield
        ballNode.isHidden = false
        placeBallAfterContinue()
        guard !UIAccessibility.isReduceMotionEnabled else {
            Haptics.start()
            return
        }
        // From just above the top edge, the bubble included.
        drop = (0, ballY + Lives.bubbleSize)
        syncBallNode()
    }

    /// The next ball's fall onto its bar, with the landing felt when it is seen.
    private func updateDrop(dt: TimeInterval) {
        guard let last = drop else { return }
        let time = last.time + dt
        drop = time < Lives.dropFall + Lives.dropHop ? (time, last.height) : nil
        // Steered off its bar on the way down, it has nothing to land on.
        if last.time < Lives.dropFall, time >= Lives.dropFall, onBar != nil {
            Haptics.land()
            spawnLandingEffect(at: CGPoint(x: ballX, y: size.height - ballY - Constants.ballRadius))
        }
    }

    private func collectNearbyGems() {
        let collectR = Constants.ballRadius + Constants.gemSize * 0.5 + 4
        for i in bars.indices where bars[i].hasGem {
            let dx = ballX - (bars[i].x + bars[i].gemLocalX)
            let dy = ballY - (bars[i].y - Constants.ringHover)
            if dx * dx + dy * dy <= collectR * collectR {
                collectGem(at: i)
            }
        }
    }

    /// Gems bank immediately, so they survive dying or quitting mid-run.
    private func collectGem(at index: Int) {
        let node = bars[index].gemNode
        bars[index].hasGem = false
        bars[index].gemNode = nil
        SoundManager.shared.playPickup()
        Haptics.start()
        noteGemPickup()

        guard let node else { return }
        let pop = SKAction.group([
            SKAction.scale(to: 1.8, duration: 0.18),
            SKAction.fadeOut(withDuration: 0.20)
        ])
        node.run(SKAction.sequence([pop, SKAction.removeFromParent()]))
    }

    /// Counts a gem: banked at once in a run, only shown in Playground.
    private func noteGemPickup() {
        pendingPlay.gems += 1
        if isPlayground {
            playgroundGems += 1
        } else {
            let found = ShopStore.shared.isActive(.gems) ? 2 : 1
            levelGemsFound += found
            Task { @MainActor in
                LocalLeaderboard.shared.recordGems(found)
            }
        }
    }

    /// `autoNote` is set when Auto Burst fired it instead of a death.
    func activateBlast(autoNote: String? = nil) {
        // Map levels have no Burst.
        guard gameState == .play, awayLeft <= 0, mapLevel == nil, blastCharge >= blastCapacity else { return }
        if lesson != nil {
            guard lesson?.progress.phase == .doing else { return }
            switch lesson?.progress.step {
            case .burst: lesson?.progress.count = 1
            case .freePlay: break
            default: return
            }
        }
        drop = nil
        blastCharge = 0
        blastUses = min(blastUses + 1, Constants.blastCapacities.count - 1)
        if playground?.burstAlwaysFull == true {
            blastCharge = blastCapacity
        }
        discardPendingSkipScore()
        onBar = nil
        moveInput = .none

        // Score 2× land points for every bar currently on screen, then blow them away.
        let snapshot = bars
        if mapLevel != nil {
            levelUsedBurst = true
            for bar in snapshot {
                if let course = bar.courseIndex, course >= 0 {
                    levelBarsPassed = max(levelBarsPassed, course + 1)
                }
            }
            // The finish comes back after the bar the ball lands on.
            if snapshot.contains(where: \.isFinish) {
                finishSpawned = false
            }
        }
        // They don't count toward levels.
        let burstPoints = points(snapshot.count * Constants.landPoints * 2)
        score += burstPoints

        let origin = CGPoint(x: ballX, y: size.height - ballY)
        playBurstEffect(from: origin, bars: snapshot, points: burstPoints, autoNote: autoNote)
        clearBars()
        // The bars the other balls were on are gone from this screen.
        ghosts.values.forEach { $0.forget() }

        shake = UIAccessibility.isReduceMotionEnabled ? 0 : 16
        flash = 1
        flashColor = runBurstStyle.palette.flash
        Haptics.blast()
        SoundManager.shared.playBurst()
        seatBallOnNextBar()
        if match != nil {
            Task { @MainActor in matchEngine.localBurst() }
        }
        publishSession()
    }

    // MARK: - Burst effect

    /// Gold shockwave from the ball; each on-screen bar shatters as the wave reaches it.
    private func playBurstEffect(from origin: CGPoint, bars: [BarData], points: Int, autoNote: String?) {
        let palette = runBurstStyle.palette
        if !UIAccessibility.isReduceMotionEnabled {
            spawnShockwave(at: origin, color: palette.waves.0, width: 16, delay: 0)
            spawnShockwave(at: origin, color: palette.waves.1, width: 8, delay: 0.09)
            spawnBurstRays(at: origin, colors: palette.rays)
            let waveSpeed: CGFloat = 1500
            for bar in bars {
                let center = CGPoint(x: bar.x + bar.w / 2, y: size.height - bar.y - bar.h / 2)
                guard center.y > -20, center.y < size.height + 20 else { continue }
                let distance = hypot(center.x - origin.x, center.y - origin.y)
                shatter(bar, center: center, away: origin, delay: TimeInterval(distance / waveSpeed), colors: palette.pieces)
            }
        }
        spawnBurstPopup(points: points, autoNote: autoNote)
    }

    private func spawnShockwave(at point: CGPoint, color: SKColor, width: CGFloat, delay: TimeInterval) {
        let ring = SKShapeNode(circleOfRadius: 100)
        ring.fillColor = .clear
        ring.strokeColor = color
        ring.lineWidth = width
        ring.position = point
        ring.zPosition = 25
        ring.setScale(0.1)
        ring.alpha = 0
        worldNode.addChild(ring)

        let grow = SKAction.scale(to: size.height / 100, duration: 0.6)
        grow.timingMode = .easeOut
        ring.run(SKAction.sequence([
            SKAction.wait(forDuration: delay),
            SKAction.fadeAlpha(to: 0.9, duration: 0.01),
            SKAction.group([grow, SKAction.fadeOut(withDuration: 0.6)]),
            SKAction.removeFromParent()
        ]))
    }

    // MARK: - Landing effect

    /// The landing effect worn this run, where the ball meets the bar (SpriteKit coordinates).
    private func spawnLandingEffect(at point: CGPoint) {
        let style = runLandingStyle
        guard style != .classic, !UIAccessibility.isReduceMotionEnabled else { return }
        func fade(_ node: SKNode, _ actions: [SKAction], duration: TimeInterval) {
            worldNode.addChild(node)
            node.run(.sequence([
                .group(actions + [.fadeOut(withDuration: duration)]),
                .removeFromParent()
            ]))
        }
        switch style {
        case .classic:
            return
        case .dust:
            for side: CGFloat in [-1, 1] {
                for _ in 0..<3 {
                    let puff = SKShapeNode(circleOfRadius: CGFloat.random(in: 3...5))
                    puff.fillColor = playfield.ink.withAlphaComponent(0.35)
                    puff.strokeColor = .clear
                    puff.position = CGPoint(x: point.x + side * 8, y: point.y + 4)
                    puff.zPosition = 9
                    let move = SKAction.moveBy(x: side * CGFloat.random(in: 14...26), y: CGFloat.random(in: 4...12), duration: 0.35)
                    move.timingMode = .easeOut
                    fade(puff, [move, .scale(to: 1.8, duration: 0.35)], duration: 0.35)
                }
            }
        case .ripple:
            let ring = SKShapeNode(ellipseOf: CGSize(width: 24, height: 8))
            ring.fillColor = .clear
            ring.strokeColor = playfield.ink.withAlphaComponent(0.6)
            ring.lineWidth = 2
            ring.position = point
            ring.zPosition = 9
            let grow = SKAction.scale(to: 4, duration: 0.4)
            grow.timingMode = .easeOut
            fade(ring, [grow], duration: 0.4)
        case .stars:
            for _ in 0..<6 {
                let spark = SKShapeNode(rectOf: CGSize(width: 5, height: 5), cornerRadius: 1)
                spark.fillColor = Constants.ringGold
                spark.strokeColor = .clear
                spark.zRotation = .pi / 4
                spark.position = CGPoint(x: point.x + CGFloat.random(in: -10...10), y: point.y + 2)
                spark.zPosition = 9
                let move = SKAction.moveBy(x: CGFloat.random(in: -30...30), y: CGFloat.random(in: 14...34), duration: 0.45)
                move.timingMode = .easeOut
                fade(spark, [move, .rotate(byAngle: .pi, duration: 0.45), .scale(to: 0.4, duration: 0.45)], duration: 0.45)
            }
        }
    }

    /// Short streaks flying out of the ball, in the Burst effect's colors.
    private func spawnBurstRays(at point: CGPoint, colors: [SKColor]) {
        let count = 18
        for index in 0..<count {
            let angle = CGFloat(index) / CGFloat(count) * 2 * .pi
            let ray = SKShapeNode(rectOf: CGSize(width: 30, height: 5), cornerRadius: 2.5)
            ray.fillColor = colors[index % colors.count]
            ray.strokeColor = .clear
            ray.position = point
            ray.zRotation = angle
            ray.zPosition = 26
            worldNode.addChild(ray)

            let reach = CGFloat.random(in: 130...230)
            let move = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.45)
            move.timingMode = .easeOut
            ray.run(SKAction.sequence([
                SKAction.group([
                    move,
                    SKAction.scaleX(to: 0.2, duration: 0.45),
                    SKAction.fadeOut(withDuration: 0.45)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    /// Pieces stand in for the bar until `delay`, then fly off and tumble.
    /// `colors`: piece colors in turn; nil keeps the bar's own color.
    private func shatter(_ bar: BarData, center: CGPoint, away origin: CGPoint, delay: TimeInterval, colors: [SKColor]?) {
        let barColor = bar.hurdle?.color ?? bar.node.fillColor
        let count = max(3, Int(bar.w / 24))
        let pieceW = bar.w / CGFloat(count)
        for index in 0..<count {
            let piece = SKShapeNode(rectOf: CGSize(width: pieceW, height: bar.h))
            piece.fillColor = colors.map { $0[index % $0.count] } ?? barColor
            piece.strokeColor = .clear
            piece.position = CGPoint(x: bar.x + pieceW * (CGFloat(index) + 0.5), y: center.y)
            piece.zPosition = 20
            worldNode.addChild(piece)

            let dx = piece.position.x - origin.x
            let dy = piece.position.y - origin.y
            let length = max(1, hypot(dx, dy))
            let push = CGFloat.random(in: 70...160)
            let life = TimeInterval.random(in: 0.45...0.7)
            let fly = SKAction.moveBy(
                x: dx / length * push + CGFloat.random(in: -40...40),
                y: dy / length * push + CGFloat.random(in: -40...40),
                duration: life
            )
            fly.timingMode = .easeOut
            piece.run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.group([
                    fly,
                    SKAction.rotate(byAngle: CGFloat.random(in: -5...5), duration: life),
                    SKAction.scale(to: 0.2, duration: life),
                    SKAction.fadeOut(withDuration: life)
                ]),
                SKAction.removeFromParent()
            ]))
        }

        scatterRings(of: bar, delay: delay)
    }

    /// Uncollected rings on the bar scatter as sparkles; they are not banked.
    private func scatterRings(of bar: BarData, delay: TimeInterval) {
        for ring in bar.rings {
            let spark = SKSpriteNode(texture: RingStyle.gameTexture(), size: CGSize(width: 14, height: 14))
            spark.position = ring.node.position
            spark.zPosition = 21
            worldNode.addChild(spark)
            spark.run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.group([
                    SKAction.moveBy(x: CGFloat.random(in: -60...60), y: CGFloat.random(in: 20...90), duration: 0.5),
                    SKAction.scale(to: 0.1, duration: 0.5),
                    SKAction.fadeOut(withDuration: 0.5)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    /// The line under "AUTO BURST!": what paid for it.
    private func autoBurstNote(_ source: ShopStore.AutoBurstSource) -> String {
        switch source {
        case .pass(.unlimited):
            return "Unlimited pass"
        case .pass(.oncePerRun):
            return "This run's pass save"
        case .save:
            let left = ShopStore.shared.autoBurstSaves
            switch left {
            case 0: return "No saves left"
            case 1: return "1 save left"
            default: return "\(left) saves left"
            }
        }
    }

    private func spawnBurstPopup(points: Int, autoNote: String?) {
        let popup = SKNode()
        popup.position = CGPoint(x: size.width / 2, y: size.height * 0.58)
        popup.zPosition = 90
        popup.setScale(0.3)
        popup.alpha = 0
        addChild(popup)

        func line(_ text: String, size: CGFloat, fill: SKColor, stroke: SKColor, y: CGFloat) {
            // A solid copy underneath instead of a text stroke, which draws glyph overlaps.
            for (color, drop) in [(stroke, size * 0.07), (fill, 0)] {
                let label = SKLabelNode()
                label.attributedText = NSAttributedString(string: text, attributes: [
                    .font: UIFont.gameDisplay(size),
                    .foregroundColor: color
                ])
                label.horizontalAlignmentMode = .center
                label.verticalAlignmentMode = .center
                label.position = CGPoint(x: 0, y: y - drop)
                label.zPosition = drop == 0 ? 1 : 0
                popup.addChild(label)
            }
        }
        let burstStroke = SKColor(red: 0.55, green: 0.24, blue: 0, alpha: 1)
        if let autoNote {
            // Says why the run goes on.
            line("AUTO BURST!", size: 40, fill: Constants.ringGold, stroke: burstStroke, y: 0)
            line("+\(points.formatted())", size: 26, fill: playfield.ink, stroke: playfield.popupStroke, y: -42)
            line(autoNote, size: 18, fill: playfield.ink, stroke: playfield.popupStroke, y: -74)
        } else {
            line("BURST!", size: 50, fill: Constants.ringGold, stroke: burstStroke, y: 0)
            line("+\(points.formatted())", size: 26, fill: playfield.ink, stroke: playfield.popupStroke, y: -46)
        }

        popup.run(SKAction.sequence([
            SKAction.group([
                SKAction.fadeIn(withDuration: 0.08),
                SKAction.scale(to: 1.15, duration: 0.14)
            ]),
            SKAction.scale(to: 1, duration: 0.1),
            SKAction.wait(forDuration: 0.6),
            SKAction.group([
                SKAction.fadeOut(withDuration: 0.3),
                SKAction.moveBy(x: 0, y: 40, duration: 0.3)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    /// After a Burst: the next bar comes in at the bottom, under the ball, and the ball sits on it.
    private func seatBallOnNextBar() {
        hideVirtualFloor(animated: false)
        let barY = playHeight - Constants.virtualFloorInset
        let w: CGFloat = 160
        let margin: CGFloat = 20
        let x = min(max(ballX - w / 2, margin), size.width - margin - w)
        onBar = addBar(x: x, y: barY, w: w)
        ballX = min(max(ballX, x), x + w)
        ballY = barY - Constants.ballRadius
        ballVX = 0
        slideTargetX = ballX
        ballVY = 0
        // Following bars keep the normal spacing below it.
        nextBarY = barY + Constants.barGap
        commitSafeLanding(at: bars.count - 1)
        ensureBars()
        syncBallNode()
    }

    private func showVirtualFloor() {
        layoutVirtualFloor()
        virtualFloorActive = true
        onVirtualFloor = false
        virtualFloorNode.fillColor = Constants.ringGold.withAlphaComponent(0.9)
        virtualFloorNode.strokeColor = Constants.ringGold
        virtualFloorNode.isHidden = false
        virtualFloorNode.alpha = 0
        virtualFloorNode.setScale(1)
        virtualFloorNode.removeAllActions()
        virtualFloorNode.run(SKAction.fadeAlpha(to: 1, duration: 0.12))
        // Soft pulse while waiting for the next bar.
        let pulse = SKAction.sequence([
            SKAction.fadeAlpha(to: 0.55, duration: 0.45),
            SKAction.fadeAlpha(to: 1.0, duration: 0.45)
        ])
        virtualFloorNode.run(SKAction.repeatForever(pulse), withKey: "virtualPulse")
    }

    private func hideVirtualFloor(animated: Bool = true) {
        virtualFloorActive = false
        onVirtualFloor = false
        virtualFloorNode.removeAction(forKey: "virtualPulse")
        if animated, !virtualFloorNode.isHidden {
            virtualFloorNode.run(SKAction.sequence([
                SKAction.fadeOut(withDuration: 0.15),
                SKAction.run { [weak self] in
                    self?.virtualFloorNode.isHidden = true
                    self?.virtualFloorNode.alpha = 0
                }
            ]))
        } else {
            virtualFloorNode.removeAllActions()
            virtualFloorNode.isHidden = true
            virtualFloorNode.alpha = 0
        }
    }

    private func leaveBar() {
        dropStartedLow = isInBonusZone
        onBar = nil
    }

    @discardableResult
    private func tryLand(dt: CGFloat, prevBottom: CGFloat) -> UUID? {
        // After a bouncy bar's throw the ball can come down on a bar that rises faster than it does.
        if ballVY < 0, jellyFlight.map({ ballVY + $0.rise < 0 }) ?? true { return nil }
        for i in bars.indices {
            let bar = bars[i]
            let withinX = ballX > bar.x - 2 && ballX < bar.x + bar.w + 2
            let top = bar.y
            // Measured from where the bar was a frame ago: a fast one could pass the ball between two frames.
            // Not past the ends, where it would catch a ball that has just rolled off.
            let over = ballX > bar.x - 1 && ballX < bar.x + bar.w + 1
            let reach = over ? riseSpeed * dt + 4 : 4
            // A bar still behind the saw can't save the ball.
            if withinX,
               bar.solid, !bar.passed,
               bar.kind != .saw,
               top < sawTop,
               prevBottom <= top + reach,
               ballY + Constants.ballRadius >= top,
               ballY + Constants.ballRadius <= top + 24 {
                ballY = top - Constants.ballRadius
                if bar.hurdle == .bouncy { wobbleJelly(of: bar) }
                if bar.hurdle == .bouncy, runSkills.handling.bounces(steering: moveInput != .none) {
                    // Thrown back up instead of riding it.
                    if match == nil {
                        throwOff(bar)
                    } else {
                        ballVY = -CGFloat(runSkills.handling.bounceSpeed)
                    }
                    if bar.kind != .plain { lastHurdleTouch = (bar.kind, elapsed) }
                    dropStartedLow = isInBonusZone
                    Haptics.land()
                    spawnLandingEffect(at: CGPoint(x: ballX, y: size.height - top))
                    return bars[i].id
                }
                ballVY = 0
                if bar.hurdle == .crumbling, bars[i].crumbleLeft == nil {
                    bars[i].crumbleLeft = crumbleTime
                }
                onBar = bars[i]
                Haptics.land()
                spawnLandingEffect(at: CGPoint(x: ballX, y: size.height - top))
                return bars[i].id
            }
        }
        return nil
    }

    /// Banks pending skip points and awards land score after a safe touchdown.
    private func commitSafeLanding(at index: Int) {
        if bars[index].kind != .plain {
            runLandings[bars[index].kind, default: 0] += 1
        }
        if mapLevel != nil {
            if skipStreak > 1 {
                levelFeats.combos.append(skipStreak)
                if dropStartedLow { levelFeats.lowCombos.append(skipStreak) }
            }
            if let hurdle = bars[index].hurdle, levelLandedBars.insert(bars[index].id).inserted {
                levelFeats.landings[hurdle, default: 0] += 1
            }
        }
        if bars[index].isFinish {
            completeLevel()
            return
        }
        let skipPoints = pendingSkipScore
        bankPendingSkipScore()
        if lesson != nil {
            noteLessonLanding(skipped: skipStreak, points: skipPoints, at: CGPoint(x: ballX, y: bars[index].y))
        }
        if skipStreak > 1 {
            // Bars skipped in the drop, green when it paid double.
            spawnComboPopup(
                "\(skipStreak)x Combo",
                fontSize: CGFloat(22 + min(skipStreak, 6)),
                fill: dropStartedLow ? playfield.green : playfield.ink,
                // A little above the ball.
                at: CGPoint(x: ballX, y: bars[index].y - Constants.ringHover)
            )
        }
        skipStreak = 0
        if !bars[index].scored {
            markBarCleared(at: index)
            addLandScore()
        }
    }

    private func bankPendingSkipScore() {
        guard pendingSkipScore > 0 else { return }
        // Pending already includes any 2× applied when the skip was earned.
        runStats.noteBankedDrop(points: pendingSkipScore, barsSkipped: skipStreak)
        score += pendingSkipScore
        pendingSkipScore = 0
    }

    private func discardPendingSkipScore() {
        pendingSkipScore = 0
        skipStreak = 0
    }

    private func scoreSkippedBars(prevBottom: CGFloat, currBottom: CGFloat, landedID: UUID?) {
        guard ballVY >= 0 else { return }
        for i in bars.indices {
            guard !bars[i].scored else { continue }
            if let landedID, bars[i].id == landedID { continue }
            let top = bars[i].y
            // Fell through the bar's top without landing on it.
            if prevBottom <= top + 4 && currBottom > top {
                markBarCleared(at: i)
                noteSkippedRings(at: i)
                addSkipScore()
            }
        }
    }

    private func scoreBarsPassedAbove() {
        let ballTop = ballY - Constants.ballRadius
        for i in bars.indices {
            guard !bars[i].scored else { continue }
            // Fully above the ball → never landed, counts as skipped.
            if bars[i].y + bars[i].h < ballTop {
                markBarCleared(at: i)
                noteSkippedRings(at: i)
                addSkipScore()
            }
        }
    }

    /// Map levels: the rings left on a skipped bar count at 50% toward the stars.
    private func noteSkippedRings(at index: Int) {
        guard mapLevel != nil, !levelSkippedBars.contains(bars[index].id) else { return }
        levelSkippedBars.insert(bars[index].id)
        levelRingsSkipped += bars[index].rings.count
    }

    private func markBarCleared(at index: Int) {
        guard !bars[index].scored else { return }
        let previousLevel = level
        bars[index].scored = true
        barsCleared += 1
        if let course = bars[index].courseIndex, course >= 0 {
            levelBarsPassed = max(levelBarsPassed, course + 1)
        }
        // The speed level no longer shows; it still brings the guaranteed magnets.
        if mapLevel == nil, level > previousLevel {
            Haptics.start()
            // Guaranteed magnet on every second level-up (levels 3, 5, 7…).
            if (level - 1) % Constants.levelUpsPerMagnet == 0 {
                spawnLevelUpMagnet()
            }
        }
    }

    /// Places a magnet on the very bottom bar, or the one above it if that is a saw bar.
    private func spawnLevelUpMagnet() {
        // Bottom of screen = highest prototype y.
        guard let i = bars.indices.filter({ bars[$0].kind != .saw }).max(by: { bars[$0].y < bars[$1].y }) else { return }

        // Clear any other pending magnet pickups so only the bottom one matters.
        for j in bars.indices where j != i && bars[j].hasMagnet {
            bars[j].hasMagnet = false
            bars[j].magnetNode?.removeFromParent()
            bars[j].magnetNode = nil
        }

        bars[i].hasMagnet = true
        bars[i].magnetLocalX = giftSlotX(
            barWidth: bars[i].w,
            rings: bars[i].rings,
            avoidX: bars[i].hasGem ? [bars[i].gemLocalX] : bars[i].saving != nil ? [bars[i].savingLocalX] : []
        )
        let magnetX = bars[i].magnetLocalX
        dropRings(&bars[i].rings, coveredAt: magnetX)
        bars[i].sweepable = bars[i].rings.count >= Constants.sweepMinRings
        bars[i].magnetNode?.removeFromParent()
        bars[i].magnetNode = makeMagnetNode()
        positionBar(&bars[i])
    }

    private func addLandScore() {
        // Land still awards points, but no floating popup.
        let awarded = isInBonusZone ? Constants.landPoints * 2 : Constants.landPoints
        score += points(awarded)
    }

    /// Skips in one drop: 200, +300, +400, then +500 each, doubled for a drop from the lower
    /// half. Held pending until a safe land.
    private func addSkipScore() {
        // Waiting on the catch line is safe, so a dodged bar is worth normal points only:
        // no combo, no 2×, no streak.
        if onVirtualFloor {
            score += Constants.landPoints
            return
        }
        let base = Constants.skipPoints[min(skipStreak, Constants.skipPoints.count - 1)]
        skipStreak += 1
        pendingSkipScore += points(base * (dropStartedLow ? Constants.lowerSkipMul : 1))
    }

    private func spawnComboPopup(_ text: String, fontSize: CGFloat, fill: UIColor, at protoPoint: CGPoint) {
        // Same face as the resume countdown timer.
        let font = UIFont.gameDisplay(fontSize)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: fill,
            .strokeColor: playfield.popupStroke,
            .strokeWidth: -6 // negative = fill + thick outline
        ]

        let label = SKLabelNode()
        label.attributedText = NSAttributedString(string: text, attributes: attrs)
        label.horizontalAlignmentMode = .center
        label.verticalAlignmentMode = .center
        // Stay on screen at the top of the pop, and clear of the Burst and 2× buttons on the left.
        let halfWidth = label.frame.width * 0.64
        let minX = halfWidth + 64
        let x = min(max(protoPoint.x, minX), max(minX, size.width - halfWidth - 8))
        label.position = CGPoint(x: x, y: size.height - protoPoint.y + 22)
        label.zPosition = 80
        label.alpha = 0
        label.setScale(0.45)
        worldNode.addChild(label)

        // Plain fill on top hides outline drawn where glyph parts overlap.
        let face = SKLabelNode()
        face.attributedText = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: fill])
        face.horizontalAlignmentMode = .center
        face.verticalAlignmentMode = .center
        face.zPosition = 1
        label.addChild(face)

        let popIn = SKAction.group([
            SKAction.fadeAlpha(to: 1, duration: 0.08),
            SKAction.scale(to: 1.28, duration: 0.1)
        ])
        let settle = SKAction.scale(to: 1.0, duration: 0.1)
        let rise = SKAction.moveBy(x: 0, y: 58, duration: 0.75)
        rise.timingMode = .easeOut
        let fade = SKAction.fadeOut(withDuration: 0.35)
        label.run(SKAction.sequence([
            popIn,
            settle,
            SKAction.group([rise, SKAction.sequence([SKAction.wait(forDuration: 0.3), fade])]),
            SKAction.removeFromParent()
        ]))
    }

    private func ensureBars() {
        // A lesson sets out its own bars until they rise.
        if let lesson, !lesson.flows { return }
        while nextBarY < size.height + 200 {
            if lesson?.progress.step == .combo {
                addComboBar(y: nextBarY)
                nextBarY += Constants.barGap
                continue
            }
            if let mapLevel {
                guard !finishSpawned else { break }
                if courseBarIndex >= mapLevel.goalBars {
                    addFinishBar(y: nextBarY)
                    nextBarY += Constants.barGap
                    break
                }
                _ = makeBar(y: nextBarY)
                nextBarY += Constants.barGap + lerp(-6, 10, lastGapRoll)
                continue
            }
            // Matches: by the bar's place in the course, so both phones get the same bar.
            let difficulty = match != nil
                ? Course.matchDifficulty(barIndex: courseBarIndex)
                : min(1, elapsed / 60)
            // A lesson's are wider after a fall.
            let extra = CGFloat(min(lesson?.progress.falls ?? 0, 2)) * 25
            _ = makeBar(
                y: nextBarY,
                minW: 110 - CGFloat(difficulty) * 25 + extra,
                maxW: 200 - CGFloat(difficulty) * 40 + extra
            )
            nextBarY += Constants.barGap + lerp(-6, 10, lastGapRoll)
        }

        bars = bars.filter { bar in
            if bar.y < -80 {
                removeNodes(of: bar)
                return false
            }
            return true
        }

        var lowest: CGFloat = -.infinity
        for bar in bars where bar.y > lowest {
            lowest = bar.y
        }
        if lowest > -.infinity {
            nextBarY = max(nextBarY, lowest + Constants.barGap)
        }
    }

    private func kill(atBottom: Bool, forfeit: Bool = false) {
        guard gameState == .play else { return }
        if lesson != nil {
            fallInLesson(atBottom: atBottom)
            return
        }
        // Auto Burst (Shop): a full Burst fires instead, paid by a pass or one save. Both deaths are saved.
        // Not in a match: it would work like a paid resume.
        if !isPlayground, match == nil, mapLevel == nil, blastCharge >= blastCapacity, let source = ShopStore.shared.useAutoBurst() {
            activateBlast(autoNote: autoBurstNote(source))
            return
        }
        // Practice: its own Auto Burst, free and unlimited.
        if playground?.autoBurst == true, blastCharge >= blastCapacity {
            activateBlast(autoNote: "Practice")
            return
        }
        if lives > 1 {
            loseLife()
            return
        }
        if hasLives {
            lives = 0
            livesLost += 1
        }
        diedAtBottom = atBottom
        deathBar = lastHurdleTouch.flatMap { elapsed - $0.at < 2.5 ? $0.bar : nil }
        gameState = .dead
        deadTimer = 0
        shake = 12
        flash = 0.45
        onBar = nil
        moveInput = .none
        // Skips that never landed safely do not count toward game over score.
        discardPendingSkipScore()
        runStats.noteDeath(bankedScore: score)
        flushPlay()
        if isPlayground {
            playgroundDeaths += 1
        } else if match == nil {
            noteDeathForHelp(atBottom: atBottom)
        }
        magnetRemaining = 0
        slowdownRemaining = 0
        doubleSpeedMode = .off
        hideVirtualFloor(animated: false)
        let hit = CGPoint(x: ballX, y: size.height - ballY)
        spawnBurst(at: hit, count: 24)
        if !UIAccessibility.isReduceMotionEnabled {
            spawnShockwave(at: hit, color: SKColor(red: 0.86, green: 0.18, blue: 0.2, alpha: 1), width: 10, delay: 0)
        }
        Haptics.death()

        guard !isPlayground else {
            // Playground: nothing to bank or record; the panel offers a free Continue.
            publishSession()
            return
        }

        if match != nil {
            clearAttacks()
            if match?.mode.isTeam == true, !forfeit {
                goDownInMatch(atBottom: atBottom)
            } else {
                finishMatchRun(atBottom: atBottom, forfeit: forfeit)
            }
            return
        }

        // Bank rings now so they can fund a continue; score waits until they leave game over.
        runNeedsFinalize = true
        saveRunResult()
        let unbanked = ringsEarned - ringsBanked
        let ringsToBank = max(0, unbanked)
        if ringsToBank > 0 {
            ringsBanked = ringsEarned
        }
        let preview = (level: level, seconds: Int(floor(elapsed)), noResume: levelAtFirstResume ?? level, bar: deathBar)
        let isPractice = isPlayground
        Task { @MainActor in
            if ringsToBank > 0 {
                LocalLeaderboard.shared.recordRings(ringsToBank)
            }
            self.session?.ladderReward = isPractice ? nil : ProgressStore.shared.previewArcadeRun(
                level: preview.level, seconds: preview.seconds, levelBeforeResume: preview.noResume, deathBar: preview.bar
            )
            self.publishSession()
        }
    }

    /// Quick deaths in a row bring a free resume and a tip, at most once a day.
    private func noteDeathForHelp(atBottom: Bool) {
        var tracker = QuickDeathTracker.load()
        // A quick death is about how long one life lasts. After a Resume it's the whole run's time, as before.
        let lifeTime = livesLost == Lives.start ? elapsed / Double(Lives.start) : elapsed
        let offer = tracker.noteDeath(elapsed: lifeTime, today: QuickDeathTracker.dayString())
        tracker.save()
        freeResumeOffered = offer
        helpTip = offer ? NewPlayerHelp.tip(diedAtBottom: atBottom) : nil
    }

    private static let savedRunKey = "run.unfinished.v1"

    /// Keeps the current result on disk until it is recorded, in case the app is closed first.
    private func saveRunResult() {
        guard score > 0, mapLevel == nil else { return }
        var saved = runResult.savedFields
        saved["level"] = level
        saved.merge(ladderFields) { $1 }
        UserDefaults.player.set(saved, forKey: Self.savedRunKey)
    }

    /// The run so far, for Game Center; Games Played is added when it is recorded.
    private var runResult: RunResult {
        RunResult(seconds: Int(floor(elapsed)), score: score, rings: ringsCollected, stats: runStats)
    }

    /// What the career and season need from the run, in the saved-run dictionary's form.
    private var ladderFields: [String: Int] {
        var fields = ["levelNoResume": levelAtFirstResume ?? level]
        for (bar, count) in runLandings { fields["land." + bar.rawValue] = count }
        if let deathBar, let index = BarKind.allCases.firstIndex(of: deathBar) { fields["deathBar"] = index }
        return fields
    }

    /// Records a finished run once: the local board, Games Played, the career and season, then
    /// Game Center boards and achievements.
    private static func recordRun(_ result: RunResult, level: Int, ladder: [String: Int]) {
        Task { @MainActor in
            var landings: [BarKind: Int] = [:]
            for bar in BarKind.hurdles {
                if let count = ladder["land." + bar.rawValue] { landings[bar] = count }
            }
            ProgressStore.shared.recordArcadeRun(
                level: level, seconds: result.seconds, levelBeforeResume: ladder["levelNoResume"] ?? level,
                landings: landings, deathBar: ladder["deathBar"].flatMap { BarKind.allCases.indices.contains($0) ? BarKind.allCases[$0] : nil }
            )
            LocalLeaderboard.shared.submit(score: result.score, level: level)
            var run = result
            if run.countsAsGame {
                run.gamesPlayed = LocalLeaderboard.shared.recordGamePlayed()
            }
            GameCenterManager.shared.submitRun(run)
        }
    }

    /// Records a run left behind when the app was closed on Pause or Game Over.
    private func recoverSavedRun() {
        let defaults = UserDefaults.player
        guard let saved = defaults.dictionary(forKey: Self.savedRunKey) as? [String: Int],
              saved["score"] != nil else { return }
        defaults.removeObject(forKey: Self.savedRunKey)
        Self.recordRun(RunResult(saved: saved), level: saved["level"] ?? 1, ladder: saved)
    }

    private func bankUnbankedRings() {
        // Playground never banks.
        guard !isPlayground else { return }
        let delta = ringsEarned - ringsBanked
        guard delta > 0 else { return }
        ringsBanked = ringsEarned
        Task { @MainActor in
            LocalLeaderboard.shared.recordRings(delta)
        }
    }

    private func finalizeRunIfNeeded() {
        guard runNeedsFinalize else { return }
        runNeedsFinalize = false
        bankUnbankedRings()
        UserDefaults.player.removeObject(forKey: Self.savedRunKey)

        // Matches and map levels bank rings and count for missions, but no leaderboard scores.
        guard match == nil, mapLevel == nil else { return }
        Self.recordRun(runResult, level: level, ladder: ladderFields)
    }

    private func spawnBurst(at point: CGPoint, count: Int) {
        for _ in 0..<count {
            let particle = SKShapeNode(rectOf: CGSize(width: 2, height: 2))
            particle.fillColor = playfield.ink
            particle.strokeColor = .clear
            particle.position = point
            particle.zPosition = 20
            worldNode.addChild(particle)

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let speed = CGFloat.random(in: 40...180)
            let dx = cos(angle) * speed
            let dy = sin(angle) * speed
            let life = TimeInterval.random(in: 0.2...0.5)

            // Convert velocity: prototype y down → SK y up so invert dy for motion in world space
            let move = SKAction.moveBy(x: dx * CGFloat(life), y: -dy * CGFloat(life), duration: life)
            let fade = SKAction.fadeOut(withDuration: life)
            particle.run(SKAction.sequence([
                SKAction.group([move, fade]),
                SKAction.removeFromParent()
            ]))
        }
    }

    /// Timers reach the screen in tenths, as each write redraws the whole screen. Up, so one
    /// still running never shows as over.
    static func tenthsUp(_ seconds: TimeInterval) -> TimeInterval { (seconds * 10).rounded(.up) / 10 }

    private func publishSession() {
        guard let session else { return }
        let publishedDiedAtBottom = diedAtBottom
        // In a lesson, not before the bars rise.
        let danger = gameState == .play && awayLeft <= 0 && (ballY - Constants.ballRadius) < playHeight * 0.28 && lesson?.flows != false
        let hint = gameState == .play
        let publishedState = gameState
        // Whole seconds in play, as shown: every write redraws the whole screen.
        let publishedElapsed = gameState == .play ? elapsed.rounded(.down) : elapsed
        let publishedScore = score
        let publishedLevel = level
        let publishedBars = barsCleared - skippedBars
        let publishedRings = ringsEarned
        let publishedBlast = blastCharge
        let publishedBlastCapacity = blastCapacity
        let publishedMagnet = Self.tenthsUp(magnetRemaining)
        let publishedSlowdown = Self.tenthsUp(slowdownRemaining)
        let publishedShield = Self.tenthsUp(shieldRemaining)
        let publishedLives = lives
        let publishedDoubleMode = doubleSpeedMode
        // Shown in whole seconds.
        let publishedCountdown = countdownRemaining.rounded(.up)
        let publishedPlayground = isPlayground
        let publishedLesson = lesson?.progress
        let publishedDeaths = playgroundDeaths
        let publishedGems = playgroundGems
        let publishedAutoBurst = playground?.autoBurst == true
        let publishedMatchMode = match?.mode
        let publishedMatchProgress = matchProgress
        let publishedHighTime = match?.mode == .lowGround && gameState == .play && highTime > 0 ? (highTime * 10).rounded(.down) / 10 : nil
        let publishedAttack = incomingAttack
        let publishedFreeResume = gameState == .dead && freeResumeOffered
        let publishedTip = gameState == .dead ? helpTip : nil
        let publishedCanContinue = gameState == .dead
            && (freeResumeOffered || LocalLeaderboard.shared.canAfford(resumePrice))
        let publishedResumePrice = resumePrice
        let publishedMapLevel = mapLevel?.number
        let publishedLevelGoal = mapLevel?.goalBars ?? 0
        let publishedLevelPassed = min(levelBarsPassed, mapLevel?.goalBars ?? 0)
        let publishedRingsAppeared = levelRingsAppeared
        let publishedRingsCollected = ringsCollected
        let publishedRingsSkipped = levelRingsSkipped
        let publishedUsedResume = levelUsedResume
        let publishedUsedBurst = levelUsedBurst
        let publishedFeats = levelFeats
        let publishedDeathBar = gameState == .dead ? deathBar : nil
        let publishedTaste = runSkills.taste
        Task { @MainActor in
            // Only what changed: this runs every frame, and each write redraws every menu
            // (an open "…" menu was rebuilt so often that its buttons missed taps).
            session.publish(\.mapLevel, publishedMapLevel)
            session.publish(\.deathBar, publishedDeathBar)
            session.publish(\.runTaste, publishedTaste)
            session.publish(\.levelGoal, publishedLevelGoal)
            session.publish(\.levelBarsPassed, publishedLevelPassed)
            session.publish(\.levelRingsAppeared, publishedRingsAppeared)
            session.publish(\.levelRingsCollected, publishedRingsCollected)
            session.publish(\.levelRingsSkipped, publishedRingsSkipped)
            session.publish(\.levelUsedResume, publishedUsedResume)
            session.publish(\.levelUsedBurst, publishedUsedBurst)
            session.publish(\.levelFeats, publishedFeats)
            session.diedAtBottom = publishedDiedAtBottom
            session.publish(\.state, publishedState)
            session.publish(\.elapsed, publishedElapsed)
            session.publish(\.score, publishedScore)
            session.publish(\.finalScore, publishedScore)
            session.publish(\.level, publishedLevel)
            session.publish(\.barsCleared, publishedBars)
            session.publish(\.rings, publishedRings)
            session.publish(\.blastCharge, publishedBlast)
            session.publish(\.blastCapacity, publishedBlastCapacity)
            session.publish(\.magnetRemaining, publishedMagnet)
            session.publish(\.magnetDuration, Constants.magnetDuration)
            session.publish(\.slowdownRemaining, publishedSlowdown)
            session.publish(\.slowdownDuration, Constants.slowdownDuration)
            session.publish(\.shieldRemaining, publishedShield)
            session.publish(\.lives, publishedLives)
            session.publish(\.doubleSpeedMode, publishedDoubleMode)
            session.publish(\.canContinueFromDeath, publishedCanContinue)
            session.publish(\.resumePrice, publishedResumePrice)
            session.publish(\.freeResume, publishedFreeResume)
            session.publish(\.isPlayground, publishedPlayground)
            session.publish(\.lesson, publishedLesson)
            session.publish(\.playgroundDeaths, publishedDeaths)
            session.publish(\.playgroundGems, publishedGems)
            session.publish(\.practiceAutoBurst, publishedAutoBurst)
            session.publish(\.matchMode, publishedMatchMode)
            session.publish(\.matchProgress, publishedMatchProgress)
            session.publish(\.lowGroundTime, publishedHighTime)
            session.publish(\.incomingAttack, publishedAttack)
            session.publish(\.helpTip, publishedTip)
            session.publish(\.dangerHot, danger)
            session.publish(\.showControlsHint, hint)
            session.publish(\.countdownRemaining, publishedCountdown)
        }
    }

    // MARK: - Learn by playing

    /// A lesson in progress. Its bars stand still for the first goal, then rise as in a run.
    private struct LessonRunState {
        var progress: LessonProgress
        var praiseLeft: TimeInterval = 0
        /// Bars cleared when the goal began, less those already counted.
        var barsAtStart = 0
        /// Seconds the ball has stood still on its bar, before the pale ball shows the move.
        var idle: TimeInterval = 0
        var timeLeft = TimeInterval(LessonStep.freePlaySeconds)
        /// Done by chance before their goal came up.
        var lowLandings = 0
        var hasCombo = false
        /// Skip goal: two short bars then a wide one, over and over. The bar they are dropped off,
        /// which end is open, and the place in the three.
        var comboFrom: (minX: CGFloat, maxX: CGFloat) = (0, 0)
        var comboGoesRight = true
        var comboPlace = 0

        /// New bars come from below, as in a run.
        var flows: Bool { progress.step != .drop }
    }

    /// Starts at a later goal once the controls are picked: the thumb strip may have changed the field.
    func startLesson(_ steps: [LessonStep] = LessonProgress.everything, asksControls: Bool = false, at index: Int = 0) {
        guard steps.indices.contains(index) else { return }
        startPlay(playground: PlaygroundOptions())
        lesson = LessonRunState(progress: LessonProgress(steps: steps, asksControls: asksControls, index: index))
        beginLessonStep(fresh: true)
        publishSession()
    }

    /// Continue, after a fall: the same goal with what was done so far, and slower bars.
    func continueLesson() {
        guard case .fell = lesson?.progress.phase, gameState == .play else { return }
        lesson?.progress.phase = .doing
        beginLessonStep(fresh: true)
        publishSession()
    }

    private func endLesson() {
        lesson = nil
        hideLessonGuide()
        lessonHalfNode.removeFromParent()
    }

    private var lessonRiseSpeed: CGFloat {
        guard let lesson else { return 0 }
        // A breather while it says well done; a ball in the air still needs its bar.
        if lesson.progress.phase == .praise, ridingBar != nil { return 0 }
        let factor = LessonProgress.speedFactor(falls: lesson.progress.falls)
        switch lesson.progress.step {
        case .drop:
            // Bring the ball's bar up to where the next drop starts.
            guard let riding = ridingBar, riding.y > playHeight * 0.4 + 1 else { return 0 }
            return min(420, (riding.y - playHeight * 0.4) * 5 + 30)
        case .stayLow: return 55 * factor
        case .landLow: return 50 * factor
        case .combo:
            // Room for the long drop: quicker up from the bottom, slower near the top.
            guard let riding = ridingBar else { return 30 }
            if riding.y > playHeight * 0.45 { return min(180, (riding.y - playHeight * 0.45) * 3 + 30) }
            return (riding.y < playHeight * 0.3 ? 14 : 24) * factor
        case .burst: return 20
        case .freePlay:
            // As a new player's first run.
            let seconds = TimeInterval(LessonStep.freePlaySeconds) - lesson.timeLeft
            return (70 + CGFloat(seconds) * 1.8) * NewPlayerHelp.gentleRiseFactor * factor
        }
    }

    /// Sets out the bars for the goal. `fresh` also puts the ball on a bar of its own: the first
    /// goal, and after a fall. Otherwise it goes on from the bar it is on.
    private func beginLessonStep(fresh: Bool) {
        guard let step = lesson?.progress.step else { return }
        discardPendingSkipScore()
        hideLessonGuide()
        showLessonHalf(step == .landLow)
        moveInput = fresh ? .none : moveInput
        let fresh = fresh || ridingBar == nil
        if fresh {
            clearBars()
            hideVirtualFloor(animated: false)
            let y = playHeight * (step == .drop || step == .combo ? 0.4 : 0.55)
            onBar = addBar(x: size.width / 2 - 100, y: y, w: 200, scored: true, ringCount: 0)
            ballX = size.width / 2
            ballY = y - Constants.ballRadius
            ballVX = 0
            ballVY = 0
            slideTargetX = ballX
        }
        guard let riding = ridingBar else { return }
        lesson?.idle = 0
        let counted = lesson?.progress.count ?? 0
        lesson?.barsAtStart = barsCleared - counted
        switch step {
        case .drop:
            addDropBars(under: riding)
        case .combo:
            clearBars(under: riding)
            lesson?.comboFrom = (riding.x, riding.x + riding.w)
            lesson?.comboGoesRight = riding.x + riding.w / 2 <= size.width / 2
            lesson?.comboPlace = 0
            nextBarY = riding.y + Constants.barGap
        case .stayLow:
            clearBars(under: riding)
            nextBarY = riding.y + Constants.barGap
        case .landLow, .burst, .freePlay:
            if fresh { nextBarY = riding.y + Constants.barGap }
        }
        if step == .burst { blastCharge = blastCapacity }
        ensureBars()
        syncBallNode()
    }

    private func clearBars(under riding: BarData) {
        for bar in bars where bar.y > riding.y + 1 { removeNodes(of: bar) }
        bars.removeAll { $0.y > riding.y + 1 }
    }

    /// One on each side, out to the wall, meeting in the middle: either way off lands, thumb held or not.
    private func addDropBars(under riding: BarData) {
        clearBars(under: riding)
        let kept = bars.count
        let half = size.width / 2 + 10
        _ = addBar(x: 0, y: riding.y + Constants.barGap * 1.3, w: half, ringCount: 0)
        _ = addBar(x: size.width - half, y: riding.y + Constants.barGap * 2.1, w: half, ringCount: 0)
        for bar in bars.dropFirst(kept) {
            for node in [bar.node, bar.shadow] as [SKNode] {
                node.alpha = 0
                node.run(.fadeIn(withDuration: 0.25))
            }
        }
    }

    /// Two short bars under the closed end, then a wide one that catches a ball off the open end.
    private func addComboBar(y: CGFloat) {
        guard let state = lesson else { return }
        let width = size.width
        let from = state.comboFrom
        let right = state.comboGoesRight
        if state.comboPlace < LessonStep.barsToSkip {
            let w = max(60, (right ? from.maxX : width - from.minX) - 12)
            _ = addBar(x: right ? 0 : width - w, y: y, w: w, ringCount: 0)
            lesson?.comboPlace += 1
        } else {
            let w = max(150, (right ? width - from.maxX : from.minX) + 24)
            let x = right ? width - w : 0
            // Rings say where the gap leads.
            _ = addBar(x: x, y: y, w: w, ringCount: 4)
            lesson?.comboFrom = (x, x + w)
            lesson?.comboGoesRight = !right
            lesson?.comboPlace = 0
        }
    }

    /// Fell: says why until Continue. While being told well done, it's on to the next goal instead.
    private func fallInLesson(atBottom: Bool) {
        discardPendingSkipScore()
        hideLessonGuide()
        moveInput = .none
        guard lesson?.progress.phase == .doing else {
            nextLessonStep(fresh: true)
            return
        }
        Haptics.death()
        onBar = nil
        lesson?.progress.falls += 1
        lesson?.progress.phase = .fell(atBottom: atBottom)
        publishSession()
    }

    private func noteLessonLanding(skipped: Int, points: Int, at point: CGPoint) {
        guard let progress = lesson?.progress, progress.phase == .doing else { return }
        let isLow = isInBonusZone
        let isCombo = skipped >= LessonStep.barsToSkip
        func say(_ text: String, _ fill: UIColor) {
            // Under a combo's own words.
            spawnComboPopup(text, fontSize: 22, fill: fill, at: CGPoint(x: point.x, y: point.y + (isCombo ? 10 : -Constants.ringHover)))
        }
        switch progress.step {
        case .drop:
            lesson?.progress.count += 1
            if lesson?.progress.count ?? 0 < progress.step.target, let riding = ridingBar { addDropBars(under: riding) }
        case .stayLow:
            if isLow { lesson?.lowLandings += 1 }
            if isCombo { lesson?.hasCombo = true }
        case .landLow:
            if isLow { lesson?.progress.count += 1 }
            if isCombo { lesson?.hasCombo = true }
            say(isLow ? "+200" : "+100", isLow ? playfield.green : playfield.ink)
        case .combo:
            if isCombo {
                lesson?.progress.count = 1
                say("+\(points)", playfield.green)
            } else if skipped == 1 {
                say("1 of 2", playfield.ink)
            }
        case .burst, .freePlay:
            break
        }
    }

    private func updateLesson(dt: TimeInterval) {
        guard var state = lesson else { return }
        let step = state.progress.step
        if state.progress.phase == .praise {
            state.praiseLeft -= dt
            lesson = state
            if state.praiseLeft <= 0, onBar != nil { nextLessonStep(fresh: false) }
            return
        }
        if step == .stayLow {
            state.progress.count = min(step.target, barsCleared - state.barsAtStart)
        }
        if step == .freePlay {
            state.timeLeft = max(0, state.timeLeft - dt)
            state.progress.secondsLeft = Int(state.timeLeft.rounded(.up))
            lesson = state
            if state.timeLeft <= 0 { finishLesson() }
            return
        }
        if state.progress.count >= step.target, onBar != nil {
            state.progress.count = step.target
            state.progress.phase = .praise
            state.praiseLeft = step.praiseSeconds
            lesson = state
            hideLessonGuide()
            Haptics.start()
            return
        }
        // Still on its bar, whatever the thumb does: against a wall counts too.
        state.idle = onBar != nil && abs(ballVX) < 1 ? state.idle + dt : 0
        lesson = state
        if step == .drop || step == .stayLow, let guide = lessonGuide { lesson?.progress.rollsRight = guide.exit > ballX }
        let isBarSettled = step != .drop || lessonRiseSpeed == 0
        let needsGuide = step == .drop || step == .combo || (step != .burst && state.progress.falls > 0)
        if state.idle == 0 || !isBarSettled {
            hideLessonGuide()
        } else if needsGuide, state.idle > 0.5, lessonGuideNode.parent == nil {
            showLessonGuide()
        }
    }

    private func nextLessonStep(fresh: Bool) {
        guard let progress = lesson?.progress else { return }
        if progress.index + 1 >= progress.steps.count {
            finishLesson()
            return
        }
        if progress.asksControls, progress.index == 0 {
            moveInput = .none
            lesson?.progress.phase = .controls
            publishSession()
            return
        }
        lesson?.progress.index += 1
        lesson?.progress.phase = .doing
        lesson?.progress.count = 0
        lesson?.progress.falls = 0
        let lowLandings = lesson?.lowLandings ?? 0
        let hasCombo = lesson?.hasCombo == true
        switch lesson?.progress.step {
        case .landLow:
            // At least one on purpose, now that the half is lit.
            lesson?.progress.count = min(lowLandings, LessonStep.landLow.target - 1)
        case .combo:
            lesson?.progress.count = hasCombo ? 1 : 0
        case .freePlay:
            // Starts like a run: its own score, and Burst to fill.
            score = 0
            blastCharge = 0
            blastUses = 0
        default:
            break
        }
        beginLessonStep(fresh: fresh)
        publishSession()
    }

    private func finishLesson() {
        lesson?.progress.phase = .finished
        moveInput = .none
        hideLessonGuide()
        showLessonHalf(false)
        Haptics.celebrate()
        publishSession()
    }

    /// The green half, its edge and what it pays.
    private func showLessonHalf(_ isOn: Bool) {
        lessonHalfNode.removeFromParent()
        lessonHalfNode.removeAllChildren()
        guard isOn else { return }
        let edge = size.height - playHeight * 0.5
        let field = SKSpriteNode(color: playfield.green.withAlphaComponent(0.26), size: CGSize(width: size.width, height: playHeight * 0.5))
        field.anchorPoint = CGPoint(x: 0, y: 1)
        field.position = CGPoint(x: 0, y: edge)
        let line = CGMutablePath()
        line.move(to: CGPoint(x: 0, y: edge))
        line.addLine(to: CGPoint(x: size.width, y: edge))
        let dashes = SKShapeNode(path: line.copy(dashingWithPhase: 0, lengths: [12, 9]))
        dashes.strokeColor = playfield.green
        dashes.lineWidth = 3
        let label = SKLabelNode()
        label.attributedText = NSAttributedString(string: "2x points", attributes: [.font: UIFont.gameDisplay(16), .foregroundColor: playfield.ink])
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .top
        label.position = CGPoint(x: 14, y: edge - 10)
        dashes.zPosition = 0.1
        label.zPosition = 0.2
        for node in [field, dashes, label] { lessonHalfNode.addChild(node) }
        // Behind the bars.
        lessonHalfNode.zPosition = -1
        addChild(lessonHalfNode)
    }

    /// Where the ball can drop off its bar, and how far it then falls; the skip goal needs the long way.
    private var lessonGuide: (exit: CGFloat, fall: CGFloat)? {
        guard let step = lesson?.progress.step, let riding = ridingBar else { return nil }
        let under = bars.filter { $0.y > riding.y + 1 && $0.y < sawTop - Constants.ballRadius }.sorted { $0.y < $1.y }
        for exit in [riding.x + riding.w + 14, riding.x - 14] where exit >= ballMinX && exit <= ballMaxX {
            guard let i = under.firstIndex(where: { exit > $0.x && exit < $0.x + $0.w }) else { continue }
            if step == .combo, i < LessonStep.barsToSkip { continue }
            return (exit, under[i].y - riding.y)
        }
        return nil
    }

    /// A pale ball that makes the move, over and over, until the player does.
    private func showLessonGuide() {
        guard let guide = lessonGuide else { return }
        let node = lessonGuideNode
        node.removeAllActions()
        lessonGuideHolder.removeFromParent()
        lessonGuideHolder.position = .zero
        worldNode.addChild(lessonGuideHolder)
        lessonGuideHolder.addChild(node)
        let start = CGPoint(x: ballX, y: size.height - ballY)
        let landingY = start.y - guide.fall
        guard !UIAccessibility.isReduceMotionEnabled else {
            // Where the ball should end up.
            node.position = CGPoint(x: guide.exit, y: landingY)
            node.alpha = 0.45
            return
        }
        node.position = start
        node.alpha = 0
        let fall = SKAction.moveTo(y: landingY, duration: TimeInterval(sqrt(max(0, guide.fall) / 520)))
        fall.timingMode = .easeIn
        node.run(.repeatForever(.sequence([
            .move(to: start, duration: 0),
            .fadeAlpha(to: 0.5, duration: 0.2),
            .moveTo(x: guide.exit, duration: TimeInterval(abs(guide.exit - start.x) / 170)),
            fall,
            .wait(forDuration: 0.25),
            .fadeOut(withDuration: 0.25),
            .wait(forDuration: 0.35)
        ])))
    }

    private func hideLessonGuide() {
        lessonGuideNode.removeAllActions()
        lessonGuideNode.removeFromParent()
        lessonGuideHolder.removeFromParent()
    }

    // MARK: - Input (driven from SwiftUI hold zones — more reliable than SK edge touches)

    func setMove(left: Bool, right: Bool) {
        if left != right {
            moveInput = left ? .left : .right
        } else {
            moveInput = .none
        }
    }

    /// Slide: a thumb took over steering. The target starts at the ball, so it doesn't jump.
    func beginSlide() {
        slideTargetX = ballX
        slideReverse = 0
        moveInput = .slide
    }

    /// Slide: the steering thumb moved `dx` points sideways.
    func slide(by dx: CGFloat) {
        // Burst stops the ball; the thumb takes over again from where the ball is.
        if moveInput != .slide {
            beginSlide()
        }
        // Turning back: start again from the ball, so it changes direction at once instead of
        // first chasing the target left ahead of it. A few points of turn ignore touch jitter.
        let lead = slideTargetX - ballX
        if lead * dx < 0 {
            slideReverse += abs(dx)
            if slideReverse >= Constants.slideReverseDistance {
                slideTargetX = ballX
                slideReverse = 0
            }
        } else {
            slideReverse = 0
        }
        // Clamping the running total resets the start point at a wall, so sliding back responds at once.
        slideTargetX = min(max(slideTargetX + dx * Constants.slideGain, ballMinX), ballMaxX)
    }

    // Menus are handled in SwiftUI — SpriteKit ignores taps outside play.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}
}

extension Hurdle {
    /// Its bars' color, in a run and in How to Play.
    var color: SKColor {
        switch self {
        case .side: return SKColor(red: 0.55, green: 0.62, blue: 0.82, alpha: 1)
        case .icy: return SKColor(red: 0.5, green: 0.82, blue: 1.0, alpha: 1)
        case .bouncy: return SKColor(red: 1.0, green: 0.42, blue: 0.74, alpha: 1)
        case .moving: return SKColor(red: 1.0, green: 0.6, blue: 0.2, alpha: 1)
        case .crumbling: return SKColor(red: 0.7, green: 0.5, blue: 0.32, alpha: 1)
        case .sticky: return SKColor(red: 0.5, green: 0.56, blue: 0.16, alpha: 1)
        case .blinking: return SKColor(red: 0.72, green: 0.52, blue: 1.0, alpha: 1)
        case .conveyor: return SKColor(red: 0.2, green: 0.8, blue: 0.7, alpha: 1)
        }
    }
}

#if DEBUG
/// Test hooks: the same pickup and death paths play uses, without steering the ball.
extension GameScene {
    func debugPickUpRing() { awardRingPickup(playHaptic: false) }
    func debugPickUpGem() { noteGemPickup() }
    /// The fall that ends the run, however many lives are left.
    func debugDie(atBottom: Bool = false) {
        lives = min(lives, 1)
        shieldRemaining = 0
        kill(atBottom: atBottom)
    }
    var debugLives: Int { lives }
    func debugSetLevel(_ level: Int) { barsCleared = (level - 1) * Constants.barsPerLevel }
    var debugRiseSpeed: CGFloat { riseSpeed }
    func debugSetSpeed(_ speed: CGFloat) { headStartSpeed = speed - 70 }
    /// A bouncy bar in the middle with a plain one above, and the ball about to land on it.
    func debugPutJelly(_ jelly: JellyThrow, aboveX: CGFloat, y: CGFloat) -> (jelly: UUID, above: UUID) {
        clearBars()
        jellyFlight = nil
        let above = addBar(x: aboveX, y: y - Constants.barGap, w: 130, scored: true, ringCount: 0, courseIndex: 0)
        var rolls = BarRolls.none
        rolls.side = jelly == .up ? 0.1 : jelly == .aside ? 0.5 : 0.9
        let bar = addBar(
            x: size.width / 2 - 65, y: y, w: 130, scored: true, ringCount: 0, rolls: rolls, courseIndex: 1, hurdle: .bouncy, kind: .bouncy
        )
        nextBarY = size.height + 400
        onBar = nil
        ballX = size.width / 2
        ballVX = 0
        ballY = y - Constants.ballRadius - 12
        ballVY = 200
        return (bar.id, above.id)
    }
    var debugJellies: [(index: Int, jelly: JellyThrow, side: CGFloat)] {
        bars.filter { $0.hurdle == .bouncy }.map { ($0.courseIndex ?? -1, $0.jelly, $0.jellySide) }
    }
    var debugOnBar: UUID? { onBar?.id }
    func debugSetLives(_ count: Int) { lives = count }
    var debugLivesLost: Int { livesLost }
    var debugIsAway: Bool { awayLeft > 0 }
    /// Where the ball is drawn (y down), which is above its real place while it drops in.
    var debugDrawnBallY: CGFloat { size.height - ballNode.position.y }
    var debugGhosts: [(id: UUID, isSpent: Bool)] { bars.filter(\.isGhost).map { ($0.id, $0.ghostIsSpent) } }
    var debugBallHeat: CGFloat { heatNode.isHidden ? 0 : ballHeat }
    var debugIsBoosted: Bool { !fireNode.isHidden }
    var debugBallEffects: (ice: Bool, sticky: Bool) { (!iceNode.isHidden, !stickyNode.isHidden) }
    var debugShield: TimeInterval { shieldRemaining }
    func debugGiveShield(_ seconds: TimeInterval) { shieldRemaining = seconds }
    /// A Life or a Shield where the ball rests on a lone bar.
    func debugGive(_ pickup: Lives.Pickup) {
        debugPut(.plain)
        bars[0].saving = pickup
        bars[0].savingNode = makeSavingNode(pickup)
        bars[0].savingLocalX = bars[0].w / 2
    }
    var debugSavings: [(index: Int, pickup: Lives.Pickup)] {
        bars.compactMap { bar in
            guard let index = bar.courseIndex, let pickup = bar.saving else { return nil }
            return (index, pickup)
        }
    }
    var debugRunRings: Int { ringsEarned }
    var debugPlaygroundGems: Int { playgroundGems }
    var debugGemsOnBars: Int { bars.filter(\.hasGem).count }
    var debugState: GameState { gameState }
    var debugIsResting: Bool { isResting }
    var debugDoubleSpeedMode: DoubleSpeedMode { doubleSpeedMode }
    /// The next resume costs nothing, so a test never spends the bank.
    func debugOfferFreeResume() { freeResumeOffered = true }
    /// Scrolls the course up, as play does, until the finish bar is at `share` of the play height.
    func debugScrollFinish(to share: CGFloat) {
        func scroll(_ dy: CGFloat) {
            for i in bars.indices { bars[i].y -= dy }
            nextBarY -= dy
            ensureBars()
        }
        while !finishSpawned { scroll(Constants.barGap) }
        if let finish = debugFinishY { scroll(finish - playHeight * share) }
    }
    /// Places count down from the top of the screen, so a larger y is lower.
    var debugFinishY: CGFloat? { bars.first(where: \.isFinish)?.y }
    var debugBallY: CGFloat { ballY }
    var debugBallX: CGFloat { ballX }
    var debugIsOnBar: Bool { onBar != nil }
    var debugLesson: LessonProgress? { lesson?.progress }
    /// How far the pale ball falls, below the ball's bar.
    var debugLessonGuide: (exit: CGFloat, fall: CGFloat)? { lessonGuide }
    var debugScore: Int { score }
    func debugBurst() { blastCharge = blastCapacity; activateBlast() }
    static var debugBallRadius: CGFloat { Constants.ballRadius }
    static var debugMoveSpeed: CGFloat { Constants.moveSpeed }
    var debugPlayHeight: CGFloat { playHeight }
    var debugCourseScroll: CGFloat { courseScroll }
    /// Bars by place in the course, in screen coordinates (y down, the top edge).
    var debugBars: [(index: Int?, frame: CGRect)] {
        bars.map { ($0.courseIndex, CGRect(x: $0.x, y: $0.y, width: $0.w, height: $0.h)) }
    }
    /// Another player's ball where it's drawn (y down); nil while hidden.
    func debugGhost(_ id: String) -> CGPoint? {
        guard let node = ghosts[id]?.node, !node.isHidden else { return nil }
        return CGPoint(x: node.position.x, y: size.height - node.position.y)
    }
    var debugBarYs: [CGFloat] { bars.map(\.y).sorted() }

    // Arcade hurdles and abilities (#31).
    var debugRunSkills: RunSkills { runSkills }

    #if DEBUG
    // MARK: - A match that plays itself, for recordings

    /// `-matchDemo <bar level>`: a match of four at that bar level, with every ball steered by the game.
    private var demoBars: Int? {
        let level = UserDefaults.standard.integer(forKey: "matchDemo")
        return level > 0 ? level : nil
    }

    private func runDemo() {
        guard let level = demoBars else { return }
        if !demoStarted {
            // Once Home has settled.
            guard gameState == .title, animTime > 2.5, matchEngine.session != nil else { return }
            demoStarted = true
            matchEngine.debugStartDemo(bars: level)
            return
        }
        guard match != nil, gameState == .play else { return }
        steerDemoBall()
        moveDemoBots()
    }

    /// Stays low: walks off the bar toward the next one down when it is high on the screen or the
    /// bar is one to leave, and aims at the bar below while it falls.
    private func steerDemoBall() {
        func toward(_ x: CGFloat) {
            if abs(x - ballX) < 6 { moveInput = .none } else { moveInput = x > ballX ? .right : .left }
        }
        let below = bars.filter { !$0.isFinish && $0.y > ballY + Constants.ballRadius + 4 && $0.y < playHeight - 50 }
            .sorted { $0.y < $1.y }
        guard let riding = onBar.flatMap({ on in bars.first { $0.node === on.node } }) else {
            // Still beside the bar it left: keep going, or it steps back onto it.
            if let leaving = demoLeaving, let left = bars.first(where: { $0.node === leaving.bar }),
               ballY < left.y + left.h + Constants.ballRadius + 6 {
                moveInput = leaving.input
                return
            }
            demoLeaving = nil
            // Falling: land in the middle of the next bar down.
            guard let next = below.first else { moveInput = .none; return }
            if next.kind == .bouncy {
                // Around it: it would throw the ball back up.
                let reach = Constants.ballRadius + 10
                let left = next.x - reach, right = next.x + next.w + reach
                let goLeft = right > size.width - Constants.ballRadius || (left > Constants.ballRadius && ballX < next.x + next.w / 2)
                toward(goLeft ? left : right)
            } else {
                toward(next.x + next.w / 2)
            }
            return
        }
        let mustLeave = [.hot, .crumbling, .blinking, .conveyor, .bouncy].contains(riding.kind)
        guard ballY < playHeight * 0.55 || mustLeave, let next = below.first(where: { $0.y > riding.y + 4 }) else {
            // Low enough: rest in the middle.
            toward(riding.x + riding.w / 2)
            return
        }
        // Off the end nearer to the next bar's middle.
        let target = next.x + next.w / 2
        // Keeps walking until it is off: a ball hangs on a bar's end for a while.
        moveInput = target < riding.x + riding.w / 2 ? .left : .right
        demoLeaving = (riding.node, moveInput)
    }

    /// The three others sit on bars near this ball's, each a little off, and change bars as it does.
    private func moveDemoBots() {
        let onScreen = bars.filter { $0.courseIndex != nil && $0.y > 60 && $0.y < playHeight - 20 }.sorted { $0.y < $1.y }
        guard !onScreen.isEmpty else { return }
        let mine = onScreen.firstIndex { $0.y > ballY } ?? onScreen.count - 1
        let now = matchEngine.services.now()
        for (number, bot) in NearbyMatch.demoBots.enumerated() {
            let offset = [-1, 1, 2][number]
            let bar = onScreen[min(onScreen.count - 1, max(0, mine + offset))]
            let share = 0.5 + 0.35 * sin(CGFloat(animTime) * (0.9 + 0.3 * CGFloat(number)) + CGFloat(number) * 2)
            receiveGhost(id: bot.0, time: now, x: share, y: -Constants.ballRadius, bar: bar.courseIndex)
            matchEngine.debugBot(bot.0, score: max(0, score + [-40, 25, 60][number]), level: level)
        }
    }
    #endif
    var debugLandings: [BarKind: Int] { runLandings }
    var debugDeathBar: BarKind? { deathBar }
    var debugBlastCapacity: Int { blastCapacity }
    var debugLevel: Int { level }
    var debugBallVY: CGFloat { ballVY }
    /// Bar types by place in the course, with their widths.
    var debugBarKinds: [(index: Int, kind: BarKind, width: CGFloat)] {
        bars.compactMap { bar in bar.courseIndex.map { ($0, bar.kind, bar.w) } }
    }
    /// Every bar on the course now, from the top: what it is and where.
    var debugCourseBars: [(index: Int, kind: BarKind, hurdle: Hurdle?, frame: CGRect, rings: Int, opensRight: Bool)] {
        bars.compactMap { bar in
            bar.courseIndex.map {
                ($0, bar.kind, bar.hurdle, CGRect(x: bar.x, y: bar.y, width: bar.w, height: bar.h), bar.rings.count, bar.opensRight)
            }
        }
    }
    /// The ball in the air at a place, falling.
    func debugPlaceBall(x: CGFloat, y: CGFloat) {
        onBar = nil
        ballX = x
        ballY = y
        ballVX = 0
        ballVY = 200
    }
    /// Scrolls the course up by `bars` bar gaps, as play does, laying new bars below.
    func debugScrollCourse(bars count: Int, each: ([(index: Int, kind: BarKind, width: CGFloat)]) -> Void) {
        for _ in 0..<count {
            for i in bars.indices { bars[i].y -= Constants.barGap }
            nextBarY -= Constants.barGap
            ensureBars()
            each(debugBarKinds)
            // Bars far above the screen are done with, as in play.
            for bar in bars where bar.y < -400 { removeNodes(of: bar) }
            bars.removeAll { $0.y < -400 }
        }
    }
    /// Lays a bar of `kind` in the middle of the field, alone, with the ball resting on it or
    /// falling onto it from just above.
    @discardableResult
    func debugPut(_ kind: BarKind, falling: Bool = false) -> UUID {
        clearBars()
        var rolls = BarRolls.none
        rolls.side = 0.75
        let width: CGFloat = kind == .narrow ? 70 : 170
        let bar = addBar(
            x: size.width / 2 - width / 2, y: playHeight * 0.6, w: width, scored: true, ringCount: 0,
            rolls: rolls, courseIndex: 1, hurdle: kind.hurdle, kind: kind
        )
        // A floor of bars far below, so the course doesn't lay new ones into the test.
        nextBarY = size.height + 400
        let placed = bars.first { $0.id == bar.id } ?? bar
        ballX = placed.x + placed.w / 2
        ballVX = 0
        if falling {
            onBar = nil
            ballY = placed.y - Constants.ballRadius - 30
            ballVY = 200
        } else {
            ballY = placed.y - Constants.ballRadius
            ballVY = 0
            onBar = placed
        }
        return bar.id
    }
    func debugBar(_ id: UUID) -> (x: CGFloat, y: CGFloat, width: CGFloat)? {
        bars.first { $0.id == id }.map { ($0.x, $0.y, $0.w) }
    }
    /// Runs the game for `seconds` at 60 frames a second.
    func debugStep(_ seconds: TimeInterval) {
        var clock = lastUpdateTime == 0 ? 1000 : lastUpdateTime
        if lastUpdateTime == 0 { update(clock) }
        for _ in 0..<Int((seconds * 60).rounded()) {
            clock += 1.0 / 60
            update(clock)
        }
    }
}
#endif

extension GameScene {
    /// Safe landings on special bars in the match being played. The match's end reads it, so not only for tests.
    var matchLandings: [BarKind: Int] { match == nil ? [:] : runLandings }
}
