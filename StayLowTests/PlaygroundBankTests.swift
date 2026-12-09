import XCTest
import SpriteKit
@testable import Stay_Low

/// Playground (#19) never adds rings or gems to the bank, whichever way the run ends.
@MainActor
final class PlaygroundBankTests: XCTestCase {
    private func settle() async {
        // Banking runs in main-actor tasks; let them finish.
        for _ in 0..<5 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(100))
    }

    func testPickupsAreShownButNeverBanked() async {
        let bank = LocalLeaderboard.shared
        let ringsBefore = bank.totalRings
        let gemsBefore = bank.totalGems

        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.startPlay(playground: PlaygroundOptions(startLevel: 5, manyRings: true, gemsOften: true))

        for _ in 0..<12 { scene.debugPickUpRing() }
        scene.debugPickUpGem()
        scene.debugPickUpGem()
        // Shown during the run, from 0.
        XCTAssertEqual(scene.debugRunRings, 12)
        XCTAssertEqual(scene.debugPlaygroundGems, 2)

        // Death, then a free continue.
        scene.debugDie()
        XCTAssertEqual(scene.debugState, .dead)
        XCTAssertTrue(scene.resumeAfterDeath())
        await settle()

        // Pause (the app may be closed here), then quit from the menu.
        scene.update(0)
        scene.debugPickUpRing()
        scene.debugPickUpGem()
        scene.resumeAfterDeath()
        scene.pauseGame()
        scene.returnToTitle()
        await settle()

        // Another practice died at the bottom and left from Game Over.
        scene.startPlay(playground: PlaygroundOptions())
        XCTAssertEqual(scene.debugRunRings, 0)
        XCTAssertEqual(scene.debugPlaygroundGems, 0)
        for _ in 0..<5 { scene.debugPickUpRing() }
        scene.debugDie(atBottom: true)
        scene.returnToTitle()
        await settle()

        XCTAssertEqual(bank.totalRings, ringsBefore)
        XCTAssertEqual(bank.totalGems, gemsBefore)
    }

    func testPracticeAutoBurstSavesADeathForFree() {
        let savesBefore = ShopStore.shared.autoBurstSaves
        let scene = GameScene(size: CGSize(width: 402, height: 874))
        scene.startPlay(playground: PlaygroundOptions(burstAlwaysFull: true, autoBurst: true))
        scene.debugDie()
        XCTAssertEqual(scene.debugState, .play, "A full Burst fires instead of the death")
        XCTAssertEqual(ShopStore.shared.autoBurstSaves, savesBefore, "Shop saves are not used")

        // Without the option the same death ends the run.
        scene.startPlay(playground: PlaygroundOptions(burstAlwaysFull: true))
        scene.debugDie()
        XCTAssertEqual(scene.debugState, .dead)
        scene.returnToTitle()
    }
}
