import CoreGraphics
import Foundation

/// Where to draw another player's ball, from the places their phone sent. Late messages must not
/// show: the ball is played back by the sender's own clock, a little behind live, and further
/// behind on an uneven connection. It moves only the way a ball can: along its bar, off the edge,
/// then down. When that would take more than its top speed it goes out of sight and comes back
/// at the next right place, never flying there.
///
/// Points across the course, and down it (the bars' own rise is not in it).
struct GhostTrack {
    struct Sample {
        /// Seconds since GO on the sender's phone.
        let time: TimeInterval
        let x: CGFloat
        let y: CGFloat
        /// Sitting on a bar: that bar's left and right ends.
        let bar: ClosedRange<CGFloat>?
    }

    static let topSpeed: CGFloat = 260
    static let topFall: CGFloat = 780
    /// How much faster than a real ball it may go to catch up.
    static let hurry: CGFloat = 1.25
    static let hideTime: TimeInterval = 0.1
    /// Longer without a place than this and the way between isn't known.
    private static let longestGap: TimeInterval = 0.25
    /// Nothing heard: a ball on a bar stays there this long.
    private static let holdTime: TimeInterval = 1.5

    private var samples: [Sample] = []
    /// How late each of the last messages was: arrival less the time in it.
    private var lateness: [TimeInterval] = []
    private var playing: TimeInterval?
    private var lastNow: TimeInterval = 0
    private var shown: (x: CGFloat, y: CGFloat, resting: Bool)?
    private var hiddenUntil: TimeInterval = 0

    mutating func add(_ sample: Sample, at now: TimeInterval) {
        // Back in the run after a rescue, or a new run: their clock moved.
        if let last = samples.last, sample.time <= last.time {
            guard sample.time < last.time - 1 else { return }
            self = GhostTrack()
        }
        samples.append(sample)
        if samples.count > 60 { samples.removeFirst(samples.count - 60) }
        lateness.append(now - sample.time)
        if lateness.count > 45 { lateness.removeFirst(lateness.count - 45) }
    }

    /// How far behind the quickest message to play: enough for nearly all to be here in time.
    private var delay: TimeInterval {
        let sorted = lateness.sorted()
        guard let quickest = sorted.first else { return 0.1 }
        let usual = sorted[Int(Double(sorted.count - 1) * 0.9)] - quickest
        return min(0.4, max(0.1, usual + 0.09))
    }

    /// The ball's place now; nil while it's out of sight.
    mutating func place(at now: TimeInterval) -> CGPoint? {
        let step = max(0, min(0.1, now - lastNow))
        lastNow = now
        guard let newest = samples.last, let quickest = lateness.min() else { return nil }
        let target = now - quickest - delay
        if let was = playing, abs(target - was) < 0.4 {
            playing = was + step * min(1.25, max(0.75, 1 + (target - was) * 2))
        } else {
            playing = target
        }
        let time = playing ?? target
        guard time - newest.time < Self.holdTime, let next = way(at: time) else {
            return hide()
        }
        if let last = shown {
            var x = next.x
            let most = Self.topSpeed * Self.hurry * CGFloat(step)
            if last.resting, next.resting, abs(last.y - next.y) < 0.5 {
                // On the same bar: roll there, no faster than a ball can.
                if abs(next.x - last.x) > Self.topSpeed * 0.3 { return hide(until: now + Self.hideTime) }
                x = min(max(next.x, last.x - most), last.x + most)
            } else if abs(next.x - last.x) > most + 2
                        || abs(next.y - last.y) > Self.topFall * Self.hurry * CGFloat(step) + 2
                        || next.y < last.y - 2 {
                return hide(until: now + Self.hideTime)
            }
            shown = (x, next.y, next.resting)
        } else {
            guard now >= hiddenUntil else { return nil }
            shown = next
        }
        return shown.map { CGPoint(x: $0.x, y: $0.y) }
    }

    /// Out of sight for a moment: something is in its way on this screen.
    mutating func hideForNow(at now: TimeInterval) {
        _ = hide(until: now + Self.hideTime)
    }

    private mutating func hide(until time: TimeInterval = 0) -> CGPoint? {
        shown = nil
        hiddenUntil = max(hiddenUntil, time)
        return nil
    }

    private func way(at time: TimeInterval) -> (x: CGFloat, y: CGFloat, resting: Bool)? {
        guard let after = samples.firstIndex(where: { $0.time > time }) else {
            // Waiting for news: a ball on a bar rides it; one in the air can't hang there.
            guard let last = samples.last, last.bar != nil else { return nil }
            return (last.x, last.y, true)
        }
        guard after > 0 else { return nil }
        let a = samples[after - 1], b = samples[after]
        let span = b.time - a.time
        guard span <= Self.longestGap else {
            return a.bar != nil ? (a.x, a.y, true) : nil
        }
        let share = CGFloat((time - a.time) / span)
        let x = a.x + (b.x - a.x) * share
        guard let bar = a.bar else {
            return (x, a.y + (b.y - a.y) * share, false)
        }
        if b.bar != nil, abs(b.y - a.y) < 1 { return (x, a.y, true) }
        // Off its bar: over the edge first, then down.
        guard b.y > a.y, b.x < bar.lowerBound || b.x > bar.upperBound else { return nil }
        let edge = b.x > bar.upperBound ? bar.upperBound : bar.lowerBound
        let leaves = b.x == a.x ? 0 : min(1, max(0, (edge - a.x) / (b.x - a.x)))
        guard share > leaves else { return (x, a.y, true) }
        return (x, a.y + (b.y - a.y) * (share - leaves) / max(0.001, 1 - leaves), false)
    }
}
