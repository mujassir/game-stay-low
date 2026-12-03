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

    // MARK: Published state

    /// Auto Burst saves left. They never expire.
    @Published private(set) var autoBurstSaves = 0
    /// Head start uses left, by level.
    @Published private(set) var headStartUses: [HeadStart: Int] = [:]
    /// When each bought look runs out (seconds since 1970), by `LookStyle.ownershipID`.
    /// Looks are only sold for a time; an entry stays after it runs out.
    @Published private(set) var lookEnds: [String: Double] = [:]
    /// When each doubler ends (seconds since 1970); 0 if never bought.
    @Published private(set) var doublerEnds: [Doubler: Double] = [:]
    @Published private(set) var prefs = ShopPrefs()

    // MARK: Reading

    var autoBurstEnabled: Bool {
        get { prefs.autoBurstEnabled }
        set { changePrefs { $0.autoBurstEnabled = newValue } }
    }

    /// Auto Burst will fire if Burst is full when the ball would die.
    var autoBurstArmed: Bool { autoBurstEnabled && autoBurstSaves > 0 }

    var burstStyle: BurstStyle { worn(BurstStyle.self) }
    var landingStyle: LandingStyle { worn(LandingStyle.self) }
    var barStyle: BarStyle { worn(BarStyle.self) }

    /// Classic, or the style picked in Inventory while its time lasts.
    func worn<Style: LookStyle>(_ type: Style.Type, now: Date = Date()) -> Style {
        guard let style = picked(Style.self), owns(style, now: now) else { return Style.classic }
        return style
    }

    /// The style picked in Inventory, even if its time ran out.
    func picked<Style: LookStyle>(_ type: Style.Type) -> Style? {
        prefs.worn[Style.kind.rawValue].flatMap(Style.init(rawValue:))
    }

    /// Classic, or a bought style with time left.
    func owns<Style: LookStyle>(_ style: Style, now: Date = Date()) -> Bool {
        style.isClassic || remaining(style, now: now) > 0
    }

    /// Bought at some point, running or not.
    func everBought<Style: LookStyle>(_ style: Style) -> Bool {
        lookEnds[style.ownershipID] != nil
    }

    /// Seconds left on a look; 0 when it isn't running.
    func remaining<Style: LookStyle>(_ style: Style, now: Date = Date()) -> TimeInterval {
        max(0, (lookEnds[style.ownershipID] ?? 0) - now.timeIntervalSince1970)
    }

    func wear<Style: LookStyle>(_ style: Style) {
        guard owns(style) else { return }
        changePrefs { $0.worn[Style.kind.rawValue] = style.rawValue }
    }

    /// Seconds left on a doubler; 0 when it isn't running.
    func remaining(_ doubler: Doubler, now: Date = Date()) -> TimeInterval {
        max(0, (doublerEnds[doubler] ?? 0) - now.timeIntervalSince1970)
    }

    func isActive(_ doubler: Doubler, now: Date = Date()) -> Bool {
        remaining(doubler, now: now) > 0
    }

    /// The head start picked for the next run, if any.
    var nextHeadStart: HeadStart? {
        get { prefs.nextHeadStart.flatMap(HeadStart.init(rawValue:)) }
        set { changePrefs { $0.nextHeadStart = newValue?.rawValue } }
    }

    /// Best level the player has reached, for head start limits.
    var bestLevel: Int {
        max(
            ChallengeStore.shared.progress.overall.bestLevel,
            LocalLeaderboard.shared.entries.map(\.level).max() ?? 0
        )
    }

    func canUse(_ headStart: HeadStart) -> Bool {
        bestLevel >= headStart.requiredBestLevel
    }

    // MARK: Buying

    /// Pays the gems and adds the saves. False if the player can't afford it.
    @discardableResult
    func buy(_ pack: AutoBurstPack) -> Bool {
        guard LocalLeaderboard.shared.spendGems(pack.gems) else { return false }
        changeCounts { $0[Counter.autoBurstBought, default: 0] += pack.saves }
        return true
    }

    /// Starts the look's time, or adds it to time already running.
    @discardableResult
    func buy<Style: LookStyle>(_ style: Style, pass: TimePass) -> Bool {
        guard !style.isClassic, LocalLeaderboard.shared.spendGems(pass.gems) else { return false }
        let now = Date().timeIntervalSince1970
        lookEnds[style.ownershipID] = max(now, lookEnds[style.ownershipID] ?? 0) + pass.duration
        saveLocally()
        // Wear what was just bought.
        wear(style)
        syncWithCloud()
        return true
    }

    /// Starts the doubler, or adds the time to one already running.
    @discardableResult
    func buy(_ doubler: Doubler, pack: Doubler.Pack) -> Bool {
        guard LocalLeaderboard.shared.spendGems(pack.gems) else { return false }
        let now = Date().timeIntervalSince1970
        doublerEnds[doubler] = max(now, doublerEnds[doubler] ?? 0) + pack.duration
        saveLocally()
        syncWithCloud()
        return true
    }

    @discardableResult
    func buy(_ headStart: HeadStart) -> Bool {
        guard canUse(headStart), LocalLeaderboard.shared.spendGems(headStart.gems) else { return false }
        changeCounts { $0[Counter.headStartBought(headStart), default: 0] += 1 }
        return true
    }

    // MARK: Using

    /// Uses one save if Auto Burst is on and one is left.
    func useAutoBurstSave() -> Bool {
        guard autoBurstArmed else { return false }
        changeCounts { $0[Counter.autoBurstUsed, default: 0] += 1 }
        return true
    }

    /// At the start of a run: spends one use of the chosen head start and returns it.
    func takeHeadStart() -> HeadStart? {
        guard let choice = nextHeadStart,
              (headStartUses[choice] ?? 0) > 0,
              canUse(choice) else { return nil }
        changeCounts { $0[Counter.headStartUsed(choice), default: 0] += 1 }
        // Out of uses: back to Off, so the next run isn't silently a normal one.
        if (headStartUses[choice] ?? 0) == 0 {
            nextHeadStart = nil
        }
        return choice
    }

    // MARK: - Saving

    private enum Keys {
        static let ledgers = "shop.ledgers.v2"
        static let looks = "shop.lookEnds.v1"
        static let doublers = "shop.doublerEnds.v1"
        static let prefs = "shop.prefs.v1"
        static let cloud = "shop.sync.v3"
    }

    /// Names of the counters in each install's ledger. Each only grows.
    private enum Counter {
        static let autoBurstBought = "autoBurst.bought"
        static let autoBurstUsed = "autoBurst.used"
        static func headStartBought(_ h: HeadStart) -> String { "headStart\(h.level).bought" }
        static func headStartUsed(_ h: HeadStart) -> String { "headStart\(h.level).used" }
    }

    /// Counters by install, so two devices can combine them.
    private var ledgers: [String: [String: Int]] = [:]
    private var isApplyingCloud = false

    private init() {
        let defaults = UserDefaults.standard
        let decoder = JSONDecoder()
        if let data = defaults.data(forKey: Keys.ledgers),
           let saved = try? decoder.decode([String: [String: Int]].self, from: data) {
            ledgers = saved
        }
        if let data = defaults.data(forKey: Keys.looks),
           let saved = try? decoder.decode([String: Double].self, from: data) {
            lookEnds = saved
        }
        if let data = defaults.data(forKey: Keys.doublers),
           let saved = try? decoder.decode([String: Double].self, from: data) {
            doublerEnds = Dictionary(uniqueKeysWithValues: saved.compactMap { key, value in
                Doubler(rawValue: key).map { ($0, value) }
            })
        }
        if let data = defaults.data(forKey: Keys.prefs),
           let saved = try? decoder.decode(ShopPrefs.self, from: data) {
            prefs = saved
        }
        applyTotals()
        CloudSync.shared.observe(Keys.cloud) { [weak self] in
            self?.syncWithCloud()
        }
        syncWithCloud()
    }

    private func changeCounts(_ change: (inout [String: Int]) -> Void) {
        let id = CloudSync.shared.deviceID
        var mine = ledgers[id] ?? [:]
        change(&mine)
        ledgers[id] = mine
        applyTotals()
        saveLocally()
        syncWithCloud()
    }

    /// A choice made on this device becomes the newest.
    private func changePrefs(_ change: (inout ShopPrefs) -> Void) {
        var updated = prefs
        change(&updated)
        guard updated != prefs else { return }
        updated.updatedAt = Date().timeIntervalSince1970
        updated.updatedBy = CloudSync.shared.deviceID
        prefs = updated
        saveLocally()
        syncWithCloud()
    }

    private func total(_ key: String) -> Int {
        ledgers.values.reduce(0) { $0 + ($1[key] ?? 0) }
    }

    private func applyTotals() {
        autoBurstSaves = max(0, total(Counter.autoBurstBought) - total(Counter.autoBurstUsed))
        var uses: [HeadStart: Int] = [:]
        for option in HeadStart.allCases {
            uses[option] = max(0, total(Counter.headStartBought(option)) - total(Counter.headStartUsed(option)))
        }
        headStartUses = uses
    }

    private func saveLocally() {
        let defaults = UserDefaults.standard
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(ledgers) { defaults.set(data, forKey: Keys.ledgers) }
        if let data = try? encoder.encode(lookEnds) { defaults.set(data, forKey: Keys.looks) }
        let ends = Dictionary(uniqueKeysWithValues: doublerEnds.map { ($0.key.rawValue, $0.value) })
        if let data = try? encoder.encode(ends) { defaults.set(data, forKey: Keys.doublers) }
        if let data = try? encoder.encode(prefs) { defaults.set(data, forKey: Keys.prefs) }
    }

    private var snapshot: ShopSnapshot {
        ShopSnapshot(
            ledgers: ledgers,
            lookEnds: lookEnds,
            doublerEnds: Dictionary(uniqueKeysWithValues: doublerEnds.map { ($0.key.rawValue, $0.value) }),
            prefs: prefs
        )
    }

    private func syncWithCloud() {
        guard !isApplyingCloud else { return }
        let local = snapshot
        let merged = CloudSync.shared.sync(local, forKey: Keys.cloud)
        guard merged != local else { return }
        isApplyingCloud = true
        defer { isApplyingCloud = false }
        ledgers = merged.ledgers
        lookEnds = merged.lookEnds
        doublerEnds = Dictionary(uniqueKeysWithValues: merged.doublerEnds.compactMap { key, value in
            Doubler(rawValue: key).map { ($0, value) }
        })
        prefs = merged.prefs
        applyTotals()
        saveLocally()
    }
}

