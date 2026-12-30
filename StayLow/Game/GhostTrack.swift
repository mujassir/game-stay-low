import CoreGraphics
import Foundation

/// Where to draw another player's ball, from the places their phone sent. Late messages must not
/// show: the ball is played back by the sender's own clock, a little behind live, and further
/// behind on an uneven connection. It moves only the way a ball can: along its bar, off the edge,
/// then down, or up when a bar or the Shield throws it. When that would take much more than a
/// ball's speed it takes a short made-up way a ball could take, over the bars on this screen. With
/// none, it goes out of sight and comes back at the next right place, never flying there.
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

    /// A bar on this screen, down the course like the samples.
    struct Bar {
        let left: CGFloat, right: CGFloat, top: CGFloat
        /// Where a ball sitting on it is, and where one beside it is past it.
        let rest: CGFloat, clear: CGFloat

        init(left: CGFloat, right: CGFloat, top: CGFloat, height: CGFloat, ballRadius: CGFloat) {
            (self.left, self.right, self.top) = (left, right, top)
            rest = top - ballRadius
            clear = top + height + ballRadius
        }

        func holds(_ x: CGFloat) -> Bool { x > left && x < right }
    }

    static let topSpeed: CGFloat = 260
    static let topFall: CGFloat = 780
    /// The Shield's throw, and a little for rounding.
    private static let topThrow: CGFloat = 720
    /// The fastest it's drawn, to catch up: faster than a real ball. Past these it hides.
    static let mostAcross: CGFloat = 395
    static let mostFall: CGFloat = 1_075
    /// Thrown up, at most 700 (the Shield) on their phone.
    static let mostRise: CGFloat = 965
    /// Catching up by a made-up way takes at most this long; a longer one isn't drawn.
    static let longestChase: TimeInterval = 0.8
    /// Gravity on that way: the game's, sped up like the fall.
    private static let chaseGravity: CGFloat = 3_000
    /// A guess that landed first waits for a ball this far above.
    private static let shortWait: CGFloat = 78
    static let hideTime: TimeInterval = 0.05
    /// No news of a ball in the air: it falls on by itself this long.
    static let fallTime: TimeInterval = 0.15
    /// As in the game.
    private static let gravity: CGFloat = 1_600
    /// Off its bar and still within its ends on this screen: at most this far from one.
    private static let edgeSlack: CGFloat = 25
    /// A step sideways this much too long is slid over a few frames, no faster than a ball can.
    private static let slide: CGFloat = 8
    /// Longer without a place than this and the way between isn't known.
    private static let longestGap: TimeInterval = 0.25
    /// Nothing heard: a ball on a bar stays there this long.
    private static let holdTime: TimeInterval = 1.5

    private var samples: [Sample] = []
    /// How late each of the last messages was: arrival less the time in it.
    private var lateness: [TimeInterval] = []
    private var playing: TimeInterval?
    private var lastNow: TimeInterval = 0
    private typealias Place = (x: CGFloat, y: CGFloat, resting: Bool, rising: Bool)
    private var shown: Place?
    private var hiddenUntil: TimeInterval = 0
    /// Down is positive.
    private var fallSpeed: CGFloat = 0
    /// Where it's drawn is a guess, not a place they sent.
    private var isMadeUp = false
    /// Since when it's been catching up.
    private var chaseStart: TimeInterval?
    private var bars: [Bar] = []
    private var across: ClosedRange<CGFloat> = 0...10_000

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
        let usual = sorted[Int(Double(sorted.count - 1) * 0.96)] - quickest
        return min(0.4, max(0.1, usual + 0.09))
    }

    /// The ball's place now; nil while it's out of sight.
    /// `bars`: the ones on this screen, to make up a way along when theirs isn't known in time;
    /// `across`: how far to the sides a ball can go.
    mutating func place(at now: TimeInterval, bars: [Bar] = [], across: ClosedRange<CGFloat> = 0...10_000) -> CGPoint? {
        self.bars = bars
        self.across = across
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
        guard time - newest.time < Self.holdTime else { return hide() }
        guard let last = shown else {
            guard let next = way(at: time) else { return hide() }
            guard now >= hiddenUntil else { return nil }
            shown = next
            return CGPoint(x: next.x, y: next.y)
        }
        let known = way(at: time)
        if isWaiting(at: time) {
            // No news of a ball in the air: down to the next bar here, and wait on it.
            if let known, !isMadeUp, fits(known, after: last, step: step) {
                show(known, after: last, step: step)
            } else {
                guard let next = dropped(last, step: step) else { return hide() }
                isMadeUp = true
                shown = next
            }
        } else if let known, fits(known, after: last, step: step) {
            isMadeUp = false
            chaseStart = nil
            show(known, after: last, step: step)
        } else {
            // It can't have got there from here in time: a way a ball could take, if it's short.
            let start = chaseStart ?? now
            guard let goal = known ?? landing(after: time),
                  catches(goal, from: last, within: Self.longestChase - (now - start)),
                  let next = chased(goal, from: last, step: CGFloat(step))
            else { return hide(until: now + Self.hideTime) }
            chaseStart = start
            isMadeUp = true
            shown = next
        }
        return shown.map { CGPoint(x: $0.x, y: $0.y) }
    }

    private mutating func show(_ next: Place, after last: Place, step: TimeInterval) {
        let most = Self.mostAcross * CGFloat(step)
        fallSpeed = next.resting || step <= 0 ? 0 : (next.y - last.y) / CGFloat(step)
        shown = (min(max(next.x, last.x - most), last.x + most), next.y, next.resting, next.rising)
    }

    /// Whether a ball could be at `next` one step after `last`.
    private func fits(_ next: Place, after last: Place, step: TimeInterval) -> Bool {
        // On the same bar it rolls there, no faster than a ball can, however far it is.
        if last.resting, next.resting, abs(last.y - next.y) < 0.5 { return !bars.isEmpty || abs(next.x - last.x) <= Self.topSpeed * 0.3 }
        let step = CGFloat(step)
        guard abs(next.x - last.x) <= Self.mostAcross * step + Self.slide,
              next.y - last.y <= Self.mostFall * step + 2,
              last.y - next.y <= (next.rising || last.rising ? Self.mostRise * step : 0) + 2
        else { return false }
        return next.y <= last.y || !bars.contains { bar in
            guard last.y < bar.top, next.y >= bar.top else { return false }
            let x = last.x + (next.x - last.x) * (bar.top - last.y) / (next.y - last.y)
            return x > bar.left && x < bar.right
        }
    }

    // MARK: - A made-up way, when theirs isn't known

    /// In the air, and the next place isn't here yet or comes too long after the last.
    private func isWaiting(at time: TimeInterval) -> Bool {
        guard let after = samples.firstIndex(where: { $0.time > time }) else { return samples.last?.bar == nil }
        return after > 0 && samples[after - 1].bar == nil && samples[after].time - samples[after - 1].time > Self.longestGap
    }

    /// Off a bar in a way that doesn't fit this screen: where it was next, if that's lower.
    private func landing(after time: TimeInterval) -> Place? {
        guard let after = samples.firstIndex(where: { $0.time > time }), after > 0,
              samples[after - 1].bar != nil, samples[after].y > samples[after - 1].y
        else { return nil }
        let b = samples[after]
        return (b.x, b.y, b.bar != nil, false)
    }

    /// One step straight down as in the game; it stays on the first bar. Nil with no bar under it.
    private mutating func dropped(_ last: Place, step: TimeInterval) -> Place? {
        if last.resting { return last }
        guard let bar = bars.filter({ $0.rest >= last.y - 0.5 && $0.holds(last.x) }).min(by: { $0.rest < $1.rest }) else { return nil }
        fallSpeed = min(Self.topFall, fallSpeed + Self.gravity * CGFloat(step))
        let y = last.y + fallSpeed * CGFloat(step)
        guard fallSpeed > 0, y >= bar.rest else { return (last.x, y, false, fallSpeed < 0) }
        fallSpeed = 0
        return (last.x, bar.rest, true, false)
    }

    /// Whether the made-up way gets to `goal` in this long.
    private func catches(_ goal: Place, from last: Place, within time: TimeInterval) -> Bool {
        guard !bars.isEmpty else { return false }
        var track = self
        var place = last
        let step: CGFloat = 1.0 / 60
        for _ in 0..<max(0, Int(time * 60)) {
            guard let next = track.chased(goal, from: place, step: step) else { return false }
            place = next
            if abs(place.y - goal.y) < 1, abs(place.x - goal.x) < 1 { return true }
        }
        return false
    }

    /// One step towards `goal`: along the bar, off the end nearer to it, down and across, and onto
    /// any bar in the way. Nil when there's no such way.
    private mutating func chased(_ goal: Place, from last: Place, step: CGFloat) -> Place? {
        let most = Self.mostAcross * step
        func toward(_ x: CGFloat) -> CGFloat { min(max(x, last.x - most), last.x + most) }
        let goalX = min(max(goal.x, across.lowerBound), across.upperBound)
        if last.resting, abs(last.y - goal.y) < 0.5 { return (toward(goalX), last.y, true, false) }
        if last.resting, goal.y < last.y {
            // Here a moment before them: it waits, if they're about to come down.
            return !goal.resting && !goal.rising && last.y - goal.y < Self.shortWait ? last : nil
        }
        if last.resting, let bar = bars.first(where: { abs($0.rest - last.y) < 0.5 && $0.holds(last.x) }) {
            let ends = [bar.left - 1.5, bar.right + 1.5].filter { across.contains($0) }
            guard let end = ends.min(by: { abs($0 - goalX) < abs($1 - goalX) }) else { return nil }
            fallSpeed = 0
            return (toward(end), last.y, abs(end - last.x) > most, false)
        }
        guard goal.y >= last.y - 2 else { return nil }
        fallSpeed = min(Self.mostFall, fallSpeed + Self.chaseGravity * step)
        let y = min(last.y + fallSpeed * step, max(last.y, goal.y))
        var x = toward(goalX)
        // Beside a bar: not into its end. The one it's going to may be landed on.
        for bar in bars where y > bar.rest && y < bar.clear && !(goal.resting && abs(bar.rest - goal.y) < 0.5) {
            if last.x <= bar.left { x = min(x, bar.left) } else if last.x >= bar.right { x = max(x, bar.right) }
        }
        let under = bars.filter { last.y <= $0.rest + 0.5 && y >= $0.rest - 0.01 && $0.holds(x) }
        if fallSpeed > 0, let bar = under.min(by: { $0.rest < $1.rest }) {
            fallSpeed = 0
            return (x, bar.rest, true, false)
        }
        // Beside the bar it was going to.
        if goal.resting, y >= goal.y - 0.01 { return nil }
        return (x, y, false, fallSpeed < 0)
    }

    /// Out of sight for a moment: something is in its way on this screen.
    mutating func hideForNow(at now: TimeInterval) {
        _ = hide(until: now + Self.hideTime)
    }

    private mutating func hide(until time: TimeInterval = 0) -> CGPoint? {
        shown = nil
        isMadeUp = false
        chaseStart = nil
        fallSpeed = 0
        hiddenUntil = max(hiddenUntil, time)
        return nil
    }

    private func way(at time: TimeInterval) -> Place? {
        guard let after = samples.firstIndex(where: { $0.time > time }) else {
            // Waiting for news: a ball on a bar rides it; one in the air can't hang there.
            guard let last = samples.last else { return nil }
            return last.bar != nil ? (last.x, last.y, true, false) : fall(from: last, until: time)
        }
        guard after > 0 else { return nil }
        let a = samples[after - 1], b = samples[after]
        let span = b.time - a.time
        guard span <= Self.longestGap else {
            return a.bar != nil ? (a.x, a.y, true, false) : nil
        }
        let share = CGFloat((time - a.time) / span)
        let x = a.x + (b.x - a.x) * share
        guard let bar = a.bar else {
            // Higher up on a bar isn't a throw: a ball only lands on its way down.
            return (x, a.y + (b.y - a.y) * share, false, Self.isThrow(a, b))
        }
        if b.bar != nil, abs(b.y - a.y) < 1 { return (x, a.y, true, false) }
        // Thrown up off its bar.
        if Self.isThrow(a, b) { return (x, a.y + (b.y - a.y) * share, false, true) }
        // Off its bar: over the edge first, then down.
        guard b.y > a.y else { return nil }
        if bar.contains(b.x) {
            // Their bar ends a little sooner than this screen's: it did go over the nearer edge.
            let edge = bar.upperBound - b.x < b.x - bar.lowerBound ? bar.upperBound : bar.lowerBound
            guard abs(edge - b.x) < Self.edgeSlack else { return nil }
            // As long to the edge as a ball takes, with some time left to fall.
            let leaves = min(0.75, max(0.25, abs(edge - a.x) / (Self.topSpeed * CGFloat(span))))
            if share < leaves { return (a.x + (edge - a.x) * share / leaves, a.y, true, false) }
            return (edge, a.y + (b.y - a.y) * (share - leaves) / (1 - leaves), false, false)
        }
        let edge = b.x > bar.upperBound ? bar.upperBound : bar.lowerBound
        let leaves = b.x == a.x ? 0 : min(1, max(0, (edge - a.x) / (b.x - a.x)))
        guard share > leaves else { return (x, a.y, true, false) }
        return (x, a.y + (b.y - a.y) * (share - leaves) / max(0.001, 1 - leaves), false, false)
    }

    /// Up no faster than the Shield throws. A faster hop up is a Burst's bar, which only they have.
    private static func isThrow(_ a: Sample, _ b: Sample) -> Bool {
        b.bar == nil && b.y < a.y && a.y - b.y < topThrow * CGFloat(b.time - a.time)
    }

    /// In the air with no news: on as it was going, for a moment.
    private func fall(from last: Sample, until time: TimeInterval) -> Place? {
        let ahead = time - last.time
        guard ahead < Self.fallTime, samples.count > 1 else { return nil }
        let before = samples[samples.count - 2]
        let step = CGFloat(last.time - before.time)
        guard before.bar == nil, step > 0, step < 0.2 else { return nil }
        let speed = min(Self.topFall, (last.y - before.y) / step + Self.gravity * step / 2)
        let later = min(Self.topFall, speed + Self.gravity * CGFloat(ahead))
        return (last.x + (last.x - before.x) / step * CGFloat(ahead), last.y + (speed + later) / 2 * CGFloat(ahead), false, speed < 0)
    }
}
