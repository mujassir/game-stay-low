import SwiftUI
import SpriteKit
import UIKit

/// Shared gold ring — HUD icon, popups and in-game collectibles use the same shaded drawing.
enum RingStyle {
    static let gold = Color(red: 1.0, green: 0.84, blue: 0.18)
    static let goldUI = UIColor(red: 1.0, green: 0.84, blue: 0.18, alpha: 1)
    static let hudSize: CGFloat = 14
    /// On-bar ring outer diameter (points).
    static let gameSize: CGFloat = 16

    /// Band thickness as a share of the outer diameter.
    private static let bandRatio: CGFloat = 0.25
    private static let rimUI = UIColor(red: 0.66, green: 0.40, blue: 0.02, alpha: 1)

    /// Shaded gold band: dark rim, light-to-deep gradient, and a highlight at the upper left.
    static func makeImage(side: CGFloat, scale: CGFloat = UIScreen.main.scale) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let cg = context.cgContext
            let bounds = CGRect(x: 0, y: 0, width: side, height: side)
            let band = side * bandRatio
            let rim = side * 0.045

            func annulus(outerInset: CGFloat, innerInset: CGFloat) -> UIBezierPath {
                let path = UIBezierPath(ovalIn: bounds.insetBy(dx: outerInset, dy: outerInset))
                path.append(UIBezierPath(ovalIn: bounds.insetBy(dx: innerInset, dy: innerInset)))
                path.usesEvenOddFillRule = true
                return path
            }

            rimUI.setFill()
            annulus(outerInset: 0, innerInset: band).fill()

            cg.saveGState()
            annulus(outerInset: rim, innerInset: band - rim).addClip()
            let colors = [
                UIColor(red: 1.0, green: 0.96, blue: 0.56, alpha: 1).cgColor,
                goldUI.cgColor,
                UIColor(red: 0.95, green: 0.62, blue: 0.04, alpha: 1).cgColor
            ]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors as CFArray,
                locations: [0, 0.5, 1]
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: side * 0.2, y: 0),
                    end: CGPoint(x: side * 0.8, y: side),
                    options: []
                )
            }
            cg.restoreGState()

            let highlight = UIBezierPath(
                arcCenter: CGPoint(x: side / 2, y: side / 2),
                radius: (side - band) / 2,
                startAngle: .pi * 1.05,
                endAngle: .pi * 1.50,
                clockwise: true
            )
            highlight.lineWidth = band * 0.28
            highlight.lineCapStyle = .round
            UIColor.white.withAlphaComponent(0.9).setStroke()
            highlight.stroke()
        }
    }

    private static var cachedTexture: SKTexture?

    static func gameTexture() -> SKTexture {
        if let cachedTexture { return cachedTexture }
        let texture = SKTexture(image: makeImage(side: 48))
        texture.filteringMode = .linear
        cachedTexture = texture
        return texture
    }

    struct Icon: View {
        var size: CGFloat = RingStyle.hudSize

        private static let image = RingStyle.makeImage(side: 48)

        var body: some View {
            Image(uiImage: Self.image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        }
    }
}
