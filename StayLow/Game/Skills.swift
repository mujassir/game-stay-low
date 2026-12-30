import Foundation

// Hurdles (bar types), abilities and ball weights (#31 and the career plan). Pure rules.
// Every number here is a first guess to tune after test play.

/// How a bar behaves. `plain` is the bar the game always had.
enum BarKind: String, CaseIterable, Codable {
    case plain, moving, crumbling, conveyor, ice, bouncy, narrow, hot, blinking
    /// Blades on top: touching them ends the run. Single player only: no match level reaches Legend.
    case saw
    /// Slow to walk on. Single player only: other versions don't have it, and a match needs the same bars on every phone.
    /// New bars go last, as saved runs keep a bar by its place here.
    case sticky

    /// Every special bar, in the order Arcade brings them.
    static let hurdles: [BarKind] = allCases.filter { $0 != .plain }.enumerated()
        .sorted { ($0.element.fromLevel, $0.offset) < ($1.element.fromLevel, $1.offset) }.map(\.element)

    var name: String {
        switch self {
        case .plain: return "Plain"
        case .moving: return "Moving"
        case .crumbling: return "Crumbling"
        case .conveyor: return "Conveyor"
        case .ice: return "Ice"
        case .bouncy: return "Bouncy"
        case .narrow: return "Narrow"
        case .hot: return "Hot"
        case .blinking: return "Ghost"
        case .saw: return "Saw"
        case .sticky: return "Sticky"
        }
    }

    /// The one line shown when the bar is first met.
    var hint: String {
        switch self {
        case .plain: return ""
        case .moving: return "It slides. Stay on it"
        case .crumbling: return "Don't wait"
        case .conveyor: return "It pushes you. Steer back"
        case .ice: return "You keep sliding"
        case .bouncy: return "It throws you up"
        case .narrow: return "Small. Aim well"
        case .hot: return "It burns. Leave fast"
        case .blinking: return "You fall right through"
        case .saw: return "Never land on it"
        case .sticky: return "It slows you. Leave early"
        }
    }

    /// Why a run ended on this bar, for Game Over.
    var deathLine: String {
        switch self {
        case .plain: return ""
        case .moving: return "A moving bar slid away"
        case .crumbling: return "A crumbling bar broke"
        case .conveyor: return "A conveyor pushed you off"
        case .ice: return "You slid off the ice"
        case .bouncy: return "A bouncy bar threw you up"
        case .narrow: return "You missed a narrow bar"
        case .hot: return "A hot bar burned you"
        case .blinking: return "You fell through a ghost bar"
        case .saw: return "You hit a saw bar"
        case .sticky: return "A sticky bar held you back"
        }
    }

    /// Arcade level where the bar first appears in single player.
    var fromLevel: Int {
        switch self {
        case .plain: return 1
        case .moving: return 4
        case .crumbling: return 8
        case .conveyor, .ice: return 12
        case .sticky: return 15
        case .bouncy, .narrow: return 18
        case .hot, .blinking: return 25
        case .saw: return 32
        }
    }

    /// The map's hurdle with the same behaviour; nil for plain, narrow and hot, which the map doesn't
    /// have, and saw, which Boss Rush places itself.
    /// In a match, where the ghost bar is still the blinking one.
    var matchName: String { self == .blinking ? "Blinking" : name }

    var hurdle: Hurdle? {
        switch self {
        case .plain, .narrow, .hot, .saw: return nil
        case .moving: return .moving
        case .crumbling: return .crumbling
        case .conveyor: return .conveyor
        case .ice: return .icy
        case .bouncy: return .bouncy
        case .blinking: return .blinking
        case .sticky: return .sticky
        }
    }

    /// The match level (1 to 5) from which a multiplayer match has this bar; past every level for one matches never have.
    var matchLevel: Int { self == .sticky ? .max : title.rawValue }

    /// Where it arrives in a match, in steps of 20 bars: 2 is bar 20, 5 is bar 80.
    var matchStart: Int {
        switch self {
        case .plain: return 1
        case .moving: return 2
        case .crumbling, .conveyor: return 3
        case .ice, .bouncy: return 4
        case .narrow, .blinking, .hot, .saw, .sticky: return 5
        }
    }

