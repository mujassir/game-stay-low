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

    func testAStandInNameIsLeftOut() {
        XCTAssertNil(ShareCard(name: "Player", avatar: nil, result: .win(.survive)).name)
        XCTAssertNil(ShareCard(name: "Player4821", avatar: nil, result: .win(.survive)).name)
        XCTAssertNil(ShareCard(name: "SwiftFox48", avatar: nil, result: .win(.survive)).name)
        XCTAssertEqual(ShareCard(name: "Player4821", avatar: "cat", result: .win(.survive)).name, "Player4821")
        XCTAssertEqual(ShareCard(name: "SkyJumper", avatar: nil, result: .win(.survive)).name, "SkyJumper")
    }

    /// Each kind is drawn, and kept with the test's results for people to look at.
    func testEveryKindIsDrawn() throws {
        let cards = [
            ShareCard(name: "SkyJumper", avatar: "flatgamer", result: .score(14_700, level: 3, rings: 184, isNewBest: false)),
            ShareCard(name: "Captain Bounce The Third", avatar: "cat", result: .score(12_345_678, level: 104, rings: 2_612, isNewBest: true)),
            ShareCard(name: "Player", avatar: nil, result: .score(2_300, level: 1, rings: 12, isNewBest: false)),
            ShareCard(name: "Ana", avatar: nil, result: .win(.survive)),
            ShareCard(name: "SkyJumper", avatar: "toyking", result: .win(.tagTeam))
        ]
        for card in cards {
            let picture = try XCTUnwrap(card.picture())
            XCTAssertEqual(picture.size, ShareCard.size)
            let kept = XCTAttachment(image: picture)
            kept.lifetime = .keepAlways
            add(kept)
        }
    }
}
