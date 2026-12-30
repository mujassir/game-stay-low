import XCTest
import SpriteKit
@testable import Stay_Low

/// Arcade hurdles, abilities and ball weights in the game itself (#31).
@MainActor
final class ArcadeHurdlesTests: XCTestCase {
    /// One known course, the same as in ArcadeHurdlesTest.kt: a random one can go levels without a bar by chance.
    private func scene(_ skills: RunSkills = RunSkills(plan: .arcade)) -> GameScene {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.arcadeSkills = { skills }
        scene.newCourseSeed = { 11 }
        scene.startPlay()
        return scene
    }

    private func skills(_ abilities: Set<Ability> = [], weight: BallWeight = .standard) -> RunSkills {
        RunSkills(plan: .arcade, handling: Handling(weight: weight, abilities: abilities))
    }

    /// Every bar of the first `count` in a run's course, by its place.
    private func course(_ scene: GameScene, bars count: Int) -> [Int: (kind: BarKind, width: CGFloat)] {
        var seen: [Int: (kind: BarKind, width: CGFloat)] = [:]
        for bar in scene.debugBarKinds { seen[bar.index] = (bar.kind, bar.width) }
        scene.debugScrollCourse(bars: count) { bars in
            for bar in bars { seen[bar.index] = (bar.kind, bar.width) }
        }
        return seen
    }

    // MARK: Which bars appear

    func testHurdlesArriveByLevel() {
        let bars = course(scene(), bars: 760)
        XCTAssertGreaterThan(bars.count, 600)
        var firstLevel: [BarKind: Int] = [:]
        for (index, bar) in bars where bar.kind != .plain {
            let level = index / 20 + 1
            firstLevel[bar.kind] = min(firstLevel[bar.kind] ?? .max, level)
            XCTAssertGreaterThanOrEqual(level, bar.kind.fromLevel, "\(bar.kind) at level \(level)")
        }
        for index in 0..<60 {
            XCTAssertEqual(bars[index]?.kind, .plain, "Levels 1 to 3 are plain, bar \(index)")
        }
        // Each one does turn up, within a few levels of its start.
        for kind in BarKind.hurdles {
            let first = try? XCTUnwrap(firstLevel[kind], "\(kind) never appeared")
            if let first { XCTAssertLessThanOrEqual(first, kind.fromLevel + 4, "\(kind)") }
        }
    }

    func testAHurdleAlwaysHasAPlainBarUnderIt() {
        let bars = course(scene(), bars: 760)
        for (index, bar) in bars where bar.kind != .plain {
            XCTAssertEqual(bars[index + 1]?.kind ?? .plain, .plain, "bar \(index)")
        }
    }

    func testHurdleShareStaysFair() {
        let bars = course(scene(), bars: 760)
        let late = bars.filter { $0.key >= 600 }
        let share = Double(late.filter { $0.value.kind != .plain }.count) / Double(late.count)
        XCTAssertLessThanOrEqual(share, 0.45)
        let early = bars.filter { (60..<80).contains($0.key) }
        XCTAssertLessThanOrEqual(early.filter { $0.value.kind != .plain }.count, 5, "a new bar starts rare")
    }

    func testNarrowBarsAreNarrow() {
        let bars = course(scene(), bars: 640)
        let narrow = bars.values.filter { $0.kind == .narrow }
        XCTAssertFalse(narrow.isEmpty)
        for bar in narrow { XCTAssertLessThanOrEqual(bar.width, 80) }
    }

    func testNoHurdlesWithoutAPlan() {
        let bars = course(scene(.none), bars: 300)
        XCTAssertTrue(bars.values.allSatisfy { $0.kind == .plain })
    }

    func testMapLevelsAndMatchStyleRunsKeepTheirOwnBars() {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.arcadeSkills = { RunSkills(plan: .arcade, handling: Handling(weight: .light, abilities: [.fastBurst])) }
        scene.startLevel(LevelMap.level(1))
        XCTAssertEqual(scene.debugRunSkills, .none, "A map level is the same for every player")
        scene.returnToTitle()
        scene.startPlay(playground: PlaygroundOptions())
        XCTAssertEqual(scene.debugRunSkills, .none, "Plain practice has no hurdles")
    }

