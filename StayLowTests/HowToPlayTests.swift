import SpriteKit
import XCTest
@testable import Stay_Low

/// How to Play: every moving picture shows what its words say, and Learn by playing can be finished.
@MainActor
final class HowToPlayTests: XCTestCase {
    /// Every number and word that pops in a clip, in order.
    private func popups(_ clip: LessonClip) -> [String] {
        var run = LessonRun(clip)
        var seen: [String] = []
        while !run.isOver {
            run.advance(1.0 / 120)
            for popup in run.popups where popup.age < 1.0 / 100 && popup.age >= 0 && seen.last != popup.text {
                seen.append(popup.text)
            }
        }
        return seen
    }

    func testScoresAreTheGamesOwn() {
        XCTAssertEqual(popups(.drop), ["+100"])
        XCTAssertEqual(popups(.lowPaysDouble), ["+100", "+200"])
        XCTAssertEqual(popups(.combo), ["2x Combo\n+500"])
        XCTAssertEqual(popups(.sweep).last, "Sweep +100")
        XCTAssertEqual(LessonRun.at(LessonClip.sweep.seconds, of: .sweep).ringsTaken, 4)
        XCTAssertEqual(popups(.double).last, "+200")
    }

    func testPowerUpsDoTheirThing() {
        // The rings fill Burst, and it breaks every bar.
        XCTAssertEqual(LessonRun.at(2.6, of: .burst).charge, LessonRun.burstCost)
        XCTAssertTrue(popups(.burst).contains("BURST! +600"), "\(popups(.burst))")
        let after = LessonRun.at(LessonClip.burst.seconds, of: .burst)
        XCTAssertEqual(after.bars.filter { !$0.isGone }.count, 1)
        XCTAssertNotNil(after.balls[0].bar)
        // The magnet takes all six rings above.
        XCTAssertEqual(LessonRun.at(LessonClip.magnet.seconds, of: .magnet).ringsTaken, 6)
        XCTAssertGreaterThan(LessonRun.at(LessonClip.slowdown.seconds, of: .slowdown).slowLeft, 0)
    }

    func testRunsEndWhereTheyShould() {
        XCTAssertEqual(popups(.tooHigh), ["Too high!"])
        XCTAssertEqual(popups(.tooLow), ["Too low!"])
        XCTAssertTrue(LessonRun.at(LessonClip.goldBar.seconds, of: .goldBar).isFinished)
        XCTAssertEqual(LessonRun.at(LessonClip.goldBar.seconds, of: .goldBar).barsCleared, 1)
        let boss = LessonRun.at(LessonClip.boss.seconds, of: .boss)
        XCTAssertFalse(boss.balls[0].isOut)
        XCTAssertEqual(boss.balls[0].bar, 1)
        XCTAssertFalse(LessonRun.at(LessonClip.resume.seconds, of: .resume).balls[0].isOut)
        XCTAssertTrue(LessonRun.at(4.8, of: .resume).balls[0].isOut)
        XCTAssertEqual(LessonRun.at(LessonClip.keepRings.seconds, of: .keepRings).ringsTaken, 4)
        for ball in LessonRun.at(LessonClip.together.seconds, of: .together).balls { XCTAssertNotNil(ball.bar) }
    }

