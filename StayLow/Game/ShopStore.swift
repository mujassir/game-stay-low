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
        AutoBurstPack(saves: 1, gems: 4),
        AutoBurstPack(saves: 3, gems: 10),
        AutoBurstPack(saves: 5, gems: 15)
    ]

    /// What paid for an Auto Burst.
    enum AutoBurstSource: Equatable {
        case save
        case pass(AutoBurstPass)
    }

    // MARK: Published state

    /// Auto Burst saves left. They never expire.
    @Published private(set) var autoBurstSaves = 0
    /// Head start uses left, by level.
    @Published private(set) var headStartUses: [HeadStart: Int] = [:]
    /// The 2× Speed button, a one-time unlock.
    @Published private(set) var ownsDoubleSpeed = false
    /// When each bought look runs out (seconds since 1970), by `LookStyle.ownershipID`.
    /// Looks are only sold for a time; an entry stays after it runs out.
    @Published private(set) var lookEnds: [String: Double] = [:]
    /// When each doubler ends (seconds since 1970); 0 if never bought.
    @Published private(set) var doublerEnds: [Doubler: Double] = [:]
    /// When each Auto Burst pass ends (seconds since 1970), by `AutoBurstPass` raw value.
    @Published private(set) var autoBurstPassEnds: [String: Double] = [:]
    @Published private(set) var prefs = ShopPrefs()

    /// Passes running when this run started; they last until it ends.
    @Published private(set) var runPasses: Set<AutoBurstPass> = []
    /// The 1-per-run pass already saved the ball this run.
    @Published private(set) var oncePerRunUsed = false

    // MARK: Reading

    var autoBurstEnabled: Bool {
        get { prefs.autoBurstEnabled }
        set { changePrefs { $0.autoBurstEnabled = newValue } }
    }

    /// Auto Burst will fire this run if Burst is full when the ball would die.
    var autoBurstArmed: Bool { autoBurstEnabled && (passReady || autoBurstSaves > 0) }

    /// A pass can pay for the next Auto Burst this run.
    private var passReady: Bool {
        runPasses.contains(.unlimited) || (runPasses.contains(.oncePerRun) && !oncePerRunUsed)
    }

    /// The badge on the Burst button during a run: "∞", or how many saves are ready.
    var autoBurstBadge: String {
        if runPasses.contains(.unlimited) { return "∞" }
        let pass = runPasses.contains(.oncePerRun) && !oncePerRunUsed ? 1 : 0
        return "×\(autoBurstSaves + pass)"
    }

    /// Seconds left on an Auto Burst pass; 0 when it isn't running.
    func remaining(_ pass: AutoBurstPass, now: Date = Date()) -> TimeInterval {
        max(0, (autoBurstPassEnds[pass.rawValue] ?? 0) - now.timeIntervalSince1970)
    }

    func isActive(_ pass: AutoBurstPass, now: Date = Date()) -> Bool {
        remaining(pass, now: now) > 0
    }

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

    /// Best level needed before 2× Speed can be bought.
    static let doubleSpeedRequiredLevel = 10
    static let doubleSpeedGems = 5

    var canBuyDoubleSpeed: Bool {
        !ownsDoubleSpeed && bestLevel >= Self.doubleSpeedRequiredLevel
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

    /// Starts the pass, or adds the hour to one already running.
    @discardableResult
    func buy(_ pass: AutoBurstPass) -> Bool {
        guard LocalLeaderboard.shared.spendGems(pass.gems) else { return false }
        let now = Date().timeIntervalSince1970
        autoBurstPassEnds[pass.rawValue] = max(now, autoBurstPassEnds[pass.rawValue] ?? 0) + pass.duration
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

    /// Unlocks the 2× button for good. False if locked, owned or the player can't afford it.
    @discardableResult
    func buyDoubleSpeed() -> Bool {
        guard canBuyDoubleSpeed, LocalLeaderboard.shared.spendGems(Self.doubleSpeedGems) else { return false }
        changeCounts { $0[Counter.doubleSpeedBought, default: 0] += 1 }
        return true
    }

    /// Once, after the update that made 2× Speed an unlock: players already past level 10 keep it free.
    func grantDoubleSpeedToExistingPlayers() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Keys.doubleSpeedMigrated) else { return }
        defaults.set(true, forKey: Keys.doubleSpeedMigrated)
        guard !ownsDoubleSpeed, bestLevel >= Self.doubleSpeedRequiredLevel else { return }
        changeCounts { $0[Counter.doubleSpeedGranted, default: 0] += 1 }
    }

    // MARK: Using

    /// At the start of a run: notes the passes running now, so one ending mid-run lasts until the run ends.
    func startRun() {
        runPasses = Set(AutoBurstPass.allCases.filter { isActive($0) })
        oncePerRunUsed = false
    }

    /// Pays for an Auto Burst if it's on: a pass first, so saves wait for later. Nil if nothing can pay.
    func useAutoBurst() -> AutoBurstSource? {
        guard autoBurstEnabled else { return nil }
        if runPasses.contains(.unlimited) { return .pass(.unlimited) }
        if runPasses.contains(.oncePerRun), !oncePerRunUsed {
            oncePerRunUsed = true
            return .pass(.oncePerRun)
        }
        guard autoBurstSaves > 0 else { return nil }
        changeCounts { $0[Counter.autoBurstUsed, default: 0] += 1 }
        return .save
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
        static let passes = "shop.autoBurstPassEnds.v1"
        static let cloud = "shop.sync.v4"
        static let doubleSpeedMigrated = "shop.doubleSpeedMigrated.v1"
    }

    /// Names of the counters in each install's ledger. Each only grows.
    private enum Counter {
        static let autoBurstBought = "autoBurst.bought"
        static let autoBurstUsed = "autoBurst.used"
        static func headStartBought(_ h: HeadStart) -> String { "headStart\(h.level).bought" }
        static func headStartUsed(_ h: HeadStart) -> String { "headStart\(h.level).used" }
        static let doubleSpeedBought = "doubleSpeed.bought"
        static let doubleSpeedGranted = "doubleSpeed.granted"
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
        if let data = defaults.data(forKey: Keys.passes),
           let saved = try? decoder.decode([String: Double].self, from: data) {
            autoBurstPassEnds = saved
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
        ownsDoubleSpeed = total(Counter.doubleSpeedBought) + total(Counter.doubleSpeedGranted) > 0
    }

    private func saveLocally() {
        let defaults = UserDefaults.standard
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(ledgers) { defaults.set(data, forKey: Keys.ledgers) }
        if let data = try? encoder.encode(lookEnds) { defaults.set(data, forKey: Keys.looks) }
        let ends = Dictionary(uniqueKeysWithValues: doublerEnds.map { ($0.key.rawValue, $0.value) })
        if let data = try? encoder.encode(ends) { defaults.set(data, forKey: Keys.doublers) }
        if let data = try? encoder.encode(autoBurstPassEnds) { defaults.set(data, forKey: Keys.passes) }
        if let data = try? encoder.encode(prefs) { defaults.set(data, forKey: Keys.prefs) }
    }

    private var snapshot: ShopSnapshot {
        ShopSnapshot(
            ledgers: ledgers,
            lookEnds: lookEnds,
            doublerEnds: Dictionary(uniqueKeysWithValues: doublerEnds.map { ($0.key.rawValue, $0.value) }),
            autoBurstPassEnds: autoBurstPassEnds,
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
        autoBurstPassEnds = merged.autoBurstPassEnds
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
    var autoBurstPassEnds: [String: Double]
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
            autoBurstPassEnds: autoBurstPassEnds.merging(other.autoBurstPassEnds) { max($0, $1) },
            prefs: newer
        )
    }
}