    func testPracticeOnOneBar() {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.nextPracticeSkills = RunSkills(plan: HurdlePlan(allowed: [.conveyor], startLevel: [.conveyor: 1], fixedShare: 0.6))
        scene.startPlay(playground: PlaygroundOptions())
        let bars = course(scene, bars: 60)
        let kinds = Set(bars.values.map(\.kind))
        XCTAssertEqual(kinds, [.plain, .conveyor])
        XCTAssertGreaterThan(bars.values.filter { $0.kind == .conveyor }.count, 10)
        // Only the next practice: the one after is plain again.
        scene.returnToTitle()
        scene.startPlay(playground: PlaygroundOptions())
        XCTAssertEqual(scene.debugRunSkills, .none)
    }

    func testStickyBarsAreInArcadeButNeverInAMatch() {
        XCTAssertFalse(HurdlePlan.arcade.kinds(at: 14).contains(.sticky))
        XCTAssertTrue(HurdlePlan.arcade.kinds(at: 15).contains(.sticky))
        for mode in MatchMode.allCases {
            XCTAssertFalse(HurdlePlan.match(level: MatchBars.maxLevel, mode: mode).allowed.contains(.sticky))
        }
        XCTAssertEqual(BarKind.allCases.firstIndex(of: .saw), 9, "saved runs keep a bar by its place")
        XCTAssertEqual(BarKind.hurdles, [.moving, .crumbling, .conveyor, .ice, .sticky, .bouncy, .narrow, .hot, .blinking, .saw])

        // Half speed on it.
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.startPlay(playground: PlaygroundOptions())
        func walked(on kind: BarKind) -> CGFloat {
            scene.debugPut(kind)
            let from = scene.debugBallX
            scene.setMove(left: false, right: true)
            scene.debugStep(0.1)
            scene.setMove(left: false, right: false)
            return scene.debugBallX - from
        }
        let plain = walked(on: .plain)
        XCTAssertEqual(walked(on: .sticky), plain / 2, accuracy: 0.5)
    }

    func testIceAndStickyStayAfterTheBarAndLongerAtHigherLevels() {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        func start() {
            scene.returnToTitle()
            scene.startPlay(playground: PlaygroundOptions())
        }
        /// How far the ball rolls on a plain bar in 0.1 s, `wait` seconds after `kind`.
        func rolled(after kind: BarKind, wait: Int, level: Int = 1) -> CGFloat {
            start()
            scene.debugSetLevel(level)
            scene.debugPut(kind)
            scene.debugStep(0.05)
            for _ in 0..<(wait * 2) {
                scene.debugPut(.plain)
                scene.debugStep(0.5)
            }
            scene.debugPut(.plain)
            let from = scene.debugBallX
            scene.setMove(left: false, right: true)
            scene.debugStep(0.1)
            scene.setMove(left: false, right: false)
            return scene.debugBallX - from
        }
        let normal = rolled(after: .plain, wait: 0)
        XCTAssertEqual(rolled(after: .sticky, wait: 2), normal / 2, accuracy: 0.5)
        XCTAssertEqual(rolled(after: .sticky, wait: 3), normal, accuracy: 0.5)
        XCTAssertLessThan(rolled(after: .ice, wait: 2), normal / 2)
        XCTAssertEqual(rolled(after: .ice, wait: 3), normal, accuracy: 0.5)
        // 20 levels on: 6 seconds.
        XCTAssertEqual(rolled(after: .sticky, wait: 5, level: 35), normal / 2, accuracy: 0.5)
        XCTAssertEqual(rolled(after: .sticky, wait: 6, level: 35), normal, accuracy: 0.5)

        // The ball shows it for as long as it lasts, and both when it has both.
        _ = rolled(after: .ice, wait: 2)
        XCTAssertTrue(scene.debugBallEffects == (true, false))
        scene.debugPut(.sticky)
        scene.debugStep(0.05)
        XCTAssertTrue(scene.debugBallEffects == (true, true))
        _ = rolled(after: .ice, wait: 3)
        XCTAssertTrue(scene.debugBallEffects == (false, false))

        // A new run starts clean.
        scene.debugPut(.sticky)
        scene.debugStep(0.05)
        XCTAssertEqual(rolled(after: .plain, wait: 0), normal, accuracy: 0.5)
        XCTAssertTrue(scene.debugBallEffects == (false, false))
    }

