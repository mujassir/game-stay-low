import Foundation
import CoreGraphics

/// A bar that behaves differently from a plain one. Map levels only; Arcade keeps plain bars.
enum Hurdle: String, CaseIterable, Codable, Identifiable {
    /// Stuck to the left or right wall, leaving one open lane.
    case side
    /// Low friction: the ball keeps sliding after the thumb lets go.
    case icy
    /// Landing throws the ball back up.
    case bouncy
    /// Slides left and right while rising; the ball rides along.
    case moving
    /// Breaks a moment after the ball lands.
    case crumbling
    /// The ball moves at half speed on it.
    case sticky
    /// Fades out and back on a steady beat; solid only while shown.
    case blinking
    /// Pushes the ball steadily left or right.
    case conveyor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .side: return "Side bars"
        case .icy: return "Icy bars"
        case .bouncy: return "Bouncy bars"
        case .moving: return "Moving bars"
        case .crumbling: return "Crumbling bars"
        case .sticky: return "Sticky bars"
        case .blinking: return "Blinking bars"
        case .conveyor: return "Conveyor bars"
        }
    }

    var hint: String {
        switch self {
        case .side: return "They hug a wall. Cross the screen to the open lane."
        case .icy: return "The ball keeps sliding after you let go."
        case .bouncy: return "Landing throws the ball back up toward the top."
        case .moving: return "They slide side to side. The ball rides along."
        case .crumbling: return "They break a moment after you land. Keep dropping."
        case .sticky: return "The ball moves at half speed while on them."
        case .blinking: return "Solid only while shown. Time your drop."
        case .conveyor: return "They push the ball to one side."
        }
    }

    var symbol: String {
        switch self {
        case .side: return "arrow.left.to.line"
        case .icy: return "snowflake"
        case .bouncy: return "arrow.up.and.down"
        case .moving: return "arrow.left.arrow.right"
        case .crumbling: return "square.split.diagonal"
        case .sticky: return "drop.fill"
        case .blinking: return "eye.slash"
        case .conveyor: return "chevron.right.2"
        }
    }
}

/// One of the map's nine zones.
struct MapZone: Identifiable, Equatable {
    let number: Int
    let name: String
    let levels: ClosedRange<Int>
    /// Brought in by the mid-zone boss; nil for Zone 1.
    let hurdle: Hurdle?
    /// Stars needed from the previous zone to enter; 0 for Zone 1.
    let starsToEnter: Int

    var id: Int { number }
    var maxStars: Int { levels.count * 3 }
}

/// One level on the map. Every number comes from `LevelMap.level(_:)`, so a level plays
/// the same layout every time (the same seed) and tuning lives in one place.
struct MapLevel: Equatable, Identifiable {
    let number: Int
    let zone: Int
    /// Boss number 1–16 (level 25 is boss 1), or nil.
    let boss: Int?
    /// Bars to clear before the gold finish bar rises.
    let goalBars: Int
    let startSpeed: CGFloat
    /// Speed gained per second of play.
    let speedRamp: CGFloat
    let maxSpeed: CGFloat
    /// Bar widths at this level.
    let minBarWidth: CGFloat
    let maxBarWidth: CGFloat
    /// Chance per bar of each hurdle; the rest are plain.
    let hurdles: [Hurdle: Double]
    /// The hurdle this level brings in, shown on its card.
    let newHurdle: Hurdle?
    let magnets: Bool
    let slowdowns: Bool
    let gems: Bool
    let seed: UInt64

    var id: Int { number }
    var isBoss: Bool { boss != nil }
    /// Bosses: the saw rises in waves.
    var sawWaves: Bool { isBoss }
}

enum LevelMap {
    static let levelCount = 100
    static let maxStars = levelCount * 3
    /// Order the hurdles arrive in: one per zone from Zone 2.
    static let hurdleOrder: [Hurdle] = [.side, .icy, .bouncy, .moving, .crumbling, .sticky, .blinking, .conveyor]

