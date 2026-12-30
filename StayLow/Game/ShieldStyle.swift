import SpriteKit
import SwiftUI
import UIKit

/// The Life and Shield pickups, and the bubble a Shield puts around the ball.
enum ShieldStyle {
    static let green = UIColor(red: 0.18, green: 0.77, blue: 0.35, alpha: 1)
    static let edge = UIColor(red: 0.07, green: 0.44, blue: 0.18, alpha: 1)

    /// The player's own ball with a plus: one more of it.
    static let lifeTexture = texture { side in
        BallStyle.image(BallStyle.orange).draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        let plus = UIBezierPath()
        plus.move(to: CGPoint(x: side * 0.5, y: side * 0.28))
        plus.addLine(to: CGPoint(x: side * 0.5, y: side * 0.72))
        plus.move(to: CGPoint(x: side * 0.28, y: side * 0.5))
        plus.addLine(to: CGPoint(x: side * 0.72, y: side * 0.5))
        stroke(plus, UIColor(red: 0.45, green: 0.20, blue: 0, alpha: 1), side * 0.27)
        stroke(plus, .white, side * 0.16)
    }

    static let bubbleTexture = texture(drawBubble)
    static let shieldTexture = SKTexture(image: shieldImage)

    /// A shield badge inside the bubble it puts around the ball.
    static let shieldImage = image { side in
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * side, y: y * side) }
        drawBubble(side)
        let badge = UIBezierPath()
        badge.move(to: at(0.5, 0.19))
        badge.addLine(to: at(0.75, 0.28))
        badge.addLine(to: at(0.75, 0.47))
        badge.addCurve(to: at(0.5, 0.81), controlPoint1: at(0.75, 0.64), controlPoint2: at(0.64, 0.75))
        badge.addCurve(to: at(0.25, 0.47), controlPoint1: at(0.36, 0.75), controlPoint2: at(0.25, 0.64))
        badge.addLine(to: at(0.25, 0.28))
        badge.close()
        green.setFill()
        badge.fill()
        stroke(badge, edge, side * 0.06)
        let check = UIBezierPath()
        check.move(to: at(0.38, 0.49))
        check.addLine(to: at(0.47, 0.58))
        check.addLine(to: at(0.63, 0.40))
        stroke(check, .white, side * 0.08)
    }

    struct Icon: View {
        var size: CGFloat = 22

        var body: some View {
            Image(uiImage: ShieldStyle.shieldImage)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        }
    }

    private static func drawBubble(_ side: CGFloat) {
        let rim = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: side * 0.035, dy: side * 0.035))
        UIColor(red: 0.27, green: 0.88, blue: 0.48, alpha: 0.25).setFill()
        rim.fill()
        stroke(rim, UIColor(red: 0.12, green: 0.66, blue: 0.29, alpha: 1), side * 0.055)
        let shine = UIBezierPath(
            arcCenter: CGPoint(x: side / 2, y: side / 2), radius: side * 0.37,
            startAngle: 195 * .pi / 180, endAngle: 255 * .pi / 180, clockwise: true
        )
        stroke(shine, UIColor.white.withAlphaComponent(0.9), side * 0.05)
    }

    private static func stroke(_ path: UIBezierPath, _ color: UIColor, _ width: CGFloat) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color.setStroke()
        path.stroke()
    }

    private static func image(_ draw: (CGFloat) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = 4
        let side: CGFloat = 40
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in draw(side) }
    }

    private static func texture(_ draw: (CGFloat) -> Void) -> SKTexture {
        let texture = SKTexture(image: image(draw))
        texture.filteringMode = .linear
        return texture
    }
}
