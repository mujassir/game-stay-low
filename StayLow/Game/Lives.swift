import CoreGraphics
import Foundation

/// Lives in a run, and the Life and Shield pickups. The same numbers as Lives.kt on Android.
/// Every number is a first guess to tune after test play.
enum Lives {
    /// Lives at the start of an Arcade run, and the most a run can hold.
    static let start = 3
    static let most = 5
    /// Points for a Life picked up with `most` lives already.
    static let fullPoints = 500

    /// After losing a life: how long the ball is away, and the Shield it comes back with.
    static let awaySeconds: TimeInterval = 1
    static let returnShield: TimeInterval = 2

    /// The next ball drops in from above the screen onto its bar, with one small hop.
    /// Only drawn: the ball is already on its bar in the rules, and can be steered.
    static let dropFall: TimeInterval = 0.42
    static let dropHop: TimeInterval = 0.2
    static let dropHopHeight: CGFloat = 16

    /// How far above its real place the ball is drawn, `time` after coming back; 0 when the drop is over.
    static func dropHeight(at time: TimeInterval, from height: CGFloat) -> CGFloat {
        if time < dropFall {
            let t = CGFloat(max(0, time) / dropFall)
            return height * (1 - t * t)
        }
        let t = CGFloat((time - dropFall) / dropHop)
        return t < 1 ? dropHopHeight * 4 * t * (1 - t) : 0
    }

    /// A Shield lasts this long, or until its first hit.
    static let shieldSeconds: TimeInterval = 20
    /// The bubble blinks for its last seconds.
    static let shieldWarning: TimeInterval = 3
    /// Upward speed off the saw when the Shield takes the hit: about two bars high.
    static let shieldBounce: CGFloat = 700

    static let lifeSize: CGFloat = 24
    static let shieldSize: CGFloat = 30
    static let bubbleSize: CGFloat = 40

    /// What waits on a bar; a bar has one of them at most.
    enum Pickup { case life, shield }

    /// One Life in every stretch of this many bars, from the first bar on.
    static let lifeFirstBar = 100
    static let lifeEvery = 200
    static let shieldFirstBar = 60
    static let shieldEvery = 100

    private static let lifeSalt: UInt64 = 0x4C49_4645
    private static let shieldSalt: UInt64 = 0x5348_4945_4C44

    /// Whether bar `index` of the course has a Life. Odd bars, which are the ones that can be hurdles.
    static func hasLife(seed: UInt64, index: Int) -> Bool {
        index % 2 == 1 && isPlace(seed: seed, index: index, first: lifeFirstBar, every: lifeEvery, salt: lifeSalt)
    }

    /// Whether bar `index` of the course has a Shield. Even bars, which are always plain.
    static func hasShield(seed: UInt64, index: Int) -> Bool {
        index % 2 == 0 && isPlace(seed: seed, index: index, first: shieldFirstBar, every: shieldEvery, salt: shieldSalt)
    }

    /// Each stretch picks one of its pairs of bars, from the course's seed alone.
    private static func isPlace(seed: UInt64, index: Int, first: Int, every: Int, salt: UInt64) -> Bool {
        guard index >= first else { return false }
        let stretch = (index - first) / every
        var rng = SplitMix64(seed: seed ^ salt ^ (UInt64(stretch) &* 0xD6E8_FEB8_6659_FD93))
        return (index - first) % every / 2 == Int(rng.unit() * Double(every / 2))
    }
}
