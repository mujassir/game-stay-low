import XCTest
@testable import Stay_Low

final class NewPlayerHelpTests: XCTestCase {
    func testFirstThreeRunsAreGentle() {
        XCTAssertTrue(NewPlayerHelp.isGentle(roundsPlayed: 0))
        XCTAssertTrue(NewPlayerHelp.isGentle(roundsPlayed: 2))
        XCTAssertFalse(NewPlayerHelp.isGentle(roundsPlayed: 3))
    }

    func testHelpAfterThreeQuickDeathsInARow() {
        var tracker = QuickDeathTracker()
        XCTAssertFalse(tracker.noteDeath(elapsed: 5, today: "2026-12-09"))
        XCTAssertFalse(tracker.noteDeath(elapsed: 12, today: "2026-12-09"))
        XCTAssertTrue(tracker.noteDeath(elapsed: 19, today: "2026-12-09"))
        XCTAssertEqual(tracker.streak, 0)
    }

    func testLongerRunBreaksTheStreak() {
        var tracker = QuickDeathTracker()
        _ = tracker.noteDeath(elapsed: 5, today: "2026-12-09")
        _ = tracker.noteDeath(elapsed: 5, today: "2026-12-09")
        XCTAssertFalse(tracker.noteDeath(elapsed: 45, today: "2026-12-09"))
        XCTAssertFalse(tracker.noteDeath(elapsed: 5, today: "2026-12-09"))
    }

    func testHelpAtMostOnceADay() {
        var tracker = QuickDeathTracker()
        for _ in 0..<2 { _ = tracker.noteDeath(elapsed: 3, today: "2026-12-09") }
        XCTAssertTrue(tracker.noteDeath(elapsed: 3, today: "2026-12-09"))
        for _ in 0..<2 { _ = tracker.noteDeath(elapsed: 3, today: "2026-12-09") }
        XCTAssertFalse(tracker.noteDeath(elapsed: 3, today: "2026-12-09"))
        XCTAssertTrue(tracker.noteDeath(elapsed: 3, today: "2026-12-10"))
    }

    func testTipFollowsHowThePlayerDied() {
        XCTAssertEqual(NewPlayerHelp.tip(diedAtBottom: false), .drop)
        XCTAssertEqual(NewPlayerHelp.tip(diedAtBottom: true), .land)
    }

    func testPlaygroundOptionsAreRemembered() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "PlaygroundOptionsTests"))
        defaults.removePersistentDomain(forName: "PlaygroundOptionsTests")
        XCTAssertEqual(PlaygroundOptions.load(defaults), PlaygroundOptions())
        let options = PlaygroundOptions(startLevel: 10, manyRings: true, magnetOften: true)
        options.save(defaults)
        XCTAssertEqual(PlaygroundOptions.load(defaults), options)
    }
}

final class PracticeOptionsTests: XCTestCase {
    func testOptionsSavedBeforeAutoBurstStillLoad() throws {
        let old = #"{"startLevel":10,"manyRings":true,"gemsOften":false,"magnetOften":true,"slowdownOften":false,"burstAlwaysFull":true}"#
        let options = try JSONDecoder().decode(PlaygroundOptions.self, from: Data(old.utf8))
        XCTAssertEqual(options.startLevel, 10)
        XCTAssertTrue(options.manyRings)
        XCTAssertTrue(options.burstAlwaysFull)
        XCTAssertFalse(options.autoBurst)
    }
}
