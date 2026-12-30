import CoreGraphics
import Foundation

// The moving pictures in How to Play. Each is a few bars, a ball and what its thumb does when; the
// game's own rules (falling, combos, the green half, each kind of bar) do the rest, so the numbers
// that pop are the ones a run gives. Nothing here is scored, banked, heard or saved.
// Android: ui/LessonClips.kt has the same clips.

struct LessonClip {
    struct Bar {
        /// The middle, and the top edge. In the clip's own points, y down.
        var x: CGFloat
        var y: CGFloat
        var width: CGFloat
        var hurdle: Hurdle?
        /// Rings, from the bar's middle.
        var rings: [CGFloat] = []
        var isFinish = false
        /// Conveyor: where it pushes.
        var direction: CGFloat = 1
    }

    struct Player {
        var bar: Int
        var x: CGFloat
        /// Over the ball, in Friends.
        var name: String?
        /// Other players' balls: `MatchColor`'s order; nil is the game's orange.
        var color: Int?
        /// Starts above its bar, on the way down.
        var isInAir = false
    }

    enum Act {
        /// Hold a side until the ball gets to this x, then let go.
        case go(CGFloat)
        case tapBurst
        case tapDouble
        /// Back on a bar after a fall.
        case revive(bar: Int, x: CGFloat)
    }

    struct Cue {
        let at: Double
        var player = 0
        let act: Act

        init(_ at: Double, _ act: Act, player: Int = 0) {
            self.at = at
            self.act = act
            self.player = player
        }
    }

    enum Pickup { case magnet, slowdown }

    struct Gift {
        let kind: Pickup
        let bar: Int
        /// From the bar's middle.
        let x: CGFloat
    }

    /// What is drawn besides bars and balls.
    struct Shows: OptionSet {
        let rawValue: Int
        /// The lower half, where landings pay double.
        static let greenZone = Shows(rawValue: 1)
        static let topLine = Shows(rawValue: 2)
        static let saw = Shows(rawValue: 4)
        /// The player's thumbs.
        static let thumbs = Shows(rawValue: 8)
        static let burst = Shows(rawValue: 16)
        static let double = Shows(rawValue: 32)
        /// The rings so far, at the top.
        static let bank = Shows(rawValue: 64)
        /// A boss's saw, rising and sinking.
        static let waves = Shows(rawValue: 128)
        /// No numbers pop.
        static let quiet = Shows(rawValue: 256)
    }

    /// The small ones on the chapters' cards are narrower.
    var width: CGFloat = 320
    var height: CGFloat = 160
    var bars: [Bar]
    var players: [Player]
    var cues: [Cue] = []
    /// How fast the bars rise.
    var rise: CGFloat = 0
    var seconds: Double
    /// The moment shown with Reduce Motion on.
    var still: Double
    var gift: Gift?
    /// Bars cleared at the start, and to clear.
    var goal: (from: Int, of: Int)?
    var shows: Shows = []
}

/// A clip being played.
struct LessonRun {
    struct Ring: Equatable {
        let x: CGFloat
        var isTaken = false
    }

    struct Bar {
        var x: CGFloat
        var y: CGFloat
        let width: CGFloat
        let hurdle: Hurdle?
        let isFinish: Bool
        let direction: CGFloat
        let baseX: CGFloat
        var rings: [Ring]
        let canSweep: Bool
        var isCleared = false
        var isGone = false
        /// Ghost bars are not: the ball falls through.
        var isSolid = true
        /// Ghost: when the ball went through.
        var touchedAt: Double?
        var crumbleLeft: CGFloat?

        var left: CGFloat { x - width / 2 }
        var right: CGFloat { x + width / 2 }
    }

    struct Ball {
        var x: CGFloat
        var y: CGFloat
        var speed: CGFloat = 0
        var fall: CGFloat = 0
        var bar: Int?
        /// Held until here; nil with the thumb off.
        var target: CGFloat?
        var skipped = 0
        var pending = 0
        /// 1 on landing, then down to 0.
        var squash: CGFloat = 0
        var isOut = false
        let name: String?
        let color: Int?

        /// Which side is held: -1, 0 or 1.
        var held: CGFloat {
            guard let target, !isOut else { return 0 }
            return target < x ? -1 : 1
        }
    }

