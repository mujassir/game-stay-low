import XCTest
@testable import Stay_Low

final class HeartsTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let minute: TimeInterval = 60

    func testStartsFull() {
        let hearts = Hearts()
        XCTAssertEqual(hearts.count, 5)
        XCTAssertTrue(hearts.isFull)
        XCTAssertNil(hearts.nextHeart(now: t0))
    }

    func testSpendingFromFullStartsTheTimer() {
        var hearts = Hearts()
        XCTAssertTrue(hearts.spend(now: t0))
        XCTAssertEqual(hearts.count, 4)
        XCTAssertEqual(hearts.refillStart, t0)
        XCTAssertEqual(hearts.nextHeart(now: t0), t0.addingTimeInterval(20 * minute))
    }

    func testSpendingAgainKeepsTheTimer() {
        var hearts = Hearts()
        _ = hearts.spend(now: t0)
        _ = hearts.spend(now: t0.addingTimeInterval(5 * minute))
        XCTAssertEqual(hearts.count, 3)
        XCTAssertEqual(hearts.refillStart, t0)
    }

    func testCannotSpendWithNoneLeft() {
        var hearts = Hearts()
        for _ in 0..<5 { XCTAssertTrue(hearts.spend(now: t0)) }
        XCTAssertEqual(hearts.count, 0)
        XCTAssertFalse(hearts.spend(now: t0))
        XCTAssertEqual(hearts.count, 0)
    }

    func testOneHeartBackAfterTwentyMinutes() {
        var hearts = Hearts()
        for _ in 0..<5 { _ = hearts.spend(now: t0) }
        XCTAssertEqual(hearts.settled(now: t0.addingTimeInterval(19 * minute)).count, 0)
        XCTAssertEqual(hearts.settled(now: t0.addingTimeInterval(20 * minute)).count, 1)
    }

    func testAllBackAfterHundredMinutesAndNeverAboveMax() {
        var hearts = Hearts()
        for _ in 0..<5 { _ = hearts.spend(now: t0) }
        let full = hearts.settled(now: t0.addingTimeInterval(100 * minute))
        XCTAssertEqual(full.count, 5)
        XCTAssertNil(full.refillStart)
        XCTAssertEqual(hearts.settled(now: t0.addingTimeInterval(1_000 * minute)).count, 5)
    }

    func testPartOfARefillCarriesOver() {
        var hearts = Hearts()
        for _ in 0..<3 { _ = hearts.spend(now: t0) }
        hearts.settle(now: t0.addingTimeInterval(30 * minute))
        XCTAssertEqual(hearts.count, 3)
        // The 10 minutes past the first heart count toward the second.
        XCTAssertEqual(hearts.refillStart, t0.addingTimeInterval(20 * minute))
        XCTAssertEqual(hearts.nextHeart(now: t0.addingTimeInterval(30 * minute)), t0.addingTimeInterval(40 * minute))
    }

    func testClockMovedBackGivesNothing() {
        var hearts = Hearts()
        for _ in 0..<2 { _ = hearts.spend(now: t0) }
        hearts.settle(now: t0.addingTimeInterval(-5 * minute))
        XCTAssertEqual(hearts.count, 3)
        XCTAssertEqual(hearts.refillStart, t0)
        // Back to the real time: still nothing gained.
        hearts.settle(now: t0.addingTimeInterval(minute))
        XCTAssertEqual(hearts.count, 3)
    }

    func testTimerFarInTheFutureMovesToNow() {
        var hearts = Hearts()
        _ = hearts.spend(now: t0)
        let earlier = t0.addingTimeInterval(-60 * minute)
        hearts.settle(now: earlier)
        XCTAssertEqual(hearts.count, 4)
        XCTAssertEqual(hearts.refillStart, earlier)
    }

    func testRefundKeepsTheTimerRunning() {
        var hearts = Hearts()
        for _ in 0..<2 { _ = hearts.spend(now: t0) }
        hearts.refund(now: t0.addingTimeInterval(5 * minute))
        XCTAssertEqual(hearts.count, 4)
        XCTAssertEqual(hearts.refillStart, t0)
    }

    func testRefundBackToFullStopsTheTimer() {
        var hearts = Hearts()
        _ = hearts.spend(now: t0)
        hearts.refund(now: t0.addingTimeInterval(minute))
        XCTAssertEqual(hearts.count, 5)
        XCTAssertNil(hearts.refillStart)
    }

    func testRefundAtFullDoesNothing() {
        var hearts = Hearts()
        hearts.refund(now: t0)
        XCTAssertEqual(hearts, Hearts())
    }

    func testRefillAll() {
        var hearts = Hearts()
        for _ in 0..<5 { _ = hearts.spend(now: t0) }
        hearts.refillAll()
        XCTAssertEqual(hearts.count, 5)
        XCTAssertNil(hearts.refillStart)
    }

    func testWhichLevelsCostAHeart() {
        var progress = MapProgress()
        // Zone 1 is free.
        XCTAssertFalse(Hearts.costs(level: 1, progress: progress))
        XCTAssertFalse(Hearts.costs(level: 20, progress: progress))
        // From Zone 2, a level not passed yet costs one.
        XCTAssertTrue(Hearts.costs(level: 21, progress: progress))
        XCTAssertTrue(Hearts.costs(level: 25, progress: progress))
        // Replaying a passed level is free.
        progress.recordPass(level: 21, stars: 1, ringShare: 0.2)
        XCTAssertFalse(Hearts.costs(level: 21, progress: progress))
        XCTAssertTrue(Hearts.costs(level: 22, progress: progress))
    }
}