    /// The career title that goes with this bar: it opens on the Practice page, and its players meet it in matches.
    var title: CareerTitle {
        switch self {
        case .plain: return .novice
        case .moving: return .rookie
        case .crumbling: return .striker
        case .conveyor, .ice, .sticky: return .veteran
        case .bouncy, .narrow: return .elite
        case .hot, .blinking: return .master
        case .saw: return .legend
        }
    }
}

/// Bars on the Practice page: open from their career title, or earlier for gems.
enum PracticeBars {
    enum Access: Equatable {
        case title, gems
        /// Can be bought now, for this many gems.
        case price(Int)
        case locked

        var isOpen: Bool { self == .title || self == .gems }
    }

    /// Gems for a bar one title ahead, then two. A first guess to tune. Bars further ahead can't be bought.
    static let prices = [20, 40]

    static func access(to bar: BarKind, title: CareerTitle, bought: Set<String>) -> Access {
        if title >= bar.title { return .title }
        if bought.contains(bar.rawValue) { return .gems }
        let ahead = bar.title.rawValue - title.rawValue
        return ahead <= prices.count ? .price(prices[ahead - 1]) : .locked
    }
}

/// Bars get harder with the level: gentle where a bar first appears, hardest `levels` later. The abilities take the edge off.
enum BarRamp {
    static let levels = 20

    /// 0 where the bar is new, 1 at its hardest.
    static func share(level: Int, from first: Int) -> Double { clamp(Double(level - first) / Double(levels)) }

    /// On the map: from the first level of the bar's zone to level 100.
    static func share(mapLevel: Int, hurdle: Hurdle) -> Double {
        let first = firstMapLevel(hurdle)
        return clamp(Double(mapLevel - first) / Double(LevelMap.mainLevelCount - first))
    }

    static func firstMapLevel(_ hurdle: Hurdle) -> Int {
        LevelMap.zones.first { $0.hurdle == hurdle }?.levels.lowerBound ?? 1
    }

    private static func clamp(_ share: Double) -> Double { min(1, max(0, share)) }
}

/// How wide narrow bars are.
enum NarrowBars {
    /// The narrowest and widest, by `BarRamp` share. The ball is 24 wide.
    static func widths(at share: Double) -> ClosedRange<Double> { (56 - 18 * share)...(80 - 26 * share) }
}

/// How a bouncy bar throws the ball. Later stages add to the earlier ones.
enum JellyThrow: Equatable {
    /// Straight up, and down on the same bar.
    case up
    /// To a side with no bar above it.
    case aside
    /// Harder, to the side of the bar above: the ball lands on it when it lies on the way.
    case onto

    /// Sideways for each point up, always: 25 degrees off straight up.
    static let slope = 0.466
    /// How much harder than the others `onto` throws: enough to get over the bar above.
    static let ontoLift = 1.3

    /// 1 to 3: how many of the throws there are.
    static func stage(level: Int) -> Int { min(3, max(1, 1 + (level - BarKind.bouncy.fromLevel) / 5)) }
    static func stage(mapLevel: Int) -> Int { min(3, max(1, 1 + (mapLevel - BarRamp.firstMapLevel(.bouncy)) / 10)) }

    /// `roll` in 0..<1 picks one of the stage's throws.
    static func pick(stage: Int, roll: Double) -> JellyThrow {
        [.up, .aside, .onto][min(stage - 1, Int(roll * Double(stage)))]
    }
}

/// Saw bars: blades on top, from one wall, so the ball must drop past their one open side. In Arcade from level 32, and in Boss Rush.
enum SawBars {
    /// How far the bar above sticks out past the blades: more than the ball's width.
    static let clearance = 28.0
    /// Room beside the bar above that makes a side good enough to choose by chance.
    static let sideRoom = 80.0
    /// How far a ball dropping off the bar two above can steer to the bar between, even at top speed.
    static let steer = 24.0
    /// Resume: a saw bar this many gaps under the rescue bar, or nearer, was placed for other bars.
    static let rescueGaps = 2.5
    /// The same when a Shield breaks at the top line and drops the ball through its bar.
    static let dropGaps = 1.7
    /// The bar below reaches from just inside the open edge to this far past it.
    static let landingInside = 10.0
    static let landingReach = 48.0
    /// The teeth cut this far above the bar; they are drawn a little taller.
    static let teeth = 6.0
    /// Boss Rush: the first place in the course that can have one.
    static let firstIndex = 5