    enum Tone { case plain, good, gold, danger }

    struct Popup {
        let text: String
        let tone: Tone
        let size: CGFloat
        let x: CGFloat
        let y: CGFloat
        var age: CGFloat = 0

        static let life: CGFloat = 1.25
    }

    /// A bar in pieces.
    struct Broken {
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        let hurdle: Hurdle?
        var age: CGFloat = 0

        static let life: CGFloat = 0.7
    }

    /// A ring on its way to the ball.
    struct Pulled {
        let x: CGFloat
        let y: CGFloat
        var age: CGFloat

        static let life: CGFloat = 0.45
    }

    static let ballRadius: CGFloat = 12.1
    static let barHeight: CGFloat = 12
    static let ringLift: CGFloat = 20
    static let sawHeight: CGFloat = 22
    static let burstCost = 50
    // Slower than a run, so each step can be followed.
    private static let rollSpeed: CGFloat = 120
    private static let gravity: CGFloat = 900
    private static let maxFall: CGFloat = 520
    private static let step = 1.0 / 120

    let clip: LessonClip
    private(set) var seconds = 0.0
    private(set) var bars: [Bar]
    private(set) var balls: [Ball]
    private(set) var popups: [Popup] = []
    private(set) var broken: [Broken] = []
    private(set) var pulled: [Pulled] = []
    private(set) var charge = 46
    private(set) var ringsTaken = 0
    private(set) var barsCleared = 0
    private(set) var giftIsTaken = false
    /// Seconds a pickup has left.
    private(set) var magnetLeft: CGFloat = 0
    private(set) var slowLeft: CGFloat = 0
    private(set) var isDouble = false
    private(set) var isFinished = false
    /// Since the last tap on a button, for its press.
    private(set) var tapAge: CGFloat = 9
    /// The burst's wave: where, and how long ago.
    private(set) var wave: (at: CGPoint, age: CGFloat)?
    private var cuesDone = 0

    init(_ clip: LessonClip) {
        self.clip = clip
        bars = clip.bars.map { bar in
            Bar(
                x: bar.x, y: bar.y, width: bar.width, hurdle: bar.hurdle, isFinish: bar.isFinish,
                direction: bar.direction, baseX: bar.x, rings: bar.rings.map { Ring(x: $0) },
                canSweep: bar.rings.count >= 3
            )
        }
        balls = clip.players.map { player in
            Ball(
                x: player.x, y: player.isInAir ? -Self.ballRadius : clip.bars[player.bar].y - Self.ballRadius,
                bar: player.isInAir ? nil : player.bar, name: player.name, color: player.color
            )
        }
        for player in clip.players { bars[player.bar].isCleared = true }
    }

    /// The clip at one moment.
    static func at(_ time: Double, of clip: LessonClip) -> LessonRun {
        var run = LessonRun(clip)
        run.advance(time)
        return run
    }

    var isOver: Bool { seconds >= clip.seconds }

    /// A boss's saw: one slow rise in each loop.
    var sawRise: CGFloat {
        guard clip.shows.contains(.waves) else { return 0 }
        let share = (seconds - 0.6) / 1.9
        return share > 0 && share < 1 ? 46 * CGFloat(sin(share * .pi)) : 0
    }

    var sawTop: CGFloat { clip.height - Self.sawHeight - sawRise }

    mutating func advance(_ time: Double) {
        var left = min(time, clip.seconds)
        while left > 0 {
            tick(CGFloat(min(Self.step, left)))
            left -= Self.step
        }
    }

    private mutating func tick(_ dt: CGFloat) {
        seconds += Double(dt)
        while cuesDone < clip.cues.count, clip.cues[cuesDone].at <= seconds {
            act(clip.cues[cuesDone])
            cuesDone += 1
        }
        age(dt)
        if clip.shows.contains(.waves), seconds - Double(dt) < 0.6, seconds >= 0.6 {
            pop("Saw rising!", .danger, size: 16, at: CGPoint(x: clip.width / 2, y: clip.height * 0.62))
        }
        moveBars(dt)
        for i in balls.indices where !balls[i].isOut { move(i, dt) }
        if balls.first?.isOut == false { pickUp() }
    }

