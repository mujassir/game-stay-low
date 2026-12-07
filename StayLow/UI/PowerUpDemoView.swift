import SwiftUI
import UIKit

// Auto-played power-up demos for the last How to Play page.
// A scripted copy of the playfield, drawn with the game's own pieces: nothing here
// touches the real run, so no score, rings, gems, missions, stats or Game Center.

/// A power-up with a demo. A new power-up gets a case here and a script in `DemoScripts`.
enum PowerUpDemo: String, CaseIterable, Identifiable {
    case burst, doubleSpeed, magnet, slowdown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .burst: return "Burst"
        case .doubleSpeed: return "2×"
        case .magnet: return "Magnet"
        case .slowdown: return "Slowdown"
        }
    }

    var script: DemoScript {
        switch self {
        case .burst: return DemoScripts.burst
        case .doubleSpeed: return DemoScripts.doubleSpeed
        case .magnet: return DemoScripts.magnet
        case .slowdown: return DemoScripts.slowdown
        }
    }
}

/// What a step points at: everything else is dimmed.
enum DemoHighlight: Equatable {
    case burstButton, doubleButton, zone, pickup
}

/// The playfield at one moment. Positions are in the demo's own points (`DemoWorld.size`),
/// with `rise` lifting bars, rings, pickup and ball together, as the game's rising bars do.
struct DemoWorld {
    static let size = CGSize(width: 320, height: 520)
    /// 2× works below the top 25%, as in the game.
    static let zoneTop = size.height * 0.25
    static let burstCenter = CGPoint(x: 46, y: size.height - 120)
    static let doubleCenter = CGPoint(x: 46, y: size.height - 54)

    struct Bar: Identifiable {
        let id: Int
        var x: CGFloat
        var y: CGFloat
        var width: CGFloat
        var alive = true
    }

    struct Ring: Identifiable {
        let id: Int
        var x: CGFloat
        var y: CGFloat
        var taken = false
    }

    enum Pickup { case magnet, slowdown }

    var bars: [Bar]
    var rings: [Ring] = []
    var ball: CGPoint
    var rise: CGFloat = 0
    var charge = 0
    var capacity = 5
    var doubleMode: DoubleSpeedMode = .off
    var score = 0
    var pickup: Pickup?
    var pickupAt: CGPoint = .zero
    var pickupShown = false
    var magnetOn = false
    var showsZone = false
    var slowLeft: Int?
    /// The Burst going off, played as in a run.
    var burst: DemoBurst?
    /// A finger tapping a control: one tap, or two for a double tap.
    var tapOn: DemoHighlight?
    var taps = 1

    /// Where a world point is drawn.
    func drawn(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: point.y - rise)
    }

    var ballDrawn: CGPoint { drawn(ball) }
    var inZone: Bool { ballDrawn.y > Self.zoneTop }
    var doubleActive: Bool { doubleMode != .off && inZone }

    /// Puts the ball on a bar, at `x`.
    mutating func land(on barID: Int, x: CGFloat) {
        guard let bar = bars.first(where: { $0.id == barID }) else { return }
        ball = CGPoint(x: x, y: bar.y - 18)
    }

    mutating func addCharge(_ count: Int) {
        charge = min(capacity, charge + count)
    }
}

/// A Burst at one moment: where it went off and the bars it broke, in drawn points.
struct DemoBurst {
    struct Piece {
        let center: CGPoint
        let width: CGFloat
    }

    let started = Date()
    let origin: CGPoint
    let bars: [Piece]
    let points: Int

    /// Fires a Burst from the ball: every bar on screen breaks and scores 2× its landing points.
    static func fire(in world: inout DemoWorld) {
        let onScreen = world.bars.filter { bar in
            let y = world.drawn(CGPoint(x: bar.x, y: bar.y)).y
            return bar.alive && y > -10 && y < DemoWorld.size.height + 10
        }
        let burst = DemoBurst(
            origin: world.ballDrawn,
            bars: onScreen.map { Piece(center: world.drawn(CGPoint(x: $0.x, y: $0.y)), width: $0.width) },
            points: onScreen.count * 100 * 2
        )
        world.burst = burst
        world.score += burst.points
        world.charge = 0
        for index in world.bars.indices { world.bars[index].alive = false }
    }
}

