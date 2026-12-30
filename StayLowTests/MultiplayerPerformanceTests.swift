import Combine
import SpriteKit
import SwiftUI
import XCTest
@testable import Stay_Low

/// How a match between two phones holds up, measured. Real game scenes and match engines, bots
/// steering, and connections like the ones players have. IDs as in Docs/multiplayer-test-cases.md.
@MainActor
final class MultiplayerPerformanceTests: XCTestCase {
    private var lab: MatchLab!

    override func setUp() async throws { lab = MatchLab() }
    override func tearDown() async throws { lab = nil }

    /// Seconds a message takes, most of the time and now and then.
    enum Network: String, CaseIterable {
        case good, mobile, bad

        func delay(_ random: inout SeededRandom) -> TimeInterval {
            switch self {
            case .good: return .random(in: 0.03...0.05, using: &random)
            case .mobile: return .random(in: 0...1, using: &random) < 0.05 ? 0.25 : .random(in: 0.05...0.14, using: &random)
            case .bad: return .random(in: 0...1, using: &random) < 0.05 ? 0.7 : .random(in: 0.08...0.25, using: &random)
            }
        }
    }

    struct Game {
        let phone: MatchLab.Phone
        let scene: GameScene
        let session: GameSession

        @MainActor init(_ phone: MatchLab.Phone, size: CGSize = CGSize(width: 402, height: 874)) {
            self.phone = phone
            session = GameSession()
            scene = GameScene(size: size)
            scene.session = session
            scene.matchEngine = phone.match
            session.scene = scene
            phone.match.session = session
        }

        /// Drops to the next bar once high enough, on the side nearer to it. `patience` is how
        /// high it rides first, so two players don't move alike.
        @MainActor func steer(patience: CGFloat) {
            guard scene.debugState == .play else { return }
            let x = scene.debugBallX, y = scene.debugBallY, r = GameScene.debugBallRadius
            let bars = scene.debugBars.map(\.frame).sorted { $0.minY < $1.minY }
            func go(_ to: CGFloat) { scene.setMove(left: to < x - 4, right: to > x + 4) }
            func away(_ bar: CGRect, from x: CGFloat) -> CGFloat { max(0, bar.minX + 6 - x, x - bar.maxX + 6) }
            guard scene.debugIsOnBar, let bar = bars.first(where: { abs($0.minY - r - y) < 1 }) else {
                // Falling: the first bar it can still get over.
                let below = bars.filter { $0.minY > y + r }
                let reach = below.first { away($0, from: x) < GameScene.debugMoveSpeed * sqrt(2 * ($0.minY - r - y) / 1_600) * 0.9 }
                if let next = reach ?? below.first { go(min(max(x, next.minX + 12), next.maxX - 12)) }
                return
            }
            guard y < scene.debugPlayHeight * patience, let next = bars.first(where: { $0.minY > bar.minY }) else {
                return go(bar.midX)
            }
            let left = bar.minX > r + 8, right = bar.maxX < scene.size.width - r - 8
            let goLeft = left && (!right || away(next, from: bar.minX) < away(next, from: bar.maxX))
            go(goLeft ? bar.minX - 20 : bar.maxX + 20)
        }
    }

    /// Two games in play, over this network.
    private func play(_ network: Network, seed: UInt64 = 5, sizes: [CGSize] = [CGSize(width: 402, height: 874), CGSize(width: 402, height: 874)]) async -> [Game] {
        let team = lab.team("Ana", "Bo")
        let games = zip(team, sizes).map { Game($0, size: $1) }
        lab.start(team)
        var random = SeededRandom(seed: seed)
        lab.delay = { network.delay(&random) }
        return games
    }

    private var time = 0.0
    /// One frame on both phones, 60 a second. Messages and values go through main-actor tasks.
    private func frame(_ games: [Game]) async {
        time += 1.0 / 60
        for (game, patience) in zip(games, [0.55, 0.42]) {
            game.steer(patience: patience)
            game.scene.update(time)
        }
        for _ in 0..<3 { await Task.yield() }
        lab.advance(1.0 / 60, step: 1.0 / 60)
    }

