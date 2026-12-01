import SwiftUI
import SpriteKit
import UIKit

/// Special gift: Slowdown — solid cyan badge with a white tortoise (readable at ~22–28pt).
enum SlowdownStyle {
    static let cyan = UIColor(red: 0.10, green: 0.85, blue: 0.92, alpha: 1)
    static let cyanDeep = UIColor(red: 0.02, green: 0.55, blue: 0.62, alpha: 1)
    static let ink = UIColor(red: 0.05, green: 0.18, blue: 0.22, alpha: 1)
    static let cream = UIColor(red: 1.0, green: 0.98, blue: 0.94, alpha: 1)

    static func makeImage(side: CGFloat, scale: CGFloat = UIScreen.main.scale) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = scale
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { ctx in
            let s = side
            let c = ctx.cgContext

            // Solid circular badge — full opacity so it pops on light and dark playfields.
            let inset = s * 0.04
            let badge = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
            c.setFillColor(cyan.cgColor)
            c.fillEllipse(in: badge)
            c.setStrokeColor(cyanDeep.cgColor)
            c.setLineWidth(max(1.5, s * 0.07))
            c.strokeEllipse(in: badge.insetBy(dx: s * 0.02, dy: s * 0.02))

            // Tortoise body / shell (cream on cyan)
            let shellRect = CGRect(x: s * 0.20, y: s * 0.30, width: s * 0.50, height: s * 0.36)
            c.setFillColor(cream.cgColor)
            c.fillEllipse(in: shellRect)
            c.setStrokeColor(ink.cgColor)
            c.setLineWidth(max(1.0, s * 0.035))
            c.strokeEllipse(in: shellRect)

            // Shell plate cross
            c.setStrokeColor(ink.withAlphaComponent(0.55).cgColor)
            c.setLineWidth(max(1.0, s * 0.03))
            c.move(to: CGPoint(x: shellRect.midX, y: shellRect.minY + s * 0.05))
            c.addLine(to: CGPoint(x: shellRect.midX, y: shellRect.maxY - s * 0.05))
            c.strokePath()
            c.move(to: CGPoint(x: shellRect.minX + s * 0.08, y: shellRect.midY))
            c.addLine(to: CGPoint(x: shellRect.maxX - s * 0.08, y: shellRect.midY))
            c.strokePath()

            // Head
            let head = CGRect(x: s * 0.62, y: s * 0.34, width: s * 0.18, height: s * 0.16)
            c.setFillColor(cream.cgColor)
            c.fillEllipse(in: head)
            c.setStrokeColor(ink.cgColor)
            c.setLineWidth(max(1.0, s * 0.03))
            c.strokeEllipse(in: head)
            // Eye
            c.setFillColor(ink.cgColor)
            c.fillEllipse(in: CGRect(x: s * 0.72, y: s * 0.38, width: s * 0.045, height: s * 0.045))

            // Feet
            c.setFillColor(cream.cgColor)
            c.setStrokeColor(ink.cgColor)
            c.setLineWidth(max(0.8, s * 0.025))
            let footW = s * 0.10
            let footH = s * 0.08
            for fx in [CGFloat(0.24), 0.38, 0.50] {
                let foot = CGRect(x: s * fx, y: s * 0.58, width: footW, height: footH)
                c.fillEllipse(in: foot)
                c.strokeEllipse(in: foot)
            }

            // Reverse chevrons (slow) — dark ink on cyan
            c.setStrokeColor(ink.cgColor)
            c.setLineWidth(max(1.5, s * 0.045))
            c.setLineCap(.round)
            c.setLineJoin(.round)
            for i in 0..<2 {
                let x = s * (0.14 - CGFloat(i) * 0.055)
                c.move(to: CGPoint(x: x + s * 0.07, y: s * 0.38))
                c.addLine(to: CGPoint(x: x, y: s * 0.48))
                c.addLine(to: CGPoint(x: x + s * 0.07, y: s * 0.58))
                c.strokePath()
            }
        }
    }

    static func makeTexture(side: CGFloat = 96) -> SKTexture {
        let texture = SKTexture(image: makeImage(side: side))
        texture.filteringMode = .linear
        return texture
    }

    private static var cachedTexture: SKTexture?

    static func gameTexture() -> SKTexture {
        // Always rebuild so icon tweaks show up immediately after reinstall.
        let texture = makeTexture(side: 96)
        cachedTexture = texture
        return texture
    }

    struct Icon: View {
        var size: CGFloat = 18

        var body: some View {
            Image(uiImage: SlowdownStyle.makeImage(side: max(36, size * 2), scale: UIScreen.main.scale))
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        }
    }
}
