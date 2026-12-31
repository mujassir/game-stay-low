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
        store.markDone([.roll, .drop, .rise])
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

    /// Plays the step as its words ask.
    private func play(_ scene: GameScene, _ step: LessonStep) {
        let width = scene.size.width
        let under = scene.debugBars.map(\.frame).filter { $0.minY > scene.debugBallY + 13 }.sorted { $0.minY < $1.minY }
        switch step {
        case .roll, .drop, .combo:
            scene.setMove(left: false, right: true)
        case .rings:
            // Off the inner end, then to the rings at the right.
            let riding = scene.debugBars.map(\.frame).first { abs($0.minY - scene.debugBallY - 12.1) < 1 }
            let isOnRings = riding?.minX == 0
            hold(scene, toward: isOnRings ? width : (riding?.midX ?? 0) > width / 2 ? 0 : width)
            if riding == nil { hold(scene, toward: width * 0.35) }
        case .burst:
            scene.setMove(left: false, right: false)
            scene.activateBlast()
        case .rise:
            guard let next = under.first else { return }
            // Over the next bar, off the near end of this one. Just off it still counts as on it:
            // steering back at once would land on it again, all the way up to the top.
            let riding = scene.debugBars.map(\.frame).first { (-6...1).contains($0.minY - scene.debugBallY - 12.1) }
            // Low already: ride up first, or the saw is next. A bar still behind it catches nothing.
            if riding != nil, scene.debugBallY > scene.debugPlayHeight * 0.6 {
                scene.setMove(left: false, right: false)
            } else if let riding, next.minX < riding.maxX, next.maxX > riding.minX {
                let goesLeft = next.minX < riding.minX - 6
                hold(scene, toward: goesLeft ? riding.minX - 20 : riding.maxX + 20)
            } else {
                hold(scene, toward: next.midX)
            }
        }
    }

    private func finish(_ steps: [LessonStep], on size: CGSize) {
        let scene = GameScene(size: size)
        scene.startLesson(steps)
        XCTAssertEqual(scene.debugLesson?.step, steps.first)
        var done: [LessonStep] = []
        for _ in 0..<(60 * 120) {
            guard let lesson = scene.debugLesson, lesson.phase != .finished else { break }
            if done.last != lesson.step { done.append(lesson.step) }
            if lesson.phase == .doing, let fall = scene.debugLessonGuideFall, fall > 0,
               let riding = scene.debugBars.map(\.frame.minY).first(where: { abs($0 - scene.debugBallY - 12.1) < 0.01 }) {
                XCTAssertTrue(scene.debugBarYs.contains { abs($0 - riding - fall) < 0.5 }, "The pale ball lands on no bar: \(lesson.step), riding \(riding), fall \(fall), bars \(scene.debugBarYs), ball \(scene.debugBallX)")
            }
            if lesson.phase == .doing { play(scene, lesson.step) } else { scene.setMove(left: false, right: false) }
            step(scene)
            XCTAssertEqual(scene.debugState, .play)
        }
        XCTAssertEqual(scene.debugLesson?.phase, .finished, "\(size), stuck at \(String(describing: scene.debugLesson))")
        XCTAssertEqual(done, steps, "\(size)")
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

    /// Either side of the first bar lands, with the thumb held all the way down.
    func testEitherWayOffLands() {
        for size in Self.screens {
            for goesLeft in [true, false] {
                let scene = GameScene(size: size)
                scene.startLesson([.drop])
                var frames = 0
                while scene.debugLesson?.phase == .doing, frames < 600 {
                    scene.setMove(left: goesLeft, right: !goesLeft)
                    step(scene)
                    frames += 1
                }
                XCTAssertNotEqual(scene.debugLesson?.phase, .doing)
                XCTAssertLessThan(frames, 120, "Landed the first time")
                scene.returnToTitle()
            }
        }
    }

    /// Rolling off the wrong way starts the step over, and never ends the run.
    func testAMissStartsTheStepOver() {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.startLesson([.burst])
        for _ in 0..<600 {
            scene.setMove(left: true, right: false)
            step(scene)
            XCTAssertEqual(scene.debugState, .play)
        }
        XCTAssertEqual(scene.debugLesson?.phase, .doing)
        XCTAssertEqual(scene.debugLesson?.step, .burst)
    }

    func testNothingRisesBeforeTheLastStep() {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.startLesson()
        let before = scene.debugBarYs
        step(scene, 8)
        XCTAssertEqual(scene.debugBarYs, before)
        XCTAssertEqual(scene.debugLesson, LessonProgress(steps: LessonProgress.everything))
    }
}
