import Combine
import XCTest
@testable import Stay_Low

@MainActor
final class GameSessionPublishTests: XCTestCase {
    /// Unchanged values must not redraw the menus: an open "…" menu loses taps when they do.
    func testPublishOnlyRedrawsForNewValues() {
        let session = GameSession()
        session.publish(\.score, 5)
        var redraws = 0
        let watch = session.objectWillChange.sink { redraws += 1 }

        session.publish(\.score, 5)
        session.publish(\.state, session.state)
        session.publish(\.mapLevel, nil)
        XCTAssertEqual(redraws, 0)

        session.publish(\.score, 6)
        XCTAssertEqual(redraws, 1)
        XCTAssertEqual(session.score, 6)
        watch.cancel()
    }
}
