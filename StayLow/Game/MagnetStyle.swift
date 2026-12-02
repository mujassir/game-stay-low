import SwiftUI
import SpriteKit
import UIKit

/// Classic horseshoe magnet glyph for pickups + HUD timer.
enum MagnetStyle {
    static let red = UIColor(red: 0.90, green: 0.18, blue: 0.20, alpha: 1)
    static let blue = UIColor(red: 0.18, green: 0.42, blue: 0.92, alpha: 1)
    static let body = UIColor(red: 0.72, green: 0.74, blue: 0.78, alpha: 1)
    static let bodyDark = UIColor(red: 0.48, green: 0.50, blue: 0.54, alpha: 1)

    static func makeImage(side: CGFloat, scale: CGFloat = UIScreen.main.scale) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = scale
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { ctx in
            let c = ctx.cgContext
            let s = side
            // Drawn opening down, then turned to open to the right.
            c.translateBy(x: s / 2, y: s / 2)
            c.rotate(by: -.pi / 2)
            c.translateBy(x: -s / 2, y: -s / 2)
            let stroke = s * 0.22
            let inset = s * 0.12
            let outer = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)

            // Outer U path
            let path = CGMutablePath()
            let left = outer.minX + stroke * 0.5
            let right = outer.maxX - stroke * 0.5
            let top = outer.minY + stroke * 0.5
            let bottom = outer.maxY - stroke * 0.15
            let midY = top + (bottom - top) * 0.55

            path.move(to: CGPoint(x: left, y: bottom))
            path.addLine(to: CGPoint(x: left, y: midY))
            path.addArc(
                center: CGPoint(x: (left + right) * 0.5, y: midY),
                radius: (right - left) * 0.5,
                startAngle: .pi,
                endAngle: 0,
                clockwise: false
            )
            path.addLine(to: CGPoint(x: right, y: bottom))

            c.setStrokeColor(body.cgColor)
            c.setLineWidth(stroke)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.addPath(path)
            c.strokePath()

            // Slight darker rim for depth
            c.setStrokeColor(bodyDark.withAlphaComponent(0.35).cgColor)
            c.setLineWidth(stroke * 0.35)
            c.addPath(path)
            c.strokePath()

            // Pole tips — red (N) left, blue (S) right
            let tipH = s * 0.22
            let tipW = stroke * 0.92
            let tipY = bottom - tipH * 0.15

            let leftTip = CGRect(x: left - tipW * 0.5, y: tipY - tipH, width: tipW, height: tipH)
            let rightTip = CGRect(x: right - tipW * 0.5, y: tipY - tipH, width: tipW, height: tipH)

            let leftPath = UIBezierPath(roundedRect: leftTip, cornerRadius: tipW * 0.22)
            red.setFill()
            leftPath.fill()

            let rightPath = UIBezierPath(roundedRect: rightTip, cornerRadius: tipW * 0.22)
            blue.setFill()
            rightPath.fill()

            // Tiny highlight on tips
            UIColor.white.withAlphaComponent(0.35).setFill()
            UIBezierPath(
                roundedRect: CGRect(
                    x: leftTip.minX + tipW * 0.18,
                    y: leftTip.minY + tipH * 0.12,
                    width: tipW * 0.28,
                    height: tipH * 0.35
                ),
                cornerRadius: 2
            ).fill()
            UIBezierPath(
                roundedRect: CGRect(
                    x: rightTip.minX + tipW * 0.18,
                    y: rightTip.minY + tipH * 0.12,
                    width: tipW * 0.28,
                    height: tipH * 0.35
                ),
                cornerRadius: 2
            ).fill()
        }
    }

    static func makeTexture(side: CGFloat = 64) -> SKTexture {
        let texture = SKTexture(image: makeImage(side: side))
        texture.filteringMode = .linear
        return texture
    }

    private static var cachedTexture: SKTexture?

    static func gameTexture() -> SKTexture {
        if let cachedTexture { return cachedTexture }
        let texture = makeTexture(side: 72)
        cachedTexture = texture
        return texture
    }

    struct Icon: View {
        var size: CGFloat = 18

        var body: some View {
            Image(uiImage: MagnetStyle.makeImage(side: size, scale: UIScreen.main.scale))
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        }
    }
}
