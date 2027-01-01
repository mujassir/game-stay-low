import SwiftUI

// Career, season and skills (#15, #29, #31): the badges, the page with its three tabs, the rows
// on Game Over and the popups. Rules: Game/Ladders.swift and Game/Skills.swift.

// MARK: - Colors

extension CareerTitle {
    /// What reaching this part gives besides a higher top level for abilities.
    var weight: BallWeight? { BallWeight.allCases.first { $0.title == self && $0 != .standard } }
}

extension SeasonTier {
    var tint: TitleTint {
        switch self {
        case .silver: return TitleTint(0xE2E8F4, 0xB8C2D6, 0x7C879F)
        case .gold: return .gold
        case .platinum: return TitleTint(0xC9F3EC, 0x8FDCCF, 0x3E9E90)
        case .diamond: return TitleTint(0x9BE2FF, 0x4FC8FF, 0x1C81B5)
        case .ace: return .red
        case .master: return TitleTint(0xA97BFA, 0x7A3CF0, 0x45199C)
        case .legend: return TitleTint(0x4A3F8C, 0x1B1440, 0x0A0722)
        }
    }

    /// For big letters: navy does not read as a title, so Legend is written in gold.
    var titleTint: TitleTint { self == .legend ? .gold : tint }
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

/// The shield's shapes. Units: the shield's body is 52 tall, around (0, 0).
private enum BadgeArt {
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
}

extension SeasonTier {
    /// The 3D picture, made by `Docs/season-shields/render.py`. It fills `box`.
    fileprivate var picture: String {
        switch self {
        case .silver: return "rank-silver"
        case .gold: return "rank-gold"
        case .platinum: return "rank-platinum"
        case .diamond: return "rank-diamond"
        case .ace: return "rank-ace"
        case .master: return "rank-master"
        case .legend: return "rank-legend"
        }
    }

