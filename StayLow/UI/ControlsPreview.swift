import SwiftUI
import UIKit

/// A small looping picture of the chosen controls, shown under the Controls choice in Settings.
/// Two thumbs: one thumb holds each half and the ball rolls that way.
/// One thumb: a thumb slides (in the thumb strip, or over the whole field) and the ball follows.
struct ControlsPreview: View {
    /// A picture of the playfield: always by day, like the ones in How to Play.
    private let theme = AppTheme.menuDay
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.graphics) private var graphics

    let style: ControlStyle
    let slideArea: SlideArea
    let buttonsOnRight: Bool

    /// Drawn in a 360×150 canvas, scaled to the row's width.
    private static let canvas = CGSize(width: 360, height: 150)
    private static let loop: TimeInterval = 2.4

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / Self.canvas.width
            TimelineView(.animation(minimumInterval: graphics.pictureInterval, paused: reduceMotion)) { context in
                let t = reduceMotion ? 0.2 : phase(context.date)
                scene(t)
                    .frame(width: Self.canvas.width, height: Self.canvas.height)
                    .scaleEffect(scale, anchor: .topLeading)
            }
        }
        .aspectRatio(Self.canvas.width / Self.canvas.height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch style {
        case .tapSides: return "Hold the left or right half of the screen to roll the ball that way."
        case .slide: return "Slide one thumb left or right and the ball follows."
        }
    }

    private func phase(_ date: Date) -> Double {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.loop) / Self.loop
    }

    // MARK: - Scenes

    @ViewBuilder
    private func scene(_ t: Double) -> some View {
        let field = PlayfieldTheme.resolve(isLight: theme.isLight)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack(alignment: .topLeading) {
            Color(uiColor: field.background)
            switch style {
            case .tapSides: twoThumbs(t, field: field)
            case .slide: oneThumb(t, field: field)
            }
            Color(uiColor: field.danger).frame(height: 7)
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(border, lineWidth: 4) }
    }

    private var border: Color { theme.isLight ? theme.game.text : theme.game.keyEdge }

    private func twoThumbs(_ t: Double, field: PlayfieldTheme) -> some View {
        // Hold left, cross over to the right, hold, then back to the left as the loop restarts.
        let right: Double = t < 0.75
            ? ease((t - 0.42) / 0.12)
            : 1 - ease((t - 0.92) / 0.08)
        let left = 1 - right
        let accent = theme.game.accent
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                accent.opacity(0.24 * left)
                accent.opacity(0.24 * right)
            }
            Capsule()
                .fill(Color(uiColor: field.ink).opacity(0.18))
                .frame(width: 2, height: 100)
                .position(x: 180, y: 76)
            bar(field, y: 92)
            ball(x: 110 + 140 * right, y: 74)
            arrow(left: true, opacity: left).position(x: 74, y: 74)
            arrow(left: false, opacity: right).position(x: 286, y: 74)
            ThumbTouch(pressed: left, lean: .degrees(32), ink: theme.game.text, isLight: theme.isLight, accent: accent)
                .position(x: 66, y: 118 + ThumbTouch.tipToCenter)
            ThumbTouch(pressed: right, lean: .degrees(-32), ink: theme.game.text, isLight: theme.isLight, accent: accent)
                .position(x: 294, y: 118 + ThumbTouch.tipToCenter)
        }
    }

    private func oneThumb(_ t: Double, field: PlayfieldTheme) -> some View {
        let strip = slideArea == .thumbStrip
        let stripTop: CGFloat = 98
        let thumbY: CGFloat = strip ? stripTop + 20 : 118
        let barY: CGFloat = strip ? 62 : 72
        let u = bounce(t)
        let follow = bounce((t - 0.04 + 1).truncatingRemainder(dividingBy: 1))
        let thumbX = 120 + 120 * u
        let goingRight = t < 0.5
        // Strip: side by side at the player's end. Whole screen: stacked on the right, as in a run.
        let buttons: [CGPoint] = strip
            ? (buttonsOnRight ? [302, 330] : [30, 58]).map { CGPoint(x: $0, y: stripTop + 20) }
            : [CGPoint(x: 330, y: 100), CGPoint(x: 330, y: 127)]
        return ZStack(alignment: .topLeading) {
            if strip {
                theme.game.keyEdge.opacity(theme.isLight ? 0.45 : 0.6)
                    .frame(height: Self.canvas.height - stripTop)
                    .offset(y: stripTop)
                Color(uiColor: field.ink).opacity(0.12)
                    .frame(height: 1.5)
                    .offset(y: stripTop)
            }
            Capsule()
                .fill(Color(uiColor: field.ink).opacity(0.15))
                .frame(width: 200, height: 2)
                .position(x: 180, y: thumbY)
            ForEach(buttons.indices, id: \.self) { i in
                Circle()
                    .fill(theme.game.key)
                    .overlay { Circle().strokeBorder(theme.game.keyEdge, lineWidth: 2) }
                    .frame(width: 22, height: 22)
                    .position(buttons[i])
            }
            bar(field, y: barY)
            ball(x: 110 + 140 * follow, y: barY - 18)
            arrow(left: !goingRight, opacity: 0.9)
                .position(x: thumbX + (goingRight ? 26 : -26), y: thumbY)
            ThumbTouch(pressed: 1, lean: .degrees(-28), ink: theme.game.text, isLight: theme.isLight, accent: theme.game.accent)
                .position(x: thumbX, y: thumbY + ThumbTouch.tipToCenter)
        }
    }

    // MARK: - Pieces

    private func bar(_ field: PlayfieldTheme, y: CGFloat) -> some View {
        let ink = Color(uiColor: field.ink)
        return Capsule()
            .fill(ink)
            .frame(width: 230, height: 12)
            .background { Capsule().fill(ink.opacity(0.15)).offset(y: 4) }
            .position(x: 180, y: y)
    }

    private func ball(x: CGFloat, y: CGFloat) -> some View {
        Image(uiImage: BallStyle.image(BallStyle.orange))
            .resizable()
            .interpolation(.high)
            .frame(width: 22, height: 22)
            .position(x: x, y: y)
    }

    private func arrow(left: Bool, opacity: Double) -> some View {
        Image(systemName: left ? "arrow.left" : "arrow.right")
            .font(.system(size: 15, weight: .black))
            .foregroundStyle(theme.game.accentInk.opacity(opacity))
    }

    /// Eases 0…1, clamped.
    private func ease(_ x: Double) -> Double {
        let c = min(max(x, 0), 1)
        return 0.5 - 0.5 * cos(.pi * c)
    }

    /// 0 → 1 → 0 over one loop.
    private func bounce(_ t: Double) -> Double {
        t < 0.5 ? ease(t * 2) : 1 - ease((t - 0.5) * 2)
    }
}

