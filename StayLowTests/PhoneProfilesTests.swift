import XCTest
@testable import Stay_Low

@MainActor
final class PhoneProfilesTests: XCTestCase {
    private var played = PhoneProfile.first

    override func setUp() async throws { played = PlayerPlace.playing }

    override func tearDown() async throws {
        PlayerPlace.playing = played
        PlayerPlace.forget("test")
    }

    // MARK: - The rules

    func testOnlyOneGoesWithoutAnAccount() {
        var list = PhoneProfiles()
        XCTAssertFalse(list.add(PhoneProfile(id: "b")), "the first has none")
        XCTAssertEqual(list, PhoneProfiles())
        XCTAssertTrue(list.add(PhoneProfile(id: "b", linked: true)))
        XCTAssertEqual(list.playing, "b")
        XCTAssertEqual(list.unlinked?.id, PhoneProfile.first)
        XCTAssertNotNil(list.unlinked(besides: "b"), "b can't take theirs off")
        XCTAssertNil(list.unlinked(besides: PhoneProfile.first))

        var linked = PhoneProfiles()
        linked.change(PhoneProfile.first) { $0.linked = true }
        XCTAssertTrue(linked.add(PhoneProfile(id: "b")))
    }

    func testThreeAtMost() {
        var list = PhoneProfiles()
        XCTAssertTrue(list.add(PhoneProfile(id: "b", linked: true)))
        XCTAssertTrue(list.add(PhoneProfile(id: "c", linked: true)))
        XCTAssertFalse(list.hasRoom)
        XCTAssertFalse(list.add(PhoneProfile(id: "d", linked: true)))
        XCTAssertEqual(list.all.count, 3)
    }

    func testRemovingLeavesSomeonePlaying() {
        var list = PhoneProfiles()
        list.remove(PhoneProfile.first)
        XCTAssertEqual(list, PhoneProfiles(), "never nobody")
        _ = list.add(PhoneProfile(id: "b", linked: true))
        list.remove("b")
        XCTAssertEqual(list, PhoneProfiles())
        list.play("gone")
        XCTAssertEqual(list.playing, PhoneProfile.first)
    }

    func testTheListIsSavedAndABrokenOneStartsOver() throws {
        var list = PhoneProfiles()
        _ = list.add(PhoneProfile(id: "b", name: "Nana", avatar: "toygrandma", playerID: "7KQM2X", linked: true, level: 4, rings: 12, gems: 3))
        XCTAssertEqual(PhoneProfiles.decoded(try JSONEncoder().encode(list)), list)
        XCTAssertEqual(PhoneProfiles.decoded(nil), PhoneProfiles())
        XCTAssertEqual(PhoneProfiles.decoded(Data("{".utf8)), PhoneProfiles())
        XCTAssertEqual(PhoneProfiles.decoded(Data(#"{"playing":"x","all":[]}"#.utf8)), PhoneProfiles())
        XCTAssertEqual(list.player("7KQM2X", besides: PhoneProfile.first)?.name, "Nana")
        XCTAssertNil(list.player("7KQM2X", besides: "b"))
    }

    // MARK: - Their places

    func testTheFirstPlayersThingsStayWhereTheyWere() {
        XCTAssertTrue(PlayerPlace.defaults(of: PhoneProfile.first) === UserDefaults.standard)
        XCTAssertEqual(PlayerPlace.account(Keychain.secret, of: PhoneProfile.first), "profileSecret")
        XCTAssertEqual(PlayerPlace.account(Keychain.secret, of: "b"), "profileSecret-b")
    }

    func testDeletingTheFirstPlayerLeavesThePhonesOwnSettings() {
        for key in ["leaderboard.totalRings.v1", "map.progress.v1", "hearts.v1", "ladders.v1", "profile.me", "onboarding.tutorialSeen.v1", "run.unfinished.v1", "nearby.playerName", "pendingScores.v1"] {
            XCTAssertTrue(PlayerPlace.isOfFirst(key), key)
        }
        for key in ["settings.musicVolume.v1", "settings.controlStyle.v1", "notifications.hearts.v1", "cloud.deviceID.v1", "whatsNew.lastSeenVersion.v1", PhoneProfiles.key, "match.showsOthers.v1"] {
            XCTAssertFalse(PlayerPlace.isOfFirst(key), key)
        }
    }

    func testAnotherPlayerStartsFromNothingAndSharesNothing() {
        let bank = LocalLeaderboard.shared, rings = bank.totalRings
        PlayerPlace.playing = "test"
        let new = LocalLeaderboard()
        XCTAssertEqual(new.totalRings, 0)
        XCTAssertEqual(MapProgressStore().progress.currentLevel, 1)
        XCTAssertFalse(UserDefaults.player.bool(forKey: "onboarding.tutorialSeen.v1"))
        new.recordRings(77)
        XCTAssertEqual(LocalLeaderboard().totalRings, 77, "kept")
        XCTAssertEqual(bank.totalRings, rings)

        // An answer that comes late still goes to its own player.
        PlayerPlace.playing = PhoneProfile.first
        new.recordRings(1)
        PlayerPlace.playing = "test"
        XCTAssertEqual(LocalLeaderboard().totalRings, 78)

        PlayerPlace.forget("test")
        XCTAssertEqual(LocalLeaderboard().totalRings, 0)
    }

    func testLoggingOutLeavesNoProfileAndKeepsProgress() throws {
        let before = PlayerIdentity.shared
        defer { PlayerIdentity.shared = before }
        PlayerPlace.playing = "test"
        PlayerIdentity.shared = PlayerIdentity()
        let me = PlayerProfile.Me(id: "HAF648", name: "Nana", findable: true)
        UserDefaults.player.set(try JSONEncoder().encode(me), forKey: PlayerProfile.savedKey)
        LocalLeaderboard().recordRings(5)

        let profile = PlayerProfile()
        XCTAssertFalse(profile.needsProfile)
        profile.forgetHere()
        XCTAssertNil(profile.me)
        XCTAssertTrue(profile.needsProfile)
        XCTAssertNil(PlayerProfile.keptSecret(of: "test"))

        let reopened = PlayerProfile()
        XCTAssertNil(reopened.me)
        XCTAssertTrue(reopened.needsProfile, "also after the game is opened again")
        XCTAssertEqual(LocalLeaderboard().totalRings, 5)
    }

    func testOnlyTheFirstPlayerUsesICloud() {
        PlayerPlace.playing = PhoneProfile.first
        XCTAssertTrue(CloudSync.forPlayer() === CloudSync.phone)
        PlayerPlace.playing = "test"
        let cloud = CloudSync.forPlayer()
        XCTAssertFalse(cloud === CloudSync.phone)
        XCTAssertEqual(cloud.sync(WhatsNewSeen(version: "1.0"), forKey: "test"), WhatsNewSeen(version: "1.0"))
        XCTAssertNil(cloud.stored(WhatsNewSeen.self, forKey: "test"))
    }
}
