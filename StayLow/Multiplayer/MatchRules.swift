import Foundation

/// The kind of match the host picks in the lobby: a Survive, a Sprint or Tag Team.
enum MatchMode: String, Codable, CaseIterable, Identifiable {
    /// Classic: last player alive wins (#50).
    case survive
    /// The bars speed up every 10 seconds.
    case suddenDeath
    /// Out after 3 seconds in a row in the top third.
    case lowGround
    /// Best score in 60 seconds (#50).
    case sprint60
    /// Best score in 120 seconds.
    case sprint120
    /// First to collect 100 rings.
    case rings100
    /// First to clear 100 bars.
    case bars100
    /// First to 10,000 points.
    case score10k
    /// Two players on one team, linked lives: a partner rescues you with rings.
    case tagDuo
    /// 2 v 2, linked lives: a partner rescues you with rings (#51).
    case tagTeam

    var id: String { rawValue }

    enum Group {
        case survive, sprint, team
    }

    var group: Group {
        switch self {
        case .survive, .suddenDeath, .lowGround: return .survive
        case .tagDuo, .tagTeam: return .team
        default: return .sprint
        }
    }

    /// Picker order in each section.
    static let survives: [MatchMode] = [.survive, .suddenDeath, .lowGround]
    static let sprints: [MatchMode] = [.sprint60, .sprint120, .rings100, .bars100, .score10k]
    static let teams: [MatchMode] = [.tagDuo, .tagTeam]

    var isSprint: Bool { group == .sprint }
    /// Tag Team, either size: partners rescue each other with rings.
    var isTeam: Bool { group == .team }

    /// Full name, e.g. "Sprint · 100 Rings".
    var title: String {
        switch group {
        case .sprint: return "Sprint · \(optionTitle)"
        case .survive: return "Survive · \(optionTitle)"
        case .team: return self == .tagDuo ? "Tag Team · 2 Players" : "Tag Team 2v2"
        }
    }

    /// The button in its section: "Classic", "60 sec", "100 Rings".
    var optionTitle: String {
        switch self {
        case .survive: return "Classic"
        case .suddenDeath: return "Sudden Death"
        case .lowGround: return "Low Ground"
        case .sprint60: return "60 sec"
        case .sprint120: return "120 sec"
        case .rings100: return "100 Rings"
        case .bars100: return "100 Bars"
        case .score10k: return "10K Score"
        case .tagDuo: return "2 Players"
        case .tagTeam: return "2 v 2"
        }
    }

    /// Kept for the Sprint buttons.
    var sprintTitle: String { optionTitle }

    var summary: String {
        switch self {
        case .survive: return "Last one standing wins."
        case .suddenDeath: return "Last one standing. The bars speed up every 10 seconds."
        case .lowGround: return "Last one standing. 3 seconds in the top third and you're out."
        case .sprint60: return "Best score in 60 seconds."
        case .sprint120: return "Best score in 120 seconds."
        case .rings100: return "First to collect 100 rings wins."
        case .bars100: return "First to clear 100 bars wins."
        case .score10k: return "First to 10,000 points wins."
        case .tagDuo: return "You and a partner on one team. When one of you is down, the other rescues you by collecting rings. Last as long as you can together."
        case .tagTeam: return "Two teams of two. When you're down, your partner rescues you by collecting rings. The team that lasts longer wins."
        }
    }

    /// Players needed to start; nil for any number from 2.
    var requiredPlayers: Int? {
        switch self {
        case .tagDuo: return 2
        case .tagTeam: return 4
        default: return nil
        }
    }

    /// Timed Sprints' run length; nil when the run lasts until death or the target.
    var timeLimit: TimeInterval? {
        switch self {
        case .sprint60: return 60
        case .sprint120: return 120
        default: return nil
        }
    }

    /// Race Sprints: what to reach, and what it counts.
    var target: Int? {
        switch self {
        case .rings100, .bars100: return 100
        case .score10k: return 10_000
        default: return nil
        }
    }

    var progressUnit: String {
        switch self {
        case .rings100: return "rings"
        case .bars100: return "bars"
        default: return "pts"
        }
    }

