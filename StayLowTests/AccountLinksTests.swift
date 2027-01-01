import XCTest
@testable import Stay_Low

@MainActor
final class AccountLinksTests: XCTestCase {
    private func reply(_ json: String) throws -> AccountLinks.Reply {
        try JSONDecoder().decode(AccountLinks.Reply.self, from: Data(json.utf8))
    }

    func testALinkedAnswerIsLinked() throws {
        let linked = try reply(#"{"linked":true,"links":[{"provider":"apple","since":1700000000000}],"methods":["gamecenter","apple"]}"#)
        XCTAssertEqual(AccountLinks.outcome(of: linked, for: .apple), .linked)
        XCTAssertEqual(linked.links?.first?.date, Date(timeIntervalSince1970: 1_700_000_000))
    }

    func testAnAccountOnAnotherProfileAsksThePlayer() throws {
        let other = try reply(#"{"linked":false,"found":{"id":"7KQM2X","name":"Ann","avatar":null,"friends":14},"mine":{"id":"HAF648","name":"Bo","avatar":"fox","friends":2,"goes":true},"ticket":"l1.abc"}"#)
        guard case let .conflict(conflict) = AccountLinks.outcome(of: other, for: .gamecenter) else { return XCTFail("no conflict") }
        XCTAssertEqual(conflict.provider, .gamecenter)
        XCTAssertEqual(conflict.found, .init(id: "7KQM2X", name: "Ann", avatar: nil, friends: 14))
        XCTAssertEqual(conflict.mine, .init(id: "HAF648", name: "Bo", avatar: "fox", friends: 2, goes: true))
        XCTAssertEqual(conflict.ticket, "l1.abc")
    }

    func testOnlyANamelessProfileWithNobodyMayBeThrownAway() {
        let blank = PlayerProfile.Me(id: "BLANK2", name: "Player", findable: false)
        XCTAssertTrue(AccountLinks.isBlank(blank, links: 0, friends: 0))
        XCTAssertFalse(AccountLinks.isBlank(blank, links: 1, friends: 0))
        XCTAssertFalse(AccountLinks.isBlank(blank, links: 0, friends: 1))
        XCTAssertFalse(AccountLinks.isBlank(.init(id: "BLANK2", name: "Ann", findable: false), links: 0, friends: 0))
        XCTAssertFalse(AccountLinks.isBlank(.init(id: "BLANK2", name: "Player", findable: true), links: 0, friends: 0))
    }

    func testAnAnswerWithoutATicketIsNoAnswer() throws {
        XCTAssertNil(AccountLinks.outcome(of: try reply(#"{"linked":false,"found":{"id":"7KQM2X","name":"Ann","friends":1}}"#), for: .email))
        XCTAssertNil(AccountLinks.outcome(of: try reply("{}"), for: .email))
    }

    func testTheAnswerAfterChoosingCarriesTheProfile() throws {
        let settled = try reply(#"{"linked":true,"profile":{"id":"7KQM2X","name":"Ann","findable":true,"avatar":null},"links":[],"methods":[],"leftOut":3}"#)
        XCTAssertEqual(settled.profile?.id, "7KQM2X")
        XCTAssertEqual(settled.leftOut, 3)
    }

    func testRowsAreWhatThisPhoneLinksThenWhatWasLinkedElsewhere() {
        let all = ["gamecenter", "apple", "playgames", "google", "email"]
        XCTAssertEqual(AccountLinks.rows(links: [], methods: all), [.gamecenter, .apple, .email, .google])
        XCTAssertEqual(AccountLinks.rows(links: ["google", "later"], methods: ["gamecenter", "apple"]), [.gamecenter, .apple, .google])
        XCTAssertEqual(AccountLinks.rows(links: ["email"], methods: []), [.email], "linked, though the relay stopped sending email")
        XCTAssertEqual(AccountLinks.rows(links: [], methods: []), [])
    }

    func testGameCenterLinksQuietlyOnlyOnceAndNeverAfterRemove() {
        func may(tried: Bool = false, signedIn: Bool = true, methods: [String] = ["gamecenter"], links: [String] = [], turnedOff: Bool = false) -> Bool {
            AccountLinks.mayLinkQuietly(tried: tried, signedIn: signedIn, methods: methods, links: links, turnedOff: turnedOff)
        }
        XCTAssertTrue(may())
        XCTAssertTrue(may(links: ["apple"]))
        XCTAssertFalse(may(tried: true))
        XCTAssertFalse(may(signedIn: false))
        XCTAssertFalse(may(methods: []), "an older relay")
        XCTAssertFalse(may(links: ["gamecenter"]))
        XCTAssertFalse(may(turnedOff: true), "the player removed it")
    }

    func testEmailAddressesAreCheckedBeforeAsking() {
        for good in ["a@b.co", "first.last+tag@mail.example.com"] { XCTAssertTrue(AccountLinks.looksLikeEmail(good), good) }
        for bad in ["", "a", "a@b", "@b.co", "a@.co", "a@b.", "a b@c.de", "a@b@c.de"] { XCTAssertFalse(AccountLinks.looksLikeEmail(bad), bad) }
    }

    func testUsingTheFoundProfileSaysWhatHappensToOurs() {
        let goes = AccountConflictView.useFoundWarning(.init(id: "HAF648", name: "Bo", friends: 2, goes: true))
        XCTAssertEqual(goes, "Bo (HAF-648) and its 2 friends will be deleted for good: nothing else leads to that profile.")
        let alone = AccountConflictView.useFoundWarning(.init(id: "HAF648", name: "Bo", friends: 0, goes: true))
        XCTAssertEqual(alone, "Bo (HAF-648) will be deleted for good: nothing else leads to that profile.")
        let stays = AccountConflictView.useFoundWarning(.init(id: "HAF648", name: "Bo", friends: 2, goes: false))
        XCTAssertTrue(stays.contains("stays"), stays)
    }

    func testTheLastWordNamesTheProfileAndFriendsLeftOut() {
        let me = PlayerProfile.Me(id: "7KQM2X", name: "Ann", findable: true)
        XCTAssertEqual(AccountConflictView.doneText(me, leftOut: 0), "You are Ann (7KQ-M2X) on this phone now.")
        XCTAssertEqual(AccountConflictView.doneText(me, leftOut: 1), "You are Ann (7KQ-M2X) on this phone now. 1 friend didn't fit on the list.")
    }

    func testAvatarGroupsStartClosedButTheFirstAndTheOneInUse() throws {
        XCTAssertEqual(AvatarCard.groupsOpenAtFirst(avatar: nil), ["3D"])
        let flat = try XCTUnwrap(PlayerAvatar.groups.first { $0.title == "2D" }?.avatars.first)
        XCTAssertEqual(AvatarCard.groupsOpenAtFirst(avatar: flat.id), ["3D", "2D"])
    }

    func testALinkSaysWhichAccountItIs() throws {
        let links = try JSONDecoder().decode([AccountLinks.Link].self, from: Data(#"[{"provider":"email","since":0,"label":"mu•••r@gmail.com"},{"provider":"apple","since":0,"label":null},{"provider":"gamecenter","since":0}]"#.utf8))
        XCTAssertEqual(links.map(\.shownLabel), ["mu•••r@gmail.com", nil, nil])
        XCTAssertTrue(links[0].linkedText.hasPrefix("Linked "))
    }

    func testGoogleSignInAsksForACodeOnlyThisSignInCanUse() throws {
        XCTAssertEqual(GoogleSignIn.redirect, "com.googleusercontent.apps.381802756791-9e4ck1l2cbmiutqqtvg34chj5ld5sc1s:/oauth2redirect")
        // The verifier and its challenge from RFC 7636, appendix B.
        let ask = GoogleSignIn.Ask(nonce: "relay.challenge", verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", state: "s1")
        let asked = Dictionary(uniqueKeysWithValues: try XCTUnwrap(URLComponents(url: ask.url, resolvingAgainstBaseURL: false)?.queryItems).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(asked["code_challenge"], "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        XCTAssertEqual(asked["nonce"], "relay.challenge")
        XCTAssertEqual(asked["scope"], "openid email profile")
        XCTAssertEqual(asked["response_type"], "code")

        let back = { URL(string: GoogleSignIn.redirect + "?" + $0)! }
        XCTAssertEqual(ask.code(in: back("state=s1&code=4/abc")), "4/abc")
        XCTAssertNil(ask.code(in: back("state=other&code=4/abc")), "an answer to another sign-in")
        XCTAssertNil(ask.code(in: back("state=s1&error=access_denied")))
        XCTAssertTrue(GoogleSignIn.wasDenied(back("state=s1&error=access_denied")))
        XCTAssertTrue(ask.trade("4/a+b").contains("code=4/a%2Bb"))
        XCTAssertNotEqual(GoogleSignIn.Ask.random(), GoogleSignIn.Ask.random())
    }

    func testTheGooglePhotoComesFromThisSignInAndFromGoogle() {
        let token = { (claims: String) in "e30." + GoogleSignIn.Ask.base64URL(Data(claims.utf8)) + ".c2ln" }
        let photo = { (picture: String) -> String? in GoogleSignIn.photoURL(in: token(#"{"nonce":"n1","picture":"\#(picture)"}"#), nonce: "n1")?.absoluteString }
        XCTAssertEqual(photo("https://lh3.googleusercontent.com/a/ACg8oc=s96-c"), "https://lh3.googleusercontent.com/a/ACg8oc=s512-c", "a larger one")
        XCTAssertEqual(photo("https://lh3.googleusercontent.com/a/ACg8oc"), "https://lh3.googleusercontent.com/a/ACg8oc")
        XCTAssertNil(photo("http://lh3.googleusercontent.com/a/ACg8oc"))
        XCTAssertNil(photo("https://example.com/googleusercontent.com"))
        XCTAssertNil(GoogleSignIn.photoURL(in: token(#"{"nonce":"other","picture":"https://lh3.googleusercontent.com/a/b"}"#), nonce: "n1"))
        XCTAssertNil(GoogleSignIn.photoURL(in: token(#"{"nonce":"n1"}"#), nonce: "n1"), "an account without one")
        XCTAssertNil(GoogleSignIn.photoURL(in: "nonsense", nonce: "n1"))
    }
}
