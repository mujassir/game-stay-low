import SwiftUI

/// A one-shot confetti burst: two cannons at the bottom corners fire up and inward,
/// the pieces flutter and fall, and it's gone after a few seconds.
struct ConfettiBurst: View {
    var colors: [Color]

    @Environment(\.graphics) private var graphics

    private static let duration: TimeInterval = 4.2
    private static let gravity: CGFloat = 900

    @State private var start = Date()
    @State private var pieces: [Piece] = []

    private struct Piece {
        let fromLeft: Bool
        let delay: Double
        let vx: CGFloat
        let vy: CGFloat
        let spin: Double
        let flutter: Double
        let phase: Double
        let size: CGSize
        let color: Color
        let round: Bool
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: graphics.confettiInterval)) { context in
            let t = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                for piece in pieces {
                    draw(piece, at: t, in: &canvas, size: size)
                }
            }
            .opacity(t > Self.duration - 0.6 ? max(0, (Self.duration - t) / 0.6) : 1)
        }
        .onAppear {
            start = Date()
            pieces = (0..<110).map { i in Self.makePiece(i, colors: colors) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func makePiece(_ i: Int, colors: [Color]) -> Piece {
        let fromLeft = i % 2 == 0
        let speed = CGFloat.random(in: 1500...2150)
        // Up and inward, spread over about 35°.
        let angle = Double.random(in: 58...80) * .pi / 180
        let vx = CGFloat(cos(angle)) * speed * (fromLeft ? 1 : -1)
        let vy = -CGFloat(sin(angle)) * speed
        return Piece(
            fromLeft: fromLeft,
            delay: Double(i / 2) * 0.006 + (i % 5 == 0 ? 0.25 : 0),
            vx: vx,
            vy: vy,
            spin: Double.random(in: -9...9),
            flutter: Double.random(in: 7...13),
            phase: Double.random(in: 0...(2 * .pi)),
            size: CGSize(width: CGFloat.random(in: 7...11), height: CGFloat.random(in: 10...16)),
            color: colors[i % colors.count],
            round: i % 7 == 0
        )
    }

    private func draw(_ piece: Piece, at time: TimeInterval, in canvas: inout GraphicsContext, size: CGSize) {
        let t = CGFloat(time - piece.delay)
        guard t > 0 else { return }
        // Air drag eases the launch; pieces then drift down at a gentle pace.
        let drag: CGFloat = 2.2
        let decay = (1 - exp(-drag * t)) / drag
        let x = (piece.fromLeft ? -10 : size.width + 10) + piece.vx * decay
        let fall = Self.gravity * 0.22
        let y = size.height + 10 + piece.vy * decay + fall * t * t * 0.5 / (1 + 0.35 * t)
            + CGFloat(sin(Double(t) * piece.flutter * 0.5 + piece.phase)) * 6
        guard y < size.height + 40 else { return }

        var ctx = canvas
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: .radians(piece.spin * Double(t) + piece.phase))
        // Turning over in the air: the width flips through zero.
        let turn = CGFloat(cos(Double(t) * piece.flutter + piece.phase))
        ctx.scaleBy(x: max(0.15, abs(turn)), y: 1)
        let rect = CGRect(
            x: -piece.size.width / 2, y: -piece.size.height / 2,
            width: piece.size.width, height: piece.round ? piece.size.width : piece.size.height
        )
        let shape = piece.round ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 2)
        ctx.fill(shape, with: .color(piece.color.opacity(turn < 0 ? 0.8 : 1)))
    }
}