    /// The number shown for a player: their score, or rings / bars / points in a race.
    func shown(score: Int, progress: Int) -> String {
        if let target {
            if self == .score10k { return "\(min(progress, target).formatted())/10K" }
            return "\(min(progress, target))/\(target)"
        }
        return score.formatted()
    }

    /// Sudden Death: how much faster the bars rise after this long. 1 otherwise.
    func riseFactor(elapsed: TimeInterval) -> CGFloat {
        guard self == .suddenDeath else { return 1 }
        return 1 + 0.15 * CGFloat(Int(max(0, elapsed) / MatchRules.suddenDeathStep))
    }
}

/// Sent by a full Burst in a match: a short warning on the target's screen, then the effect (#50).
enum MatchAttack: String, Codable, CaseIterable {
    /// Their bars rise faster for a few seconds.
    case speedSpike
    /// No rings on their next few bars.
    case coldBars
    /// Their saw rises for a few seconds.
    case sawCreep

    var title: String {
        switch self {
        case .speedSpike: return "Speed spike"
        case .coldBars: return "Cold bars"
        case .sawCreep: return "Saw creep"
        }
    }

    /// Warning shown before it hits.
    static let warning: TimeInterval = 1.5
    /// How long Speed spike and Saw creep last.
    static let duration: TimeInterval = 3
    static let speedFactor: CGFloat = 1.5
    static let coldBarCount = 3
    static let sawRise: CGFloat = 70
}

/// Tag Team: a magnet or slowdown picked up also goes to the partner, at half its time.
enum MatchAssist: String, Codable, CaseIterable {
    case magnet
    case slowdown

    var title: String {
        switch self {
        case .magnet: return "Magnet"
        case .slowdown: return "Slowdown"
        }
    }

    /// The partner's share of the pickup's time.
    static let share: Double = 0.5
}

/// How one player's run ended.
struct MatchRunResult: Codable, Equatable {
    var score: Int
    /// Seconds survived from GO.
    var elapsed: Double
    var atBottom: Bool
    /// Left, lost the connection or stayed away from the game for too long.
    var forfeit: Bool = false
    /// Race Sprints: rings collected or bars cleared.
    var progress: Int = 0
    /// Race Sprints: reached the target. Survive: the last one left in.
    var finished: Bool = false
}

enum MatchOutcome: Equatable {
    case win, lose, draw
}

/// A player in a game, host first; the order picks each player's ball colour.
struct MatchPlayer: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    /// Their public player ID, when they have a profile, to add them as a friend. Older
    /// versions don't send it.
    var profile: String? = nil
    /// Their picked avatar. Older versions don't send it.
    var avatar: String? = nil
    /// Their career title and season tier as numbers (Novice and Bronze are 0), for the match's
    /// bars. Older versions don't send them, and a match with one of those has plain bars.
    var career: Int? = nil
    var season: Int? = nil

    var bars: MatchBars.Player? {
        guard let career, let season else { return nil }
        return MatchBars.Player(career: career, season: season)
    }
}

/// Invited to an online team and not in it yet, by player ID.
struct WaitingPlayer: Codable, Equatable {
    let id: String
    let name: String
    var avatar: String? = nil
    /// An `InviteStatus`. Older versions don't send it.
    var status: String? = nil
}

/// How a player asked into an online game stands (#98), as the relay says it.
enum InviteStatus: String {
    case invited, playing, team, declined, offline

    /// Can't answer now: the invite waits longer.
    var isBusy: Bool { self == .playing || self == .team }

    /// Short: it goes under their picture.
    var title: String {
        switch self {
        case .invited: return "Invited"
        case .playing: return "In a game"
        case .team: return "Busy"
        case .declined: return "Declined"
        case .offline: return "Offline"
        }
    }

    var spoken: String { self == .team ? "In another team" : title }
}

enum MatchRules {
    /// Deaths closer than this count as at the same time; then the score decides.
    static let sameTimeWindow: Double = 0.5
    /// Gems for winning a match.
    static let winnerGems = 3
    /// Bars the winner must clear in their own run to earn the win gems.
    static let winGemMinBars = 15

