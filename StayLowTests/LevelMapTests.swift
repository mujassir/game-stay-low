import XCTest
@testable import Stay_Low

final class LevelMapTests: XCTestCase {
    // MARK: - Map layout

    func testLevelsInTenZones() {
        XCTAssertEqual(LevelMap.levels.count, 116)
        XCTAssertEqual(LevelMap.levels.map(\.number), Array(1...116))
        XCTAssertEqual(LevelMap.zones.count, 10)
        XCTAssertEqual(LevelMap.zone(10).levels, 101...116)
        XCTAssertEqual(LevelMap.zoneNumber(ofLevel: 101), 10)
        XCTAssertEqual(LevelMap.maxStars, 348)
        XCTAssertEqual(LevelMap.zone(1).levels, 1...20)
        XCTAssertEqual(LevelMap.zone(2).levels, 21...30)
        XCTAssertEqual(LevelMap.zone(9).levels, 91...100)
        XCTAssertEqual(LevelMap.zoneNumber(ofLevel: 20), 1)
        XCTAssertEqual(LevelMap.zoneNumber(ofLevel: 21), 2)
        XCTAssertEqual(LevelMap.zoneNumber(ofLevel: 100), 9)
    }

    func testSixteenBossesFromLevel25() {
        let bosses = LevelMap.levels.filter(\.isBoss).map(\.number)
        XCTAssertEqual(bosses, Array(stride(from: 25, through: 100, by: 5)) + Array(101...116))
        XCTAssertEqual(LevelMap.level(25).boss, 1)
        XCTAssertEqual(LevelMap.level(100).boss, 16)
        XCTAssertTrue(LevelMap.levels.prefix(20).allSatisfy { !$0.isBoss })
    }

    func testBossesAreLongerThanTheLevelBefore() {
        for boss in LevelMap.levels where boss.isBoss && boss.rematchOf == nil {
            XCTAssertGreaterThan(boss.goalBars, LevelMap.level(boss.number - 1).goalBars)
        }
    }

