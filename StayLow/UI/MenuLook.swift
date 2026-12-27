import CoreText
import SwiftUI

// The menus' look, after Home: ink outlines, raised letters, and the game's ball on every bar and
// switch. Design: Docs/menu-redesign.md. GameStyle's parts use these where `AppTheme.isOutlined`.

enum MenuInk {
    static let line = HomeColors.ink
    static let text = Color(hex: 0x1B1440)
    static let width: CGFloat = 3
}

/// An outlined box with a lip along its bottom. The lip is inside its frame.
struct MenuBox: View {
    let fill: Color
    let edge: Color
    var radius: CGFloat = 18
    var depth: CGFloat = 5
    var shine = 0.42
    var isPressed = false

    var body: some View {
        let line = MenuInk.width
        let inner = RoundedRectangle(cornerRadius: max(2, radius - line), style: .continuous)
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(MenuInk.line)
            inner.fill(edge).padding(line)
            // The shine is what shows of a light face above a lower one.
            inner.fill(fill)
                .overlay { inner.fill(.white.opacity(shine)) }
                .overlay { inner.fill(fill).offset(y: shine > 0 ? line : 0) }
                .clipShape(inner)
                .padding(line)
                .padding(.bottom, depth)
                .offset(y: isPressed ? depth - 1 : 0)
        }
    }
}

extension AppTheme {
    /// The box behind a team: the sky by day and by night, a step away from the page's own.
    var teamFill: Color { Color(hex: isLight ? 0x6CC3EE : 0x4354AE) }
    var teamEdge: Color { Color(hex: isLight ? 0x3587B5 : 0x25307A) }
    /// What's written straight on it.
    var onTeam: Color { isLight ? MenuInk.text : .white }
    /// The cursor in text fields: iOS's blue hardly shows on the night cards.
    var cursor: Color { isLight ? MenuInk.text : Color(hex: 0xFFD21F) }
}

/// One of the menus' drawn icons: Docs/menu-redesign/icons, or Home's (`home-…`).
struct MenuIcon: View {
    let name: String
    var size: CGFloat = 40

    init(_ name: String, size: CGFloat = 40) {
        self.name = name.hasPrefix("home-") ? name : "menu-" + name
        self.size = size
    }

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .frame(height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - Titles

/// A title's light top, main color and side.
struct TitleTint: Equatable {
    let light: Color
    let main: Color
    let edge: Color

    private init(_ light: UInt32, _ main: UInt32, _ edge: UInt32) {
        self.light = Color(hex: light)
        self.main = Color(hex: main)
        self.edge = Color(hex: edge)
    }

    static let blue = TitleTint(0x8CC4FF, 0x1466D8, 0x0A3A86)
    static let pink = TitleTint(0xFF9AD2, 0xE0389A, 0x8A1459)
    static let brown = TitleTint(0xFFC58A, 0xE07B2A, 0x8A4312)
    static let gold = TitleTint(0xFFE27A, 0xF7B500, 0xA86A00)
    static let sky = TitleTint(0x9BE2FF, 0x17A2E6, 0x0A5F8F)
    static let red = TitleTint(0xFF9A9F, 0xE23A45, 0x841019)
    static let orange = TitleTint(0xFFC98F, 0xFF8A1F, 0xA84E00)
    static let fire = TitleTint(0xFFD27A, 0xFF6A1F, 0x9A2B00)
    static let green = TitleTint(0xA8F07E, 0x3CC24A, 0x176B2B)
}

/// Raised letters with an ink outline, like Home's STAY LOW. Shrinks to the width it gets.
struct RaisedTitle: View {
    let text: String
    let size: CGFloat
    let tint: TitleTint

    var body: some View {
        let letters = Letters(text.uppercased(), size: size)
        Canvas { context, canvas in
            context.scaleBy(x: canvas.width / letters.size.width, y: canvas.width / letters.size.width)
            context.translateBy(x: letters.margin - letters.box.minX, y: letters.margin - letters.box.minY)
            func layer(_ y: CGFloat) -> Path { letters.path.offsetBy(dx: 0, dy: y) }
            let ink = StrokeStyle(lineWidth: letters.outline, lineJoin: .round)
            for y in stride(from: CGFloat(0), through: letters.depth, by: letters.depth / 3) {
                context.stroke(layer(y), with: .color(MenuInk.line), style: ink)
                context.fill(layer(y), with: .color(MenuInk.line))
            }
            for y in stride(from: letters.depth, to: 0, by: -1) {
                context.fill(layer(y), with: .color(tint.edge))
            }
            context.fill(letters.path, with: .linearGradient(
                Gradient(stops: [.init(color: tint.light, location: 0.1), .init(color: tint.main, location: 0.8)]),
                startPoint: CGPoint(x: 0, y: letters.box.minY), endPoint: CGPoint(x: 0, y: letters.box.maxY)
            ))
        }
        .aspectRatio(letters.size, contentMode: .fit)
        .frame(maxWidth: letters.size.width, maxHeight: letters.size.height)
        .accessibilityElement()
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
    }

    /// The text's outlines, with y down.
    private struct Letters {
        let path: Path
        let box: CGRect
        let outline: CGFloat
        let depth: CGFloat
        var margin: CGFloat { outline / 2 + 1 }

        var size: CGSize {
            CGSize(width: max(1, box.width + 2 * margin), height: max(1, box.height + 2 * margin + depth))
        }

        init(_ text: String, size: CGFloat) {
            outline = max(5, size * 0.25)
            depth = max(3, (size * 0.16).rounded())
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: text, attributes: [.font: UIFont.gameDisplay(size), .kern: size * 0.02]
            ))
            let all = CGMutablePath()
            for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
                let count = CTRunGetGlyphCount(run)
                guard count > 0,
                      let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] else { continue }
                var glyphs = [CGGlyph](repeating: 0, count: count)
                var places = [CGPoint](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRange(), &glyphs)
                CTRunGetPositions(run, CFRange(), &places)
                for (glyph, place) in zip(glyphs, places) {
                    if let shape = CTFontCreatePathForGlyph(font as! CTFont, glyph, nil) {
                        all.addPath(shape, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: place.x, ty: -place.y))
                    }
                }
            }
            path = Path(all)
            box = all.isEmpty ? CGRect(x: 0, y: 0, width: 1, height: size) : all.boundingBoxOfPath
        }
    }
}

