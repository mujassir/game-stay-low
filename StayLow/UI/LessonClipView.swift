import SwiftUI
import UIKit

/// Plays How to Play's clips one after another, over and over. Always by day, like the run.
/// With Reduce Motion on, a still of the first.
struct LessonClipView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.graphics) private var graphics
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var settings = AppSettings.shared

    let clips: [LessonClip]
    var isPaused = false
    /// The thumbs to show; nil for the player's own.
    var controls: ControlStyle?

    @State private var player = Player()

    init(_ clips: LessonClip..., isPaused: Bool = false) {
        self.clips = clips
        self.isPaused = isPaused
    }

    init(_ clips: [LessonClip], isPaused: Bool = false, controls: ControlStyle? = nil) {
        self.clips = clips
        self.controls = controls
        self.isPaused = isPaused
    }

    /// Keeps the clip between frames.
    private final class Player {
        private var index = 0
        private var run: LessonRun?
        private var last: Date?

        func frame(_ clips: [LessonClip], at date: Date) -> LessonRun {
            var next = run ?? LessonRun(clips[0])
            // After a long break it goes on where it was.
            if let last { next.advance(min(max(date.timeIntervalSince(last), 0), 0.05)) }
            last = date
            if next.isOver {
                index = (index + 1) % clips.count
                next = LessonRun(clips[index])
            }
            run = next
            return next
        }
    }

    var body: some View {
        let size = CGSize(width: clips[0].width, height: clips.map(\.height).max() ?? 160)
        TimelineView(.animation(minimumInterval: graphics.pictureInterval, paused: isPaused || reduceMotion || scenePhase != .active)) { timeline in
            let run = reduceMotion ? LessonRun.at(clips[0].still, of: clips[0]) : player.frame(clips, at: timeline.date)
            Canvas { context, canvas in
                var context = context
                context.scaleBy(x: canvas.width / size.width, y: canvas.width / size.width)
                LessonArtist(run: run, size: size, slides: (controls ?? settings.controlStyle) == .slide).draw(&context)
            }
        }
        .aspectRatio(size, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Draws a clip with the game's bars, ball, rings and saw, with the menus' white rims.
private struct LessonArtist {
    let run: LessonRun
    let size: CGSize
    let slides: Bool

    private var clip: LessonClip { run.clip }
    private static let ink = MenuInk.text
    private static let green = Color(hex: 0x1F7A2E)
    private static let danger = Color(hex: 0xD92B3A)
    private static let gold = Color(hex: 0xA86A00)
    private static let blade = SawStyle.stripImage(width: 400, height: 28)

    func draw(_ context: inout GraphicsContext) {
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0xA9E6FF), Color(hex: 0xDDF6FF)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            )
        )
        if clip.shows.contains(.greenZone) { zone(context) }
        if clip.shows.contains(.thumbs) { sides(context) }
        if clip.shows.contains(.topLine) {
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 34)),
                with: .linearGradient(
                    Gradient(colors: [Self.danger.opacity(0.28), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 34)
                )
            )
            context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 6)), with: .color(Color(hex: 0xFF4D57)))
        }
        if let wave = run.wave { burstWave(context, wave.at, wave.age) }
        for (i, bar) in run.bars.enumerated() where !bar.isGone { draw(bar, i, context) }
        for piece in run.broken { draw(piece, context) }
        for ring in run.pulled where ring.age > 0 { draw(ring, context) }
        for ball in run.balls.reversed() { draw(ball, context) }
        if clip.shows.contains(.saw) { saw(context) }
        if clip.shows.contains(.thumbs) { thumbs(context) }
        if clip.shows.contains(.burst) { burstKey(context) }
        if clip.shows.contains(.double) { doubleKey(context) }
        if clip.shows.contains(.bank) { bank(context) }
        if let goal = clip.goal {
            let count = min(goal.of, goal.from + run.barsCleared)
            label("\(count) / \(goal.of) bars", at: CGPoint(x: size.width / 2, y: 20), size: 14, color: MenuInk.text, context)
        }
        badge(context)
        for popup in run.popups { draw(popup, context) }
    }

    // MARK: The field

    private func zone(_ context: GraphicsContext) {
        context.fill(Path(CGRect(x: 0, y: size.height / 2, width: size.width, height: size.height / 2)), with: .color(Color(hex: 0x7FD66B).opacity(0.55)))
        var context = context
        context.opacity = 0.8
        context.draw(
            Text("Green zone").font(.gameLabel(12)).foregroundStyle(Self.green),
            at: CGPoint(x: 12, y: size.height - 14), anchor: .leading
        )
    }

    private func saw(_ context: GraphicsContext) {
        let image = context.resolve(Image(uiImage: Self.blade))
        let y = size.height - LessonRun.sawHeight - run.sawRise
        // It turns: the teeth run along the bottom.
        let shift = CGFloat((run.seconds * 24).truncatingRemainder(dividingBy: 40))
        context.fill(Path(CGRect(x: 0, y: y + 20, width: size.width, height: size.height)), with: .color(Color(hex: 0xB9C1D6)))
        context.draw(image, in: CGRect(x: -shift, y: y, width: 400, height: 28))
    }

    private func draw(_ bar: LessonRun.Bar, _ index: Int, _ context: GraphicsContext) {
        var layer = context
        if bar.hurdle == .blinking {
            // Faint, bright as the ball goes through, then nearly gone.
            layer.opacity = bar.touchedAt.map { run.seconds - $0 < 0.22 ? 1 : 0.15 } ?? 0.45
        }
        let shake: CGFloat = bar.crumbleLeft != nil ? CGFloat(sin(run.seconds * 70)) * 1.6 : 0
        let rect = CGRect(x: bar.left + shake, y: bar.y, width: bar.width, height: LessonRun.barHeight)
        box(rect, fill: Self.fill(bar), layer)
        if bar.hurdle == .conveyor {
            // The marks run the way it pushes.
            var marks = layer
            marks.clip(to: Path(roundedRect: rect.insetBy(dx: 6, dy: 0), cornerRadius: 5))
            let shift = CGFloat((run.seconds * 85).truncatingRemainder(dividingBy: 22))
            for x in stride(from: rect.minX - 22, to: rect.maxX + 22, by: 22) {
                marks.draw(
                    Text(bar.direction > 0 ? "›" : "‹").font(.gameDisplay(13)).foregroundStyle(Self.ink.opacity(0.75)),
                    at: CGPoint(x: x + shift * bar.direction, y: rect.midY - 1)
                )
            }
        }
        if bar.isFinish { finish(rect, layer) }
        for ring in bar.rings where !ring.isTaken {
            let bob = sin(run.seconds * 4.2 + Double(ring.x)) * 1.6
            icon("home-ring", at: CGPoint(x: bar.x + ring.x, y: bar.y - LessonRun.ringLift + bob), size: 18, layer)
        }
        if let gift = clip.gift, gift.bar == index, !run.giftIsTaken {
            let bob = sin(run.seconds * 3.6) * 2.5
            icon(gift.kind == .magnet ? "menu-magnet" : "menu-slow", at: CGPoint(x: bar.x + gift.x, y: bar.y - 24 + bob), size: 28, layer)
        }
    }

    private static func fill(_ bar: LessonRun.Bar) -> Color {
        if bar.isFinish { return Color(hex: 0xFFC71F) }
        return bar.hurdle.map { Color(uiColor: $0.color) } ?? Color(hex: 0x52BDF0)
    }

    private func box(_ rect: CGRect, fill: Color, _ context: GraphicsContext) {
        let line: CGFloat = 2.2
        let side = Path(roundedRect: rect.insetBy(dx: -line, dy: -line).offsetBy(dx: 0, dy: 3.7), cornerRadius: rect.height / 2 + line)
        context.fill(side, with: .color(fill))
        context.fill(side, with: .color(Color(hex: 0x14103C).opacity(0.3)))
        context.fill(Path(roundedRect: rect.insetBy(dx: -line, dy: -line), cornerRadius: rect.height / 2 + line), with: .color(MenuInk.rim))
        context.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(fill))
        let shine = CGRect(x: rect.minX + 5, y: rect.minY + 2, width: max(0, rect.width - 10), height: 3)
        context.fill(Path(roundedRect: shine, cornerRadius: 1.5), with: .color(.white.opacity(0.35)))
    }

    /// The flag at the end of a level. It waves more once the ball is there.
    private func finish(_ rect: CGRect, _ context: GraphicsContext) {
        let pole = CGPoint(x: rect.maxX - 34, y: rect.minY - 36)
        context.fill(Path(CGRect(x: pole.x - 1.5, y: pole.y, width: 3, height: 36)), with: .color(Color(hex: 0x7C89A8)))
        let swing = run.isFinished ? 3.2 : 1.2
        let cell: CGFloat = 6
        for column in 0..<5 {
            for row in 0..<3 {
                let wave = CGFloat(sin(run.seconds * 7 - Double(column) * 0.9) * swing * Double(column) / 4)
                let square = CGRect(x: pole.x + 1.5 + CGFloat(column) * cell, y: pole.y + CGFloat(row) * cell + wave, width: cell + 0.3, height: cell + 0.3)
                context.fill(Path(square), with: .color((column + row).isMultiple(of: 2) ? Self.ink : .white))
            }
        }
        guard run.isFinished else { return }
        label("Finish!", at: CGPoint(x: rect.midX, y: rect.minY - 58), size: 20, color: Self.gold, context)
    }

    private func draw(_ piece: LessonRun.Broken, _ context: GraphicsContext) {
        let share = piece.age / LessonRun.Broken.life
        var layer = context
        layer.opacity = Double(1 - share)
        let color = piece.hurdle.map { Color(uiColor: $0.color) } ?? Color(hex: 0x52BDF0)
        let count = max(3, Int(piece.width / 24))
        let width = piece.width / CGFloat(count)
        for i in 0..<count {
            let side = CGFloat(i) - CGFloat(count - 1) / 2
            var bit = layer
            bit.translateBy(
                x: piece.x + side * width * (1 + share * 0.8),
                y: piece.y + 6 - 26 * share + 90 * share * share + (i.isMultiple(of: 2) ? 6 : -4) * share
            )
            bit.rotate(by: .degrees(Double(side) * 50 * Double(share)))
            box(CGRect(x: -width / 2 + 2, y: -6, width: width - 4, height: 12), fill: color, bit)
        }
    }

    private func draw(_ ring: LessonRun.Pulled, _ context: GraphicsContext) {
        let share = min(1, ring.age / LessonRun.Pulled.life)
        let eased = share * share
        let ball = run.balls[0]
        icon("home-ring", at: CGPoint(x: ring.x + (ball.x - ring.x) * eased, y: ring.y + (ball.y - ring.y) * eased), size: 18 - 6 * eased, context)
    }

    // MARK: Balls

    private func draw(_ ball: LessonRun.Ball, _ context: GraphicsContext) {
        let radius = LessonRun.ballRadius
        guard ball.y - radius < size.height else { return }
        if ball.bar == nil, ball.fall > 130, !ball.isOut {
            for (dx, length) in [(-7.0, 12.0), (0, 20), (7, 12)] as [(CGFloat, CGFloat)] {
                context.fill(
                    Path(roundedRect: CGRect(x: ball.x + dx - 1.5, y: ball.y - radius - 6 - length, width: 3, height: length), cornerRadius: 1.5),
                    with: .color(MenuInk.text.opacity(0.25))
                )
            }
        }
        var layer = context
        if ball.isOut { layer.opacity = 0.6 }
        layer.translateBy(x: ball.x, y: ball.y + radius)
        layer.scaleBy(x: 1 + ball.squash * 0.2, y: 1 - ball.squash * 0.24)
        let rect = CGRect(x: -radius, y: -2 * radius, width: 2 * radius, height: 2 * radius)
        let isMagnet = run.magnetLeft > 0 && ball.color == nil
        if let color = ball.color {
            layer.draw(Image(uiImage: BallStyle.image(BallStyle.playerColor(color))), in: rect)
            layer.stroke(Path(ellipseIn: rect), with: .color(MenuInk.rim), lineWidth: 2.2)
        } else {
            layer.draw(Image("menu-ball"), in: rect.insetBy(dx: -1, dy: -1))
        }
        if isMagnet {
            let pulse = CGFloat(run.seconds.truncatingRemainder(dividingBy: 0.8) / 0.8)
            layer.stroke(
                Path(ellipseIn: rect.insetBy(dx: -4 - 16 * (1 - pulse), dy: -4 - 16 * (1 - pulse))),
                with: .color(Self.danger.opacity(Double(pulse) * 0.7)), lineWidth: 2.5
            )
        }
        if let name = ball.name {
            label(name, at: CGPoint(x: ball.x, y: ball.y - radius - 11), size: 12, color: MenuInk.text, context)
        }
    }

    // MARK: Thumbs and buttons

    /// Two thumbs: the held half lights up.
    private func sides(_ context: GraphicsContext) {
        guard !slides else { return }
        let held = run.balls[0].held
        if held != 0 {
            context.fill(
                Path(CGRect(x: held < 0 ? 0 : size.width / 2, y: 0, width: size.width / 2, height: size.height)),
                with: .color(Color(hex: 0xFFD21F).opacity(0.28))
            )
        }
        context.stroke(
            Path { $0.move(to: CGPoint(x: size.width / 2, y: 12)); $0.addLine(to: CGPoint(x: size.width / 2, y: size.height - 12)) },
            with: .color(MenuInk.text.opacity(0.35)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 6])
        )
    }

    private func thumbs(_ context: GraphicsContext) {
        let held = run.balls[0].held
        let y = size.height - 24
        if slides {
            // One thumb: it moves, and the ball follows.
            let x = size.width / 2 + (run.balls[0].x - size.width / 2) * 0.6 + held * 14
            context.fill(
                Path(roundedRect: CGRect(x: size.width * 0.16, y: y - 2, width: size.width * 0.68, height: 4), cornerRadius: 2),
                with: .color(MenuInk.text.opacity(0.2))
            )
            thumb(at: CGPoint(x: x, y: y), symbol: "hand.point.up.left.fill", isDown: held != 0, context)
        } else {
            thumb(at: CGPoint(x: size.width * 0.2, y: y), symbol: "arrow.left", isDown: held < 0, context)
            thumb(at: CGPoint(x: size.width * 0.8, y: y), symbol: "arrow.right", isDown: held > 0, context)
        }
    }

    private func thumb(at place: CGPoint, symbol: String, isDown: Bool, _ context: GraphicsContext) {
        let radius: CGFloat = isDown ? 15 : 14
        if isDown {
            let pulse = CGFloat(run.seconds.truncatingRemainder(dividingBy: 0.7) / 0.7)
            circle(place, radius + 3 + 6 * pulse, .color(Color(hex: 0xFFD21F).opacity(0.8 * Double(1 - pulse) + 0.2)), context)
        }
        var layer = context
        if !isDown { layer.opacity = 0.55 }
        circle(place, radius, .color(Color(hex: isDown ? 0xB87700 : 0x8FA3C0)), layer)
        circle(place, radius - 2.4, .color(isDown ? Color(hex: 0xFFD21F) : .white), layer)
        layer.draw(Text(Image(systemName: symbol)).font(.system(size: 13, weight: .black)).foregroundStyle(Self.ink), at: place)
    }

    private func key(_ fill: Color, _ context: GraphicsContext) -> CGPoint {
        let isDown = run.tapAge < 0.18
        let place = CGPoint(x: 32, y: size.height - 34 + (isDown ? 4 : 0))
        circle(CGPoint(x: place.x, y: size.height - 29), 23, .color(fill), context)
        circle(CGPoint(x: place.x, y: size.height - 29), 23, .color(Color(hex: 0x4A5A80).opacity(0.5)), context)
        circle(place, 23, .color(MenuInk.rim), context)
        circle(place, 20.5, .color(fill), context)
        return place
    }

    private func burstKey(_ context: GraphicsContext) {
        let isFull = run.charge >= LessonRun.burstCost
        if isFull {
            let pulse = CGFloat(run.seconds.truncatingRemainder(dividingBy: 0.8) / 0.8)
            circle(CGPoint(x: 32, y: size.height - 34), 23 + 12 * pulse, .color(Color(hex: 0xFF9E14).opacity(0.6 * Double(1 - pulse))), context)
        }
        let place = key(.white, context)
        // Orange rises as the rings come in.
        let share = CGFloat(run.charge) / CGFloat(LessonRun.burstCost)
        var full = context
        full.clip(to: Path(ellipseIn: CGRect(x: place.x - 20.5, y: place.y - 20.5, width: 41, height: 41)))
        full.fill(Path(CGRect(x: place.x - 21, y: place.y + 20.5 - 41 * share, width: 42, height: 42)), with: .color(Color(hex: 0xFF9E14)))
        icon("menu-burst", at: place, size: 27, context)
        label("\(run.charge)/\(LessonRun.burstCost)", at: CGPoint(x: 32, y: size.height - 68), size: 12, color: MenuInk.text, context)
    }

    private func doubleKey(_ context: GraphicsContext) {
        let place = key(run.isDouble ? Color(hex: 0xFFD21F) : .white, context)
        context.draw(Text("2×").font(.gameDisplay(16)).foregroundStyle(Self.ink), at: place)
        guard run.isDouble else { return }
        // Everything goes by faster.
        for i in 0..<6 {
            let x = CGFloat(i * 61 % 300) / 300 * size.width
            let y = size.height - CGFloat((run.seconds * 150 + Double(i) * 47).truncatingRemainder(dividingBy: Double(size.height + 30)))
            context.fill(Path(roundedRect: CGRect(x: x, y: y, width: 2.5, height: 22), cornerRadius: 1.2), with: .color(.white.opacity(0.7)))
        }
    }

    /// A pickup's seconds, counting down.
    private func badge(_ context: GraphicsContext) {
        let (left, name): (CGFloat, String) = run.magnetLeft > 0 ? (run.magnetLeft, "menu-magnet") : (run.slowLeft, "menu-slow")
        guard left > 0 else { return }
        let place = CGPoint(x: size.width - 30, y: 30)
        circle(place, 19, .color(.white), context)
        context.stroke(
            Path { $0.addArc(center: place, radius: 19, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * Double(left / 10)), clockwise: false) },
            with: .color(Color(hex: 0x17A2E6)), style: StrokeStyle(lineWidth: 4, lineCap: .round)
        )
        icon(name, at: place, size: 22, context)
        label("\(Int(left.rounded(.up)))", at: CGPoint(x: place.x - 34, y: place.y), size: 16, color: MenuInk.text, context)
    }

    private func bank(_ context: GraphicsContext) {
        let place = CGPoint(x: size.width - 50, y: 24)
        context.fill(Path(roundedRect: CGRect(x: place.x - 34, y: place.y - 14, width: 74, height: 28), cornerRadius: 14), with: .color(.white))
        icon("home-ring", at: CGPoint(x: place.x - 18, y: place.y), size: 18, context)
        label("\(120 + run.ringsTaken)", at: CGPoint(x: place.x + 12, y: place.y), size: 15, color: MenuInk.text, context)
    }

    // MARK: Pieces

    private func burstWave(_ context: GraphicsContext, _ at: CGPoint, _ age: CGFloat) {
        guard age < 0.6 else { return }
        let share = age / 0.6
        context.stroke(
            Path(ellipseIn: CGRect(x: at.x, y: at.y, width: 0, height: 0).insetBy(dx: -260 * share, dy: -260 * share)),
            with: .color(Color(hex: 0xFF9E14).opacity(Double(1 - share))), lineWidth: 12 * (1 - share) + 1
        )
    }

    private func draw(_ popup: LessonRun.Popup, _ context: GraphicsContext) {
        let share = popup.age / LessonRun.Popup.life
        var layer = context
        layer.opacity = Double(min(1, (1 - share) * 2.5))
        // Springs in, then drifts up.
        let scale = popup.age < 0.1 ? 0.5 + 7 * popup.age : max(1, 1.2 - (popup.age - 0.1) * 2)
        layer.translateBy(x: popup.x, y: popup.y - 16 * share)
        layer.scaleBy(x: scale, y: scale)
        let color: Color = switch popup.tone {
        case .plain: MenuInk.text
        case .good: Self.green
        case .gold: Self.gold
        case .danger: Self.danger
        }
        label(popup.text, at: .zero, size: popup.size, color: color, layer)
    }

    /// Words with a white edge, so they read over bars.
    private func label(_ text: String, at place: CGPoint, size: CGFloat, color: Color, _ context: GraphicsContext) {
        func words(_ color: Color) -> GraphicsContext.ResolvedText {
            context.resolve(Text(text).font(.gameDisplay(size)).foregroundStyle(color))
        }
        let box = CGSize(width: 400, height: 200)
        let edge = words(.white)
        let face = words(color)
        let measured = face.measure(in: box)
        let rect = CGRect(x: place.x - measured.width / 2, y: place.y - measured.height / 2, width: measured.width + 1, height: measured.height)
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4
            context.draw(edge, in: rect.offsetBy(dx: 1.6 * cos(angle), dy: 1.6 * sin(angle)))
        }
        context.draw(face, in: rect)
    }

    private func icon(_ name: String, at place: CGPoint, size: CGFloat, _ context: GraphicsContext) {
        let image = context.resolve(Image(name))
        let scale = size / max(image.size.width, image.size.height)
        let shown = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        context.draw(image, in: CGRect(x: place.x - shown.width / 2, y: place.y - shown.height / 2, width: shown.width, height: shown.height))
    }

    private func circle(_ place: CGPoint, _ radius: CGFloat, _ fill: GraphicsContext.Shading, _ context: GraphicsContext) {
        context.fill(Path(ellipseIn: CGRect(x: place.x - radius, y: place.y - radius, width: 2 * radius, height: 2 * radius)), with: fill)
    }
}