    /// Boss Rush: about 1 bar in 12 on its first level (`i` 0), up to about 1 in 7 on its last.
    static func share(_ i: Int) -> Double { 0.08 + 0.07 * Double(i) / 15 }
}

/// Which bars a run may use, and how often.
struct HurdlePlan: Equatable {
    /// Share of bars that are hurdles when a type first appears, and the most it grows to.
    static let firstShare = 0.10
    static let topShare = 0.30
    /// Levels over which the share grows from first to top.
    static let rampLevels = 6
    /// Levels at a new type's start during which the bars rise a little slower.
    static let easeLevels = 2
    /// How much slower, in level steps of speed.
    static let easeSteps = 1

    /// Bars allowed in this run; `plain` is always allowed.
    var allowed: Set<BarKind>
    /// Level each bar starts at.
    var startLevel: [BarKind: Int]
    /// Practice on one bar: this share of bars from the start, whatever the level.
    var fixedShare: Double? = nil
    /// The most the share grows to, and over how many levels.
    var maxShare = HurdlePlan.topShare
    var ramp = HurdlePlan.rampLevels

    /// Single-player Arcade: every hurdle, from its own level.
    static let arcade = HurdlePlan(
        allowed: Set(BarKind.hurdles),
        startLevel: Dictionary(uniqueKeysWithValues: BarKind.hurdles.map { ($0, $0.fromLevel) })
    )

    /// No hurdles: the map, lessons and Home's background game.
    static let none = HurdlePlan(allowed: [], startLevel: [:])

    /// A multiplayer match at `level` (0 to 5, from `MatchBars.level`): the bars that level allows,
    /// arriving by distance, easiest first. Level 0 is plain bars only.
    static func match(level: Int, mode: MatchMode) -> HurdlePlan {
        let level = min(MatchBars.maxLevel, max(0, level))
        var kinds = BarKind.hurdles.filter { $0.matchLevel <= level }
        // Thrown up in Low Ground is out through no fault of the player.
        if mode == .lowGround { kinds.removeAll { $0 == .bouncy } }
        // Sudden Death is hard by its speed: nothing new after bar 60.
        if mode == .suddenDeath { kinds.removeAll { $0.matchStart > 4 } }
        guard !kinds.isEmpty else { return .none }
        var plan = HurdlePlan(
            allowed: Set(kinds),
            startLevel: Dictionary(uniqueKeysWithValues: kinds.map { ($0, $0.matchStart) })
        )
        plan.maxShare = MatchBars.shares[level]
        plan.ramp = MatchBars.rampLevels
        return plan
    }

    /// Hurdles that may appear at `level`, in a fixed order.
    func kinds(at level: Int) -> [BarKind] {
        BarKind.hurdles.filter { allowed.contains($0) && level >= (startLevel[$0] ?? .max) }
    }

    /// Share of bars at `level` that are hurdles.
    func share(at level: Int) -> Double {
        let active = kinds(at: level)
        if let fixedShare { return active.isEmpty ? 0 : fixedShare }
        guard let oldest = active.compactMap({ startLevel[$0] }).min() else { return 0 }
        // The share grows from the first hurdle's level and never drops when a new one arrives.
        let grown = Double(level - oldest) / Double(ramp)
        return min(maxShare, Self.firstShare + (maxShare - Self.firstShare) * grown)
    }