/// One step: a caption (nil keeps the last one), what to highlight, a change and how long it lasts.
struct DemoBeat {
    var caption: String?
    var highlight: DemoHighlight?
    var animation: Animation? = .easeInOut(duration: 0.4)
    var hold: Double
    var change: (inout DemoWorld) -> Void = { _ in }
}

struct DemoScript {
    let start: DemoWorld
    let beats: [DemoBeat]
}

// MARK: - Scripts

enum DemoScripts {
    static var burst: DemoScript {
        var world = DemoWorld(
            bars: [
                .init(id: 1, x: 230, y: 260, width: 130),
                .init(id: 2, x: 175, y: 340, width: 170),
                .init(id: 3, x: 250, y: 430, width: 120),
                // More bars waiting below, so new ones keep rising into view, as in a run.
                .init(id: 4, x: 160, y: 520, width: 140),
                .init(id: 5, x: 240, y: 610, width: 130),
                .init(id: 6, x: 150, y: 700, width: 140)
            ],
            ball: .zero
        )
        world.rings = [140, 170, 200, 230].enumerated().map { .init(id: $0.offset, x: $0.element, y: 322) }
        world.charge = 1
        world.land(on: 1, x: 240)

        var beats: [DemoBeat] = [
            DemoBeat(caption: "Picking up rings fills Burst.", highlight: .burstButton, animation: nil, hold: 1.4),
            DemoBeat(highlight: .burstButton, animation: .linear(duration: 0.5), hold: 0.5) { $0.ball.x = 150 },
            DemoBeat(highlight: .burstButton, animation: .easeIn(duration: 0.35), hold: 0.4) {
                $0.land(on: 2, x: 125)
                $0.score += 100
            }
        ]
        for index in 0..<4 {
            beats.append(DemoBeat(highlight: .burstButton, animation: .linear(duration: 0.3), hold: 0.35) {
                $0.ball.x = $0.rings[index].x
                $0.rings[index].taken = true
                $0.addCharge(1)
                $0.score += index == 3 ? 125 : 25
            })
        }
        beats += [
            DemoBeat(caption: "Burst is full — tap it!", highlight: .burstButton, hold: 2.2),
            DemoBeat(caption: "Stuck going up? Hit Burst.", animation: .linear(duration: 3), hold: 3.2) {
                $0.rise = 270
            },
            DemoBeat(highlight: .burstButton, hold: 1) { $0.tapOn = .burstButton },
            // Bars go at once: their pieces stand in for them until the wave reaches them.
            DemoBeat(caption: "Burst clears every bar and drops you safely to the bottom.", animation: nil, hold: 0.35) {
                $0.tapOn = nil
                DemoBurst.fire(in: &$0)
                // The safe bar at the bottom.
                $0.bars.append(.init(id: 9, x: 180, y: 460 + 270, width: 180))
            },
            DemoBeat(animation: .easeIn(duration: 0.8), hold: 1) {
                $0.land(on: 9, x: 200)
                // New bars keep coming from below after the Burst.
                $0.bars += [
                    .init(id: 10, x: 230, y: 810, width: 130),
                    .init(id: 11, x: 150, y: 890, width: 140),
                    .init(id: 12, x: 240, y: 970, width: 120)
                ]
            },
            DemoBeat(animation: .linear(duration: 4), hold: 4.2) {
                $0.burst = nil
                $0.rise = 400
            }
        ]
        return DemoScript(start: world, beats: beats)
    }