    private mutating func age(_ dt: CGFloat) {
        tapAge += dt
        wave = wave.map { ($0.at, $0.age + dt) }
        magnetLeft = max(0, magnetLeft - dt)
        slowLeft = max(0, slowLeft - dt)
        for i in popups.indices { popups[i].age += dt }
        popups.removeAll { $0.age > Popup.life }
        for i in broken.indices { broken[i].age += dt }
        broken.removeAll { $0.age > Broken.life }
        for i in pulled.indices { pulled[i].age += dt }
        pulled.removeAll { $0.age > Pulled.life }
        for i in balls.indices { balls[i].squash = max(0, balls[i].squash - dt * 5) }
    }

    private mutating func act(_ cue: LessonClip.Cue) {
        switch cue.act {
        case .go(let x):
            balls[cue.player].target = x
        case .tapBurst:
            tapAge = 0
            burst()
        case .tapDouble:
            tapAge = 0
            isDouble.toggle()
        case .revive(let bar, let x):
            balls[cue.player] = Ball(
                x: x, y: bars[bar].y - Self.ballRadius, bar: bar, squash: 1,
                name: balls[cue.player].name, color: balls[cue.player].color
            )
            pop("Resume!", .good, size: 18, at: CGPoint(x: x, y: bars[bar].y - 44))
        }
    }

    // MARK: Bars

    private mutating func moveBars(_ dt: CGFloat) {
        // Out: the run has stopped.
        let speed = balls.first?.isOut == true || isFinished ? 0 : clip.rise * (slowLeft > 0 ? 0.25 : 1) * (isDouble ? 2 : 1)
        for i in bars.indices {
            bars[i].y -= speed * dt
            switch bars[i].hurdle {
            case .moving?:
                let x = bars[i].baseX + (clip.width < 200 ? 24 : 64) * CGFloat(sin(seconds * 1.6))
                for b in balls.indices where balls[b].bar == i { balls[b].x += x - bars[i].x }
                bars[i].x = x
            case .blinking?:
                bars[i].isSolid = false
                if bars[i].touchedAt == nil, balls.contains(where: {
                    $0.bar == nil && $0.x > bars[i].left && $0.x < bars[i].right && $0.y + Self.ballRadius >= bars[i].y && $0.y < bars[i].y + 10
                }) {
                    bars[i].touchedAt = Double(seconds)
                }
            case .crumbling?:
                guard let left = bars[i].crumbleLeft else { break }
                bars[i].crumbleLeft = left - dt
                if left - dt <= 0, !bars[i].isGone {
                    shatter(i)
                    drop(from: i)
                }
            default:
                break
            }
        }
    }

    private mutating func drop(from bar: Int) {
        for b in balls.indices where balls[b].bar == bar {
            balls[b].bar = nil
            balls[b].fall = 40
        }
    }

    private mutating func shatter(_ i: Int) {
        guard !bars[i].isGone else { return }
        bars[i].isGone = true
        broken.append(Broken(x: bars[i].x, y: bars[i].y, width: bars[i].width, hurdle: bars[i].hurdle))
    }

    /// Every bar on screen breaks, and one comes in at the bottom under the ball.
    private mutating func burst() {
        let shown = bars.indices.filter { !bars[$0].isGone && bars[$0].y > 0 && bars[$0].y < clip.height }
        shown.forEach { shatter($0) }
        wave = (CGPoint(x: balls[0].x, y: balls[0].y), 0)
        charge = 0
        pop("BURST! +\(shown.count * 200 * (isDouble ? 2 : 1))", .gold, size: 20, at: CGPoint(x: clip.width / 2, y: 66))
        bars.append(Bar(
            x: min(max(balls[0].x, clip.width * 0.3), clip.width * 0.7), y: clip.height - 34, width: clip.width * 0.47, hurdle: nil, isFinish: false,
            direction: 1, baseX: 0, rings: [], canSweep: false, isCleared: true
        ))
        balls[0].bar = nil
        balls[0].fall = 40
        balls[0].skipped = 0
        balls[0].pending = 0
    }

    // MARK: Balls

