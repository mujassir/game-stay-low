import Foundation
import Combine

/// One level's best result.
struct LevelRecord: Codable, Equatable {
    var stars = 0
    var bestRingShare = 0.0
    var passes = 0
}

/// Map progress: each level's best result, and the boss bonuses already paid.
/// Merging keeps the best of each, so two devices never lose a star.
struct MapProgress: CloudMergeable {
    /// Keyed by level number as text, so the JSON stays a plain object.
    var records: [String: LevelRecord] = [:]
    var bonusPaid: Set<Int> = []

    func record(_ level: Int) -> LevelRecord {
        records[String(level)] ?? LevelRecord()
    }

    func stars(_ level: Int) -> Int {
        record(level).stars
    }

    func passed(_ level: Int) -> Bool {
        stars(level) > 0
    }

    var totalStars: Int {
        records.values.reduce(0) { $0 + $1.stars }
    }

    var levelsPassed: Int {
        records.values.filter { $0.stars > 0 }.count
    }

    func zoneStars(_ zone: MapZone) -> Int {
        zone.levels.reduce(0) { $0 + stars($1) }
    }

    func zoneFullyPassed(_ zone: MapZone) -> Bool {
        zone.levels.allSatisfy { passed($0) }
    }

    /// A zone opens when every level of the one before has a star and it holds enough stars.
    func isZoneOpen(_ number: Int) -> Bool {
        guard number > 1 else { return true }
        let previous = LevelMap.zone(number - 1)
        let zone = LevelMap.zone(number)
        return isZoneOpen(number - 1)
            && zoneFullyPassed(previous)
            && zoneStars(previous) >= zone.starsToEnter
    }

    func isUnlocked(_ level: Int) -> Bool {
        guard level > 1 else { return true }
        let zone = LevelMap.zone(LevelMap.zoneNumber(ofLevel: level))
        if level == zone.levels.lowerBound {
            return isZoneOpen(zone.number)
        }
        return isZoneOpen(zone.number) && passed(level - 1)
    }

    /// The next level to play: the first open one not passed yet, else the last open one.
    var currentLevel: Int {
        // Zone by zone: inside an open zone each level opens once the one before is passed,
        // so only the zones' doors need checking. (Level by level with `isUnlocked` checks
        // every zone before it again for each level, which the map felt.)
        var lastOpen = 1
        for zone in LevelMap.zones {
            guard isZoneOpen(zone.number) else { break }
            for n in zone.levels {
                if !passed(n) { return n }
                lastOpen = n
            }
        }
        return lastOpen
    }

    /// Records a pass. Returns the stars held before it.
    @discardableResult
    mutating func recordPass(level: Int, stars: Int, ringShare: Double) -> Int {
        var record = self.record(level)
        let before = record.stars
        record.stars = max(record.stars, stars)
        record.bestRingShare = max(record.bestRingShare, ringShare)
        record.passes += 1
        records[String(level)] = record
        return before
    }

    func merged(with other: MapProgress) -> MapProgress {
        var result = self
        for (key, theirs) in other.records {
            let mine = records[key] ?? LevelRecord()
            result.records[key] = LevelRecord(
                stars: max(mine.stars, theirs.stars),
                bestRingShare: max(mine.bestRingShare, theirs.bestRingShare),
                passes: max(mine.passes, theirs.passes)
            )
        }
        result.bonusPaid.formUnion(other.bonusPaid)
        return result
    }
}

/// The title at the end of the map.
enum MapTitle: Equatable {
    /// Every level passed.
    case champion
    /// Every level passed with all three stars.
    case legend
}

extension MapProgress {
    var title: MapTitle? {
        guard levelsPassed >= LevelMap.levelCount else { return nil }
        return totalStars >= LevelMap.maxStars ? .legend : .champion
    }
}

/// Saves map progress on the phone and in iCloud.
@MainActor
final class MapProgressStore: ObservableObject {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = MapProgressStore()

    @Published private(set) var progress: MapProgress

    private let defaults = UserDefaults.player
    private let key = "map.progress.v1"
    private let cloudKey = "map.sync.v1"

    init() {
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode(MapProgress.self, from: data) {
            progress = saved
        } else {
            progress = MapProgress()
        }
        CloudSync.shared.observe(cloudKey) { [weak self] in
            self?.syncWithCloud()
        }
        syncWithCloud()
    }

    /// Records a passed level, pays its rewards and returns the result for the screens.
    func recordPass(
        level: MapLevel,
        ringShare: Double,
        runRings: Int,
        runGems: Int,
        usedResume: Bool,
        usedBurst: Bool,
        feats: LevelFeats = LevelFeats()
    ) -> LevelResult {
        let zonesOpenBefore = Set(LevelMap.zones.map(\.number).filter { progress.isZoneOpen($0) })
        let goalMet = level.starGoal?.isMet(feats) ?? true
        let stars = StarRating.stars(level: level.number, ringShare: ringShare, usedResume: usedResume, usedBurst: usedBurst, goalMet: goalMet)
        let firstPass = !progress.passed(level.number)
        var reward = LevelReward.compute(
            level: level,
            stars: stars,
            previousStars: progress.stars(level.number),
            firstPass: firstPass,
            runRings: runRings,
            runGems: runGems
        )
        // Paid once, even if two devices both made a first pass.
        if reward.bonusGems > 0, progress.bonusPaid.contains(level.number) {
            reward.bonusGems = 0
        }
        let previous = progress.recordPass(level: level.number, stars: stars, ringShare: ringShare)
        if reward.bonusGems > 0 {
            progress.bonusPaid.insert(level.number)
        }
        save()

        let bank = LocalLeaderboard.shared
        let rings = reward.extraRings + reward.newStarRings
        if rings > 0 { bank.recordRings(rings) }
        let gems = reward.extraGems + reward.bonusGems
        if gems > 0 { bank.recordGems(gems) }

        let opened = LevelMap.zones.map(\.number).first { progress.isZoneOpen($0) && !zonesOpenBefore.contains($0) }
        return LevelResult(
            level: level.number,
            stars: stars,
            previousStars: previous,
            firstPass: firstPass,
            ringShare: ringShare,
            runRings: runRings,
            runGems: runGems,
            usedResume: usedResume,
            usedBurst: usedBurst,
            feats: feats,
            starGoal: level.starGoal,
            reward: reward,
            unlockedZone: opened
        )
    }

    private func syncWithCloud() {
        let merged = CloudSync.shared.sync(progress, forKey: cloudKey)
        guard merged != progress else { return }
        progress = merged
        saveLocally()
    }

    private func save() {
        saveLocally()
        _ = CloudSync.shared.sync(progress, forKey: cloudKey)
    }

    private func saveLocally() {
        if let data = try? JSONEncoder().encode(progress) {
            defaults.set(data, forKey: key)
        }
    }

    #if DEBUG
    func debugSet(_ progress: MapProgress) {
        self.progress = progress
        saveLocally()
    }
    #endif
}
