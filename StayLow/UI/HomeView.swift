import SwiftUI

// Home: the game plays itself behind the menu, with the buttons along the edges.
// Design: Docs/home-redesign.md. Sizes and places: HomeLayout. The game: HomeGame.

/// Everywhere Home leads, besides Play.
enum HomeKey: String, CaseIterable, Identifiable {
    case map, arcade, missions, inventory, shop, leaderboard, practice, howToPlay, settings

    static let left: [HomeKey] = [.missions, .inventory, .shop]
    static let right: [HomeKey] = [.leaderboard, .practice, .howToPlay]

    var id: String { rawValue }

    /// Read by VoiceOver. Two are shortened under their keys.
    var name: String {
        switch self {
        case .map: "Map"
        case .arcade: "Arcade"
        case .missions: "Missions"
        case .inventory: "Inventory"
        case .shop: "Shop"
        case .leaderboard: "Leaderboard"
        case .practice: "Practice"
        case .howToPlay: "How to Play"
        case .settings: "Settings"
        }
    }

    var shortName: String {
        switch self {
        case .leaderboard: "Ranks"
        case .howToPlay: "How to"
        default: name
        }
    }

    var icon: String {
        switch self {
        case .leaderboard: "home-ranks"
        case .howToPlay: "home-help"
        default: "home-\(rawValue)"
        }
    }

    var fill: Color {
        switch self {
        case .map: Color(hex: 0x2FB84F)
        case .arcade: Color(hex: 0x7A3CF0)
        case .missions: Color(hex: 0x1466D8)
        case .inventory: Color(hex: 0x7C4A25)
        case .shop: Color(hex: 0xE0389A)
        case .leaderboard: Color(hex: 0x3D4A86)
        case .practice: Color(hex: 0x17A2E6)
        case .howToPlay: Color(hex: 0xF2B400)
        case .settings: Color(hex: 0xD8323C)
        }
    }

    var edge: Color {
        switch self {
        case .map: Color(hex: 0x176B2B)
        case .arcade: Color(hex: 0x45199C)
        case .missions: Color(hex: 0x0A3A86)
        case .inventory: Color(hex: 0x472610)
        case .shop: Color(hex: 0x8A1459)
        case .leaderboard: Color(hex: 0x1F2856)
        case .practice: Color(hex: 0x0A5F8F)
        case .howToPlay: Color(hex: 0x9C6A00)
        case .settings: Color(hex: 0x841019)
        }
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Home's colors: a sunny day, or the same place at night.
private struct HomeColors {
    /// Outlines of keys, the title, the ball and the saw.
    static let ink = Color(hex: 0x14102E)

    let sky: Color
    let skyMiddle: Color
    let hillBack: Color
    let hillFront: Color
    let cloud: Double
    let hasStars: Bool
    let stay: Color
    let stayDrop: Color
    /// Names, the best score and the popups.
    let text: Color
    let pill: Color
    let pillText: Color
    let bar: Color
    let barEdge: Color

    static let day = HomeColors(
        sky: Color(hex: 0x8FE0FF), skyMiddle: Color(hex: 0xD9F6FF),
        hillBack: Color(hex: 0x7FD66B), hillFront: Color(hex: 0x55B848),
        cloud: 0.95, hasStars: false,
        stay: Color(hex: 0x1B1440), stayDrop: .white,
        text: Color(hex: 0x1B1440), pill: .white, pillText: Color(hex: 0x1B1440),
        bar: Color(hex: 0x1B1440), barEdge: Color(hex: 0x5FB4DC)
    )

    static let night = HomeColors(
        sky: Color(hex: 0x121A52), skyMiddle: Color(hex: 0x2C3F96),
        hillBack: Color(hex: 0x235A4B), hillFront: Color(hex: 0x173F38),
        cloud: 0.12, hasStars: true,
        stay: .white, stayDrop: ink,
        text: .white, pill: Color(hex: 0x1B1440), pillText: .white,
        bar: Color(hex: 0xF2F0FB), barEdge: Color(hex: 0x6C7BD6)
    )
}

struct HomeView: View {
    @Environment(\.appTheme) private var theme

    let rings: Int
    let gems: Int
    let bestScore: Int
    /// What Play starts, such as "Map · Level 34".
    let playSubtitle: String
    let missionsToClaim: Int
    /// Players in the online team, or 0.
    let teamSize: Int
    /// Today's hot forge is still unused.
    let isForgeHot: Bool
    /// Something covers Home, so the game behind it can rest.
    let isCovered: Bool
    let menuScale: CGFloat
    let onPlay: () -> Void
    let onOpen: (HomeKey) -> Void

    private var colors: HomeColors { theme.isLight ? .day : .night }

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let layout = HomeLayout(
                screen: CGSize(
                    width: geo.size.width + insets.leading + insets.trailing,
                    height: geo.size.height + insets.top + insets.bottom
                ),
                safeTop: insets.top, safeBottom: insets.bottom, menuScale: menuScale, showsBest: bestScore > 0
            )
            ZStack(alignment: .topLeading) {
                HomeScene(layout: layout, colors: colors, isCovered: isCovered)
                    .accessibilityHidden(true)
                menu(layout)
            }
            .frame(width: layout.width, height: layout.height, alignment: .topLeading)
            .scaleEffect(layout.scale, anchor: .topLeading)
            .offset(x: -insets.leading, y: -insets.top)
        }
    }

