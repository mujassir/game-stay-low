import SwiftUI
import UIKit

/// A shared score: a GIF that loops without a seam. The season shield turns while light crosses it, gold
/// rings and rays go out behind it, and the player asks "Can you beat it?". The first picture already shows
/// everything, for apps that only show that one. Android: ui/ScoreCard.kt, the same places and times.
///
/// Made on the main thread, where SwiftUI draws what stays the same once; `gif()` takes a moment and runs on any.
struct ScoreCard: @unchecked Sendable {
    /// Half of the card's own size: small enough to send.
    static let width = Int(ShareCard.size.width) / 2
    static let height = Int(ShareCard.size.height) / 2
    static let frames = 36
    /// Hundredths of a second for each picture.
    private static let delay = 8

    fileprivate static let bubbleY: CGFloat = 1050
    fileprivate static let bubbleTip: CGFloat = 262
    private static let center = ShareCard.size.width / 2
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Around the shield: where, and when they light up.
    private static let stars: [(x: CGFloat, y: CGFloat, start: CGFloat)] = [
        (-350, -150, 0), (350, -130, 0.25), (-325, 170, 0.55), (330, 150, 0.75), (-420, 10, 0.4), (420, 20, 0.9)
    ]

    private let art: ShieldArt
    /// The shield's size and middle: a crown or wings keep clear of the title, and all stand on one line.
    private let unit: CGFloat
    private let middle: CGFloat
    private let tint: UIColor
    private let hasName: Bool
    private let front: UIImage
    private let bubble: UIImage

    @MainActor init?(name: String?, avatar: String?, score: Int, bars: Int, rank: SeasonRank, isNewBest: Bool) {
        guard let art = ShieldArt(rank: rank),
              let front = ShareCard.image(
                ScoreCardFront(name: name, avatar: avatar, score: score, bars: bars, rank: rank, isNewBest: isNewBest), scale: 0.5, isOpaque: false
              ),
              let bubble = ShareCard.image(ScoreCardBubble(name: name), scale: 0.5, isOpaque: false)
        else { return nil }
        self.art = art
        self.front = front
        self.bubble = bubble
        unit = min(6.45, 448 / (art.bottom - art.top))
        middle = 560 - art.bottom * unit
        tint = UIColor(rank.tier.titleTint.light)
        hasName = name != nil
    }

    func gif() -> Data? {
        // One palette for the whole loop, so still parts never flicker.
        let palette = GifPalette()
        for index in stride(from: 0, to: Self.frames, by: Self.frames / 6) {
            guard let pixels = pixels(at: index) else { return nil }
            palette.count(pixels)
        }
        var writer = GifWriter(width: Self.width, height: Self.height, palette: palette, delay: Self.delay)
        for index in 0..<Self.frames {
            guard let pixels = pixels(at: index) else { return nil }
            writer.add(pixels)
        }
        return writer.finished()
    }