    /// The bar for one spawn. `roll` and `pick` are random numbers in 0..<1 from the run's generator,
    /// so a seeded match gives every player the same bars.
    func kind(at level: Int, roll: Double, pick: Double) -> BarKind {
        let active = kinds(at: level)
        guard !active.isEmpty, roll < share(at: level) else { return .plain }
        // Newly met bars are a little more likely, so the player gets to learn them.
        let newest = active.filter { (startLevel[$0] ?? 0) + Self.easeLevels > level }
        let pool = newest.isEmpty ? active : active + newest
        return pool[min(pool.count - 1, Int(pick * Double(pool.count)))]
    }

    /// Level steps of rise speed to take off at `level`, so two kinds of difficulty don't arrive together.
    func easedSteps(at level: Int) -> Int {
        let starts = Set(allowed.compactMap { startLevel[$0] })
        return starts.contains { level >= $0 && level < $0 + Self.easeLevels } ? Self.easeSteps : 0
    }
}

/// What the player builds up with Skill points: each ability has levels 1 to 10 and acts on a hurdle.
/// The ball already starts and stops at once on a plain bar, and that feel never changes.
enum Ability: String, CaseIterable, Codable {
    case brake, lightFeet, grip, softLanding, fastBurst

    static let maxLevel = 10
    /// Levels of one ability that gems may buy, ever.
    static let gemLevelLimit = 2
    /// The day's free taste: this many levels higher for one run.
    static let tasteLevels = 2
    /// "Try it" in practice plays at least at this level.
    static let tryLevel = 5
    /// Gems for a reset after the first, which is free.
    static let resetGems = 20

    var name: String {
        switch self {
        case .brake: return "Brake"
        case .lightFeet: return "Light feet"
        case .grip: return "Grip"
        case .softLanding: return "Soft landing"
        case .fastBurst: return "Fast Burst"
        }
    }

    var summary: String {
        switch self {
        case .brake: return "Moving bars slow down while you ride them"
        case .lightFeet: return "Crumbling bars hold longer. Hot bars burn slower"
        case .grip: return "Conveyors push less. Ice and sticky bars let go sooner"
        case .softLanding: return "Bouncy bars throw you less"
        case .fastBurst: return "Burst needs fewer rings"
        }
    }

    /// What `level` does, in a few words; for level 0, nothing yet.
    func effect(at level: Int) -> String {
        guard level > 0 else { return "Not unlocked" }
        let handling = Handling(levels: [self: level])
        func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }
        switch self {
        case .brake: return "Moving bars \(percent(1 - handling.movingRideFactor)) slower"
        case .lightFeet:
            return String(
                format: "Crumbling holds %.2f s longer, hot %.2f s",
                handling.crumbleTime(at: 0) - Handling.standard.crumbleTime(at: 0), handling.hotTime(at: 0) - Handling.standard.hotTime(at: 0)
            )
        case .grip: return "Conveyors push \(percent(1 - handling.conveyorPush / Handling.standard.conveyorPush)) less, ice and goo end \(percent(1 - handling.effectTime(at: 0) / Handling.standard.effectTime(at: 0))) sooner"
        case .softLanding:
            return level >= Self.maxLevel
                ? "No bounce if you land without steering"
                : "Bounce \(percent(1 - handling.bounceSpeed / Handling.standard.bounceSpeed)) lower"
        case .fastBurst: return "Burst costs \(percent(1 - handling.burstCost)) less"
        }
    }

    /// The bar to practice it on.
    var masteryBar: BarKind {
        switch self {
        case .brake: return .moving
        case .lightFeet: return .crumbling
        case .grip: return .conveyor
        case .softLanding: return .bouncy
        case .fastBurst: return .hot
        }
    }

    /// Bars it helps against.
    var helps: [BarKind] {
        switch self {
        case .brake: return [.moving]
        case .lightFeet: return [.crumbling, .hot]
        case .grip: return [.conveyor, .ice, .sticky]
        case .softLanding: return [.bouncy]
        case .fastBurst: return []
        }
    }

    /// The ability to show when a run ends on `bar`; nil for bars that are timing only.
    static func helping(_ bar: BarKind) -> Ability? {
        allCases.first { $0.helps.contains(bar) }
    }

    /// Skill points for reaching `level`: 1, 1, 2, 2, 3, 3, 4, 4, 5, 5.
    static func pointPrice(level: Int) -> Int { (max(1, level) + 1) / 2 }

    /// Gems for reaching `level` with a gem level.
    static func gemPrice(level: Int) -> Int { 10 * max(1, level) }

    /// The highest level a title allows.
    static func cap(title: CareerTitle) -> Int {
        switch title {
        case .novice: return 2
        case .rookie: return 3
        case .striker: return 5
        case .veteran: return 6
        case .elite: return 8
        case .master: return 9
        case .legend: return 10
        }
    }
}