    static var doubleSpeed: DemoScript {
        var world = DemoWorld(
            bars: [
                .init(id: 1, x: 200, y: 330, width: 170),
                .init(id: 2, x: 150, y: 450, width: 160)
            ],
            ball: .zero
        )
        world.land(on: 1, x: 200)

        let beats: [DemoBeat] = [
            DemoBeat(caption: "Tap 2× to double the speed and your points.", highlight: .doubleButton, animation: nil, hold: 2.2),
            DemoBeat(highlight: .doubleButton, hold: 1) { $0.tapOn = .doubleButton },
            DemoBeat(caption: "Works while you’re in the lower part of the screen.", highlight: .zone, hold: 1.2) {
                $0.tapOn = nil
                $0.doubleMode = .manual
                $0.showsZone = true
            },
            DemoBeat(highlight: .zone, animation: .linear(duration: 2), hold: 2) {
                $0.rise = 80
                $0.score += 400
            },
            DemoBeat(caption: "Climb too high and it switches off.", highlight: .zone, animation: .linear(duration: 2), hold: 2) {
                $0.rise = 180
                $0.score += 400
            },
            DemoBeat(highlight: .zone, animation: .linear(duration: 1), hold: 1.6) {
                $0.rise = 220
                $0.doubleMode = .off
                $0.score += 100
            },
            DemoBeat(caption: "Double tap or hold for Auto — it turns back on each time you drop low again.", highlight: .doubleButton, hold: 0.8) {
                $0.tapOn = .doubleButton
                $0.taps = 2
            },
            DemoBeat(highlight: .doubleButton, hold: 1) {
                $0.tapOn = nil
                $0.doubleMode = .auto
            },
            DemoBeat(highlight: .zone, animation: .linear(duration: 0.6), hold: 0.6) { $0.ball.x = 100 },
            DemoBeat(highlight: .zone, animation: .easeIn(duration: 0.5), hold: 0.5) {
                $0.land(on: 2, x: 100)
                $0.score += 200
            },
            DemoBeat(highlight: .zone, animation: .linear(duration: 2.5), hold: 3) {
                $0.rise = 260
                $0.score += 600
            }
        ]
        return DemoScript(start: world, beats: beats)
    }

    static var magnet: DemoScript {
        var world = DemoWorld(
            bars: [
                .init(id: 1, x: 200, y: 380, width: 180),
                .init(id: 2, x: 240, y: 290, width: 110),
                .init(id: 3, x: 140, y: 210, width: 110),
                .init(id: 4, x: 230, y: 130, width: 110)
            ],
            ball: .zero
        )
        let rows: [(y: CGFloat, xs: [CGFloat])] = [
            (272, [215, 240, 265]),
            (192, [115, 140, 165]),
            (112, [205, 230, 255])
        ]
        world.rings = rows.enumerated().flatMap { row, line in
            line.xs.enumerated().map { DemoWorld.Ring(id: row * 3 + $0.offset, x: $0.element, y: line.y) }
        }
        world.land(on: 1, x: 140)
        world.pickup = .magnet
        world.pickupAt = CGPoint(x: 255, y: 360)
        world.pickupShown = true

        var beats: [DemoBeat] = [
            DemoBeat(caption: "Grab the Magnet when you see it.", highlight: .pickup, animation: nil, hold: 2.2),
            DemoBeat(highlight: .pickup, animation: .linear(duration: 0.9), hold: 0.9) { $0.ball.x = 255 },
            DemoBeat(hold: 0.5) {
                $0.pickupShown = false
                $0.magnetOn = true
            },
            DemoBeat(caption: "It pulls in every ring above you.", hold: 0.8)
        ]
        for row in 0..<rows.count {
            beats.append(DemoBeat(animation: .easeIn(duration: 0.45), hold: 0.55) {
                for index in (row * 3)..<(row * 3 + 3) {
                    $0.rings[index].x = $0.ball.x
                    $0.rings[index].y = $0.ball.y
                    $0.rings[index].taken = true
                }
                $0.addCharge(2)
                $0.score += 75
            })
        }
        beats += [
            DemoBeat(caption: "Great for filling Burst fast.", highlight: .burstButton, hold: 2.4),
            DemoBeat(caption: "Unlocks at level 3.", hold: 2.4) { $0.magnetOn = false }
        ]
        return DemoScript(start: world, beats: beats)
    }