    static func winnerGems(bars: Int) -> Int {
        bars >= winGemMinBars ? winnerGems : 0
    }
    /// Away from the game (backgrounded or no messages) for longer than this: that player loses.
    static let forfeitAfter: TimeInterval = 5
    /// Messages this late: show "Reconnecting…".
    static let reconnectingAfter: TimeInterval = 2
    /// Host plus up to three who join; one ball colour each.
    static let maxPlayers = 4
    /// Sudden Death: the bars speed up this often.
    static let suddenDeathStep: TimeInterval = 10
    /// Low Ground: seconds in a row in the top third before you're out.
    static let lowGroundLimit: TimeInterval = 3
    /// Low Ground: the top share of the playfield that counts as high.
    static let lowGroundZone: CGFloat = 1.0 / 3.0
    /// Tag Team: rings your partner needs for each rescue, then the last one again.
    /// No time limit: a downed player waits until the heart is full or the partner is down too.
    static let rescueCosts = [10, 50, 100, 200]

    /// Tag Team: points count this much more while both partners are in the run.
    static let bothInBonus: Double = 1.2
    /// Tag Team: a gem for each partner at every this many team points, up to the cap.
    static let teamGemStep = 5_000
    static let teamGemCap = 5

    static func teamGems(teamScore: Int) -> Int {
        min(teamGemCap, max(0, teamScore) / teamGemStep)
    }

    /// Tag Team: gems for the rescuer on their 1st, 2nd, then every later revive.
    static let rescueGems = [1, 2, 5]

    /// Gems for a rescuer's `nth` revive (1 for the first).
    static func rescueGems(forRescue nth: Int) -> Int {
        rescueGems[min(max(nth, 1), rescueGems.count) - 1]
    }

    static func rescueCost(after rescues: Int) -> Int {
        rescueCosts[min(rescues, rescueCosts.count - 1)]
    }

    /// Tag Team: 0 or 1, by place in the game (host first): 1st and 3rd against 2nd and 4th.
    /// With 2 players, both are on team 0.
    static func team(ofIndex index: Int, mode: MatchMode) -> Int {
        mode == .tagDuo ? 0 : index % 2
    }

    /// Tag Team: one team against the other. The team that lasted longer wins (its last
    /// player out), then the higher team score; a team that forfeits entirely loses.
    static func teamOutcome(us: [MatchRunResult], them: [MatchRunResult]) -> MatchOutcome {
        // Nobody scored a point: nobody wins.
        if us.allSatisfy({ $0.score == 0 }), them.allSatisfy({ $0.score == 0 }) {
            return .draw
        }
        let usAll = us.allSatisfy(\.forfeit)
        let themAll = them.allSatisfy(\.forfeit)
        if usAll != themAll { return usAll ? .lose : .win }
        let usTime = us.filter { !$0.forfeit }.map(\.elapsed).max() ?? 0
        let themTime = them.filter { !$0.forfeit }.map(\.elapsed).max() ?? 0
        if abs(usTime - themTime) >= sameTimeWindow {
            return usTime > themTime ? .win : .lose
        }
        return compareScores(us.map(\.score).reduce(0, +), them.map(\.score).reduce(0, +))
    }

    /// One player against another: the same answer on both phones.
    static func outcome(mode: MatchMode, me: MatchRunResult, them: MatchRunResult) -> MatchOutcome {
        if me.forfeit != them.forfeit {
            return me.forfeit ? .lose : .win
        }
        if me.forfeit && them.forfeit {
            return .draw
        }
        // Both on 0 points: nobody wins.
        if me.score == 0 && them.score == 0 {
            return .draw
        }
        switch mode {
        case .survive, .suddenDeath, .lowGround, .tagDuo, .tagTeam:
            // Survive: the last one still in ends the match and wins it.
            if me.finished != them.finished {
                return me.finished ? .win : .lose
            }
            if abs(me.elapsed - them.elapsed) >= sameTimeWindow {
                return me.elapsed > them.elapsed ? .win : .lose
            }
            return compareScores(me.score, them.score)
        case .sprint60, .sprint120:
            // The last one still in ends the match and wins it; else the best score.
            if me.finished != them.finished {
                return me.finished ? .win : .lose
            }
            return compareScores(me.score, them.score)
        case .rings100, .bars100, .score10k:
            // First to the target wins; else the most rings or bars, then the score.
            if me.finished != them.finished {
                return me.finished ? .win : .lose
            }
            if me.finished, abs(me.elapsed - them.elapsed) >= 0.05 {
                return me.elapsed < them.elapsed ? .win : .lose
            }
            if me.progress != them.progress {
                return me.progress > them.progress ? .win : .lose
            }
            return compareScores(me.score, them.score)
        }
    }