/// Where Skill points come from. They are earned by play only.
enum SkillPoints {
    /// For each career step, Novice I included: 21 steps in all.
    static let perCareerStep = 3
    static let perSeasonTier = 2
    static let landingsPerPoint = 100
    static let dailyMissions = 1

    /// Career steps reached so far, 1 for Novice I up to 21 for Legend III.
    static func steps(_ rank: CareerRank) -> Int {
        (CareerTitle.allCases.firstIndex(of: rank.title) ?? 0) * 3 + min(3, max(1, rank.step))
    }
}

/// Ball weights: a choice with a weakness each, never a plain boost.
enum BallWeight: String, CaseIterable, Codable {
    case standard, light, heavy

    var name: String {
        switch self {
        case .standard: return "Standard"
        case .light: return "Light"
        case .heavy: return "Heavy"
        }
    }

    var summary: String {
        switch self {
        case .standard: return "Good on everything"
        case .light: return "Faster. Slips more on ice and conveyors"
        case .heavy: return "Slower. Holds on ice and conveyors, bounces lower"
        }
    }

    var title: CareerTitle {
        switch self {
        case .standard: return .novice
        case .light: return .striker
        case .heavy: return .veteran
        }
    }

    var speedFactor: Double {
        switch self {
        case .standard: return 1
        case .light: return 1.10
        case .heavy: return 0.90
        }
    }

    /// How well the ball holds on ice and conveyors: above 1 holds better. Shown as the "Grip" bar.
    var holdFactor: Double {
        switch self {
        case .standard: return 1
        case .light: return 0.7
        case .heavy: return 1.7
        }
    }
}

/// How the ball handles in one run: weight and ability levels folded into numbers the game reads.
/// `standard` gives exactly the numbers the game had before abilities.
struct Handling: Equatable, Codable {
    var weight = BallWeight.standard
    /// Level of each ability in this run, by `Ability.rawValue`; missing is 0.
    var levels: [String: Int] = [:]

    static let standard = Handling()

    init(weight: BallWeight = .standard, levels: [Ability: Int] = [:]) {
        self.weight = weight
        for (ability, level) in levels where level > 0 {
            self.levels[ability.rawValue] = min(Ability.maxLevel, level)
        }
    }

    /// Each of `abilities` at the top level.
    init(weight: BallWeight = .standard, abilities: Set<Ability>) {
        self.init(weight: weight, levels: Dictionary(uniqueKeysWithValues: abilities.map { ($0, Ability.maxLevel) }))
    }

    func level(_ ability: Ability) -> Int { levels[ability.rawValue] ?? 0 }
    private func steps(_ ability: Ability) -> Double { Double(level(ability)) }

    /// Abilities in play, at any level.
    var abilities: Set<Ability> { Set(Ability.allCases.filter { level($0) > 0 }) }

    var speedFactor: Double { weight.speedFactor }

    /// How fast a moving bar swings while the ball rides it (1 is full speed): 6% slower a level.
    var movingRideFactor: Double { 1 - 0.06 * steps(.brake) }

    /// Seconds a crumbling bar holds after the ball lands, by `BarRamp` share: 0.025 s more a level.
    func crumbleTime(at share: Double) -> Double { 0.5 - 0.25 * share + 0.025 * steps(.lightFeet) }
    /// The same in a match, where every player must have the same time: Android and older versions hold this long.
    static let matchCrumbleTime = 0.6

    /// Seconds the ball may stay on a hot bar, by `BarRamp` share: 0.15 s more a level.
    func hotTime(at share: Double) -> Double { 2.5 - 1.3 * share + 0.15 * steps(.lightFeet) }
    static let matchHotTime = 2.0