    func testEachBarBehavesAsItSays() {
        // Icy: slides on once the thumb is off, and stays on the bar.
        let icy = LessonRun.at(LessonClip.bar(.icy).seconds, of: .bar(.icy))
        XCTAssertGreaterThan(icy.balls[0].x, 150)
        XCTAssertNotNil(icy.balls[0].bar)
        XCTAssertNil(LessonRun.at(3, of: .bar(.bouncy)).balls[0].bar)
        // Its still picture shows it breaking under the ball.
        XCTAssertNotNil(LessonRun.at(LessonClip.bar(.crumbling).still, of: .bar(.crumbling)).bars[1].crumbleLeft)
        XCTAssertFalse(LessonRun.at(LessonClip.bar(.crumbling).still, of: .bar(.crumbling)).bars[1].isGone)
        let crumbled = LessonRun.at(LessonClip.bar(.crumbling).seconds, of: .bar(.crumbling))
        XCTAssertTrue(crumbled.bars[1].isGone)
        XCTAssertEqual(crumbled.balls[0].bar, 2)
        let sticky = LessonRun.at(1.8, of: .bar(.sticky))
        XCTAssertGreaterThan(sticky.balls[0].x, sticky.balls[1].x + 40)
        XCTAssertGreaterThan(LessonRun.at(2, of: .bar(.conveyor)).balls[0].x, 200)
        XCTAssertNotNil(LessonRun.at(LessonClip.bar(.blinking).still, of: .bar(.blinking)).bars[1].touchedAt, "the still shows the ball in the ghost")
        XCTAssertEqual(LessonRun.at(3.2, of: .bar(.blinking)).balls[0].bar, 2)
        XCTAssertEqual(LessonRun.at(2.5, of: .bar(.side)).balls[0].bar, 1)
    }

    /// No picture ends with the ball fallen out of it.
    func testNoBallIsLost() {
        let small = HowToBar.all.map { LessonClip.smallBar($0.hurdle) }
        let big = HowToBar.all.map { LessonClip.bar($0.hurdle) }
        for clip in HowToLesson.allCases.flatMap(\.clips) + HowToChapter.allCases.map(\.card) + [.learnCard, .barsCard] + small + big {
            for ball in LessonRun.at(clip.seconds, of: clip).balls where !ball.isOut {
                XCTAssertLessThan(ball.y, clip.height, "\(clip)")
            }
        }
    }

    func testEveryLessonHasItsPlace() {
        XCTAssertEqual(HowToLesson.allCases.count, 22)
        XCTAssertEqual(HowToChapter.allCases.flatMap(\.lessons).count, 22)
        XCTAssertEqual(HowToBar.all.count, 9)
        XCTAssertEqual(HowToBar.all.filter { $0.isFound(atLevel: 1) }.count, 1)
        XCTAssertEqual(HowToBar.all.filter { $0.isFound(atLevel: 25) }.count, 2)
        XCTAssertEqual(HowToBar.all.filter { $0.isFound(atLevel: 100) }.count, 9)
    }