/// Choices in Inventory. The most recent change wins across devices.
struct ShopPrefs: Codable, Equatable {
    var autoBurstEnabled = true
    /// Worn style by `LookKind` raw value.
    var worn: [String: String] = [:]
    /// Head start level for the next run; nil is Off.
    var nextHeadStart: Int?
    var updatedAt: Double = 0
    var updatedBy = ""
}

/// What the Shop keeps in iCloud.
struct ShopSnapshot: CloudMergeable {
    var ledgers: [String: [String: Int]]
    var lookEnds: [String: Double]
    var doublerEnds: [String: Double]
    var prefs: ShopPrefs

    func merged(with other: ShopSnapshot) -> ShopSnapshot {
        let newer = (prefs.updatedAt, prefs.updatedBy) >= (other.prefs.updatedAt, other.prefs.updatedBy) ? prefs : other.prefs
        return ShopSnapshot(
            // Counters only grow: keep the larger of each.
            ledgers: ledgers.merging(other.ledgers) { mine, theirs in
                mine.merging(theirs) { max($0, $1) }
            },
            // The later end time.
            lookEnds: lookEnds.merging(other.lookEnds) { max($0, $1) },
            doublerEnds: doublerEnds.merging(other.doublerEnds) { max($0, $1) },
            prefs: newer
        )
    }
}