    /// Seconds ice and goo stay with the ball after the bar, by `BarRamp` share: 5% less a level.
    func effectTime(at share: Double) -> Double { (3 + 3 * share) * (1 - 0.05 * steps(.grip)) }

    /// How much faster the ball moves after a hot bar it got off in time, and for how many seconds by `BarRamp` share.
    static let hotBoost = 1.4
    static func hotBoostTime(at share: Double) -> Double { 3 + 3 * share }

    /// Sideways push of a conveyor, in points a second: 6% less a level.
    var conveyorPush: Double {
        85 * (1 - 0.06 * steps(.grip)) / weight.holdFactor
    }

    /// How quickly the ball loses speed on ice with no thumb down.
    var iceFriction: Double {
        0.6 * (1 + 0.15 * steps(.grip)) * weight.holdFactor
    }

    /// How quickly the ball answers the thumb on ice, in points a second each second.
    var iceAnswer: Double {
        520 * (1 + 0.06 * steps(.grip)) * weight.holdFactor
    }

    /// Upward speed a bouncy bar gives the ball: 6% less a level.
    var bounceSpeed: Double { (weight == .heavy ? 380 : 470) * (1 - 0.06 * steps(.softLanding)) }

    /// A bouncy bar throws the ball up, unless Soft landing is at the top level and it lands without steering.
    func bounces(steering: Bool) -> Bool {
        !(level(.softLanding) >= Ability.maxLevel && !steering)
    }

    /// Multiplies the rings Burst needs: 3% less a level.
    var burstCost: Double { 1 - 0.03 * steps(.fastBurst) }
}

/// The player's ability levels, landings and Skill points.
struct SkillBook: Codable, Equatable {
    /// Safe landings by bar kind (`BarKind.rawValue`).
    var landings: [String: Int] = [:]
    /// Bars the player has met, so the "new bar" card shows once each.
    var met: Set<String> = []
    /// Bars gems opened on the Practice page before their title did.
    var practiceBars: Set<String> = []
    var weight = BallWeight.standard
    /// Day (UTC) the daily taste was last used.
    var tasteDay = ""
    /// How many levels Skill points bought, by `Ability.rawValue`.
    var pointLevels: [String: Int] = [:]
    /// The levels gems bought, by `Ability.rawValue`: at most two each, and they keep their place.
    var gemSlots: [String: [Int]] = [:]
    /// Skill points from season tiers and daily missions, which can't be counted back from other numbers.
    var bonusPoints = 0
    var resets = 0
    /// False in a save from before levels: abilities owned then are turned into levels once.
    var leveled = true

