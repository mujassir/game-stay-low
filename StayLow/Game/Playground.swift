import Foundation
import CoreGraphics

/// Playground (#19): practice with no score, nothing banked and free continues.
/// The player picks what shows up more often. The last choices are remembered.
struct PlaygroundOptions: Codable, Equatable {
    static let startLevels = [1, 3, 5, 10, 15, 20]
    /// "Often": a fixed chance per bar, with level limits and wait times removed.
    static let oftenChance: CGFloat = 0.30

    var startLevel = 1
    var manyRings = false
    var gemsOften = false
    var magnetOften = false
    var slowdownOften = false
    var burstAlwaysFull = false

    private static let key = "playground.options.v1"

    static func load(_ defaults: UserDefaults = .standard) -> PlaygroundOptions {
        guard let data = defaults.data(forKey: key),
              let options = try? JSONDecoder().decode(PlaygroundOptions.self, from: data) else {
            return PlaygroundOptions()
        }
        return options
    }

    func save(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