    private func cpu() -> TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1_000_000_000
    }

    private func report(_ text: String) {
        print("PERF \(text)")
        XCTContext.runActivity(named: text) { _ in }
    }

    // MARK: - The other player's ball

    func testTheOtherBallCanBeHidden() async {
        lab = MatchLab()
        let size = CGSize(width: 402, height: 874)
        let games = await play(.good, sizes: [size, size])
        let bo = games[1].phone.match.myID
        defer { games[0].phone.match.showsOthers = true }
        /// How often Bo's ball is drawn over the next second.
        func drawn() async -> Int {
            var count = 0
            for _ in 0..<60 {
                await frame(games)
                if games[0].scene.debugGhost(bo) != nil { count += 1 }
            }
            return count
        }
        games[0].phone.match.showsOthers = true
        for _ in 0..<240 { await frame(games) }
        let shown = await drawn()
        XCTAssertGreaterThan(shown, 40)
        games[0].phone.match.showsOthers = false
        await frame(games)
        let hidden = await drawn()
        XCTAssertEqual(hidden, 0)
        games[0].phone.match.showsOthers = true
        await frame(games)
        let again = await drawn()
        XCTAssertGreaterThan(again, 40)
    }

    /// What a player would see wrong with the other ball, frame by frame.
    struct Look {
        var frames = 0, hidden = 0, inBar = 0, ownInBar = 0, hides = 0, throughBar = 0, tooFast = 0, floating = 0, stalls = 0
        var summary: String {
            func share(_ n: Int) -> String { String(format: "%.1f%%", 100 * Double(n) / Double(max(1, frames))) }
            return "in a bar \(share(inBar)) (their own ball \(share(ownInBar))), through a bar \(throughBar)×, too fast \(tooFast)×, floating \(share(floating)), stalled \(share(stalls)), hidden \(share(hidden)) in \(hides) goes of \(frames) frames"
        }
    }

    private func watch(_ network: Network, course: UInt64, into look: inout Look, seconds: Double = 30, bursts: Bool = false) async {
        time = 0
        lab = MatchLab()
        lab.courseSeed = course
        // The odd courses with another size of phone, where bars sit elsewhere on the screen.
        let other = course % 2 == 0 ? CGSize(width: 402, height: 874) : CGSize(width: 440, height: 956)
        let games = await play(network, sizes: [CGSize(width: 402, height: 874), other])
        let bo = games[1].phone.match.myID
        let scene = games[0].scene
        var last: (ball: CGPoint, scroll: CGFloat)?
        var stillFor = 0
        for tick in 0..<Int(seconds * 60) {
            // One phone, then the other, jumps ahead on the course.
            if bursts, tick % 420 == 300 { games[1].scene.debugBurst() }
            if bursts, tick % 840 == 500 { games[0].scene.debugBurst() }
            await frame(games)
            guard games.allSatisfy({ $0.scene.debugState == .play }) else {
                if games.contains(where: { $0.scene.debugState == .dead }) { break }
                continue
            }
            look.frames += 1
            // A ball rolling off an edge dips into its corner in the game itself.
            let theirs = games[1].scene
            if Self.isIn(theirs.debugBars.map(\.frame), CGPoint(x: theirs.debugBallX, y: theirs.debugBallY)) { look.ownInBar += 1 }
            guard let ball = scene.debugGhost(bo) else {
                look.hidden += 1
                if last != nil { look.hides += 1 }
                last = nil
                stillFor = 0
                continue
            }
            let r = GameScene.debugBallRadius
            let bars = scene.debugBars.map(\.frame)
            let onBar = bars.contains { abs($0.minY - r - ball.y) < 2.5 && ball.x > $0.minX - r && ball.x < $0.maxX + r }
            if Self.isIn(bars, ball) { look.inBar += 1 }
            let scroll = scene.debugCourseScroll
            if let last {
                // Along the course: the bars' own rise doesn't count.
                let before = CGPoint(x: last.ball.x, y: last.ball.y - (scroll - last.scroll))
                let move = CGPoint(x: ball.x - before.x, y: ball.y - before.y)
                if abs(move.x) * 60 > GameScene.debugMoveSpeed * 1.6 || abs(move.y) * 60 > 1_300 { look.tooFast += 1 }
                if bars.contains(where: { bar in
                    guard (before.y < bar.minY) != (ball.y < bar.minY), move.y != 0 else { return false }
                    let x = before.x + move.x * (bar.minY - before.y) / move.y
                    return x > bar.minX + 3 && x < bar.maxX - 3
                }) { look.throughBar += 1 }
                stillFor = hypot(move.x, move.y) < 0.2 ? stillFor + 1 : 0
                if stillFor > 3, !onBar { look.floating += 1 }
            }
            last = (ball, scroll)
        }
    }

    private static func isIn(_ bars: [CGRect], _ ball: CGPoint) -> Bool {
        bars.contains { bar in
            let near = CGPoint(x: min(max(ball.x, bar.minX), bar.maxX), y: min(max(ball.y, bar.minY), bar.maxY))
            return hypot(ball.x - near.x, ball.y - near.y) < GameScene.debugBallRadius - 2.5
        }
    }

    func testS1_TheOtherBallKeepsToTheBarsOnEveryConnection() async {
        for network in Network.allCases {
            var look = Look()
            for course in 1...4 { await watch(network, course: UInt64(course), into: &look) }
            XCTAssertGreaterThan(look.frames, 2_400, "the bots should last a while")
            report("ball, \(network.rawValue): \(look.summary)")
            XCTAssertLessThanOrEqual(Double(look.inBar), Double(look.ownInBar) * 1.15, "\(network)")
            XCTAssertEqual(look.throughBar, 0, "\(network)")
            XCTAssertEqual(look.tooFast, 0, "\(network)")
            XCTAssertEqual(look.floating, 0, "\(network)")
            XCTAssertLessThan(Double(look.hidden) / Double(look.frames), network == .bad ? 0.10 : 0.03, "\(network)")
            // Also between phones of different sizes, which the odd courses have.
            if network == .good { XCTAssertEqual(look.hides, 0, "out of sight on a good connection") }
        }
    }

    func testS5_AfterBurstsTheOtherBallStillSitsOnBars() async {
        var look = Look()
        for course in 1...4 { await watch(.mobile, course: UInt64(course), into: &look, bursts: true) }
        report("ball, mobile, with Bursts: \(look.summary)")
        XCTAssertGreaterThan(look.frames, 1_000, "enough to judge by")
        XCTAssertEqual(look.throughBar, 0)
        XCTAssertEqual(look.tooFast, 0)
        XCTAssertEqual(look.floating, 0)
        XCTAssertLessThanOrEqual(Double(look.inBar) / Double(look.frames), 0.06)
        XCTAssertLessThan(Double(look.hidden) / Double(look.frames), 0.5)
    }

    /// A ball rolling right along one long bar at top speed, with this long a gap in the news.
    private func roll(gap: TimeInterval) -> (hidden: Int, fastest: CGFloat, end: CGFloat, truth: CGFloat) {
        var track = GhostTrack()
        var news: [(at: TimeInterval, sample: GhostTrack.Sample)] = []
        for i in 0..<60 {
            let sent = Double(i) / 15
            // Stops at 520 points across.
            let sample = GhostTrack.Sample(time: sent, x: 20 + min(500, 260 * CGFloat(sent)), y: 100, bar: 0...800)
            let isLate = sent > 0.8 && sent < 0.8 + gap
            news.append((isLate ? 0.8 + gap + 0.05 : sent + 0.05, sample))
        }
        var hidden = 0, fastest: CGFloat = 0, last: CGPoint?, seen = false
        for frame in 0..<270 {
            let now = Double(frame) / 60
            while let next = news.first, next.at <= now { track.add(next.sample, at: next.at); news.removeFirst() }
            let place = track.place(at: now)
            if let place {
                XCTAssertEqual(place.y, 100, "on its bar")
                if let last { fastest = max(fastest, (place.x - last.x) * 60) }
                seen = true
            } else if seen { hidden += 1 }
            last = place
        }
        return (hidden, fastest, last?.x ?? 0, 520)
    }

    /// Two places in the air, then nothing: it falls on for a moment, then goes out of sight.
    func testS7_WithoutNewsABallInTheAirFallsOnForAMoment() {
        var track = GhostTrack()
        // From the edge of a bar at 100 points down, falling freely.
        func y(_ t: TimeInterval) -> CGFloat { 100 + 800 * CGFloat(t * t) }
        for i in 0...3 { track.add(.init(time: Double(i) / 15, x: 200, y: y(Double(i) / 15), bar: nil), at: Double(i) / 15) }
        var lastSeen = 0.0
        for frame in 0..<60 {
            let now = Double(frame) / 60
            guard let place = track.place(at: now) else { continue }
            lastSeen = now
            XCTAssertEqual(place.x, 200, accuracy: 0.01)
            XCTAssertLessThan(place.y, 100 + 780 * 0.4)
        }
        // The last news is of 0.2, played a tenth of a second behind.
        XCTAssertEqual(lastSeen, 0.2 + 0.1 + GhostTrack.fallTime, accuracy: 0.04)
    }

    /// Their bar ends sooner than ours: it goes over our edge, not down through the bar.
    func testS8_OverTheEdgeWhenTheirBarIsNarrower() {
        var track = GhostTrack()
        let places: [(CGFloat, CGFloat, ClosedRange<CGFloat>?)] = [(270, 100, 100...300), (285, 100, 100...300), (292, 112, nil), (300, 140, nil)]
        for (i, place) in places.enumerated() { track.add(.init(time: Double(i) / 15, x: place.0, y: place.1, bar: place.2), at: Double(i) / 15) }
        var fell = false
        for frame in 7..<18 {
            guard let place = track.place(at: Double(frame) / 60) else { return XCTFail("out of sight at \(frame)") }
            if place.y > 100.5, !fell { fell = true; XCTAssertGreaterThan(place.x, 290) }
        }
        XCTAssertTrue(fell)
    }

    /// Thrown up by a bouncy bar (470) or the Shield (700): in sight all the way up and down.
    func testS9_ABallThrownUpStaysInSight() {
        for speed: CGFloat in [470, 700] {
            // The throw on a message (as sitting on the bar), and between two.
            for late in [0, 0.03] {
                var track = GhostTrack()
                let thrown = 4.0 / 15 + late, back = thrown + 2 * Double(speed) / 1_600
                var news: [GhostTrack.Sample] = (0..<30).map { i in
                    let time = Double(i) / 15, t = CGFloat(time - thrown)
                    if time >= back { return .init(time: time, x: 200, y: 300, bar: 100...300) }
                    if t < -0.001 { return .init(time: time, x: 200, y: 300 + 300 * t, bar: nil) }
                    let y = 300 - speed * t + 800 * t * t
                    return .init(time: time, x: 200, y: y, bar: 300 - y < 1 ? 100...300 : nil)
                }
                var top: CGFloat = 300, end: CGFloat = 0
                for frame in 0..<120 {
                    let now = Double(frame) / 60
                    while let next = news.first, next.time <= now { track.add(next, at: now); news.removeFirst() }
                    guard let place = track.place(at: now) else {
                        if now > 0.2 { XCTFail("out of sight at \(now), thrown at \(speed)") }
                        continue
                    }
                    // Played a tenth of a second behind; it came from higher up.
                    if now > thrown + 0.1 { top = min(top, place.y) }
                    end = place.y
                }
                XCTAssertEqual(top, 300 - speed * speed / 3_200, accuracy: 4)
                XCTAssertEqual(end, 300)
            }
        }
    }

    /// Higher up all at once, with no throw between: not flown to.
    func testS10_AJumpUpTooFastStillHides() {
        var track = GhostTrack()
        var hidden = false
        for i in 0..<60 {
            let now = Double(i) / 60
            if i % 4 == 0 { track.add(.init(time: now, x: 200, y: now < 0.5 ? 300 : 100, bar: nil), at: now) }
            if track.place(at: now) == nil, now > 0.4 { hidden = true }
        }
        XCTAssertTrue(hidden)
    }

    // MARK: A made-up way when theirs isn't known in time

    /// Bars at these rows, 78 points apart from 100 down; a ball sits at `rest(row)`.
    private func course(_ ends: [ClosedRange<CGFloat>]) -> [GhostTrack.Bar] {
        ends.enumerated().map {
            .init(left: $1.lowerBound, right: $1.upperBound, top: 100 + 78 * CGFloat($0), height: 12, ballRadius: GameScene.debugBallRadius)
        }
    }

    /// The ball sits at `from` on the first bar for half a second, then nothing is heard for 0.3 s,
    /// then it's at `to` on bar `row`. Frame by frame after the news: where it's drawn.
    private func lateNews(_ bars: [GhostTrack.Bar], from: CGFloat, to: CGFloat, row: Int) -> [CGPoint?] {
        var track = GhostTrack()
        var news: [(at: TimeInterval, sample: GhostTrack.Sample)] = []
        for i in 0..<45 {
            let sent = Double(i) / 15
            let bar = bars[sent < 0.5 ? 0 : row]
            let sample = GhostTrack.Sample(time: sent, x: sent < 0.5 ? from : to, y: bar.rest, bar: bar.left...bar.right)
            news.append((sent < 0.5 ? sent : max(sent, 0.8), sample))
        }
        return (0..<150).compactMap { frame in
            let now = Double(frame) / 60
            while let next = news.first, next.at <= now { track.add(next.sample, at: next.at); news.removeFirst() }
            let place = track.place(at: now, bars: bars, across: 10...390)
            return now < 0.5 ? nil : .some(place)
        }
    }

    private func checkMoves(_ places: [CGPoint?], bars: [GhostTrack.Bar], line: UInt = #line) {
        for case let (a?, b?) in zip(places, places.dropFirst()) {
            XCTAssertLessThanOrEqual(abs(b.x - a.x) * 60, GhostTrack.mostAcross + 1, line: line)
            XCTAssertLessThanOrEqual((b.y - a.y) * 60, GhostTrack.mostFall + 121, line: line)
            XCTAssertGreaterThanOrEqual(b.y, a.y - 2, line: line)
            for bar in bars where a.y <= bar.rest && b.y > bar.rest + 0.5 {
                XCTAssertFalse(bar.holds(a.x) && bar.holds(b.x), "through a bar", line: line)
            }
        }
    }

    func testS11_LateNewsOfTheNextBarIsRolledAndFallenTo() {
        let bars = course([100...250, 150...330])
        let places = lateNews(bars, from: 200, to: 280, row: 1)
        XCTAssertFalse(places.contains { $0 == nil }, "in sight all the way")
        XCTAssertTrue(places.contains { ($0?.x ?? 0) > 250 && ($0?.y ?? 0) < bars[1].rest - 1 }, "over the right end")
        checkMoves(places, bars: bars)
        XCTAssertEqual(places.last??.x ?? 0, 280, accuracy: 1)
        XCTAssertEqual(places.last??.y ?? 0, bars[1].rest, accuracy: 0.5)
    }

    func testS12_FourBarsDownIsDrawnOnlyWithAClearDrop() {
        let clear = course([100...250, 20...200, 20...200, 20...200, 220...380])
        let drop = lateNews(clear, from: 230, to: 270, row: 4)
        XCTAssertFalse(drop.contains { $0 == nil }, "a clear drop is short enough")
        checkMoves(drop, bars: clear)
        XCTAssertEqual(drop.last??.y ?? 0, clear[4].rest, accuracy: 0.5)
        // Every bar in the way: far more than 0.8 s, so it goes out of sight at once.
        let stairs = course([100...250, 150...330, 80...240, 150...330, 80...240])
        let long = lateNews(stairs, from: 200, to: 150, row: 4)
        XCTAssertTrue(long.contains { $0 == nil })
        XCTAssertLessThanOrEqual(long.filter { $0 == nil }.count, 6, "and is soon back")
        XCTAssertFalse(long.contains { $0.map { $0.y > stairs[0].rest + 1 && $0.y < stairs[4].rest - 1 } ?? false }, "never on the way")
        XCTAssertEqual(long.last??.y ?? 0, stairs[4].rest, accuracy: 0.5)
    }

    func testS13_WithoutNewsItLandsOnTheNextBarAndWaits() {
        let bars = course([100...200, 150...330])
        var track = GhostTrack()
        // Off the first bar's right end, then nothing more.
        for i in 0...2 {
            let t = CGFloat(i) / 15
            track.add(.init(time: Double(i) / 15, x: 205, y: bars[0].rest + 40 * t + 800 * t * t, bar: nil), at: Double(i) / 15)
        }
        var places: [CGPoint?] = []
        for frame in 0..<120 { places.append(track.place(at: Double(frame) / 60, bars: bars, across: 10...390)) }
        XCTAssertEqual(places[60]?.y ?? 0, bars[1].rest, accuracy: 0.5)
        XCTAssertFalse(places[8...90].contains { $0 == nil })
        checkMoves(places, bars: bars)
        XCTAssertNil(places[110], "1.5 s without news")
    }

    func testS6_LateNewsRollsUpToASpeedLimitThenHides() {
        let limit = GhostTrack.mostAcross + 1
        let short = roll(gap: 0.2), long = roll(gap: 0.9)
        XCTAssertEqual(short.hidden, 0, "catches up in sight")
        XCTAssertGreaterThan(long.hidden, 0, "too far: out of sight, then there")
        XCTAssertLessThanOrEqual(long.hidden, 12)
        for run in [short, long] {
            XCTAssertLessThanOrEqual(run.fastest, limit)
            XCTAssertEqual(run.end, run.truth, accuracy: 1)
        }
    }

    // MARK: - Work on the phone

    func testS2_RedrawsPerSecond() async {
        let games = await play(.good)
        while games[0].scene.debugState != .play { await frame(games) }
        var fromGame = 0, fromMatch = 0, fromAny = 0, redraw = false
        let watching = [
            games[0].session.objectWillChange.sink { _ in fromGame += 1; redraw = true },
            games[0].phone.match.objectWillChange.sink { _ in fromMatch += 1; redraw = true },
        ]
        let seconds = 15.0
        for _ in 0..<Int(seconds * 60) {
            redraw = false
            await frame(games)
            if redraw { fromAny += 1 }
        }
        withExtendedLifetime(watching) {}
        report(String(format: "screen redraws: %.0f a second (values changed: game %.0f, match %.0f)", Double(fromAny) / seconds, Double(fromGame) / seconds, Double(fromMatch) / seconds))
        XCTAssertLessThan(Double(fromAny) / seconds, 15)
    }

    func testS3_TrafficAndTimePerSecondWithFourPlayers() async {
        let team = lab.team("Ana", "Bo", "Cy", "Dee")
        lab.start(team)
        let before = (lab.messages, lab.bytes, lab.sent)
        let seconds = 10
        let start = cpu()
        for _ in 0..<(seconds * 15) {
            for (index, phone) in team.enumerated() { lab.ball(phone, score: index) }
        }
        let used = (cpu() - start) / Double(seconds)
        report(String(format: "four players, every phone's messages: %.1f ms a second, %d messages and %.1f KB a second in all, %d a second sent to the server",
                      used * 1000, (lab.messages - before.0) / seconds, Double(lab.bytes - before.1) / Double(seconds) / 1000, (lab.sent - before.2) / seconds))
        XCTAssertEqual((lab.sent - before.2) / seconds, 60, "each phone sends its own ball once")
        XCTAssertLessThan(used, 0.25, "all four phones, in a debug build")
    }

    /// The real screen over a match, in real time: how much of the main thread it takes.
    func testS4_MainThreadWithTheRealScreen() async {
        let games = await play(.good)
        let view = GameOverlayView(nearby: games[0].phone.match)
            .environmentObject(games[0].session)
            .environmentObject(GameCenterManager.shared)
            .environmentObject(AppSettings.shared)
            .environmentObject(LocalLeaderboard.shared)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        while games[0].scene.debugState != .play { await frame(games) }
        // Only the game first, then with the screen drawn: the rest is the screen's.
        let seconds = 6
        let start = cpu()
        for _ in 0..<(seconds * 60) {
            await frame(games)
            window.layoutIfNeeded()
            CATransaction.flush()
            try? await Task.sleep(for: .milliseconds(1))
        }
        let used = (cpu() - start) / Double(seconds * 60) * 1000
        window.isHidden = true
        report(String(format: "main thread for one frame, two games and the real screen: %.2f ms", used))
    }
}
