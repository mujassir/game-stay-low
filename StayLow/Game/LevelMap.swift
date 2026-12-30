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
        case .blinking: return "Ghost bars"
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
        case .blinking: return "The ball falls right through. A plain bar is always under them."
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
    /// Something more ★★★ needs on a few levels, such as a combo; nil for most.
    var starGoal: StarGoal? = nil
    /// Boss Rush: the boss level this one replays, faster and longer.
    var rematchOf: Int? = nil
    /// Boss Rush: how much faster and how many more bars than the original, as fractions.
    var extraSpeed: Double = 0
    var extraBars: Double = 0
    /// Boss Rush: share of bars that are saw bars; 0 on every other level.
    var sawShare: Double = 0

    var id: Int { number }
    var isBoss: Bool { boss != nil }
    /// Bosses: the saw rises in waves.
    var sawWaves: Bool { isBoss }

    /// Whether the bar at `index` is a saw bar. Odd places only, so there is always a bar between two; not among
    /// the first bars, and not right before the finish.
    func hasSaw(at index: Int) -> Bool {
        guard sawShare > 0, index % 2 == 1, index >= SawBars.firstIndex, index < goalBars - 1 else { return false }
        return Course.rolls(seed: seed, barIndex: index).pick < sawShare * 2
    }
}

