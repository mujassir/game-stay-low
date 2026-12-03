import Foundation
import Combine

/// Items bought with gems in the Shop. Gems are earned only; nothing is sold for money.
@MainActor
final class ShopStore: ObservableObject {
    static let shared = ShopStore()

    /// Auto Burst saves: one is used each time Auto Burst fires.
    struct AutoBurstPack: Identifiable, Equatable {
        let saves: Int
        let gems: Int

        var id: Int { saves }
    }

    static let autoBurstPacks = [
        AutoBurstPack(saves: 3, gems: 10),
        AutoBurstPack(saves: 10, gems: 25)
    ]

    /// Saves left. They never expire.
    @Published private(set) var autoBurstSaves = 0

    /// When off, Burst is kept for the player to fire and no saves are used.
    @Published var autoBurstEnabled = true {
        didSet {
            guard autoBurstEnabled != oldValue, !isApplyingCloud else { return }
            let defaults = UserDefaults.standard
            defaults.set(autoBurstEnabled, forKey: Keys.enabled)
            defaults.set(Date().timeIntervalSince1970, forKey: Keys.enabledUpdatedAt)
            defaults.set(CloudSync.shared.deviceID, forKey: Keys.enabledUpdatedBy)
            syncWithCloud()
        }
    }

    /// Auto Burst will fire if Burst is full when the ball would die.
    var autoBurstArmed: Bool { autoBurstEnabled && autoBurstSaves > 0 }

    private enum Keys {
        static let ledgers = "shop.autoBurstLedgers.v1"
        static let enabled = "shop.autoBurstEnabled.v1"
        static let enabledUpdatedAt = "shop.autoBurstEnabledUpdatedAt.v1"
        static let enabledUpdatedBy = "shop.autoBurstEnabledUpdatedBy.v1"
        static let cloud = "shop.sync.v1"
    }

    /// Saves bought and used, by install, so two devices can combine them.
    private var ledgers: [String: SavesLedger] = [:]
    private var isApplyingCloud = false

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Keys.ledgers),
           let saved = try? JSONDecoder().decode([String: SavesLedger].self, from: data) {
            ledgers = saved
        }
        if defaults.object(forKey: Keys.enabled) != nil {
            autoBurstEnabled = defaults.bool(forKey: Keys.enabled)
        }
        applyTotals()
        CloudSync.shared.observe(Keys.cloud) { [weak self] in
            self?.syncWithCloud()
        }
        syncWithCloud()
    }

    /// Pays the gems and adds the saves. False if the player can't afford it.
    @discardableResult
    func buy(_ pack: AutoBurstPack) -> Bool {
        guard LocalLeaderboard.shared.spendGems(pack.gems) else { return false }
        updateLedger { $0.bought += pack.saves }
        return true
    }

    /// Uses one save if Auto Burst is on and one is left.
    func useAutoBurstSave() -> Bool {
        guard autoBurstArmed else { return false }
        updateLedger { $0.used += 1 }
        return true
    }

    // MARK: - Saving

    private func updateLedger(_ change: (inout SavesLedger) -> Void) {
        let id = CloudSync.shared.deviceID
        var mine = ledgers[id] ?? SavesLedger()
        change(&mine)
        ledgers[id] = mine
        saveLedgers()
        syncWithCloud()
    }

    private func applyTotals() {
        autoBurstSaves = max(0, ledgers.values.reduce(0) { $0 + $1.bought - $1.used })
    }

    private func saveLedgers() {
        applyTotals()
        if let data = try? JSONEncoder().encode(ledgers) {
            UserDefaults.standard.set(data, forKey: Keys.ledgers)
        }
    }

    private var snapshot: ShopSnapshot {
        let defaults = UserDefaults.standard
        return ShopSnapshot(
            ledgers: ledgers,
            autoBurstEnabled: autoBurstEnabled,
            enabledUpdatedAt: defaults.double(forKey: Keys.enabledUpdatedAt),
            enabledUpdatedBy: defaults.string(forKey: Keys.enabledUpdatedBy) ?? ""
        )
    }

    private func syncWithCloud() {
        let local = snapshot
        let merged = CloudSync.shared.sync(local, forKey: Keys.cloud)
        guard merged != local else { return }
        if merged.ledgers != ledgers {
            ledgers = merged.ledgers
            saveLedgers()
        }
        let defaults = UserDefaults.standard
        defaults.set(merged.autoBurstEnabled, forKey: Keys.enabled)
        defaults.set(merged.enabledUpdatedAt, forKey: Keys.enabledUpdatedAt)
        defaults.set(merged.enabledUpdatedBy, forKey: Keys.enabledUpdatedBy)
        isApplyingCloud = true
        autoBurstEnabled = merged.autoBurstEnabled
        isApplyingCloud = false
    }
}

/// Auto Burst saves one install has bought and used. Both only grow.
struct SavesLedger: Codable, Equatable {
    var bought = 0
    var used = 0

    func merged(with other: SavesLedger) -> SavesLedger {
        SavesLedger(bought: max(bought, other.bought), used: max(used, other.used))
    }
}

/// What the Shop keeps in iCloud. The on/off switch: the most recent change wins.
struct ShopSnapshot: CloudMergeable {
    var ledgers: [String: SavesLedger]
    var autoBurstEnabled: Bool
    var enabledUpdatedAt: Double
    var enabledUpdatedBy: String

    func merged(with other: ShopSnapshot) -> ShopSnapshot {
        var result = (enabledUpdatedAt, enabledUpdatedBy) >= (other.enabledUpdatedAt, other.enabledUpdatedBy) ? self : other
        result.ledgers = ledgers.merging(other.ledgers) { $0.merged(with: $1) }
        return result
    }
}
