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
    var shieldOften = false
    var burstAlwaysFull = false
    /// A full Burst fires by itself instead of a death. Free; Shop saves are never used.
    var autoBurst = false
    /// Special bars to meet from the start. Only those the career title has opened are used.
    var bars: Set<BarKind> = []

    init(
        startLevel: Int = 1,
        manyRings: Bool = false,
        gemsOften: Bool = false,
        magnetOften: Bool = false,
        slowdownOften: Bool = false,
        shieldOften: Bool = false,
        burstAlwaysFull: Bool = false,
        autoBurst: Bool = false,
        bars: Set<BarKind> = []
    ) {
        self.startLevel = startLevel
        self.manyRings = manyRings
        self.gemsOften = gemsOften
        self.magnetOften = magnetOften
        self.slowdownOften = slowdownOften
        self.shieldOften = shieldOften
        self.burstAlwaysFull = burstAlwaysFull
        self.autoBurst = autoBurst
        self.bars = bars
    }

    /// Choices saved before an option existed keep their values; the new one starts off.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        startLevel = try c.decodeIfPresent(Int.self, forKey: .startLevel) ?? 1
        manyRings = try c.decodeIfPresent(Bool.self, forKey: .manyRings) ?? false
        gemsOften = try c.decodeIfPresent(Bool.self, forKey: .gemsOften) ?? false
        magnetOften = try c.decodeIfPresent(Bool.self, forKey: .magnetOften) ?? false
        slowdownOften = try c.decodeIfPresent(Bool.self, forKey: .slowdownOften) ?? false
        shieldOften = try c.decodeIfPresent(Bool.self, forKey: .shieldOften) ?? false
        burstAlwaysFull = try c.decodeIfPresent(Bool.self, forKey: .burstAlwaysFull) ?? false
        autoBurst = try c.decodeIfPresent(Bool.self, forKey: .autoBurst) ?? false
        // By name, so a bar this version doesn't know is left out instead of losing every choice.
        bars = Set((try c.decodeIfPresent([String].self, forKey: .bars) ?? []).compactMap(BarKind.init))
    }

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
