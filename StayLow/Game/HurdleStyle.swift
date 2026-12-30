import SpriteKit
import UIKit

/// How the moving, ice, conveyor, crumbling, bouncy and sticky bars look. Drawing only: the ball still rides the top edge of a
/// 12-point bar, and what is taller hangs below it.
enum HurdleStyle {
    private static let ink = UIColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1)

    /// Whether these bars have their own drawing in place of the plain colored bar.
    static func draws(_ hurdle: Hurdle?) -> Bool {
        switch hurdle {
        case .moving?, .icy?, .conveyor?, .crumbling?, .bouncy?, .sticky?: return true
        default: return false
        }
    }

    static func texture(_ image: UIImage) -> SKTexture {
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }

    /// Still picture for the menus; nil for bars drawn as a plain colored bar.
    static func picture(_ kind: BarKind, width: CGFloat) -> UIImage? {
        switch kind {
        case .moving:
            return image(CGSize(width: width, height: plainHeight)) { _, _ in
                movingBody(width: width).draw(at: .zero)
                let y = (plainHeight - arrowsSize.height) / 2
                arrows(pointingRight: false).draw(at: CGPoint(x: arrowsInset, y: y))
                arrows(pointingRight: true).draw(at: CGPoint(x: width - arrowsInset - arrowsSize.width, y: y))
            }
        case .ice:
            return image(CGSize(width: width, height: plainHeight)) { _, _ in
                iceBody(width: width).draw(at: .zero)
                shineImage.draw(at: CGPoint(x: width * 0.55, y: (plainHeight - shineSize.height) / 2))
            }
        case .conveyor:
            return image(CGSize(width: width, height: conveyorHeight)) { cg, size in
                drawConveyor(in: cg, size: size)
                let run = beltRun(width: width)
                cg.saveGState()
                cg.clip(to: CGRect(x: (width - run) / 2, y: 0, width: run, height: size.height))
                for (row, y) in [(cleatImage, beltInset), (cleatImage, size.height - beltInset - cleatHeight), (arrowImage, (size.height - arrowHeight) / 2)] {
                    row.draw(at: CGPoint(x: (width - run) / 2, y: y))
                }
                cg.restoreGState()
                for x in [conveyorHeight / 2, width - conveyorHeight / 2] {
                    rollerImage.draw(at: CGPoint(x: x - rollerSide / 2, y: (size.height - rollerSide) / 2))
                }
            }
        case .hot:
            return image(CGSize(width: width, height: lavaHeight)) { _, _ in
                lavaRock(width: width).draw(at: .zero)
                lavaCracks(width: width, isHot: false).draw(at: .zero)
            }
        case .blinking:
            return ghost(width: width, isLit: false)
        case .crumbling:
            return rockBar(width: width, broken: false)
        case .bouncy:
            return image(CGSize(width: width, height: bouncyHeight)) { _, _ in
                jelly(width: width).draw(at: .zero)
                tray(width: width).draw(at: CGPoint(x: 0, y: bouncyHeight - trayHeight))
            }
        case .sticky:
            return image(CGSize(width: width, height: gooHeight + 9)) { _, _ in
                goo(width: width).draw(at: .zero)
                for (x, scale) in dripPlaces(width: width) {
                    dripImage.draw(in: CGRect(x: x - dripSize.width / 2, y: gooHeight - dripOverlap, width: dripSize.width, height: dripSize.height * scale))
                }
            }
        default:
            return nil
        }
    }

    // MARK: - Moving: arrows at both ends, and a trail behind it

    static let plainHeight: CGFloat = 12
    static let arrowsSize = CGSize(width: 14, height: 7)
    static let arrowsInset: CGFloat = 8
    /// How far the two trail pieces fall behind at full speed.
    static let trailReach: [CGFloat] = [9, 18]

    static func movingBody(width: CGFloat) -> UIImage {
        image(CGSize(width: width, height: plainHeight)) { cg, size in
            let bounds = CGRect(origin: .zero, size: size)
            cg.saveGState()
            cg.addPath(capsule(bounds))
            cg.clip()
            fill(cg, size: size, [UIColor(red: 1.0, green: 0.72, blue: 0.34, alpha: 1), UIColor(red: 0.96, green: 0.48, blue: 0.10, alpha: 1)])
            cg.setFillColor(UIColor.white.withAlphaComponent(0.45).cgColor)
            cg.fill(CGRect(x: 6, y: 2, width: max(0, size.width - 12), height: 1.3))
            cg.restoreGState()
            cg.addPath(capsule(bounds.insetBy(dx: 0.7, dy: 0.7)))
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(1.4)
            cg.strokePath()
        }
    }

    static func trail(width: CGFloat) -> UIImage {
        image(CGSize(width: width, height: plainHeight - 2)) { cg, size in
            cg.addPath(capsule(CGRect(origin: .zero, size: size)))
            cg.setFillColor(UIColor(red: 1.0, green: 0.6, blue: 0.2, alpha: 1).cgColor)
            cg.fillPath()
        }
    }

    static func arrows(pointingRight: Bool) -> UIImage {
        image(arrowsSize) { cg, size in
            if !pointingRight {
                cg.translateBy(x: size.width, y: 0)
                cg.scaleBy(x: -1, y: 1)
            }
            for x in [2.0, 8.0] as [CGFloat] {
                cg.move(to: CGPoint(x: x, y: 1.1))
                cg.addLine(to: CGPoint(x: x + 3.6, y: size.height / 2))
                cg.addLine(to: CGPoint(x: x, y: size.height - 1.1))
            }
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.setStrokeColor(UIColor.white.cgColor)
            cg.setLineWidth(2)
            cg.strokePath()
        }
    }

    // MARK: - Ice: clear, with a shine that runs across it

    static let shineSize = CGSize(width: 20, height: 9)
    static let shineTexture = texture(shineImage)

    static func iceBody(width: CGFloat) -> UIImage {
        image(CGSize(width: width, height: plainHeight)) { cg, size in
            let bounds = CGRect(origin: .zero, size: size)
            cg.saveGState()
            cg.addPath(capsule(bounds))
            cg.clip()
            // See-through, so what is behind it shows a little.
            fill(cg, size: size, [UIColor(red: 0.80, green: 0.95, blue: 1.0, alpha: 0.86), UIColor(red: 0.40, green: 0.75, blue: 0.97, alpha: 0.86)])
            cg.setFillColor(UIColor.white.withAlphaComponent(0.8).cgColor)
            cg.fill(CGRect(x: 6, y: 1.9, width: max(0, size.width - 12), height: 1.2))
            // Fine lines frozen into it.
            var x: CGFloat = 20
            var leans = false
            while x < size.width - 14 {
                let side: CGFloat = leans ? -1 : 1
                cg.move(to: CGPoint(x: x, y: 3))
                cg.addLine(to: CGPoint(x: x + side * 5, y: 7))
                cg.addLine(to: CGPoint(x: x + side * 3, y: size.height - 1))
                x += leans ? 41 : 29
                leans.toggle()
            }
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.75).cgColor)
            cg.setLineWidth(1)
            cg.strokePath()
            cg.restoreGState()
            cg.addPath(capsule(bounds.insetBy(dx: 0.7, dy: 0.7)))
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(1.4)
            cg.strokePath()
        }
    }

    private static let shineImage = image(shineSize) { cg, size in
        for (x, width, alpha) in [(0, 8, 0.9), (11, 3, 0.7)] as [(CGFloat, CGFloat, CGFloat)] {
            cg.move(to: CGPoint(x: x, y: size.height))
            cg.addLine(to: CGPoint(x: x + 5, y: 0))
            cg.addLine(to: CGPoint(x: x + 5 + width, y: 0))
            cg.addLine(to: CGPoint(x: x + width, y: size.height))
            cg.closePath()
            cg.setFillColor(UIColor.white.withAlphaComponent(alpha).cgColor)
            cg.fillPath()
        }
    }

    // MARK: - Conveyor: an escalator's belt running round a teal middle

    static let conveyorHeight: CGFloat = 16
    static let rollerSide: CGFloat = 9
    static let cleatHeight: CGFloat = 2.6
    static let arrowHeight: CGFloat = 6
    static let beltInset: CGFloat = 1.3
    /// Cleats and arrows repeat after this much, one point a frame.
    private static let period = 16
    static let beltSpeed: TimeInterval = 45
    private static let stripLength: CGFloat = 640

    /// The straight part of the belt, between the rollers.
    static func beltRun(width: CGFloat) -> CGFloat { min(stripLength - CGFloat(period), max(1, width - conveyorHeight)) }

    static func conveyorBody(width: CGFloat) -> UIImage {
        image(CGSize(width: width, height: conveyorHeight)) { drawConveyor(in: $0, size: $1) }
    }

    static let rollerTexture = texture(rollerImage)
    private static let cleatStrip = texture(cleatImage)
    private static let arrowStrip = texture(arrowImage)

    enum Strip { case cleats, arrows }

    /// One turn of the belt over `run` points, moving right; played backwards it moves left.
    static func beltFrames(_ strip: Strip, run: CGFloat) -> [SKTexture] {
        let whole = strip == .cleats ? cleatStrip : arrowStrip
        return (0..<period).map { frame in
            SKTexture(rect: CGRect(x: CGFloat(period - 1 - frame) / stripLength, y: 0, width: run / stripLength, height: 1), in: whole)
        }
    }

    private static func drawConveyor(in cg: CGContext, size: CGSize) {
        let bounds = CGRect(origin: .zero, size: size)
        cg.setFillColor(UIColor(red: 0.20, green: 0.21, blue: 0.28, alpha: 1).cgColor)
        cg.addPath(capsule(bounds))
        cg.fillPath()
        cg.saveGState()
        cg.addPath(capsule(bounds.insetBy(dx: 4.6, dy: 4.6)))
        cg.clip()
        fill(cg, size: size, [UIColor(red: 0.36, green: 0.92, blue: 0.82, alpha: 1), UIColor(red: 0.12, green: 0.66, blue: 0.58, alpha: 1)])
        cg.restoreGState()
        cg.setStrokeColor(ink.cgColor)
        cg.setLineWidth(1.4)
        cg.addPath(capsule(bounds.insetBy(dx: 0.7, dy: 0.7)))
        cg.strokePath()
    }

    /// The yellow edges of an escalator's steps.
    private static let cleatImage = image(CGSize(width: stripLength, height: cleatHeight)) { cg, size in
        cg.setFillColor(UIColor(red: 1.0, green: 0.82, blue: 0.24, alpha: 1).cgColor)
        for x in stride(from: CGFloat(1.5), to: size.width, by: CGFloat(period) / 2) {
            cg.fill(CGRect(x: x, y: 0, width: 5, height: size.height))
        }
    }

    private static let arrowImage = image(CGSize(width: stripLength, height: arrowHeight)) { cg, size in
        cg.setStrokeColor(UIColor.white.cgColor)
        cg.setLineWidth(2)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        for x in stride(from: CGFloat(6), to: size.width, by: CGFloat(period)) {
            cg.move(to: CGPoint(x: x, y: 1.1))
            cg.addLine(to: CGPoint(x: x + 3, y: size.height / 2))
            cg.addLine(to: CGPoint(x: x, y: size.height - 1.1))
        }
        cg.strokePath()
    }

    private static let rollerImage = image(CGSize(width: rollerSide, height: rollerSide)) { cg, size in
        let disc = CGRect(origin: .zero, size: size).insetBy(dx: 0.7, dy: 0.7)
        cg.setFillColor(UIColor(red: 0.86, green: 0.88, blue: 0.93, alpha: 1).cgColor)
        cg.fillEllipse(in: disc)
        cg.setStrokeColor(ink.cgColor)
        cg.setLineWidth(1.3)
        cg.strokeEllipse(in: disc)
        let c = size.width / 2
        cg.move(to: CGPoint(x: c, y: 2.2)); cg.addLine(to: CGPoint(x: c, y: size.height - 2.2))
        cg.move(to: CGPoint(x: 2.2, y: c)); cg.addLine(to: CGPoint(x: size.width - 2.2, y: c))
        cg.strokePath()
    }

    // MARK: - Ghost: a plain bar's shape, see-through, with two eyes; it lights up when the ball goes through

    static func ghost(width: CGFloat, isLit: Bool) -> UIImage {
        image(CGSize(width: width, height: plainHeight)) { cg, size in
            let body = capsule(CGRect(origin: .zero, size: size).insetBy(dx: 0.8, dy: 0.8))
            let violet = UIColor(red: 0.48, green: 0.33, blue: 0.86, alpha: 1)
            cg.saveGState()
            cg.addPath(body)
            cg.clip()
            if isLit {
                fill(cg, size: size, [.white, UIColor(red: 0.80, green: 0.70, blue: 1, alpha: 1)])
            } else {
                fill(cg, size: size, [UIColor(red: 0.86, green: 0.80, blue: 1, alpha: 0.62), UIColor(red: 0.66, green: 0.54, blue: 0.98, alpha: 0.38)])
            }
            cg.restoreGState()
            cg.saveGState()
            // A broken edge: not something to stand on.
            if !isLit { cg.setLineDash(phase: 0, lengths: [5, 3.5]) }
            cg.setLineCap(.round)
            stroke(cg, body, isLit ? ink : violet, 1.5)
            cg.restoreGState()
            // Wide eyes once the ball is through.
            cg.setFillColor((isLit ? ink : violet).cgColor)
            let eye = isLit ? CGSize(width: 4, height: 5.6) : CGSize(width: 3.2, height: 4.4)
            for side in [-1, 1] as [CGFloat] {
                cg.fillEllipse(in: CGRect(x: width / 2 + side * 5.5 - eye.width / 2, y: (size.height - eye.height) / 2, width: eye.width, height: eye.height))
            }
        }
    }

    // MARK: - Hot: dark lava rock, its cracks glowing brighter under the ball

    static let lavaHeight: CGFloat = 18

    static func lavaRock(width: CGFloat) -> UIImage {
        image(CGSize(width: width, height: lavaHeight)) { cg, size in
            let rock = lavaOutline(width: width)
            cg.saveGState()
            cg.addPath(rock)
            cg.clip()
            fill(cg, size: size, [UIColor(red: 0.33, green: 0.24, blue: 0.27, alpha: 1), UIColor(red: 0.16, green: 0.11, blue: 0.14, alpha: 1)])
            cg.setFillColor(UIColor.white.withAlphaComponent(0.16).cgColor)
            cg.fill(CGRect(x: 0, y: 1.8, width: size.width, height: 1.2))
            // Even a cool bar shows it is hot.
            stroke(cg, lavaCrackPath(width: width), UIColor(red: 0.80, green: 0.24, blue: 0.10, alpha: 1), 2.4)
            cg.restoreGState()
            cg.setLineJoin(.round)
            stroke(cg, rock, ink, 1.6)
        }
    }

    /// The glow in the cracks: orange first, then wide with a white-yellow middle just before it burns.
    static func lavaCracks(width: CGFloat, isHot: Bool) -> UIImage {
        image(CGSize(width: width, height: lavaHeight)) { cg, _ in
            cg.addPath(lavaOutline(width: width))
            cg.clip()
            let cracks = lavaCrackPath(width: width)
            let orange = UIColor(red: 1, green: 0.42, blue: 0.12, alpha: 1)
            if isHot {
                stroke(cg, cracks, orange.withAlphaComponent(0.4), 8)
                stroke(cg, cracks, orange, 4.6)
                stroke(cg, cracks, UIColor(red: 1, green: 0.90, blue: 0.52, alpha: 1), 2.2)
            } else {
                stroke(cg, cracks, orange, 3)
                stroke(cg, cracks, UIColor(red: 1, green: 0.72, blue: 0.25, alpha: 1), 1)
            }
        }
    }

    private static func stroke(_ cg: CGContext, _ path: CGPath, _ color: UIColor, _ width: CGFloat) {
        cg.addPath(path)
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(width)
        cg.strokePath()
    }

    private static func lavaOutline(width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: [
            CGPoint(x: 5, y: 1), CGPoint(x: width - 5, y: 1), CGPoint(x: width - 1, y: 6.5), CGPoint(x: width - 5, y: 13)
        ])
        // Lumps hang under it here and there.
        let lumps = max(1, Int(width / 48))
        let step = (width - 16) / CGFloat(lumps)
        for lump in (0..<lumps).reversed() {
            let middle = 8 + step * (CGFloat(lump) + 0.5)
            path.addLine(to: CGPoint(x: middle + 13, y: 13.5))
            path.addLine(to: CGPoint(x: middle + 4, y: 17))
            path.addLine(to: CGPoint(x: middle - 5, y: 16.5))
            path.addLine(to: CGPoint(x: middle - 13, y: 13.5))
        }
        path.addLine(to: CGPoint(x: 5, y: 13))
        path.addLine(to: CGPoint(x: 1, y: 6.5))
        path.closeSubpath()
        return path
    }

    /// One crooked line along the whole bar, with short branches down.
    private static func lavaCrackPath(width: CGFloat) -> CGPath {
        var rng = SplitMix64(seed: UInt64(width * 10) &+ 31)
        func roll(_ range: ClosedRange<CGFloat>) -> CGFloat { range.lowerBound + CGFloat(rng.unit()) * (range.upperBound - range.lowerBound) }
        let path = CGMutablePath()
        var point = CGPoint(x: 5, y: 5.5)
        path.move(to: point)
        var goesDown = true
        while point.x < width - 9 {
            point = CGPoint(x: min(width - 5, point.x + roll(8...13)), y: goesDown ? roll(9...11.5) : roll(4...6))
            path.addLine(to: point)
            if goesDown, rng.unit() < 0.45 {
                path.addLine(to: CGPoint(x: point.x + roll(-3...3), y: 17))
                path.move(to: point)
            }
            goesDown.toggle()
        }
        return path
    }

    // MARK: - Crumbling: a slab of cracked rock

    static let rockHeight: CGFloat = 15

    /// The slab: flat on top to ride on, rough below. `broken` adds the cracks that open under the ball.
    static func rockBar(width: CGFloat, broken: Bool) -> UIImage {
        image(CGSize(width: width, height: rockHeight)) { cg, size in
            var rng = SplitMix64(seed: UInt64(width * 10) &+ 77)
            func roll(_ range: ClosedRange<CGFloat>) -> CGFloat { range.lowerBound + CGFloat(rng.unit()) * (range.upperBound - range.lowerBound) }

            let slab = CGMutablePath()
            slab.move(to: CGPoint(x: 4, y: 1))
            slab.addLine(to: CGPoint(x: size.width - 4, y: 1))
            slab.addLine(to: CGPoint(x: size.width - 1, y: 5))
            slab.addLine(to: CGPoint(x: size.width - 3, y: 9.5))
            var x = size.width - 8
            while x > 8 {
                slab.addLine(to: CGPoint(x: x, y: roll(10...14)))
                x -= roll(7...13)
            }
            slab.addLine(to: CGPoint(x: 4, y: 10.5))
            slab.addLine(to: CGPoint(x: 1, y: 5.5))
            slab.closeSubpath()

            cg.saveGState()
            cg.addPath(slab)
            cg.clip()
            fill(cg, size: size, [UIColor(red: 0.80, green: 0.64, blue: 0.46, alpha: 1), UIColor(red: 0.52, green: 0.36, blue: 0.23, alpha: 1)])
            // Grains, then a lit top edge.
            for _ in 0..<Int(size.width / 5) {
                let isLight = rng.unit() < 0.5
                cg.setFillColor(UIColor(white: isLight ? 1 : 0, alpha: isLight ? 0.22 : 0.16).cgColor)
                let side = roll(1...2.2)
                cg.fillEllipse(in: CGRect(x: roll(3...max(4, size.width - 4)), y: roll(3...12), width: side, height: side))
            }
            cg.setFillColor(UIColor.white.withAlphaComponent(0.35).cgColor)
            cg.fill(CGRect(x: 0, y: 2, width: size.width, height: 1.3))

            // Cracks run down from the top in short, crooked steps, each with a side branch.
            let gap: CGFloat = broken ? 13 : 30
            let cracks = CGMutablePath()
            var at = gap * 0.6 + roll(0...5)
            while at < size.width - 7 {
                var point = CGPoint(x: at, y: 0)
                cracks.move(to: point)
                while point.y < size.height {
                    let side: CGFloat = rng.unit() < 0.5 ? -1 : 1
                    point = CGPoint(x: point.x + side * roll(1.5...4), y: point.y + roll(2.6...4.4))
                    cracks.addLine(to: point)
                    if point.y > 3, point.y < 8 {
                        cracks.addLine(to: CGPoint(x: point.x - side * roll(4...7), y: point.y + roll(0.5...2.5)))
                        cracks.move(to: point)
                    }
                }
                at += gap + roll(-3...4)
            }
            cg.setLineJoin(.miter)
            cg.saveGState()
            cg.translateBy(x: 0.9, y: 0.5)
            cg.addPath(cracks)
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.3).cgColor)
            cg.setLineWidth(1)
            cg.strokePath()
            cg.restoreGState()
            cg.addPath(cracks)
            cg.setStrokeColor(UIColor(red: 0.20, green: 0.12, blue: 0.08, alpha: 1).cgColor)
            cg.setLineWidth(broken ? 1.8 : 1.3)
            cg.strokePath()
            cg.restoreGState()

            cg.addPath(slab)
            cg.setLineJoin(.round)
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(1.6)
            cg.strokePath()
        }
    }

    /// Loose stones, each with its own uneven corners.
    static let rockTextures: [SKTexture] = (0..<5).map { number in
        texture(image(CGSize(width: 16, height: 16)) { cg, size in
            var rng = SplitMix64(seed: UInt64(number) &* 97 &+ 5)
            let corners = 5 + number % 3
            let path = CGMutablePath()
            for corner in 0..<corners {
                let angle = (CGFloat(corner) + 0.35 * CGFloat(rng.unit())) / CGFloat(corners) * 2 * .pi
                let reach = 4.6 + 2.6 * CGFloat(rng.unit())
                let point = CGPoint(x: size.width / 2 + cos(angle) * reach, y: size.height / 2 + sin(angle) * reach)
                if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            cg.saveGState()
            cg.addPath(path)
            cg.clip()
            let tone = 0.06 * CGFloat(number % 3)
            fill(cg, size: size, [
                UIColor(red: 0.82 - tone, green: 0.66 - tone, blue: 0.48 - tone, alpha: 1),
                UIColor(red: 0.50 - tone, green: 0.34 - tone, blue: 0.22 - tone, alpha: 1)
            ])
            cg.restoreGState()
            cg.addPath(path)
            cg.setLineJoin(.round)
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(1.2)
            cg.strokePath()
        })
    }

    // MARK: - Bouncy: a block of pink jelly on a tray

    static let bouncyHeight: CGFloat = 20
    static let trayHeight: CGFloat = 5
    static let jellyHeight: CGFloat = 16

    static func tray(width: CGFloat) -> UIImage {
        image(CGSize(width: width, height: trayHeight)) { cg, size in
            cg.addPath(capsule(CGRect(origin: .zero, size: size).insetBy(dx: 0.7, dy: 0.7)))
            cg.setFillColor(UIColor(red: 0.64, green: 0.16, blue: 0.42, alpha: 1).cgColor)
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(1.4)
            cg.drawPath(using: .fillStroke)
        }
    }

    static func jelly(width: CGFloat) -> UIImage {
        image(CGSize(width: width, height: jellyHeight)) { cg, size in
            let left: CGFloat = 3, right = size.width - 3, top: CGFloat = 0.8
            let block = CGMutablePath()
            block.move(to: CGPoint(x: left, y: size.height))
            block.addLine(to: CGPoint(x: left, y: 7))
            block.addQuadCurve(to: CGPoint(x: left + 8, y: top), control: CGPoint(x: left, y: top))
            block.addLine(to: CGPoint(x: right - 8, y: top))
            block.addQuadCurve(to: CGPoint(x: right, y: 7), control: CGPoint(x: right, y: top))
            block.addLine(to: CGPoint(x: right, y: size.height))
            block.closeSubpath()
            cg.saveGState()
            cg.addPath(block)
            cg.clip()
            // A little see-through.
            fill(cg, size: size, [UIColor(red: 1, green: 0.54, blue: 0.80, alpha: 0.94), UIColor(red: 0.96, green: 0.34, blue: 0.67, alpha: 0.94)])
            var rng = SplitMix64(seed: UInt64(width * 10) &+ 53)
            func roll(_ range: ClosedRange<CGFloat>) -> CGFloat { range.lowerBound + CGFloat(rng.unit()) * (range.upperBound - range.lowerBound) }
            // Bubbles caught in it.
            cg.setFillColor(UIColor(red: 1, green: 0.80, blue: 0.91, alpha: 0.9).cgColor)
            var x = roll(10...16)
            while x < size.width - 9 {
                let side = roll(2.4...4.6)
                cg.fillEllipse(in: CGRect(x: x, y: roll(6.5...10.5), width: side, height: side))
                x += roll(13...22)
            }
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.85).cgColor)
            cg.setLineCap(.round)
            cg.setLineWidth(2)
            cg.move(to: CGPoint(x: 10, y: 3.9))
            cg.addLine(to: CGPoint(x: size.width * 0.42, y: 3.9))
            cg.move(to: CGPoint(x: size.width * 0.42 + 6, y: 3.9))
            cg.addLine(to: CGPoint(x: size.width * 0.42 + 11, y: 3.9))
            cg.strokePath()
            cg.restoreGState()
            cg.setLineJoin(.round)
            stroke(cg, block, ink, 1.5)
        }
    }

    static let jellyArrowSize = CGSize(width: 16, height: 11)

    /// Which way the jelly throws, pointing right; two marks for the harder throw.
    static func jellyArrow(isHard: Bool) -> UIImage {
        image(jellyArrowSize) { cg, size in
            let marks = CGMutablePath()
            for x in isHard ? [3.2, 8.8] : [6] as [CGFloat] {
                marks.move(to: CGPoint(x: x, y: 2))
                marks.addLine(to: CGPoint(x: x + 3.8, y: size.height / 2))
                marks.addLine(to: CGPoint(x: x, y: size.height - 2))
            }
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            stroke(cg, marks, UIColor(red: 0.64, green: 0.16, blue: 0.42, alpha: 1), 4)
            stroke(cg, marks, .white, 2.2)
        }
    }

    // MARK: - Sticky: thick green goo with drips under it

    static let gooHeight: CGFloat = 12
    static let dripSize = CGSize(width: 14, height: 12)
    /// How far a drip starts inside the goo, over its edge, so the two are one.
    static let dripOverlap: CGFloat = 2
    static let dripTexture = texture(dripImage)

    /// Where the drips hang along the bar, and how long each is.
    static func dripPlaces(width: CGFloat) -> [(x: CGFloat, scale: CGFloat)] {
        let count = max(2, Int(width / 34))
        let step = (width - 28) / CGFloat(count - 1)
        return (0..<count).map { (14 + step * CGFloat($0), [1, 0.65, 0.85][$0 % 3]) }
    }

    static func goo(width: CGFloat) -> UIImage {
        image(CGSize(width: width, height: gooHeight)) { cg, size in
            let bounds = CGRect(origin: .zero, size: size)
            cg.saveGState()
            cg.addPath(capsule(bounds))
            cg.clip()
            fill(cg, size: size, [UIColor(red: 0.74, green: 0.82, blue: 0.26, alpha: 1), UIColor(red: 0.44, green: 0.52, blue: 0.12, alpha: 1)])
            // Wet shine in short dashes, and bubbles.
            cg.setFillColor(UIColor.white.withAlphaComponent(0.6).cgColor)
            for x in stride(from: CGFloat(9), to: size.width - 16, by: 30) {
                cg.addPath(capsule(CGRect(x: x, y: 2.4, width: 14, height: 1.8)))
                cg.fillPath()
                cg.fillEllipse(in: CGRect(x: x + 19, y: 5.2, width: 3, height: 3))
            }
            cg.restoreGState()
            cg.addPath(capsule(bounds.insetBy(dx: 0.7, dy: 0.7)))
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(1.4)
            cg.strokePath()
        }
    }

    private static let dripImage = image(dripSize) { cg, size in
        // Wide where it leaves the goo, a thin neck, then a round drop.
        let path = CGMutablePath()
        let middle = size.width / 2
        path.move(to: CGPoint(x: 0.8, y: 1.3))
        path.addCurve(to: CGPoint(x: middle - 1.9, y: 5.6), control1: CGPoint(x: middle - 3, y: 1.4), control2: CGPoint(x: middle - 1.9, y: 3))
        path.addCurve(to: CGPoint(x: middle, y: 11.2), control1: CGPoint(x: middle - 4.4, y: 8.6), control2: CGPoint(x: middle - 3, y: 11.2))
        path.addCurve(to: CGPoint(x: middle + 1.9, y: 5.6), control1: CGPoint(x: middle + 3, y: 11.2), control2: CGPoint(x: middle + 4.4, y: 8.6))
        path.addCurve(to: CGPoint(x: size.width - 0.8, y: 1.3), control1: CGPoint(x: middle + 1.9, y: 3), control2: CGPoint(x: middle + 3, y: 1.4))
        cg.addPath(path)
        cg.setFillColor(UIColor(red: 0.47, green: 0.55, blue: 0.14, alpha: 1).cgColor)
        cg.fillPath()
        cg.addPath(path)
        cg.setStrokeColor(ink.cgColor)
        cg.setLineWidth(1.2)
        cg.strokePath()
    }

    // MARK: - Drawing

    private static func capsule(_ rect: CGRect) -> CGPath {
        let radius = max(0, min(rect.width, rect.height) / 2)
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private static func fill(_ cg: CGContext, size: CGSize, _ colors: [UIColor]) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
        cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
    }

    static func image(_ size: CGSize, draw: (CGContext, CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = 3
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext, size) }
    }
}