    func testLevelsFromSixHaveHalfAgainTheBars() {
        for n in 1...5 {
            XCTAssertEqual(LevelMap.level(n).goalBars, LevelMap.baseGoal(n))
        }
        for n in 6...LevelMap.levelCount {
            XCTAssertEqual(LevelMap.level(n).goalBars, Int((Double(LevelMap.baseGoal(n)) * 1.5).rounded()), "level \(n)")
        }
        let expected = [1: 15, 5: 20, 6: 30, 20: 53, 25: 68, 99: 74, 100: 111, 101: 89, 116: 161]
        for (n, bars) in expected {
            XCTAssertEqual(LevelMap.level(n).goalBars, bars, "level \(n)")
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
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: 0.49, usedResume: false, usedBurst: false), 1)
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: 0.5, usedResume: false, usedBurst: false), 2)
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: 0.59, usedResume: false, usedBurst: false), 2)
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: 0.6, usedResume: false, usedBurst: false), 3)
    }

    func testResumeOrBurstRulesOutThreeStars() {
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: 0.9, usedResume: true, usedBurst: false), 2)
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: 0.9, usedResume: false, usedBurst: true), 2)
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: 0.3, usedResume: true, usedBurst: true), 1)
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
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: StarRating.share(collected: 0, appeared: 50, skipped: 50), usedResume: false, usedBurst: false), 2)
    }

    func testMissedReasonNamesWhatWasMissing() {
        XCTAssertNil(StarRating.missedReason(level: 1, ringShare: 0.7, usedResume: false, usedBurst: false))
        XCTAssertEqual(StarRating.missedReason(level: 1, ringShare: 0.7, usedResume: false, usedBurst: true), "★★★ needs no Burst: you used Burst")
        XCTAssertEqual(StarRating.missedReason(level: 1, ringShare: 0.55, usedResume: false, usedBurst: false), "★★★ needs 60% of the rings: you got 55%")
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

    func testStarGoalsOnZoneOneAndBeforeEachBoss() {
        XCTAssertEqual(LevelMap.level(5).starGoal, .combos([2]))
        XCTAssertEqual(LevelMap.level(20).starGoal, .combos([5, 3]))
        XCTAssertNil(LevelMap.level(6).starGoal)
        XCTAssertNil(LevelMap.level(25).starGoal)
        // Every level before a main boss has one.
        for boss in stride(from: 25, through: 100, by: 5) {
            XCTAssertNotNil(LevelMap.level(boss - 1).starGoal, "level \(boss - 1)")
        }
        // Before a zone's last boss: its own bar type, which that level has.
        for zone in 2...8 {
            let level = LevelMap.level(zone * 10 + 9)
            guard case .landOn(let hurdle?, _) = level.starGoal else { return XCTFail("level \(level.number)") }
            XCTAssertEqual(hurdle, LevelMap.zone(zone).hurdle)
            XCTAssertGreaterThan(level.hurdles[hurdle] ?? 0, 0)
        }
        XCTAssertEqual(LevelMap.level(99).starGoal, .landOn(nil, 8))
    }

    func testCombosNeededForThreeStars() {
        func feats(_ combos: [Int]) -> LevelFeats { LevelFeats(combos: combos) }
        XCTAssertFalse(StarGoal.combos([3]).isMet(feats([2, 2])))
        XCTAssertTrue(StarGoal.combos([3]).isMet(feats([2, 4])))
        // Level 20: a 5x and, from another drop, a 3x or bigger.
        XCTAssertFalse(StarGoal.combos([5, 3]).isMet(feats([5])))
        XCTAssertFalse(StarGoal.combos([5, 3]).isMet(feats([4, 4])))
        XCTAssertTrue(StarGoal.combos([5, 3]).isMet(feats([3, 2, 6])))
        XCTAssertEqual(StarRating.stars(level: 1, ringShare: 0.9, usedResume: false, usedBurst: false, goalMet: false), 2)
        XCTAssertEqual(
            StarRating.missedReason(level: 1, ringShare: 0.7, usedResume: false, usedBurst: false, goal: .combos([5, 3]), feats: feats([4])),
            "★★★ needs a 5x combo and a 3x combo: your best was 4x"
        )
        XCTAssertEqual(
            StarRating.missedReason(level: 1, ringShare: 0.7, usedResume: false, usedBurst: false, goal: .combos([2]), feats: feats([])),
            "★★★ needs a 2x combo: you landed none"
        )
    }

    func testOtherStarGoals() {
        var f = LevelFeats()
        XCTAssertTrue(StarGoal.stayLow.isMet(f))
        f.wentHigh = true
        XCTAssertFalse(StarGoal.stayLow.isMet(f))
        XCTAssertTrue(StarGoal.stayLow.isLost(f))

        f = LevelFeats(combos: [4, 3], lowCombos: [3])
        XCTAssertTrue(StarGoal.lowCombo(3).isMet(f))
        XCTAssertFalse(StarGoal.lowCombo(4).isMet(f))
        XCTAssertFalse(StarGoal.combosOf(count: 3, size: 2).isMet(f))
        f.combos.append(2)
        XCTAssertTrue(StarGoal.combosOf(count: 3, size: 2).isMet(f))
        XCTAssertEqual(StarGoal.combosOf(count: 3, size: 2).chip(f), "2x+ 3/3")

        f.fullBars = 3
        XCTAssertFalse(StarGoal.fullBars(4).isMet(f))
        XCTAssertEqual(StarGoal.fullBars(4).chip(f), "Full 3/4")

        f.landings = [.icy: 4, .side: 3]
        XCTAssertFalse(StarGoal.landOn(.icy, 5).isMet(f))
        XCTAssertEqual(StarGoal.landOn(.icy, 5).chip(f), "Icy 4/5")
        XCTAssertTrue(StarGoal.landOn(nil, 7).isMet(f))
        XCTAssertEqual(StarGoal.landOn(.icy, 5).text, "landing on 5 icy bars")
        XCTAssertEqual(StarGoal.landOn(.blinking, 7).text, "falling through 7 ghost bars")
        XCTAssertEqual(
            StarRating.missedReason(level: 39, ringShare: 0.8, usedResume: false, usedBurst: false, goal: .landOn(.icy, 5), feats: f),
            "★★★ needs landing on 5 icy bars: you landed on 4"
        )
    }

    func testThreeStarShareRisesWithLevel() {
        XCTAssertEqual(StarRating.threeStarPercent(level: 5), 60)
        XCTAssertEqual(StarRating.threeStarPercent(level: 6), 65)
        XCTAssertEqual(StarRating.threeStarPercent(level: 10), 65)
        XCTAssertEqual(StarRating.threeStarPercent(level: 11), 70)
        XCTAssertEqual(StarRating.threeStarPercent(level: 20), 70)
        XCTAssertEqual(StarRating.threeStarPercent(level: 21), 75)
        XCTAssertEqual(StarRating.threeStarPercent(level: 100), 75)
        XCTAssertEqual(StarRating.stars(level: 12, ringShare: 0.69, usedResume: false, usedBurst: false), 2)
        XCTAssertEqual(StarRating.stars(level: 12, ringShare: 0.7, usedResume: false, usedBurst: false), 3)
        XCTAssertEqual(StarRating.stars(level: 30, ringShare: 0.7, usedResume: false, usedBurst: false), 2)
        XCTAssertEqual(
            StarRating.missedReason(level: 30, ringShare: 0.72, usedResume: false, usedBurst: false),
            "★★★ needs 75% of the rings: you got 72%"
        )
    }

    func testBossRushReplaysEveryBossFasterAndLonger() {
        for (i, original) in stride(from: 25, through: 100, by: 5).enumerated() {
            let rematch = LevelMap.level(101 + i)
            let boss = LevelMap.level(original)
            let speed = 1.2 + 0.01 * Double(i)
            let bars = 1.3 + 0.01 * Double(i)
            XCTAssertEqual(rematch.rematchOf, original)
            XCTAssertEqual(rematch.boss, 17 + i)
            XCTAssertEqual(rematch.zone, 10)
            XCTAssertEqual(rematch.seed, boss.seed)
            XCTAssertEqual(rematch.hurdles, boss.hurdles)
            XCTAssertNil(rematch.newHurdle)
            XCTAssertEqual(Double(rematch.startSpeed), Double(boss.startSpeed) * speed, accuracy: 1e-6)
            XCTAssertEqual(Double(rematch.maxSpeed), Double(boss.maxSpeed) * speed, accuracy: 1e-6)
            let base = Int((Double(LevelMap.baseGoal(original)) * bars).rounded())
            XCTAssertEqual(LevelMap.baseGoal(101 + i), base)
            XCTAssertEqual(rematch.goalBars, Int((Double(base) * LevelMap.barScale).rounded()))
        }
        XCTAssertEqual(LevelMap.level(101).extraSpeed, 0.2, accuracy: 1e-9)
        XCTAssertEqual(LevelMap.level(116).extraSpeed, 0.35, accuracy: 1e-9)
        XCTAssertEqual(LevelMap.level(116).extraBars, 0.45, accuracy: 1e-9)
    }

    func testBossRushOpensAfterZoneNine() {
        var progress = MapProgress()
        for n in 1...100 { progress.recordPass(level: n, stars: 3, ringShare: 0.8) }
        XCTAssertTrue(progress.isUnlocked(101))
        XCTAssertFalse(progress.isUnlocked(102))
        XCTAssertEqual(progress.currentLevel, 101)
        var short = MapProgress()
        for n in 1...100 { short.recordPass(level: n, stars: n > 90 ? 2 : 3, ringShare: 0.6) }
        XCTAssertFalse(short.isUnlocked(101), "needs 23 of Zone 9's 30 stars")
    }

    func testNoSlowdownsOnTheMap() {
        XCTAssertTrue(LevelMap.levels.allSatisfy { !$0.slowdowns })
    }

    func testChampionAndLegendTitles() {
        var progress = MapProgress()
        for n in 1...115 { progress.recordPass(level: n, stars: 3, ringShare: 0.8) }
        XCTAssertNil(progress.title)
        progress.recordPass(level: 116, stars: 2, ringShare: 0.6)
        XCTAssertEqual(progress.title, .champion)
        progress.recordPass(level: 116, stars: 3, ringShare: 0.8)
        XCTAssertEqual(progress.title, .legend)
    }

    func testTitleCelebratedOnlyWhenJustEarned() {
        func result(stars: Int, previous: Int, firstPass: Bool) -> LevelResult {
            LevelResult(level: 116, stars: stars, previousStars: previous, firstPass: firstPass, ringShare: 0.8,
                        runRings: 0, runGems: 0, usedResume: false, usedBurst: false, reward: LevelReward(), unlockedZone: nil)
        }
        XCTAssertEqual(LevelMapView.titleEarned(by: result(stars: 2, previous: 0, firstPass: true), now: .champion), .champion)
        XCTAssertEqual(LevelMapView.titleEarned(by: result(stars: 3, previous: 0, firstPass: true), now: .legend), .legend)
        XCTAssertEqual(LevelMapView.titleEarned(by: result(stars: 3, previous: 2, firstPass: false), now: .legend), .legend)
        // A replay that changes nothing, or a pass before the end.
        XCTAssertNil(LevelMapView.titleEarned(by: result(stars: 2, previous: 2, firstPass: false), now: .champion))
        XCTAssertNil(LevelMapView.titleEarned(by: result(stars: 3, previous: 3, firstPass: false), now: .legend))
        XCTAssertNil(LevelMapView.titleEarned(by: result(stars: 3, previous: 0, firstPass: true), now: nil))
    }

    func testMissingStarSaysWhatToTry() {
        func missing(_ share: Double, resume: Bool = false, burst: Bool = false, goal: StarGoal? = nil) -> StarRating.Missing? {
            StarRating.missing(level: 30, ringShare: share, usedResume: resume, usedBurst: burst, goal: goal)
        }
        XCTAssertNil(missing(0.8))
        XCTAssertEqual(missing(0.4), .rings(50))
        XCTAssertEqual(missing(0.6, resume: true), .rings(75))
        XCTAssertEqual(missing(0.8, resume: true, burst: true), .noResume)
        XCTAssertEqual(missing(0.8, burst: true), .noBurst)
        XCTAssertEqual(missing(0.8, goal: .combos([3, 5]))?.text, "5x + 3x combos")
        XCTAssertEqual(StarRating.Missing.rings(75).text, "75% of the rings")
    }

    func testBossCardOffersTheBonusOnce() {
        let boss = LevelMap.level(25)
        XCTAssertEqual(LevelGoal.boss(boss, progress: MapProgress()).map(\.id), ["loot", "bonus", "saw"])
        XCTAssertEqual(LevelGoal.boss(boss, progress: MapProgress(bonusPaid: [25])).map(\.id), ["loot", "saw"])
        XCTAssertTrue(LevelGoal.boss(LevelMap.level(24), progress: MapProgress()).isEmpty)
        XCTAssertEqual(LevelGoal.stars(boss, earned: 2).map(\.done), [true, true, false])
    }
}