    func testTheBallIsFasterAfterAHotBarItGotOffInTime() {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        /// How far the ball rolls in 0.1 s, `wait` seconds after the bar; nil while still on it.
        func rolled(after kind: BarKind, wait: Int?, level: Int) -> CGFloat {
            scene.returnToTitle()
            scene.startPlay(playground: PlaygroundOptions())
            scene.debugSetLevel(level)
            scene.debugPut(kind)
            scene.debugStep(0.5)
            if let wait {
                for _ in 0..<(wait * 2) {
                    scene.debugPut(.plain)
                    scene.debugStep(0.5)
                }
                scene.debugPut(.plain)
            }
            let from = scene.debugBallX
            scene.setMove(left: false, right: true)
            scene.debugStep(0.1)
            scene.setMove(left: false, right: false)
            return scene.debugBallX - from
        }
        let normal = rolled(after: .plain, wait: 0, level: 25)
        XCTAssertEqual(rolled(after: .hot, wait: nil, level: 25), normal, accuracy: 0.5, "not on the bar yet")
        XCTAssertFalse(scene.debugIsBoosted)
        XCTAssertEqual(rolled(after: .hot, wait: 0, level: 25), normal * 1.4, accuracy: 0.5)
        XCTAssertTrue(scene.debugIsBoosted)
        XCTAssertEqual(rolled(after: .hot, wait: 2, level: 25), normal * 1.4, accuracy: 0.5)
        XCTAssertEqual(rolled(after: .hot, wait: 3, level: 25), normal, accuracy: 0.5)
        XCTAssertFalse(scene.debugIsBoosted)
        XCTAssertEqual(rolled(after: .hot, wait: 5, level: 45), normal * 1.4, accuracy: 0.5)
        XCTAssertEqual(rolled(after: .hot, wait: 6, level: 45), normal, accuracy: 0.5)
    }

    func testCrumblingBarsStillBreakAndBouncyBarsStillThrow() {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.nextPracticeSkills = RunSkills(plan: HurdlePlan(allowed: [.crumbling, .bouncy], startLevel: [.crumbling: 1, .bouncy: 1], fixedShare: 0.6))
        scene.startPlay(playground: PlaygroundOptions())
        let rock = scene.debugPut(.crumbling, falling: true)
        scene.debugStep(1.5)
        XCTAssertNil(scene.debugBar(rock))
        // The ball fell out of the first run: a new one.
        scene.returnToTitle()
        scene.nextPracticeSkills = RunSkills(plan: HurdlePlan(allowed: [.bouncy], startLevel: [.bouncy: 1], fixedShare: 0.6))
        scene.startPlay(playground: PlaygroundOptions())
        scene.debugPut(.bouncy, falling: true)
        var fastestUp: CGFloat = 0
        for _ in 0..<20 {
            scene.debugStep(1.0 / 60)
            fastestUp = min(fastestUp, scene.debugBallVY)
        }
        XCTAssertLessThan(fastestUp, -100, "thrown up")
    }

    func testPracticeHasTheBarsPickedOnItsPage() {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.practiceSkills = { bars in
            RunSkills(plan: HurdlePlan(allowed: bars, startLevel: Dictionary(uniqueKeysWithValues: bars.map { ($0, 1) }), fixedShare: 0.6))
        }
        scene.startPlay(playground: PlaygroundOptions(bars: [.moving, .ice]))
        let bars = course(scene, bars: 80)
        XCTAssertEqual(Set(bars.values.map(\.kind)), [.plain, .moving, .ice])
    }

    // MARK: Saw bars

    private typealias CourseBar = (index: Int, kind: BarKind, hurdle: Hurdle?, frame: CGRect, rings: Int, opensRight: Bool)

    private func layout(_ scene: GameScene, bars count: Int) -> [CourseBar] {
        var seen: [Int: CourseBar] = [:]
        for bar in scene.debugCourseBars { seen[bar.index] = bar }
        scene.debugScrollCourse(bars: count) { _ in
            for bar in scene.debugCourseBars { seen[bar.index] = bar }
        }
        return seen.values.sorted { $0.index < $1.index }
    }

    private func levelScene(_ number: Int, width: CGFloat = 402) -> GameScene {
        let scene = GameScene(size: CGSize(width: width, height: 874))
        scene.startLevel(LevelMap.level(number))
        return scene
    }

