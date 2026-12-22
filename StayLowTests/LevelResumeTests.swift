import XCTest
import SpriteKit
@testable import Stay_Low

/// A resume in a map level must leave a way to the finish bar (#79).
@MainActor
final class LevelResumeTests: XCTestCase {
    /// Level 1, dead at the top with the finish bar at `share` of the way down, then resumed.
    private func resumedScene(finishAt share: CGFloat) -> GameScene {
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.startLevel(LevelMap.level(1))
        scene.debugScrollFinish(to: share)
        scene.debugDie()
        XCTAssertEqual(scene.debugState, .dead)
        scene.debugOfferFreeResume()
        XCTAssertTrue(scene.resumeAfterDeath())
        return scene
    }

    func testFinishIsBelowTheBallAfterALateResume() throws {
        // From just under the top to below the screen, past the rescue bar at 72%.
        for share in stride(from: CGFloat(0.05), through: 1.1, by: 0.05) {
            let scene = resumedScene(finishAt: share)
            let finish = try XCTUnwrap(scene.debugFinishY, "No finish bar, was at \(share)")
            XCTAssertGreaterThan(finish, scene.debugBallY, "Finish above the ball, was at \(share)")
            // It is the last bar, a normal gap under the one before it.
            let ys = scene.debugBarYs
            XCTAssertEqual(ys.last, finish, "Was at \(share)")
            XCTAssertGreaterThan(finish - ys[ys.count - 2], 60, "Was at \(share)")
            scene.returnToTitle()
        }
    }
}
