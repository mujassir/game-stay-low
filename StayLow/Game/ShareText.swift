import Foundation

/// What Share sends from the end screens. Never another player's name.
/// Android: ui/ShareText.kt, the same words.
enum ShareText {
    private static let link = "https://staylow.io"

    static func score(_ score: Int, level: Int, isNewBest: Bool) -> String {
        isNewBest
            ? "New best in Stay Low: \(score.formatted()), level \(level)! Can you beat it? \(link)"
            : "I scored \(score.formatted()) in Stay Low and reached level \(level)! Can you beat it? \(link)"
    }

    static func win(_ mode: MatchMode) -> String {
        "\(mode.isTeam ? "My team" : "I") won a \(mode.optionTitle) match in Stay Low! Play me: \(link)"
    }
}
