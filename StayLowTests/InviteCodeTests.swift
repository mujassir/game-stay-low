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

    /// The relay (Server/relay, ROOM_CODE) accepts exactly these codes.
    func testCodesMatchTheRelaysRoomCodes() throws {
        let relayPattern = try NSRegularExpression(pattern: "^[ABCDEFGHJKMNPQRSTUVWXYZ]{3}[2-9]{3}$")
        for _ in 0..<200 {
            let code = OnlineMatchmaker.makeCode()
            XCTAssertEqual(relayPattern.numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code)), 1, code)
        }
    }

    func testRoomURLsUseWebSocketsAndTheRole() {
        let url = RelayConfig.roomURL(code: "UYU234", role: .guest, member: "1A2B3C4D")
        XCTAssertTrue(url.scheme == "wss" || url.scheme == "ws", url.absoluteString)
        XCTAssertTrue(url.path.hasSuffix("/v1/rooms/UYU234"), url.absoluteString)
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems, [URLQueryItem(name: "role", value: "guest"), URLQueryItem(name: "member", value: "1A2B3C4D"), URLQueryItem(name: "copies", value: "1")])
    }

    func testInviteLinksCarryTheCodeAndTheCaptain() throws {
        let link = OnlineMatchmaker.inviteLink("UYU234", from: "Alpha Team")
        XCTAssertEqual(link.absoluteString, "https://staylow.io/join/?code=UYU-234&from=Alpha%20Team")
        let invite = try XCTUnwrap(OnlineMatchmaker.invite(in: link))
        XCTAssertEqual(invite.code, "UYU234")
        XCTAssertEqual(invite.from, "Alpha Team")
        let app = try XCTUnwrap(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "staylow://join?code=uyu-234"))))
        XCTAssertEqual(app.code, "UYU234")
        XCTAssertNil(app.from)
    }

    func testLinksFromOlderVersionsStillOpen() throws {
        let invite = try XCTUnwrap(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "https://mujassir.com/staylow/join/?code=UYU-234&from=Alpha%20Team"))))
        XCTAssertEqual(invite.code, "UYU234")
        XCTAssertEqual(invite.from, "Alpha Team")
    }

    func testOtherLinksAreIgnored() throws {
        for other in ["https://staylow.io/?code=UYU-234", "https://staylow.io/joined?code=UYU-234", "https://staylow.io.example.com/join/?code=UYU-234"] {
            XCTAssertNil(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: other))), other)
        }
        XCTAssertNil(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "https://mujassir.com/staylow/?code=UYU-234"))))
        XCTAssertNil(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "https://example.com/staylow/join/?code=UYU-234"))))
        XCTAssertNil(OnlineMatchmaker.invite(in: try XCTUnwrap(URL(string: "staylow://join?code=ABC"))))
    }

    func testTheDashComesByItself() {
        var field = ""
        func type(_ text: String) -> String {
            for character in text {
                let next = OnlineMatchmaker.typing(field + String(character), before: field)
                field = next
            }
            return field
        }
        XCTAssertEqual(type("uy"), "UY")
        XCTAssertEqual(type("u"), "UYU-")
        XCTAssertEqual(type("-"), "UYU-", "typed as well")
        XCTAssertEqual(type("2345"), "UYU-234", "no more than a code")
        // Backspace, over the dash too.
        XCTAssertEqual(OnlineMatchmaker.typing("UYU-", before: "UYU-2"), "UYU")
        XCTAssertEqual(OnlineMatchmaker.typing("UY", before: "UYU"), "UY")
        XCTAssertEqual(OnlineMatchmaker.typing("UYU2", before: "UYU"), "UYU-2")
        XCTAssertEqual(OnlineMatchmaker.typing("uyu234", before: ""), "UYU-234", "pasted")
    }
}
