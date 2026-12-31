import SwiftUI

// Career, season and skills (#15, #29, #31): the badges, the page with its three tabs, the rows
// on Game Over and the popups. Rules: Game/Ladders.swift and Game/Skills.swift.

// MARK: - Colors

extension CareerTitle {
    var tint: TitleTint {
        switch self {
        case .novice: return TitleTint(0xB9C4DE, 0x8E9BBD, 0x5F6C8F)
        case .rookie: return .green
        case .striker: return .blue
        case .veteran: return .red
        case .elite: return TitleTint(0xA97BFA, 0x7A3CF0, 0x45199C)
        case .master: return .gold
        case .legend: return TitleTint(0x4A3F8C, 0x1B1440, 0x0A0722)
        }
    }

    /// What the title gives: a higher top level for abilities, and for two of them a ball weight.
    var weight: BallWeight? { BallWeight.allCases.first { $0.title == self && $0 != .standard } }
}

extension SeasonTier {
    var tint: TitleTint {
        switch self {
        case .bronze: return TitleTint(0xE3A772, 0xC9803E, 0x8A5220)
        case .silver: return TitleTint(0xE2E8F4, 0xB8C2D6, 0x7C879F)
        case .gold: return .gold
        case .diamond: return TitleTint(0x9BE2FF, 0x4FC8FF, 0x1C81B5)
        case .platinum: return TitleTint(0xC9F3EC, 0x8FDCCF, 0x3E9E90)
        case .ace: return TitleTint(0x4A3F8C, 0x1B1440, 0x0A0722)
        }
    }

    /// For big letters: navy does not read as a title, so Ace is written in gold like Legend.
    var titleTint: TitleTint { self == .ace ? .gold : tint }
}

extension BarKind {
    var color: Color {
        switch self {
        case .plain: return Color(hex: 0x40B6ED)
        case .narrow: return Color(hex: 0x40B6ED)
        case .hot: return Color(hex: 0xF24F52)
        case .saw: return Color(hex: 0xD6242E)
        default: return hurdle.map { Color(uiColor: $0.color) } ?? Color(hex: 0x40B6ED)
        }
    }
}

extension Season {
    /// "January", from "2027-01".
    static func monthName(_ month: String) -> String {
        let parts = month.split(separator: "-")
        guard parts.count == 2, let number = Int(parts[1]), (1...12).contains(number) else { return month }
        return DateFormatter().standaloneMonthSymbols[number - 1].capitalized
    }
}

// MARK: - Badges

/// The colors of one badge: the shine on top, the body, the dark inset and the bottom edge.
private struct BadgeInk {
    let light: Color
    let main: Color
    let inset: Color
    let shadow: Color
    var rim: Color = .white
    var mark: Color = .white
    var wing: Color?
    var wingMid: Color?

    init(_ light: UInt32, _ main: UInt32, _ inset: UInt32, _ shadow: UInt32) {
        self.light = Color(hex: light)
        self.main = Color(hex: main)
        self.inset = Color(hex: inset)
        self.shadow = Color(hex: shadow)
    }
}

/// Shapes the shield and the trophy share. Units: the shield's body is 52 tall, around (0, 0).
private enum BadgeArt {
    static let gold = Color(hex: 0xFFC52E)
    static let mirror = CGAffineTransform(scaleX: -1, y: 1)

