import Foundation

enum GameState: Equatable {
    case title
    case countdown
    case play
    case paused
    case dead
    /// A map level's finish bar was reached.
    case cleared
}