    private mutating func move(_ i: Int, _ dt: CGFloat) {
        var ball = balls[i]
        let riding = ball.bar.map { bars[$0] }
        let top = Self.rollSpeed * (riding?.hurdle == .sticky ? 0.5 : 1)
        if riding?.hurdle == .icy {
            // Slow to start, and it slides on once the thumb is off.
            if ball.target == nil {
                ball.speed *= max(0, 1 - 0.6 * dt)
            } else {
                let push = 240 * dt
                ball.speed += min(max(ball.held * top - ball.speed, -push), push)
            }
        } else {
            ball.speed = ball.held * top
        }
        let before = ball.x
        ball.x += ball.speed * dt
        if let target = ball.target, (target - before) * (target - ball.x) <= 0 {
            if riding?.hurdle != .icy { ball.x = target }
            ball.target = nil
        }
        if let riding, riding.hurdle == .conveyor { ball.x += riding.direction * 85 * dt }
        ball.x = min(max(ball.x, Self.ballRadius + 4), clip.width - Self.ballRadius - 4)
        balls[i] = ball

        if let bar = ball.bar {
            balls[i].y = bars[bar].y - Self.ballRadius
            if ball.x < bars[bar].left - 1 || ball.x > bars[bar].right + 1 {
                balls[i].bar = nil
                balls[i].fall = 40
            }
        } else {
            fall(i, dt)
        }
        checkEnds(i)
    }

    private mutating func fall(_ i: Int, _ dt: CGFloat) {
        let before = balls[i].y + Self.ballRadius
        balls[i].fall = min(Self.maxFall, balls[i].fall + Self.gravity * dt)
        balls[i].y += balls[i].fall * dt
        let bottom = balls[i].y + Self.ballRadius
        guard balls[i].fall >= 0 else { return }
        for b in bars.indices where !bars[b].isGone && bars[b].isSolid {
            // Bars rise while the ball falls.
            guard before <= bars[b].y + 4, bottom >= bars[b].y else { continue }
            if balls[i].x > bars[b].left - 2, balls[i].x < bars[b].right + 2 {
                land(i, on: b)
                return
            }
            if i == 0, !bars[b].isCleared {
                clear(b)
                balls[i].pending += [200, 300, 400, 500][min(balls[i].skipped, 3)] * (isDouble ? 2 : 1)
                balls[i].skipped += 1
            }
        }
    }

    private mutating func land(_ i: Int, on b: Int) {
        balls[i].y = bars[b].y - Self.ballRadius
        balls[i].squash = 1
        if bars[b].hurdle == .bouncy {
            balls[i].fall = -300
            return
        }
        balls[i].bar = b
        balls[i].fall = 0
        if bars[b].hurdle == .crumbling { bars[b].crumbleLeft = CGFloat(Handling.standard.crumbleTime(at: 0)) }
        guard i == 0 else { return }
        let place = CGPoint(x: balls[i].x, y: bars[b].y - 42)
        if bars[b].isFinish {
            isFinished = true
            pop("Finish!", .gold, size: 20, at: place)
        } else if balls[i].skipped > 1 {
            pop("\(balls[i].skipped)x Combo\n+\(balls[i].pending)", .good, size: 18, at: place)
        } else if !bars[b].isCleared {
            let isLow = clip.shows.contains(.greenZone) && balls[i].y > clip.height / 2
            let points = 100 * (isLow ? 2 : 1) * (isDouble ? 2 : 1)
            pop("+\(points)", points > 100 ? .good : .plain, size: points > 100 ? 20 : 16, at: place)
        }
        if !bars[b].isCleared { clear(b) }
        balls[i].skipped = 0
        balls[i].pending = 0
    }

    private mutating func clear(_ b: Int) {
        bars[b].isCleared = true
        if !bars[b].isFinish { barsCleared += 1 }
    }

    /// The red line and the saw.
    private mutating func checkEnds(_ i: Int) {
        if clip.shows.contains(.topLine), balls[i].y - Self.ballRadius <= 8 {
            balls[i].isOut = true
            pop("Too high!", .danger, size: 20, at: CGPoint(x: clip.width / 2, y: clip.height / 2))
        } else if clip.shows.contains(.saw), balls[i].y + Self.ballRadius >= sawTop + 4 {
            balls[i].isOut = true
            let keeps = clip.shows.contains(.bank)
            pop(keeps ? "Rings are kept!" : "Too low!", keeps ? .gold : .danger,
                size: 20, at: CGPoint(x: clip.width / 2, y: clip.height * (keeps ? 0.34 : 0.5)))
        }
    }

