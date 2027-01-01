import Foundation

/// What Share sends from the end screens. Never another player's name.
/// Android: ui/ShareText.kt, the same words.
enum ShareText {
    private static let link = "https://staylow.io"

    static func score(_ score: Int, bars: Int, isNewBest: Bool) -> String {
        isNewBest
            ? "New best in Stay Low: \(score.formatted()), \(Self.bars(bars)) cleared! Can you beat it? \(link)"
            : "I scored \(score.formatted()) in Stay Low and cleared \(Self.bars(bars))! Can you beat it? \(link)"
    }

    /// "1 bar", "164 bars".
    static func bars(_ count: Int) -> String { "\(count.formatted()) \(count == 1 ? "bar" : "bars")" }

    static func win(_ mode: MatchMode) -> String {
        "\(mode.isTeam ? "My team" : "I") won a \(mode.optionTitle) match in Stay Low! Play me: \(link)"
    }
}
