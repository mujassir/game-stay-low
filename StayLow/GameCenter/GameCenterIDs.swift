import Foundation

/// IDs must match App Store Connect → Game Center configuration.
enum GameCenterIDs {
    static let leaderboardSurvival = "staylow_survival_seconds"
    static let leaderboardHighScore = "staylow_high_score"
    static let leaderboardRingsRun = "staylow_rings_run"
    static let leaderboardGamesPlayed = "staylow_games_played"
    static let leaderboardSprint60 = "staylow_sprint_60"
    static let leaderboardChainLeap = "staylow_chain_leap"
    static let leaderboardOneLife = "staylow_one_life"
    static let leaderboardBiggestDrop = "staylow_biggest_drop"

    static let allLeaderboards = [
        leaderboardSurvival, leaderboardHighScore, leaderboardRingsRun, leaderboardGamesPlayed,
        leaderboardSprint60, leaderboardChainLeap, leaderboardOneLife, leaderboardBiggestDrop,
    ]

    static let achieveSurvive30 = "staylow_survive_30"
    static let achieveSurvive60 = "staylow_survive_60"
    static let achieveSurvive120 = "staylow_survive_120"
    static let achieveGames10 = "staylow_games_10"
    static let achieveGames100 = "staylow_games_100"
    static let achieveGames1000 = "staylow_games_1000"
    static let achieveScore100k = "staylow_score_100k"
    static let achieveScore1M = "staylow_score_1m"
    static let achieveRings500 = "staylow_rings_500"
    static let achieveRings1000 = "staylow_rings_1000"
    static let achieveSprint25k = "staylow_sprint_25k"
    static let achieveChain5 = "staylow_chain_5"
    static let achieveChain10 = "staylow_chain_10"
    static let achieveOneLife250k = "staylow_onelife_250k"
    static let achieveDrop3000 = "staylow_drop_3000"
    static let achieveDrop10000 = "staylow_drop_10000"
}