    func testProgressIsKept() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "HowToPlayTests"))
        defaults.removePersistentDomain(forName: "HowToPlayTests")
        let store = HowToPlayStore(defaults: defaults)
        XCTAssertEqual(store.next, .basics)
        store.markDone([.drop, .stayLow])
        XCTAssertEqual(store.next, .score)
        XCTAssertEqual(HowToPlayStore(defaults: defaults).count, 3)
        defaults.removePersistentDomain(forName: "HowToPlayTests")
    }

    // MARK: Learn by playing

    private static let screens = [
        CGSize(width: 320, height: 568), CGSize(width: 375, height: 667), CGSize(width: 402, height: 874), CGSize(width: 640, height: 880)
    ]

    private var clock: TimeInterval = 0

    private func step(_ scene: GameScene, _ seconds: Double = 1.0 / 60) {
        for _ in 0..<max(1, Int(seconds * 60)) {
            clock += 1.0 / 60
            scene.update(clock)
        }
    }

    private func hold(_ scene: GameScene, toward x: CGFloat) {
        let dx = x - scene.debugBallX
        scene.setMove(left: dx < -4, right: dx > 4)
    }

    /// Plays the goal as its card asks.
    private func play(_ scene: GameScene, _ step: LessonStep) {
        let riding = riding(scene)
        switch step {
        case .drop, .combo:
            // Off the end the pale ball shows, and straight down.
            if let guide = scene.debugLessonGuide, scene.debugBallY < scene.debugPlayHeight * 0.5 {
                hold(scene, toward: guide.exit)
            } else if step == .combo, scene.debugIsOnBar, scene.debugBallY < scene.debugPlayHeight * 0.4 {
                playOn(scene, riding)
            } else {
                scene.setMove(left: false, right: false)
            }
        case .burst:
            scene.setMove(left: false, right: false)
            scene.activateBlast()
        case .stayLow, .landLow, .freePlay:
            playOn(scene, riding)
        }
    }

    /// Just off it still counts as on it: steering back at once would land on it again, all the way up to the top.
    private func riding(_ scene: GameScene) -> CGRect? {
        scene.debugBars.map(\.frame).first { (-6...1).contains($0.minY - scene.debugBallY - 12.1) }
    }

    /// Down to the next bar, as in a run.
    private func playOn(_ scene: GameScene, _ riding: CGRect?) {
        let under = scene.debugBars.map(\.frame).filter { $0.minY > scene.debugBallY + 13 }.sorted { $0.minY < $1.minY }
        guard let next = under.first else { return }
        // Low already: ride up first, or the saw is next. A bar still behind it catches nothing.
        if riding != nil, scene.debugBallY > scene.debugPlayHeight * 0.6 {
            scene.setMove(left: false, right: false)
        } else if let riding, next.minX < riding.maxX, next.maxX > riding.minX {
            // Off the near end of this one, over the next.
            let goesLeft = next.minX < riding.minX - 6
            hold(scene, toward: goesLeft ? riding.minX - 20 : riding.maxX + 20)
        } else {
            hold(scene, toward: next.midX)
        }
    }

    private func finish(_ steps: [LessonStep], on size: CGSize) {
        let scene = GameScene(size: size)
        scene.newCourseSeed = { 7 }
        scene.startLesson(steps)
        var done: [LessonStep] = []
        var falls = 0
        for _ in 0..<(60 * 150) {
            guard let lesson = scene.debugLesson, lesson.phase != .finished else { break }
            if done.last != lesson.step { done.append(lesson.step) }
            switch lesson.phase {
            case .doing: play(scene, lesson.step)
            case .fell:
                falls += 1
                scene.continueLesson()
            default: scene.setMove(left: false, right: false)
            }
            step(scene)
            XCTAssertEqual(scene.debugState, .play)
        }
        XCTAssertEqual(scene.debugLesson?.phase, .finished, "\(size), stuck at \(String(describing: scene.debugLesson))")
        XCTAssertEqual(done, steps, "\(size)")
        XCTAssertLessThan(falls, 4, "\(size): playing as asked should rarely fall")
        scene.returnToTitle()
        XCTAssertNil(scene.debugLesson)
    }

    func testTheWholeLessonCanBePlayed() {
        let rings = LocalLeaderboard.shared.totalRings
        for size in Self.screens { finish(LessonProgress.everything, on: size) }
        XCTAssertEqual(LocalLeaderboard.shared.totalRings, rings, "A lesson banks nothing")
    }

    func testEachChapterCanBeTried() {
        for size in Self.screens {
            for chapter in HowToChapter.allCases where !chapter.steps.isEmpty { finish(chapter.steps, on: size) }
        }
    }

    /// Each goal alone, as from Game Over.
    func testEachGoalCanBePractised() {
        for goal in LessonStep.allCases { finish([goal], on: CGSize(width: 402, height: 874)) }
        for tip in [NewPlayerHelp.Tip.drop, .land] { XCTAssertNotEqual(tip.step.target, 0) }
    }

    private func scene(_ steps: [LessonStep], asksControls: Bool = false) -> GameScene {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.startLesson(steps, asksControls: asksControls)
        return scene
    }

    /// Runs until the phase isn't `doing`, or for `seconds`.
    private func run(_ scene: GameScene, seconds: Double = 40, _ input: () -> Void) {
        for _ in 0..<Int(seconds * 60) where scene.debugLesson?.phase == .doing {
            input()
            step(scene)
        }
    }

    /// Either side of the first bar lands, with the thumb held all the way down.
    func testEitherWayOffLands() {
        for size in Self.screens {
            for goesLeft in [true, false] {
                let scene = GameScene(size: size)
                scene.startLesson([.drop])
                for _ in 0..<120 where scene.debugLesson?.count == 0 {
                    scene.setMove(left: goesLeft, right: !goesLeft)
                    step(scene)
                }
                XCTAssertEqual(scene.debugLesson?.count, 1, "\(size): landed the first time")
                scene.returnToTitle()
            }
        }
    }

    func testNothingRisesBeforeTheFirstDrops() {
        let scene = scene(LessonProgress.everything)
        let before = scene.debugBarYs
        step(scene, 8)
        XCTAssertEqual(scene.debugBarYs, before)
        XCTAssertEqual(scene.debugLesson, LessonProgress(steps: LessonProgress.everything))
    }

    func testControlsAreAskedAfterTwoDrops() {
        let scene = scene(LessonProgress.everything, asksControls: true)
        for _ in 0..<1200 where scene.debugLesson?.phase != .controls {
            if scene.debugLesson?.phase == .doing { play(scene, .drop) } else { scene.setMove(left: false, right: false) }
            step(scene)
        }
        XCTAssertEqual(scene.debugLesson?.phase, .controls)
        XCTAssertEqual(scene.debugLesson?.done, 1)
        let ball = scene.debugBallY
        step(scene, 2)
        XCTAssertEqual(scene.debugBallY, ball, "The game waits for the answer")
    }

    /// Too high waits behind its card, then goes on with what was done, slower.
    func testAFallSaysWhyAndGoesOn() {
        let scene = scene([.stayLow])
        var seen = 0
        run(scene) {
            if scene.debugLesson?.count ?? 0 < 2 { play(scene, .stayLow) } else { scene.setMove(left: false, right: false) }
            seen = scene.debugLesson?.count ?? 0
        }
        XCTAssertEqual(scene.debugLesson?.phase, .fell(atBottom: false))
        XCTAssertEqual(scene.debugState, .play, "A fall never ends the run")
        XCTAssertGreaterThanOrEqual(seen, 2)
        let bars = scene.debugBarYs
        step(scene, 1)
        XCTAssertEqual(scene.debugBarYs, bars)
        scene.continueLesson()
        XCTAssertEqual(scene.debugLesson?.phase, .doing)
        XCTAssertEqual(scene.debugLesson?.falls, 1)
        step(scene)
        XCTAssertEqual(scene.debugLesson?.count, seen)
        XCTAssertEqual(scene.debugRiseSpeed, 55 * 0.7, accuracy: 0.01)
    }

    func testTheSawSaysTooLow() {
        let scene = scene([.stayLow])
        scene.debugPlaceBall(x: 200, y: 840)
        run(scene, seconds: 2) {}
        XCTAssertEqual(scene.debugLesson?.phase, .fell(atBottom: true))
    }

    func testOnlyBurstEndsItsGoal() {
        let scene = scene([.burst])
        step(scene, 2)
        XCTAssertEqual(scene.debugLesson?.phase, .doing)
        scene.activateBlast()
        step(scene)
        XCTAssertEqual(scene.debugLesson?.phase, .praise)
    }

    func testFreePlayLastsTwentySeconds() {
        let scene = scene([.freePlay])
        XCTAssertEqual(scene.debugLesson?.secondsLeft, 20)
        for _ in 0..<(60 * 60) where scene.debugLesson?.phase != .finished {
            if case .fell = scene.debugLesson?.phase { scene.continueLesson() }
            playOn(scene, riding(scene))
            step(scene)
        }
        XCTAssertEqual(scene.debugLesson?.phase, .finished)
        XCTAssertEqual(scene.debugLesson?.secondsLeft, 0)
    }
}
