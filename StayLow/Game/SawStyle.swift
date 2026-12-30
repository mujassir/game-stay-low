import SpriteKit
import UIKit

/// Steel saw blades standing half out of a glossy red base, along the bottom of the playfield.
enum SawStyle {
    static let bladeSide: CGFloat = 46
    static let bladeSpacing: CGFloat = 30
    static let baseHeight: CGFloat = 14

    private static let outline = UIColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 1)

    static let bladeTexture: SKTexture = {
        let texture = SKTexture(image: bladeImage)
        texture.filteringMode = .linear
        return texture
    }()

    static func baseTexture(width: CGFloat) -> SKTexture {
        SKTexture(image: image(size: CGSize(width: width, height: baseHeight)) { drawBase(in: $0, size: $1) })
    }

    /// Blade centers along a width, with one at each end cut off by the edge.
    static func bladeCenters(width: CGFloat) -> [CGFloat] {
        let count = max(1, Int((width / bladeSpacing).rounded()))
        let step = width / CGFloat(count)
        return (0...count).map { CGFloat($0) * step }
    }

    // Saw bars: whole blades, their teeth out above and below a thin rounded body.
    static let barBladeSide: CGFloat = 30
    static let barBladeSpacing: CGFloat = 26
    /// Thinner than a plain bar, on the same middle line.
    static let barBodyHeight: CGFloat = 8

    static func barTexture(width: CGFloat) -> SKTexture {
        SKTexture(image: image(size: CGSize(width: width, height: barBodyHeight)) { drawBar(in: $0, size: $1) })
    }

    /// Blade centers along a saw bar, all inside its ends.
    static func barBladeCenters(width: CGFloat) -> [CGFloat] {
        let run = max(0, width - barBladeSide)
        let gaps = max(1, Int((run / barBladeSpacing).rounded()))
        return (0...gaps).map { barBladeSide / 2 + run / CGFloat(gaps) * CGFloat($0) }
    }

    /// Still picture of a saw bar for the menus: the blades, then the body over their middle.
    static func barImage(width: CGFloat) -> UIImage {
        image(size: CGSize(width: width, height: barBladeSide)) { cg, _ in
            for (i, x) in barBladeCenters(width: width).enumerated() {
                let rect = CGRect(x: x - barBladeSide / 2, y: 0, width: barBladeSide, height: barBladeSide)
                (i.isMultiple(of: 2) ? bladeImage : mirroredBladeImage).draw(in: rect)
            }
            cg.translateBy(x: 0, y: (barBladeSide - barBodyHeight) / 2)
            drawBar(in: cg, size: CGSize(width: width, height: barBodyHeight))
        }
    }

    /// Still picture of the whole saw for SwiftUI drawings.
    static func stripImage(width: CGFloat, height: CGFloat) -> UIImage {
        image(size: CGSize(width: width, height: height)) { _, _ in
            for (i, x) in bladeCenters(width: width).enumerated() {
                let rect = CGRect(x: x - bladeSide / 2, y: 0, width: bladeSide, height: bladeSide)
                (i.isMultiple(of: 2) ? bladeImage : mirroredBladeImage).draw(in: rect)
            }
            image(size: CGSize(width: width, height: baseHeight)) { drawBase(in: $0, size: $1) }
                .draw(at: CGPoint(x: 0, y: height - baseHeight))
        }
    }

    private static let bladeImage = image(size: CGSize(width: bladeSide, height: bladeSide)) { cg, size in
        drawBlade(in: cg, side: size.width)
    }

    private static let mirroredBladeImage = image(size: CGSize(width: bladeSide, height: bladeSide)) { cg, size in
        cg.translateBy(x: size.width, y: 0)
        cg.scaleBy(x: -1, y: 1)
        drawBlade(in: cg, side: size.width)
    }

    private static func image(size: CGSize, draw: (CGContext, CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = 3
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext, size) }
    }

    private static func drawBlade(in cg: CGContext, side: CGFloat) {
        let center = CGPoint(x: side / 2, y: side / 2)
        let tip = side / 2 - 1
        let root = tip * 0.74
        let teeth = 12
        let step = 2 * CGFloat.pi / CGFloat(teeth)
        func point(_ angle: CGFloat, _ radius: CGFloat) -> CGPoint {
            CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }

        // Hooked teeth: a curved back up to the tip, then a straight face down.
        let path = CGMutablePath()
        path.move(to: point(0, root))
        for i in 0..<teeth {
            let a = CGFloat(i) * step
            path.addQuadCurve(to: point(a + step * 0.86, tip), control: point(a + step * 0.36, tip * 0.94))
            path.addLine(to: point(a + step, root))
        }
        path.closeSubpath()

        // Same light on every side, so it doesn't turn with the blade.
        cg.saveGState()
        cg.addPath(path)
        cg.clip()
        let steel = [
            UIColor(white: 0.60, alpha: 1).cgColor,
            UIColor(red: 0.80, green: 0.82, blue: 0.87, alpha: 1).cgColor,
            UIColor(red: 0.95, green: 0.96, blue: 0.99, alpha: 1).cgColor
        ]
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: steel as CFArray,
            locations: [0.2, 0.7, 1]
        ) {
            cg.drawRadialGradient(
                gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: tip, options: []
            )
        }
        cg.restoreGState()

        cg.setStrokeColor(UIColor(red: 0.42, green: 0.44, blue: 0.52, alpha: 1).cgColor)
        cg.setLineWidth(1.2)
        cg.strokeEllipse(in: CGRect(x: center.x - tip * 0.52, y: center.y - tip * 0.52, width: tip * 1.04, height: tip * 1.04))

        cg.addPath(path)
        cg.setStrokeColor(outline.cgColor)
        cg.setLineWidth(1.6)
        cg.setLineJoin(.round)
        cg.strokePath()
    }

    private static func drawBar(in cg: CGContext, size: CGSize) {
        let bounds = CGRect(origin: .zero, size: size)
        cg.saveGState()
        cg.addPath(CGPath(roundedRect: bounds, cornerWidth: size.height / 2, cornerHeight: size.height / 2, transform: nil))
        cg.clip()
        drawBase(in: cg, size: size)
        cg.restoreGState()
        let edge = bounds.insetBy(dx: 0.75, dy: 0.75)
        cg.addPath(CGPath(roundedRect: edge, cornerWidth: edge.height / 2, cornerHeight: edge.height / 2, transform: nil))
        cg.setStrokeColor(outline.cgColor)
        cg.setLineWidth(1.5)
        cg.strokePath()
    }

    private static func drawBase(in cg: CGContext, size: CGSize) {
        let bounds = CGRect(origin: .zero, size: size)
        let red = [
            UIColor(red: 1.0, green: 0.36, blue: 0.36, alpha: 1).cgColor,
            UIColor(red: 0.84, green: 0.14, blue: 0.18, alpha: 1).cgColor,
            UIColor(red: 0.56, green: 0.06, blue: 0.11, alpha: 1).cgColor
        ]
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: red as CFArray, locations: [0, 0.45, 1]
        ) {
            cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }

        // Warning stripes.
        cg.setFillColor(UIColor.black.withAlphaComponent(0.22).cgColor)
        var x = -size.height
        while x < size.width {
            cg.move(to: CGPoint(x: x, y: size.height))
            cg.addLine(to: CGPoint(x: x + size.height, y: 0))
            cg.addLine(to: CGPoint(x: x + size.height + 10, y: 0))
            cg.addLine(to: CGPoint(x: x + 10, y: size.height))
            cg.closePath()
            cg.fillPath()
            x += 20
        }

        // Gloss under a dark top edge.
        cg.setFillColor(UIColor.white.withAlphaComponent(0.45).cgColor)
        cg.fill(CGRect(x: 0, y: 1.6, width: bounds.width, height: 1.6))
        cg.setFillColor(outline.cgColor)
        cg.fill(CGRect(x: 0, y: 0, width: bounds.width, height: 1.6))
    }
}
