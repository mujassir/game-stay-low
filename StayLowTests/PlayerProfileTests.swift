import XCTest
@testable import Stay_Low

@MainActor
final class PlayerProfileTests: XCTestCase {
    // MARK: - Asking to join a team

    func testAnAskWaitsUntilTheRelayListsItThenFollowsIt() {
        var asking = PlayerProfile.Asking(id: "B2", name: "Bo")
        func hear(_ status: String?, invited: Bool = false) -> (PlayerProfile.Asking?, note: String?) {
            PlayerProfile.next(asking, asked: status.map { [.init(id: "B2", status: $0)] } ?? [], invited: invited)
        }
        XCTAssertEqual(hear("declined").0, asking, "an older no, while ours is on its way")
        asking.isSending = false
        XCTAssertEqual(hear(nil).0, asking, "a list from before it")
        asking = hear("asked").0!
        XCTAssertTrue(asking.isListed)
        XCTAssertEqual(hear("playing").0?.waitsForMatch, true)
        XCTAssertNotNil(hear("accepted").0)
        XCTAssertEqual(hear(nil, invited: true).0, asking, "their yes")
        for (status, note) in [("declined", "Bo said not now."), ("full", "Their team is full now."), ("gone", "Bo isn't in a team any more."), (nil, "Bo didn't answer.")] {
            XCTAssertNil(hear(status).0, note)
            XCTAssertEqual(hear(status).note, note)
        }
    }