enum LevelMap {
    static let levelCount = 116
    /// The last level of the nine main zones; Boss Rush comes after.
    static let mainLevelCount = 100
    /// Boss Rush: every boss again in order, from level 101.
    static let rematches = Array(stride(from: 25, through: 100, by: 5))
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
        // Boss Rush: every boss again, faster and longer. No new hurdle.
        zones.append(MapZone(number: 10, name: "Boss Rush", levels: 101...(100 + rematches.count), hurdle: nil, starsToEnter: 23))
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
        if n > mainLevelCount { return 10 }
        return n <= 20 ? 1 : 2 + (n - 21) / 10
    }

    static func isBoss(_ n: Int) -> Bool {
        n > mainLevelCount || (n >= 25 && n % 5 == 0)
    }

    /// Boss bonus for a 3-star first pass: 5 gems for the first boss, 2 more for each after.
    static func bonusGems(boss: Int) -> Int {
        5 + 2 * (boss - 1)
    }

    // MARK: - Tuning

    /// From this level on, every level has `barScale` times its base bar count.
    static let barScaleFrom = 6
    static let barScale = 1.5

    /// Bars to clear on level `n`: the base count, times `barScale` from level `barScaleFrom`.
    static func goalBars(_ n: Int) -> Int {
        let base = baseGoal(n)
        guard n >= barScaleFrom else { return base }
        return Int((Double(base) * barScale).rounded())
    }

    /// The bar count before `barScale`: regular levels by `regularGoal`, bosses 1.5x the level
    /// before, and Boss Rush the original boss plus `extraBars`.
    static func baseGoal(_ n: Int) -> Int {
        if n > mainLevelCount {
            let i = n - mainLevelCount - 1
            let bars = 0.3 + 0.01 * Double(i)
            return Int((Double(baseGoal(rematches[i])) * (1 + bars)).rounded())
        }
        return isBoss(n) ? Int((Double(regularGoal(n - 1)) * 1.5).rounded()) : regularGoal(n)
    }

    private static func regularGoal(_ n: Int) -> Int {
        if n <= 5 { return 15 + (n - 1) * 5 / 4 }
        if n <= 20 { return 20 + (n - 6) * 15 / 14 }
        return 30 + (n - 21) * 20 / 79
    }

    /// Boss Rush: the original boss, 20% faster and 30% more bars at level 101, and 1% more
    /// of each for every level after.
    private static func makeRematch(_ n: Int) -> MapLevel {
        let i = n - mainLevelCount - 1
        let original = makeLevel(rematches[i])
        let speed = 0.2 + 0.01 * Double(i)
        let bars = 0.3 + 0.01 * Double(i)
        let s = CGFloat(1 + speed)
        return MapLevel(
            number: n,
            zone: 10,
            boss: rematches.count + i + 1,
            goalBars: goalBars(n),
            startSpeed: original.startSpeed * s,
            speedRamp: original.speedRamp * s,
            maxSpeed: original.maxSpeed * s,
            minBarWidth: original.minBarWidth,
            maxBarWidth: original.maxBarWidth,
            hurdles: original.hurdles,
            newHurdle: nil,
            magnets: original.magnets,
            slowdowns: original.slowdowns,
            gems: original.gems,
            seed: original.seed,
            rematchOf: original.number,
            extraSpeed: speed,
            extraBars: bars,
            sawShare: SawBars.share(i)
        )
    }

    private static func makeLevel(_ n: Int) -> MapLevel {
        if n > mainLevelCount { return makeRematch(n) }
        let zone = zoneNumber(ofLevel: n)
        let bossNumber = isBoss(n) ? (n - 20) / 5 : nil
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
            goalBars: goalBars(n),
            startSpeed: start,
            speedRamp: ramp,
            maxSpeed: cap,
            minBarWidth: minW,
            maxBarWidth: maxW,
            hurdles: mix,
            newHurdle: newHurdle,
            magnets: n >= 6,
            // No slowdowns on the map: a level's speed is part of its challenge.
            slowdowns: false,
            gems: n >= 21,
            seed: 0x5EED_0000 &+ UInt64(n) &* 0x9E37_79B9,
            starGoal: starGoals[n]
        )
    }

    /// Levels whose ★★★ needs something more. Zone 1 builds up combos (level 20: a 5x and,
    /// from another drop, a 3x). The level before each boss trains for it: before a zone's
    /// first boss a skill, before its last boss landings on the zone's bar type.
    static let starGoals: [Int: StarGoal] = [
        5: .combos([2]),
        10: .combos([3]),
        15: .combos([4]),
        20: .combos([5, 3]),
        24: .combos([3]),
        29: .landOn(.side, 5),
        34: .fullBars(4),
        39: .landOn(.icy, 5),
        44: .lowCombo(3),
        49: .landOn(.bouncy, 5),
        54: .combosOf(count: 3, size: 2),
        59: .landOn(.moving, 6),
        64: .combos([5]),
        69: .landOn(.crumbling, 6),
        74: .fullBars(6),
        79: .landOn(.sticky, 6),
        84: .lowCombo(4),
        89: .landOn(.blinking, 7),
        94: .stayLow,
        99: .landOn(nil, 8),
    ]

    /// Which hurdles a level uses: its zone's new one, with older ones at low weight.
    static func hurdleMix(_ n: Int) -> ([Hurdle: Double], Hurdle?) {
        let zone = zoneNumber(ofLevel: n)
        guard zone >= 2 else { return ([:], nil) }
        if n > mainLevelCount { return (hurdleMix(rematches[n - mainLevelCount - 1]).0, nil) }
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
        // Summed in a fixed order, so a level always gets exactly the same mix.
        let total = hurdleOrder.reduce(0) { $0 + (mix[$1] ?? 0) }
        if total > 0.85 {
            for key in hurdleOrder where mix[key] != nil { mix[key]! *= 0.85 / total }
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

/// Stars for a passed level: 1 for passing, 2 with half the rings, 3 with 60–75% (by level) and no help.
enum StarRating {
    static let twoStarShare = 0.5
    /// The ring share ★★★ needs: 60% on levels 1–5, 65% on 6–10, 70% on 11–20, 75% after.
    static func threeStarShare(level: Int) -> Double {
        switch level {
        case ...5: return 0.6
        case ...10: return 0.65
        case ...20: return 0.7
        default: return 0.75
        }
    }

    static func threeStarPercent(level: Int) -> Int {
        Int((threeStarShare(level: level) * 100).rounded())
    }

    static func stars(level: Int, ringShare: Double, usedResume: Bool, usedBurst: Bool, goalMet: Bool = true) -> Int {
        if ringShare >= threeStarShare(level: level) - 1e-9, !usedResume, !usedBurst, goalMet { return 3 }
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

    /// The next star's first thing to do differently; nil when all three were earned.
    enum Missing: Equatable {
        /// This share of the rings, in percent.
        case rings(Int)
        case noResume
        case noBurst
        case goal(StarGoal)

        /// After "Next time: ".
        var text: String {
            switch self {
            case .rings(let percent): return "\(percent)% of the rings"
            case .noResume: return "no resume"
            case .noBurst: return "no Burst"
            case .goal(let goal): return goal.short
            }
        }
    }

    static func missing(level: Int, ringShare: Double, usedResume: Bool, usedBurst: Bool, goal: StarGoal? = nil, feats: LevelFeats = LevelFeats()) -> Missing? {
        if ringShare < twoStarShare { return .rings(Int((twoStarShare * 100).rounded())) }
        if ringShare < threeStarShare(level: level) - 1e-9 { return .rings(threeStarPercent(level: level)) }
        if usedResume { return .noResume }
        if usedBurst { return .noBurst }
        if let goal, !goal.isMet(feats) { return .goal(goal) }
        return nil
    }

    /// Why a star was missed, read aloud on the result screen; nil when all three were earned.
    static func missedReason(level: Int, ringShare: Double, usedResume: Bool, usedBurst: Bool, goal: StarGoal? = nil, feats: LevelFeats = LevelFeats()) -> String? {
        let percent = Int((ringShare * 100).rounded(.down))
        if ringShare < twoStarShare {
            return "★★ needs 50% of the rings: you got \(percent)%"
        }
        if ringShare < threeStarShare(level: level) - 1e-9 {
            return "★★★ needs \(threeStarPercent(level: level))% of the rings: you got \(percent)%"
        }
        if usedResume && usedBurst { return "★★★ needs no resume and no Burst" }
        if usedResume { return "★★★ needs no resume: you resumed" }
        if usedBurst { return "★★★ needs no Burst: you used Burst" }
        if let goal, !goal.isMet(feats) {
            return "★★★ needs \(goal.text): \(goal.shortfall(feats))"
        }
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
    /// What the run did toward the level's extra ★★★ goal, and that goal.
    var feats = LevelFeats()
    var starGoal: StarGoal? = nil
    let reward: LevelReward
    /// A new zone opened with this pass.
    let unlockedZone: Int?
}

/// What a map level run did that a ★★★ goal can ask for.
struct LevelFeats: Equatable {
    /// Every combo landed (2x and up), and those from a drop that started in the lower half.
    var combos: [Int] = []
    var lowCombos: [Int] = []
    /// Bars whose rings were all collected.
    var fullBars = 0
    /// Safe landings on special bars, each bar counted once.
    var landings: [Hurdle: Int] = [:]
    /// The ball went into the top quarter of the screen.
    var wentHigh = false

    var specialLandings: Int { landings.values.reduce(0, +) }
}

/// Something more a level's ★★★ needs, on top of the ring share and no resume.
enum StarGoal: Equatable {
    /// Combos at least these big, each from its own drop.
    case combos([Int])
    /// A combo this big from a drop that started in the lower half (the double-score one).
    case lowCombo(Int)
    /// Several combos, each at least `size`.
    case combosOf(count: Int, size: Int)
    /// Collect every ring on this many bars.
    case fullBars(Int)
    /// Land on this many bars of one type; nil means any special bar.
    case landOn(Hurdle?, Int)
    /// Never go into the top quarter of the screen.
    case stayLow

    func isMet(_ f: LevelFeats) -> Bool {
        switch self {
        case .combos(let goals):
            let goals = goals.sorted(by: >)
            let combos = f.combos.sorted(by: >)
            guard combos.count >= goals.count else { return false }
            return zip(goals, combos).allSatisfy { $1 >= $0 }
        case .lowCombo(let size):
            return (f.lowCombos.max() ?? 0) >= size
        case .combosOf(let count, let size):
            return f.combos.filter { $0 >= size }.count >= count
        case .fullBars(let count):
            return f.fullBars >= count
        case .landOn(let hurdle, let count):
            return landed(on: hurdle, f) >= count
        case .stayLow:
            return !f.wentHigh
        }
    }

    /// Can no longer be met this run.
    func isLost(_ f: LevelFeats) -> Bool {
        self == .stayLow && f.wentHigh
    }

    /// For the level card and the result: "a 3x combo", "land on 5 icy bars".
    var text: String {
        switch self {
        case .combos(let goals):
            return goals.sorted(by: >).map { "a \($0)x combo" }.joined(separator: " and ")
        case .lowCombo(let size):
            return "a \(size)x combo from the lower half"
        case .combosOf(let count, let size):
            return "\(count) combos of \(size)x or more"
        case .fullBars(let count):
            return "every ring on \(count) bars"
        case .landOn(let hurdle, let count):
            if hurdle == .blinking { return "falling through \(count) ghost bars" }
            return "landing on \(count) \(hurdle.map { $0.title.lowercased() } ?? "special bars")"
        case .stayLow:
            return "staying out of the top quarter"
        }
    }

    /// A few words, beside a picture: "5x + 3x combos", "land on 5 icy bars".
    var short: String {
        switch self {
        case .combos(let goals):
            return goals.sorted(by: >).map { "\($0)x" }.joined(separator: " + ") + (goals.count == 1 ? " combo" : " combos")
        case .lowCombo(let size):
            return "\(size)x combo from low down"
        case .combosOf(let count, let size):
            return "\(count) combos of \(size)x"
        case .fullBars(let count):
            return "all rings on \(count) bars"
        case .landOn(let hurdle, let count):
            if hurdle == .blinking { return "fall through \(count) ghost bars" }
            return "land on \(count) \(hurdle.map { $0.title.lowercased() } ?? "special bars")"
        case .stayLow:
            return "keep out of the top"
        }
    }

    /// The in-game chip: "4x", "Icy 3/5", "Full 2/4".
    func chip(_ f: LevelFeats) -> String {
        switch self {
        case .combos(let goals):
            return goals.sorted(by: >).map { "\($0)x" }.joined(separator: " + ")
        case .lowCombo(let size):
            return "Low \(size)x"
        case .combosOf(let count, let size):
            return "\(size)x+ \(min(count, f.combos.filter { $0 >= size }.count))/\(count)"
        case .fullBars(let count):
            return "Full \(min(count, f.fullBars))/\(count)"
        case .landOn(let hurdle, let count):
            let name = hurdle.map { $0.title.replacingOccurrences(of: " bars", with: "") } ?? "Special"
            return "\(name) \(min(count, landed(on: hurdle, f)))/\(count)"
        case .stayLow:
            return "Stay low"
        }
    }

    /// What the run got, after a missed goal: "your best was 2x".
    func shortfall(_ f: LevelFeats) -> String {
        switch self {
        case .combos:
            return f.combos.max().map { "your best was \($0)x" } ?? "you landed none"
        case .lowCombo:
            return f.lowCombos.max().map { "your best was \($0)x" } ?? "you landed none"
        case .combosOf(_, let size):
            return "you landed \(f.combos.filter { $0 >= size }.count)"
        case .fullBars:
            return "you cleared \(f.fullBars)"
        case .landOn(let hurdle, _):
            return "you \(hurdle == .blinking ? "fell through" : "landed on") \(landed(on: hurdle, f))"
        case .stayLow:
            return "you went too high"
        }
    }

    private func landed(on hurdle: Hurdle?, _ f: LevelFeats) -> Int {
        hurdle.map { f.landings[$0] ?? 0 } ?? f.specialLandings
    }
}