    /// Every saw bar can be passed by dropping straight off the bar above, onto the bar below.
    private func checkFair(_ bars: [CourseBar], width: CGFloat = 402, _ name: String) -> Int {
        var saws = 0
        // The last bar laid so far has nothing under it yet.
        for i in bars.indices.dropFirst().dropLast() where bars[i].kind == .saw {
            saws += 1
            let saw = bars[i]
            let at = "\(name) bar \(saw.index)"
            XCTAssertEqual(saw.rings, 0, at)
            XCTAssertGreaterThanOrEqual(saw.frame.width, 60, at)
            for near in [bars[i - 1], bars[i + 1]] {
                XCTAssertEqual(near.kind, .plain, at)
                XCTAssertNil(near.hurdle, at)
            }
            let above = bars[i - 1].frame
            let below = bars[i + 1].frame
            let drop = saw.opensRight ? above.maxX + 1 : above.minX - 1
            let clear = saw.opensRight ? drop - saw.frame.maxX : saw.frame.minX - drop
            XCTAssertGreaterThan(clear, GameScene.debugBallRadius * 2, "\(at) clears the blades")
            XCTAssertTrue(drop > GameScene.debugBallRadius && drop < width - GameScene.debugBallRadius, "\(at) has room")
            // The other way is shut: the blades go to the wall, under that end of the bar above.
            XCTAssertEqual(saw.opensRight ? saw.frame.minX : saw.frame.maxX, saw.opensRight ? 0 : width, accuracy: 0.001, at)
            let shut = saw.opensRight ? above.minX - 1 : above.maxX + 1
            XCTAssertTrue(shut > saw.frame.minX && shut < saw.frame.maxX, "\(at) shuts the other side")
            if i >= 2, bars[i - 2].kind != .saw {
                // From the bar two above, a side bar for one, the ball reaches the bar above or the open side.
                let before = bars[i - 2].frame
                let ends = [before.minX - 1, before.maxX + 1].filter { $0 > 16.1 && $0 < width - 16.1 }
                let steer: CGFloat = bars[i - 2].hurdle == .moving ? 88 : 24.1
                XCTAssertTrue(
                    ends.isEmpty || ends.contains { saw.opensRight ? $0 >= above.minX - steer : $0 <= above.maxX + steer },
                    "\(at) can be reached"
                )
                // A ball that can't get to the bar above falls past it, and the bar below is there for it.
                if bars[i - 2].hurdle != .moving, !ends.contains(where: { $0 >= above.minX - 24 && $0 <= above.maxX + 24 }) {
                    let past = ends.filter { saw.opensRight ? $0 > above.maxX : $0 < above.minX }
                    XCTAssertTrue(
                        past.isEmpty || past.contains { $0 > below.minX - 48.1 && $0 < below.maxX + 48.1 },
                        "\(at) has a bar under a ball that missed the one above"
                    )
                }
            }
            XCTAssertTrue(drop > below.minX && drop < below.maxX, "\(at) has a bar to land on")
        }
        return saws
    }

    func testSawBarsCanAlwaysBePassed() {
        let bars = layout(scene(), bars: 1200)
        XCTAssertTrue(bars.filter { $0.kind == .saw }.allSatisfy { $0.index / 20 + 1 >= 32 })
        XCTAssertGreaterThan(checkFair(bars, "Arcade"), 3)
    }

    func testOnlyBossRushHasSawBarsOnTheMap() {
        for number in [1, 25, 60, 100] {
            XCTAssertFalse(layout(levelScene(number), bars: 200).contains { $0.kind == .saw }, "level \(number)")
        }
        XCTAssertTrue((1...100).allSatisfy { LevelMap.level($0).sawShare == 0 })
        XCTAssertEqual(LevelMap.level(101).sawShare, 0.08, accuracy: 1e-9)
        XCTAssertEqual(LevelMap.level(116).sawShare, 0.15, accuracy: 1e-9)
        for number in 101...116 {
            // A small iPhone, a usual one, and iPads upright and in a wide window.
            for width: CGFloat in [320, 402, 600, 800, 1280] {
                let bars = layout(levelScene(number, width: width), bars: 300)
                XCTAssertGreaterThan(checkFair(bars, width: width, "level \(number), \(width) wide"), 0)
            }
        }
    }

    func testLandingOnASawBarEndsTheRun() {
        let scene = scene()
        scene.debugSetLives(1)
        scene.debugPut(.saw, falling: true)
        scene.debugStep(0.5)
        XCTAssertEqual(scene.debugState, .dead)
        XCTAssertEqual(scene.debugDeathBar, .saw)
    }

    func testLandingOnASawBarCostsOneLife() {
        let scene = scene()
        scene.debugPut(.saw, falling: true)
        scene.debugStep(0.5)
        XCTAssertTrue(scene.debugIsAway)
        XCTAssertEqual(scene.debugLives, 2)
    }

    func testAShieldThrowsTheBallBackUpOffASawBar() {
        let scene = scene()
        scene.debugPut(.saw, falling: true)
        scene.debugGiveShield(Lives.shieldSeconds)
        for _ in 0..<30 where scene.debugShield > 0 { scene.debugStep(1.0 / 60) }
        XCTAssertEqual(scene.debugShield, 0)
        XCTAssertLessThan(scene.debugBallVY, 0)
        XCTAssertEqual(scene.debugLives, 3)
    }

