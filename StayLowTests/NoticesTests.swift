import XCTest
@testable import Stay_Low

/// The notification list's Earlier part: what is kept, for how long, and who counts as a new friend.
@MainActor
final class NoticesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite = ""
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        suite = "notices.tests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)
        clock = Date(timeIntervalSince1970: 1_800_000_000)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func store() -> Notices {
        Notices(defaults: defaults, now: { [unowned self] in self.clock })
    }

    private func friend(_ id: String) -> (id: String, name: String, avatar: String?) { (id, "Player \(id)", nil) }

    func testNewestFirstAndOnePerSubject() {
        let notices = store()
        notices.add(.missedInvite("AAA111", name: "Sara", avatar: nil, at: clock))
        clock += 60
        notices.add(.friends("BBB222", name: "Omar", avatar: nil, at: clock))
        clock += 60
        notices.add(.missedInvite("AAA111", name: "Sara", avatar: nil, at: clock))
        XCTAssertEqual(notices.list.map(\.id), ["missed AAA111", "friends BBB222"])
        XCTAssertEqual(notices.unread, 2)
    }

    func testKeepsThirtyDaysAndFiftyAtMost() {
        let old = Notice.friends("OLD000", name: "Old", avatar: nil, at: clock.addingTimeInterval(-Notices.keptFor - 1))
        let many = (0..<60).map { Notice.friends("P\($0)", name: "P", avatar: nil, at: clock.addingTimeInterval(Double($0))) }
        let kept = Notices.kept([old] + many, now: clock.addingTimeInterval(100))
        XCTAssertEqual(kept.count, Notices.most)
        XCTAssertEqual(kept.first?.player, "P59")
        XCTAssertFalse(kept.contains { $0.player == "OLD000" })
    }

    func testReadingClearsTheCountAndIsSaved() {
        let notices = store()
        notices.add(.friends("BBB222", name: "Omar", avatar: nil, at: clock))
        notices.markRead()
        XCTAssertEqual(notices.unread, 0)
        let again = store()
        XCTAssertEqual(again.list.map(\.id), ["friends BBB222"])
        XCTAssertEqual(again.unread, 0)
    }

    func testFirstFriendsListOnlySaysWhoTheyAre() {
        let notices = store()
        notices.heard(friends: [friend("AAA111"), friend("BBB222")], of: "ME0001")
        XCTAssertTrue(notices.list.isEmpty)
    }

    func testFriendNewSinceTheLastListIsNoticed() {
        store().heard(friends: [friend("AAA111")], of: "ME0001")
        // The game was closed meanwhile.
        let notices = store()
        notices.heard(friends: [friend("AAA111"), friend("BBB222")], of: "ME0001")
        XCTAssertEqual(notices.list.map(\.text), ["You and Player BBB222 are friends"])
        XCTAssertEqual(notices.unread, 1)
        notices.heard(friends: [friend("AAA111"), friend("BBB222")], of: "ME0001")
        XCTAssertEqual(notices.list.count, 1)
    }

    func testAnotherProfileStartsAgain() {
        let notices = store()
        notices.heard(friends: [friend("AAA111")], of: "ME0001")
        notices.heard(friends: [friend("CCC333")], of: "ME0002")
        XCTAssertTrue(notices.list.isEmpty)
    }

    func testAcceptingTheirRequestIsKeptButNotNew() {
        let notices = store()
        notices.heard(friends: [], of: "ME0001")
        notices.accepted("AAA111", name: "Sara", avatar: nil)
        notices.heard(friends: [friend("AAA111")], of: "ME0001")
        XCTAssertEqual(notices.list.map(\.id), ["friends AAA111"])
        XCTAssertEqual(notices.unread, 0)
    }

    func testBlockedPlayerLeavesTheList() {
        let notices = store()
        notices.add(.missedInvite("AAA111", name: "Sara", avatar: nil, at: clock))
        notices.add(.seasonEnded(SeasonMedal(month: "2027-01", tier: .silver, points: 0, wins: 0, bestLevel: 0, daysPlayed: 0), at: clock))
        notices.forget(player: "AAA111")
        XCTAssertEqual(notices.list.map(\.kind), [.seasonEnded])
    }

    func testDeletedProfileKeepsOnlyTheGamesOwn() {
        let notices = store()
        notices.heard(friends: [], of: "ME0001")
        notices.add(.friends("AAA111", name: "Sara", avatar: nil, at: clock))
        notices.add(.rankUp(CareerRank(title: .rookie, step: 1), at: clock))
        notices.forgetPlayers()
        XCTAssertEqual(notices.list.map(\.text), ["New career title: Rookie"])
        // A new profile's first list says nothing.
        notices.heard(friends: [friend("AAA111")], of: "ME0001")
        XCTAssertEqual(notices.list.count, 1)
    }

    func testSeasonAndTitleAreReadFromTheStart() {
        let medal = Notice.seasonEnded(SeasonMedal(month: "2027-01", tier: .silver, points: 0, wins: 0, bestLevel: 0, daysPlayed: 0), at: clock)
        XCTAssertTrue(medal.isRead)
        XCTAssertEqual(medal.text, "Season ended: Silver medal")
        XCTAssertEqual(medal.detail, "+\(CareerPoints.seasonEnd(.silver).formatted()) career points")
        XCTAssertTrue(Notice.rankUp(CareerRank(title: .striker, step: 1), at: clock).isRead)
    }

    func testInviteGoneWithoutAnAnswerWasMissed() {
        struct Invite: Identifiable, Equatable {
            let id: String
            let code: String
        }
        let before = [Invite(id: "AAA111", code: "1111"), Invite(id: "BBB222", code: "2222")]
        // Sara asked again with a new room: the same invite still.
        let now = [Invite(id: "AAA111", code: "3333")]
        XCTAssertEqual(Notices.missed(before, now: now), [Invite(id: "BBB222", code: "2222")])
        XCTAssertTrue(Notices.missed([Invite](), now: now).isEmpty)
    }

    func testAges() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let noon = calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 12))!
        XCTAssertEqual(Notices.age(noon.addingTimeInterval(-30), now: noon, calendar: calendar), "Just now")
        XCTAssertEqual(Notices.age(noon.addingTimeInterval(-5 * 60), now: noon, calendar: calendar), "5 min ago")
        XCTAssertEqual(Notices.age(noon.addingTimeInterval(-60 * 60), now: noon, calendar: calendar), "1 hour ago")
        XCTAssertEqual(Notices.age(noon.addingTimeInterval(-3 * 60 * 60), now: noon, calendar: calendar), "3 hours ago")
        XCTAssertEqual(Notices.age(noon.addingTimeInterval(-20 * 60 * 60), now: noon, calendar: calendar), "Yesterday")
    }
}
