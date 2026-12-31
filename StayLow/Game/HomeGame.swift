import Foundation

/// The game that plays itself behind Home: a ball that rolls off each bar, drops to the next and
/// picks up rings. Only a picture: no score, bank, sound or real run. Units are Home's points.
struct HomeGame {
    struct Ring {
        let x: CGFloat
        var isTaken = false
    }

    struct Bar {
        let x: CGFloat
        var y: CGFloat
        let width: CGFloat
        /// The side the ball rolls off: -1 or 1.
        let side: CGFloat
        var rings: [Ring] = []

        /// Where the ball's center is once it is clear of the bar.
        var exit: CGFloat { x + side * (width / 2 + HomeGame.ballRadius) }
    }

    struct Popup {
        let text: String
        let x: CGFloat
        var y: CGFloat
        var alpha: CGFloat = 1
    }

    static let ballRadius: CGFloat = 11
    static let barHeight: CGFloat = 12
    /// A ring's center above its bar.
    static let ringLift: CGFloat = 13
    private static let gap: CGFloat = 100
    private static let speed: CGFloat = 40
    private static let widths: ClosedRange<CGFloat> = 84...128

    let lane: ClosedRange<CGFloat>
    let height: CGFloat
    /// Bars rise this high before the ball rolls off.
    let target: CGFloat

    private(set) var bars: [Bar]
    private(set) var ball: CGPoint
    private(set) var popups: [Popup] = []
    /// 1 on landing, then down to 0.
    private(set) var squash: CGFloat = 0
    private(set) var seconds: CGFloat = 0

    private var current = 0
    private var isOnBar = true
    private var rollSpeed: CGFloat = 0
    private var fallSpeed: CGFloat = 0
    private var fallX: CGFloat
    private var rng: SplitMix64

    init(lane: ClosedRange<CGFloat>, height: CGFloat, target: CGFloat, seed: UInt64 = .random(in: 0...UInt64.max)) {
        self.lane = lane
        self.height = height
        self.target = target
        rng = SplitMix64(seed: seed)
        let middle = (lane.lowerBound + lane.upperBound) / 2
        var first = Bar(x: middle, y: target, width: Self.widths.lowerBound + 20, side: 1)
        first.rings = Self.rings(on: first, from: middle - 20)
        bars = [first]
        ball = CGPoint(x: middle - 20, y: target - Self.ballRadius)
        fallX = ball.x
        addBars()
        // Open mid-game, with the ball on its way down.
        for _ in 0..<150 { step(0.02) }
    }

    /// Moves on by the time since the last frame. After a long break it goes on where it was.
    mutating func advance(_ time: TimeInterval) {
        // In steps of a 60th at most: the ball rolls and lands the same however often Home is drawn.
        let time = min(max(time, 0), 0.05)
        let steps = max(1, Int((time * 60).rounded(.up)))
        for _ in 0..<steps { step(CGFloat(time) / CGFloat(steps)) }
    }

    private mutating func step(_ dt: CGFloat) {
        seconds += dt
        for i in bars.indices { bars[i].y -= Self.speed * dt }
        while let top = bars.first, top.y < -20, current > 0 {
            bars.removeFirst()
            current -= 1
        }
        addBars()

        squash = max(0, squash - dt * 5)
        if isOnBar { roll(dt) } else { fall(dt) }

        for i in popups.indices {
            popups[i].y -= 34 * dt
            popups[i].alpha -= 1.1 * dt
        }
        popups.removeAll { $0.alpha <= 0 }
    }

    private mutating func roll(_ dt: CGFloat) {
        let bar = bars[current]
        ball.y = bar.y - Self.ballRadius
        let wanted = bar.y < target ? bar.side * 135 : 0
        rollSpeed += (wanted - rollSpeed) * min(1, dt * 6)
        ball.x += rollSpeed * dt
        for i in bar.rings.indices where !bar.rings[i].isTaken && abs(bar.rings[i].x - ball.x) < 12 {
            bars[current].rings[i].isTaken = true
            popups.append(Popup(text: "+25", x: bar.rings[i].x, y: bar.y - 34))
        }
        if (ball.x - bar.x) * bar.side > bar.width / 2 {
            isOnBar = false
            fallSpeed = 0
            fallX = bar.exit
            current += 1
        }
    }

    private mutating func fall(_ dt: CGFloat) {
        fallSpeed += 1000 * dt
        ball.y += fallSpeed * dt
        ball.x += (fallX - ball.x) * min(1, dt * 10)
        let bar = bars[current]
        guard ball.y >= bar.y - Self.ballRadius else { return }
        ball.y = bar.y - Self.ballRadius
        isOnBar = true
        squash = 1
        rollSpeed = 0
        popups.append(Popup(text: "+100", x: ball.x, y: bar.y - 40))
    }

    private mutating func addBars() {
        while let last = bars.last, last.y < height + Self.gap {
            bars.append(next(after: last))
        }
    }

    /// A bar under the one before, wherever the ball drops off it.
    private mutating func next(after last: Bar) -> Bar {
        let width = CGFloat.random(in: Self.widths, using: &rng)
        let wanted = last.exit + CGFloat.random(in: -0.35...0.35, using: &rng) * width
        let x = min(max(wanted, lane.lowerBound + width / 2), lane.upperBound - width / 2)
        var side: CGFloat = last.exit > x ? -1 : 1
        // Room for the ball beside the bar, inside the lane.
        if side > 0, x + width / 2 + 2 * Self.ballRadius > lane.upperBound { side = -1 }
        if side < 0, x - width / 2 - 2 * Self.ballRadius < lane.lowerBound { side = 1 }
        var bar = Bar(x: x, y: last.y + Self.gap, width: width, side: side)
        bar.rings = Self.rings(on: bar, from: last.exit)
        return bar
    }

    /// Up to three rings between where the ball lands and where it rolls off.
    private static func rings(on bar: Bar, from landing: CGFloat) -> [Ring] {
        let end = bar.x + bar.side * bar.width / 2
        let direction: CGFloat = end < landing ? -1 : 1
        let count = min(3, Int(abs(end - landing) / 24))
        return (0..<count).map { Ring(x: landing + direction * (CGFloat($0 + 1) * 24 - 2)) }
    }
}