    init() {}

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        landings = try box.decodeIfPresent([String: Int].self, forKey: .landings) ?? [:]
        met = try box.decodeIfPresent(Set<String>.self, forKey: .met) ?? []
        practiceBars = try box.decodeIfPresent(Set<String>.self, forKey: .practiceBars) ?? []
        weight = try box.decodeIfPresent(BallWeight.self, forKey: .weight) ?? .standard
        tasteDay = try box.decodeIfPresent(String.self, forKey: .tasteDay) ?? ""
        pointLevels = try box.decodeIfPresent([String: Int].self, forKey: .pointLevels) ?? [:]
        gemSlots = try box.decodeIfPresent([String: [Int]].self, forKey: .gemSlots) ?? [:]
        bonusPoints = try box.decodeIfPresent(Int.self, forKey: .bonusPoints) ?? 0
        resets = try box.decodeIfPresent(Int.self, forKey: .resets) ?? 0
        leveled = try box.decodeIfPresent(Bool.self, forKey: .leveled) ?? false
    }

    func landings(on bar: BarKind) -> Int { landings[bar.rawValue] ?? 0 }

    func owns(_ weight: BallWeight, title: CareerTitle) -> Bool { title >= weight.title }

    // MARK: Levels

    func pointLevels(of ability: Ability) -> Int { pointLevels[ability.rawValue] ?? 0 }
    func gemSlots(of ability: Ability) -> [Int] { gemSlots[ability.rawValue] ?? [] }

    /// Levels 1…10 of an ability with who paid for each: Skill points fill the levels gems didn't buy,
    /// from the bottom. A gem level counts once every level under it is filled.
    private func ladder(of ability: Ability) -> (level: Int, paidByPoints: [Int]) {
        var left = pointLevels(of: ability)
        guard left > 0 else { return (0, []) }
        let gems = Set(gemSlots(of: ability))
        var level = 0
        var paid: [Int] = []
        for step in 1...Ability.maxLevel {
            if gems.contains(step) {
                level = step
            } else if left > 0 {
                left -= 1
                level = step
                paid.append(step)
            } else {
                break
            }
        }
        return (level, paid)
    }

    /// How each of the ten levels stands, for the level bar.
    enum Step: Equatable { case points, gems, waitingGems, open, locked }

    func steps(of ability: Ability, title: CareerTitle) -> [Step] {
        let level = level(of: ability)
        let gems = Set(gemSlots(of: ability))
        let cap = Ability.cap(title: title)
        return (1...Ability.maxLevel).map { step in
            if gems.contains(step) { return step <= level ? .gems : .waitingGems }
            if step <= level { return .points }
            return step <= cap ? .open : .locked
        }
    }

    /// The ability's level; 0 until Skill points buy its first.
    func level(of ability: Ability) -> Int { ladder(of: ability).level }

    var levels: [Ability: Int] {
        Dictionary(uniqueKeysWithValues: Ability.allCases.map { ($0, level(of: $0)) })
    }

    // MARK: Skill points

    /// Every Skill point earned so far.
    func earned(rank: CareerRank) -> Int {
        let fromLandings = BarKind.hurdles.reduce(0) { $0 + landings(on: $1) / SkillPoints.landingsPerPoint }
        return SkillPoints.steps(rank) * SkillPoints.perCareerStep + fromLandings + bonusPoints
    }

    /// Skill points in the levels held now.
    var spent: Int {
        Ability.allCases.reduce(0) { total, ability in
            total + ladder(of: ability).paidByPoints.reduce(0) { $0 + Ability.pointPrice(level: $1) }
        }
    }

    /// Skill points left to spend.
    func balance(rank: CareerRank) -> Int { max(0, earned(rank: rank) - spent) }

    /// Skill points for the next level, or nil at the title's cap.
    func pointPrice(of ability: Ability, title: CareerTitle) -> Int? {
        let next = level(of: ability) + 1
        return next <= Ability.cap(title: title) ? Ability.pointPrice(level: next) : nil
    }

    /// Buys the next level with Skill points. False at the cap or without enough points.
    mutating func upgrade(_ ability: Ability, rank: CareerRank) -> Bool {
        guard let price = pointPrice(of: ability, title: rank.title), balance(rank: rank) >= price else { return false }
        pointLevels[ability.rawValue] = pointLevels(of: ability) + 1
        return true
    }

    /// Gem levels this ability can still take.
    func gemLevelsLeft(of ability: Ability) -> Int { max(0, Ability.gemLevelLimit - gemSlots(of: ability).count) }

    /// Gems for the next level, or nil: not unlocked with points yet, both gem levels used, or at the cap.
    func gemPrice(of ability: Ability, title: CareerTitle) -> Int? {
        let current = level(of: ability)
        guard current > 0, gemLevelsLeft(of: ability) > 0, current + 1 <= Ability.cap(title: title) else { return nil }
        return Ability.gemPrice(level: current + 1)
    }

    /// Makes the next level a gem level; the caller takes the gems first.
    mutating func addGemLevel(_ ability: Ability) {
        gemSlots[ability.rawValue] = gemSlots(of: ability) + [level(of: ability) + 1]
    }

    /// Gems a reset costs now: the first is free.
    var resetPrice: Int { resets == 0 ? 0 : Ability.resetGems }

    /// Gives every spent Skill point back. Gem levels keep their place on their ability and count
    /// again as the levels under them are bought back.
    mutating func reset() {
        pointLevels = [:]
        resets += 1
    }

    // MARK: A run

    /// The ability that plays higher for one run on `day`; nil once the day's taste is used, or
    /// with everything at the top.
    func taste(day: String) -> Ability? {
        guard tasteDay != day else { return nil }
        let open = Ability.allCases.filter { level(of: $0) < Ability.maxLevel }
        guard !open.isEmpty else { return nil }
        return open[day.unicodeScalars.reduce(0) { $0 + Int($1.value) } % open.count]
    }

    /// Levels for a single run starting on `day`: the player's own, with the day's taste two levels higher.
    func runLevels(day: String) -> (levels: [Ability: Int], taste: Ability?) {
        var result = levels
        guard let taste = taste(day: day) else { return (result, nil) }
        result[taste] = min(Ability.maxLevel, level(of: taste) + Ability.tasteLevels)
        return (result, taste)
    }

    /// A save from before levels: each ability owned then (by title, or by 150 landings) starts at
    /// level 5, or the title's cap, with the Skill points for it given.
    mutating func adoptLevels(title: CareerTitle) {
        guard !leveled else { return }
        leveled = true
        let old: [(Ability, CareerTitle)] = [
            (.brake, .rookie), (.lightFeet, .striker), (.grip, .veteran), (.softLanding, .elite), (.fastBurst, .master),
        ]
        for (ability, needed) in old where title >= needed || landings(on: ability.masteryBar) >= 150 {
            let target = min(5, Ability.cap(title: title))
            guard target > pointLevels(of: ability) else { continue }
            bonusPoints += (pointLevels(of: ability) + 1...target).reduce(0) { $0 + Ability.pointPrice(level: $1) }
            pointLevels[ability.rawValue] = target
        }
    }

    func merged(with other: SkillBook) -> SkillBook {
        var result = self
        result.landings = landings.merging(other.landings) { max($0, $1) }
        result.met = met.union(other.met)
        result.practiceBars = practiceBars.union(other.practiceBars)
        result.tasteDay = max(tasteDay, other.tasteDay)
        result.pointLevels = pointLevels.merging(other.pointLevels) { max($0, $1) }
        result.gemSlots = gemSlots.merging(other.gemSlots) {
            Array(Set($0).union($1).sorted().suffix(Ability.gemLevelLimit))
        }
        result.bonusPoints = max(bonusPoints, other.bonusPoints)
        result.resets = max(resets, other.resets)
        result.leveled = leveled || other.leveled
        return result
    }
}

