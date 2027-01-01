import XCTest
@testable import Stay_Low

/// The same words as ShareTest on Android.
@MainActor
final class ShareTextTests: XCTestCase {
    func testScore() {
        let score = 12_450.formatted()
        XCTAssertEqual(
            ShareText.score(12_450, level: 8, isNewBest: false),
            "I scored \(score) in Stay Low and reached level 8! Can you beat it? https://staylow.io"
        )
        XCTAssertEqual(
            ShareText.score(12_450, level: 8, isNewBest: true),
            "New best in Stay Low: \(score), level 8! Can you beat it? https://staylow.io"
        )
    }

    func testWin() {
        XCTAssertEqual(ShareText.win(.survive), "I won a Classic match in Stay Low! Play me: https://staylow.io")
        XCTAssertEqual(ShareText.win(.tagTeam), "My team won a 2 v 2 match in Stay Low! Play me: https://staylow.io")
    }
}
