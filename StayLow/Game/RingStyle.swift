import SwiftUI
import SpriteKit
import UIKit

/// Shared gold ring glyph — HUD icon and in-game collectibles share color/proportions.
enum RingStyle {
    static let gold = Color(red: 1.0, green: 0.84, blue: 0.18)
    static let goldUI = UIColor(red: 1.0, green: 0.84, blue: 0.18, alpha: 1)
    static let hudSize: CGFloat = 12
    static let hudLineWidth: CGFloat = 2.4
    /// On-bar ring outer diameter (points). Same stroke/size ratio as the HUD icon.
    static let gameSize: CGFloat = 16

    static func lineWidth(for size: CGFloat) -> CGFloat {
        size * (hudLineWidth / hudSize)
    }

    struct Icon: View {
        var size: CGFloat = RingStyle.hudSize

        var body: some View {
            Circle()
                .strokeBorder(RingStyle.gold, lineWidth: RingStyle.lineWidth(for: size))
                .frame(width: size, height: size)
        }
    }

    /// True circle ring texture (Core Graphics — avoids ImageRenderer squircle bugs).
    static func makeTexture(side: CGFloat = gameSize) -> SKTexture {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = UIScreen.main.scale
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        let image = renderer.image { _ in
            let lw = lineWidth(for: side)
            // Inset by half stroke so the full ring sits inside the bitmap (strokeBorder-style).
            let inset = lw * 0.5
            let rect = CGRect(x: inset, y: inset, width: side - lw, height: side - lw)
            let path = UIBezierPath(ovalIn: rect)
            goldUI.setStroke()
            path.lineWidth = lw
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }

    private static var cachedGameTexture: SKTexture?
    private static var cachedGameTextureSide: CGFloat = 0

    static func gameTexture() -> SKTexture {
        if let cachedGameTexture, cachedGameTextureSide == gameSize {
            return cachedGameTexture
        }
        let texture = makeTexture(side: gameSize)
        cachedGameTexture = texture
        cachedGameTextureSide = gameSize
        return texture
    }
}