    // MARK: Rings and pickups

    private mutating func pickUp() {
        let ball = balls[0]
        for b in bars.indices where !bars[b].isGone {
            for r in bars[b].rings.indices where !bars[b].rings[r].isTaken {
                let at = CGPoint(x: bars[b].x + bars[b].rings[r].x, y: bars[b].y - Self.ringLift)
                if abs(at.x - ball.x) < 14, abs(at.y - ball.y) < 24 {
                    take(b, r)
                    pop("+\(25 * (isDouble ? 2 : 1))", .gold, size: 13, at: CGPoint(x: at.x, y: at.y - 18))
                    if bars[b].canSweep, bars[b].rings.allSatisfy(\.isTaken) {
                        popups.removeAll { $0.text == "+25" }
                        pop("Sweep +100", .good, size: 20, at: CGPoint(x: bars[b].x, y: bars[b].y - 68))
                    }
                } else if magnetLeft > 0, bars[b].y < ball.y {
                    // They set off one after another.
                    pulled.append(Pulled(x: at.x, y: at.y, age: -0.07 * CGFloat(r)))
                    take(b, r)
                }
            }
        }
        if let gift = clip.gift, !giftIsTaken, abs(bars[gift.bar].x + gift.x - ball.x) < 14, ball.bar == gift.bar {
            giftIsTaken = true
            switch gift.kind {
            case .magnet: magnetLeft = 10
            case .slowdown: slowLeft = 10
            }
        }
    }

    private mutating func take(_ bar: Int, _ ring: Int) {
        bars[bar].rings[ring].isTaken = true
        ringsTaken += 1
        charge = min(Self.burstCost, charge + 1)
    }

    private mutating func pop(_ text: String, _ tone: Tone, size: CGFloat, at place: CGPoint) {
        guard !clip.shows.contains(.quiet) else { return }
        // Inside the picture.
        popups.append(Popup(text: text, tone: tone, size: size, x: min(max(place.x, 58), clip.width - 58), y: max(place.y, 30)))
    }
}

// MARK: - The clips

extension LessonClip {
    // Basics

    static let roll = LessonClip(
        height: 150, bars: [Bar(x: 160, y: 78, width: 220)], players: [Player(bar: 0, x: 90)],
        cues: [Cue(0.4, .go(235)), Cue(2.2, .go(90))], seconds: 4, still: 1, shows: .thumbs
    )

    static let drop = LessonClip(
        height: 160, bars: [Bar(x: 95, y: 50, width: 130), Bar(x: 215, y: 124, width: 150)], players: [Player(bar: 0, x: 65)],
        cues: [Cue(0.5, .go(235))], seconds: 3.4, still: 2.1
    )

    static let tooHigh = LessonClip(
        height: 170, bars: [Bar(x: 160, y: 88, width: 150), Bar(x: 90, y: 150, width: 110), Bar(x: 235, y: 205, width: 110)],
        players: [Player(bar: 0, x: 160)], rise: 30, seconds: 3.2, still: 1.9, shows: [.topLine, .saw]
    )

    static let tooLow = LessonClip(
        height: 170, bars: [Bar(x: 105, y: 62, width: 140), Bar(x: 70, y: 124, width: 90)], players: [Player(bar: 0, x: 90)],
        cues: [Cue(0.5, .go(235))], seconds: 3, still: 1.6, shows: [.topLine, .saw]
    )

    // Score

    static let lowPaysDouble = LessonClip(
        height: 190, bars: [Bar(x: 72, y: 40, width: 100), Bar(x: 170, y: 88, width: 110), Bar(x: 240, y: 158, width: 130)],
        players: [Player(bar: 0, x: 50)], cues: [Cue(0.4, .go(180)), Cue(2.2, .go(255))], seconds: 4.4, still: 3.4, shows: .greenZone
    )