    private func menu(_ layout: HomeLayout) -> some View {
        let left = layout.menu.lowerBound + HomeLayout.margin
        let right = layout.menu.upperBound - HomeLayout.margin
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 6) {
                HomeTitle(colors: colors)
                    .scaleEffect(layout.titleScale, anchor: .top)
                    .frame(height: HomeLayout.titleHeight * layout.titleScale, alignment: .top)
                if bestScore > 0 { best }
            }
            .frame(width: layout.width)
            .offset(y: layout.titleTop)

            HStack(spacing: 8) {
                HomePill(icon: "home-ring", name: "Rings", count: rings, colors: colors)
                HomePill(icon: "home-gem", name: "Gems", count: gems, colors: colors)
            }
            .frame(maxWidth: right - left - HomeLayout.settingsKey - 12, alignment: .leading)
            .offset(x: left, y: layout.barTop + 4)

            key(.settings, side: HomeLayout.settingsKey, showsName: false)
                .offset(x: right - HomeLayout.settingsKey, y: layout.barTop)

            side(HomeKey.left, layout)
                .offset(x: left, y: layout.sideTop)
            side(HomeKey.right, layout)
                .offset(x: right - HomeLayout.sideKey, y: layout.sideTop)

            HStack(alignment: .top, spacing: 0) {
                key(.map, side: HomeLayout.bottomKey)
                Spacer(minLength: 0)
                playKey(width: layout.playWidth)
                Spacer(minLength: 0)
                key(.arcade, side: HomeLayout.bottomKey)
            }
            .frame(width: right - left)
            .offset(x: left, y: layout.bottomTop)
        }
        .frame(width: layout.width, height: layout.height, alignment: .topLeading)
    }

    private var best: some View {
        HStack(spacing: 5) {
            Image(systemName: "crown.fill")
                .font(.system(size: 12, weight: .bold))
                .accessibilityHidden(true)
            Text("BEST \(bestScore.formatted())")
                .font(.gameLabel(14))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(colors.text)
        .frame(height: HomeLayout.bestHeight)
    }

    private func playKey(width: CGFloat) -> some View {
        Button(action: onPlay) {
            VStack(spacing: 1) {
                Text("Play")
                    .font(.gameDisplay(30))
                    .textCase(.uppercase)
                Text(playSubtitle)
                    .font(.gameLabel(13))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 10)
            }
            .foregroundStyle(Color(hex: 0x1B1440))
        }
        .buttonStyle(HomeKeyStyle(
            size: CGSize(width: width, height: HomeLayout.playHeight), radius: 24, depth: 8, line: 3,
            fill: Color(hex: 0xFFD21F), edge: Color(hex: 0xB87700), shine: 0.45
        ))
        .accessibilityLabel("Play, \(playSubtitle)")
    }

    private func side(_ keys: [HomeKey], _ layout: HomeLayout) -> some View {
        VStack(spacing: layout.sideGap) {
            ForEach(keys) { key($0, side: HomeLayout.sideKey) }
        }
    }

    private func key(_ key: HomeKey, side: CGFloat, showsName: Bool = true) -> some View {
        Button {
            onOpen(key)
        } label: {
            Image(key.icon)
                .resizable()
                .scaledToFit()
                .frame(width: side * 0.675, height: side * 0.675)
        }
        .buttonStyle(HomeKeyStyle(
            size: CGSize(width: side, height: side), fill: key.fill, edge: key.edge,
            name: showsName ? key.shortName : nil, nameColor: colors.text
        ))
        .overlay(alignment: .topTrailing) {
            mark(key)
                .offset(x: 7, y: -7)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityLabel(spokenName(key))
    }

    @ViewBuilder
    private func mark(_ key: HomeKey) -> some View {
        switch key {
        case .missions:
            NotificationBadge(count: missionsToClaim)
                .background { Capsule().fill(.white).padding(-2) }
        case .arcade:
            NotificationBadge(count: teamSize)
                .background { Capsule().fill(.white).padding(-2) }
        case .inventory where isForgeHot:
            Image(systemName: "flame.fill")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background { Circle().fill(Color(hex: 0xD95A05)) }
                .background { Circle().fill(.white).padding(-2) }
        default:
            EmptyView()
        }
    }

    private func spokenName(_ key: HomeKey) -> String {
        switch key {
        case .missions where missionsToClaim > 0: "Missions, \(missionsToClaim) to claim"
        case .arcade where teamSize > 0: "Arcade, \(teamSize) in your team"
        case .inventory where isForgeHot: "Inventory, hot forge ready"
        default: key.name
        }
    }
}

