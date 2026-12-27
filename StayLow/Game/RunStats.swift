import Foundation

/// Per-run bests for the 1.3.0 Game Center boards that `score`, `elapsed` and
/// `ringsCollected` don't already give. Reset at the start of every run.
struct RunStats: Equatable {
    /// 60-Second Sprint: the banked score is read when the run's time reaches this.
    static let sprintSeconds: TimeInterval = 60

    /// Banked score when the run reached 60 s; nil before then.
    private(set) var sprintScore: Int?
    /// Most bars skipped in one drop that ended in a safe landing.
    private(set) var longestChain = 0
    /// Score at the run's first death; nil until it dies once.
    private(set) var oneLifeScore: Int?
    /// Largest skip bonus banked in one landing, multipliers included.
    private(set) var biggestDrop = 0

    /// Call as the run's time grows. Resume time counts: `elapsed` carries on after a Resume.
    mutating func noteTime(elapsed: TimeInterval, bankedScore: Int) {
        guard sprintScore == nil, elapsed >= Self.sprintSeconds else { return }
        sprintScore = bankedScore
    }

    /// Call when a drop's pending skip points are banked on a safe landing.
    /// A drop that ends in death is never banked, so it never counts.
    mutating func noteBankedDrop(points: Int, barsSkipped: Int) {
        longestChain = max(longestChain, barsSkipped)
        biggestDrop = max(biggestDrop, points)
    }

    /// Call on each death; only the first one is kept, so Resume can't raise One Life.
    mutating func noteDeath(bankedScore: Int) {
        guard oneLifeScore == nil else { return }
        oneLifeScore = bankedScore
    }

    /// 60-Second Sprint value: the 60 s snapshot, or the final score of a shorter run.
    func sprint(finalScore: Int) -> Int { sprintScore ?? finalScore }

    /// One Life value: the score at the first death, or the final score of a run that never died.
    func oneLife(finalScore: Int) -> Int { oneLifeScore ?? finalScore }
}

/// One finished run, as sent to Game Center.
struct RunResult: Equatable {
    var seconds = 0
    var score = 0
    var rings = 0
    /// Lifetime games played after this run; 0 when the run was too short to count.
    var gamesPlayed = 0
    var sprint60 = 0
    var chainLeap = 0
    var oneLife = 0
    var biggestDrop = 0

    /// Runs shorter than this don't add to Games Played, so quick deaths can't pump it.
    static let minimumCountedSeconds = 5

    var countsAsGame: Bool { seconds >= Self.minimumCountedSeconds }

    /// Value for each board, leaving out zeros.
    var leaderboardScores: [String: Int] {
        let all: [String: Int] = [
            GameCenterIDs.leaderboardSurvival: seconds,
            GameCenterIDs.leaderboardHighScore: score,
            GameCenterIDs.leaderboardRingsRun: rings,
            GameCenterIDs.leaderboardGamesPlayed: gamesPlayed,
            GameCenterIDs.leaderboardSprint60: sprint60,
            GameCenterIDs.leaderboardChainLeap: chainLeap,
            GameCenterIDs.leaderboardOneLife: oneLife,
            GameCenterIDs.leaderboardBiggestDrop: biggestDrop,
        ]
        return all.filter { $0.value > 0 }
    }

    // Saved with an unfinished run, so a run recovered after the app is closed sends everything.
    private enum Key {
        static let score = "score"
        static let seconds = "seconds"
        static let rings = "rings"
        static let sprint60 = "sprint60"
        static let chainLeap = "chainLeap"
        static let oneLife = "oneLife"
        static let biggestDrop = "biggestDrop"
    }

    /// Fields for the saved-run dictionary (Games Played is counted on recovery, not saved).
    var savedFields: [String: Int] {
        [
            Key.score: score, Key.seconds: seconds, Key.rings: rings,
            Key.sprint60: sprint60, Key.chainLeap: chainLeap,
            Key.oneLife: oneLife, Key.biggestDrop: biggestDrop,
        ]
    }

    /// Reads a saved run. A run saved by 1.2.0 has only score and seconds; the boards it
    /// didn't track stay 0 rather than guess.
    init(saved: [String: Int]) {
        score = saved[Key.score] ?? 0
        seconds = saved[Key.seconds] ?? 0
        rings = saved[Key.rings] ?? 0
        sprint60 = saved[Key.sprint60] ?? 0
        chainLeap = saved[Key.chainLeap] ?? 0
        oneLife = saved[Key.oneLife] ?? 0
        biggestDrop = saved[Key.biggestDrop] ?? 0
    }

    init(seconds: Int, score: Int, rings: Int, stats: RunStats) {
        self.seconds = seconds
        self.score = score
        self.rings = rings
        sprint60 = stats.sprint(finalScore: score)
        chainLeap = stats.longestChain
        oneLife = stats.oneLife(finalScore: score)
        biggestDrop = stats.biggestDrop
    }

    init() {}
}