    func testABarWithALifeIsNeverASawBar() {
        let scene = scene()
        var lives = 0
        scene.debugScrollCourse(bars: 1200) { _ in
            let saws = Set(scene.debugCourseBars.filter { $0.kind == .saw }.map(\.index))
            for saving in scene.debugSavings {
                XCTAssertFalse(saws.contains(saving.index))
                if saving.pickup == .life { lives += 1 }
            }
        }
        XCTAssertGreaterThan(lives, 0)
    }

    func testFallingPastASawBarIsSafe() throws {
        let scene = scene()
        let saw = try XCTUnwrap(scene.debugBar(scene.debugPut(.saw, falling: true)))
        scene.debugPlaceBall(x: saw.x + saw.width + 3, y: saw.y - 40)
        scene.debugStep(0.2)
        XCTAssertNil(scene.debugDeathBar)
        XCTAssertGreaterThan(scene.debugBallY, saw.y)
    }

    // MARK: How each bar behaves, and what each ability changes

    func testConveyorPushesAndGripCutsIt() {
        func drift(_ run: RunSkills) -> CGFloat {
            let scene = scene(run)
            scene.debugPut(.conveyor)
            let start = scene.debugBallX
            scene.debugStep(0.5)
            XCTAssertTrue(scene.debugIsOnBar)
            return abs(scene.debugBallX - start)
        }
        let plain = drift(skills())
        XCTAssertEqual(plain, 42.5, accuracy: 3)
        XCTAssertEqual(drift(skills([.grip])), plain * 0.4, accuracy: 2, "the top level: 60% less")
        let half = RunSkills(plan: .arcade, handling: Handling(levels: [.grip: 5]))
        XCTAssertEqual(drift(half), plain * 0.7, accuracy: 2, "level 5: 30% less")
        XCTAssertGreaterThan(drift(skills(weight: .light)), plain + 5, "Light is pushed more")
        XCTAssertLessThan(drift(skills(weight: .heavy)), plain - 5, "Heavy holds")
    }

    func testCrumblingBarBreaksAndLightFeetHoldsIt() {
        func rideTime(_ run: RunSkills, level: Int = 1) -> TimeInterval {
            let scene = scene(run)
            scene.debugSetLevel(level)
            scene.debugPut(.crumbling, falling: true)
            var time = 0.0
            var landed = false
            while time < 3 {
                scene.debugStep(1.0 / 60)
                if scene.debugIsOnBar { landed = true; time += 1.0 / 60 } else if landed { break }
            }
            XCTAssertTrue(landed)
            return time
        }
        XCTAssertEqual(rideTime(skills()), 0.5, accuracy: 0.05)
        XCTAssertEqual(rideTime(skills(), level: 28), 0.25, accuracy: 0.05)
        XCTAssertEqual(rideTime(skills([.lightFeet]), level: 28), 0.5, accuracy: 0.05)
        XCTAssertEqual(rideTime(RunSkills(plan: .arcade, handling: Handling(levels: [.lightFeet: 4]))), 0.6, accuracy: 0.05)
    }

    func testTheBallFallsThroughAGhostBar() {
        let scene = scene(skills())
        let ghost = scene.debugPut(.blinking, falling: true)
        XCTAssertEqual(scene.debugGhosts.map(\.isSpent), [false])
        let top = scene.debugBar(ghost)!.y
        scene.debugStep(0.7)
        XCTAssertEqual(scene.debugGhosts.map(\.isSpent), [true])
        XCTAssertFalse(scene.debugIsOnBar)
        XCTAssertGreaterThan(scene.debugBallY, top + 20)
        XCTAssertEqual(scene.debugLandings[.blinking], 1)
        XCTAssertTrue(HurdlePlan.match(level: MatchBars.maxLevel, mode: .survive).allowed.contains(.blinking))
        XCTAssertTrue(MatchBars.summary(level: MatchBars.maxLevel, mode: .survive)?.contains("Blinking") == true, "matches keep the blinking bar")
    }

