import CoreText
import SwiftUI

// The menus' look, after Home and the level map: white rims, a soft side below, a little shine, and
// the game's ball on every bar and switch. Design: Docs/menu-redesign.md. GameStyle's parts use these
// where `AppTheme.isOutlined`.

enum MenuInk {
    /// Around boxes and letters.
    static let rim = Color.white
    static let width: CGFloat = 2
    /// Thin lines and small shapes in drawings.
    static let line = Color(hex: 0x3A3456)
    static let text = Color(hex: 0x1B1440)
    static let shadow = Color(hex: 0x14103C).opacity(0.14)
    /// The top corners of a sheet, as the shop's.
    static let sheetCorner: CGFloat = 28
}

/// A rounded box. Wide, low ones have round ends when `isKey`.
struct MenuShape: Shape {
    let radius: CGFloat
    var isKey = false

    func path(in rect: CGRect) -> Path {
        let round = isKey && rect.height <= 76 && rect.width >= rect.height * 1.5
        let most = min(rect.width, rect.height) / 2
        let corner = max(0, round ? most : min(radius, most))
        // Continuous corners this big would leave the ends a little square.
        return Path(roundedRect: rect, cornerRadius: corner, style: corner > most - 3 ? .circular : .continuous)
    }
}

/// A box with a white rim and a side along its bottom. The side is inside its frame.
struct MenuBox: View {
    let fill: Color
    let edge: Color
    var radius: CGFloat = 18
    var depth: CGFloat = 5
    /// 0 for a card, which is flat and plain.
    var shine = 0.42
    var isPressed = false
    var isKey = false
    var rim = MenuInk.rim

    var body: some View {
        let line = MenuInk.width
        let shape = MenuShape(radius: radius, isKey: isKey)
        let inner = MenuShape(radius: max(2, radius - line), isKey: isKey)
        ZStack {
            // Its color runs into the side, so the side is never too dark.
            shape.fill(edge)
                .overlay { shape.fill(fill.opacity(0.3)) }
                .padding(.top, depth)
                .padding(.bottom, depth * 0.2)
                .shadow(color: MenuInk.shadow, radius: 3, y: 2)
            ZStack {
                shape.fill(rim)
                inner.fill(fill)
                    .overlay {
                        if shine > 0 {
                            inner.fill(LinearGradient(
                                stops: [.init(color: .white.opacity(shine * 0.7), location: 0), .init(color: .white.opacity(0), location: 0.6)],
                                startPoint: .top, endPoint: .bottom
                            ))
                        }
                    }
                    .padding(line)
            }
            .padding(.bottom, depth)
            .offset(y: isPressed ? depth - 1 : 0)
        }
    }
}

extension AppTheme {
    /// Around cards: white, or a soft blue at night, where white would shout.
    var cardRim: Color { isLight ? MenuInk.rim : Color(hex: 0x7483D6) }
    /// The box behind a team: the sky by day and by night, a step away from the page's own.
    var teamFill: Color { Color(hex: isLight ? 0x6CC3EE : 0x4354AE) }
    var teamEdge: Color { Color(hex: isLight ? 0x3587B5 : 0x25307A) }
    /// What's written straight on it.
    var onTeam: Color { isLight ? MenuInk.text : .white }
    /// Behind a sheet of cards: by day a soft blue, so the white cards stand out from it.
    var sheetFill: Color { isLight ? Color(hex: 0xE4ECF8) : panelFill }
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

    init(_ light: UInt32, _ main: UInt32, _ edge: UInt32) {
        self.light = Color(hex: light)
        self.main = Color(hex: main)
        self.edge = Color(hex: edge)
    }

    static let blue = TitleTint(0x5F9FF8, 0x2F7BEC, 0x1F58B8)
    static let pink = TitleTint(0xF77FC2, 0xE850A4, 0xB5307C)
    static let brown = TitleTint(0xEDAE74, 0xD98540, 0x9C5520)
    static let gold = TitleTint(0xFFDA6A, 0xFFC52E, 0xD9950F)
    static let sky = TitleTint(0x7DD3F7, 0x3FB4EC, 0x1C81B5)
    static let red = TitleTint(0xFA8285, 0xF04B50, 0xBC2C36)
    static let orange = TitleTint(0xFFB061, 0xFF9433, 0xCC6410)
    static let fire = TitleTint(0xFFB25C, 0xFF7F38, 0xC24A10)
    static let green = TitleTint(0x7DDC6E, 0x48BD57, 0x23853A)
}

