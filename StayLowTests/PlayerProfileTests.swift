import XCTest
@testable import Stay_Low

@MainActor
final class PlayerProfileTests: XCTestCase {
    func testPlayerIDsAreReadHoweverTheyAreTyped() {
        for typed in ["7KQ4M2XP", "7KQ4-M2XP", " 7kq4 m2xp\n"] {
            XCTAssertEqual(PlayerProfile.cleanID(typed), "7KQ4M2XP", typed)
        }
        XCTAssertEqual(PlayerProfile.formatted("7KQ4M2XP"), "7KQ4-M2XP")
    }

    func testOtherTextIsNotAPlayerID() {
        for typed in ["", "7KQ4M2X", "7KQ4M2XPP", "7KQ4M2X0", "7KQ4M2XI", "Swift Otter"] {
            XCTAssertNil(PlayerProfile.cleanID(typed), typed)
        }
    }

    func testEveryAvatarHasAPictureAndANameTheRelayTakes() {
        XCTAssertEqual(Set(PlayerAvatar.all.map(\.id)).count, PlayerAvatar.all.count)
        for avatar in PlayerAvatar.all {
            XCTAssertNotNil(UIImage(systemName: avatar.symbol), avatar.id)
            XCTAssertNotNil(avatar.id.range(of: "^[a-z]{1,20}$", options: .regularExpression), avatar.id)
        }
    }

    func testFriendsShowTheirNicknameFirst() throws {
        let json = #"[{"id":"7KQ4M2XP","name":"Ann","nickname":null,"pinned":false,"state":"friends"},{"id":"8KQ4M2XP","name":"Bob","nickname":"Bobby","pinned":true,"state":"received"}]"#
        let friends = try JSONDecoder().decode([PlayerProfile.Friend].self, from: Data(json.utf8))
        XCTAssertEqual(friends.map(\.shownName), ["Ann", "Bobby"])
        XCTAssertEqual(friends.map(\.state), [.friends, .received])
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

    func testRoomLinksSayWhoWeAre() {
        let url = RelayConfig.roomURL(code: "UYU234", role: .guest, member: "1A2B3C4D")
        XCTAssertTrue(url.absoluteString.hasSuffix("/v1/rooms/UYU234?role=guest&member=1A2B3C4D"), url.absoluteString)
    }
}
