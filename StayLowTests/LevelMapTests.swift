import XCTest
@testable import Stay_Low

final class LevelMapTests: XCTestCase {
    // MARK: - Map layout

    func testHundredLevelsInNineZones() {
        XCTAssertEqual(LevelMap.levels.count, 100)
        XCTAssertEqual(LevelMap.levels.map(\.number), Array(1...100))
        XCTAssertEqual(LevelMap.zones.count, 9)
        XCTAssertEqual(LevelMap.zone(1).levels, 1...20)
        XCTAssertEqual(LevelMap.zone(2).levels, 21...30)
        XCTAssertEqual(LevelMap.zone(9).levels, 91...100)
        XCTAssertEqual(LevelMap.zoneNumber(ofLevel: 20), 1)
        XCTAssertEqual(LevelMap.zoneNumber(ofLevel: 21), 2)
        XCTAssertEqual(LevelMap.zoneNumber(ofLevel: 100), 9)
    }

    func testSixteenBossesFromLevel25() {
        let bosses = LevelMap.levels.filter(\.isBoss).map(\.number)
        XCTAssertEqual(bosses, Array(stride(from: 25, through: 100, by: 5)))
        XCTAssertEqual(LevelMap.level(25).boss, 1)
        XCTAssertEqual(LevelMap.level(100).boss, 16)
        XCTAssertTrue(LevelMap.levels.prefix(20).allSatisfy { !$0.isBoss })
    }

    func testBossesAreLongerThanTheLevelBefore() {
        for boss in LevelMap.levels where boss.isBoss {
            XCTAssertGreaterThan(boss.goalBars, LevelMap.level(boss.number - 1).goalBars)
        }
    }

    func testBonusGemsStartAtFiveAndGrowByTwo() {
        XCTAssertEqual(LevelMap.bonusGems(boss: 1), 5)
        XCTAssertEqual(LevelMap.bonusGems(boss: 2), 7)
        XCTAssertEqual(LevelMap.bonusGems(boss: 16), 35)
        XCTAssertEqual((1...16).map(LevelMap.bonusGems).reduce(0, +), 320)
    }

    func testEachZoneBringsOneHurdleAtItsMidBoss() {
        XCTAssertTrue(LevelMap.levels.prefix(20).allSatisfy { $0.hurdles.isEmpty && $0.newHurdle == nil })
        let introduced = LevelMap.levels.compactMap(\.newHurdle)
        XCTAssertEqual(introduced, LevelMap.hurdleOrder)
        for (i, hurdle) in LevelMap.hurdleOrder.enumerated() {
            XCTAssertEqual(LevelMap.level(25 + i * 10).newHurdle, hurdle)
            // Not seen before its boss.
            for n in 21..<(25 + i * 10) {
                XCTAssertNil(LevelMap.level(n).hurdles[hurdle], "level \(n) has \(hurdle)")
            }
        }
    }

    func testHurdleMixLeavesPlainBars() {
        for level in LevelMap.levels {
            XCTAssertLessThanOrEqual(level.hurdles.values.reduce(0, +), 0.85 + 1e-9, "level \(level.number)")
        }
        XCTAssertEqual(LevelMap.level(100).hurdles.count, 8)
    }

    func testPickFollowsTheMix() {
        let mix: [Hurdle: Double] = [.side: 0.2, .icy: 0.3]
        XCTAssertEqual(LevelMap.pick(mix, roll: 0.1), .side)
        XCTAssertEqual(LevelMap.pick(mix, roll: 0.4), .icy)
        XCTAssertNil(LevelMap.pick(mix, roll: 0.6))
        XCTAssertNil(LevelMap.pick([:], roll: 0))
    }

