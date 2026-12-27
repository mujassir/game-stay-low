import SpriteKit

// Colors the playfield uses for the looks sold in the Shop. Each must read clearly
// in Light and Dark appearance; the ball, saw and danger line never change.

extension BarStyle {
    struct Colors {
        let fill: SKColor
        /// Edge; clear for none.
        let edge: SKColor
        let edgeWidth: CGFloat
    }

    /// `ink` is the playfield's own bar color, used by Classic.
    func colors(isLight: Bool, ink: SKColor) -> Colors {
        func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> SKColor {
            SKColor(red: r, green: g, blue: b, alpha: 1)
        }
        switch self {
        case .classic:
            return Colors(fill: ink, edge: .clear, edgeWidth: 0)
        case .neon:
            return isLight
                ? Colors(fill: rgb(0.0, 0.62, 0.56), edge: rgb(0.0, 0.38, 0.34), edgeWidth: 1.5)
                : Colors(fill: rgb(0.05, 0.95, 0.85), edge: rgb(0.70, 1.0, 0.97), edgeWidth: 1.5)
        case .wood:
            return isLight
                ? Colors(fill: rgb(0.55, 0.35, 0.18), edge: rgb(0.35, 0.21, 0.10), edgeWidth: 1.5)
                : Colors(fill: rgb(0.70, 0.48, 0.28), edge: rgb(0.88, 0.68, 0.45), edgeWidth: 1.5)
        case .ice:
            return isLight
                ? Colors(fill: rgb(0.45, 0.72, 0.95), edge: rgb(0.18, 0.45, 0.75), edgeWidth: 1.5)
                : Colors(fill: rgb(0.62, 0.85, 1.0), edge: .white, edgeWidth: 1.5)
        case .candy:
            return isLight
                ? Colors(fill: rgb(1.0, 0.42, 0.68), edge: rgb(0.75, 0.15, 0.42), edgeWidth: 1.5)
                : Colors(fill: rgb(1.0, 0.45, 0.70), edge: .white, edgeWidth: 1.5)
        }
    }
}

extension BurstStyle {
    struct Palette {
        /// First and second shockwave.
        let waves: (SKColor, SKColor)
        /// Rays take these in turn.
        let rays: [SKColor]
        /// Bar pieces; nil keeps the bar's own color.
        let pieces: [SKColor]?
        let flash: SKColor
    }

    var palette: Palette {
        func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> SKColor {
            SKColor(red: r, green: g, blue: b, alpha: 1)
        }
        let gold = rgb(1.0, 0.84, 0.18)
        let orange = rgb(1.0, 0.56, 0.06)
        switch self {
        case .classic:
            return Palette(waves: (orange, gold), rays: [gold, orange], pieces: nil, flash: gold)
        case .fireworks:
            let colors = [rgb(1.0, 0.27, 0.35), gold, rgb(0.30, 0.85, 0.40), rgb(0.25, 0.65, 1.0), rgb(0.80, 0.45, 1.0)]
            return Palette(waves: (rgb(1.0, 0.27, 0.35), rgb(0.25, 0.65, 1.0)), rays: colors, pieces: colors, flash: .white)
        case .gemShatter:
            let purples = [rgb(0.70, 0.18, 1.0), rgb(0.87, 0.58, 1.0), rgb(0.50, 0.05, 0.86)]
            return Palette(waves: (rgb(0.50, 0.05, 0.86), rgb(0.87, 0.58, 1.0)), rays: purples, pieces: purples, flash: rgb(0.80, 0.51, 1.0))
        case .lightning:
            let blues: [SKColor] = [.white, rgb(0.55, 0.85, 1.0), rgb(0.20, 0.55, 1.0)]
            return Palette(waves: (rgb(0.20, 0.55, 1.0), .white), rays: blues, pieces: nil, flash: rgb(0.70, 0.90, 1.0))
        }
    }
}