    static func polygon(_ points: [CGFloat]) -> Path {
        Path { path in
            for index in stride(from: 0, to: points.count, by: 2) {
                let point = CGPoint(x: points[index], y: points[index + 1])
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }

    /// A star of `points` tips around `center`.
    static func star(points: Int, outer: CGFloat, inner: CGFloat, turn: CGFloat = 0, center: CGPoint = .zero) -> Path {
        var corners: [CGFloat] = []
        for index in 0..<(points * 2) {
            let angle = .pi * CGFloat(index) / CGFloat(points) + turn - .pi / 2
            let radius = index.isMultiple(of: 2) ? outer : inner
            corners += [center.x + radius * cos(angle), center.y + radius * sin(angle)]
        }
        return polygon(corners)
    }

    /// The path and its mirror image.
    static func both(_ path: Path) -> Path {
        var pair = path
        pair.addPath(path.applying(mirror))
        return pair
    }

    /// Wing feathers on the right side, top first.
    static let feathers = [
        polygon([20, -16, 40, -27, 36, -12, 22, -4]),
        polygon([21, -7, 41, -10, 35, 2, 22, 5]),
        polygon([21, 3, 36, 6, 29, 15, 20, 13]),
    ]
    static let blade = polygon([22, -10, 32, -17, 31, 0, 23, 7])
    static let crown = polygon([-13, -27, -15, -41, -7, -34, 0, -45, 7, -34, 15, -41, 13, -27])
    static let smallStar = star(points: 5, outer: 9, inner: 4.4)

    /// A filled shape with a rim around it.
    static func plate(_ context: GraphicsContext, _ path: Path, fill: Color, rim: Color = .white, width: CGFloat) {
        context.stroke(path, with: .color(rim), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        context.fill(path, with: .color(fill))
    }

    static func wings(_ context: GraphicsContext, count: Int, tip: Color, mid: Color, shift: CGAffineTransform = .identity, rim: CGFloat) {
        for index in stride(from: count - 1, through: 0, by: -1) {
            plate(context, both(feathers[index].applying(shift)), fill: index == 1 ? mid : tip, width: rim)
        }
    }
}

extension CareerTitle {
    fileprivate var ink: BadgeInk {
        switch self {
        case .novice: return BadgeInk(0xC9D3EA, 0x8E9BBD, 0x5F6C8F, 0x47526F)
        case .rookie: return BadgeInk(0x8FE89B, 0x3CB85A, 0x1F7A36, 0x145A27)
        case .striker: return BadgeInk(0x7CCBFF, 0x2F93EE, 0x1B5FA8, 0x134680)
        case .veteran: return BadgeInk(0xFF9EA0, 0xF24F52, 0xA8262A, 0x7D171B)
        case .elite: return BadgeInk(0xC4A4FF, 0x7A3CF0, 0x45199C, 0x2F0F70)
        case .master:
            var ink = BadgeInk(0xFFF0A8, 0xFFCB2E, 0x9A5B00, 0x7A4600)
            ink.mark = Color(hex: 0xFFE27A)
            ink.wing = Color(hex: 0xFFE27A)
            ink.wingMid = Color(hex: 0xFFB400)
            return ink
        case .legend:
            var ink = BadgeInk(0x5A4DA8, 0x2A2060, 0x0F0A2E, 0x05030F)
            ink.rim = BadgeArt.gold
            ink.mark = BadgeArt.gold
            ink.wing = BadgeArt.gold
            ink.wingMid = BadgeArt.gold
            return ink
        }
    }

    /// The shield's own outline: it gains points, blades and wings with the title.
    fileprivate var body: Path {
        switch self {
        case .novice:
            return Path { path in
                path.move(to: CGPoint(x: -16, y: -18))
                path.addLine(to: CGPoint(x: 16, y: -18))
                path.addLine(to: CGPoint(x: 16, y: 0))
                path.addQuadCurve(to: CGPoint(x: 0, y: 21), control: CGPoint(x: 16, y: 14))
                path.addQuadCurve(to: CGPoint(x: -16, y: 0), control: CGPoint(x: -16, y: 14))
                path.closeSubpath()
            }
        case .rookie:
            return Path { path in
                path.move(to: CGPoint(x: 0, y: -26))
                path.addLine(to: CGPoint(x: 20, y: -19))
                path.addLine(to: CGPoint(x: 20, y: -2))
                path.addQuadCurve(to: CGPoint(x: 0, y: 26), control: CGPoint(x: 20, y: 16))
                path.addQuadCurve(to: CGPoint(x: -20, y: -2), control: CGPoint(x: -20, y: 16))
                path.addLine(to: CGPoint(x: -20, y: -19))
                path.closeSubpath()
            }
        default:
            return Path { path in
                path.move(to: CGPoint(x: 0, y: -26))
                path.addLine(to: CGPoint(x: 14, y: -20))
                path.addLine(to: CGPoint(x: 25, y: -27))
                path.addLine(to: CGPoint(x: 22, y: -2))
                path.addQuadCurve(to: CGPoint(x: 0, y: 26), control: CGPoint(x: 20, y: 16))
                path.addQuadCurve(to: CGPoint(x: -22, y: -2), control: CGPoint(x: -20, y: 16))
                path.addLine(to: CGPoint(x: -25, y: -27))
                path.addLine(to: CGPoint(x: -14, y: -20))
                path.closeSubpath()
            }
        }
    }

    /// The lighter band across the top of the body.
    fileprivate var shine: Path {
        switch self {
        case .novice:
            return Path { path in
                path.move(to: CGPoint(x: -16, y: -18))
                path.addLine(to: CGPoint(x: 16, y: -18))
                path.addLine(to: CGPoint(x: 16, y: -9))
                path.addQuadCurve(to: CGPoint(x: -16, y: -9), control: CGPoint(x: 0, y: -14))
                path.closeSubpath()
            }
        case .rookie:
            return Path { path in
                path.move(to: CGPoint(x: 0, y: -26))
                path.addLine(to: CGPoint(x: 20, y: -19))
                path.addLine(to: CGPoint(x: 20, y: -10))
                path.addQuadCurve(to: CGPoint(x: -20, y: -10), control: CGPoint(x: 0, y: -16))
                path.addLine(to: CGPoint(x: -20, y: -19))
                path.closeSubpath()
            }
        default:
            return Path { path in
                path.move(to: CGPoint(x: 0, y: -26))
                path.addLine(to: CGPoint(x: 14, y: -20))
                path.addLine(to: CGPoint(x: 25, y: -27))
                path.addLine(to: CGPoint(x: 24, y: -12))
                path.addQuadCurve(to: CGPoint(x: -24, y: -12), control: CGPoint(x: 0, y: -18))
                path.addLine(to: CGPoint(x: -25, y: -27))
                path.addLine(to: CGPoint(x: -14, y: -20))
                path.closeSubpath()
            }
        }
    }

    /// How far the drawing reaches from (0, 0): half its width, its top and its bottom.
    fileprivate var box: (half: CGFloat, top: CGFloat, bottom: CGFloat) {
        switch self {
        case .novice: return (19, -21, 28)
        case .rookie: return (23, -29, 33)
        case .striker: return (28, -30, 33)
        case .veteran: return (35, -30, 33)
        case .elite: return (43, -30, 33)
        case .master: return (44, -45, 33)
        case .legend: return (44, -48, 33)
        }
    }
}

/// The career shield: its shape and color are the title, its chevrons the step.
struct RankShield: View {
    let rank: CareerRank
    /// The height of a plain shield. Wings, a star or a crown reach beyond it.
    var size: CGFloat = 44

    var body: some View {
        let box = rank.title.box
        let scale = size / 62
        Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: box.half, y: -box.top)
            draw(in: context, detail: size >= 28, rim: max(4, 2 / scale))
        }
        .frame(width: box.half * 2 * scale, height: (box.bottom - box.top) * scale)
        .accessibilityElement()
        .accessibilityLabel(rank.name)
    }

    private func draw(in context: GraphicsContext, detail: Bool, rim: CGFloat) {
        let title = rank.title
        let ink = title.ink
        let body = title.body

        switch title {
        case .veteran: BadgeArt.plate(context, BadgeArt.both(BadgeArt.blade), fill: ink.light, width: rim)
        case .elite: BadgeArt.wings(context, count: 2, tip: ink.light, mid: ink.main, rim: rim)
        case .master, .legend: BadgeArt.wings(context, count: 3, tip: ink.wing ?? ink.light, mid: ink.wingMid ?? ink.main, rim: rim)
        default: break
        }

        BadgeArt.plate(context, body.offsetBy(dx: 0, dy: 4), fill: ink.shadow, rim: ink.shadow, width: rim)
        BadgeArt.plate(context, body, fill: ink.main, rim: ink.rim, width: rim)
        context.fill(title.shine, with: .color(ink.light))

        if detail {
            if title == .master {
                context.stroke(body.applying(CGAffineTransform(scaleX: 0.9, y: 0.9)), with: .color(Color(hex: 0xE09A00)), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
            }
            let lift: CGFloat = title == .novice ? 0 : -1
            let inset = body.applying(CGAffineTransform(translationX: 0, y: lift).scaledBy(x: 0.68, y: 0.68))
            context.fill(inset, with: .color(ink.inset))
            context.stroke(inset, with: .color(ink.light), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))

            // One chevron for each step.
            let steps = min(max(rank.step, 1), 3)
            let top = [-3.5, -7, -10.5][steps - 1] + (title == .novice ? 1 : 0)
            var chevrons = Path()
            for index in 0..<steps {
                let y = top + CGFloat(index) * 7
                chevrons.move(to: CGPoint(x: -7, y: y + 5))
                chevrons.addLine(to: CGPoint(x: 0, y: y))
                chevrons.addLine(to: CGPoint(x: 7, y: y + 5))
            }
            context.stroke(chevrons, with: .color(ink.mark), style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))

            if title == .veteran {
                for x in [-17.0, 17.0] {
                    context.fill(Path(ellipseIn: CGRect(x: x - 1.8, y: -20.8, width: 3.6, height: 3.6)), with: .color(.white))
                }
            }
        }

        if title == .master {
            BadgeArt.plate(context, BadgeArt.star(points: 5, outer: 9.6, inner: 4.6, center: CGPoint(x: 0, y: -32.5)), fill: ink.light, width: rim)
        }
        if title == .legend {
            BadgeArt.plate(context, BadgeArt.crown, fill: BadgeArt.gold, width: rim)
            if detail {
                context.fill(Path(ellipseIn: CGRect(x: -2.2, y: -34.2, width: 4.4, height: 4.4)), with: .color(Color(hex: 0xF24F52)))
            }
        }
    }
}

extension SeasonTier {
    fileprivate var ink: BadgeInk {
        switch self {
        case .bronze: return BadgeInk(0xF0BE90, 0xC9803E, 0x8A5220, 0x633A14)
        case .silver: return BadgeInk(0xF1F4FA, 0xB8C2D6, 0x7C879F, 0x59637A)
        case .gold: return BadgeInk(0xFFF0A8, 0xFFCB2E, 0xB87400, 0x7A4600)
        case .diamond: return BadgeInk(0xC2EEFF, 0x4FC8FF, 0x1C81B5, 0x125E86)
        case .platinum: return BadgeInk(0xDDF8F3, 0x8FDCCF, 0x3E9E90, 0x2A7468)
        case .ace:
            // The top tier wears the top title's navy and gold.
            var ink = BadgeInk(0xFFC52E, 0x2A2060, 0x0F0A2E, 0x05030F)
            ink.rim = BadgeArt.gold
            ink.mark = BadgeArt.gold
            return ink
        }
    }

    /// How far the drawing reaches from (0, 0): half its width, its top and its bottom.
    fileprivate var box: (half: CGFloat, top: CGFloat, bottom: CGFloat) {
        switch self {
        case .bronze: return (24, -33, 29)
        case .silver: return (34, -33, 29)
        case .gold: return (34, -33, 36)
        case .diamond: return (34, -49, 36)
        case .platinum: return (40, -49, 36)
        case .ace: return (40, -56, 36)
        }
    }
}

/// The season trophy: the cup gains handles, a star, a lid and wings with the tier.
struct SeasonTrophy: View {
    let tier: SeasonTier
    /// The height of a plain cup. A lid or a crown reaches beyond it.
    var size: CGFloat = 40

