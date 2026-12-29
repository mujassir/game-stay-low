import CoreGraphics
import Foundation

/// Small, fast, seedable generator. The same seed gives the same numbers on every device.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE5_E9B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A number in 0..<1.
    mutating func unit() -> Double {
        Double(next() >> 11) * 0x1p-53
    }
}

/// The random choices for one bar of a course, each in 0..<1. Bar N gets the same
/// rolls on both phones of a match, whatever their speed or pickups (#39).
struct BarRolls: Equatable {
    var width: Double
    var x: Double
    var gap: Double
    var rings: Double
    var gem: Double
    var magnet: Double
    var slowdown: Double
    /// Map levels: which hurdle the bar is, and its side or direction. Drawn after the
    /// others, so the rolls above stay the same as before they existed.
    var hurdle: Double = 1
    var side: Double = 0.5
    /// Arcade hurdles: which of the allowed bars this one is. Drawn last, so every roll above
    /// stays the same as before it existed.
    var pick: Double = 0.5

    /// For bars made without rolls (start and rescue bars): nothing spawns.
    static let none = BarRolls(width: 0.5, x: 0.5, gap: 0.5, rings: 1, gem: 1, magnet: 1, slowdown: 1)
}

/// The steel rooms behind Arcade, Practice and matches (#99). Drawn by Docs/Art/arcade_backgrounds.py.
enum ArcadeRoom: String, CaseIterable {
    // The order is shared with Android: it decides which room a match gets.
    case steelPanels = "steel-panels"
    case factoryHall = "factory-hall"
    case pipeRoom = "pipe-room"
    case gearWorks = "gear-works"
    case vault

    /// Playing alone.
    static let solo = ArcadeRoom.gearWorks

    /// A random room for each match. It comes from the course's seed, so every player sees the same one.
    static func match(seed: UInt64) -> ArcadeRoom {
        allCases[Int(seed % UInt64(allCases.count))]
    }

    /// The drawing for a screen this shape: iPads have their own.
    func image(for size: CGSize) -> String {
        size.width > size.height * 0.56 ? "\(rawValue)-ipad" : rawValue
    }
}

enum Course {
    /// A seed that survives JSON as a whole number (below 2^53).
    static func newSeed() -> UInt64 {
        UInt64.random(in: 0..<(1 << 53))
    }

    /// One generator per bar, so a bar never depends on how many rolls came before it.
    static func rolls(seed: UInt64, barIndex: Int) -> BarRolls {
        var rng = SplitMix64(seed: seed ^ (UInt64(barIndex) &* 0xD6E8_FEB8_6659_FD93))
        return BarRolls(
            width: rng.unit(),
            x: rng.unit(),
            gap: rng.unit(),
            rings: rng.unit(),
            gem: rng.unit(),
            magnet: rng.unit(),
            slowdown: rng.unit(),
            hurdle: rng.unit(),
            side: rng.unit(),
            pick: rng.unit()
        )
    }

    /// Bars made at the start of a run, before any rise: difficulty grows with the bar's
    /// place in a match course, so bar N has the same size on both phones.
    static let startBars = 10
    /// About how many bars rise in the first minute; difficulty is full after them.
    static let barsToFullDifficulty = 93.0

    static func matchDifficulty(barIndex: Int) -> Double {
        min(1, max(0, Double(barIndex - startBars) / barsToFullDifficulty))
    }
}
