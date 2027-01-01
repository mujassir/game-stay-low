import XCTest
@testable import Stay_Low

@MainActor
final class UpdateCheckerTests: XCTestCase {
    private let url = URL(string: "https://apps.apple.com/app/id6841689693")!

    func testNewerStoreVersionIsAvailable() {
        XCTAssertEqual(
            UpdateChecker.status(current: "1.3.0", latest: "1.3.1", url: url),
            .available(version: "1.3.1", url: url)
        )
    }

    func testComparesPartByPartNotAsStrings() {
        XCTAssertEqual(
            UpdateChecker.status(current: "1.9.0", latest: "1.10.0", url: url),
            .available(version: "1.10.0", url: url)
        )
    }

    func testSameOrOlderStoreVersionIsUpToDate() {
        XCTAssertEqual(UpdateChecker.status(current: "1.3.1", latest: "1.3.1", url: url), .upToDate)
        XCTAssertEqual(UpdateChecker.status(current: "1.3.1", latest: "1.3.0", url: url), .upToDate)
        XCTAssertEqual(UpdateChecker.status(current: "1.3", latest: "1.3.0", url: url), .upToDate)
    }

    func testMissingStoreLinkFallsBackToAppStoreID() {
        XCTAssertEqual(
            UpdateChecker.status(current: "1.3.0", latest: "1.4.0", url: nil),
            .available(version: "1.4.0", url: UpdateChecker.appStoreURL)
        )
    }

    func testRateRowShowsFromTheThirdDayOfPlay() {
        XCTAssertFalse(ReviewPrompt.showsRateRow(playDays: 0))
        XCTAssertFalse(ReviewPrompt.showsRateRow(playDays: 2))
        XCTAssertTrue(ReviewPrompt.showsRateRow(playDays: 3))
        XCTAssertEqual(UpdateChecker.writeReviewURL.absoluteString, "itms-apps://apps.apple.com/app/id6841689693?action=write-review")
    }
}