    /// RGBA bytes of one picture.
    private func pixels(at index: Int) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: Self.width * Self.height * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: Self.width * 4,
                space: Self.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            // 1080 × 1350 with y down, as UIKit draws.
            context.translateBy(x: 0, y: CGFloat(Self.height))
            context.scaleBy(x: 0.5, y: -0.5)
            context.interpolationQuality = .high
            UIGraphicsPushContext(context)
            autoreleasepool { draw(in: context, at: CGFloat(index) / CGFloat(Self.frames)) }
            UIGraphicsPopContext()
            return true
        }
        return isDrawn ? pixels : nil
    }

    /// `t` is the part of the loop, 0 to 1.
    private func draw(in context: CGContext, at t: CGFloat) {
        let turn = 2 * CGFloat.pi
        let whole = CGRect(origin: .zero, size: ShareCard.size)

        context.saveGState()
        context.translateBy(x: Self.center, y: middle)
        glow(
            in: context, radius: 1_010, colors: [Self.color(0x3D63D6), Self.color(0x24307E), Self.color(0x12123F)], stops: [0, 0.5, 1],
            options: .drawsAfterEndLocation
        )

        // Twelve rays, which move on by one.
        context.saveGState()
        for index in 0..<12 {
            let angle = (CGFloat(index) + t) / 12 * turn
            context.move(to: .zero)
            context.addLine(to: CGPoint(x: 1_100 * cos(angle - 0.13), y: 1_100 * sin(angle - 0.13)))
            context.addLine(to: CGPoint(x: 1_100 * cos(angle + 0.13), y: 1_100 * sin(angle + 0.13)))
            context.closePath()
        }
        context.clip()
        glow(in: context, radius: 640, colors: [light(0.34), light(0.34), light(0)], stops: [0, 0.2, 1])
        context.restoreGState()

        for index in 0..<3 {
            let part = (t + CGFloat(index) / 3).truncatingRemainder(dividingBy: 1)
            let radius = 150 + part * 330
            context.setStrokeColor(Self.color(0xFFD62E).copy(alpha: min(1, part * 6) * pow(1 - part, 1.3))!)
            context.setLineWidth(22 * (1 - part) + 3)
            context.strokeEllipse(in: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
        }
        glow(in: context, radius: 320, colors: [light(0.54), light(0)], stops: [0, 1])
        for place in Self.stars { star(in: context, x: place.x, y: place.y, size: 34 * Self.swell(t, from: place.start, for: 0.4)) }
        shield(in: context, at: t)
        star(in: context, x: 24 * unit, y: -25 * unit, size: 68 * Self.swell(t, from: 0.48, for: 0.3), turn: t * 3)
        context.restoreGState()

        front.draw(in: whole)
        // The question beats twice.
        let beat = 1 + 0.045 * (Self.swell(t, from: 0.05, for: 0.16) + Self.swell(t, from: 0.55, for: 0.16))
        let hold = CGPoint(x: hasName ? Self.bubbleTip : Self.center, y: Self.bubbleY)
        context.saveGState()
        context.translateBy(x: hold.x, y: hold.y)
        context.scaleBy(x: beat, y: beat)
        bubble.draw(in: whole.offsetBy(dx: -hold.x, dy: -hold.y))
        context.restoreGState()
    }

    private func shield(in context: CGContext, at t: CGFloat) {
        context.saveGState()
        context.scaleBy(x: unit * cos(0.5 * sin(t * 2 * .pi)), y: unit)
        art.picture.draw(in: CGRect(x: -art.half, y: art.top, width: art.half * 2, height: art.bottom - art.top))
        let part = (t - 0.1) / 0.5
        if (0...1).contains(part) {
            let x = -43 + 86 * part * part * (3 - 2 * part)
            let white = UIColor.white
            context.addPath(art.body)
            context.clip()
            if let band = CGGradient(
                colorsSpace: Self.space, colors: [white.withAlphaComponent(0).cgColor, white.withAlphaComponent(0.88).cgColor, white.withAlphaComponent(0).cgColor] as CFArray,
                locations: [0, 0.5, 1]
            ) {
                context.drawLinearGradient(band, start: CGPoint(x: x - 10, y: -2), end: CGPoint(x: x + 10, y: 2), options: [])
            }
        }
        context.restoreGState()
    }

    private func glow(in context: CGContext, radius: CGFloat, colors: [CGColor], stops: [CGFloat], options: CGGradientDrawingOptions = []) {
        guard let gradient = CGGradient(colorsSpace: Self.space, colors: colors as CFArray, locations: stops) else { return }
        context.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: options)
    }

    private func star(in context: CGContext, x: CGFloat, y: CGFloat, size: CGFloat, turn: CGFloat = 0) {
        guard size >= 0.5 else { return }
        let path = CGMutablePath()
        for index in 0..<8 {
            let radius = index.isMultiple(of: 2) ? size : size * 0.24
            let angle = CGFloat(index) * .pi / 4 + turn
            let point = CGPoint(x: x + radius * sin(angle), y: y - radius * cos(angle))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        context.addPath(path)
        context.setFillColor(UIColor.white.cgColor)
        context.fillPath()
    }

    private func light(_ alpha: CGFloat) -> CGColor { tint.withAlphaComponent(alpha).cgColor }

    private static func color(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    /// Up and away again between `start` and `start + length`, else 0.
    private static func swell(_ t: CGFloat, from start: CGFloat, for length: CGFloat) -> CGFloat {
        let part = (t - start + 1).truncatingRemainder(dividingBy: 1) / length
        return part < 1 ? max(0, sin(part * .pi)) : 0
    }
}

/// The words, the face and the stores, on 1080 × 1350.
private struct ScoreCardFront: View {
    let name: String?
    let avatar: String?
    let score: Int
    let bars: Int
    let rank: SeasonRank
    let isNewBest: Bool

    private let middle = ShareCard.size.width / 2

    var body: some View {
        ZStack {
            RaisedTitle(text: "Stay Low", size: 50, tint: .blue).position(x: middle, y: 62)
            RaisedTitle(text: rank.name, size: 80, tint: rank.tier.titleTint).position(x: middle, y: 632)
            if isNewBest {
                line("NEW BEST!", y: 715, font: .gameDisplay(42), color: Color(hex: 0xFFD62E))
            } else {
                line("MY SCORE", y: 715, font: .gameLabel(32), color: Color(hex: 0xB9CCFF))
            }
            line(score.formatted(), y: 806, font: .gameDisplay(150), color: .white)
            barsPill.position(x: middle, y: 912)
            if let name { ShareFace(name: name, avatar: avatar, size: 144).position(x: 165, y: ScoreCard.bubbleY) }
            line("staylow.io", y: 1174, font: .gameDisplay(38), color: .white)
            ShareStores().position(x: middle, y: 1262)
        }
    }

    /// Three little bars and how many were cleared.
    private var barsPill: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(Color(hex: 0xF24F52)).frame(width: 41, height: 11)
                Capsule().fill(Color(hex: 0x3A86FF)).frame(width: 41, height: 11).offset(x: 21)
                Capsule().fill(Color(hex: 0x48BD57)).frame(width: 41, height: 11)
            }
            .frame(width: 62, alignment: .leading)
            Text("\(ShareText.bars(bars)) cleared").font(.gameLabel(34)).foregroundStyle(.white).fixedSize()
        }
        .padding(.horizontal, 32)
        .frame(height: 66)
        .background(.white.opacity(0.14), in: Capsule())
    }

    private func line(_ text: String, y: CGFloat, font: Font, color: Color) -> some View {
        Text(text).font(font).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.3).frame(width: 960).position(x: middle, y: y)
    }
}

/// What the player says. Without a name it is nobody's, so it stands in the middle.
private struct ScoreCardBubble: View {
    let name: String?

    var body: some View {
        let middle = name == nil ? ShareCard.size.width / 2 : 650
        let y = ScoreCard.bubbleY
        ZStack {
            if name != nil {
                Path { path in
                    path.move(to: CGPoint(x: ScoreCard.bubbleTip, y: y))
                    path.addLine(to: CGPoint(x: 312, y: y - 32))
                    path.addLine(to: CGPoint(x: 312, y: y + 32))
                    path.closeSubpath()
                }
                .fill(.white)
            }
            RoundedRectangle(cornerRadius: 50).fill(.white).frame(width: 700, height: 150).position(x: middle, y: y)
            if let name { line(name, size: 32, color: Color(hex: 0x1C81B5)).position(x: middle, y: y - 40) }
            line("Can you beat it?", size: 76, color: Color(hex: 0x1B1440)).position(x: middle, y: name == nil ? y : y + 21)
        }
    }

    private func line(_ text: String, size: CGFloat, color: Color) -> some View {
        Text(text).font(.gameLabel(size)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.3).frame(width: 610)
    }
}