    static let combo = LessonClip(
        height: 200,
        bars: [
            Bar(x: 80, y: 38, width: 110), Bar(x: 68, y: 82, width: 90), Bar(x: 68, y: 124, width: 90), Bar(x: 212, y: 172, width: 150)
        ],
        players: [Player(bar: 0, x: 60)], cues: [Cue(0.5, .go(200))], seconds: 3.6, still: 2.2
    )

    static let sweep = LessonClip(
        height: 150, bars: [Bar(x: 160, y: 112, width: 260, rings: [-30, 5, 40, 75])], players: [Player(bar: 0, x: 60)],
        cues: [Cue(0.5, .go(270))], seconds: 3.8, still: 2.35
    )

    // Power-ups

    static let burst = LessonClip(
        height: 200,
        bars: [
            Bar(x: 200, y: 52, width: 110), Bar(x: 180, y: 112, width: 200, rings: [-40, -10, 20, 50]), Bar(x: 235, y: 168, width: 120)
        ],
        players: [Player(bar: 1, x: 100)], cues: [Cue(0.5, .go(250)), Cue(2.7, .tapBurst)], rise: 6, seconds: 4.8, still: 2.4,
        shows: .burst
    )

    static let double = LessonClip(
        height: 200, bars: [Bar(x: 165, y: 116, width: 150), Bar(x: 245, y: 188, width: 120), Bar(x: 150, y: 262, width: 140)],
        players: [Player(bar: 0, x: 170)], cues: [Cue(1, .tapDouble), Cue(1.5, .go(262))], rise: 14, seconds: 4.2, still: 2.8,
        shows: .double
    )

    static let magnet = LessonClip(
        height: 190,
        bars: [
            Bar(x: 160, y: 156, width: 230), Bar(x: 90, y: 62, width: 110, rings: [-26, 0, 26]), Bar(x: 235, y: 100, width: 110, rings: [-26, 0, 26])
        ],
        players: [Player(bar: 0, x: 80)], cues: [Cue(0.5, .go(190))], rise: 3, seconds: 4, still: 1.7,
        gift: Gift(kind: .magnet, bar: 0, x: 20)
    )

    static let slowdown = LessonClip(
        height: 190,
        bars: [Bar(x: 160, y: 164, width: 210), Bar(x: 75, y: 218, width: 110), Bar(x: 240, y: 262, width: 120), Bar(x: 110, y: 310, width: 120)],
        players: [Player(bar: 0, x: 90)], cues: [Cue(0.6, .go(210))], rise: 36, seconds: 5, still: 2.6,
        gift: Gift(kind: .slowdown, bar: 0, x: 35)
    )

    // Levels

    static let goldBar = LessonClip(
        height: 180,
        bars: [Bar(x: 80, y: 58, width: 110), Bar(x: 205, y: 100, width: 120), Bar(x: 160, y: 152, width: 304, isFinish: true)],
        players: [Player(bar: 0, x: 60)], cues: [Cue(0.5, .go(215)), Cue(2.3, .go(120))], seconds: 5, still: 4,
        goal: (from: 44, of: 45), shows: .quiet
    )

    static let boss = LessonClip(
        height: 180,
        bars: [Bar(x: 115, y: 84, width: 140), Bar(x: 230, y: 160, width: 140), Bar(x: 100, y: 230, width: 140)],
        players: [Player(bar: 0, x: 95)], cues: [Cue(2.5, .go(235))], rise: 10, seconds: 4.8, still: 1.5,
        shows: [.saw, .waves, .topLine]
    )

    // Friends

    static let together = LessonClip(
        height: 180, bars: [Bar(x: 95, y: 62, width: 150), Bar(x: 230, y: 110, width: 140), Bar(x: 105, y: 158, width: 160)],
        players: [Player(bar: 0, x: 48, name: "You"), Player(bar: 1, x: 200, name: "Pixel", color: 1), Player(bar: 0, x: 118, name: "Mango", color: 2)],
        cues: [
            Cue(0.4, .go(280), player: 2), Cue(1.2, .go(70), player: 1), Cue(2.4, .go(184)), Cue(4.2, .go(140), player: 2)
        ],
        seconds: 6, still: 3, shows: .quiet
    )

    // Rings

