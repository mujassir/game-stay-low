import XCTest
import SpriteKit
@testable import Stay_Low

/// Lives, and the Life and Shield pickups. The same cases as LivesTest.kt on Android.
@MainActor
final class LivesTests: XCTestCase {
    /// One known course, the same as in LivesTest.kt: on a random one a falling ball can touch rings, which pay points.
    private func scene(_ options: PlaygroundOptions? = nil) -> GameScene {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.arcadeSkills = { RunSkills(plan: .arcade) }
        scene.newCourseSeed = { 11 }
        scene.startPlay(playground: options)
        return scene
    }

    /// Steps until `done`; fails after a minute of play.
    private func run(_ scene: GameScene, until done: () -> Bool, line: UInt = #line) {
        for _ in 0..<3_600 {
            if done() { return }
            scene.debugStep(1.0 / 60)
        }
        XCTFail("never happened", line: line)
    }

    // MARK: Lives

    func testARunEndsAtTheThirdFall() {
        let scene = scene()
        XCTAssertEqual(scene.debugLives, 3)
        for left in [2, 1] {
            run(scene, until: { scene.debugIsAway })
            XCTAssertEqual(scene.debugLives, left)
            XCTAssertEqual(scene.debugState, .play)
            run(scene, until: { !scene.debugIsAway })
        }
        run(scene, until: { scene.debugState == .dead })
        XCTAssertEqual(scene.debugLives, 0)
        XCTAssertEqual(scene.debugLivesLost, 3)
    }

    func testTheBallComesBackLowWithAShortShield() {
        let scene = scene()
        run(scene, until: { scene.debugIsAway })
        let score = scene.debugScore
        run(scene, until: { !scene.debugIsAway })
        XCTAssertTrue(scene.debugIsOnBar)
        XCTAssertGreaterThan(scene.debugBallY, scene.debugPlayHeight * 0.6)
        XCTAssertEqual(scene.debugShield, Lives.returnShield, accuracy: 1e-9)
        XCTAssertEqual(scene.debugScore, score)
        scene.debugStep(Lives.returnShield + 0.1)
        XCTAssertEqual(scene.debugShield, 0)
        XCTAssertEqual(scene.debugState, .play)
    }

    func testTheNextBallDropsInFromAboveTheScreen() {
        let scene = scene()
        run(scene, until: { scene.debugIsAway })
        run(scene, until: { !scene.debugIsAway })
        XCTAssertLessThan(scene.debugDrawnBallY, 0, "it starts out of sight")
        XCTAssertTrue(scene.debugIsOnBar, "the rules have it on its bar already")
        // The bar rises faster than the ball falls in its very first frame.
        scene.debugStep(0.05)
        var drawn = scene.debugDrawnBallY
        for _ in 0..<20 {
            scene.debugStep(1.0 / 60)
            XCTAssertGreaterThan(scene.debugDrawnBallY, drawn)
            XCTAssertLessThan(scene.debugDrawnBallY, scene.debugBallY)
            drawn = scene.debugDrawnBallY
        }
        scene.debugStep(Lives.dropFall + Lives.dropHop)
        XCTAssertEqual(scene.debugDrawnBallY, scene.debugBallY, accuracy: 0.01)
    }

    func testTheDropEndsOnTheBarWithOneSmallHop() {
        XCTAssertEqual(Lives.dropHeight(at: 0, from: 600), 600)
        XCTAssertEqual(Lives.dropHeight(at: Lives.dropFall, from: 600), 0, accuracy: 1e-6)
        XCTAssertEqual(Lives.dropHeight(at: Lives.dropFall + Lives.dropHop / 2, from: 600), Lives.dropHopHeight, accuracy: 1e-6)
        XCTAssertEqual(Lives.dropHeight(at: 5, from: 600), 0)
    }

    func testAResumeGivesOneLife() {
        let scene = scene()
        scene.debugDie()
        scene.debugOfferFreeResume()
        XCTAssertTrue(scene.resumeAfterDeath())
        XCTAssertEqual(scene.debugLives, 1)
    }

    func testPracticeAndMapLevelsHaveNoLives() {
        XCTAssertEqual(scene(PlaygroundOptions()).debugLives, 0)
    }

    // MARK: Shield