    func testAPlainBarCatchesTheBallUnderEveryGhostBar() {
        let steer = CGFloat(SawBars.steer) + 0.5
        var checked = 0
        func check(_ bars: [CourseBar], _ name: String) {
            for (ghost, under) in zip(bars, bars.dropFirst()) where ghost.hurdle == .blinking && under.index == ghost.index + 1 {
                if under.frame.width >= 400 { continue }
                XCTAssertNil(under.hurdle, name)
                XCTAssertLessThanOrEqual(under.frame.minX, ghost.frame.minX + steer, "\(name) bar \(ghost.index)")
                XCTAssertGreaterThanOrEqual(under.frame.maxX, ghost.frame.maxX - steer, "\(name) bar \(ghost.index)")
                checked += 1
            }
        }
        for width in [320, 402] as [CGFloat] {
            for level in [84, 89, 90, 97, 100, 113] { check(layout(levelScene(level, width: width), bars: 60), "level \(level) at \(width)") }
            let practice = GameScene(size: CGSize(width: width, height: 874))
            practice.nextPracticeSkills = RunSkills(plan: HurdlePlan(allowed: [.blinking], startLevel: [.blinking: 1], fixedShare: 0.5))
            practice.startPlay(playground: PlaygroundOptions())
            check(layout(practice, bars: 80), "practice at \(width)")
        }
        XCTAssertGreaterThan(checked, 60)
    }

    func testTheBallHeatsUpOnAHotBarAndCoolsOffIt() {
        let scene = scene(skills())
        scene.debugPut(.hot)
        scene.debugStep(1)
        XCTAssertEqual(scene.debugBallHeat, 0.4, accuracy: 0.03, "1 of the 2.5 seconds")
        scene.debugStep(1.25)
        XCTAssertEqual(scene.debugBallHeat, 0.9, accuracy: 0.03)
        scene.debugPut(.plain)
        scene.debugStep(0.4)
        XCTAssertEqual(scene.debugBallHeat, 0)
    }

    func testHotBarBurnsSoonerWithTheLevelAndLightFeetGivesLonger() {
        func survives(_ run: RunSkills, level: Int, seconds: TimeInterval) -> Bool {
            let scene = scene(run)
            scene.debugSetLevel(level)
            scene.debugPut(.hot)
            scene.debugStep(seconds)
            return scene.debugState == .play && !scene.debugIsAway
        }
        XCTAssertTrue(survives(skills(), level: 25, seconds: 2.4))
        XCTAssertFalse(survives(skills(), level: 25, seconds: 2.6))
        XCTAssertTrue(survives(skills(), level: 45, seconds: 1.1))
        XCTAssertFalse(survives(skills(), level: 45, seconds: 1.3))
        XCTAssertTrue(survives(skills([.lightFeet]), level: 45, seconds: 2.6))
        XCTAssertFalse(survives(skills([.lightFeet]), level: 45, seconds: 2.8))
    }

    func testNarrowBarsShrinkWithTheLevel() {
        func widths(_ level: Int) -> [CGFloat] {
            let scene = GameScene(size: CGSize(width: 402, height: 874))
            scene.nextPracticeSkills = RunSkills(plan: HurdlePlan(allowed: [.narrow], startLevel: [.narrow: 1], fixedShare: 0.5))
            var options = PlaygroundOptions()
            options.startLevel = level
            scene.startPlay(playground: options)
            var seen: [Int: CGFloat] = [:]
            scene.debugScrollCourse(bars: 60) { bars in
                // The first ten are laid before the start level counts: an easy opening.
                for bar in bars where bar.kind == .narrow && bar.index >= 10 { seen[bar.index] = bar.width }
            }
            return Array(seen.values)
        }
        for (level, range) in [(18, 56...80), (28, 47...67), (38, 38...54), (60, 38...54)] as [(Int, ClosedRange<CGFloat>)] {
            let found = widths(level)
            XCTAssertGreaterThan(found.count, 10, "level \(level)")
            // The scroll itself can pass a level or two.
            XCTAssertTrue(found.allSatisfy { $0 >= range.lowerBound - 3 && $0 <= range.upperBound + 0.01 }, "level \(level): \(found.sorted())")
        }
    }

    func testBarsGetHarderOverTwentyLevels() {
        XCTAssertEqual(BarRamp.share(level: 1, from: 8), 0)
        XCTAssertEqual(BarRamp.share(level: 18, from: 8), 0.5)
        XCTAssertEqual(BarRamp.share(level: 60, from: 8), 1)
        XCTAssertEqual(BarRamp.firstMapLevel(.crumbling), 61)
        XCTAssertEqual(BarRamp.share(mapLevel: 61, hurdle: .crumbling), 0)
        XCTAssertEqual(BarRamp.share(mapLevel: 100, hurdle: .crumbling), 1)
        XCTAssertEqual(BarRamp.share(mapLevel: 110, hurdle: .icy), 1)
        XCTAssertEqual([18, 22, 23, 27, 28, 60].map { JellyThrow.stage(level: $0) }, [1, 1, 2, 2, 3, 3])
        XCTAssertEqual([41, 50, 51, 60, 61, 100].map { JellyThrow.stage(mapLevel: $0) }, [1, 1, 2, 2, 3, 3])
    }

