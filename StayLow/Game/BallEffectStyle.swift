import SpriteKit
import UIKit

/// Ice, goo or fire left on the ball after a bar: a coat that shrinks to the top, and a half circle over the ball
/// that empties with the time left. After a hot bar the ball is an ember instead of having a coat.
final class BallEffectNode: SKNode {
    enum Kind { case ice, sticky, fire }

    private static let steps = 25
    private static let ringWidth: CGFloat = 2.8

    private let kind: Kind
    private let coat = SKSpriteNode()
    private let track = SKShapeNode()
    private let edge = SKShapeNode()
    private let time = SKShapeNode()
    private let drip = SKSpriteNode()
    /// Fire: a glow around the ember, and sparks that fly off behind it.
    private let glow = SKSpriteNode()
    private let sparks = SKNode()
    private var drawn: (share: CGFloat, radius: CGFloat)?

    init(_ kind: Kind, ballRadius: CGFloat) {
        self.kind = kind
        super.init()
        coat.size = CGSize(width: ballRadius * 2, height: ballRadius * 2)
        addChild(coat)
        for (shape, width, color, z) in [
            (edge, Self.ringWidth + 2.2, UIColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1), 0.1),
            (track, Self.ringWidth, UIColor(red: 0.96, green: 0.96, blue: 0.98, alpha: 1), 0.2),
            (time, Self.ringWidth, kind.color, 0.3)
        ] as [(SKShapeNode, CGFloat, UIColor, CGFloat)] {
            shape.lineWidth = width
            shape.strokeColor = color
            shape.fillColor = .clear
            shape.lineCap = shape === time ? .butt : .round
            shape.zPosition = z
            addChild(shape)
        }
        if kind == .sticky, !UIAccessibility.isReduceMotionEnabled {
            drip.texture = Self.dripTexture
            drip.size = Self.dripSize
            drip.zPosition = 0.05
            let top = CGPoint(x: ballRadius * 0.85, y: -ballRadius * 0.45)
            drip.position = top
            drip.run(.repeatForever(.sequence([
                .group([.move(to: top, duration: 0), .fadeIn(withDuration: 0)]),
                .group([.moveBy(x: 0, y: -10, duration: 0.8), .fadeOut(withDuration: 0.8)]),
                .wait(forDuration: 0.4)
            ])))
            addChild(drip)
        }
        if kind == .fire {
            glow.texture = Self.glowTexture
            glow.size = CGSize(width: ballRadius * 3.3, height: ballRadius * 3.3)
            glow.zPosition = -0.1
            addChild(glow)
            if !UIAccessibility.isReduceMotionEnabled {
                let dim = SKAction.fadeAlpha(to: 0.4, duration: 0.45), bright = SKAction.fadeAlpha(to: 1, duration: 0.45)
                dim.timingMode = .easeInEaseOut
                bright.timingMode = .easeInEaseOut
                glow.run(.repeatForever(.sequence([dim, bright])))
                for (y, side, delay) in [(-5, 4, 0.0), (4, 3, 0.2), (-1, 3.6, 0.4), (7, 2.8, 0.55)] as [(CGFloat, CGFloat, TimeInterval)] {
                    let spark = SKSpriteNode(texture: Self.sparkTexture, size: CGSize(width: side, height: side))
                    let start = CGPoint(x: -ballRadius * 0.9, y: y)
                    spark.alpha = 0
                    spark.run(.sequence([.wait(forDuration: delay), .repeatForever(.sequence([
                        .group([.move(to: start, duration: 0), .fadeIn(withDuration: 0)]),
                        .group([.moveBy(x: -26, y: y * 0.8, duration: 0.7), .sequence([.wait(forDuration: 0.25), .fadeOut(withDuration: 0.45)])])
                    ]))]))
                    sparks.addChild(spark)
                }
                sparks.zPosition = 0.05
                addChild(sparks)
            }
        }
        isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    /// The sparks fly back from a rolling ball and up from one at rest. `speed` is -1 at full speed left, 1 right.
    func blow(_ speed: CGFloat) {
        let side: CGFloat = speed < 0 ? -1 : 1
        sparks.xScale = side
        sparks.zRotation = -side * .pi / 2 * (1 - min(1, abs(speed)))
    }

    /// `share` of the time left; `radius` of the half circle. `showsCoat` is off for the older of two effects.
    func show(share: CGFloat, radius: CGFloat, showsCoat: Bool) {
        isHidden = share <= 0
        guard share > 0 else { return }
        let step = max(1, Int((min(1, share) * CGFloat(Self.steps)).rounded(.up)))
        if kind == .fire {
            // An ember all over; it cools at the end.
            coat.texture = BallHeatNode.charredTexture
            coat.alpha = min(1, share * 5)
        } else {
            coat.texture = kind.coats[step]
        }
        coat.isHidden = !showsCoat
        drip.isHidden = !showsCoat
        if drawn?.radius != radius {
            let whole = Self.arc(1, radius)
            edge.path = whole
            track.path = whole
        }
        if drawn?.share != share || drawn?.radius != radius { time.path = Self.arc(share, radius) }
        drawn = (share, radius)
    }

