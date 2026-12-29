import XCTest
@testable import Stay_Low

/// Home's layout on every size of screen, and the game that plays itself behind it.
final class HomeTests: XCTestCase {
    private struct Screen {
        let name: String
        let width, height, safeTop, safeBottom: CGFloat
        var menuScale: CGFloat = 1

        func layout(showsBest: Bool = true) -> HomeLayout {
            HomeLayout(
                screen: CGSize(width: width, height: height), safeTop: safeTop, safeBottom: safeBottom,
                menuScale: menuScale, showsBest: showsBest
            )
        }
    }

    private let screens = [
        Screen(name: "zoomed iPhone SE", width: 320, height: 568, safeTop: 20, safeBottom: 0),
        Screen(name: "iPhone SE", width: 375, height: 667, safeTop: 20, safeBottom: 0),
        Screen(name: "iPhone 13 mini", width: 375, height: 812, safeTop: 50, safeBottom: 34),
        Screen(name: "iPhone 14", width: 390, height: 844, safeTop: 47, safeBottom: 34),
        Screen(name: "iPhone 17 Pro Max", width: 440, height: 956, safeTop: 62, safeBottom: 34),
        Screen(name: "iPad mini", width: 744, height: 1133, safeTop: 24, safeBottom: 20, menuScale: 744 / 640),
        Screen(name: "iPad 13-inch", width: 1032, height: 1376, safeTop: 24, safeBottom: 20, menuScale: 1376 / 860),
        Screen(name: "iPad 13-inch, landscape", width: 1376, height: 1032, safeTop: 24, safeBottom: 20, menuScale: 1032 / 860),
        Screen(name: "iPad, short window", width: 700, height: 500, safeTop: 24, safeBottom: 20)
    ]

    func testNothingOverlaps() {
        for screen in screens {
            for showsBest in [false, true] {
                let layout = screen.layout(showsBest: showsBest)
                let sideBottom = layout.sideTop + 3 * HomeLayout.sideHeight + 2 * layout.sideGap
                XCTAssertGreaterThanOrEqual(layout.playerTop * layout.scale, screen.safeTop - 0.01, screen.name)
                let bar = layout.playerTop + layout.ballSize - 2
                XCTAssertGreaterThanOrEqual(layout.titleTop, bar + HomeLayout.nameBar + HomeLayout.nameLip + 6 - 0.01, screen.name)
                XCTAssertGreaterThanOrEqual(layout.titleTop, layout.barTop + HomeLayout.settingsKey + 7, screen.name)
                // The name's widest bar keeps clear of the gems; Settings is narrower than they are.
                let pills = layout.menu.lowerBound + HomeLayout.margin + HomeLayout.pillWidth
                XCTAssertGreaterThanOrEqual((layout.width - layout.nameWidth) / 2, pills + 6 - 0.01, screen.name)
                XCTAssertGreaterThanOrEqual(layout.nameWidth, 120, screen.name)
                // The bell and Settings keep clear of it on the other side.
                let bell = layout.menu.upperBound - HomeLayout.margin - HomeLayout.bellLeft
                XCTAssertGreaterThanOrEqual(bell, (layout.width + layout.nameWidth) / 2 + 4 - 0.01, screen.name)
                XCTAssertGreaterThanOrEqual(layout.sideTop, layout.headerBottom, screen.name)
                XCTAssertLessThanOrEqual(sideBottom + 4, layout.friendsTop, screen.name)
                XCTAssertGreaterThanOrEqual(layout.bottomTop - layout.friendsTop, HomeLayout.friendsHeight + 20, screen.name)
                let row = layout.menu.upperBound - layout.menu.lowerBound - 2 * HomeLayout.margin
                XCTAssertGreaterThanOrEqual(row - 2 * HomeLayout.bottomKey - layout.playWidth, 24, screen.name)
                XCTAssertGreaterThanOrEqual(layout.gameTarget, layout.gameTop, screen.name)
                XCTAssertGreaterThan(layout.lane.upperBound - layout.lane.lowerBound, 180, screen.name)
            }
        }
    }

    func testMatchesTheDrawing() {
        // Docs/home-redesign.md: 390 × 844, no best score.
        let layout = Screen(name: "", width: 390, height: 844, safeTop: 47, safeBottom: 34).layout(showsBest: false)
        XCTAssertEqual(layout.scale, 1)
        XCTAssertEqual(layout.barTop, 50)
        XCTAssertEqual(layout.playerTop, 47)
        XCTAssertEqual(layout.ballSize, 56)
        XCTAssertEqual(layout.nameWidth, 158)
        XCTAssertEqual(layout.titleTop, 146, accuracy: 0.01)
        XCTAssertEqual(layout.titleScale, 0.86, accuracy: 0.001)
        XCTAssertEqual(layout.sideTop, 292, accuracy: 6)
        XCTAssertEqual(layout.sideGap, 10, accuracy: 4)
        XCTAssertEqual(layout.friendsTop, 594)
        XCTAssertEqual(layout.playWidth, 178)
        XCTAssertEqual(layout.bottomTop, 678)
        XCTAssertEqual(layout.lane, 84...306)
        XCTAssertEqual(layout.gameTop, 292.72, accuracy: 0.01)
        XCTAssertEqual(layout.gameBottom, 580)
    }

    func testDayAndNightFollowTheThemeInSettings() {
        XCTAssertEqual(MenuTheme.system.time(systemIsDark: false), .day)
        XCTAssertEqual(MenuTheme.system.time(systemIsDark: true), .night)
        for systemIsDark in [false, true] {
            XCTAssertEqual(MenuTheme.light.time(systemIsDark: systemIsDark), .day)
            XCTAssertEqual(MenuTheme.dark.time(systemIsDark: systemIsDark), .night)
        }
    }

    /// Five minutes on every screen: the ball never leaves its lane or misses a bar.
    func testTheGamePlaysOnInItsLane() {
        for (seed, screen) in screens.enumerated() {
            let layout = screen.layout()
            var game = HomeGame(lane: layout.lane, height: layout.height, target: layout.gameTarget, seed: UInt64(seed))
            var landings = 0
            var ringsTaken = 0
            var known = 0
            for _ in 0..<(5 * 60 * 60) {
                game.advance(1.0 / 60)
                XCTAssertGreaterThanOrEqual(game.ball.x, layout.lane.lowerBound, screen.name)
                XCTAssertLessThanOrEqual(game.ball.x, layout.lane.upperBound, screen.name)
                XCTAssertGreaterThan(game.ball.y, layout.gameTop, screen.name)
                XCTAssertLessThan(game.ball.y, layout.gameBottom, screen.name)
                if game.popups.count > known {
                    if game.popups.last?.text == "+100" { landings += 1 } else { ringsTaken += 1 }
                }
                known = game.popups.count
            }
            XCTAssertGreaterThan(landings, 100, screen.name)
            XCTAssertGreaterThan(ringsTaken, 100, screen.name)
            XCTAssertLessThan(game.bars.count, 30, "Old bars are let go: \(screen.name)")
        }
    }

    func testALongBreakDoesNotJump() {
        let layout = screens[3].layout()
        var game = HomeGame(lane: layout.lane, height: layout.height, target: layout.gameTarget, seed: 7)
        let before = game.seconds
        game.advance(3_600)
        game.advance(-5)
        XCTAssertLessThan(game.seconds - before, 0.05)
    }
}