    func testCourseRollsBeforeTheHurdleRollsAreUnchanged() {
        // The hurdle rolls come last, so match courses made before them stay the same.
        let rolls = Course.rolls(seed: 99, barIndex: 3)
        var rng = SplitMix64(seed: 99 ^ (UInt64(3) &* 0xD6E8_FEB8_6659_FD93))
        XCTAssertEqual(rolls.width, rng.unit())
        XCTAssertEqual(rolls.x, rng.unit())
        XCTAssertEqual(rolls.gap, rng.unit())
        XCTAssertEqual(rolls.rings, rng.unit())
        XCTAssertEqual(rolls.gem, rng.unit())
        XCTAssertEqual(rolls.magnet, rng.unit())
        XCTAssertEqual(rolls.slowdown, rng.unit())
    }

    // MARK: - Stars

    func testStarThresholds() {
        XCTAssertEqual(StarRating.stars(ringShare: 0.49, usedResume: false, usedBurst: false), 1)
        XCTAssertEqual(StarRating.stars(ringShare: 0.5, usedResume: false, usedBurst: false), 2)
        XCTAssertEqual(StarRating.stars(ringShare: 0.59, usedResume: false, usedBurst: false), 2)
        XCTAssertEqual(StarRating.stars(ringShare: 0.6, usedResume: false, usedBurst: false), 3)
    }

    func testResumeOrBurstRulesOutThreeStars() {
        XCTAssertEqual(StarRating.stars(ringShare: 0.9, usedResume: true, usedBurst: false), 2)
        XCTAssertEqual(StarRating.stars(ringShare: 0.9, usedResume: false, usedBurst: true), 2)
        XCTAssertEqual(StarRating.stars(ringShare: 0.3, usedResume: true, usedBurst: true), 1)
    }

    func testRingShare() {
        XCTAssertEqual(StarRating.share(collected: 30, appeared: 50), 0.6)
        XCTAssertEqual(StarRating.share(collected: 0, appeared: 0), 1)
        XCTAssertEqual(StarRating.share(collected: 60, appeared: 50), 1)
    }

    func testSkippedRingsCountAtHalf() {
        // 20 collected, 20 left on skipped bars → 20 + 10 = 30 of 50.
        XCTAssertEqual(StarRating.share(collected: 20, appeared: 50, skipped: 20), 0.6, accuracy: 1e-9)
        // Skipping everything earns ★★; ★★★ needs some collecting.
        XCTAssertEqual(StarRating.stars(ringShare: StarRating.share(collected: 0, appeared: 50, skipped: 50), usedResume: false, usedBurst: false), 2)
    }

    func testMissedReasonNamesWhatWasMissing() {
        XCTAssertNil(StarRating.missedReason(ringShare: 0.7, usedResume: false, usedBurst: false))
        XCTAssertEqual(StarRating.missedReason(ringShare: 0.7, usedResume: false, usedBurst: true), "★★★ needs no Burst: you used Burst")
        XCTAssertEqual(StarRating.missedReason(ringShare: 0.55, usedResume: false, usedBurst: false), "★★★ needs 60% of the rings: you got 55%")
    }

    // MARK: - Rewards

    func testRegularLevelPaysOnlyNewStars() {
        let reward = LevelReward.compute(level: LevelMap.level(7), stars: 3, previousStars: 1, firstPass: false, runRings: 40, runGems: 2)
        XCTAssertEqual(reward, LevelReward(newStarRings: 20))
    }

    func testBossWithTwoStarsDoublesWithoutBonus() {
        let reward = LevelReward.compute(level: LevelMap.level(25), stars: 2, previousStars: 0, firstPass: true, runRings: 40, runGems: 3)
        XCTAssertEqual(reward.extraRings, 40)
        XCTAssertEqual(reward.extraGems, 3)
        XCTAssertEqual(reward.bonusGems, 0)
    }

    func testBossOneStarPaysNoDouble() {
        let reward = LevelReward.compute(level: LevelMap.level(30), stars: 1, previousStars: 0, firstPass: true, runRings: 40, runGems: 3)
        XCTAssertFalse(reward.doubled)
        XCTAssertEqual(reward.bonusGems, 0)
    }