    static let keepRings = LessonClip(
        height: 180, bars: [Bar(x: 125, y: 92, width: 210, rings: [-30, 5, 40, 75])], players: [Player(bar: 0, x: 50)],
        cues: [Cue(0.5, .go(275))], seconds: 4.4, still: 2.1, shows: [.saw, .bank]
    )

    static let resume = LessonClip(
        height: 180, bars: [Bar(x: 90, y: 70, width: 120), Bar(x: 200, y: 110, width: 150)], players: [Player(bar: 0, x: 60)],
        cues: [Cue(0.4, .go(210)), Cue(2.2, .go(300)), Cue(5, .revive(bar: 1, x: 200))], seconds: 7, still: 5.6, shows: .saw
    )

    // On the chapters' cards

    static let basicsCard = LessonClip(
        width: 170, height: 100, bars: [Bar(x: 46, y: 44, width: 72), Bar(x: 122, y: 82, width: 76)], players: [Player(bar: 0, x: 28)],
        cues: [Cue(0.5, .go(134))], seconds: 2.8, still: 0.2, shows: .quiet
    )

    static let scoreCard = LessonClip(
        width: 170, height: 100, bars: [Bar(x: 85, y: 80, width: 144, rings: [-14, 10, 34])], players: [Player(bar: 0, x: 30)],
        cues: [Cue(0.4, .go(138))], seconds: 2.8, still: 0.2
    )

    static let powerCard = LessonClip(
        width: 170, height: 100, bars: [Bar(x: 58, y: 34, width: 76), Bar(x: 112, y: 62, width: 80), Bar(x: 60, y: 90, width: 70)],
        players: [Player(bar: 0, x: 64)], cues: [Cue(1.1, .tapBurst)], seconds: 3, still: 0.2, shows: .quiet
    )

    static let levelsCard = LessonClip(
        width: 170, height: 100, bars: [Bar(x: 44, y: 42, width: 68), Bar(x: 85, y: 82, width: 156, isFinish: true)],
        players: [Player(bar: 0, x: 28)], cues: [Cue(0.6, .go(104))], seconds: 3.2, still: 2.6, shows: .quiet
    )

    static let friendsCard = LessonClip(
        width: 170, height: 100, bars: [Bar(x: 50, y: 42, width: 80), Bar(x: 118, y: 82, width: 90)],
        players: [Player(bar: 0, x: 26), Player(bar: 0, x: 62, color: 1)],
        cues: [Cue(0.4, .go(140), player: 1), Cue(1.2, .go(104))], seconds: 3.2, still: 0.2, shows: .quiet
    )

    static let learnCard = LessonClip(
        width: 170, height: 100, bars: [Bar(x: 85, y: 52, width: 120)], players: [Player(bar: 0, x: 50)],
        cues: [Cue(0.4, .go(125)), Cue(1.9, .go(50))], seconds: 3.2, still: 0.9, shows: .thumbs
    )

    static let barsCard = LessonClip(
        width: 170, height: 100, bars: [Bar(x: 85, y: 36, width: 60, hurdle: .moving), Bar(x: 85, y: 80, width: 150, hurdle: .conveyor)],
        players: [Player(bar: 0, x: 85)], seconds: 2 * .pi / 1.6, still: 0.5, shows: .quiet
    )

    /// On its card in the collection: the same move, on a small bar.
    static func smallBar(_ hurdle: Hurdle?) -> LessonClip {
        var clip = LessonClip(width: 110, height: 72, bars: [Bar(x: 55, y: 54, width: 78, hurdle: hurdle)], players: [Player(bar: 0, x: 40)], seconds: 3, still: 0.2, shows: .quiet)
        switch hurdle {
        case .side?:
            clip.bars = [Bar(x: 32, y: 30, width: 64, hurdle: .side), Bar(x: 78, y: 60, width: 64, hurdle: .side)]
            clip.players = [Player(bar: 0, x: 26)]
            clip.cues = [Cue(0.5, .go(86))]
        case .icy?:
            clip.bars[0].width = 98
            clip.players = [Player(bar: 0, x: 18)]
            clip.cues = [Cue(0.3, .go(30))]
            clip.seconds = 2.2
        case .bouncy?:
            clip.bars[0].y = 58
            clip.players = [Player(bar: 0, x: 55, isInAir: true)]
            clip.seconds = 4
        case .moving?:
            clip.bars[0].width = 50
            clip.players = [Player(bar: 0, x: 55)]
            clip.seconds = 2 * .pi / 1.6
        case .crumbling?:
            clip.bars = [Bar(x: 55, y: 34, width: 70, hurdle: .crumbling), Bar(x: 55, y: 60, width: 70)]
            clip.players = [Player(bar: 0, x: 55, isInAir: true)]
            clip.seconds = 2.6
        case .blinking?:
            clip.players = []
            clip.seconds = 2.4
        case .conveyor?:
            clip.players = [Player(bar: 0, x: 22)]
            clip.seconds = 0.75
        case nil, .sticky?:
            clip.cues = [Cue(0.3, .go(74)), Cue(1.7, .go(36))]
            clip.players = [Player(bar: 0, x: 36)]
            clip.seconds = 3
        }
        return clip
    }