/// Navy STAY over LOW in green, yellow and orange-red bands.
private struct HomeTitle: View {
    let colors: HomeColors

    private static let line: CGFloat = 3.5
    private static let drop: CGFloat = 6

    var body: some View {
        VStack(spacing: 0) {
            Text("STAY")
                .font(.gameDisplay(50))
                .foregroundStyle(colors.stay)
                .shadow(color: colors.stayDrop, radius: 0, y: 4)
                .frame(height: 45)
            low
                .frame(height: 64)
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stay Low")
        .accessibilityAddTraits(.isHeader)
    }

    private var word: some View {
        Text("LOW").font(.gameDisplay(76))
    }

    /// The word drawn around itself makes the outline, and once more lower down, its thickness.
    private var low: some View {
        ZStack {
            ForEach(0..<32, id: \.self) { i in
                let angle = Double(i % 16) / 16 * 2 * .pi
                word
                    .foregroundStyle(HomeColors.ink)
                    .offset(
                        x: CGFloat(cos(angle)) * Self.line,
                        y: CGFloat(sin(angle)) * Self.line + (i < 16 ? Self.drop : 0)
                    )
            }
            // The bands' places are shares of the text's line, whose capitals fill about 0.21 to 0.80.
            word.foregroundStyle(LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x7BE01E), location: 0.44),
                    .init(color: Color(hex: 0xFFD21F), location: 0.44),
                    .init(color: Color(hex: 0xFFD21F), location: 0.58),
                    .init(color: Color(hex: 0xFF5A36), location: 0.58)
                ],
                startPoint: .top, endPoint: .bottom
            ))
        }
    }
}

private struct HomePill: View {
    let icon: String
    let name: String
    let count: Int
    let colors: HomeColors

    var body: some View {
        HStack(spacing: 6) {
            Image(icon)
                .resizable()
                .frame(width: 22, height: 22)
            Text(count.formatted())
                .font(.gameLabel(16))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(colors.pillText)
                .contentTransition(.numericText(value: Double(count)))
                .animation(.snappy(duration: 0.25), value: count)
        }
        .padding(.leading, 8)
        .padding(.trailing, 13)
        .frame(height: 36)
        .background { Capsule().fill(colors.pill) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(count)")
    }
}

/// An outlined arcade key with a shine along its top. The face sinks into its lip when pressed.
/// It reports the face's width; the lip and the name below add to its height.
private struct HomeKeyStyle: ButtonStyle {
    let size: CGSize
    var radius: CGFloat = 17
    var depth: CGFloat = 5
    var line: CGFloat = 2.5
    let fill: Color
    let edge: Color
    var shine = 0.35
    var name: String?
    var nameColor: Color = .primary

