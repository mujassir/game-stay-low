import SpriteKit
import UIKit

/// The ball on a hot bar: it reddens from below, then turns dark with glowing cracks and smoke.
final class BallHeatNode: SKNode {
    private let warm: SKSpriteNode
    private let charred: SKSpriteNode
    private let smoke = SKNode()

    init(ballRadius: CGFloat) {
        let size = CGSize(width: ballRadius * 2, height: ballRadius * 2)
        warm = SKSpriteNode(texture: Self.warmTexture, size: size)
        charred = SKSpriteNode(texture: Self.charredTexture, size: size)
        super.init()
        addChild(warm)
        charred.zPosition = 0.02
        addChild(charred)
        addChild(smoke)
        if !UIAccessibility.isReduceMotionEnabled {
            for (x, delay) in [(-0.45, 0.0), (0.4, 0.3), (0, 0.55)] as [(CGFloat, TimeInterval)] {
                let puff = SKSpriteNode(texture: Self.smokeTexture, size: CGSize(width: 9, height: 9))
                let start = CGPoint(x: x * ballRadius, y: ballRadius * 0.9)
                puff.position = start
                puff.alpha = 0
                puff.run(.sequence([.wait(forDuration: delay), .repeatForever(.sequence([
                    .group([.move(to: start, duration: 0), .scale(to: 0.5, duration: 0), .fadeAlpha(to: 0.75, duration: 0)]),
                    .group([.moveBy(x: x * 6, y: 19, duration: 0.8), .scale(to: 1.25, duration: 0.8), .fadeOut(withDuration: 0.8)])
                ]))]))
                smoke.addChild(puff)
            }
        }
        isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    /// `heat` is 0 on landing and 1 when the bar burns the ball.
    func show(heat: CGFloat) {
        isHidden = heat <= 0
        warm.alpha = min(1, heat * 2)
        charred.alpha = max(0, min(1, (heat - 0.5) / 0.35))
        smoke.alpha = max(0, min(1, (heat - 0.45) / 0.25))
    }

    /// Flames where a hot bar burned the ball, gone after a moment.
    static func flames(ballRadius: CGFloat) -> SKNode {
        let scale = ballRadius / 15
        let node = SKSpriteNode(texture: flameTexture, size: CGSize(width: flameSize.width * scale, height: flameSize.height * scale))
        // The foot of the flames is the bottom of the ball.
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        let out = SKAction.sequence([.wait(forDuration: 0.65), .fadeOut(withDuration: 0.25), .removeFromParent()])
        if !UIAccessibility.isReduceMotionEnabled {
            node.setScale(0.5)
            let flicker = SKAction.sequence([.scaleX(to: 1.12, y: 1.22, duration: 0.09), .scaleX(to: 1.2, y: 1.02, duration: 0.09)])
            node.run(.repeatForever(flicker))
        }
        node.run(out)
        return node
    }

    private static let ink = UIColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1)

    /// Drawn on a ball of radius 15 around the origin, inside the ball's own edge.
    private static func ball(_ draw: @escaping (CGContext) -> Void) -> SKTexture {
        HurdleStyle.texture(HurdleStyle.image(CGSize(width: 30, height: 30)) { cg, size in
            cg.addEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1))
            cg.clip()
            cg.translateBy(x: 15, y: 15)
            draw(cg)
        })
    }

    private static let warmTexture = ball { cg in
        cg.setFillColor(UIColor(red: 0.95, green: 0.27, blue: 0.16, alpha: 1).cgColor)
        cg.fill(CGRect(x: -15, y: -15, width: 30, height: 30))
        cg.move(to: CGPoint(x: -15, y: 6))
        cg.addQuadCurve(to: CGPoint(x: 15, y: 6), control: CGPoint(x: 0, y: 1))
        cg.addLine(to: CGPoint(x: 15, y: 15))
        cg.addLine(to: CGPoint(x: -15, y: 15))
        cg.closePath()
        cg.setFillColor(UIColor(red: 1, green: 0.69, blue: 0.18, alpha: 1).cgColor)
        cg.fillPath()
        cg.setFillColor(UIColor(red: 1, green: 0.76, blue: 0.66, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(x: -9.5, y: -10, width: 9, height: 6))
    }

    static let charredTexture = ball { cg in
        cg.setFillColor(UIColor(red: 0.50, green: 0.10, blue: 0.10, alpha: 1).cgColor)
        cg.fill(CGRect(x: -15, y: -15, width: 30, height: 30))
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        for (color, width) in [(UIColor(red: 1, green: 0.42, blue: 0.12, alpha: 1), 3.6), (UIColor(red: 1, green: 0.82, blue: 0.32, alpha: 1), 1.7)] as [(UIColor, CGFloat)] {
            for line in [[(-10, 9), (-5, 3), (-8, -3), (-2, -8)], [(-5, 3), (3, 5), (6, 12)], [(3, 5), (8, -2), (5, -9)], [(8, -2), (13, -3)]] as [[(CGFloat, CGFloat)]] {
                cg.addLines(between: line.map { CGPoint(x: $0.0, y: $0.1) })
            }
            cg.setStrokeColor(color.cgColor)
            cg.setLineWidth(width)
            cg.strokePath()
        }
    }

    private static let smokeTexture = HurdleStyle.texture(HurdleStyle.image(CGSize(width: 12, height: 12)) { cg, size in
        cg.setFillColor(UIColor(red: 0.42, green: 0.43, blue: 0.50, alpha: 0.8).cgColor)
        cg.fillEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1))
    })

    private static let flameSize = CGSize(width: 46, height: 52)
    private static let flameTexture = HurdleStyle.texture(HurdleStyle.image(flameSize) { cg, _ in
        cg.translateBy(x: 23, y: 35)
        func curve(_ start: (CGFloat, CGFloat), _ parts: [(CGFloat, CGFloat, CGFloat, CGFloat)]) {
            cg.move(to: CGPoint(x: start.0, y: start.1))
            for (cx, cy, x, y) in parts { cg.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy)) }
            cg.closePath()
        }
        let outer: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (-22, -8, -13, -18), (-12, -10, -8, -12), (-10, -26, 2, -33), (0, -22, 8, -18), (12, -20, 12, -25), (22, -12, 17, 6), (13, 16, 0, 16), (-13, 16, -17, 6)
        ]
        curve((-17, 6), outer)
        cg.setFillColor(UIColor(red: 1, green: 0.35, blue: 0.12, alpha: 1).cgColor)
        cg.setStrokeColor(ink.cgColor)
        cg.setLineWidth(1.8)
        cg.setLineJoin(.round)
        cg.drawPath(using: .fillStroke)
        curve((-10, 8), [(-13, -3, -5, -9), (-4, -4, 0, -6), (0, -14, 5, -18), (5, -9, 10, -5), (13, 4, 9, 10), (5, 15, 0, 15), (-7, 15, -10, 8)])
        cg.setFillColor(UIColor(red: 1, green: 0.78, blue: 0.23, alpha: 1).cgColor)
        cg.fillPath()
        cg.setFillColor(UIColor(red: 0.23, green: 0.13, blue: 0.15, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(x: -7, y: 0, width: 14, height: 14))
    })
}