    func testTheTopLineBreaksAShieldAndTheBallDropsThroughItsBar() {
        let scene = scene()
        scene.debugGiveShield(60)
        run(scene, until: { scene.debugShield == 0 })
        XCTAssertFalse(scene.debugIsOnBar)
        XCTAssertEqual(scene.debugLives, 3)
        let (y, score) = (scene.debugBallY, scene.debugScore)
        scene.debugStep(0.2)
        XCTAssertGreaterThan(scene.debugBallY, y + 20)
        XCTAssertEqual(scene.debugScore, score)
        XCTAssertEqual(scene.debugLives, 3)
    }

    func testTheSawBreaksAShieldAndThrowsTheBallUp() {
        let scene = scene()
        scene.debugPut(.plain)
        scene.debugGiveShield(Lives.shieldSeconds)
        scene.setMove(left: true, right: false)
        run(scene, until: { scene.debugShield == 0 })
        XCTAssertLessThan(scene.debugBallVY, 0)
        XCTAssertEqual(scene.debugLives, 3)
        run(scene, until: { scene.debugIsAway })
        XCTAssertEqual(scene.debugLives, 2, "the second hit costs a life")
    }

    func testAHotBarBurnsTheShieldFirst() {
        let scene = scene()
        scene.debugPut(.hot)
        scene.debugGiveShield(Lives.shieldSeconds)
        run(scene, until: { scene.debugShield == 0 })
        XCTAssertEqual(scene.debugLives, 3)
        XCTAssertTrue(scene.debugIsOnBar)
        run(scene, until: { scene.debugIsAway })
        XCTAssertEqual(scene.debugLives, 2)
    }

    // MARK: Pickups

    func testALifeAddsOneUpToFiveThenPaysPoints() {
        let scene = scene()
        for expected in [4, 5] {
            scene.debugGive(.life)
            scene.debugStep(1.0 / 60)
            XCTAssertEqual(scene.debugLives, expected)
        }
        let score = scene.debugScore
        scene.debugGive(.life)
        scene.debugStep(1.0 / 60)
        XCTAssertEqual(scene.debugLives, 5)
        XCTAssertEqual(scene.debugScore, score + Lives.fullPoints)
    }

    func testAShieldLasts20SecondsAndASecondOneStartsAgain() {
        let scene = scene()
        // The first step of a run also sets the clock, with a frame of its own: the Shield would lose a frame to it.
        scene.debugStep(0)
        scene.debugGive(.shield)
        scene.debugStep(1.0 / 60)
        XCTAssertEqual(scene.debugShield, 20, accuracy: 1e-9)
        scene.debugStep(3)
        XCTAssertEqual(scene.debugShield, 17, accuracy: 0.1)
        scene.debugGive(.shield)
        scene.debugStep(1.0 / 60)
        XCTAssertEqual(scene.debugShield, 20, accuracy: 1e-9)
    }

    func testOneLifeAndOneShieldInEveryStretch() {
        for seed in UInt64(1)...40 {
            let lives = (0..<1_100).filter { Lives.hasLife(seed: seed, index: $0) }
            XCTAssertEqual(lives.count, 5)
            for (i, index) in lives.enumerated() {
                XCTAssertTrue(index % 2 == 1 && (100 + i * 200..<300 + i * 200).contains(index))
            }
            let shields = (0..<1_060).filter { Lives.hasShield(seed: seed, index: $0) }
            XCTAssertEqual(shields.count, 10)
            for (i, index) in shields.enumerated() {
                XCTAssertTrue(index % 2 == 0 && (60 + i * 100..<160 + i * 100).contains(index))
            }
        }
    }

    /// The Android test holds the same bars: both games must put them in the same place.
    func testTheSamePlacesAsOnAndroid() {
        XCTAssertEqual((0..<900).filter { Lives.hasLife(seed: 7, index: $0) }, [299, 377, 665, 793])
        XCTAssertEqual((0..<460).filter { Lives.hasShield(seed: 7, index: $0) }, [90, 240, 336, 374])
    }

    func testPracticeHasShieldsButNoLives() {
        let scene = scene(PlaygroundOptions(shieldOften: true))
        var seen: [Lives.Pickup] = []
        scene.debugScrollCourse(bars: 200) { _ in seen += scene.debugSavings.map(\.pickup) }
        XCTAssertTrue(seen.contains(.shield))
        XCTAssertFalse(seen.contains(.life))
    }

    func testChoicesSavedBeforeShieldOftenStillLoad() throws {
        let old = Data(#"{"startLevel":5,"magnetOften":true}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(PlaygroundOptions.self, from: old), PlaygroundOptions(startLevel: 5, magnetOften: true))
    }
}
