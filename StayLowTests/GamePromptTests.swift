import XCTest
@testable import Stay_Low

/// The game's own prompts: what they say about gems.
final class GamePromptTests: XCTestCase {
    func testGemsLeftAfterBuying() {
        XCTAssertEqual(GamePrompt.left(have: 64, price: 30), 34)
        XCTAssertEqual(GamePrompt.left(have: 30, price: 30), 0)
        // The key is off before this can be asked; the card still never shows less than nothing.
        XCTAssertEqual(GamePrompt.left(have: 10, price: 30), 0)
    }

    func testPriceIsSpokenWithItsKey() {
        XCTAssertEqual(GamePrompt.Choice("Buy", role: .main, gems: 30).spoken, "Buy for 30 gems")
        XCTAssertEqual(GamePrompt.Choice("Use", gems: 1).spoken, "Use for 1 gem")
        XCTAssertEqual(GamePrompt.Choice("Cancel").spoken, "Cancel")
    }

    func testANoteHasOneKeyThatCloses() {
        var closed = false
        let note = GamePrompt.note("Game Center", "Couldn't open Game Center right now.") { closed = true }
        XCTAssertEqual(note.choices.map(\.title), ["OK"])
        note.choices[0].action()
        XCTAssertTrue(closed)
    }

    func testEveryReportReasonHasASymbol() {
        XCTAssertEqual(Set(PlayerProfile.ReportReason.allCases.map(\.symbol)).count, PlayerProfile.ReportReason.allCases.count)
    }
}