    static var slowdown: DemoScript {
        var world = DemoWorld(
            bars: [
                .init(id: 1, x: 200, y: 300, width: 170),
                .init(id: 2, x: 150, y: 400, width: 150),
                .init(id: 3, x: 240, y: 480, width: 120),
                .init(id: 4, x: 120, y: 560, width: 120),
                .init(id: 5, x: 230, y: 640, width: 130)
            ],
            ball: .zero
        )
        world.land(on: 1, x: 150)
        world.pickup = .slowdown
        world.pickupAt = CGPoint(x: 255, y: 278)
        world.pickupShown = true

        let beats: [DemoBeat] = [
            DemoBeat(caption: "Grab Slowdown when things get fast.", highlight: .pickup, animation: nil, hold: 1),
            DemoBeat(highlight: .pickup, animation: .linear(duration: 1), hold: 1) {
                $0.rise = 70
            },
            DemoBeat(highlight: .pickup, animation: .linear(duration: 1), hold: 1) {
                $0.rise = 140
                $0.ball.x = 255
            },
            DemoBeat(hold: 0.4) {
                $0.pickupShown = false
                $0.slowLeft = 10
            },
            DemoBeat(caption: "Everything slows for 10 seconds — time to get low.", animation: .linear(duration: 1), hold: 1) {
                $0.rise = 150
                $0.slowLeft = 9
            },
            DemoBeat(animation: .linear(duration: 1), hold: 1) {
                $0.rise = 160
                $0.slowLeft = 8
                $0.ball.x = 300
            },
            DemoBeat(animation: .easeIn(duration: 0.8), hold: 1) {
                $0.rise = 170
                $0.slowLeft = 7
                $0.land(on: 3, x: 290)
                $0.score += 100
            },
            DemoBeat(caption: "Unlocks at level 10.", animation: .linear(duration: 1), hold: 1) {
                $0.rise = 180
                $0.slowLeft = 6
            },
            DemoBeat(animation: .linear(duration: 1), hold: 1) {
                $0.rise = 190
                $0.slowLeft = 5
            },
            DemoBeat(animation: .linear(duration: 1), hold: 1.4) {
                $0.rise = 200
                $0.slowLeft = 4
            }
        ]
        return DemoScript(start: world, beats: beats)
    }
}

// MARK: - Screen

/// Full-screen demo: the playfield plays itself while captions explain each step.
struct PowerUpDemoView: View {
    @Environment(\.appTheme) private var theme

    let demo: PowerUpDemo
    let onClose: () -> Void

    @State private var world: DemoWorld
    @State private var caption = ""
    @State private var highlight: DemoHighlight?
    @State private var finished = false
    @State private var run = 0

    init(demo: PowerUpDemo, onClose: @escaping () -> Void) {
        self.demo = demo
        self.onClose = onClose
        _world = State(initialValue: demo.script.start)
    }

    var body: some View {
        ZStack {
            GameBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 14) {
                HStack {
                    Text("Demo")
                        .font(.gameDisplay(13))
                        .textCase(.uppercase)
                        .foregroundStyle(theme.game.softText)
                    Spacer()
                    Button {
                        Haptics.ui()
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .black))
                            .foregroundStyle(theme.game.text)
                            .frame(width: 38, height: 38)
                            .background { Circle().fill(theme.game.key) }
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close demo")
                }
                .overlay {
                    GameTitle(text: demo.title, size: 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                GeometryReader { geo in
                    let size = DemoWorld.size
                    let scale = min(geo.size.width / size.width, geo.size.height / size.height)
                    DemoPlayfield(world: world, highlight: highlight)
                        .scaleEffect(scale)
                        .frame(width: size.width * scale, height: size.height * scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, 16)
                .accessibilityHidden(true)

                Text(caption)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.game.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 66)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                        shape.fill(theme.game.key)
                            .background { shape.fill(theme.game.keyEdge).offset(y: 4) }
                    }
                    .id(caption)
                    .transition(.opacity)
                    .frame(maxWidth: 460)
                    .padding(.horizontal, 20)

                HStack(spacing: 12) {
                    MenuButton(title: "Back") {
                        Haptics.ui()
                        onClose()
                    }
                    if finished {
                        MenuButton(title: "Replay", style: .primary) {
                            Haptics.ui()
                            run += 1
                        }
                    }
                }
                .frame(maxWidth: 460)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
        }
        .task(id: run) {
            await play()
        }
    }