    /// The highest the ball gets above the jelly, how far to the side, and the bar it comes down on.
    private func thrown(_ jelly: JellyThrow, aboveX: CGFloat, speed: CGFloat, y: CGFloat = 600, _ run: RunSkills? = nil)
        -> (height: CGFloat, side: CGFloat, onAbove: Bool) {
        let scene = scene(run ?? skills())
        scene.debugSetLevel(40)
        scene.debugSetSpeed(speed)
        let ids = scene.debugPutJelly(jelly, aboveX: aboveX, y: y)
        var height: CGFloat = 0, side: CGFloat = 0
        for _ in 0..<50 {
            scene.debugStep(1.0 / 60)
            guard let bar = scene.debugBar(ids.jelly) else { break }
            height = max(height, bar.y - scene.debugBallY - GameScene.debugBallRadius)
            if abs(scene.debugBallX - 201) > abs(side) { side = scene.debugBallX - 201 }
            if let on = scene.debugOnBar { return (height, side, on == ids.above) }
        }
        return (height, side, false)
    }

    func testJellyThrowsAsHighAtEverySpeed() {
        for speed in [70, 150, 250, 330] as [CGFloat] {
            let up = thrown(.up, aboveX: 20, speed: speed)
            XCTAssertEqual(up.height, 66, accuracy: 7, "at \(speed)")
            XCTAssertEqual(up.side, 0, accuracy: 0.01)
            let aside = thrown(.aside, aboveX: 20, speed: speed)
            XCTAssertEqual(aside.height, 66, accuracy: 7, "at \(speed)")
            XCTAssertGreaterThan(aside.side, 90, "away from the bar above")
            XCTAssertLessThan(aside.side, 150, "a throw ends")
            XCTAssertFalse(aside.onAbove)
        }
        XCTAssertLessThan(thrown(.aside, aboveX: 250, speed: 150).side, -90)
    }

    func testJellyThrowsOntoTheBarAboveOnlyWhenItLiesOnTheWay() {
        for speed in [70, 150, 250, 330] as [CGFloat] {
            let right = thrown(.onto, aboveX: 265, speed: speed)
            XCTAssertTrue(right.onAbove, "at \(speed)")
            XCTAssertGreaterThan(right.side, 0)
            XCTAssertTrue(thrown(.onto, aboveX: 10, speed: speed).onAbove, "at \(speed)")
            // Right over the jelly: thrown to that side at the same angle, past it.
            let past = thrown(.onto, aboveX: 140, speed: speed)
            XCTAssertFalse(past.onAbove)
            XCTAssertEqual(abs(past.side), abs(right.side), accuracy: 60)
        }
        XCTAssertLessThan(thrown(.onto, aboveX: 265, speed: 150, skills(weight: .heavy)).height, 90, "Heavy is thrown lower")
    }

    func testEveryJellyOfAMapLevelThrowsByItsStage() {
        func throws_(_ level: Int) -> [JellyThrow] {
            let scene = levelScene(level, width: 402)
            var seen: [Int: JellyThrow] = [:]
            scene.debugScrollCourse(bars: 60) { _ in
                for jelly in scene.debugJellies {
                    seen[jelly.index] = jelly.jelly
                    XCTAssertEqual(jelly.jelly == .up, jelly.side == 0)
                }
            }
            return Array(seen.values)
        }
        XCTAssertGreaterThan(throws_(48).count, 5)
        XCTAssertTrue(throws_(48).allSatisfy { $0 == .up })
        let second = (51...59).flatMap(throws_)
        XCTAssertTrue(second.contains(.aside))
        XCTAssertFalse(second.contains(.onto))
        XCTAssertTrue((61...69).flatMap(throws_).contains(.onto))
    }

    func testJellyNearTheTopThrowsStraightAndLow() {
        let near = thrown(.onto, aboveX: 265, speed: 150, y: 170)
        XCTAssertEqual(near.side, 0, accuracy: 0.01)
        XCTAssertLessThan(near.height, 66)
    }

    func testLeavingAHotBarCoolsIt() {
        let scene = scene(skills())
        scene.debugPut(.hot)
        scene.debugStep(1.5)
        scene.setMove(left: true, right: false)
        scene.debugStep(0.6)
        XCTAssertFalse(scene.debugIsOnBar, "rolled off the side")
        XCTAssertEqual(scene.debugState, .play)
    }