/// Special bars in a multiplayer match: nobody picks them. Each player has a bar level from their
/// career title and season tier, and the match takes the average.
enum MatchBars {
    static let maxLevel = 5
    /// The most of a match's bars that are special, by match level.
    static let shares: [Double] = [0, 0.10, 0.14, 0.18, 0.22, 0.25]
    /// Steps of 20 bars over which the share grows.
    static let rampLevels = 3

    /// One player's part, as their title and tier numbers (Novice and Bronze are 0).
    /// Older versions send none.
    struct Player: Equatable {
        var career: Int
        var season: Int

        /// Three times the bar level: the career counts double, since the season starts over each month.
        var thirds: Int { 2 * min(maxLevel, max(0, career)) + min(maxLevel, max(0, season)) }
    }

    /// The match's level, 0 to 5: the average of the players' bar levels, rounded down, and never
    /// more than one above the lowest player. 0 (plain bars) when any player's version sends no level.
    static func level(_ players: [Player?]) -> Int {
        let known = players.compactMap { $0 }
        guard !known.isEmpty, known.count == players.count else { return 0 }
        let thirds = known.map(\.thirds)
        let average = thirds.reduce(0, +) / (3 * thirds.count)
        let guarded = ((thirds.min() ?? 0) + 3) / 3
        return min(maxLevel, average, guarded)
    }

    /// The bars a match at `level` has, for the lobby: "Moving, Crumbling"; nil for plain bars only.
    static func summary(level: Int, mode: MatchMode) -> String? {
        let plan = HurdlePlan.match(level: level, mode: mode)
        let names = BarKind.hurdles.filter { plan.allowed.contains($0) }.map(\.matchName)
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }
}