    func makeBody(configuration: Configuration) -> some View {
        let outer = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: radius - line, style: .continuous)
        VStack(spacing: 0) {
            configuration.label
                .frame(width: size.width, height: size.height)
                .background {
                    ZStack {
                        outer.fill(HomeColors.ink)
                        // The shine is what shows of a light face above a lower one.
                        inner.fill(fill)
                            .overlay { inner.fill(.white.opacity(shine)) }
                            .overlay { inner.fill(fill).offset(y: line + 1) }
                            .clipShape(inner)
                            .padding(line)
                    }
                }
                .offset(y: configuration.isPressed ? depth - 1 : 0)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: radius + line, style: .continuous)
                            .fill(HomeColors.ink)
                            .padding(-line)
                        outer.fill(edge)
                    }
                    .offset(y: depth)
                }
                .padding(.bottom, depth)
            if let name {
                Text(name)
                    .font(.gameLabel(12))
                    .foregroundStyle(nameColor)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: size.width, height: 14)
                    .padding(.top, 6)
            }
        }
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

// MARK: - Behind the menu

/// Sky, hills, the self-playing game and the saw. Nothing here is touched, heard or saved.
private struct HomeScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    let layout: HomeLayout
    let colors: HomeColors
    let isCovered: Bool

    @State private var player = Player()

    /// Keeps the game between frames. A new layout starts a new game.
    private final class Player {
        private var game: HomeGame?
        private var last: Date?

        func frame(_ layout: HomeLayout, at date: Date, isStill: Bool) -> HomeGame {
            var next: HomeGame
            if let game, game.lane == layout.lane, game.height == layout.height, game.target == layout.gameTarget {
                next = game
            } else {
                next = HomeGame(lane: layout.lane, height: layout.height, target: layout.gameTarget)
            }
            if let last, !isStill { next.advance(date.timeIntervalSince(last)) }
            last = date
            game = next
            return next
        }
    }

    private var isStill: Bool { reduceMotion || isCovered || scenePhase != .active }

    var body: some View {
        ZStack {
            Canvas { context, size in drawPlace(context, size) }
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isStill)) { timeline in
                picture(of: player.frame(layout, at: timeline.date, isStill: isStill))
            }
        }
        .frame(width: layout.width, height: layout.height)
        .allowsHitTesting(false)
    }

    private func picture(of game: HomeGame) -> some View {
        Canvas { context, size in
            drawGame(game, context, size)
            drawSaw(context, size, turn: Double(game.seconds) * 3)
        }
    }

    // MARK: Place

    private func drawPlace(_ context: GraphicsContext, _ size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height * 0.42)
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(colors: [colors.skyMiddle, colors.sky]), center: center,
                startRadius: 0, endRadius: 0.75 * hypot(size.width / 2, size.height * 0.58)
            )
        )
        if colors.hasStars {
            var rng = SplitMix64(seed: 34)
            for _ in 0..<60 {
                let x = CGFloat(rng.unit()) * size.width
                let y = CGFloat(rng.unit()) * size.height * 0.8
                let side = 1.4 + 1.8 * CGFloat(rng.unit())
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: side, height: side)),
                    with: .color(.white.opacity(0.35 + 0.55 * rng.unit()))
                )
            }
        }
        cloud(context, x: size.width - 78, y: size.height * 0.275, scale: 1.25, opacity: colors.cloud)
        cloud(context, x: -22, y: size.height * 0.232, scale: 1.35, opacity: colors.cloud)
        cloud(context, x: size.width * 0.246, y: size.height * 0.616, scale: 0.95, opacity: colors.cloud * 0.8)
        hill(context, size, middle: 768, swing: 45, start: 4.14, turns: 1.5, color: colors.hillBack)
        hill(context, size, middle: 803.5, swing: 39, start: 5.24, turns: 1, color: colors.hillFront)
    }

    private func cloud(_ context: GraphicsContext, x: CGFloat, y: CGFloat, scale: CGFloat, opacity: Double) {
        var path = Path()
        path.addEllipse(in: CGRect(x: 0, y: 12, width: 28, height: 28))
        path.addEllipse(in: CGRect(x: 12, y: 0, width: 38, height: 38))
        path.addEllipse(in: CGRect(x: 43, y: 10, width: 30, height: 30))
        path.addRect(CGRect(x: 14, y: 24, width: 44, height: 16))
        context.fill(
            path.applying(CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale)),
            with: .color(.white.opacity(opacity))
        )
    }

    /// A wave across the bottom. `middle` and `swing` are the drawing's, on a screen 844 high.
    private func hill(
        _ context: GraphicsContext, _ size: CGSize, middle: CGFloat, swing: CGFloat,
        start: Double, turns: Double, color: Color
    ) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for i in 0...60 {
            let share = Double(i) / 60
            let y = size.height - 844 + middle + swing * CGFloat(sin(start + share * turns * 2 * .pi))
            path.addLine(to: CGPoint(x: size.width * CGFloat(share), y: y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    // MARK: Game

    private func drawGame(_ game: HomeGame, _ context: GraphicsContext, _ size: CGSize) {
        // The line at the top that ends a run.
        context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 5)), with: .color(Color(hex: 0xE3263A)))

        for bar in game.bars {
            let shown = min(1, (bar.y - layout.gameTop) / 24, (layout.gameBottom - bar.y) / 24)
            guard shown > 0 else { continue }
            var layer = context
            layer.opacity = Double(shown)
            let rect = CGRect(x: bar.x - bar.width / 2, y: bar.y, width: bar.width, height: HomeGame.barHeight)
            layer.fill(Path(roundedRect: rect.offsetBy(dx: 0, dy: 4), cornerRadius: 6), with: .color(colors.barEdge))
            layer.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(colors.bar))
            for ring in bar.rings where !ring.isTaken {
                let band = Path(ellipseIn: CGRect(x: ring.x - 6, y: bar.y - HomeGame.ringLift - 6, width: 12, height: 12))
                layer.stroke(band, with: .color(Color(hex: 0x9A5B00)), lineWidth: 7)
                layer.stroke(band, with: .color(Color(hex: 0xFFC71F)), lineWidth: 4.6)
            }
        }

        // Landing squashes the ball against the bar.
        let radius = HomeGame.ballRadius
        var ball = context
        ball.translateBy(x: game.ball.x, y: game.ball.y + radius)
        ball.scaleBy(x: 1 + game.squash * 0.22, y: 1 - game.squash * 0.25)
        let body = Path(ellipseIn: CGRect(x: -radius, y: -2 * radius, width: 2 * radius, height: 2 * radius))
        ball.fill(body, with: .color(Color(hex: 0xFF5A1F)))
        ball.stroke(body, with: .color(HomeColors.ink), lineWidth: 2.4)
        ball.fill(
            Path(ellipseIn: CGRect(x: -6.6, y: -radius - 7.2, width: 7.2, height: 4.4)),
            with: .color(.white.opacity(0.85))
        )

        for popup in game.popups {
            var layer = context
            layer.opacity = Double(max(0, popup.alpha))
            layer.draw(
                Text(popup.text).font(.gameLabel(14)).foregroundStyle(colors.text),
                at: CGPoint(x: popup.x, y: popup.y - 5)
            )
        }
    }

    private static let blade: Path = {
        var path = Path()
        for i in 0..<11 {
            let angle = Double(i) / 11 * 2 * .pi
            let tip = CGPoint(x: 18 * cos(angle), y: 18 * sin(angle))
            if i == 0 { path.move(to: tip) } else { path.addLine(to: tip) }
            path.addLine(to: CGPoint(x: 13 * cos(angle + 0.43), y: 13 * sin(angle + 0.43)))
        }
        path.closeSubpath()
        return path
    }()

    private func drawSaw(_ context: GraphicsContext, _ size: CGSize, turn: Double) {
        let base = size.height - 14
        for x in stride(from: CGFloat(0), to: size.width + 30, by: 30) {
            let blade = Self.blade.applying(
                CGAffineTransform(translationX: x, y: base).rotated(by: CGFloat(turn) + x)
            )
            context.fill(blade, with: .color(Color(hex: 0xCFD4E6)))
            context.stroke(blade, with: .color(HomeColors.ink), lineWidth: 2)
        }
        context.fill(Path(CGRect(x: 0, y: base, width: size.width, height: 14)), with: .color(Color(hex: 0xC91F2C)))
        var stripes = Path()
        for x in stride(from: CGFloat(-14), to: size.width, by: 28) {
            stripes.move(to: CGPoint(x: x, y: size.height))
            stripes.addLine(to: CGPoint(x: x + 14, y: base))
            stripes.addLine(to: CGPoint(x: x + 28, y: base))
            stripes.addLine(to: CGPoint(x: x + 14, y: size.height))
            stripes.closeSubpath()
        }
        context.fill(stripes, with: .color(Color(hex: 0x7D0D18)))
    }
}
