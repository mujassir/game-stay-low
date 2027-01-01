import Foundation
import Combine
import UIKit

/// What a run starts with: which hurdles it may use and how the ball handles.
struct RunSkills: Equatable {
    var plan = HurdlePlan.none
    var handling = Handling.standard
    /// An ability that plays higher for this run only (the day's free taste, or "Try it").
    var taste: Ability?

    static let none = RunSkills()
}

/// What one finished run or match gave, for Game Over and the result screens.
struct LadderReward: Equatable {
    var careerPoints = 0
    var seasonPoints = 0
    var rankBefore = CareerRank(title: .novice, step: 1)
    var rankAfter = CareerRank(title: .novice, step: 1)
    var seasonBefore = SeasonRank(tier: .silver)
    var seasonAfter = SeasonRank(tier: .silver)
    var newBestLevel = false
    /// The win counted for the ladders (online, with an opponent, within the daily limit).
    var winCounted = false
    /// The hurdle that ended the run, if one did.
    var deathBar: BarKind?
    /// Skill points this run earned, and ball weights it unlocked.
    var skillPoints = 0
    var unlockedWeights: [BallWeight] = []
    /// How far along each ladder's bar is once this is counted.
    var careerFraction = 0.0
    var seasonFraction = 0.0

    var rankedUp: Bool { rankAfter != rankBefore }
    var newTitle: Bool { rankAfter.title != rankBefore.title }
    var seasonUp: Bool { seasonAfter > seasonBefore }
}

/// Everything the ladders keep, on the phone and in iCloud.
struct LadderSnapshot: CloudMergeable {
    var facts = CareerFacts()
    var book = SkillBook()
    var season: Season?
    var medals: [SeasonMedal] = []
    /// Starting points were given to a player who had the game before ranks.
    var seeded = false
    /// Map stars already paid in career points.
    var starsPaid = 0

    func merged(with other: LadderSnapshot) -> LadderSnapshot {
        var result = LadderSnapshot()
        result.facts = facts.merged(with: other.facts)
        result.book = book.merged(with: other.book)
        result.book.weight = book.weight
        result.seeded = seeded || other.seeded
        result.starsPaid = max(starsPaid, other.starsPaid)
        // The later month wins; in the same month, the one further along.
        switch (season, other.season) {
        case let (a?, b?):
            if a.month != b.month {
                result.season = a.month > b.month ? a : b
            } else {
                var best = a.points >= b.points ? a : b
                best.wins = max(a.wins, b.wins)
                best.bestLevel = max(a.bestLevel, b.bestLevel)
                best.played = a.played || b.played
                best.daysPlayed = max(a.daysPlayed, b.daysPlayed)
                best.rewardsClaimed = a.rewardsClaimed == nil && b.rewardsClaimed == nil ? nil : a.claimed.union(b.claimed)
                best.stepsClaimed = a.stepsClaimed.union(b.stepsClaimed)
                best.tierPaid = [a.tierPaid, b.tierPaid].compactMap { $0 }.max()
                result.season = best
            }
        case let (a?, nil): result.season = a
        case let (nil, b?): result.season = b
        case (nil, nil): result.season = nil
        }
        var byMonth: [String: SeasonMedal] = [:]
        for medal in medals + other.medals {
            if let old = byMonth[medal.month], old.points >= medal.points { continue }
            byMonth[medal.month] = medal
        }
        result.medals = byMonth.values.sorted { $0.month < $1.month }
        return result
    }
}

/// Career and season progress: saves it, adds to it after each run and match, and tells a
/// new run which hurdles and abilities it has.
@MainActor
final class ProgressStore: ObservableObject {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = ProgressStore(defaults: .player)

    @Published private(set) var snapshot: LadderSnapshot
    /// The last finished run or match, for Game Over.
    @Published private(set) var lastReward: LadderReward?
    /// A new season rank to celebrate (Gold, not Gold II); cleared when its popup closes.
    @Published var pendingSeasonRank: SeasonRank?
    /// A career number that unlocks something; cleared when its popup closes.
    @Published var pendingTitle: CareerRank?
    /// A season that just ended; cleared when its recap closes.
    @Published var pendingRecap: SeasonMedal?