/// Raised letters with a white rim, like Home's STAY LOW. Shrinks to the width it gets.
struct RaisedTitle: View {
    let text: String
    let size: CGFloat
    let tint: TitleTint

    var body: some View {
        let letters = Letters(text.uppercased(), size: size)
        Canvas { context, canvas in
            context.scaleBy(x: canvas.width / letters.size.width, y: canvas.width / letters.size.width)
            context.translateBy(x: letters.margin - letters.box.minX, y: letters.margin - letters.box.minY)
            let rim = StrokeStyle(lineWidth: letters.outline, lineJoin: .round)
            for y in stride(from: letters.depth, to: 0, by: -1) {
                let side = letters.path.offsetBy(dx: 0, dy: y)
                context.stroke(side, with: .color(tint.edge), style: rim)
                context.fill(side, with: .color(tint.edge))
            }
            context.stroke(letters.path, with: .color(MenuInk.rim), style: rim)
            context.fill(letters.path, with: .linearGradient(
                Gradient(stops: [.init(color: tint.light, location: 0), .init(color: tint.main, location: 0.65)]),
                startPoint: CGPoint(x: 0, y: letters.box.minY), endPoint: CGPoint(x: 0, y: letters.box.maxY)
            ))
        }
        .aspectRatio(letters.size, contentMode: .fit)
        .frame(maxWidth: letters.size.width, maxHeight: letters.size.height)
        .shadow(color: MenuInk.shadow, radius: 2, y: 3)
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
            outline = max(3, size * 0.115)
            depth = max(3, (size * 0.11).rounded())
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
                road
                if share > 0 {
                    Capsule().fill(Color(hex: 0xE09A00))
                        .overlay { Capsule().fill(Color(hex: 0xFFC930)).padding(.bottom, 1.5) }
                        .frame(width: max(height, x) - 3, height: height - 3.5)
                        .offset(x: 1.5, y: -1.5)
                }
                MenuIcon("ball", size: ball)
                    .offset(x: min(max(0, x - ball / 2), geo.size.width - ball), y: 1.5 - height)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: height + ball - 1)
    }

    /// The empty part, like the level map's road with its dotted line.
    private var road: some View {
        let isDay = theme.isLight
        return Capsule().fill(Color(hex: isDay ? 0xD9BE8E : 0x5E70C9))
            .overlay {
                Capsule().fill(Color(hex: isDay ? 0xFFF4DC : 0x3A489B))
                    .padding(EdgeInsets(top: 1.5, leading: 1, bottom: 1, trailing: 1))
            }
            .overlay {
                Path { path in
                    path.move(to: CGPoint(x: 8, y: height / 2))
                    path.addLine(to: CGPoint(x: 1000, y: height / 2))
                }
                .stroke(Color(hex: isDay ? 0xCDAE78 : 0x7382D6), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [0, 5]))
                .padding(.trailing, 6)
                .clipped()
            }
            .frame(height: height)
    }
}

/// Something round and low to stand on: an icon's plate or a player's place.
struct MenuPlate: View {
    let fill: Color
    let edge: Color

    var body: some View {
        ZStack {
            Ellipse().fill(edge).padding(.top, 3)
            Ellipse().fill(fill).padding(.bottom, 3)
        }
        .accessibilityHidden(true)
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
            fill: Color(hex: isOn ? 0x4FC45E : 0xC6D0DE), edge: Color(hex: isOn ? 0x1F7A34 : 0x97A4B8),
            radius: 17, depth: 4, shine: 0, isKey: true
        )
        .overlay(alignment: isOn ? .trailing : .leading) {
            ZStack {
                if isOn {
                    MenuIcon("ball", size: 26)
                } else {
                    Circle().fill(.white)
                        .shadow(color: MenuInk.shadow, radius: 1.5, y: 1.5)
                        .frame(width: 25, height: 25)
                }
            }
            .padding(.horizontal, 3)
            .padding(.bottom, 4)
        }
        .frame(width: 62, height: 34)
        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: isOn)
    }
}
