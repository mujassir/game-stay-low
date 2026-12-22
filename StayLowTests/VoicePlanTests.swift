import XCTest
@testable import Stay_Low

final class VoicePlanTests: XCTestCase {
    private let room = VoicePlan.Room(code: "CND648", member: "guest")

    func testConnectsOncePerStayInARoom() {
        var plan = VoicePlan()
        XCTAssertTrue(plan.join(room))
        XCTAssertFalse(plan.join(room), "Someone else joining doesn't start voice again")
    }

    /// A friend who drops out and taps the same invite link again had no voice.
    func testRejoiningTheSameRoomConnectsAgain() {
        var plan = VoicePlan()
        XCTAssertTrue(plan.join(room))
        plan.leave()
        XCTAssertTrue(plan.join(room))
    }

    func testTriesAgainAfterAProblemThenGivesUp() {
        var plan = VoicePlan()
        _ = plan.join(room)
        let delays = (0..<VoicePlan.maxFailures).map { _ in plan.failed() }
        XCTAssertEqual(delays, [1, 2, 4, 8, 15, 15, 15, 15])
        XCTAssertNil(plan.failed())
    }

    func testAConnectionThatWorkedStartsTheTriesOver() {
        var plan = VoicePlan()
        _ = plan.join(room)
        _ = plan.failed()
        _ = plan.failed()
        plan.connected()
        XCTAssertEqual(plan.failed(), 1)
    }

    func testNoMoreTriesAfterLeaving() {
        var plan = VoicePlan()
        _ = plan.join(room)
        plan.leave()
        XCTAssertNil(plan.failed())
    }
}