/// A thumb seen from above, pressing at its tip, with a touch ripple when pressed.
private struct ThumbTouch: View {
    let pressed: Double
    let lean: Angle
    let ink: Color
    let isLight: Bool
    let accent: Color

    private static let size = CGSize(width: 40, height: 120)
    /// Where the pad touches the screen, from the top of the view.
    private static let tipY: CGFloat = 18
    /// Add to the touch point's y to get the view's center.
    static let tipToCenter: CGFloat = size.height / 2 - tipY

    var body: some View {
        let mark = isLight ? Color.white : Color.black
        ZStack(alignment: .top) {
            Circle()
                .fill(accent.opacity(0.47 * pressed))
                .frame(width: 32 + 8 * pressed, height: 32 + 8 * pressed)
                .position(x: Self.size.width / 2, y: Self.tipY)
            ZStack(alignment: .top) {
                ThumbShape()
                    .fill(ink)
                // Nail near the tip.
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(mark.opacity(0.32))
                    .frame(width: 18, height: 19)
                    .offset(y: 5)
                // Knuckle crease.
                Capsule()
                    .fill(mark.opacity(0.3))
                    .frame(width: 18, height: 1.8)
                    .offset(y: 50)
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .scaleEffect(1 - 0.05 * pressed, anchor: UnitPoint(x: 0.5, y: Self.tipY / Self.size.height))
            .opacity(0.32 + 0.63 * pressed)
            .rotationEffect(lean, anchor: UnitPoint(x: 0.5, y: Self.tipY / Self.size.height))
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .allowsHitTesting(false)
    }
}

/// A broad rounded tip widening toward the base, pointing up.
private struct ThumbShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let tipRadius: CGFloat = 15
        let tipCenterY: CGFloat = rect.minY + 17
        var p = Path()
        p.addArc(center: CGPoint(x: cx, y: tipCenterY), radius: tipRadius,
                 startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: cx + 16, y: tipCenterY + 18))
        p.addLine(to: CGPoint(x: cx + 18.5, y: tipCenterY + 50))
        p.addLine(to: CGPoint(x: cx + 20, y: rect.maxY))
        p.addLine(to: CGPoint(x: cx - 20, y: rect.maxY))
        p.addLine(to: CGPoint(x: cx - 18.5, y: tipCenterY + 50))
        p.addLine(to: CGPoint(x: cx - 16, y: tipCenterY + 18))
        p.closeSubpath()
        return p
    }
}