    /// Against everyone: a win beats them all, a draw ties the best, else a loss.
    /// At most one player wins, never one draws alone, and every phone works out the same.
    static func outcome(mode: MatchMode, me: MatchRunResult, others: [MatchRunResult]) -> MatchOutcome {
        let all = [me] + others
        // Close times and equal scores don't always line up: A can tie B while C beats only B.
        let unbeaten = all.indices.filter { i in
            !all.indices.contains { $0 != i && outcome(mode: mode, me: all[i], them: all[$0]) == .lose }
        }
        // They beat each other in a circle: nobody is best.
        guard !unbeaten.isEmpty else { return .draw }
        guard unbeaten.contains(0) else { return .lose }
        return unbeaten.count == 1 ? .win : .draw
    }

    /// 1 for first: one more than the players who beat this one.
    static func place(mode: MatchMode, of result: MatchRunResult, among others: [MatchRunResult]) -> Int {
        1 + others.filter { outcome(mode: mode, me: result, them: $0) == .lose }.count
    }

    private static func compareScores(_ mine: Int, _ theirs: Int) -> MatchOutcome {
        if mine == theirs { return .draw }
        return mine > theirs ? .win : .lose
    }
}

/// The one thing a game is about, and so the only number its results show.
enum MatchMeasure: Equatable {
    case time, score, rings, bars

    /// Heads the column of numbers.
    var title: String {
        switch self {
        case .time: return "Time"
        case .score: return "Score"
        case .rings: return "Rings"
        case .bars: return "Bars"
        }
    }

    /// In a sentence: "so the rings didn't count".
    var noun: String { title.lowercased() }
}

extension MatchMode {
    var measure: MatchMeasure {
        switch self {
        case .rings100: return .rings
        case .bars100: return .bars
        case .sprint60, .sprint120, .score10k: return .score
        default: return .time
        }
    }
}

/// Why a match went the way it did, and what to show for each player. Worked out from the
/// same results as the winner, with the same words on iPhone and Android.
struct MatchVerdict: Equatable {
    enum Reason: Equatable {
        /// Everyone else left the game.
        case othersLeft
        /// Still in when everyone else was out.
        case lastStanding
        case reachedTarget
        case bestScore
        /// Everyone was out before the target: the most rings, bars or points.
        case furthest
        /// Level on what the game is about, so the score decided it.
        case tieBreak
        /// Nobody won.
        case nobodyScored, level
        /// Tag Team for two: no one to beat.
        case together
    }

    struct Player: Equatable {
        let name: String
        var team = 0
        let result: MatchRunResult
    }

    struct Line: Equatable {
        /// nil when places mean nothing: two players together, or nobody scored.
        let place: Int?
        /// "Still in", "Out", "Out early" or "Left"; nil when there's nothing to add.
        let status: String?
        /// Time, score, rings or bars.
        let value: String
    }

    let reason: Reason
    /// Short: "Last One Standing".
    let title: String
    /// One sentence that explains it; empty when the title says it all.
    let detail: String
    /// In the players' order.
    let lines: [Line]

    /// Nobody finished below this phone's player: "You Lose" rather than "2nd Place".
    var isLast: Bool {
        guard let mine = lines.first?.place else { return false }
        return !lines.contains { ($0.place ?? 0) > mine }
    }