    /// What each kind of bar does; nil is a plain one.
    static func bar(_ hurdle: Hurdle?) -> LessonClip {
        switch hurdle {
        case nil:
            return LessonClip(
                height: 140, bars: [Bar(x: 90, y: 46, width: 130), Bar(x: 220, y: 108, width: 150)], players: [Player(bar: 0, x: 60)],
                cues: [Cue(0.5, .go(240))], seconds: 3.4, still: 0.2
            )
        case .side?:
            return LessonClip(
                height: 150, bars: [Bar(x: 95, y: 46, width: 190, hurdle: .side), Bar(x: 225, y: 114, width: 190, hurdle: .side)],
                players: [Player(bar: 0, x: 70)], cues: [Cue(0.5, .go(260)), Cue(2.9, .go(180))], seconds: 4.2, still: 0.2
            )
        case .icy?:
            return LessonClip(
                height: 130, bars: [Bar(x: 160, y: 92, width: 290, hurdle: .icy)], players: [Player(bar: 0, x: 50)],
                cues: [Cue(0.4, .go(110))], seconds: 3.6, still: 1.8, shows: .thumbs
            )
        case .bouncy?:
            return LessonClip(
                height: 150, bars: [Bar(x: 80, y: 46, width: 110), Bar(x: 215, y: 118, width: 160, hurdle: .bouncy)],
                players: [Player(bar: 0, x: 60)], cues: [Cue(0.4, .go(215))], seconds: 4.2, still: 2, shows: .quiet
            )
        case .moving?:
            return LessonClip(
                height: 130, bars: [Bar(x: 160, y: 88, width: 120, hurdle: .moving)], players: [Player(bar: 0, x: 160)],
                seconds: 2 * .pi / 1.6, still: 0.5
            )
        case .crumbling?:
            return LessonClip(
                height: 170, bars: [Bar(x: 85, y: 44, width: 120), Bar(x: 205, y: 92, width: 120, hurdle: .crumbling), Bar(x: 215, y: 146, width: 170)],
                players: [Player(bar: 0, x: 60)], cues: [Cue(0.4, .go(200))], seconds: 3.8, still: 1.6, shows: .quiet
            )
        case .sticky?:
            // The same thumb on a plain bar, to compare.
            return LessonClip(
                height: 150, bars: [Bar(x: 160, y: 50, width: 270), Bar(x: 160, y: 116, width: 270, hurdle: .sticky)],
                players: [Player(bar: 0, x: 45), Player(bar: 1, x: 45)], cues: [Cue(0.5, .go(275)), Cue(0.5, .go(275), player: 1)],
                seconds: 5, still: 1.8
            )
        case .blinking?:
            return LessonClip(
                height: 170, bars: [Bar(x: 85, y: 44, width: 120), Bar(x: 205, y: 92, width: 120, hurdle: .blinking), Bar(x: 215, y: 146, width: 170)],
                players: [Player(bar: 0, x: 60)], cues: [Cue(0.4, .go(200))], seconds: 3.4, still: 1.45, shows: .quiet
            )
        case .conveyor?:
            return LessonClip(
                height: 130, bars: [Bar(x: 160, y: 88, width: 280, hurdle: .conveyor)], players: [Player(bar: 0, x: 45)],
                seconds: 2.7, still: 1
            )
        }
    }
}
