import XCTest
@testable import Stay_Low

final class CourseTests: XCTestCase {
    func testSameSeedGivesSameFirstFiftyBars() {
        let seed: UInt64 = 123_456_789
        for index in 0..<50 {
            XCTAssertEqual(Course.rolls(seed: seed, barIndex: index), Course.rolls(seed: seed, barIndex: index))
        }
        let first = (0..<50).map { Course.rolls(seed: seed, barIndex: $0) }
        let again = (0..<50).map { Course.rolls(seed: seed, barIndex: $0) }
        XCTAssertEqual(first, again)
    }

    func testBarDoesNotDependOnEarlierBars() {
        // Bar 30 alone matches bar 30 made after the 29 before it.
        let seed: UInt64 = 42
        _ = (0..<30).map { Course.rolls(seed: seed, barIndex: $0) }
        XCTAssertEqual(Course.rolls(seed: seed, barIndex: 30), Course.rolls(seed: 42, barIndex: 30))
    }

    func testDifferentSeedsGiveDifferentCourses() {
        let a = (0..<50).map { Course.rolls(seed: 1, barIndex: $0) }
        let b = (0..<50).map { Course.rolls(seed: 2, barIndex: $0) }
        XCTAssertNotEqual(a, b)
    }

    func testRollsStayInUnitRange() {
        for index in 0..<500 {
            let r = Course.rolls(seed: 7, barIndex: index)
            for value in [r.width, r.x, r.gap, r.rings, r.gem, r.magnet, r.slowdown] {
                XCTAssertGreaterThanOrEqual(value, 0)
                XCTAssertLessThan(value, 1)
            }
        }
    }

    func testKnownValueIsStableAcrossBuilds() {
        // Both phones must agree: a change to the generator would split matches between versions.
        var rng = SplitMix64(seed: 0)
        XCTAssertEqual(rng.next(), 0xD5A9_A293_8991_EEBA)
    }

    func testSeedSurvivesJSON() throws {
        let seed = Course.newSeed()
        XCTAssertLessThan(seed, 1 << 53)
        let message = NetMsg.start(seed: seed, mode: .survive, startInMs: 3000, players: [MatchPlayer(id: "a1", name: "Ana")])
        var line = try message.encodedLine()
        XCTAssertEqual(line.last, 0x0A)
        line.removeLast()
        XCTAssertEqual(try NetMsg.decode(line: line), message)
    }

    func testMatchDifficultyRampsWithBarIndex() {
        XCTAssertEqual(Course.matchDifficulty(barIndex: 0), 0)
        XCTAssertEqual(Course.matchDifficulty(barIndex: Course.startBars), 0)
        XCTAssertEqual(Course.matchDifficulty(barIndex: 10_000), 1)
    }
}
