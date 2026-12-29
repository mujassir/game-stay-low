import XCTest
@testable import Stay_Low

/// Creating, joining, inviting, Ready and leaving online. The IDs (J1, I3…) are the ones in
/// Docs/multiplayer-test-cases.md.
@MainActor
final class MultiplayerLobbyTests: XCTestCase {
    private var lab: MatchLab!

    override func setUp() async throws {
        // A failed check ends its test there, rather than crash the app on what comes after.
        continueAfterFailure = false
        lab = MatchLab()
    }
    override func tearDown() async throws { lab = nil }

    private func names(_ phone: MatchLab.Phone) -> [String] { phone.match.members.map(\.name) }
    private func waiting(_ phone: MatchLab.Phone) -> [String] { phone.match.waitingFriends.map(\.name) }
    private func person(_ phone: MatchLab.Phone) -> NearbyMatch.WaitingFriend {
        .init(id: phone.profile, name: phone.name, publicName: phone.name, avatar: nil)
    }
    private func refusal(_ phone: MatchLab.Phone) -> String { phone.match.problem?.text ?? "" }

    /// Every phone in the team sees the same lobby.
    private func assertSame(_ team: [MatchLab.Phone], file: StaticString = #filePath, line: UInt = #line) {
        let captain = team[0].match!
        for phone in team {
            XCTAssertEqual(phone.match.members.map(\.id), captain.members.map(\.id), phone.name, file: file, line: line)
            XCTAssertEqual(phone.match.readyIDs, captain.readyIDs, phone.name, file: file, line: line)
            XCTAssertEqual(phone.match.mode, captain.mode, phone.name, file: file, line: line)
            XCTAssertEqual(phone.match.waitingFriends.map(\.id), captain.waitingFriends.map(\.id), phone.name, file: file, line: line)
        }
    }

    // MARK: - Asking to join a team

