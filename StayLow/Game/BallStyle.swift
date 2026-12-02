import SpriteKit
import UIKit

/// Glossy shaded play ball: dark rim, light-to-deep body, and a highlight at the upper left.
enum BallStyle {
    private static var cache: [UIColor: SKTexture] = [:]

    /// One texture per zone colour, drawn once.
    static func texture(_ color: UIColor) -> SKTexture {
        if let cached = cache[color] { return cached }
        let texture = SKTexture(image: makeImage(color: color, side: 32))
        texture.filteringMode = .linear
        cache[color] = texture
        return texture
    }

    private static var images: [UIColor: UIImage] = [:]

    /// The same ball for SwiftUI drawings.
    static func image(_ color: UIColor) -> UIImage {
        if let cached = images[color] { return cached }
        let image = makeImage(color: color, side: 32)
        images[color] = image
        return image
    }

    private static func makeImage(color: UIColor, side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = 4
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let cg = context.cgContext
            let bounds = CGRect(x: 0, y: 0, width: side, height: side)
            let rim = side * 0.06

            color.mixed(with: .black, 0.45).setFill()
            UIBezierPath(ovalIn: bounds).fill()

            cg.saveGState()
            UIBezierPath(ovalIn: bounds.insetBy(dx: rim, dy: rim)).addClip()
            let colors = [
                color.mixed(with: .white, 0.5).cgColor,
                color.cgColor,
                color.mixed(with: .black, 0.28).cgColor
            ]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors as CFArray,
                locations: [0, 0.5, 1]
            ) {
                cg.drawRadialGradient(
                    gradient,
                    startCenter: CGPoint(x: side * 0.36, y: side * 0.32),
                    startRadius: 0,
                    endCenter: CGPoint(x: side * 0.45, y: side * 0.45),
                    endRadius: side * 0.6,
                    options: .drawsAfterEndLocation
                )
            }
            cg.restoreGState()

            // Soft gloss, then a small bright glint.
            UIColor.white.withAlphaComponent(0.55).setFill()
            UIBezierPath(ovalIn: CGRect(x: side * 0.22, y: side * 0.15, width: side * 0.34, height: side * 0.23)).fill()
            UIColor.white.withAlphaComponent(0.95).setFill()
            UIBezierPath(ovalIn: CGRect(x: side * 0.28, y: side * 0.19, width: side * 0.15, height: side * 0.12)).fill()
        }
    }
}

private extension UIColor {
    func mixed(with other: UIColor, _ amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * amount }
        return UIColor(red: mix(r1, r2), green: mix(g1, g2), blue: mix(b1, b2), alpha: 1)
    }
}