    func testBossBonusOnlyOnThreeStarFirstPass() {
        let first = LevelReward.compute(level: LevelMap.level(35), stars: 3, previousStars: 0, firstPass: true, runRings: 10, runGems: 0)
        XCTAssertEqual(first.bonusGems, 9)
        XCTAssertEqual(first.extraRings, 10)
        let replay = LevelReward.compute(level: LevelMap.level(35), stars: 3, previousStars: 2, firstPass: false, runRings: 10, runGems: 0)
        XCTAssertEqual(replay.bonusGems, 0)
        XCTAssertEqual(replay.extraRings, 10)
    }

    // MARK: - Progress and unlocks

    private func passing(_ levels: ClosedRange<Int>, stars: Int, in progress: inout MapProgress) {
        for n in levels {
            progress.recordPass(level: n, stars: stars, ringShare: 0.5)
        }
    }

    func testLevelsOpenOneByOne() {
        var progress = MapProgress()
        XCTAssertTrue(progress.isUnlocked(1))
        XCTAssertFalse(progress.isUnlocked(2))
        XCTAssertEqual(progress.currentLevel, 1)
        progress.recordPass(level: 1, stars: 1, ringShare: 0.2)
        XCTAssertTrue(progress.isUnlocked(2))
        XCTAssertEqual(progress.currentLevel, 2)
    }

    func testZoneTwoNeedsEveryLevelAndFortyFiveStars() {
        var progress = MapProgress()
        passing(1...20, stars: 2, in: &progress)
        // 40 stars: every level passed, but short of 45.
        XCTAssertFalse(progress.isUnlocked(21))
        XCTAssertEqual(progress.currentLevel, 20)
        passing(1...4, stars: 3, in: &progress)
        XCTAssertEqual(progress.zoneStars(LevelMap.zone(1)), 44)
        XCTAssertFalse(progress.isUnlocked(21))
        progress.recordPass(level: 5, stars: 3, ringShare: 0.7)
        XCTAssertTrue(progress.isUnlocked(21))
        XCTAssertEqual(progress.currentLevel, 21)
    }

    func testStarsAloneDoNotOpenAZone() {
        var progress = MapProgress()
        passing(1...19, stars: 3, in: &progress)
        XCTAssertEqual(progress.zoneStars(LevelMap.zone(1)), 57)
        // Level 20 not passed yet.
        XCTAssertFalse(progress.isUnlocked(21))
    }

    func testLaterZonesNeedTwentyThreeOfThirty() {
        var progress = MapProgress()
        passing(1...20, stars: 3, in: &progress)
        passing(21...30, stars: 2, in: &progress)
        XCTAssertFalse(progress.isUnlocked(31))
        passing(21...23, stars: 3, in: &progress)
        XCTAssertTrue(progress.isUnlocked(31))
    }

    func testReplayKeepsTheBestStars() {
        var progress = MapProgress()
        progress.recordPass(level: 1, stars: 3, ringShare: 0.8)
        let before = progress.recordPass(level: 1, stars: 1, ringShare: 0.3)
        XCTAssertEqual(before, 3)
        XCTAssertEqual(progress.stars(1), 3)
        XCTAssertEqual(progress.record(1).passes, 2)
        XCTAssertEqual(progress.record(1).bestRingShare, 0.8)
    }

    func testMergeKeepsTheBestOfEach() {
        var a = MapProgress()
        a.recordPass(level: 1, stars: 3, ringShare: 0.7)
        a.recordPass(level: 2, stars: 1, ringShare: 0.2)
        a.bonusPaid = [25]
        var b = MapProgress()
        b.recordPass(level: 2, stars: 2, ringShare: 0.55)
        b.recordPass(level: 3, stars: 1, ringShare: 0.1)
        b.bonusPaid = [30]
        let merged = a.merged(with: b)
        XCTAssertEqual(merged, b.merged(with: a))
        XCTAssertEqual(merged.stars(1), 3)
        XCTAssertEqual(merged.stars(2), 2)
        XCTAssertEqual(merged.stars(3), 1)
        XCTAssertEqual(merged.bonusPaid, [25, 30])
        XCTAssertEqual(merged.totalStars, 6)
    }
}
