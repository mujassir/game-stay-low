import SpriteKit
import XCTest
@testable import Stay_Low

/// Nothing is drawn while nothing on the playfield moves.
@MainActor
final class BatteryTests: XCTestCase {
    private var view: SKView!
    private var scene: GameScene!
    private var clock: TimeInterval = 100

    override func setUp() async throws {
        view = SKView(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        scene = GameScene(size: CGSize(width: 402, height: 874))
        view.presentScene(scene)
    }

    /// Frames as the view gives them: none while it's paused.
    private func frames(_ seconds: TimeInterval) {
        for _ in 0..<Int(seconds * 60) where !view.isPaused {
            clock += 1.0 / 60
            scene.update(clock)
        }
    }

    func testRestsOnTheTitleAndWakesForARun() {
        frames(1)
        XCTAssertTrue(scene.debugIsResting)
        XCTAssertTrue(view.isPaused)
        scene.startPlay()
        XCTAssertFalse(scene.debugIsResting)
        XCTAssertFalse(view.isPaused)
        frames(1)
        XCTAssertFalse(view.isPaused, "never in play")
    }

    func testRestsWhilePausedAndWakesToResume() {
        scene.startPlay()
        frames(0.5)
        scene.pauseGame()
        XCTAssertFalse(view.isPaused)
        frames(1)
        XCTAssertTrue(view.isPaused)
        scene.resumeGame()
        XCTAssertFalse(view.isPaused)
        XCTAssertEqual(scene.debugState, .countdown)
        frames(5)
        XCTAssertNotEqual(scene.debugState, .countdown)
    }

    func testTheShieldsLightCrossesOnceAndEnds() {
        XCTAssertEqual(ShieldShine.sweep(at: 0), 0)
        XCTAssertEqual(ShieldShine.sweep(at: ShieldShine.time / 2), 0.5, accuracy: 0.001)
        XCTAssertEqual(ShieldShine.sweep(at: ShieldShine.time + 1), 1)
        XCTAssertEqual(ShieldShine.sparkle(at: 1), 0, "not before the light is nearly across")
        XCTAssertEqual(ShieldShine.sparkle(at: ShieldShine.length(.sparkle) - 0.52), 1, accuracy: 0.01)
        XCTAssertEqual(ShieldShine.sparkle(at: ShieldShine.length(.sparkle)), 0, accuracy: 0.001)
        // Half the frames to save battery, never more than 60 a second.
        XCTAssertEqual(Graphics.saver.shineInterval, 1.0 / 30)
        XCTAssertEqual(Graphics.balanced.shineInterval, 1.0 / 60)
        XCTAssertEqual(Graphics.best.shineInterval, 1.0 / 60)
    }

    func testANewSizeOrLookIsDrawnWhileResting() {
        frames(1)
        scene.size = CGSize(width: 874, height: 402)
        XCTAssertFalse(view.isPaused)
        frames(1)
        XCTAssertTrue(view.isPaused)
        // Whichever look it had, one of these is new.
        scene.applyTheme(isLight: true)
        scene.applyTheme(isLight: false)
        XCTAssertFalse(view.isPaused)
    }

    // MARK: Graphics

    func testARunIsNeverDrawnUnder60() {
        for choice in Graphics.allCases { XCTAssertGreaterThanOrEqual(choice.runFrames, 60) }
        XCTAssertEqual(Graphics.best.runFrames, 120)
        XCTAssertFalse(Graphics.saver.homeMoves)
    }

    func testLowPowerModeUsesBatterySaver() {
        for choice in Graphics.allCases {
            XCTAssertEqual(Graphics.inUse(chosen: choice, isLowPower: true), .saver)
            XCTAssertEqual(Graphics.inUse(chosen: choice, isLowPower: false), choice)
        }
    }

    func testANewChoiceReachesTheView() {
        scene.framesPerSecond = 120
        XCTAssertEqual(view.preferredFramesPerSecond, 120)
        scene.framesPerSecond = 60
        XCTAssertEqual(view.preferredFramesPerSecond, 60)
    }

    /// The same run at 60 and 120 frames a second: the course is as far after three seconds.
    func testARunGoesAsFastAt120() {
        func scroll(_ rate: Double) -> CGFloat {
            let scene = GameScene(size: CGSize(width: 402, height: 874))
            scene.arcadeSkills = { RunSkills(plan: .arcade) }
            scene.newCourseSeed = { 11 }
            scene.startPlay()
            var clock: TimeInterval = 1000
            for _ in 0...Int(3 * rate) {
                scene.update(clock)
                clock += 1 / rate
            }
            return scene.debugCourseScroll
        }
        let slow = scroll(60), fast = scroll(120)
        XCTAssertGreaterThan(slow, 100)
        XCTAssertEqual(slow, fast, accuracy: 2)
    }

    func testTimersShowInTenthsAndNeverEndEarly() {
        XCTAssertEqual(GameScene.tenthsUp(9.91), 10, accuracy: 0.0001)
        XCTAssertEqual(GameScene.tenthsUp(0.01), 0.1, accuracy: 0.0001)
        XCTAssertEqual(GameScene.tenthsUp(0), 0)
    }
}