    /// Over the top from the left; it empties from the right.
    private static func arc(_ share: CGFloat, _ radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addArc(center: .zero, radius: radius, startAngle: .pi, endAngle: .pi * (1 - min(1, share)), clockwise: true)
        return path
    }

    private static let dripSize = CGSize(width: 5, height: 7)
    private static let dripTexture = HurdleStyle.texture(HurdleStyle.image(dripSize) { cg, size in
        cg.move(to: CGPoint(x: size.width / 2, y: 0.5))
        cg.addQuadCurve(to: CGPoint(x: size.width / 2, y: size.height - 0.5), control: CGPoint(x: -1.6, y: size.height))
        cg.addQuadCurve(to: CGPoint(x: size.width / 2, y: 0.5), control: CGPoint(x: size.width + 1.6, y: size.height))
        cg.setFillColor(UIColor(red: 0.61, green: 0.75, blue: 0.18, alpha: 1).cgColor)
        cg.fillPath()
    })

    /// Only around the ball, which it would cover otherwise.
    private static let glowTexture = HurdleStyle.texture(HurdleStyle.image(CGSize(width: 66, height: 66)) { cg, _ in
        for (radius, alpha) in [(33, 0.16), (30, 0.22), (27, 0.32), (24, 0.45)] as [(CGFloat, CGFloat)] {
            cg.addEllipse(in: CGRect(x: 33 - radius, y: 33 - radius, width: radius * 2, height: radius * 2))
            cg.addEllipse(in: CGRect(x: 13.5, y: 13.5, width: 39, height: 39))
            cg.setFillColor(UIColor(red: 1, green: 0.40, blue: 0.10, alpha: alpha).cgColor)
            cg.fillPath(using: .evenOdd)
        }
    })
    private static let sparkTexture = HurdleStyle.texture(HurdleStyle.image(CGSize(width: 10, height: 10)) { cg, size in
        cg.setFillColor(UIColor(red: 0.95, green: 0.32, blue: 0.10, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(origin: .zero, size: size))
        cg.setFillColor(UIColor(red: 1, green: 0.80, blue: 0.28, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 2.6, dy: 2.6))
    })

    /// One coat for every step of time, drawn once; index 0 is empty.
    fileprivate static let ice = coats(of: .ice)
    fileprivate static let sticky = coats(of: .sticky)

    private static func coats(of kind: Kind) -> [SKTexture] {
        (0...steps).map { step in
            HurdleStyle.texture(HurdleStyle.image(CGSize(width: 34, height: 34)) { cg, size in
                // Inside the ball's own edge, which stays as it is.
                cg.addEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 1.2, dy: 1.2))
                cg.clip()
                cg.scaleBy(x: 1, y: CGFloat(step) / CGFloat(steps))
                cg.translateBy(x: 17, y: 17)
                kind.draw(cg)
            })
        }
    }
}

private extension BallEffectNode.Kind {
    var color: UIColor {
        switch self {
        case .ice: return UIColor(red: 0.18, green: 0.66, blue: 0.92, alpha: 1)
        case .sticky: return UIColor(red: 0.50, green: 0.65, blue: 0.12, alpha: 1)
        case .fire: return UIColor(red: 0.95, green: 0.27, blue: 0.16, alpha: 1)
        }
    }

    var coats: [SKTexture] {
        switch self {
        case .ice: return BallEffectNode.ice
        case .sticky: return BallEffectNode.sticky
        case .fire: return []
        }
    }

    /// On a ball of radius 17 around the origin.
    func draw(_ cg: CGContext) {
        func line(_ points: [(CGFloat, CGFloat)]) {
            cg.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        }
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        switch self {
        case .ice:
            line([(-18, -18), (18, -18), (18, 9), (13, 15), (8, 8), (3, 14), (-2, 7), (-8, 15), (-13, 8), (-18, 13)])
            cg.setFillColor(UIColor(red: 0.83, green: 0.95, blue: 1, alpha: 1).cgColor)
            cg.fillPath()
            cg.setStrokeColor(UIColor(red: 0.49, green: 0.78, blue: 0.93, alpha: 1).cgColor)
            cg.setLineWidth(1.5)
            line([(-10, -8), (-5, -3), (-7, 3)])
            line([(5, -12), (3, -5), (10, -2)])
            cg.strokePath()
        case .fire:
            break
        case .sticky:
            cg.move(to: CGPoint(x: -18, y: -18))
            cg.addLine(to: CGPoint(x: 18, y: -18))
            cg.addLine(to: CGPoint(x: 18, y: 6))
            for (x, y, cx, cy) in [(10, 6, 14, 17), (1, 10, 5, 0), (-7, 8, -3, 19), (-18, 11, -12, 1)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                cg.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
            }
            cg.closePath()
            cg.setFillColor(UIColor(red: 0.61, green: 0.75, blue: 0.18, alpha: 1).cgColor)
            cg.fillPath()
            cg.setStrokeColor(UIColor(red: 0.87, green: 0.94, blue: 0.54, alpha: 1).cgColor)
            cg.setLineWidth(2.6)
            cg.move(to: CGPoint(x: -11, y: -10))
            cg.addQuadCurve(to: CGPoint(x: 2, y: -14), control: CGPoint(x: -5, y: -14))
            cg.strokePath()
        }
    }
}