    func testFriendsSeeWhetherATeamHasAPlace() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let ana = lab.phone("Ana")
        XCTAssertNil(ana.match.teamState)
        let team = lab.team("Bo", "Cy", "Dee")
        let eli = lab.phone("Eli")
        XCTAssertEqual(team.map(\.match.teamState), [.open, .open, .open])
        XCTAssertTrue(team[1].match.hasPlace(for: eli.profile))
        XCTAssertFalse(team[1].match.hasPlace(for: team[0].profile), "in it already")
        // Let in by a member: the place is kept, and the team is full for others.
        team[1].match.matchmaker.invite([person(eli)])
        await lab.settleAsync()
        XCTAssertEqual(team.map(\.match.teamState), [.full, .full, .full])
        XCTAssertTrue(team[0].match.hasPlace(for: eli.profile), "theirs")
        XCTAssertFalse(team[0].match.hasPlace(for: ana.profile))
        // Someone leaves: there is a place again.
        team[2].match.leave()
        await lab.settleAsync()
        XCTAssertEqual(team[0].match.teamState, .open)
        XCTAssertTrue(team[0].match.hasPlace(for: ana.profile))
    }

    // MARK: - Create and share

    func testC1_ShareGameCodeMakesAGameWithOnlyMeAndOpensTheShareSheetOnce() {
        let ana = lab.phone("Ana")
        ana.match.matchmaker.shareCode()
        XCTAssertEqual(ana.shared, [], "waits for the room")
        lab.settle()
        XCTAssertTrue(ana.match.relayHosting)
        XCTAssertEqual(names(ana), ["Ana"])
        XCTAssertEqual(ana.shared, [ana.match.hostCode])
        XCTAssertFalse(ana.match.canStart, "alone")
    }

    func testC2_SharingAgainKeepsTheCode() {
        let ana = lab.team("Ana")[0]
        let code = ana.match.hostCode
        ana.match.matchmaker.shareCode()
        ana.match.matchmaker.createGame()
        lab.settle()
        XCTAssertEqual(ana.match.hostCode, code)
        XCTAssertEqual(ana.shared, [code])
    }

    func testC3_ACodeSomeoneElseHoldsIsSwappedForAnother() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let bo = lab.team("Bo")[0]
        let (ana, cy) = (lab.phone("Ana"), lab.phone("Cy"))
        XCTAssertTrue(ana.match.beginOnlineHosting(code: bo.match.hostCode))
        ana.match.openRelayRoom(code: bo.match.hostCode!, fresh: true)
        ana.match.matchmaker.invite([person(cy)])
        await lab.settleAsync()
        XCTAssertNotEqual(ana.match.hostCode, bo.match.hostCode)
        XCTAssertTrue(ana.match.relayHosting)
        XCTAssertNil(ana.match.problem)
        XCTAssertEqual(cy.invited.count + ana.invited.count, 1)
        XCTAssertEqual(ana.invited.first?.code, ana.match.hostCode, "asked with the new code")
    }

    func testC4_CreatingOfflineSaysWhy() {
        let ana = lab.phone("Ana")
        ana.isOffline = true
        ana.match.matchmaker.createGame()
        lab.settle()
        XCTAssertTrue(refusal(ana).contains("internet"), refusal(ana))
        XCTAssertNil(ana.match.hostCode)
        // Try Again, with signal.
        ana.isOffline = false
        ana.match.matchmaker.createGame()
        lab.settle()
        XCTAssertTrue(ana.match.relayHosting)
        XCTAssertNil(ana.match.problem)
    }

    func testC5_ASuspendedPlayerAndOneWithoutAProfileCantHostOrJoin() {
        let captain = lab.team("Ana")[0]
        for (error, text) in [("suspended", "suspended"), ("noProfile", "profile")] {
            let bo = lab.phone("Bo")
            bo.refusal = error
            lab.join(bo, captain)
            XCTAssertTrue(refusal(bo).contains(text), refusal(bo))
            bo.match.matchmaker.createGame()
            lab.settle()
            XCTAssertTrue(refusal(bo).contains(text), refusal(bo))
            XCTAssertFalse(bo.match.relayHosting)
        }
        XCTAssertEqual(names(captain), ["Ana"])
    }

    func testC6_MyOwnCodeMakesMeCaptainAgain() {
        let ana = lab.team("Ana")[0]
        let code = ana.match.hostCode!
        ana.match.leave()
        lab.settle()
        ana.match.matchmaker.join(code: code)
        lab.settle()
        XCTAssertTrue(ana.match.isHost)
        XCTAssertEqual(ana.match.hostCode, code)
        let bo = lab.phone("Bo")
        lab.join(bo, ana)
        assertSame([ana, bo])
    }

    // MARK: - Join

    func testJ1_JoiningWithACodeShowsBothOnBothPhones() {
        let team = lab.team("Ana", "Bo")
        XCTAssertEqual(team[1].match.phase, .guestLobby)
        XCTAssertEqual(names(team[1]), ["Ana", "Bo"])
        XCTAssertEqual(team[1].match.hostName, "Ana")
        XCTAssertFalse(team[1].match.isReady, "taps Ready themselves")
        assertSame(team)
    }

    func testJ2_AWrongCodeSaysSoAndGoesBack() {
        let bo = lab.phone("Bo")
        bo.match.matchmaker.join(code: "abc-234")
        lab.settle()
        XCTAssertTrue(refusal(bo).contains("ABC-234"), refusal(bo))
        XCTAssertEqual(bo.match.phase, .idle)
        XCTAssertFalse(bo.match.isOnlineGame)
    }

    func testJ3_AFifthPlayerIsToldTheGameIsFull() {
        let team = lab.team("Ana", "Bo", "Cy", "Dee")
        let eve = lab.phone("Eve")
        lab.join(eve, team[0])
        XCTAssertTrue(refusal(eve).contains("full"), refusal(eve))
        XCTAssertEqual(names(team[0]).count, 4)
        assertSame(team)
    }

    func testJ4_AGameThatStartedTakesNoOne() {
        let team = lab.team("Ana", "Bo")
        lab.start(team)
        let cy = lab.phone("Cy")
        lab.join(cy, team[0])
        XCTAssertTrue(refusal(cy).contains("started"), refusal(cy))
        XCTAssertEqual(cy.match.phase, .idle)
        XCTAssertEqual(team[0].match.opponents.count, 1)
        // Their leaving doesn't touch the match.
        lab.advance(7)
        XCTAssertEqual(team.map(\.match.phase), [.playing, .playing])
    }

    func testJ5_JoiningOfflineSaysWhy() {
        let bo = lab.phone("Bo")
        bo.isOffline = true
        bo.match.matchmaker.join(code: "ABC234")
        lab.settle()
        XCTAssertTrue(refusal(bo).contains("internet"), refusal(bo))
        XCTAssertEqual(bo.match.phase, .idle)
    }

    func testJ6_ABlockedPlayerCantJoinAndIsntToldWhy() {
        let ana = lab.team("Ana")[0]
        let bo = lab.phone("Bo")
        ana.blocked = [bo.profile]
        lab.join(bo, ana)
        XCTAssertTrue(refusal(bo).hasPrefix("Couldn't join"), refusal(bo))
        XCTAssertFalse(refusal(bo).lowercased().contains("block"))
        XCTAssertEqual(names(ana), ["Ana"])
    }

    func testJ7_ComingBackBeforeTheOldConnectionDropsIsStillOnePlayer() {
        let team = lab.team("Ana", "Bo")
        // Bo's signal goes; they leave and enter the code again before Ana's phone notices.
        lab.goSilent(team[1])
        team[1].match.leave()
        lab.join(team[1], team[0])
        XCTAssertEqual(names(team[0]), ["Ana", "Bo"])
        assertSame(team)
        lab.advance(8)
        XCTAssertEqual(names(team[0]), ["Ana", "Bo"], "the old connection times out alone")
        assertSame(team)
    }

    func testJ8_JoiningAnotherGameLeavesThisOne() {
        let first = lab.team("Ana", "Bo")
        let cy = lab.phone("Cy")
        cy.match.matchmaker.createGame()
        lab.settle()
        lab.join(first[1], cy)
        XCTAssertEqual(names(cy), ["Cy", "Bo"])
        XCTAssertEqual(names(first[0]), ["Ana"])
    }

    func testJ9_AnInviteLinkShowsACardThenJoins() {
        let ana = lab.team("Ana")[0]
        let bo = lab.phone("Bo")
        let link = OnlineMatchmaker.inviteLink(ana.match.hostCode!, from: "Ana")
        bo.match.openInviteLink(link)
        XCTAssertEqual(bo.match.linkInvite?.code, ana.match.hostCode)
        bo.match.dismissLinkInvite()
        XCTAssertNil(bo.match.linkInvite)
        XCTAssertEqual(bo.match.phase, .idle)
        bo.match.openInviteLink(link)
        bo.match.joinLinkedGame()
        lab.settle()
        assertSame([ana, bo])
        XCTAssertEqual(names(bo), ["Ana", "Bo"])
    }

    // MARK: - Invite

    func testI1_PlusMakesTheGameAndInvitesOnceTheRoomIsOpen() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let (ana, bo) = (lab.phone("Ana"), lab.phone("Bo"))
        ana.match.matchmaker.invite([person(bo)])
        XCTAssertEqual(waiting(ana), ["Bo"], "listed straight away")
        XCTAssertTrue(ana.invited.isEmpty)
        await lab.settleAsync()
        XCTAssertEqual(ana.invited.map(\.id), [bo.profile])
        XCTAssertEqual(ana.invited.first?.code, ana.match.hostCode)
        XCTAssertEqual(ana.shared, [], "no share sheet")
        lab.join(bo, ana)
        XCTAssertEqual(waiting(ana), [])
        assertSame([ana, bo])
    }

    func testI2_SeveralPlusesBeforeTheRoomIsOpenAllGoOut() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let phones = ["Ana", "Bo", "Cy", "Dee"].map(lab.phone)
        for friend in phones.dropFirst() { phones[0].match.matchmaker.invite([person(friend)]) }
        XCTAssertEqual(phones[0].match.openSeats, 0)
        await lab.settleAsync()
        XCTAssertEqual(Set(phones[0].invited.map(\.id)), Set(phones.dropFirst().map(\.profile)))
    }

    func testI3_ATeamMemberInvitesAndEveryoneSeesIt() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let team = lab.team("Ana", "Bo", "Cy")
        let dee = lab.phone("Dee")
        team[1].match.matchmaker.invite([person(dee)])
        await lab.settleAsync()
        XCTAssertEqual(team[1].invited.first?.code, team[0].match.hostCode)
        XCTAssertEqual(team.map(waiting), [["Dee"], ["Dee"], ["Dee"]])
        lab.join(dee, team[0])
        XCTAssertEqual(names(team[2]), ["Ana", "Bo", "Cy", "Dee"])
        assertSame(team + [dee])
        XCTAssertEqual(team[1].takenBack.filter { $0 != dee.profile }, [])
    }

    func testI4_TheCaptainTakesOffSomeoneATeamMemberInvited() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let team = lab.team("Ana", "Bo")
        let cy = lab.phone("Cy")
        team[1].match.matchmaker.invite([person(cy)])
        await lab.settleAsync()
        team[0].match.stopWaiting(for: team[0].match.waitingFriends[0])
        lab.settle()
        XCTAssertEqual(team.map(waiting), [[], []])
        XCTAssertEqual(team[1].takenBack, [cy.profile], "the one who sent it takes it back")
    }

    func testI5_AnInviteThatDoesntSendComesOffTheList() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        for isCaptain in [true, false] {
            let team = lab.team("Ana", "Bo")
            let sender = team[isCaptain ? 0 : 1]
            sender.inviteError = PlayerIdentity.Failure.offline
            sender.match.matchmaker.invite([person(lab.phone("Cy"))])
            await lab.settleAsync()
            XCTAssertEqual(team.map(waiting), [[], []])
            XCTAssertTrue(sender.match.friendsNote?.contains("Couldn't send") == true)
            XCTAssertEqual(sender.shared, [])
        }
    }

    func testI6_AnOlderServerOpensTheShareSheetInstead() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let ana = lab.phone("Ana")
        ana.inviteError = PlayerIdentity.Failure.refused("not found")
        ana.match.matchmaker.invite([person(lab.phone("Bo"))])
        await lab.settleAsync()
        XCTAssertEqual(ana.shared, [ana.match.hostCode])
        XCTAssertEqual(waiting(ana), [])
    }

    func testI7_InvitesLastFiveMinutesOnEveryPhone() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let team = lab.team("Ana", "Bo")
        let (cy, dee) = (lab.phone("Cy"), lab.phone("Dee"))
        team[0].match.matchmaker.invite([person(cy)])
        team[1].match.matchmaker.invite([person(dee)])
        await lab.settleAsync()
        lab.advance(240, step: 1)
        XCTAssertEqual(team.map { waiting($0).count }, [2, 2])
        // Cy asked again: five more minutes.
        team[0].match.matchmaker.invite([person(cy)])
        await lab.settleAsync()
        lab.advance(70, step: 1)
        XCTAssertEqual(team.map(waiting), [["Cy"], ["Cy"]])
        lab.advance(240, step: 1)
        XCTAssertEqual(team.map(waiting), [[], []])
    }

    private func status(_ phone: MatchLab.Phone) -> [InviteStatus] { phone.match.waitingFriends.map(\.status) }

    /// The relay tells `phone` how `friend`, whom it asked, stands.
    private func tell(_ phone: MatchLab.Phone, _ friend: MatchLab.Phone, _ status: String, code: String? = nil) {
        phone.match.heard([.init(id: friend.profile, code: code ?? phone.match.hostCode ?? phone.match.joinCode ?? "", status: status)])
        lab.settle()
    }

    func testS1_EveryoneSeesHowAnInvitedPlayerStands() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        for sender in [0, 1] {
            let team = lab.team("Ana", "Bo", "Cy")
            let dee = lab.phone("Dee")
            team[sender].match.matchmaker.invite([person(dee)])
            await lab.settleAsync()
            XCTAssertEqual(team.map(status), [[.invited], [.invited], [.invited]])
            for new in [InviteStatus.offline, .playing, .team, .invited] {
                tell(team[sender], dee, new.rawValue)
                XCTAssertEqual(team.map(status), [[new], [new], [new]])
            }
            // About another game, from a later version, or from one who didn't ask them.
            tell(team[sender], dee, "playing", code: "ZZZ999")
            tell(team[sender], dee, "asleep")
            tell(team[2], dee, "playing")
            XCTAssertEqual(team.map(status), [[.invited], [.invited], [.invited]])
        }
    }

    func testS2_DeclinedShowsThenMakesRoom() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        for sender in [0, 1] {
            let team = lab.team("Ana", "Bo")
            let cy = lab.phone("Cy")
            team[sender].match.matchmaker.invite([person(cy)])
            await lab.settleAsync()
            tell(team[sender], cy, "declined")
            XCTAssertEqual(team.map(status), [[.declined], [.declined]])
            lab.advance(6)
            XCTAssertEqual(team.map(waiting), [[], []])
            XCTAssertTrue(team[sender].takenBack.contains(cy.profile))
            // Asked again, the old no doesn't count.
            team[sender].match.matchmaker.invite([person(cy)])
            await lab.settleAsync()
            lab.advance(6)
            XCTAssertEqual(team.map(status), [[.invited], [.invited]])
        }
    }

    func testS3_AnInviteWaitsForAGameToEnd() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        for sender in [0, 1] {
            let team = lab.team("Ana", "Bo")
            let cy = lab.phone("Cy")
            team[sender].match.matchmaker.invite([person(cy)])
            await lab.settleAsync()
            tell(team[sender], cy, "playing")
            lab.advance(8 * 60, step: 1)
            XCTAssertEqual(team.map(status), [[.playing], [.playing]])
            tell(team[sender], cy, "invited")
            lab.advance(4 * 60, step: 1)
            XCTAssertEqual(team.map(status), [[.invited], [.invited]], "the whole five minutes again")
            lab.advance(2 * 60, step: 1)
            XCTAssertEqual(team.map(waiting), [[], []])
        }
    }

    func testS4_ButNotForever() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let ana = lab.phone("Ana"), bo = lab.phone("Bo")
        ana.match.matchmaker.invite([person(bo)])
        await lab.settleAsync()
        tell(ana, bo, "team")
        lab.advance(29 * 60, step: 1)
        XCTAssertEqual(status(ana), [.team])
        lab.advance(3 * 60, step: 1)
        XCTAssertEqual(waiting(ana), [])
        XCTAssertEqual(ana.takenBack, [bo.profile])
    }

    func testS5_TheWordCanComeBeforeTheCaptainsList() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let team = lab.team("Ana", "Bo")
        let cy = lab.phone("Cy")
        team[1].match.matchmaker.invite([person(cy)])
        for _ in 0..<4 { await Task.yield() }
        tell(team[1], cy, "playing")
        await lab.settleAsync()
        XCTAssertEqual(team.map(status), [[.playing], [.playing]])
    }

    func testI8_InvitedPlayersHoldTheirPlaces() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let team = lab.team("Ana", "Bo")
        let more = ["Cy", "Dee", "Eve"].map(lab.phone)
        team[0].match.matchmaker.invite([person(more[0]), person(more[1])])
        await lab.settleAsync()
        XCTAssertEqual(team.map(\.match.openSeats), [0, 0])
        // One too many from a team member at the same moment: not listed, and the invite goes.
        team[1].match.matchmaker.invite([person(more[2])])
        await lab.settleAsync()
        XCTAssertEqual(team.map(waiting), [["Cy", "Dee"], ["Cy", "Dee"]])
        XCTAssertEqual(team[1].takenBack, [more[2].profile])
    }

    func testI9_StartingOrLeavingTakesBackUnansweredInvites() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        for starts in [true, false] {
            let team = lab.team("Ana", "Bo")
            let (cy, dee) = (lab.phone("Cy"), lab.phone("Dee"))
            team[0].match.matchmaker.invite([person(cy)])
            team[1].match.matchmaker.invite([person(dee)])
            await lab.settleAsync()
            if starts { lab.start(team) } else { team[0].match.leave(); lab.settle() }
            XCTAssertTrue(team[0].takenBack.contains(cy.profile), "starts: \(starts)")
            XCTAssertTrue(team[1].takenBack.contains(dee.profile), "starts: \(starts)")
            XCTAssertEqual(team.map(waiting), [[], []])
        }
    }

    func testI10_ATeamMemberWhoLeavesTakesTheirInvitesAlong() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        let team = lab.team("Ana", "Bo")
        let cy = lab.phone("Cy")
        team[1].match.matchmaker.invite([person(cy)])
        await lab.settleAsync()
        team[1].match.leave()
        lab.settle()
        XCTAssertEqual(team[1].takenBack, [cy.profile])
        XCTAssertEqual(waiting(team[0]), [])
    }

    // MARK: - Ready, game and start

    func testR1_StartWaitsForEveryone() {
        let team = lab.team("Ana", "Bo", "Cy")
        XCTAssertFalse(team[0].match.canStart)
        team[1].match.toggleReady()
        lab.settle()
        XCTAssertEqual(team[0].match.notReady.map(\.name), ["Cy"])
        assertSame(team)
        team[0].match.startNow()
        lab.settle()
        XCTAssertEqual(team[0].match.phase, .hostLobby, "not yet")
        team[2].match.toggleReady()
        lab.settle()
        XCTAssertTrue(team[0].match.canStart)
        // Not ready after all.
        team[1].match.toggleReady()
        lab.settle()
        XCTAssertFalse(team[0].match.canStart)
        assertSame(team)
    }

    func testR2_OnlyTheCaptainPicksTheGameAndEveryoneSeesIt() {
        let team = lab.team("Ana", "Bo")
        for mode in MatchMode.allCases {
            team[0].match.setMode(mode)
            lab.settle()
            XCTAssertEqual(team[1].match.mode, mode)
        }
        team[1].match.setMode(.survive)
        lab.settle()
        XCTAssertEqual(team.map(\.match.mode), [.tagTeam, .tagTeam])
        XCTAssertFalse(team[1].match.canPickGame)
    }

    func testR3_TeamGamesNeedTheirNumberOfPlayers() {
        let names = ["Ana", "Bo", "Cy", "Dee"]
        for count in 2...4 {
            lab = MatchLab()
            let team = names.prefix(count).map(lab.phone)
            team[0].match.matchmaker.createGame()
            lab.settle()
            for guest in team.dropFirst() { lab.join(guest, team[0]); guest.match.toggleReady() }
            lab.settle()
            for mode in MatchMode.allCases {
                team[0].match.setMode(mode)
                XCTAssertEqual(team[0].match.canStart, mode.requiredPlayers.map { $0 == count } ?? true, "\(mode) with \(count)")
            }
        }
    }

    func testR4_EveryoneStartsTheSameMatch() throws {
        for mode in MatchMode.allCases {
            lab = MatchLab()
            let names = ["Ana", "Bo", "Cy", "Dee"].prefix(mode.requiredPlayers ?? 4)
            let team = names.map(lab.phone)
            team[0].match.matchmaker.createGame()
            lab.settle()
            for guest in team.dropFirst() { lab.join(guest, team[0]) }
            lab.start(team, mode)
            for phone in team {
                XCTAssertEqual(phone.match.phase, .playing, "\(mode) \(phone.name)")
                XCTAssertEqual(phone.match.mode, mode)
                XCTAssertEqual(phone.match.opponents.map(\.name), names.filter { $0 != phone.name })
                // Everyone has the same colour on every phone.
                for opponent in phone.match.opponents { XCTAssertEqual(opponent.colorIndex, names.firstIndex(of: opponent.name)) }
            }
            let seeds = team.dropFirst().map { $0.heard.compactMap { if case let .start(seed, _, _, _, _) = $0 { seed } else { nil } } }
            XCTAssertEqual(Set(seeds).count, 1)
            XCTAssertEqual(seeds[0].count, 1)
        }
    }

    // MARK: - Leaving

    func testL1_HomeShowsNoTeamOnceTheOtherPlayerIsRemoved() {
        let team = lab.team("Ana", "Bo")
        XCTAssertEqual(team.map(\.match.teamSize), [2, 2])
        team[0].match.remove(team[0].match.members[1])
        lab.settle()
        XCTAssertTrue(team[0].match.isInOnlineTeam, "the game stays open, with its code")
        XCTAssertEqual(team.map(\.match.teamSize), [0, 0])
        lab.join(team[1], team[0])
        XCTAssertEqual(team.map(\.match.teamSize), [2, 2])
    }

    func testL1_TheCaptainRemovesAPlayerWhoIsToldAndCanComeBack() {
        let team = lab.team("Ana", "Bo", "Cy")
        XCTAssertFalse(team[1].match.canRemovePlayers)
        team[1].match.remove(team[1].match.members[2])
        lab.settle()
        XCTAssertEqual(names(team[0]).count, 3, "only the captain can")
        team[0].match.remove(team[0].match.members[1])
        lab.settle()
        XCTAssertEqual(names(team[2]), ["Ana", "Cy"])
        XCTAssertEqual(refusal(team[1]), "Ana removed you from the team.")
        XCTAssertEqual(team[1].match.phase, .idle)
        lab.join(team[1], team[0])
        XCTAssertEqual(names(team[2]), ["Ana", "Cy", "Bo"])
        XCTAssertNil(team[1].match.problem)
        assertSame(team)
    }

    func testL2_AGuestLeavingComesOffEveryPhone() {
        let team = lab.team("Ana", "Bo", "Cy")
        team[1].match.toggleReady()
        lab.settle()
        team[1].match.leave()
        lab.settle()
        XCTAssertEqual(names(team[2]), ["Ana", "Cy"])
        XCTAssertEqual(team[0].match.readyIDs, [])
        XCTAssertEqual(team[1].match.phase, .idle)
        XCTAssertFalse(team[1].match.isOnlineGame)
        assertSame([team[0], team[2]])
    }

    func testL3_TheCaptainLeavingEndsTheGameForEveryone() {
        let team = lab.team("Ana", "Bo", "Cy")
        let code = team[0].match.hostCode!
        team[0].match.leave()
        lab.settle()
        for phone in team.dropFirst() {
            XCTAssertEqual(phone.match.problem, .hostLeft)
            XCTAssertEqual(phone.match.phase, .idle)
            XCTAssertEqual(names(phone), [])
        }
        team[1].match.matchmaker.join(code: code)
        lab.settle()
        XCTAssertTrue(refusal(team[1]).contains("No game with code"))
    }

    func testL4_AGuestWithNoSignalShowsThenGoesAfterFiveSeconds() {
        let team = lab.team("Ana", "Bo")
        lab.goSilent(team[1])
        lab.advance(3)
        XCTAssertTrue(team[0].match.reconnecting)
        XCTAssertEqual(names(team[0]).count, 2)
        lab.advance(3)
        XCTAssertEqual(names(team[0]), ["Ana"])
        XCTAssertFalse(team[0].match.reconnecting)
        XCTAssertEqual(team[1].match.problem, .hostLeft)
    }

    func testL5_AGuestWhoseConnectionBreaksCanUseTheCodeAgain() {
        let team = lab.team("Ana", "Bo")
        lab.cut(team[1])
        XCTAssertEqual(names(team[0]), ["Ana"])
        lab.join(team[1], team[0])
        assertSame(team)
    }

    func testL6_TheCaptainsRoomOpensAgainWithTheSameCode() {
        let team = lab.team("Ana", "Bo")
        let code = team[0].match.hostCode
        lab.cut(team[0])
        XCTAssertFalse(team[0].match.relayHosting)
        lab.advance(2)
        XCTAssertTrue(team[0].match.relayHosting)
        XCTAssertEqual(team[0].match.hostCode, code)
        XCTAssertEqual(names(team[0]), ["Ana"])
        lab.join(team[1], team[0])
        assertSame(team)
    }

    func testL7_LeavingWhileJoiningIsQuiet() {
        let ana = lab.team("Ana")[0]
        let bo = lab.phone("Bo")
        bo.match.matchmaker.join(code: ana.match.hostCode!)
        bo.match.leave()
        lab.settle()
        lab.advance(6)
        XCTAssertEqual(names(ana), ["Ana"])
        XCTAssertEqual(bo.match.phase, .idle)
        XCTAssertNil(bo.match.problem)
    }

    func testL8_BlockingSomeoneInTheTeamPartsUs() {
        let team = lab.team("Ana", "Bo", "Cy")
        // The captain: they go.
        team[0].match.partWays(with: team[1].profile)
        lab.settle()
        XCTAssertEqual(names(team[2]), ["Ana", "Cy"])
        XCTAssertNotEqual(team[1].match.phase, .guestLobby)
        // Anyone else: we go.
        team[2].match.partWays(with: team[0].profile)
        lab.settle()
        XCTAssertEqual(names(team[0]), ["Ana"])
        XCTAssertEqual(team[2].match.phase, .idle)
    }

    // MARK: - Anything, in any order

    func testX1_RandomLobbiesStayTheSameOnEveryPhone() async {
        continueAfterFailure = true // stopping an async test hangs XCTest
        var random = SeededRandom(seed: 42)
        for round in 0..<40 {
            lab = MatchLab()
            let phones = ["Ana", "Bo", "Cy", "Dee", "Eve"].map(lab.phone)
            let captain = phones[0]
            captain.match.matchmaker.createGame()
            lab.settle()
            var steps: [String] = []
            for _ in 0..<40 {
                let phone = phones[Int.random(in: 1..<5, using: &random)]
                let isIn = phone.match.phase == .guestLobby
                let what = Int.random(in: 0..<9, using: &random)
                steps.append("\(phone.name)\(what)")
                switch what {
                case 0, 1: if !isIn { lab.join(phone, captain) }
                case 2: if isIn { phone.match.toggleReady() }
                case 3: if isIn { phone.match.leave() }
                case 4: if let member = captain.match.members.dropFirst().randomElement(using: &random) { captain.match.remove(member) }
                case 5: captain.match.setMode(MatchMode.allCases.randomElement(using: &random)!)
                case 6: lab.cut(phone)
                case 7:
                    let inviter = isIn ? phone : captain
                    if inviter.match.openSeats > 0 { inviter.match.matchmaker.invite([person(phones.randomElement(using: &random)!)]) }
                default: lab.goSilent(phone); phone.match.leave()
                }
                await lab.settleAsync()
                lab.advance(1)
            }
            lab.advance(8)
            let inside = phones.dropFirst().filter { $0.match.phase == .guestLobby }
            let ids = captain.match.members.map(\.id)
            let story = "round \(round): \(steps.joined(separator: " "))"
            XCTAssertEqual(Set(ids).count, ids.count, "someone twice, \(story)")
            XCTAssertLessThanOrEqual(ids.count, 4, story)
            XCTAssertEqual(Set(ids), Set(inside.map(\.match.myID) + [captain.match.myID]), story)
            for phone in inside {
                XCTAssertEqual(phone.match.members.map(\.id), ids, story)
                XCTAssertEqual(phone.match.readyIDs, captain.match.readyIDs, story)
                XCTAssertEqual(phone.match.mode, captain.match.mode, story)
                XCTAssertEqual(phone.match.waitingFriends.map(\.id), captain.match.waitingFriends.map(\.id), story)
            }
        }
    }
}

struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