    var body: some View {
        let box = tier.box
        let scale = size / 64
        Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: box.half, y: -box.top)
            draw(in: context, detail: size >= 28, rim: max(5.5, 2.4 / scale))
        }
        .frame(width: box.half * 2 * scale, height: (box.bottom - box.top) * scale)
        .accessibilityElement()
        .accessibilityLabel(tier.name)
    }

    private func draw(in context: GraphicsContext, detail: Bool, rim: CGFloat) {
        let ink = tier.ink
        let level = tier.rawValue
        let isAce = tier == .ace
        let thin = rim * 0.4

        if isAce {
            let burst = BadgeArt.star(points: 8, outer: 37, inner: 23, turn: .pi / 8, center: CGPoint(x: 0, y: -8))
            BadgeArt.plate(context, burst, fill: Color(hex: 0x5A4DA8), rim: BadgeArt.gold, width: thin * 2)
        }
        if level >= 4 {
            BadgeArt.wings(
                context, count: 3, tip: isAce ? BadgeArt.gold : ink.light, mid: isAce ? Color(hex: 0xFFE27A) : ink.main,
                shift: CGAffineTransform(translationX: -4, y: -5), rim: thin * 2
            )
        } else if level >= 1 {
            let handles = BadgeArt.both(Path { path in
                path.move(to: CGPoint(x: 16, y: -20))
                path.addQuadCurve(to: CGPoint(x: 28, y: -7), control: CGPoint(x: 32, y: -21))
                path.addQuadCurve(to: CGPoint(x: 10, y: 0), control: CGPoint(x: 25, y: 2))
            })
            context.stroke(handles, with: .color(.white), style: StrokeStyle(lineWidth: 4.5 + thin * 2, lineCap: .round))
            context.stroke(handles, with: .color(ink.inset), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        }

        // From the base up, so each part covers the one below.
        var parts: [(Path, Color)] = []
        func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Path {
            Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius)
        }
        if level >= 2 {
            parts.append((bar(-17, 24, 34, 8, 2), ink.shadow))
            parts.append((bar(-17, 20, 34, 8, 2), ink.inset))
        } else {
            parts.append((bar(-12, 18, 24, 7, 2), ink.shadow))
        }
        parts.append((bar(-12, 14, 24, 7, 2), ink.main))
        parts.append((BadgeArt.polygon([-4, 5, 4, 5, 5, 15, -5, 15]), ink.inset))
        parts.append((Path(ellipseIn: CGRect(x: -7, y: 6.7, width: 14, height: 5.6)), ink.main))
        if tier == .diamond || tier == .platinum {
            parts.append((Path { path in
                path.move(to: CGPoint(x: -14, y: -27))
                path.addQuadCurve(to: CGPoint(x: 14, y: -27), control: CGPoint(x: 0, y: -41))
                path.closeSubpath()
            }, ink.main))
        }
        parts.append((Path { path in
            path.move(to: CGPoint(x: -18, y: -24))
            path.addLine(to: CGPoint(x: 18, y: -24))
            path.addQuadCurve(to: CGPoint(x: 5, y: 6), control: CGPoint(x: 17, y: -2))
            path.addLine(to: CGPoint(x: -5, y: 6))
            path.addQuadCurve(to: CGPoint(x: -18, y: -24), control: CGPoint(x: -17, y: -2))
            path.closeSubpath()
        }, ink.main))
        parts.append((bar(-20, -29, 40, 6.5, 3.2), ink.light))

        for (path, _) in parts {
            BadgeArt.plate(context, path, fill: ink.rim, rim: ink.rim, width: rim)
        }
        for (path, color) in parts {
            context.fill(path, with: .color(color))
        }

        // The lower half of the bowl is in shade.
        context.fill(Path { path in
            path.move(to: CGPoint(x: -15.6, y: -9))
            path.addQuadCurve(to: CGPoint(x: 15.6, y: -9), control: CGPoint(x: 0, y: -3))
            path.addQuadCurve(to: CGPoint(x: 5, y: 6), control: CGPoint(x: 12, y: 2))
            path.addLine(to: CGPoint(x: -5, y: 6))
            path.addQuadCurve(to: CGPoint(x: -15.6, y: -9), control: CGPoint(x: -12, y: 2))
            path.closeSubpath()
        }, with: .color(ink.inset))

        if detail {
            let gloss = Path { path in
                path.move(to: CGPoint(x: -13, y: -19))
                path.addQuadCurve(to: CGPoint(x: -8, y: -2), control: CGPoint(x: -13, y: -8))
            }
            context.stroke(gloss, with: .color(isAce ? Color(hex: 0x8F84D8) : .white.opacity(0.75)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            if level >= 2 {
                context.fill(bar(-7, 22, 14, 3.6, 1.8), with: .color(ink.light))
            }
        }
        if tier == .diamond || tier == .platinum {
            BadgeArt.plate(context, BadgeArt.polygon([0, -45, 6, -39, 0, -31, -6, -39]), fill: ink.light, width: thin * 2)
        }
        if isAce {
            BadgeArt.plate(context, BadgeArt.crown.offsetBy(dx: 0, dy: -8), fill: BadgeArt.gold, width: thin * 2)
            if detail {
                context.fill(Path(ellipseIn: CGRect(x: -2.2, y: -42.2, width: 4.4, height: 4.4)), with: .color(Color(hex: 0xF24F52)))
                // An "A" on the bowl.
                let letter = Path { path in
                    path.move(to: CGPoint(x: -5.5, y: -4))
                    path.addLine(to: CGPoint(x: 0, y: -17))
                    path.addLine(to: CGPoint(x: 5.5, y: -4))
                    path.move(to: CGPoint(x: -3.4, y: -9))
                    path.addLine(to: CGPoint(x: 3.4, y: -9))
                }
                context.stroke(letter, with: .color(BadgeArt.gold), style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
            }
        } else if level >= 2, detail {
            context.fill(BadgeArt.smallStar.applying(CGAffineTransform(translationX: 0, y: -11).scaledBy(x: 0.85, y: 0.85)), with: .color(.white))
        }
    }
}

/// A short bar of the hurdle's color, as it looks in a run.
struct BarSwatch: View {
    let kind: BarKind
    var width: CGFloat = 54

    var body: some View {
        Group {
            if kind == .saw {
                // As in a run, blades and all.
                Image(uiImage: SawStyle.barImage(width: width, height: 12))
            } else if let picture = HurdleStyle.picture(kind, width: width) {
                Image(uiImage: picture)
            } else {
                Capsule()
                    .fill(kind.color)
                    .overlay { Capsule().strokeBorder(MenuInk.text, lineWidth: 2) }
                    .frame(width: kind == .narrow ? width * 0.55 : width, height: 14)
            }
        }
        .frame(width: width)
        .accessibilityHidden(true)
    }
}

// MARK: - The player's own page

/// Career and season side by side, each with how far the next step is. A tap opens its page.
struct RankCards: View {
    @ObservedObject private var store = ProgressStore.shared
    let onOpen: (LadderView.Tab) -> Void

    var body: some View {
        let rank = store.rank
        let season = store.season
        let points = store.facts.points
        let career = CareerLadder.progress(for: store.facts)
        let isTop = career.fraction >= 1 && rank.title.next == nil
        HStack(spacing: 12) {
            RankCard(tab: .career, name: rank.name, points: points, target: isTop ? nil : career.target, fraction: career.fraction, onOpen: onOpen) {
                RankShield(rank: rank, size: 44)
            }
            RankCard(tab: .season, name: season.tier.name, points: season.points, target: season.tier.next?.points, fraction: season.fraction, onOpen: onOpen) {
                SeasonTrophy(tier: season.tier, size: 42)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct RankCard<Badge: View>: View {
    @Environment(\.appTheme) private var theme
    let tab: LadderView.Tab
    let name: String
    let points: Int
    /// Points for the next step; nil at the top.
    let target: Int?
    let fraction: Double
    let onOpen: (LadderView.Tab) -> Void
    @ViewBuilder let badge: Badge

    var body: some View {
        Button {
            Haptics.ui()
            onOpen(tab)
        } label: {
            VStack(spacing: 6) {
                HStack {
                    CardTitle(text: tab.rawValue)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(theme.mutedText)
                }
                badge.frame(height: 54)
                Text(name)
                    .font(.gameDisplay(18))
                    .foregroundStyle(theme.game.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                BallTrack(fraction: target == nil ? 1 : fraction)
                    .frame(height: 22)
                Text(target.map { "\(min(points, $0).formatted()) / \($0.formatted())" } ?? "\(points.formatted()) points")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { GameCard() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.rawValue)
        .accessibilityValue("\(name), " + (target.map { "\(min(points, $0)) of \($0) points" } ?? "\(points) points"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("ranks-\(tab.rawValue.lowercased())")
    }
}

// MARK: - The page

struct LadderView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case career = "Career", season = "Season", skills = "Abilities"
        var id: String { rawValue }
    }

    @Environment(\.appTheme) private var theme
    @ObservedObject private var store = ProgressStore.shared
    @ObservedObject private var bank = LocalLeaderboard.shared
    /// Ability points and gems on their way out of the balance, as they are spent.
    @StateObject private var stage = SpendStage()
    @State var tab: Tab = .career
    let playerName: String
    let onBack: () -> Void
    /// Starts practice on one bar; the page closes first.
    let onPractice: (RunSkills) -> Void

    private var tint: TitleTint {
        switch tab {
        case .career: return store.rank.title == .legend ? .gold : store.rank.title.tint
        case .season: return store.season.tier.titleTint
        case .skills: return .sky
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: tab.rawValue, tint: tint, onBack: onBack) {
                if tab != .skills {
                    ShareLink(item: shareText) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(theme.game.onKey)
                            .frame(width: 48, height: 44)
                    }
                    .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 15, depth: 5))
                    .accessibilityLabel("Share")
                }
            }
            HStack(spacing: 10) {
                ForEach(Tab.allCases) { item in
                    Button {
                        Haptics.ui()
                        tab = item
                    } label: {
                        GameChip(text: item.rawValue, selected: tab == item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ladder-tab-\(item.rawValue)")
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            if tab == .skills {
                // Stays in sight while the list scrolls, so the player sees what a level takes.
                WalletBar(points: store.skillPoints + stage.heldPoints, gems: bank.totalGems + stage.heldGems, stage: stage)
                    // Above the list, so the cost chip that drops from it isn't covered.
                    .zIndex(1)
            }
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    switch tab {
                    case .career: CareerPage(store: store)
                    case .season: SeasonPage(store: store)
                    case .skills: SkillsPage(store: store, stage: stage, onPractice: onPractice)
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .coordinateSpace(name: SpendStage.space)
        .overlay {
            ZStack {
                ForEach(stage.flights) { flight in FlyingToken(flight: flight) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .padding(.top, 8)
        .onAppear { store.refresh() }
    }

    private var shareText: String {
        let season = store.season
        return "\(playerName): \(store.rank.name) in Stay Low. \(Season.monthName(season.month)) season: \(season.tier.name), \(season.wins) wins. https://staylow.io"
    }
}

/// A white card with what's on it padded.
private struct LadderCard<Content: View>: View {
    var outline: Color = .clear
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GameCard(outline: outline) }
    }
}

private struct CardTitle: View {
    @Environment(\.appTheme) private var theme
    let text: String

    var body: some View {
        Text(text)
            .font(.gameLabel(13))
            .textCase(.uppercase)
            .foregroundStyle(theme.mutedText)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One condition with its number and a tick.
private struct ConditionRow: View {
    @Environment(\.appTheme) private var theme
    let text: String
    let have: Int
    let need: Int

    var body: some View {
        let done = have >= need
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(done ? theme.game.accentInk : theme.mutedText.opacity(0.6))
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.game.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Text("\(min(have, need).formatted()) / \(need.formatted())")
                .font(.system(size: 14, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(done ? theme.game.accentInk : theme.mutedText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : "Not yet")
    }
}

// MARK: Career

private struct CareerPage: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var store: ProgressStore

    var body: some View {
        let rank = store.rank
        let facts = store.facts
        let progress = CareerLadder.progress(for: facts)
        LadderCard {
            HStack(spacing: 14) {
                RankShield(rank: rank, size: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(rank.name)
                        .font(.gameDisplay(26))
                        .foregroundStyle(theme.game.text)
                        .accessibilityIdentifier("career-rank")
                    Text("\(facts.points.formatted()) career points")
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.mutedText)
                        .accessibilityIdentifier("career-points")
                }
            }
            if progress.fraction < 1 || rank.title.next != nil {
                BallTrack(fraction: progress.fraction)
                    .frame(height: 22)
                Text(nextLine(rank, target: progress.target, points: facts.points))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
            }
            Text("Your career never goes down.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
        }

        if let next = rank.title.next {
            let need = CareerLadder.requirement(for: next)
            LadderCard(outline: next.tint.main) {
                HStack {
                    CardTitle(text: "To become \(next.name)")
                    Spacer()
                    Text(need.columnsNeeded == 3 ? "All 3 parts" : "Any \(need.columnsNeeded) of 3 parts")
                        .font(.gameLabel(12))
                        .foregroundStyle(theme.game.text)
                }
                ConditionRow(text: "Career points", have: facts.points, need: need.points)
                ForEach(CareerColumn.allCases, id: \.self) { column in
                    Divider()
                    HStack(spacing: 6) {
                        Text(column.name)
                            .font(.gameLabel(14))
                            .foregroundStyle(theme.game.text)
                        if need.done(column, facts) {
                            Text("Done")
                                .font(.gameLabel(11))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background { Capsule().fill(theme.game.accentInk) }
                        }
                    }
                    ForEach(Array(rows(column, need, facts).enumerated()), id: \.offset) { _, row in
                        ConditionRow(text: row.text, have: row.have, need: row.need)
                    }
                }
            }
        }

        LadderCard {
            CardTitle(text: "Titles")
            ForEach(CareerTitle.allCases, id: \.self) { title in
                HStack(spacing: 10) {
                    RankShield(rank: CareerRank(title: title, step: title == rank.title ? rank.step : 1), size: 32)
                        // The widest shield, so the names line up.
                        .frame(width: 46)
                        .opacity(title <= rank.title ? 1 : 0.45)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title.name)
                            .font(.gameLabel(16))
                            .foregroundStyle(theme.game.text)
                        if let gives = gives(title) {
                            Text(gives)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(theme.mutedText)
                        }
                    }
                    Spacer(minLength: 4)
                    if title == rank.title {
                        Text("You")
                            .font(.gameLabel(12))
                            .foregroundStyle(theme.game.onAccent)
                            .padding(.horizontal, 9).padding(.vertical, 3)
                            .background { Capsule().fill(theme.game.accent) }
                    } else if title > rank.title {
                        Text("\(CareerLadder.requirement(for: title).points.formatted())")
                            .font(.system(size: 13, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(theme.mutedText)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func nextLine(_ rank: CareerRank, target: Int, points: Int) -> String {
        let left = max(0, target - points)
        if rank.step < 3 {
            let next = CareerRank(title: rank.title, step: rank.step + 1)
            return "\(left.formatted()) points to \(next.name)"
        }
        guard let next = rank.title.next else { return "The top of the ladder" }
        return left > 0 ? "\(left.formatted()) points to \(next.name), and the parts below" : "Points done. Finish the parts below for \(next.name)"
    }

    private func gives(_ title: CareerTitle) -> String? {
        var parts: [String] = []
        parts.append("Abilities to level \(Ability.cap(title: title))")
        if let weight = title.weight { parts.append("\(weight.name) ball") }
        return parts.joined(separator: " and ")
    }

    private func rows(_ column: CareerColumn, _ need: CareerRequirement, _ f: CareerFacts) -> [(text: String, have: Int, need: Int)] {
        var rows: [(String, Int, Int)] = []
        switch column {
        case .map:
            if need.mapLevel > 0 { rows.append(("Map levels passed", f.mapLevelsPassed, need.mapLevel)) }
            if need.mapStars > 0 { rows.append(("Map stars", f.mapStars, need.mapStars)) }
        case .arcade:
            if need.arcadeLevel > 0 { rows.append(("Arcade level reached", f.arcadeBestLevel, need.arcadeLevel)) }
            if need.arcadeSeconds > 0 { rows.append(("Seconds in one run", f.arcadeBestSeconds, need.arcadeSeconds)) }
            if need.arcadeLevelNoResume > 0 { rows.append(("Level reached with no Resume", f.arcadeBestLevelNoResume, need.arcadeLevelNoResume)) }
        case .multiplayer:
            if need.matches > 0 { rows.append(("Matches played", f.matches, need.matches)) }
            if need.wins > 0 { rows.append(("Online wins", f.wins, need.wins)) }
            if need.winStreak > 0 { rows.append(("Wins in a row", f.bestWinStreak, need.winStreak)) }
            if need.groupsWon > 0 { rows.append(("Kinds of game won (Survive, Sprint, Team)", f.groupsWon.count, need.groupsWon)) }
            if need.modesWon > 0 { rows.append(("Different games won", f.modesWon.count, need.modesWon)) }
        }
        return rows.map { (text: $0.0, have: $0.1, need: $0.2) }
    }
}

// MARK: Season

private struct SeasonPage: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var store: ProgressStore

    var body: some View {
        let season = store.season
        let tier = season.tier
        LadderCard {
            HStack(spacing: 14) {
                SeasonTrophy(tier: tier, size: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tier.name)
                        .font(.gameDisplay(26))
                        .foregroundStyle(theme.game.text)
                        .accessibilityIdentifier("season-tier")
                    Text("\(season.points.formatted()) season points")
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.mutedText)
                        .accessibilityIdentifier("season-points")
                    Text("\(Season.monthName(season.month)) · \(store.daysLeft) \(store.daysLeft == 1 ? "day" : "days") left")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(theme.game.text)
                }
            }
            if let next = tier.next {
                BallTrack(fraction: season.fraction)
                    .frame(height: 22)
                ConditionRow(text: "Points for \(next.name)", have: season.points, need: next.points)
                if next.winsNeeded > 0 {
                    ConditionRow(text: "Online wins this month", have: season.wins, need: next.winsNeeded)
                }
                if next.levelNeeded > 0 {
                    ConditionRow(text: "Arcade level this month", have: season.bestLevel, need: next.levelNeeded)
                }
            } else {
                Text("The top tier. Hold it to the end of the month.")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
            }
        }

        rewards(season)

        LadderCard {
            CardTitle(text: "Today")
            ConditionRow(text: "Points from Arcade alone", have: season.day == store.today ? season.singleToday : 0, need: Season.singleDailyLimit)
            ConditionRow(text: "Points from matches", have: season.day == store.today ? season.matchToday : 0, need: Season.matchDailyLimit)
            Text("Matches give the most. After a limit, points count for a quarter.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }

        LadderCard {
            CardTitle(text: "Tiers")
            HStack(spacing: 0) {
                ForEach(SeasonTier.allCases, id: \.self) { item in
                    VStack(spacing: 4) {
                        SeasonTrophy(tier: item, size: 30)
                            // The tallest trophy, so the cups stand on one line.
                            .frame(height: 44, alignment: .bottom)
                            .opacity(item <= tier ? 1 : 0.4)
                        Text(item.name)
                            .font(.gameLabel(10.5))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(item == tier ? theme.game.text : theme.mutedText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Text("A new season starts each month, two tiers below where you ended.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }

        if !store.medals.isEmpty {
            LadderCard {
                CardTitle(text: "Medals")
                ForEach(store.medals.reversed()) { medal in
                    HStack(spacing: 10) {
                        SeasonTrophy(tier: medal.tier, size: 30)
                            .frame(width: 38)
                        Text("\(Season.monthName(medal.month)) \(String(medal.month.prefix(4)))")
                            .font(.gameLabel(15))
                            .foregroundStyle(theme.game.text)
                        Spacer()
                        Text("\(medal.tier.name) · \(medal.wins) wins")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.mutedText)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder
    private func rewards(_ season: Season) -> some View {
        let reached = season.stepsReached
        let waiting = (1...max(1, reached)).filter { $0 <= reached && !season.stepsClaimed.contains($0) }
        let total = Season.stepsPerTier * SeasonTier.allCases.count
        LadderCard(outline: waiting.isEmpty ? .clear : theme.game.gold) {
            HStack {
                CardTitle(text: "Rewards")
                Spacer()
                Text("\(reached) / \(total)")
                    .font(.system(size: 14, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
            }
            // Five steps a tier.
            let from = min(max(0, (reached / Season.stepsPerTier)) * Season.stepsPerTier, total - Season.stepsPerTier)
            HStack(spacing: 6) {
                ForEach(from + 1...from + Season.stepsPerTier, id: \.self) { step in
                    let pay = Season.stepReward(step)
                    let isReached = step <= reached
                    VStack(spacing: 3) {
                        Image(pay.gems > 0 ? "home-gem" : "home-ring")
                            .resizable()
                            .frame(width: 22, height: 22)
                        Text(pay.gems > 0 ? "\(pay.gems)" : "\(pay.rings)")
                            .font(.system(size: 13, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(theme.game.text)
                        Image(systemName: season.stepsClaimed.contains(step) ? "checkmark.circle.fill" : isReached ? "gift.fill" : "lock.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(isReached ? theme.game.accentInk : theme.mutedText.opacity(0.6))
                    }
                    .frame(maxWidth: .infinity, minHeight: 66)
                    .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.secondaryStrongFill.opacity(isReached ? 1 : 0.5)) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Step \(step): \(pay.gems > 0 ? "\(pay.gems) gems" : "\(pay.rings) rings"), \(season.stepsClaimed.contains(step) ? "claimed" : isReached ? "ready" : "locked")")
                }
            }
            if !waiting.isEmpty {
                MenuButton(title: waiting.count == 1 ? "Claim reward" : "Claim \(waiting.count) rewards", style: .primary) {
                    Haptics.celebrate()
                    var rings = 0, gems = 0
                    for step in waiting where store.claimStep(step) {
                        let pay = Season.stepReward(step)
                        rings += pay.rings
                        gems += pay.gems
                    }
                    if rings > 0 { LocalLeaderboard.shared.recordRings(rings) }
                    if gems > 0 { LocalLeaderboard.shared.recordGems(gems) }
                }
                .accessibilityIdentifier("season-claim")
            }
        }
    }
}

// MARK: Skills

private struct SkillsPage: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var store: ProgressStore
    @ObservedObject var stage: SpendStage
    @ObservedObject private var bank = LocalLeaderboard.shared
    let onPractice: (RunSkills) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The ability whose gem level waits for a yes, and whether a reset does.
    @State private var gemAsk: Ability?
    @State private var resetAsk = false
    /// A level paid for whose icons are still flying: its step stays empty until they land.
    @State private var pending: Purchase?
    /// The level that just landed: its step pops.
    @State private var bought: Purchase?
    @State private var popped = false
    /// Where each ability's level bar is on the page, for the icons to fly to.
    @State private var barFrames: [Ability: CGRect] = [:]

    private struct Purchase: Equatable {
        var id = UUID()
        var ability: Ability
        var level: Int
    }

    /// Buys with `buy` and, when it worked, plays the spend: icons leave the balance one by one as
    /// it counts down, fly to the level bar, and the new step fills and pops when they land.
    private func spend(on ability: Ability, cost: Int, gem: Bool, _ buy: () -> Bool) {
        guard buy() else { return }
        let purchase = Purchase(ability: ability, level: store.book.level(of: ability))
        guard !reduceMotion else {
            Haptics.celebrate()
            return
        }
        pending = purchase
        let bar = barFrames[ability] ?? .zero
        let target = CGPoint(
            x: bar.minX + bar.width * (CGFloat(purchase.level) - 0.5) / CGFloat(Ability.maxLevel), y: bar.midY
        )
        let wait = stage.spend(cost: cost, gem: gem, to: target)
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            if pending?.id == purchase.id {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { pending = nil }
            }
            Haptics.celebrate()
            bought = purchase
            popped = false
            withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) { popped = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                guard bought?.id == purchase.id else { return }
                withAnimation(.easeOut(duration: 0.3)) { popped = false }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                if bought?.id == purchase.id { bought = nil }
            }
        }
    }

    var body: some View {
        let title = store.rank.title
        LadderCard {
            CardTitle(text: "How to earn Ability points")
            Text("Each rank step +\(SkillPoints.perCareerStep), a new season tier +\(SkillPoints.perSeasonTier), \(SkillPoints.landingsPerPoint) landings on a special bar +1, all daily missions +\(SkillPoints.dailyMissions)")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(title.name): abilities go up to level \(store.levelCap)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(theme.game.text)
        }
        .gamePrompt($gemAsk) { ability in
            let price = store.book.gemPrice(of: ability, title: title) ?? 0
            return GamePrompt(
                art: .gem, title: "\(ability.name) level \(store.book.level(of: ability) + 1)",
                message: "Gems can buy \(Ability.gemLevelLimit) levels of each ability. \(ability.name) has \(store.book.gemLevelsLeft(of: ability)) left.",
                balance: (bank.totalGems, price),
                choices: [
                    .init("Cancel"),
                    .init("Use", role: .main, gems: price) {
                        spend(on: ability, cost: price, gem: true) { store.upgradeWithGems(ability) }
                    }
                ]
            )
        }
        .gamePrompt(isPresented: $resetAsk) {
            let price = store.book.resetPrice
            return GamePrompt(
                art: .symbol("arrow.counterclockwise", theme.game.accent), title: "Reset abilities?",
                message: "You get every Ability point back. Levels bought with gems stay. The first reset is free, then \(Ability.resetGems) gems.",
                balance: price > 0 ? (bank.totalGems, price) : nil,
                choices: [
                    .init("Cancel"),
                    .init("Reset", role: .main, gems: price > 0 ? price : nil) {
                        if store.resetSkills() { Haptics.ui() }
                    }
                ]
            )
        }

        if let taste = store.tasteToday {
            LadderCard(outline: theme.game.gold) {
                CardTitle(text: "Free today")
                Text("\(taste.name) plays \(Ability.tasteLevels) levels higher on your next Arcade run.")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.game.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        LadderCard {
            CardTitle(text: "Ball")
            HStack(spacing: 8) {
                ForEach(BallWeight.allCases, id: \.self) { weight in
                    let owned = store.book.owns(weight, title: title)
                    let worn = store.weight == weight
                    Button {
                        Haptics.ui()
                        store.setWeight(weight)
                    } label: {
                        VStack(spacing: 5) {
                            Text(weight.name)
                                .font(.gameLabel(15))
                                .foregroundStyle(worn ? theme.game.onAccent : theme.game.text)
                            meter("Speed", weight.speedFactor, worn)
                            meter("Grip", weight.holdFactor / 1.7 * 1.1, worn)
                            Text(owned ? (worn ? "On" : "Use") : weight.title.name)
                                .font(.gameLabel(11))
                                .foregroundStyle(worn ? theme.game.onAccent : theme.mutedText)
                            if !owned {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(theme.mutedText)
                            }
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 112)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(worn ? theme.game.accent : theme.secondaryStrongFill)
                        }
                        .opacity(owned ? 1 : 0.6)
                    }
                    .buttonStyle(.plain)
                    .disabled(!owned)
                    .accessibilityLabel("\(weight.name) ball. \(weight.summary). \(owned ? (worn ? "On" : "") : "Comes with \(weight.title.name)")")
                    .accessibilityIdentifier("weight-\(weight.rawValue)")
                }
            }
            Text(store.weight.summary)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
        }

        LadderCard {
            CardTitle(text: "Abilities")
            ForEach(Array(Ability.allCases.enumerated()), id: \.offset) { index, ability in
                if index > 0 { Divider() }
                abilityRow(ability, title: title)
            }
            if store.book.spent > 0 {
                Divider()
                HStack {
                    Text("Change your mind?")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                    Spacer(minLength: 4)
                    smallKey("Reset") { resetAsk = true }
                        .accessibilityIdentifier("skills-reset")
                }
            }
        }

        LadderCard {
            CardTitle(text: "Bars")
            ForEach(Array(BarKind.hurdles.enumerated()), id: \.offset) { index, bar in
                if index > 0 { Divider() }
                HStack(spacing: 10) {
                    BarSwatch(kind: bar)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(bar.name)
                            .font(.gameLabel(15))
                            .foregroundStyle(theme.game.text)
                        Text("\(bar.hint). From level \(bar.fromLevel)")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(theme.mutedText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    smallKey("Practice") { onPractice(store.practiceSkills(bar: bar)) }
                        .accessibilityIdentifier("practice-\(bar.rawValue)")
                }
            }
        }
    }

    private func meter(_ name: String, _ value: Double, _ worn: Bool) -> some View {
        VStack(spacing: 2) {
            Text(name)
                .font(.system(size: 10, weight: .bold))
                .textCase(.uppercase)
                .foregroundStyle(worn ? theme.game.onAccent.opacity(0.8) : theme.mutedText)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.12))
                    Capsule().fill(worn ? theme.game.onAccent : theme.game.sky)
                        .frame(width: geo.size.width * min(1, max(0.1, value / 1.15)))
                }
            }
            .frame(height: 6)
        }
        .accessibilityHidden(true)
    }

    private func abilityRow(_ ability: Ability, title: CareerTitle) -> some View {
        let level = store.book.level(of: ability)
        let cap = store.levelCap
        let pointPrice = store.book.pointPrice(of: ability, title: title)
        let gemPrice = store.book.gemPrice(of: ability, title: title)
        // While the icons for a new level are in the air, the bar and the label still show the old level.
        let waiting = pending?.ability == ability ? pending?.level : nil
        let shown = waiting == nil ? level : level - 1
        var steps = store.book.steps(of: ability, title: title)
        if let waiting, steps.indices.contains(waiting - 1) { steps[waiting - 1] = .open }
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(ability.name)
                    .font(.gameLabel(16))
                    .foregroundStyle(theme.game.text)
                Text(shown == 0 ? "Locked" : "Level \(shown)")
                    .font(.gameLabel(12))
                    .foregroundStyle(shown == 0 ? theme.mutedText : theme.game.onAccent)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background { Capsule().fill(shown == 0 ? theme.secondaryStrongFill : theme.game.accent) }
                    .contentTransition(.numericText(value: Double(shown)))
                    .scaleEffect(popped && bought?.ability == ability ? 1.3 : 1)
                Spacer(minLength: 4)
                smallKey(level == 0 ? "Try it" : "Practice") {
                    onPractice(store.practiceSkills(bar: ability.masteryBar, lend: level == 0 ? ability : nil))
                }
                .accessibilityIdentifier("try-\(ability.rawValue)")
            }
            Text(ability.summary)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.game.text)
                .fixedSize(horizontal: false, vertical: true)
            levelBar(steps, popping: popped && bought?.ability == ability ? bought?.level : nil)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(SpendStage.space)) } action: { barFrames[ability] = $0 }
            Text(shown < Ability.maxLevel
                 ? "\(shown == 0 ? "First level" : "Now: \(ability.effect(at: shown)). Next"): \(ability.effect(at: shown + 1))"
                 : ability.effect(at: shown))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            if level >= Ability.maxLevel {
                Text("Top level")
                    .font(.gameLabel(13))
                    .foregroundStyle(theme.game.accentInk)
            } else if let pointPrice {
                HStack(spacing: 8) {
                    buyKey(
                        icon: "bolt.fill", text: "\(level == 0 ? "Unlock" : "Level up")  \(pointPrice)",
                        enabled: store.skillPoints >= pointPrice, gem: false
                    ) {
                        spend(on: ability, cost: pointPrice, gem: false) { store.upgrade(ability) }
                    }
                    .accessibilityLabel("\(level == 0 ? "Unlock" : "Level up") \(ability.name) for \(pointPrice) Ability points")
                    .accessibilityIdentifier("upgrade-\(ability.rawValue)")
                    if let gemPrice {
                        buyKey(icon: "", text: "\(gemPrice)", enabled: bank.totalGems >= gemPrice, gem: true) {
                            gemAsk = ability
                        }
                        .accessibilityLabel("Level up \(ability.name) for \(gemPrice) gems. \(store.book.gemLevelsLeft(of: ability)) gem levels left")
                        .accessibilityIdentifier("gem-upgrade-\(ability.rawValue)")
                    }
                }
                if level > 0 {
                    Text(store.book.gemLevelsLeft(of: ability) > 0
                         ? "Gem levels left: \(store.book.gemLevelsLeft(of: ability)) of \(Ability.gemLevelLimit)"
                         : "Both gem levels used")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                }
            } else if let next = title.next {
                Text("Level \(cap) is the top for \(title.name). Reach \(next.name) for level \(Ability.cap(title: next))")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(theme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ability-\(ability.rawValue)-\(level)")
    }

    /// Ten steps: Skill-point levels in the accent colour, gem levels in the gem colour, levels the
    /// title doesn't allow yet shown faint.
    private func levelBar(_ steps: [SkillBook.Step], popping: Int? = nil) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(fill(step))
                    .scaleEffect(x: popping == index + 1 ? 1.15 : 1, y: popping == index + 1 ? 2.4 : 1)
                    .shadow(color: popping == index + 1 ? fill(step).opacity(0.9) : .clear, radius: 6)
                    .zIndex(popping == index + 1 ? 1 : 0)
                    .overlay {
                        if step == .waitingGems {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .strokeBorder(theme.game.gem, lineWidth: 1.5)
                        }
                    }
                    .frame(height: 10)
                    .opacity(step == .locked ? 0.35 : 1)
            }
        }
        .accessibilityHidden(true)
    }

    private func fill(_ step: SkillBook.Step) -> Color {
        switch step {
        case .points: return theme.game.accent
        case .gems: return theme.game.gem
        case .waitingGems, .open: return Color.black.opacity(0.14)
        case .locked: return Color.black.opacity(0.1)
        }
    }

    private func buyKey(icon: String, text: String, enabled: Bool, gem: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 5) {
                // Gems show as the game's own gem, on a light key so it stands out.
                if gem {
                    Image("home-gem").resizable().frame(width: 20, height: 20)
                } else {
                    Image(systemName: icon).font(.system(size: 12, weight: .heavy))
                }
                Text(text).font(.gameLabel(14)).monospacedDigit()
            }
            .foregroundStyle(gem ? theme.game.onKey : theme.game.onAccent)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(
            fill: gem ? theme.game.key : theme.game.accent,
            edge: gem ? theme.game.keyEdge : theme.game.accentEdge, radius: 13, depth: 4
        ))
        .opacity(enabled ? 1 : 0.45)
        .disabled(!enabled)
    }

    private func smallKey(_ text: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Text(text)
                .font(.gameLabel(13))
                .foregroundStyle(theme.game.onKey)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 13, depth: 4))
    }
}

// MARK: - Game Over

/// Both ladders after a run: what it gave, and how far along each bar is now.
struct LadderRewardRows: View {
    @Environment(\.appTheme) private var theme
    let reward: LadderReward
    let shown: Bool

    var body: some View {
        VStack(spacing: 8) {
            row(
                badge: AnyView(RankShield(rank: reward.rankAfter, size: 30)),
                name: reward.rankAfter.name, points: reward.careerPoints,
                fraction: reward.careerFraction, up: reward.rankedUp, id: "career"
            )
            row(
                badge: AnyView(SeasonTrophy(tier: reward.tierAfter, size: 28)),
                name: "\(reward.tierAfter.name) season", points: reward.seasonPoints,
                fraction: reward.seasonFraction, up: reward.newTier, id: "season"
            )
            if reward.skillPoints > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(theme.game.accentInk)
                    Text(reward.skillPoints == 1 ? "Ability point" : "Ability points")
                        .font(.gameLabel(14))
                        .foregroundStyle(theme.game.text)
                    Spacer(minLength: 4)
                    Text("+\(reward.skillPoints)")
                        .font(.system(size: 15, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(theme.game.accentInk)
                        .accessibilityIdentifier("gameover-skill-points")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.secondaryStrongFill) }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func row(badge: AnyView, name: String, points: Int, fraction: Double, up: Bool, id: String) -> some View {
        HStack(spacing: 10) {
            badge.frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.gameLabel(14))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(theme.game.text)
                    if up {
                        Text("UP")
                            .font(.gameLabel(10))
                            .foregroundStyle(theme.game.onAccent)
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background { Capsule().fill(theme.game.accent) }
                    }
                    Spacer(minLength: 4)
                    Text("+\(points.formatted())")
                        .font(.system(size: 15, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(points > 0 ? theme.game.accentInk : theme.mutedText)
                        .accessibilityIdentifier("gameover-\(id)-points")
                }
                BallTrack(fraction: shown ? fraction : 0, ball: 14, height: 8)
                    .frame(height: 16)
                    .animation(.easeOut(duration: 0.7), value: shown)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.secondaryStrongFill) }
        .accessibilityElement(children: .combine)
    }
}

/// Ability points and gems as they are spent: icons leave the balance one at a time while it counts
/// down, and fly to the level they pay for.
@MainActor
final class SpendStage: ObservableObject {
    static let space = "ladder"
    static let flightTime = 0.5
    static let gap = 0.09

    struct Flight: Identifiable {
        let id = UUID()
        let gem: Bool
        let from: CGPoint
        let to: CGPoint
    }

    struct Note: Equatable {
        var id = UUID()
        var cost: Int
        var gem: Bool
    }

    @Published var flights: [Flight] = []
    /// Spent already, but still shown in the balance until its icon leaves.
    @Published var heldPoints = 0
    @Published var heldGems = 0
    /// Change to bump a pill as an icon leaves it.
    @Published var pointsBump = 0
    @Published var gemsBump = 0
    @Published var note: Note?
    /// Where the pills' icons are, in the page's space.
    var pointsCenter = CGPoint.zero
    var gemsCenter = CGPoint.zero

    /// Sends `cost` to `target` as a few icons. Returns the seconds until the last one lands.
    func spend(cost: Int, gem: Bool, to target: CGPoint) -> Double {
        let count = max(1, min(cost, gem ? 6 : 5))
        if gem { heldGems += cost } else { heldPoints += cost }
        note = Note(cost: cost, gem: gem)
        let from = gem ? gemsCenter : pointsCenter
        for index in 0..<count {
            // The last icon carries what the even shares leave over.
            let share = index == count - 1 ? cost - (cost / count) * (count - 1) : cost / count
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * Self.gap) { [weak self] in
                guard let self else { return }
                withAnimation(.snappy(duration: 0.2)) {
                    if gem { self.heldGems -= share } else { self.heldPoints -= share }
                }
                if gem { self.gemsBump += 1 } else { self.pointsBump += 1 }
                let flight = Flight(gem: gem, from: from, to: target)
                self.flights.append(flight)
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.flightTime) { [weak self] in
                    self?.flights.removeAll { $0.id == flight.id }
                }
            }
        }
        return Double(count - 1) * Self.gap + Self.flightTime
    }
}

/// The balance on the Abilities page: Ability points and gems, always in sight.
private struct WalletBar: View {
    @Environment(\.appTheme) private var theme
    let points: Int
    let gems: Int
    @ObservedObject var stage: SpendStage

    var body: some View {
        HStack(spacing: 10) {
            pill(gem: false, count: points, name: "Ability points", bump: stage.pointsBump)
                .accessibilityIdentifier("skill-points")
            pill(gem: true, count: gems, name: "Gems", bump: stage.gemsBump)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
    }

    private func pill(gem: Bool, count: Int, name: String, bump: Int) -> some View {
        HStack(spacing: 7) {
            Group {
                if gem {
                    Image("home-gem").resizable().frame(width: 22, height: 22)
                } else {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(theme.game.accentInk)
                        .frame(width: 22, height: 22)
                }
            }
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .named(SpendStage.space))
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: { center in
                if gem { stage.gemsCenter = center } else { stage.pointsCenter = center }
            }
            Text(count.formatted())
                .font(.gameLabel(17))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(count)))
                .foregroundStyle(theme.game.text)
            if !gem {
                Text("points")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 38)
        .background { Capsule().fill(.white) }
        .overlay { Capsule().strokeBorder(gem ? theme.game.gem.opacity(0.5) : theme.game.accent, lineWidth: 2) }
        // A quick squeeze each time an icon leaves.
        .phaseAnimator([1.0, 0.88, 1.0], trigger: bump) { view, scale in
            view.scaleEffect(scale)
        } animation: { _ in .spring(response: 0.16, dampingFraction: 0.5) }
        .overlay(alignment: .bottom) {
            if let note = stage.note, note.gem == gem {
                CostFloat(cost: note.cost, gem: gem)
                    .id(note.id)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) \(name)")
    }
}

/// One Ability point or gem on its way from the balance to a level bar.
private struct FlyingToken: View {
    @Environment(\.appTheme) private var theme
    let flight: SpendStage.Flight

    @State private var progress: CGFloat = 0

    var body: some View {
        Group {
            if flight.gem {
                Image("home-gem").resizable().frame(width: 26, height: 26)
            } else {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(theme.game.accent)
                    .shadow(color: theme.game.accentEdge, radius: 0, x: 0, y: 1.5)
            }
        }
        .modifier(ArcFlight(from: flight.from, to: flight.to, progress: progress))
        .onAppear { withAnimation(.easeIn(duration: SpendStage.flightTime)) { progress = 1 } }
    }
}

/// Moves along a soft curve from one point to another, shrinking a little on the way.
private struct ArcFlight: ViewModifier, Animatable {
    var from: CGPoint
    var to: CGPoint
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let bulge = sin(.pi * progress) * 34
        return content
            .scaleEffect(1.2 - 0.4 * progress)
            .position(
                x: from.x + (to.x - from.x) * progress + bulge,
                y: from.y + (to.y - from.y) * progress
            )
    }
}

/// What a level just cost: a chip that drops from under the balance and fades out.
private struct CostFloat: View {
    @Environment(\.appTheme) private var theme
    let cost: Int
    let gem: Bool

    @State private var moved = false
    @State private var faded = false

    var body: some View {
        Text("−\(cost)")
            .font(.system(size: 15, weight: .heavy))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 9).padding(.vertical, 2)
            .background { Capsule().fill(gem ? theme.game.gem : Color(hex: 0xE5484D)) }
            .offset(y: moved ? 40 : 24)
            .opacity(faded ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 0.9)) { moved = true }
                // Stays solid for the first half, so the number can be read.
                withAnimation(.easeIn(duration: 0.35).delay(0.6)) { faded = true }
            }
            .accessibilityHidden(true)
    }
}

/// The hurdle that ended the run, what helps against it, and practice on it.
struct HurdleDeathCard: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject private var store = ProgressStore.shared
    let bar: BarKind
    let onPractice: (RunSkills) -> Void

    var body: some View {
        let ability = Ability.helping(bar)
        let level = ability.map { store.book.level(of: $0) } ?? 0
        let owned = ability == nil || level > 0
        HStack(spacing: 10) {
            BarSwatch(kind: bar, width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(bar.deathLine)
                    .font(.gameLabel(14))
                    .foregroundStyle(theme.game.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let ability, !owned {
                    Text("\(ability.name) helps. Unlock it in Abilities")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let ability, level < store.levelCap {
                    Text("\(ability.name) is level \(level). Level it up in Abilities")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(bar.hint)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                }
            }
            Spacer(minLength: 2)
            Button {
                Haptics.ui()
                onPractice(store.practiceSkills(bar: bar, lend: owned ? nil : ability))
            } label: {
                Text(owned || ability == nil ? "Practice" : "Try \(ability?.name ?? "")")
                    .font(.gameLabel(12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(theme.game.onKey)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 40)
            }
            .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 13, depth: 4))
            .accessibilityIdentifier("gameover-practice")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(bar.color.opacity(0.22)) }
        .accessibilityIdentifier("gameover-hurdle")
    }
}

// MARK: - In a run

/// A new kind of bar, or the day's free ability: a note at the top for a moment.
struct RunSkillNote: View {
    enum Kind: Equatable {
        case bar(BarKind)
        case taste(Ability)
    }

    let kind: Kind

    var body: some View {
        HStack(spacing: 10) {
            switch kind {
            case .bar(let bar):
                BarSwatch(kind: bar, width: 46)
                VStack(alignment: .leading, spacing: 1) {
                    Text("New: \(bar.name) bar").font(.gameLabel(15))
                    Text(bar.hint).font(.system(size: 13, weight: .semibold)).opacity(0.85)
                }
            case .taste(let ability):
                Image(systemName: "sparkles").font(.system(size: 18, weight: .heavy))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Free this run: \(ability.name) +\(Ability.tasteLevels)").font(.gameLabel(15))
                    Text(ability.summary).font(.system(size: 13, weight: .semibold)).opacity(0.85)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background { Capsule().fill(MenuInk.text.opacity(0.88)) }
        .overlay { Capsule().strokeBorder(.white.opacity(0.7), lineWidth: 1.5) }
        .padding(.top, 64)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("run-skill-note")
    }
}

// MARK: - Popups

/// A new career title: the shield, and what it gives.
struct NewTitlePopup: View {
    @Environment(\.appTheme) private var theme
    let rank: CareerRank
    let onClose: () -> Void

    @State private var shown = false

    var body: some View {
        VStack(spacing: 14) {
            Text("New title")
                .font(.gameLabel(15))
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            RankShield(rank: rank, size: 120)
                .scaleEffect(shown ? 1 : 0.4)
                .rotationEffect(.degrees(shown ? 0 : -18))
            GameTitle(text: rank.title.name, size: 38, tint: rank.title == .legend ? .gold : rank.title.tint)
            VStack(spacing: 8) {
                gift(
                    "Abilities up to level \(Ability.cap(title: rank.title))",
                    "+\(SkillPoints.perCareerStep) Ability points to spend in Abilities"
                )
                if let weight = rank.title.weight {
                    gift("New ball: \(weight.name)", weight.summary)
                }
            }
            MenuButton(title: "Continue", style: .primary) {
                Haptics.ui()
                onClose()
            }
            .accessibilityIdentifier("title-continue")
        }
        .padding(22)
        .frame(maxWidth: 340)
        .background { GameCard(radius: 24) }
        .onAppear {
            Haptics.celebrate()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { shown = true }
        }
        .accessibilityIdentifier("title-popup")
    }

    private func gift(_ title: String, _ text: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.gameLabel(15))
                .foregroundStyle(theme.game.text)
            Text(text)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.secondaryStrongFill) }
        .accessibilityElement(children: .combine)
    }
}

/// The month that just ended: its medal, and where the new season starts.
struct SeasonRecapPopup: View {
    @Environment(\.appTheme) private var theme
    let medal: SeasonMedal
    let newTier: SeasonTier
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("\(Season.monthName(medal.month)) season")
                .font(.gameLabel(15))
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            SeasonTrophy(tier: medal.tier, size: 110)
            GameTitle(text: medal.tier.name, size: 38, tint: medal.tier.titleTint)
            HStack(spacing: 8) {
                stat("Points", medal.points)
                stat("Wins", medal.wins)
                stat("Days", medal.daysPlayed)
            }
            Text("+\(CareerPoints.seasonEnd(medal.tier).formatted()) career points. Your medal is kept.")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.game.text)
                .multilineTextAlignment(.center)
            Text("The new season starts in \(newTier.name).")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.mutedText)
            MenuButton(title: "Start the season", style: .primary) {
                Haptics.ui()
                onClose()
            }
            .accessibilityIdentifier("recap-continue")
        }
        .padding(22)
        .frame(maxWidth: 340)
        .background { GameCard(radius: 24) }
        .onAppear { Haptics.celebrate() }
        .accessibilityIdentifier("recap-popup")
    }

    private func stat(_ name: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(value.formatted())
                .font(.system(size: 20, weight: .black))
                .monospacedDigit()
                .foregroundStyle(theme.game.text)
            Text(name)
                .font(.gameLabel(11))
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
        }
        .frame(maxWidth: .infinity, minHeight: 54)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.secondaryStrongFill) }
        .accessibilityElement(children: .combine)
    }
}