    func testAnOlderRelaySaysNothingOfTeams() throws {
        let friends = try JSONDecoder().decode([PlayerProfile.Friend].self, from: Data(#"[{"id":"A2","name":"Ann","pinned":false,"state":"friends"},{"id":"B2","name":"Bo","pinned":false,"state":"friends","game":"open"},{"id":"C2","name":"Cy","pinned":false,"state":"friends","game":"new"}]"#.utf8))
        XCTAssertEqual(friends.map(\.team), [nil, .open, nil])
        let waiting = try JSONDecoder().decode(PlayerProfile.Waiting.self, from: Data(#"{"invites":[],"requests":[]}"#.utf8))
        XCTAssertNil(waiting.asks)
    }

    func testAProfileSaysWhatTheyAreDoing() {
        XCTAssertEqual([nil, false, true].map { PlayerProfile.status(online: $0, team: nil) }, [nil, "Offline", "Online"])
        XCTAssertEqual([.open, .playing, .full].map { PlayerProfile.status(online: true, team: $0) }, ["In a team", "In a match", "In a team"])
        XCTAssertEqual(PlayerProfile.status(online: false, team: .open), "Offline")
    }

    func testOnlinePlayersComeFirstAndTheRestKeepTheirOrder() {
        let players: [(String, Bool?)] = [("Ann", false), ("Bo", true), ("Cy", nil), ("Dee", true)]
        XCTAssertEqual(PlayerProfile.onlineFirst(players) { $0.1 == true }.map(\.0), ["Bo", "Dee", "Ann", "Cy"])
    }

    func testPlayerIDsAreReadHoweverTheyAreTyped() {
        for typed in ["7KQ4M2XP", "7KQ4-M2XP", " 7kq4 m2xp\n"] {
            XCTAssertEqual(PlayerProfile.cleanID(typed), "7KQ4M2XP", typed)
        }
        for typed in ["7KQM2X", "7KQ-M2X", " 7kq m2x\n"] {
            XCTAssertEqual(PlayerProfile.cleanID(typed), "7KQM2X", typed)
        }
        XCTAssertEqual(PlayerProfile.formatted("7KQM2X"), "7KQ-M2X")
        XCTAssertEqual(PlayerProfile.formatted("7KQ4M2XP"), "7KQ4-M2XP")
    }

    func testOtherTextIsNotAPlayerID() {
        for typed in ["", "7KQM2", "7KQM20", "7KQ4M2X", "7KQ4M2XPP", "7KQ4M2X0", "7KQ4M2XI", "Swift Otter"] {
            XCTAssertNil(PlayerProfile.cleanID(typed), typed)
        }
    }

    func testEveryAvatarHasAPictureAndANameTheRelayTakes() {
        XCTAssertEqual(Set(PlayerAvatar.all.map(\.id)).count, PlayerAvatar.all.count)
        for avatar in PlayerAvatar.all {
            switch avatar.art {
            case let .symbol(symbol, _): XCTAssertNotNil(UIImage(systemName: symbol), avatar.id)
            case .picture: XCTAssertNotNil(UIImage(named: avatar.id), avatar.id)
            }
            XCTAssertNotNil(avatar.id.range(of: "^[a-z]{1,20}$", options: .regularExpression), avatar.id)
        }
    }

    /// Players who picked one of the first avatars keep it.
    func testTheFirstAvatarsAreStillKnown() {
        for id in ["cat", "dog", "hare", "tortoise", "bird", "fish", "lizard", "ladybug", "bear", "paw", "bolt", "flame", "star", "crown", "moon", "leaf"] {
            XCTAssertNotNil(PlayerAvatar.known(id), id)
        }
        // Out of the picker since 1.5.4.
        for id in ["toywarrior", "toydemon"] {
            XCTAssertNotNil(PlayerAvatar.known(id), id)
            XCTAssertFalse(PlayerAvatar.groups.flatMap(\.avatars).contains { $0.id == id }, id)
        }
        XCTAssertNil(PlayerAvatar.known("fromalaterversion"))
        XCTAssertNil(PlayerAvatar.known(nil))
    }

    func testFriendsShowTheirNicknameFirst() throws {
        let json = #"[{"id":"7KQ4M2XP","name":"Ann","nickname":null,"pinned":false,"state":"friends"},{"id":"8KQ4M2XP","name":"Bob","nickname":"Bobby","pinned":true,"state":"received"}]"#
        let friends = try JSONDecoder().decode([PlayerProfile.Friend].self, from: Data(json.utf8))
        XCTAssertEqual(friends.map(\.shownName), ["Ann", "Bobby"])
        XCTAssertEqual(friends.map(\.state), [.friends, .received])
    }

    func testANewProfilesNameIsTwoFriendlyWordsAndTwoDigits() {
        for _ in 0..<200 {
            let name = PlayerName.random()
            XCTAssertNotNil(name.wholeMatch(of: /[A-Z][a-z]+[A-Z][a-z]+\d{2}/), name)
            XCTAssertTrue(PlayerName.isStandIn(name), name)
        }
        for first in PlayerName.firstWords {
            for second in PlayerName.secondWords {
                for number in [10, 34, 57] {
                    let name = "\(first)\(second)\(number)"
                    XCTAssertEqual(PlayerName.shown(name), name, "allowed, and not too long")
                }
            }
        }
    }

    func testOnlyNamesNobodyChoseAreStandIns() {
        for name in ["Player", "Player4821", "SwiftFox48"] { XCTAssertTrue(PlayerName.isStandIn(name), name) }
        for name in ["", "48", "Swift48", "SwiftFox", "SwiftFox4", "SwiftFox481", "SwiftAna48", "Ana48", "Players", "SwiftFox48x"] {
            XCTAssertFalse(PlayerName.isStandIn(name), name)
        }
    }

    func testOffensiveNamesShowAsPlayer() {
        for name in ["fuck", "F.u.c.k", "f u c k", "Sh1t", "xXfuckerXx", "b!tch", "PUTA", "Fück", "fu\u{200B}ck", "", "  "] {
            XCTAssertEqual(PlayerName.shown(name), "Player", name)
        }
        for name in ["Scunthorpe", "Grape", "Dickson", "José", "Swift Otter", "سارة", "Mujassir"] {
            XCTAssertEqual(PlayerName.shown(name), name)
        }
        XCTAssertEqual(PlayerName.shown(String(repeating: "a", count: 40)).count, 24)
    }

    func testHowOftenInvitesAreLookedFor() {
        func wait(_ place: PlayerProfile.InvitePlace, answered: Bool = true, slow: Bool = false, live: Bool = false) -> Duration {
            PlayerProfile.inviteWait(place, answered: answered, slow: slow, live: live)
        }
        XCTAssertEqual(wait(.multiplayer), .seconds(1))
        XCTAssertEqual(wait(.menus), .seconds(2))
        XCTAssertEqual(wait(.run), .seconds(5))
        for place in [PlayerProfile.InvitePlace.multiplayer, .menus, .run] {
            XCTAssertEqual(wait(place, slow: true), .seconds(5), "past the day's limit")
            XCTAssertEqual(wait(place, answered: false), .seconds(5), "offline or a busy server")
            XCTAssertEqual(wait(place, live: true), .seconds(30), "told on the live line")
            XCTAssertEqual(wait(place, slow: true, live: true), .seconds(30))
            XCTAssertEqual(wait(place, answered: false, live: true), .seconds(5))
        }
    }

    func testAskedIntoTheSameGameAgainItShowsAgain() throws {
        let invites = try JSONDecoder().decode([PlayerProfile.GameInvite].self, from: Data(#"[{"id":"7KQ4M2XP","name":"Ana","code":"UYU234"}]"#.utf8))
        var answered: Set = ["UYU234"]
        XCTAssertEqual(PlayerProfile.unanswered(invites, &answered), [], "the relay still lists it")
        XCTAssertEqual(PlayerProfile.unanswered([], &answered), [])
        XCTAssertEqual(PlayerProfile.unanswered(invites, &answered), invites, "asked again")
    }

    func testTheInviteLineComesBack() {
        func wait(_ end: InviteLine.End, _ misses: Int = 1) -> ClosedRange<Double> {
            InviteLine.retryWait(after: end, misses: misses, chance: 0)...InviteLine.retryWait(after: end, misses: misses, chance: 1)
        }
        XCTAssertEqual(wait(.dropped, 0), 0.5...4.5, "soon, but not every phone at once")
        XCTAssertEqual(wait(.refused(nil), 1), 1...2)
        XCTAssertEqual(wait(.refused(500), 20), 15...30, "never longer")
        XCTAssertEqual(wait(.refused(401), 1), 1...2, "with a new token")
        XCTAssertEqual(wait(.refused(404), 1), 60...90, "an older relay")
    }

    func testWhatTheInviteLineSays() throws {
        let said = #"{"invites":[{"id":"7KQ4M2XP","name":"Ann","avatar":null,"code":"ABC234","friend":true}],"requests":[{"id":"8KQ4M2XP","name":"Bob","avatar":"fox"}]}"#
        let waiting = try JSONDecoder().decode(PlayerProfile.Waiting.self, from: Data(said.utf8))
        XCTAssertEqual(waiting.invites.map(\.code), ["ABC234"])
        XCTAssertEqual(waiting.requests.map(\.name), ["Bob"])
        XCTAssertNil(waiting.slow)
    }

    func testRoomLinksSayWhoWeAre() {
        let url = RelayConfig.roomURL(code: "UYU234", role: .guest, member: "1A2B3C4D")
        XCTAssertTrue(url.absoluteString.hasSuffix("/v1/rooms/UYU234?role=guest&member=1A2B3C4D&copies=1"), url.absoluteString)
    }
}

@MainActor
final class FriendInviteTests: XCTestCase {
    private func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    func testFriendsAreLeftOutOfRecentlyPlayed() throws {
        let recent: [PlayerProfile.Recent] = try decode(#"""
        [{"id":"A2","name":"Ann","relation":"none","played":1},{"id":"B2","name":"Bo","relation":"friends","played":1},
         {"id":"C2","name":"Cy","relation":"sent","played":1}]
        """#)
        XCTAssertEqual(PlayerProfile.strangers(in: recent, people: nil).map(\.id), ["A2", "C2"])
        // Ann said yes since, and Bo was removed: the friends list knows better.
        let people: [PlayerProfile.Friend] = try decode(#"[{"id":"A2","name":"Ann","pinned":false,"state":"friends"}]"#)
        XCTAssertEqual(PlayerProfile.strangers(in: recent, people: people).map(\.id), ["B2", "C2"])
    }

    func testTheLobbySaysWhoWasInvited() {
        XCTAssertEqual(OnlineMatchmaker.friendsNote(asked: ["Bo", "Dee"], of: 2, problem: nil), "Invited Bo and Dee. They'll see it when Stay Low is open.")
        XCTAssertTrue(OnlineMatchmaker.friendsNote(asked: ["Bo"], of: 2, problem: "No").hasSuffix("Some invites didn't send."))
        XCTAssertEqual(OnlineMatchmaker.friendsNote(asked: [], of: 1, problem: "You aren't friends."), "Couldn't send the invite. You aren't friends.")
    }

    func testOnlyAMissingCallCountsAsAnOldRelay() {
        XCTAssertTrue(PlayerIdentity.Failure.refused("not found").isUnknownRoute)
        XCTAssertFalse(PlayerIdentity.Failure.refused("You aren't friends.").isUnknownRoute)
        XCTAssertFalse(PlayerIdentity.Failure.offline.isUnknownRoute)
    }
}