    private let defaults: UserDefaults
    private let now: () -> Date
    private let usesCloud: Bool
    private let spendGems: @MainActor (Int) -> Bool
    /// For the notification list.
    private let note: @MainActor (Notice) -> Void
    private let key = "ladders.v1"
    private let cloudKey = "ladders.sync.v1"

    var facts: CareerFacts { snapshot.facts }
    var book: SkillBook { snapshot.book }
    var medals: [SeasonMedal] { snapshot.medals }
    var rank: CareerRank { CareerLadder.rank(for: snapshot.facts) }
    var season: Season { snapshot.season ?? Season(month: Season.month(of: now())) }
    /// Abilities with at least one level.
    var abilities: Set<Ability> { Set(Ability.allCases.filter { snapshot.book.level(of: $0) > 0 }) }
    /// Skill points left to spend, and all earned so far.
    var skillPoints: Int { snapshot.book.balance(rank: rank) }
    var skillPointsEarned: Int { snapshot.book.earned(rank: rank) }
    /// The highest ability level the title allows.
    var levelCap: Int { Ability.cap(title: rank.title) }
    var daysLeft: Int { Season.daysLeft(at: now()) }
    /// Today's day (UTC), as the season keeps it.
    var today: String { Season.day(of: now()) }

    /// `defaults`, `now` and `spendGems` are replaced in tests; the shared store uses iCloud too.
    init(
        defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init, usesCloud: Bool = true,
        note: @escaping @MainActor (Notice) -> Void = { Notices.shared.add($0) },
        spendGems: @escaping @MainActor (Int) -> Bool = { LocalLeaderboard.shared.spendGems($0) }
    ) {
        self.defaults = defaults
        self.spendGems = spendGems
        self.note = note
        self.now = now
        self.usesCloud = usesCloud
        if let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(LadderSnapshot.self, from: data) {
            snapshot = saved
        } else {
            snapshot = LadderSnapshot()
        }
        if usesCloud {
            CloudSync.shared.observe(cloudKey) { [weak self] in self?.syncWithCloud() }
            syncWithCloud()
            NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.appBecameActive() }
            }
        }
        refresh()
    }

    /// At launch and each time the app comes back: starting points for a player from before
    /// ranks, and a new month's season.
    func appBecameActive() {
        #if DEBUG
        applyDemoIfAsked()
        #endif
        let map = MapProgressStore.shared.progress
        seedIfNeeded(
            mapStars: map.totalStars, mapLevelsPassed: map.levelsPassed,
            bestLevel: ChallengeStore.shared.progress.overall.bestLevel,
            gamesPlayed: LocalLeaderboard.shared.gamesPlayed
        )
        refresh()
    }

    // MARK: Saving

    /// Working out what a run would give, without keeping it.
    private var previewing = false

    private func save() {
        settleSkillPoints()
        guard !previewing else { return }
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: key)
        }
        syncWithCloud()
    }

    private func syncWithCloud() {
        guard usesCloud else { return }
        let merged = CloudSync.shared.sync(snapshot, forKey: cloudKey)
        guard merged != snapshot else { return }
        snapshot = merged
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: key)
        }
    }

    /// Skill points owed by what just changed: a new season tier this month pays once, and a save
    /// from before levels turns its abilities into levels.
    private func settleSkillPoints() {
        snapshot.book.adoptLevels(title: rank.title)
        guard var current = snapshot.season else { return }
        let tier = current.tier
        if let paid = current.tierPaid {
            guard tier > paid else { return }
            snapshot.book.bonusPoints += (tier.rawValue - paid.rawValue) * SkillPoints.perSeasonTier
        }
        // A season starts paid up to the tier it opens in.
        current.tierPaid = tier
        snapshot.season = current
    }

    // MARK: Season and starting points

    /// Opens this month's season. When a month has ended, keeps its medal, pays its career
    /// points and queues the recap. Call at launch and whenever the app comes back.
    func refresh() {
        let before = rank
        let result = Season.current(from: snapshot.season, at: now())
        var changed = snapshot.season != result.season
        snapshot.season = result.season
        if let ended = result.ended, !snapshot.medals.contains(where: { $0.month == ended.month }) {
            snapshot.medals.append(ended)
            snapshot.facts.points += CareerPoints.seasonEnd(ended.tier)
            pendingRecap = ended
            note(.seasonEnded(ended, at: now()))
            changed = true
        }
        if changed || snapshot.season?.tierPaid == nil || !snapshot.book.leveled { save() }
        noteTitle(from: before)
    }

    /// Gives a player who had the game before ranks their starting points and bests, once.
    func seedIfNeeded(mapStars: Int, mapLevelsPassed: Int, bestLevel: Int, gamesPlayed: Int) {
        guard !snapshot.seeded else { return }
        // Nothing yet: a new player, or one whose iCloud progress hasn't arrived. Asked again
        // until the first run here is recorded.
        guard mapStars > 0 || bestLevel > 0 || gamesPlayed > 0 else { return }
        snapshot.seeded = true
        // Stars already paid as they were won aren't paid again.
        snapshot.facts.points += CareerPoints.starting(
            mapStars: max(0, mapStars - snapshot.starsPaid), bestLevel: bestLevel, gamesPlayed: gamesPlayed
        )
        snapshot.starsPaid = max(snapshot.starsPaid, mapStars)
        snapshot.facts.mapStars = max(snapshot.facts.mapStars, mapStars)
        snapshot.facts.mapLevelsPassed = max(snapshot.facts.mapLevelsPassed, mapLevelsPassed)
        snapshot.facts.arcadeBestLevel = max(snapshot.facts.arcadeBestLevel, bestLevel)
        save()
    }

    private func noteTitle(from before: CareerRank) {
        let after = rank
        if after.title > before.title {
            pendingTitle = after
            note(.rankUp(after, at: now()))
        }
    }

    private func noteSeasonRank(from before: SeasonRank) {
        if season.tier > before.tier { pendingSeasonRank = season.rank }
    }

    private func reward(
        from before: CareerRank, seasonRank: SeasonRank, skillPoints: Int,
        career: Int, season: Int
    ) -> LadderReward {
        var reward = LadderReward()
        reward.careerPoints = career
        reward.seasonPoints = season
        reward.rankBefore = before
        reward.rankAfter = rank
        reward.seasonBefore = seasonRank
        reward.seasonAfter = self.season.rank
        reward.skillPoints = max(0, skillPointsEarned - skillPoints)
        reward.unlockedWeights = BallWeight.allCases.filter { $0.title > before.title && $0.title <= rank.title }
        reward.careerFraction = CareerLadder.progress(for: snapshot.facts).fraction
        reward.seasonFraction = self.season.fraction
        return reward
    }

    private func addLandings(_ landings: [BarKind: Int]) {
        for (bar, count) in landings where bar != .plain && count > 0 {
            snapshot.book.landings[bar.rawValue, default: 0] += count
        }
    }

    // MARK: What the player did

    /// A finished Arcade single run.
    @discardableResult
    func recordArcadeRun(
        level: Int, seconds: Int, levelBeforeResume: Int,
        landings: [BarKind: Int] = [:], deathBar: BarKind? = nil
    ) -> LadderReward {
        refresh()
        let before = rank
        let seasonRank = season.rank
        let earned = skillPointsEarned
        snapshot.seeded = true
        var career = CareerPoints.arcadeRun(level: level, seconds: seconds)
        let counted = seconds >= RunResult.minimumCountedSeconds
        let newBest = counted && level > snapshot.facts.arcadeBestLevel
        if newBest {
            // A first run's level 1 is not a best worth paying for.
            if snapshot.facts.arcadeBestLevel > 0 || level > 1 { career += CareerPoints.newBestLevel }
            snapshot.facts.arcadeBestLevel = level
        }
        if counted {
            snapshot.facts.arcadeBestSeconds = max(snapshot.facts.arcadeBestSeconds, seconds)
            snapshot.facts.arcadeBestLevelNoResume = max(snapshot.facts.arcadeBestLevelNoResume, levelBeforeResume)
        }
        snapshot.facts.points += career
        var current = season
        let gained = current.addRun(level: level, seconds: seconds, at: now())
        snapshot.season = current
        addLandings(landings)
        save()
        var result = reward(from: before, seasonRank: seasonRank, skillPoints: earned, career: career, season: gained)
        result.newBestLevel = newBest
        result.deathBar = deathBar
        lastReward = result
        noteSeasonRank(from: seasonRank)
        noteTitle(from: before)
        return result
    }

    /// What `recordArcadeRun` would give, for Game Over: the run isn't recorded until the player
    /// leaves that screen, because a Resume may carry it on.
    func previewArcadeRun(level: Int, seconds: Int, levelBeforeResume: Int, deathBar: BarKind?) -> LadderReward {
        let kept = (snapshot, lastReward, pendingSeasonRank, pendingTitle, pendingRecap)
        previewing = true
        defer {
            previewing = false
            (snapshot, lastReward, pendingSeasonRank, pendingTitle, pendingRecap) = kept
        }
        return recordArcadeRun(level: level, seconds: seconds, levelBeforeResume: levelBeforeResume, deathBar: deathBar)
    }

    /// A finished multiplayer match.
    @discardableResult
    func recordMatch(_ match: LadderMatch, landings: [BarKind: Int] = [:]) -> LadderReward {
        refresh()
        let before = rank
        let seasonRank = season.rank
        let earned = skillPointsEarned
        var current = season
        let paid = current.addMatch(match, at: now())
        snapshot.season = current
        var career = 0
        if match.counts {
            career = CareerPoints.matchFinished + (paid.winCounted ? CareerPoints.matchWon : 0)
            snapshot.facts.matches += 1
            if paid.winCounted {
                snapshot.facts.wins += 1
                winStreak += 1
                snapshot.facts.bestWinStreak = max(snapshot.facts.bestWinStreak, winStreak)
                snapshot.facts.groupsWon.insert(match.group)
                snapshot.facts.modesWon.insert(match.mode)
            } else if match.versus, !match.won {
                winStreak = 0
            }
            snapshot.facts.points += career
        }
        addLandings(landings)
        save()
        var result = reward(from: before, seasonRank: seasonRank, skillPoints: earned, career: career, season: paid.points)
        result.winCounted = paid.winCounted
        lastReward = result
        noteSeasonRank(from: seasonRank)
        noteTitle(from: before)
        return result
    }

    /// Wins in a row right now; a loss in a versus match ends it.
    private var winStreak: Int {
        get { defaults.integer(forKey: "ladders.winStreak.v1") }
        set { defaults.set(newValue, forKey: "ladders.winStreak.v1") }
    }

    /// Map progress after a level is passed: new stars pay career points.
    func recordMap(stars: Int, levelsPassed: Int) {
        let before = rank
        let newStars = max(0, stars - snapshot.starsPaid)
        guard newStars > 0 || levelsPassed > snapshot.facts.mapLevelsPassed || stars > snapshot.facts.mapStars else { return }
        // From here on the stars are paid as they come, so there is nothing to start this player with.
        snapshot.seeded = true
        snapshot.starsPaid = max(snapshot.starsPaid, stars)
        snapshot.facts.points += newStars * CareerPoints.mapStar
        snapshot.facts.mapStars = max(snapshot.facts.mapStars, stars)
        snapshot.facts.mapLevelsPassed = max(snapshot.facts.mapLevelsPassed, levelsPassed)
        save()
        noteTitle(from: before)
    }

    func recordDailyMissionsDone() {
        refresh()
        var current = season
        guard current.addDailyMissions(at: now()) > 0 else { return }
        snapshot.book.bonusPoints += SkillPoints.dailyMissions
        snapshot.season = current
        save()
    }

    func recordWeeklyMissionClaimed() {
        refresh()
        var current = season
        current.addWeeklyMission()
        snapshot.season = current
        save()
    }

    /// Marks a reward as claimed. False when it isn't reached yet or was claimed before.
    func claimReward(_ reward: Int) -> Bool {
        var current = season
        guard reward >= 1, reward <= current.rewardsReached, !current.claimed.contains(reward) else { return false }
        current.rewardsClaimed = current.claimed.union([reward])
        snapshot.season = current
        save()
        return true
    }

    // MARK: Skills

    /// Hurdles and handling for a single Arcade run that starts now. Uses up the day's free taste.
    func beginArcadeRun() -> RunSkills {
        let today = Season.day(of: now())
        let run = snapshot.book.runLevels(day: today)
        if run.taste != nil {
            snapshot.book.tasteDay = today
            save()
        }
        return RunSkills(plan: .arcade, handling: Handling(weight: weight, levels: run.levels), taste: run.taste)
    }

    /// The ability that plays two levels higher on today's next Arcade run, if the taste is unused.
    var tasteToday: Ability? {
        snapshot.book.taste(day: Season.day(of: now()))
    }

    /// Practice on one bar, with one ability lent at a middle level: the "Try it" and "Practice" buttons.
    func practiceSkills(bar: BarKind, lend ability: Ability? = nil) -> RunSkills {
        practiceSkills(on: [bar], lend: ability)
    }

    /// Practice on the bars picked on the Practice page, without those still locked.
    func practiceSkills(picked bars: Set<BarKind>) -> RunSkills {
        let open = bars.filter { practiceAccess(to: $0).isOpen }
        return open.isEmpty ? .none : practiceSkills(on: open)
    }

    /// How `bar` stands on the Practice page.
    func practiceAccess(to bar: BarKind) -> PracticeBars.Access {
        PracticeBars.access(to: bar, title: rank.title, bought: snapshot.book.practiceBars)
    }

    /// Opens `bar` on the Practice page for gems, for good. Only bars of the next two titles have a price.
    @discardableResult
    func buyPracticeBar(_ bar: BarKind) -> Bool {
        guard case .price(let price) = practiceAccess(to: bar), spendGems(price) else { return false }
        snapshot.book.practiceBars.insert(bar.rawValue)
        save()
        return true
    }

    private func practiceSkills(on bars: Set<BarKind>, lend ability: Ability? = nil) -> RunSkills {
        var levels = snapshot.book.levels
        if let ability { levels[ability] = max(levels[ability] ?? 0, Ability.tryLevel) }
        let plan = HurdlePlan(
            allowed: bars, startLevel: Dictionary(uniqueKeysWithValues: bars.map { ($0, 1) }), fixedShare: 0.6
        )
        return RunSkills(plan: plan, handling: Handling(weight: weight, levels: levels), taste: ability)
    }

    /// Buys the next level of `ability` with Skill points.
    @discardableResult
    func upgrade(_ ability: Ability) -> Bool {
        guard snapshot.book.upgrade(ability, rank: rank) else { return false }
        save()
        return true
    }

    /// Buys the next level of `ability` with gems: at most two levels of each ability, ever.
    @discardableResult
    func upgradeWithGems(_ ability: Ability) -> Bool {
        guard let price = snapshot.book.gemPrice(of: ability, title: rank.title), spendGems(price) else { return false }
        snapshot.book.addGemLevel(ability)
        save()
        return true
    }

    /// Gives every spent Skill point back; gem levels stay. Free the first time, then gems.
    @discardableResult
    func resetSkills() -> Bool {
        guard snapshot.book.spent > 0 else { return false }
        let price = snapshot.book.resetPrice
        guard price == 0 || spendGems(price) else { return false }
        snapshot.book.reset()
        save()
        return true
    }

    /// The worn ball weight, or Standard when the title no longer covers it.
    var weight: BallWeight {
        snapshot.book.owns(snapshot.book.weight, title: rank.title) ? snapshot.book.weight : .standard
    }

    func setWeight(_ weight: BallWeight) {
        guard snapshot.book.owns(weight, title: rank.title), snapshot.book.weight != weight else { return }
        snapshot.book.weight = weight
        save()
    }

    /// True the first time the player meets `bar`; the "new bar" card shows once.
    func meet(_ bar: BarKind) -> Bool {
        guard bar != .plain, !snapshot.book.met.contains(bar.rawValue) else { return false }
        snapshot.book.met.insert(bar.rawValue)
        save()
        return true
    }

    /// This player's part of a match kit.
    var kitEntry: (title: CareerTitle, abilities: Set<Ability>) { (rank.title, abilities) }

    #if DEBUG
    private var demoApplied = false

    /// Simulator checks: `-ladderDemo fresh | striker | almostRookie | monthEnd | newRank | legend` sets up a player.
    private func applyDemoIfAsked() {
        guard !demoApplied, let name = UserDefaults.standard.string(forKey: "ladderDemo") else { return }
        demoApplied = true
        pendingSeasonRank = nil
        pendingTitle = nil
        pendingRecap = nil
        // `-demoGems 60` tops the gem bank up, to try gem levels.
        let gems = UserDefaults.standard.integer(forKey: "demoGems") - LocalLeaderboard.shared.totalGems
        if gems > 0 { LocalLeaderboard.shared.recordGems(gems) }
        var demo = LadderSnapshot()
        demo.seeded = true
        let month = Season.month(of: now())
        switch name {
        case "striker":
            demo.facts = CareerFacts(
                points: 12_520, mapLevelsPassed: 34, mapStars: 82, arcadeBestLevel: 12, arcadeBestSeconds: 140,
                arcadeBestLevelNoResume: 9, matches: 24, wins: 7, bestWinStreak: 2, groupsWon: ["survive", "sprint"],
                modesWon: ["survive", "sprint60"]
            )
            var season = Season(month: month)
            season.points = 2_340
            season.wins = 6
            season.bestLevel = 12
            season.played = true
            season.daysPlayed = 9
            demo.season = season
            demo.book.landings = [BarKind.conveyor.rawValue: 137, BarKind.bouncy.rawValue: 250]
            demo.book.pointLevels = [Ability.brake.rawValue: 3, Ability.grip.rawValue: 2, Ability.lightFeet.rawValue: 1]
            demo.book.gemSlots = [Ability.grip.rawValue: [3]]
            demo.book.bonusPoints = 4
            demo.medals = [SeasonMedal(month: Season.monthBefore(month), tier: .gold, points: 1_420, wins: 3, bestLevel: 10, daysPlayed: 11)]
        case "almostRookie":
            demo.facts = CareerFacts(points: 2_495, mapLevelsPassed: 20, mapStars: 44, arcadeBestLevel: 4, arcadeBestSeconds: 70)
        case "monthEnd":
            demo.facts = CareerFacts(points: 9_000, mapLevelsPassed: 30, arcadeBestLevel: 9, matches: 12, wins: 9)
            var season = Season(month: Season.monthBefore(month))
            season.points = 5_400
            season.wins = 9
            season.bestLevel = 14
            season.played = true
            season.daysPlayed = 17
            demo.season = season
        case "newRank", "legend":
            let isLegend = name == "legend"
            demo.facts = CareerFacts(
                points: 12_520, mapLevelsPassed: 34, mapStars: 82, arcadeBestLevel: 12, arcadeBestSeconds: 140,
                matches: 24, wins: 7, bestWinStreak: 2
            )
            var season = Season(month: month)
            season.points = isLegend ? 14_250 : 2_010
            season.wins = 12
            season.bestLevel = 26
            season.played = true
            demo.season = season
        default:
            break
        }
        snapshot = demo
        save()
        refresh()
        if name == "newRank" {
            pendingSeasonRank = season.rank
            pendingTitle = rank
        }
    }

    /// Test hook: replaces everything, for screenshots and end-to-end checks.
    func debugSet(_ change: (inout LadderSnapshot) -> Void) {
        let before = rank
        change(&snapshot)
        save()
        noteTitle(from: before)
    }
    #endif
}