    /// The shield's own outline: it gains points, blades and wings with the rank.
    fileprivate var body: Path {
        switch self {
        case .silver:
            return Path { path in
                path.move(to: CGPoint(x: -16, y: -18))
                path.addLine(to: CGPoint(x: 16, y: -18))
                path.addLine(to: CGPoint(x: 16, y: 0))
                path.addQuadCurve(to: CGPoint(x: 0, y: 21), control: CGPoint(x: 16, y: 14))
                path.addQuadCurve(to: CGPoint(x: -16, y: 0), control: CGPoint(x: -16, y: 14))
                path.closeSubpath()
            }
        case .gold:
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

    /// How far the drawing reaches from (0, 0): half its width, its top and its bottom.
    fileprivate var box: (half: CGFloat, top: CGFloat, bottom: CGFloat) {
        switch self {
        case .silver: return (19, -21, 28)
        case .gold: return (23, -29, 33)
        case .platinum: return (28, -30, 33)
        case .diamond: return (35, -30, 33)
        case .ace: return (44, -30, 33)
        case .master: return (44, -45, 33)
        case .legend: return (44, -49, 33)
        }
    }
}

/// The season shield: its shape and color are the rank, its chevrons the step.
struct RankShield: View {
    let rank: SeasonRank
    /// The height of a plain shield. Wings, a star or a crown reach beyond it.
    var size: CGFloat = 44
    /// Light that crosses it once, each time it appears.
    var shine: ShieldShine.Kind?

    var body: some View {
        let box = rank.tier.box
        let scale = size / 62
        ZStack(alignment: .topLeading) {
            Image(rank.tier.picture).resizable().interpolation(.high)
            // One chevron for each step, where they are big enough to read. They are 24 by 30.
            if rank.hasSteps, size >= 28 {
                Image("rank-step-\(rank.step)").resizable().interpolation(.high)
                    .frame(width: 24 * scale, height: 30 * scale)
                    .offset(x: (box.half - 12) * scale, y: (-box.top - 15) * scale)
            }
        }
        .frame(width: box.half * 2 * scale, height: (box.bottom - box.top) * scale)
        .overlay {
            if let shine { ShieldShine(tier: rank.tier, scale: scale, kind: shine) }
        }
        .accessibilityElement()
        .accessibilityLabel(rank.name)
    }
}

/// A shield for drawing on a picture, with its chevrons. Units: see `BadgeArt`.
struct ShieldArt {
    let picture: UIImage
    /// The light stays inside it.
    let body: CGPath
    let half: CGFloat
    let top: CGFloat
    let bottom: CGFloat

    init?(rank: SeasonRank) {
        guard let plain = UIImage(named: rank.tier.picture) else { return nil }
        let box = rank.tier.box
        half = box.half
        top = box.top
        bottom = box.bottom
        body = rank.tier.body.cgPath
        let unit = plain.size.width / (box.half * 2)
        picture = UIGraphicsImageRenderer(size: plain.size).image { _ in
            plain.draw(at: .zero)
            guard rank.hasSteps else { return }
            UIImage(named: "rank-step-\(rank.step)")?.draw(in: CGRect(
                x: (box.half - 12) * unit, y: (-box.top - 15) * unit, width: 24 * unit, height: 30 * unit
            ))
        }
    }
}

/// A slow band of light from left to right across a shield's body, and for a new rank a sparkle
/// where it leaves. Once only; not at all with Reduce Motion. Nothing is drawn before or after it.
struct ShieldShine: View {
    enum Kind { case sweep, sparkle }

    /// Seconds for the light to cross.
    static let time = 2.6
    private static let sparkleStart = time * 0.75

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.graphics) private var graphics
    let tier: SeasonTier
    let scale: CGFloat
    let kind: Kind

    /// Nil while there is nothing to draw.
    @State private var start: Date?

    var body: some View {
        // The sparkle reaches past the shield.
        let reach = 12 * scale
        ZStack {
            if let start {
                TimelineView(.animation(minimumInterval: graphics.shineInterval)) { timeline in
                    let seconds = timeline.date.timeIntervalSince(start)
                    Canvas { context, _ in
                        context.translateBy(x: reach, y: reach)
                        context.scaleBy(x: scale, y: scale)
                        context.translateBy(x: tier.box.half, y: -tier.box.top)
                        draw(in: context, seconds: seconds)
                    }
                }
                .padding(-reach)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard !reduceMotion else { return }
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
            start = .now
            try? await Task.sleep(for: .seconds(Self.length(kind)))
            start = nil
        }
    }

    private func draw(in context: GraphicsContext, seconds: Double) {
        // Across the band, which leans to the right.
        let middle = -43 + 86 * Self.sweep(at: seconds)
        let light = Gradient(colors: [.white.opacity(0), .white.opacity(0.75), .white.opacity(0)])
        context.fill(tier.body, with: .linearGradient(
            light, startPoint: CGPoint(x: middle - 9, y: -1.6), endPoint: CGPoint(x: middle + 9, y: 1.6)
        ))

        let size = kind == .sparkle ? Self.sparkle(at: seconds) : 0
        if size > 0.01 {
            // At the shield's top right corner, turning as it grows.
            let star = BadgeArt.star(points: 4, outer: 13 * size, inner: 3.4 * size, turn: size * .pi / 2, center: CGPoint(x: 24, y: -25))
            context.fill(star, with: .color(.white))
        }
    }

    static func length(_ kind: Kind) -> Double { kind == .sparkle ? sparkleStart + 0.9 : time }

    /// How far the light has come, 0 to 1: slow at both ends.
    static func sweep(at seconds: Double) -> CGFloat {
        let part = min(max(seconds / time, 0), 1)
        return part * part * (3 - 2 * part)
    }

    /// The sparkle's size: up, a moment, and away.
    static func sparkle(at seconds: Double) -> CGFloat {
        let since = seconds - sparkleStart
        let size = min(since / 0.35, (0.9 - since) / 0.5, 1)
        return size <= 0 ? 0 : size * (2 - size)
    }
}

/// The career number on a plain round badge, so it never looks like a second rank.
struct CareerBadge: View {
    let number: Int
    var size: CGFloat = 24

    var body: some View {
        Text("\(number)")
            .font(.system(size: size * 0.5, weight: .black, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background {
                Circle().fill(Color(hex: 0x2B3768))
                    .overlay { Circle().strokeBorder(.white, lineWidth: max(1.5, size * 0.07)) }
            }
            .accessibilityElement()
            .accessibilityLabel("Career \(number)")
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

/// The season rank and how far the next step is, with the career number small below. A tap opens the rank page.
struct RankCard: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject private var store = ProgressStore.shared
    let onOpen: () -> Void

    var body: some View {
        let season = store.season
        let rank = season.rank
        Button {
            Haptics.ui()
            onOpen()
        } label: {
            VStack(spacing: 10) {
                HStack(spacing: 14) {
                    RankShield(rank: rank, size: 58)
                        .frame(minWidth: 62)
                    VStack(alignment: .leading, spacing: 4) {
                        CardTitle(text: "\(Season.monthName(season.month)) season")
                        Text(rank.name)
                            .font(.gameDisplay(24))
                            .foregroundStyle(theme.game.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        BallTrack(fraction: season.fraction)
                            .frame(height: 22)
                        Text(rank.next.map { "\(season.points.formatted()) / \($0.points.formatted())" } ?? "\(season.points.formatted()) points")
                            .font(.system(size: 13, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(theme.mutedText)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(theme.mutedText)
                }
                Divider()
                HStack(spacing: 8) {
                    Text("Career")
                        .font(.gameLabel(13))
                        .foregroundStyle(theme.mutedText)
                    CareerBadge(number: store.rank.number, size: 26)
                    Spacer(minLength: 0)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background { GameCard() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rank")
        .accessibilityValue("\(rank.name), " + (rank.next.map { "\(season.points) of \($0.points) points" } ?? "\(season.points) points") + ", \(store.rank.name)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("rank-card")
    }
}

// MARK: - The page

struct LadderView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case rank = "Rank", skills = "Abilities"
        var id: String { rawValue }
    }

    @Environment(\.appTheme) private var theme
    @ObservedObject private var store = ProgressStore.shared
    @ObservedObject private var bank = LocalLeaderboard.shared
    /// Ability points and gems on their way out of the balance, as they are spent.
    @StateObject private var stage = SpendStage()
    @State var tab: Tab = .rank
    let playerName: String
    let onBack: () -> Void
    /// Starts practice on one bar; the page closes first.
    let onPractice: (RunSkills) -> Void

    private var tint: TitleTint {
        switch tab {
        case .rank: return store.season.tier.titleTint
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
                    case .rank:
                        SeasonPage(store: store)
                        CareerPage(store: store)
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
        return "\(playerName): \(season.rank.name) in Stay Low, \(Season.monthName(season.month)) season, \(season.wins) wins. \(store.rank.name). https://staylow.io"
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

/// At the bottom of the rank page: the number that only grows, what the next part asks, and what each gives.
private struct CareerPage: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var store: ProgressStore

    var body: some View {
        let rank = store.rank
        let facts = store.facts
        let progress = CareerLadder.progress(for: facts)
        LadderCard {
            HStack(spacing: 12) {
                CareerBadge(number: rank.number, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rank.name)
                        .font(.gameDisplay(20))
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
            Text("Grows with everything you play, and never goes down.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
        }

        if let next = rank.title.next {
            let need = CareerLadder.requirement(for: next)
            LadderCard {
                HStack {
                    CardTitle(text: "For \(next.name)")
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
            CardTitle(text: "What your career opens")
            ForEach(CareerTitle.allCases, id: \.self) { title in
                HStack(spacing: 10) {
                    CareerBadge(number: title.firstNumber, size: 30)
                        .opacity(title <= rank.title ? 1 : 0.45)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(gives(title))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.game.text)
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
        return left > 0 ? "\(left.formatted()) points to \(next.name), and the goals below" : "Points done. Finish the goals below for \(next.name)"
    }

    private func gives(_ title: CareerTitle) -> String {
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
        let rank = season.rank
        LadderCard {
            HStack(spacing: 14) {
                RankShield(rank: rank, size: 76, shine: .sweep)
                VStack(alignment: .leading, spacing: 4) {
                    Text(rank.name)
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
            if let next = rank.next {
                BallTrack(fraction: season.fraction)
                    .frame(height: 22)
                ConditionRow(text: "Points for \(next.name)", have: season.points, need: next.points)
                if next.tier > tier, next.tier.winsNeeded > 0 {
                    ConditionRow(text: "Online wins this month", have: season.wins, need: next.tier.winsNeeded)
                }
                if next.tier > tier, next.tier.levelNeeded > 0 {
                    ConditionRow(text: "Arcade level this month", have: season.bestLevel, need: next.tier.levelNeeded)
                }
            } else {
                Text("The top rank, yours to the end of the month.")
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
            CardTitle(text: "Ranks")
            HStack(spacing: 0) {
                ForEach(SeasonTier.allCases, id: \.self) { item in
                    VStack(spacing: 4) {
                        // Too small for chevrons: these are whole ranks.
                        RankShield(rank: SeasonRank(tier: item), size: 27)
                            // The tallest shield, so they stand on one line.
                            .frame(height: 38, alignment: .bottom)
                            .opacity(item <= tier ? 1 : 0.4)
                        Text(item.name)
                            .font(.gameLabel(10))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(item == tier ? theme.game.text : theme.mutedText)
                            .padding(.horizontal, 2)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.name)
                    .accessibilityAddTraits(item == tier ? .isSelected : [])
                }
            }
            Text("A new season starts each month, two ranks below where you ended.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }

        if !store.medals.isEmpty {
            LadderCard {
                CardTitle(text: "Medals")
                ForEach(store.medals.reversed()) { medal in
                    HStack(spacing: 10) {
                        RankShield(rank: medal.rank, size: 32)
                            .frame(width: 46)
                        Text("\(Season.monthName(medal.month)) \(String(medal.month.prefix(4)))")
                            .font(.gameLabel(15))
                            .foregroundStyle(theme.game.text)
                        Spacer()
                        Text("\(medal.rank.name) · \(medal.wins) wins")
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
        let reached = season.rewardsReached
        let claimed = season.claimed
        let waiting = (1...max(1, reached)).filter { $0 <= reached && !claimed.contains($0) }
        let total = Season.rewardCount
        LadderCard(outline: waiting.isEmpty ? .clear : theme.game.gold) {
            HStack {
                CardTitle(text: "Rewards")
                Spacer()
                Text("\(reached) / \(total)")
                    .font(.system(size: 14, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
            }
            // The last one reached, then what comes next.
            let from = min(max(0, reached - 1), total - 4)
            HStack(spacing: 6) {
                ForEach(from + 1...from + 4, id: \.self) { step in
                    let pay = Season.reward(step)
                    let name = SeasonRank.all[step].name
                    let isReached = step <= reached
                    VStack(spacing: 3) {
                        Text(name)
                            .font(.gameLabel(11))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(theme.mutedText)
                        Image(pay.gems > 0 ? "home-gem" : "home-ring")
                            .resizable()
                            .frame(width: 22, height: 22)
                        Text(pay.gems > 0 ? "\(pay.gems)" : "\(pay.rings)")
                            .font(.system(size: 13, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(theme.game.text)
                        Image(systemName: claimed.contains(step) ? "checkmark.circle.fill" : isReached ? "gift.fill" : "lock.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(isReached ? theme.game.accentInk : theme.mutedText.opacity(0.6))
                    }
                    .padding(.horizontal, 3)
                    .frame(maxWidth: .infinity, minHeight: 84)
                    .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.secondaryStrongFill.opacity(isReached ? 1 : 0.5)) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(name): \(pay.gems > 0 ? "\(pay.gems) gems" : "\(pay.rings) rings"), \(claimed.contains(step) ? "claimed" : isReached ? "ready" : "locked")")
                }
            }
            if !waiting.isEmpty {
                MenuButton(title: waiting.count == 1 ? "Claim reward" : "Claim \(waiting.count) rewards", style: .primary) {
                    Haptics.celebrate()
                    var rings = 0, gems = 0
                    for step in waiting where store.claimReward(step) {
                        let pay = Season.reward(step)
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
            Text("Each career number +\(SkillPoints.perCareerStep), a new season rank +\(SkillPoints.perSeasonTier), \(SkillPoints.landingsPerPoint) landings on a special bar +1, all daily missions +\(SkillPoints.dailyMissions)")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(store.rank.name): abilities go up to level \(store.levelCap)")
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
                Text("Level \(cap) is the top for now. Reach \(next.name) for level \(Ability.cap(title: next))")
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

/// After a run: the season rank with its bar, and small below it what the career got.
struct LadderRewardRows: View {
    @Environment(\.appTheme) private var theme
    let reward: LadderReward
    let shown: Bool

    var body: some View {
        VStack(spacing: 8) {
            seasonRow
            HStack(spacing: 7) {
                CareerBadge(number: reward.rankAfter.number, size: 22)
                Text("Career")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
                if reward.rankedUp { upChip }
                Spacer(minLength: 4)
                Text("+\(reward.careerPoints.formatted())")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
                    .accessibilityIdentifier("gameover-career-points")
            }
            .padding(.horizontal, 14)
            .accessibilityElement(children: .combine)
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

    private var upChip: some View {
        Text("UP")
            .font(.gameLabel(10))
            .foregroundStyle(theme.game.onAccent)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background { Capsule().fill(theme.game.accent) }
    }

    private var seasonRow: some View {
        HStack(spacing: 10) {
            RankShield(rank: reward.seasonAfter, size: 36)
                .frame(minWidth: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(reward.seasonAfter.name)
                        .font(.gameLabel(16))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(theme.game.text)
                    if reward.seasonUp { upChip }
                    Spacer(minLength: 4)
                    Text("+\(reward.seasonPoints.formatted())")
                        .font(.system(size: 15, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(reward.seasonPoints > 0 ? theme.game.accentInk : theme.mutedText)
                        .accessibilityIdentifier("gameover-season-points")
                }
                BallTrack(fraction: shown ? reward.seasonFraction : 0, ball: 14, height: 8)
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
                .foregroundStyle(theme.game.onKey)
            if !gem {
                Text("points")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.game.onKey.opacity(0.65))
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

/// A new season rank (Gold, not Gold II): its shield, and what it gives.
struct NewSeasonRankPopup: View {
    let rank: SeasonRank
    let onClose: () -> Void

    @State private var shown = false

    var body: some View {
        VStack(spacing: 14) {
            PopupHeading(text: "New rank")
            RankShield(rank: rank, size: 120, shine: .sparkle)
                .scaleEffect(shown ? 1 : 0.4)
                .rotationEffect(.degrees(shown ? 0 : -18))
            GameTitle(text: rank.name, size: 38, tint: rank.tier.titleTint)
            PopupGift(
                title: "+\(SkillPoints.perSeasonTier) Ability points",
                text: "And a reward of \(Season.reward(rank.place).gems) \(Season.reward(rank.place).gems == 1 ? "gem" : "gems") to claim on the Rank page"
            )
            MenuButton(title: "Continue", style: .primary) {
                Haptics.ui()
                onClose()
            }
            .accessibilityIdentifier("rank-continue")
        }
        .padding(22)
        .frame(maxWidth: 340)
        .background { GameCard(radius: 24) }
        .onAppear {
            Haptics.celebrate()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { shown = true }
        }
        .accessibilityIdentifier("rank-popup")
    }
}

/// A career number that opens something. Quieter than a new season rank.
struct NewTitlePopup: View {
    let rank: CareerRank
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                CareerBadge(number: rank.number, size: 44)
                PopupHeading(text: "You reached \(rank.name)")
            }
            PopupGift(
                title: "Abilities up to level \(Ability.cap(title: rank.title))",
                text: "+\(SkillPoints.perCareerStep) Ability points to spend in Abilities"
            )
            if let weight = rank.title.weight {
                PopupGift(title: "New ball: \(weight.name)", text: weight.summary)
            }
            MenuButton(title: "Continue", style: .primary) {
                Haptics.ui()
                onClose()
            }
            .accessibilityIdentifier("title-continue")
        }
        .padding(20)
        .frame(maxWidth: 320)
        .background { GameCard(radius: 24) }
        .onAppear { Haptics.celebrate() }
        .accessibilityIdentifier("title-popup")
    }
}

private struct PopupHeading: View {
    @Environment(\.appTheme) private var theme
    let text: String

    var body: some View {
        Text(text)
            .font(.gameLabel(15))
            .textCase(.uppercase)
            .foregroundStyle(theme.mutedText)
    }
}

private struct PopupGift: View {
    @Environment(\.appTheme) private var theme
    let title: String
    let text: String

    var body: some View {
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
    let newRank: SeasonRank
    let career: CareerRank
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("\(Season.monthName(medal.month)) season")
                .font(.gameLabel(15))
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            RankShield(rank: medal.rank, size: 110)
            GameTitle(text: medal.rank.name, size: 38, tint: medal.tier.titleTint)
            HStack(spacing: 8) {
                stat("Points", medal.points)
                stat("Wins", medal.wins)
                stat("Days", medal.daysPlayed)
            }
            Text("+\(CareerPoints.seasonEnd(medal.tier).formatted()) career points. Your medal is kept.")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.game.text)
                .multilineTextAlignment(.center)
            Text("A new race starts at \(newRank.name).\nYou keep \(career.name).")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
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