// MARK: - Bars, sliders and switches

/// The game's bar filled up to its ball.
struct BallTrack: View {
    @Environment(\.appTheme) private var theme

    let fraction: CGFloat
    var ball: CGFloat = 20
    var height: CGFloat = 11

    var body: some View {
        GeometryReader { geo in
            let share = min(1, max(0, fraction))
            let x = share * geo.size.width
            ZStack(alignment: .bottomLeading) {
                bar(track, trackEdge)
                bar(Color(hex: 0xFFC71F), Color(hex: 0xE09A00))
                    .frame(width: share > 0 ? max(height, x) : 0)
                    .opacity(share > 0 ? 1 : 0)
                MenuIcon("ball", size: ball)
                    .offset(x: min(max(0, x - ball / 2), geo.size.width - ball), y: 1.5 - height)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: height + ball - 1)
    }

    private var track: Color { theme.isLight ? Color(hex: 0xCFE3F1) : Color(hex: 0x4D5FB4) }
    private var trackEdge: Color { theme.isLight ? Color(hex: 0xA9C9DD) : Color(hex: 0x3C4C9C) }

    private func bar(_ fill: Color, _ edge: Color) -> some View {
        Capsule().fill(edge)
            .overlay { Capsule().fill(fill).padding(.bottom, 3.5) }
            .frame(height: height)
    }
}

/// A slider with the ball for its handle. The system's own is on top, unseen, so dragging,
/// VoiceOver and the steps are as ever.
struct BallSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let onEditing: (Bool) -> Void

    var body: some View {
        let share = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        Slider(value: $value, in: range, step: step, onEditingChanged: onEditing)
            .opacity(0.02)
            .background {
                BallTrack(fraction: CGFloat(share), ball: 25, height: 12)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

/// Green or gray, with a ball that rolls across.
struct BallToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 8)
            BallSwitch(isOn: configuration.isOn)
        }
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
    }
}

struct BallSwitch: View {
    let isOn: Bool

    var body: some View {
        MenuBox(
            fill: Color(hex: isOn ? 0x7FDB4B : 0xC6D0DE), edge: Color(hex: isOn ? 0x3E8F1C : 0x97A4B8),
            radius: 17, depth: 4, shine: 0
        )
        .overlay(alignment: isOn ? .trailing : .leading) {
            ZStack {
                if isOn {
                    MenuIcon("ball", size: 26)
                } else {
                    Circle().fill(.white)
                        .overlay { Circle().strokeBorder(MenuInk.line, lineWidth: 2.5) }
                        .frame(width: 25, height: 25)
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 2)
        }
        .frame(width: 62, height: 34)
        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: isOn)
    }
}
