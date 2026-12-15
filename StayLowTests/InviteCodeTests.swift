import XCTest
@testable import Stay_Low

@MainActor
final class InviteCodeTests: XCTestCase {
    func testNewCodesAreThreeLettersThenThreeDigits() {
        for _ in 0..<200 {
            let code = OnlineMatchmaker.makeCode()
            XCTAssertTrue(OnlineMatchmaker.isValidCode(code), code)
            XCTAssertTrue(code.prefix(3).allSatisfy(\.isLetter), code)
            XCTAssertTrue(code.suffix(3).allSatisfy(\.isNumber), code)
            XCTAssertNil(code.rangeOfCharacter(from: CharacterSet(charactersIn: "01OIL")))
        }
    }

    func testTypedCodesAreCleanedUp() {
        XCTAssertEqual(OnlineMatchmaker.cleanCode(" uyu-234 "), "UYU234")
        XCTAssertEqual(OnlineMatchmaker.formatted("UYU234"), "UYU-234")
        XCTAssertFalse(OnlineMatchmaker.isValidCode("UY2345"))
        XCTAssertFalse(OnlineMatchmaker.isValidCode("UYU23"))
    }

    func testTheSameCodeAlwaysPicksTheSameGroup() {
        let group = OnlineMatchmaker.playerGroup(for: "UYU234")
        XCTAssertEqual(group, OnlineMatchmaker.playerGroup(for: "UYU234"))
        XCTAssertNotEqual(group, OnlineMatchmaker.playerGroup(for: "UYU235"))
        XCTAssertGreaterThan(group, 0)
    }

    func testInviteLinksCarryTheCodeAndTheCaptain() throws {
        let link = OnlineMatchmaker.inviteLink("UYU234", from: "Alpha Team")
        XCTAssertEqual(link.absoluteString, "https://mujassir.com/staylow/join/?code=UYU-234&from=Alpha%20Team")
        let invite = try XCTUnwrap(OnlineMatchmaker.invite(in: link))
        XCTAssertEqual(invite.code, "UYU234")
        XCTAssertEqual(invite.from, "Alpha Team")
        let app = try XCTUnwrap(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "staylow://join?code=uyu-234"))))
        XCTAssertEqual(app.code, "UYU234")
        XCTAssertNil(app.from)
    }

    func testOtherLinksAreIgnored() throws {
        XCTAssertNil(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "https://mujassir.com/staylow/?code=UYU-234"))))
        XCTAssertNil(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "https://example.com/staylow/join/?code=UYU-234"))))
        XCTAssertNil(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "staylow://join?code=ABC"))))
    }
}
