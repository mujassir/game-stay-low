import XCTest
import SpriteKit
@testable import Stay_Low

/// Arcade hurdles, abilities and ball weights in the game itself (#31).
@MainActor
final class ArcadeHurdlesTests: XCTestCase {
    private func scene(_ skills: RunSkills = RunSkills(plan: .arcade)) -> GameScene {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.arcadeSkills = { skills }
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
        func rideTime(_ run: RunSkills) -> TimeInterval {
            let scene = scene(run)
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
        XCTAssertEqual(rideTime(skills()), 0.6, accuracy: 0.08)
        XCTAssertEqual(rideTime(skills([.lightFeet])), 1.1, accuracy: 0.08)
        XCTAssertEqual(rideTime(RunSkills(plan: .arcade, handling: Handling(levels: [.lightFeet: 4]))), 0.8, accuracy: 0.08)
    }

    func testHotBarBurnsAndLightFeetGivesLonger() {
        func survives(_ run: RunSkills, seconds: TimeInterval) -> Bool {
            let scene = scene(run)
            scene.debugPut(.hot)
            scene.debugStep(seconds)
            if scene.debugState == .dead { XCTAssertEqual(scene.debugDeathBar, .hot) }
            return scene.debugState == .play
        }
        XCTAssertTrue(survives(skills(), seconds: 1.7))
        XCTAssertFalse(survives(skills(), seconds: 2.2))
        XCTAssertTrue(survives(skills([.lightFeet]), seconds: 3.2))
        XCTAssertFalse(survives(skills([.lightFeet]), seconds: 3.7))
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