    private func play() async {
        let script = demo.script
        finished = false
        world = script.start
        highlight = nil
        for beat in script.beats {
            guard !Task.isCancelled else { return }
            withAnimation(beat.animation) {
                beat.change(&world)
                highlight = beat.highlight
            }
            if let next = beat.caption, next != caption {
                withAnimation(.easeInOut(duration: 0.25)) { caption = next }
                UIAccessibility.post(notification: .announcement, argument: next)
            }
            try? await Task.sleep(for: .seconds(beat.hold))
        }
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 0.3)) {
            highlight = nil
            finished = true
        }
    }
}

// MARK: - Playfield

private struct DemoPlayfield: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let world: DemoWorld
    let highlight: DemoHighlight?

    // Drawn once: a new image on every update would cross-fade.
    private static let saw = SawStyle.stripImage(width: DemoWorld.size.width, height: 30)
    private static let magnet = MagnetStyle.makeImage(side: 34)
    private static let slowdown = SlowdownStyle.makeImage(side: 44)

    private var size: CGSize { DemoWorld.size }

    var body: some View {
        let palette = PlayfieldTheme.resolve(isLight: theme.isLight)
        let ink = Color(uiColor: palette.ink)
        let danger = Color(uiColor: palette.danger)
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        ZStack(alignment: .topLeading) {
            Color(uiColor: palette.background)

            if world.showsZone {
                theme.game.accent.opacity(world.doubleActive ? 0.22 : 0.10)
                    .frame(height: size.height - DemoWorld.zoneTop)
                    .offset(y: DemoWorld.zoneTop)
                Rectangle()
                    .fill(theme.game.accentInk.opacity(0.6))
                    .frame(height: 2)
                    .offset(y: DemoWorld.zoneTop)
            }

            if world.slowLeft != nil {
                Color(uiColor: SlowdownStyle.cyan).opacity(0.14)
            }

            LinearGradient(colors: [danger.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 50)

            ForEach(world.bars) { bar in
                Capsule()
                    .fill(ink)
                    .frame(width: bar.width, height: 12)
                    .background { Capsule().fill(ink.opacity(0.15)).offset(y: 4) }
                    .compositingGroup()
                    .scaleEffect(bar.alive ? 1 : 1.25)
                    .opacity(bar.alive ? 1 : 0)
                    .position(world.drawn(CGPoint(x: bar.x, y: bar.y)))
            }

            ForEach(world.rings) { ring in
                RingStyle.Icon(size: RingStyle.gameSize)
                    .scaleEffect(ring.taken ? 0.4 : 1)
                    .opacity(ring.taken ? 0 : 1)
                    .position(world.drawn(CGPoint(x: ring.x, y: ring.y)))
            }

            if let pickup = world.pickup {
                Image(uiImage: pickup == .magnet ? Self.magnet : Self.slowdown)
                    .resizable()
                    .frame(width: pickup == .magnet ? 30 : 38, height: pickup == .magnet ? 30 : 38)
                    .scaleEffect(world.pickupShown ? 1 : 0.3)
                    .opacity(world.pickupShown ? 1 : 0)
                    .position(world.drawn(world.pickupAt))
            }

            ball

            if let burst = world.burst {
                DemoBurstEffect(burst: burst, style: ShopStore.shared.burstStyle, ink: palette.ink, popupStroke: palette.popupStroke, reduceMotion: reduceMotion)
                    .allowsHitTesting(false)
            }

            danger.frame(height: 10)

            Image(uiImage: Self.saw)
                .position(x: size.width / 2, y: size.height - 13)

            hud

            spotlight

            controls
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(theme.game.key, lineWidth: 5) }
        .background { shape.fill(theme.game.keyEdge).offset(y: 6) }
    }

    /// Ball colours by height, as in the game: red near the top, orange in the middle, green low.
    private static let ballTints = [
        UIColor(red: 0.92, green: 0.18, blue: 0.18, alpha: 1),
        UIColor(red: 1.0, green: 0.55, blue: 0.12, alpha: 1),
        UIColor(red: 0.30, green: 0.68, blue: 0.0, alpha: 1)
    ]

    private var ball: some View {
        let y = world.ballDrawn.y
        let band = y < size.height * 0.25 ? 0 : y < size.height * 0.5 ? 1 : 2
        return ZStack {
            if world.magnetOn {
                Circle()
                    .strokeBorder(
                        AngularGradient(colors: [Color(uiColor: MagnetStyle.red), Color(uiColor: MagnetStyle.blue), Color(uiColor: MagnetStyle.red)], center: .center),
                        lineWidth: 3
                    )
                    .frame(width: 34, height: 34)
            }
            // All three stay in place and fade, so a colour change never leaves a copy behind.
            ForEach(0..<3, id: \.self) { index in
                Image(uiImage: BallStyle.image(Self.ballTints[index]))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 24, height: 24)
                    .opacity(index == band ? 1 : 0)
            }
        }
        .position(world.ballDrawn)
    }

    private var hud: some View {
        HStack(spacing: 6) {
            if let left = world.slowLeft {
                Label("\(left)s", systemImage: "tortoise.fill")
                    .font(.gameLabel(13))
                    .monospacedDigit()
                    .foregroundStyle(Color(uiColor: SlowdownStyle.ink))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background { Capsule().fill(Color(uiColor: SlowdownStyle.cyan)) }
            }
            Spacer()
            if world.doubleActive {
                Text("×2")
                    .font(.gameLabel(13))
                    .foregroundStyle(theme.game.onAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background { Capsule().fill(theme.game.accent) }
                    .transition(.scale.combined(with: .opacity))
            }
            Text("\(world.score)")
                .font(.gameDisplay(22))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(theme.game.text)
        }
        .padding(.horizontal, 14)
        .frame(width: size.width)
        .position(x: size.width / 2, y: 30)
    }

    private var controls: some View {
        ZStack {
            BurstButton(charge: world.charge, capacity: world.capacity) {}
                .allowsHitTesting(false)
                .position(DemoWorld.burstCenter)
            DoubleSpeedButton(mode: world.doubleMode, onSingleTap: {}, onAuto: {})
                .allowsHitTesting(false)
                .position(DemoWorld.doubleCenter)
            if let target = world.tapOn {
                TapFinger(taps: world.taps, reduceMotion: reduceMotion)
                    .position(center(of: target).applying(.init(translationX: 20, y: 24)))
                    .transition(.opacity)
            }
        }
    }

    private func center(of target: DemoHighlight) -> CGPoint {
        switch target {
        case .burstButton: return DemoWorld.burstCenter
        case .doubleButton: return DemoWorld.doubleCenter
        case .pickup: return world.drawn(world.pickupAt)
        case .zone: return CGPoint(x: size.width / 2, y: (DemoWorld.zoneTop + size.height) / 2)
        }
    }

    /// Dims everything but the highlighted control or item, with a ring around it.
    @ViewBuilder
    private var spotlight: some View {
        if let highlight {
            let side: CGFloat = highlight == .pickup ? 56 : 72
            ZStack {
                // The hole is a view, so it moves with a rising pickup.
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.3)
                    Group {
                        if highlight == .zone {
                            Rectangle()
                                .frame(width: size.width, height: size.height - DemoWorld.zoneTop)
                                .offset(y: DemoWorld.zoneTop)
                        } else {
                            Circle()
                                .frame(width: side, height: side)
                                .position(center(of: highlight))
                        }
                    }
                    .blendMode(.destinationOut)
                }
                .compositingGroup()
                if highlight != .zone {
                    SpotRing(reduceMotion: reduceMotion)
                        .frame(width: highlight == .pickup ? 56 : 72, height: highlight == .pickup ? 56 : 72)
                        .position(center(of: highlight))
                }
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}

/// Gold ring around the highlighted thing; it pulses unless Reduce Motion is on.
private struct SpotRing: View {
    let reduceMotion: Bool

    var body: some View {
        let ring = Circle().strokeBorder(RingStyle.gold, lineWidth: 3)
        if reduceMotion {
            ring
        } else {
            ring.phaseAnimator([false, true]) { view, grown in
                view.scaleEffect(grown ? 1.12 : 0.96).opacity(grown ? 0.7 : 1)
            } animation: { _ in
                .easeInOut(duration: 0.6)
            }
        }
    }
}

/// A finger pressing a control, once or twice.
private struct TapFinger: View {
    let taps: Int
    let reduceMotion: Bool

    var body: some View {
        let hand = Image(systemName: "hand.point.up.left.fill")
            .font(.system(size: 30))
            .foregroundStyle(Color(red: 0.12, green: 0.10, blue: 0.24))
            .shadow(color: .white, radius: 0, x: 1.5, y: 1.5)
            .shadow(color: .white, radius: 0, x: -1.5, y: -1.5)
        if reduceMotion {
            hand
        } else {
            hand.phaseAnimator(Array(0...(taps * 2))) { view, phase in
                view.scaleEffect(phase % 2 == 1 ? 0.82 : 1)
            } animation: { _ in
                .easeInOut(duration: 0.14)
            }
        }
    }
}

// MARK: - Burst effect

/// The game's Burst, drawn for the demo: two shockwaves and rays from the ball, each bar
/// breaking into pieces as the wave reaches it, a screen flash and shake, and the BURST! popup.
/// It wears the Burst look the player has on. Reduce Motion keeps only the flash and popup, as in a run.
private struct DemoBurstEffect: View {
    let burst: DemoBurst
    let style: BurstStyle
    let ink: UIColor
    let popupStroke: UIColor
    let reduceMotion: Bool

    private var size: CGSize { DemoWorld.size }
    /// The popup's whole life, as in the game.
    private static let length: Double = 1.2

    var body: some View {
        TimelineView(.animation(paused: Date().timeIntervalSince(burst.started) > Self.length)) { context in
            let t = context.date.timeIntervalSince(burst.started)
            let palette = style.palette
            ZStack(alignment: .topLeading) {
                if !reduceMotion {
                    shockwave(t: t, delay: 0, color: palette.waves.0, width: 12)
                    shockwave(t: t, delay: 0.09, color: palette.waves.1, width: 6)
                    rays(t: t, colors: palette.rays)
                    pieces(t: t, colors: palette.pieces)
                }
                Color(uiColor: palette.flash)
                    .opacity(max(0, 1 - 1.5 * t) * 0.3)
                popup(t: t)
            }
            .frame(width: size.width, height: size.height)
            .offset(shake(t: t))
        }
    }

    /// A fixed random number per seed, so each piece keeps its path from frame to frame.
    private func random(_ seed: Int, _ range: ClosedRange<Double>) -> Double {
        var x = UInt64(truncatingIfNeeded: seed &* 0x2545F491 &+ 0x632BE59B)
        x ^= x >> 31
        x = x &* 0xBF58476D1CE4E5B9
        x ^= x >> 29
        let unit = Double(x % 10_000) / 10_000
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }

    private func easeOut(_ value: Double) -> Double {
        let p = min(max(value, 0), 1)
        return 1 - (1 - p) * (1 - p)
    }

    private func shake(t: Double) -> CGSize {
        guard !reduceMotion else { return .zero }
        let amount = max(0, 16 - 30 * t) * 0.8
        guard amount > 0 else { return .zero }
        let frame = Int(t * 60)
        return CGSize(width: random(frame, -1...1) * amount, height: random(frame + 997, -1...1) * amount)
    }

    @ViewBuilder
    private func shockwave(t: Double, delay: Double, color: UIColor, width: CGFloat) -> some View {
        let p = (t - delay) / 0.6
        if p >= 0, p < 1 {
            let radius = 10 + (size.height - 10) * easeOut(p)
            Circle()
                .stroke(Color(uiColor: color), lineWidth: width)
                .frame(width: radius * 2, height: radius * 2)
                .opacity(0.9 * (1 - p))
                .position(burst.origin)
        }
    }

    @ViewBuilder
    private func rays(t: Double, colors: [UIColor]) -> some View {
        let p = t / 0.45
        if p < 1 {
            let count = 18
            ForEach(0..<count, id: \.self) { index in
                let angle = Double(index) / Double(count) * 2 * .pi
                let reach = random(index + 50, 100...180) * easeOut(p)
                Capsule()
                    .fill(Color(uiColor: colors[index % colors.count]))
                    .frame(width: 24, height: 4)
                    .scaleEffect(x: 1 - 0.8 * p, y: 1)
                    .rotationEffect(.radians(angle))
                    .opacity(1 - p)
                    .position(x: burst.origin.x + cos(angle) * reach, y: burst.origin.y + sin(angle) * reach)
            }
        }
    }

    /// Each bar stands as its pieces until the wave reaches it, then they fly off and tumble.
    private func pieces(t: Double, colors: [UIColor]?) -> some View {
        ForEach(Array(burst.bars.enumerated()), id: \.offset) { barIndex, bar in
            let count = max(3, Int(bar.width / 24))
            let pieceWidth = bar.width / CGFloat(count)
            let distance = hypot(bar.center.x - burst.origin.x, bar.center.y - burst.origin.y)
            let delay = Double(distance) / 1200
            ForEach(0..<count, id: \.self) { index in
                piece(t: t, bar: bar, index: index, seed: barIndex * 100 + index, width: pieceWidth, delay: delay, colors: colors)
            }
        }
    }

    private func piece(t: Double, bar: DemoBurst.Piece, index: Int, seed: Int, width: CGFloat, delay: Double, colors: [UIColor]?) -> some View {
        let start = CGPoint(x: bar.center.x - bar.width / 2 + width * (CGFloat(index) + 0.5), y: bar.center.y)
        let life = random(seed, 0.45...0.7)
        let p = min(max((t - delay) / life, 0), 1)
        let dx = start.x - burst.origin.x
        let dy = start.y - burst.origin.y
        let length = max(1, hypot(dx, dy))
        let push = random(seed + 7, 60...130)
        let moved = easeOut(p)
        let color = colors.map { $0[index % $0.count] } ?? ink
        return Rectangle()
            .fill(Color(uiColor: color))
            .frame(width: width, height: 12)
            .scaleEffect(1 - 0.8 * p)
            .rotationEffect(.radians(random(seed + 13, -5...5) * p))
            .opacity(1 - p)
            .position(
                x: start.x + (dx / length * push + random(seed + 21, -32...32)) * moved,
                y: start.y + (dy / length * push + random(seed + 29, -32...32)) * moved
            )
    }

    /// "BURST!" and the points, popping in then floating up and away.
    private func popup(t: Double) -> some View {
        let scale: Double
        let opacity: Double
        var rise: Double = 0
        switch t {
        case ..<0.14:
            scale = 0.3 + (1.15 - 0.3) * t / 0.14
            opacity = min(1, t / 0.08)
        case ..<0.24:
            scale = 1.15 - 0.15 * (t - 0.14) / 0.1
            opacity = 1
        case ..<0.84:
            scale = 1
            opacity = 1
        default:
            let p = min(1, (t - 0.84) / 0.3)
            scale = 1
            opacity = 1 - p
            rise = 32 * p
        }
        let brown = Color(red: 0.55, green: 0.24, blue: 0)
        return VStack(spacing: 2) {
            outlined("BURST!", size: 40, fill: RingStyle.gold, stroke: brown)
            outlined("+\(burst.points.formatted())", size: 21, fill: Color(uiColor: ink), stroke: Color(uiColor: popupStroke))
        }
        .scaleEffect(scale)
        .opacity(opacity)
        .position(x: size.width / 2, y: size.height * 0.42 - rise)
    }

    /// A solid copy underneath, as the game draws it.
    private func outlined(_ text: String, size: CGFloat, fill: Color, stroke: Color) -> some View {
        ZStack {
            Text(text).foregroundStyle(stroke).offset(y: size * 0.07)
            Text(text).foregroundStyle(fill)
        }
        .font(.gameDisplay(size))
        .fixedSize()
    }
}
