import XCTest
@testable import Stay_Low

final class GameNotificationsTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testHeartsAreFullOnceEveryMissingOneIsBack() {
        var hearts = Hearts()
        XCTAssertNil(hearts.fullAt(now: t0))
        for _ in 0..<Hearts.max { _ = hearts.spend(now: t0) }
        XCTAssertEqual(hearts.fullAt(now: t0), t0.addingTimeInterval(5 * Hearts.refill))
        // Two are back by now: the same moment, however late it's asked.
        XCTAssertEqual(hearts.fullAt(now: t0.addingTimeInterval(2.5 * Hearts.refill)), t0.addingTimeInterval(5 * Hearts.refill))
        XCTAssertNil(hearts.fullAt(now: t0.addingTimeInterval(5 * Hearts.refill)))
        hearts.refund(now: t0)
        XCTAssertEqual(hearts.fullAt(now: t0), t0.addingTimeInterval(4 * Hearts.refill))
        hearts.refillAll()
        XCTAssertNil(hearts.fullAt(now: t0))
    }

    @MainActor
    func testATappedNotificationSaysWhoItIsAbout() {
        let opened = GameNotifications.Opened(["aps": [:], "kind": "invite", "from": "7KQ4M2XP", "name": "Ann"])
        XCTAssertEqual(opened?.about, .invite)
        XCTAssertEqual(opened?.from, "7KQ4M2XP")
        XCTAssertEqual(opened?.name, "Ann")
        // Hearts, and kinds from a later relay: the app just opens.
        XCTAssertNil(GameNotifications.Opened([:]))
        XCTAssertNil(GameNotifications.Opened(["kind": "news", "from": "7KQ4M2XP"]))
        XCTAssertNil(GameNotifications.Opened(["kind": "invite"]))
    }

    func testAsksTwiceAtMostAWeekApart() {
        let day: TimeInterval = 24 * 60 * 60
        XCTAssertTrue(GameNotifications.mayOffer(times: 0, last: nil, now: t0))
        XCTAssertFalse(GameNotifications.mayOffer(times: 1, last: t0, now: t0.addingTimeInterval(6 * day)))
        XCTAssertTrue(GameNotifications.mayOffer(times: 1, last: t0, now: t0.addingTimeInterval(7 * day)))
        XCTAssertFalse(GameNotifications.mayOffer(times: 2, last: t0, now: t0.addingTimeInterval(70 * day)))
    }

    func testKnowsAnInstallFromXcode() {
        let profile = { (kind: String) in Data([0x30, 0x82, 0xff]) + Data("<dict><key>aps-environment</key>\n\t\t<string>\(kind)</string></dict>".utf8) + Data([0xfe]) }
        XCTAssertTrue(GameNotifications.isDevelopment(profile: profile("development")))
        XCTAssertFalse(GameNotifications.isDevelopment(profile: profile("production")))
        XCTAssertFalse(GameNotifications.isDevelopment(profile: Data()))
    }

    func testOnlyFriendsStartOn() {
        XCTAssertEqual(GameNotifications.Kind.allCases.filter(\.startsOn), [.invites, .friends])
    }
}