    /// `players`: this phone's player first.
    init(mode: MatchMode, players: [Player]) {
        let results = players.map(\.result)
        let shownTimes = Self.lasted(results)
        let clocks = Self.clocks(shownTimes, of: results)

        // Places, and who won if one player or team did.
        var places = players.indices.map { i in
            MatchRules.place(mode: mode, of: results[i], among: results.indices.filter { $0 != i }.map { results[$0] })
        }
        var winner: Int?
        if mode == .tagTeam {
            let outcomes = players.indices.map { i in
                MatchRules.teamOutcome(
                    us: players.filter { $0.team == players[i].team }.map(\.result),
                    them: players.filter { $0.team != players[i].team }.map(\.result)
                )
            }
            places = outcomes.map { $0 == .lose ? 2 : 1 }
            winner = outcomes.firstIndex(of: .win)
        } else if mode != .tagDuo {
            winner = players.indices.first { i in
                MatchRules.outcome(mode: mode, me: results[i], others: results.indices.filter { $0 != i }.map { results[$0] }) == .win
            }
        }

        let reason = Self.reason(mode: mode, players: players, winner: winner, places: places)
        self.reason = reason
        title = reason == .together
            ? "You Lasted \(Self.clock(shownTimes.max() ?? 0))"
            : Self.title(reason, mode: mode, players: players)
        detail = Self.detail(reason, mode: mode, players: players, winner: winner, places: places, clocks: clocks)

        let ranks = reason != .together && reason != .nobodyScored
        lines = players.indices.map { i in
            let result = results[i]
            let value = mode.measure == .time
                ? (result.forfeit ? "–" : clocks[i])
                : mode.shown(score: result.score, progress: result.progress)
            return Line(
                place: ranks ? places[i] : nil,
                status: Self.status(of: i, reason: reason, mode: mode, results: results, winner: winner),
                value: value
            )
        }
    }

    private static func reason(mode: MatchMode, players: [Player], winner: Int?, places: [Int]) -> Reason {
        if mode == .tagDuo { return .together }
        let results = players.map(\.result)
        guard let winner else {
            return results.allSatisfy { $0.score == 0 || $0.forfeit } ? .nobodyScored : .level
        }
        let rivals = players.indices.filter { $0 != winner && (mode != .tagTeam || players[$0].team != players[winner].team) }
        if rivals.allSatisfy({ results[$0].forfeit }) { return .othersLeft }

        if mode == .tagTeam {
            let times = teamTimes(players, winner: winner)
            return times.gap >= MatchRules.sameTimeWindow ? .lastStanding : .tieBreak
        }
        let best = results[winner]
        let next = results[runnerUp(rivals, results: results, places: places)]
        if let target = mode.target {
            if best.finished { return best.progress >= target ? .reachedTarget : .lastStanding }
            return best.progress > next.progress ? .furthest : .tieBreak
        }
        if best.finished { return .lastStanding }
        if mode.timeLimit != nil { return .bestScore }
        return best.elapsed - next.elapsed >= MatchRules.sameTimeWindow ? .lastStanding : .tieBreak
    }

    private static func title(_ reason: Reason, mode: MatchMode, players: [Player]) -> String {
        switch reason {
        case .othersLeft:
            if mode == .tagTeam { return players[0].result.forfeit ? "Your Team Left" : "The Other Team Left" }
            if players[0].result.forfeit { return "You Left" }
            return players.count == 2 ? "\(players[1].name) Left" : "Everyone Else Left"
        case .lastStanding: return mode == .tagTeam ? "Lasted Longer" : "Last One Standing"
        case .reachedTarget: return mode == .score10k ? "First to 10,000" : "First to 100 \(mode.measure.title)"
        case .bestScore: return "Best Score"
        case .furthest: return mode.measure == .score ? "Best Score" : "Most \(mode.measure.title)"
        case .tieBreak: return "Decided by Score"
        case .nobodyScored: return "Nobody Scored"
        case .level: return "Too Close to Call"
        case .together: return ""
        }
    }