    static let zones: [MapZone] = {
        let names = ["Sky", "Edges", "Frost", "Spring", "Drift", "Crumble", "Mud", "Flicker", "Current"]
        var zones = [MapZone(number: 1, name: names[0], levels: 1...20, hurdle: nil, starsToEnter: 0)]
        for z in 2...9 {
            let first = 21 + (z - 2) * 10
            // About 75% of the previous zone's stars: 45 of 60, then 23 of 30.
            let need = z == 2 ? 45 : 23
            zones.append(MapZone(number: z, name: names[z - 1], levels: first...(first + 9), hurdle: hurdleOrder[z - 2], starsToEnter: need))
        }
        return zones
    }()

    static let levels: [MapLevel] = (1...levelCount).map(makeLevel)

    static func level(_ number: Int) -> MapLevel {
        levels[min(max(number, 1), levelCount) - 1]
    }

    static func zone(_ number: Int) -> MapZone {
        zones[min(max(number, 1), zones.count) - 1]
    }

    static func zoneNumber(ofLevel n: Int) -> Int {
        n <= 20 ? 1 : 2 + (n - 21) / 10
    }

    static func isBoss(_ n: Int) -> Bool {
        n >= 25 && n % 5 == 0
    }

    /// Boss bonus for a 3-star first pass: 5 gems for the first boss, 2 more for each after.
    static func bonusGems(boss: Int) -> Int {
        5 + 2 * (boss - 1)
    }

    // MARK: - Tuning

    private static func regularGoal(_ n: Int) -> Int {
        if n <= 5 { return 15 + (n - 1) * 5 / 4 }
        if n <= 20 { return 20 + (n - 6) * 15 / 14 }
        return 30 + (n - 21) * 20 / 79
    }

    private static func makeLevel(_ n: Int) -> MapLevel {
        let zone = zoneNumber(ofLevel: n)
        let bossNumber = isBoss(n) ? (n - 20) / 5 : nil
        let goal = bossNumber == nil ? regularGoal(n) : Int((Double(regularGoal(n - 1)) * 1.5).rounded())
        // 0 at level 1, 1 at level 100.
        let d = CGFloat(n - 1) / 99
        var start = 70 + CGFloat(n - 1) * 1.4
        var ramp = 1.8 + d * 0.8
        var cap = min(400, start + 110 + d * 60)
        if bossNumber != nil {
            start += 10
            ramp *= 1.3
            cap = min(400, cap + 30)
        }
        var minW = 110 - d * 35
        var maxW = 200 - d * 60
        // Zone 1's last levels: shorter bars before the hurdles start.
        if n >= 12, n <= 20 {
            minW -= 8
            maxW -= 16
        }
        let (mix, newHurdle) = hurdleMix(n)
        return MapLevel(
            number: n,
            zone: zone,
            boss: bossNumber,
            goalBars: goal,
            startSpeed: start,
            speedRamp: ramp,
            maxSpeed: cap,
            minBarWidth: minW,
            maxBarWidth: maxW,
            hurdles: mix,
            newHurdle: newHurdle,
            magnets: n >= 6,
            slowdowns: n >= 14,
            gems: n >= 21,
            seed: 0x5EED_0000 &+ UInt64(n) &* 0x9E37_79B9
        )
    }

    /// Which hurdles a level uses: its zone's new one, with older ones at low weight.
    static func hurdleMix(_ n: Int) -> ([Hurdle: Double], Hurdle?) {
        let zone = zoneNumber(ofLevel: n)
        guard zone >= 2 else { return ([:], nil) }
        let current = hurdleOrder[zone - 2]
        let older = Array(hurdleOrder[0..<(zone - 2)])
        if n == 100 {
            return (Dictionary(uniqueKeysWithValues: hurdleOrder.map { ($0, 0.1) }), nil)
        }
        let place = (n - 21) % 10
        var mix: [Hurdle: Double] = [:]
        var newHurdle: Hurdle?
        switch place {
        case 0...3:
            for h in older { mix[h] = 0.06 }
        case 4:
            newHurdle = current
            mix[current] = 0.35
            for h in older { mix[h] = 0.05 }
        case 5...8:
            mix[current] = 0.2 + Double(place - 5) * 0.1
            for h in older { mix[h] = 0.06 }
        default:
            mix[current] = 0.4
            for (i, h) in older.reversed().enumerated() {
                mix[h] = i == 0 ? 0.2 : i == 1 ? 0.1 : 0.04
            }
        }
        // Never more than 85% special bars.
        let total = mix.values.reduce(0, +)
        if total > 0.85 {
            for key in mix.keys { mix[key]! *= 0.85 / total }
        }
        return (mix, newHurdle)
    }