    func testBouncyBarThrowsTheBallAndSoftLandingStopsIt() {
        func lands(_ run: RunSkills, steering: Bool) -> (onBar: Bool, up: CGFloat) {
            let scene = scene(run)
            scene.debugPut(.bouncy, falling: true)
            if steering { scene.setMove(left: false, right: true) }
            var up: CGFloat = 0
            for _ in 0..<30 {
                scene.debugStep(1.0 / 60)
                up = min(up, scene.debugBallVY)
                if scene.debugIsOnBar { return (true, up) }
            }
            return (false, up)
        }
        let plain = lands(skills(), steering: false)
        XCTAssertFalse(plain.onBar)
        XCTAssertLessThan(plain.up, -400)
        XCTAssertTrue(lands(skills([.softLanding]), steering: false).onBar)
        XCTAssertFalse(lands(skills([.softLanding]), steering: true).onBar, "steering still bounces")
        let heavy = lands(skills(weight: .heavy), steering: false)
        XCTAssertGreaterThan(heavy.up, plain.up, "Heavy bounces lower")
    }

    func testMovingBarSwingsSlowerUnderTheBallWithBrake() {
        func travel(_ run: RunSkills) -> CGFloat {
            let scene = scene(run)
            let id = scene.debugPut(.moving)
            var last = scene.debugBar(id)!.x
            var total: CGFloat = 0
            for _ in 0..<60 {
                scene.debugStep(1.0 / 60)
                guard let x = scene.debugBar(id)?.x else { break }
                total += abs(x - last)
                last = x
            }
            return total
        }
        let plain = travel(skills())
        XCTAssertGreaterThan(plain, 20)
        XCTAssertLessThan(travel(skills([.brake])), plain * 0.6)
    }

    func testIceSlidesAndGripStopsSooner() {
        func slide(_ run: RunSkills) -> CGFloat {
            let scene = scene(run)
            scene.debugPut(.ice)
            scene.setMove(left: false, right: true)
            scene.debugStep(0.12)
            scene.setMove(left: false, right: false)
            let start = scene.debugBallX
            scene.debugStep(0.25)
            return scene.debugBallX - start
        }
        let plain = slide(skills())
        XCTAssertGreaterThan(plain, 5, "the ball keeps sliding with no thumb down")
        // Grip answers the thumb faster, so compare how much of the speed is kept.
        XCTAssertGreaterThan(skills().handling.iceFriction, 0)
        XCTAssertGreaterThan(skills([.grip]).handling.iceFriction, skills().handling.iceFriction)
        XCTAssertGreaterThan(slide(skills(weight: .light)), 0)
    }

    func testBallWeightChangesSpeedOnPlainBars() {
        func run(_ weight: BallWeight) -> CGFloat {
            let scene = scene(skills(weight: weight))
            scene.debugPut(.plain)
            let start = scene.debugBallX
            scene.setMove(left: false, right: true)
            scene.debugStep(0.2)
            return scene.debugBallX - start
        }
        let standard = run(.standard)
        XCTAssertEqual(standard, GameScene.debugMoveSpeed * 0.2, accuracy: 6, "plain bars feel as before")
        XCTAssertEqual(run(.light), standard * 1.1, accuracy: 2)
        XCTAssertEqual(run(.heavy), standard * 0.9, accuracy: 2)
    }

    func testFastBurstNeedsFewerRings() {
        XCTAssertEqual(scene(skills()).debugBlastCapacity, 50)
        XCTAssertEqual(scene(skills([.fastBurst])).debugBlastCapacity, 35, "the top level: 30% less")
        let half = RunSkills(plan: .arcade, handling: Handling(levels: [.fastBurst: 5]))
        XCTAssertLessThan(scene(half).debugBlastCapacity, 50)
        XCTAssertGreaterThan(scene(half).debugBlastCapacity, 35)
    }

    // MARK: What a run reports

    func testLandingsCountTowardMastery() {
        let scene = scene(skills())
        scene.debugPut(.conveyor, falling: true)
        scene.debugStep(0.3)
        XCTAssertEqual(scene.debugLandings[.conveyor], 1)
    }

    func testDeathSoonAfterAHurdleIsPutDownToIt() {
        let scene = scene(skills())
        scene.debugPut(.conveyor)
        scene.debugStep(0.2)
        scene.debugDie()
        XCTAssertEqual(scene.debugDeathBar, .conveyor)

        let plain = self.scene(skills())
        plain.debugPut(.plain)
        plain.debugStep(0.2)
        plain.debugDie()
        XCTAssertNil(plain.debugDeathBar)
    }
}