    private static func detail(
        _ reason: Reason, mode: MatchMode, players: [Player], winner: Int?, places: [Int], clocks: [String]
    ) -> String {
        let results = players.map(\.result)
        switch reason {
        case .together: return ""
        case .nobodyScored: return "No one got a point, so no one wins."
        case .level: return "First place is a tie."
        default: break
        }
        guard let winner else { return "" }
        let isMe = winner == 0
        let who = isMe ? "You" : players[winner].name
        let rivals = players.indices.filter { $0 != winner && (mode != .tagTeam || players[$0].team != players[winner].team) }

        if mode == .tagTeam {
            let won = players[winner].team == players[0].team
            if reason == .othersLeft { return won ? "There was no one left to beat." : "So the other team wins." }
            if reason == .tieBreak {
                let score = { (team: Int) in players.filter { $0.team == team }.map(\.result.score).reduce(0, +) }
                let ours = score(players[winner].team)
                let theirs = players.map(\.result.score).reduce(0, +) - ours
                return "Both teams went out together, so the team score decided it: \(ours.formatted()) to \(theirs.formatted())."
            }
            let team = teamTimes(players, winner: winner)
            let (long, short) = (clock(team.won), clock(team.lost))
            // Less than a second apart.
            if long == short { return won ? "Your team stayed in a moment longer." : "The other team stayed in a moment longer." }
            return won ? "Your team lasted \(long), the other team \(short)." : "The other team lasted \(long), your team \(short)."
        }

        switch reason {
        case .othersLeft:
            return players[0].result.forfeit ? "So \(who) \(isMe ? "win" : "wins")." : "There was no one left to beat."
        case .lastStanding:
            if mode.measure == .time { return "\(who) lasted the longest: \(clocks[winner])." }
            return "Everyone else was out, so \(isMe ? "you win" : "\(who) wins"). The \(mode.measure.noun) didn’t decide it."
        case .reachedTarget:
            return "\(who) got there in \(clock(results[winner].elapsed))."
        case .bestScore:
            return "\(who) had the most points when time was up."
        case .furthest:
            let what = mode.measure == .score ? "points" : mode.measure.noun
            return "Nobody reached the target. \(who) had the most \(what)."
        case .tieBreak:
            let next = results[runnerUp(rivals, results: results, places: places)]
            let level = mode.measure == .time ? "The last two went out together" : "The top two were level on \(mode.measure == .score ? "points" : mode.measure.noun)"
            return "\(level), so the score decided it: \(results[winner].score.formatted()) to \(next.score.formatted())."
        default:
            return ""
        }
    }

    private static func status(of i: Int, reason: Reason, mode: MatchMode, results: [MatchRunResult], winner: Int?) -> String? {
        let result = results[i]
        if result.forfeit { return "Left" }
        // Everyone goes out in the end: the times say it all.
        if mode.isTeam { return nil }
        if i == winner, reason == .lastStanding { return "Still in" }
        if i == winner, reason == .othersLeft { return nil }
        if mode.measure == .time { return "Out" }
        if let limit = mode.timeLimit {
            return result.elapsed < limit - MatchRules.sameTimeWindow ? "Out early" : nil
        }
        // A race: the others stop when someone gets there, so an earlier end was a fall.
        if reason == .reachedTarget, let winner {
            return i != winner && result.elapsed < results[winner].elapsed - MatchRules.sameTimeWindow ? "Out early" : nil
        }
        return "Out"
    }

    /// The best of the others who stayed.
    private static func runnerUp(_ rivals: [Int], results: [MatchRunResult], places: [Int]) -> Int {
        rivals.filter { !results[$0].forfeit }.min { places[$0] < places[$1] } ?? rivals[0]
    }

    /// How long each team's last player stayed in.
    private static func teamTimes(_ players: [Player], winner: Int) -> (won: Double, lost: Double, gap: Double) {
        func longest(_ isWinners: Bool) -> Double {
            players.filter { ($0.team == players[winner].team) == isWinners && !$0.result.forfeit }.map(\.result.elapsed).max() ?? 0
        }
        let (won, lost) = (longest(true), longest(false))
        return (won, lost, won - lost)
    }

    /// Phones start a moment apart, so the last one in can report a shorter time than the
    /// player they outlasted. They never show less.
    private static func lasted(_ results: [MatchRunResult]) -> [Double] {
        let longest = results.filter { !$0.forfeit }.map(\.elapsed).max() ?? 0
        return results.map { $0.finished ? longest : $0.elapsed }
    }

    /// "1:24", with tenths when two players would otherwise show the same time.
    private static func clocks(_ times: [Double], of results: [MatchRunResult]) -> [String] {
        let whole = times.map { clock($0) }
        let tenths = times.map { "\(clock($0)).\(Int($0 * 10) % 10)" }
        let staying = results.indices.filter { !results[$0].forfeit }
        let clash = Set(staying.map { whole[$0] }).count < staying.count
        return clash && Set(staying.map { tenths[$0] }).count > Set(staying.map { whole[$0] }).count ? tenths : whole
    }