    /// Picks a bar's hurdle from a roll in 0..<1; nil means a plain bar.
    static func pick(_ mix: [Hurdle: Double], roll: Double) -> Hurdle? {
        var edge = 0.0
        for hurdle in hurdleOrder {
            guard let chance = mix[hurdle], chance > 0 else { continue }
            edge += chance
            if roll < edge { return hurdle }
        }
        return nil
    }
}

/// Stars for a passed level: 1 for passing, 2 with half the rings, 3 with 60% and no help.
enum StarRating {
    static let twoStarShare = 0.5
    static let threeStarShare = 0.6

    static func stars(ringShare: Double, usedResume: Bool, usedBurst: Bool) -> Int {
        if ringShare >= threeStarShare, !usedResume, !usedBurst { return 3 }
        if ringShare >= twoStarShare { return 2 }
        return 1
    }

    /// A skipped bar's rings count at this share: skipping isn't punished, but collecting pays more.
    static let skipCredit = 0.5

    /// Rings collected out of rings that appeared, plus half of the rings left on skipped bars;
    /// a level with no rings counts as all of them.
    static func share(collected: Int, appeared: Int, skipped: Int = 0) -> Double {
        guard appeared > 0 else { return 1 }
        return min(1, (Double(collected) + Double(skipped) * skipCredit) / Double(appeared))
    }

    /// Why a star was missed, for the result screen; nil when all three were earned.
    static func missedReason(ringShare: Double, usedResume: Bool, usedBurst: Bool) -> String? {
        let percent = Int((ringShare * 100).rounded(.down))
        if ringShare < twoStarShare {
            return "★★ needs 50% of the rings: you got \(percent)%"
        }
        if ringShare < threeStarShare {
            return "★★★ needs 60% of the rings: you got \(percent)%"
        }
        if usedResume && usedBurst { return "★★★ needs no resume and no Burst" }
        if usedResume { return "★★★ needs no resume: you resumed" }
        if usedBurst { return "★★★ needs no Burst: you used Burst" }
        return nil
    }
}

/// What a level pass pays on top of the rings and gems already banked during the run.
struct LevelReward: Equatable {
    /// Bosses with 2 stars or more: the run's rings again.
    var extraRings = 0
    /// Bosses with 2 stars or more: the run's gems again.
    var extraGems = 0
    /// Bosses, 3 stars on the first pass.
    var bonusGems = 0
    /// Rings for stars earned for the first time on this level.
    var newStarRings = 0

    static let ringsPerNewStar = 10

    var doubled: Bool { extraRings > 0 || extraGems > 0 }

    static func compute(
        level: MapLevel,
        stars: Int,
        previousStars: Int,
        firstPass: Bool,
        runRings: Int,
        runGems: Int
    ) -> LevelReward {
        var reward = LevelReward()
        reward.newStarRings = max(0, stars - previousStars) * ringsPerNewStar
        guard let boss = level.boss else { return reward }
        if stars >= 2 {
            reward.extraRings = runRings
            reward.extraGems = runGems
        }
        if stars == 3, firstPass {
            reward.bonusGems = LevelMap.bonusGems(boss: boss)
        }
        return reward
    }
}

/// The end of a map level, for the result screen and the map's pass animation.
struct LevelResult: Equatable {
    let level: Int
    let stars: Int
    let previousStars: Int
    let firstPass: Bool
    let ringShare: Double
    let runRings: Int
    let runGems: Int
    let usedResume: Bool
    let usedBurst: Bool
    let reward: LevelReward
    /// A new zone opened with this pass.
    let unlockedZone: Int?
}
