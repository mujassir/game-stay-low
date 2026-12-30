import Foundation
import Combine

/// Hearts for map levels (#56): a try at a level not yet passed, from Zone 2 on, costs one,
/// and they come back over time. Pure logic, worked out from timestamps so it stays right
/// after the app is killed or the phone restarts.
struct Hearts: Codable, Equatable {
    static let max = 5
    /// One heart back every 20 minutes.
    static let refill: TimeInterval = 20 * 60
    /// Gems to fill every heart at once.
    static let refillGems = 15

    var count = max
    /// When the next missing heart began refilling; nil while full.
    var refillStart: Date?

    var isFull: Bool { count >= Self.max }

    /// Adds the hearts that came back by `now`. A clock moved back gives nothing.
    mutating func settle(now: Date) {
        guard count < Self.max, let start = refillStart else {
            count = min(count, Self.max)
            refillStart = nil
            return
        }
        if now < start {
            // Clock moved back: nothing comes back, and the timer keeps its start so
            // moving the clock forward again gives nothing either. A start more than one
            // refill ahead (the clock was wrong when it was set) moves to now.
            if start.timeIntervalSince(now) > Self.refill { refillStart = now }
            return
        }
        let gained = Int(now.timeIntervalSince(start) / Self.refill)
        guard gained > 0 else { return }
        count = min(Self.max, count + gained)
        refillStart = isFull ? nil : start.addingTimeInterval(Double(gained) * Self.refill)
    }

    func settled(now: Date) -> Hearts {
        var copy = self
        copy.settle(now: now)
        return copy
    }

    /// Takes one heart. False with none left.
    mutating func spend(now: Date) -> Bool {
        settle(now: now)
        guard count > 0 else { return false }
        if isFull { refillStart = now }
        count -= 1
        return true
    }

    /// Gives one heart back, never above the max. The refill timer keeps its progress.
    mutating func refund(now: Date) {
        settle(now: now)
        guard !isFull else { return }
        count += 1
        if isFull { refillStart = nil }
    }

    mutating func refillAll() {
        count = Self.max
        refillStart = nil
    }

    /// When the next heart comes back; nil while full.
    func nextHeart(now: Date) -> Date? {
        let current = settled(now: now)
        return current.refillStart.map { $0.addingTimeInterval(Self.refill) }
    }

    /// When every heart is back; nil while full.
    func fullAt(now: Date) -> Date? {
        let current = settled(now: now)
        return current.refillStart.map { $0.addingTimeInterval(Double(Self.max - current.count) * Self.refill) }
    }

    /// Whether a try at `level` costs a heart: not passed yet and past Zone 1.
    static func costs(level: Int, progress: MapProgress) -> Bool {
        LevelMap.zoneNumber(ofLevel: level) > 1 && !progress.passed(level)
    }
}

/// Keeps the hearts on this device only. Not synced: merging two devices' hearts
/// would hand out extra ones.
@MainActor
final class HeartsStore: ObservableObject {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = HeartsStore()

    @Published private(set) var hearts: Hearts
    /// The level whose current try has a heart riding on it; refunded on a pass.
    private(set) var chargedLevel: Int?

    private let defaults = UserDefaults.player
    private let key = "hearts.v1"

    init() {
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode(Hearts.self, from: data) {
            hearts = saved.settled(now: .now)
        } else {
            hearts = Hearts()
        }
    }

    /// Hearts as of now, without saving.
    var current: Hearts { hearts.settled(now: .now) }

    func costs(_ level: Int) -> Bool {
        Hearts.costs(level: level, progress: MapProgressStore.shared.progress)
    }

    func canStart(_ level: Int) -> Bool {
        !costs(level) || current.count > 0
    }

    /// Takes a heart for a try at `level` if it costs one. False with none left.
    func charge(_ level: Int) -> Bool {
        guard costs(level) else {
            chargedLevel = nil
            return true
        }
        var updated = hearts
        guard updated.spend(now: .now) else { return false }
        hearts = updated
        chargedLevel = level
        save()
        return true
    }

    /// A passed level gets its heart back.
    func refundIfCharged(_ level: Int) {
        guard chargedLevel == level else { return }
        chargedLevel = nil
        hearts.refund(now: .now)
        save()
    }

    /// Fills every heart for `Hearts.refillGems` gems.
    func buyRefill() -> Bool {
        guard !current.isFull, LocalLeaderboard.shared.spendGems(Hearts.refillGems) else { return false }
        hearts.refillAll()
        save()
        return true
    }

    private func save() {
        if let data = try? JSONEncoder().encode(hearts) {
            defaults.set(data, forKey: key)
        }
        GameNotifications.shared.planHearts()
    }

    #if DEBUG
    func debugSet(_ hearts: Hearts) {
        self.hearts = hearts
        save()
    }
    #endif
}