    static func clock(_ seconds: Double) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}

/// Messages between phones, one JSON object per line. Guests talk only to the host,
/// which passes their news on to the others.
enum NetMsg: Codable, Equatable {
    /// Guest → host, first thing after connecting.
    case hello(id: String, name: String, appVersion: String, protocolVersion: Int, profile: String? = nil, avatar: String? = nil, career: Int? = nil, season: Int? = nil)
    /// Host → guest: can't join (full, started or another version).
    case refused(String)
    /// Host → a nearby player: asks them to join. Their answer is hello (Join) or decline.
    case invite(hostID: String, hostName: String, mode: MatchMode)
    case decline
    /// Host → guests: who's in, the mode, and online who was invited, whenever it changes.
    case lobby(mode: MatchMode, players: [MatchPlayer], ready: [String], waiting: [WaitingPlayer]? = nil)
    /// Team member → captain: I invited this player online; put them on the list.
    case invited(from: String, player: WaitingPlayer)
    /// Team member → captain: please ask this nearby player to join the team.
    case addPlayer(from: String, playerID: String)
    /// Team member → captain: Ready, or not any more.
    case ready(from: String, isReady: Bool)
    /// Host → guests: start after `startInMs`, with these players. `bars`: the match's bar
    /// level (`MatchBars.level`); older versions send none and play plain bars.
    case start(seed: UInt64, mode: MatchMode, startInMs: Int, players: [MatchPlayer], bars: Int? = nil)
    /// ~15 times a second while alive. With `bar` (its place in the course, -1 for the start
    /// bar): x is a share of that bar's width and y is points from its top, so the ball sits
    /// on the same bar on any screen. Without: x across the bars' track, y down the course.
    /// `sx`/`sy`: the ball's place on the sender's screen (shares of the track and play height),
    /// for when the bar isn't on the other screen (a Burst moves a phone ahead on the course).
    case ball(from: String, t: Double, x: Float, y: Float, bar: Int?, score: Int, level: Int, progress: Int, sx: Float? = nil, sy: Float? = nil)
    case died(from: String, result: MatchRunResult)
    /// Tag Team: down, waiting for a rescue: `need` more rings from the partner by
    /// `deadline` (seconds from GO). The downed phone decides the rescue.
    case down(from: String, need: Int, deadline: Double)
    /// Tag Team: rings the partner has collected toward the rescue, from the downed phone,
    /// so both screens fill the same heart.
    case rescueProgress(from: String, got: Int)
    /// Tag Team: rescued, back in the run.
    case revived(from: String)
    /// Tag Team: a magnet or slowdown shared with the partner, for this many seconds.
    case assist(from: String, to: String, assist: MatchAssist, seconds: Double)
    /// A full Burst at one player.
    case attack(from: String, to: String, attack: MatchAttack)
    case rematch(from: String)
    /// Captain → a guest who isn't Ready: we're waiting for you.
    case nudge(from: String)
    /// That player left; from the host, the game is over.
    case left(String)
    case ping(Double)
    case pong(Double)

    /// 11: internet play over the relay (#62) instead of Game Center code matches.
    static let protocolVersion = 11

    var isBall: Bool {
        if case .ball = self { return true }
        return false
    }

    /// The player it says it's from, where it says.
    var sender: String? {
        switch self {
        case let .invited(from, _), let .addPlayer(from, _), let .ready(from, _),
             let .ball(from, _, _, _, _, _, _, _, _, _), let .died(from, _), let .down(from, _, _),
             let .rescueProgress(from, _), let .revived(from), let .rematch(from), let .nudge(from),
             let .attack(from, _, _), let .assist(from, _, _, _), let .left(from):
            return from
        default:
            return nil
        }
    }

    func encodedLine() throws -> Data {
        var data = try JSONEncoder().encode(self)
        data.append(0x0A)
        return data
    }

    static func decode(line: Data) throws -> NetMsg {
        try JSONDecoder().decode(NetMsg.self, from: line)
    }
}
