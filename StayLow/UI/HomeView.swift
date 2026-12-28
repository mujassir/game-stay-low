import SwiftUI

// Home: the game plays itself behind the menu, with the buttons along the edges.
// Design: Docs/home-redesign.md. Sizes and places: HomeLayout. The game: HomeGame.

/// Everywhere Home leads, besides Play.
enum HomeKey: String, CaseIterable, Identifiable {
    case map, arcade, friends, missions, inventory, shop, leaderboard, practice, howToPlay, settings

    static let left: [HomeKey] = [.missions, .inventory, .shop]
    static let right: [HomeKey] = [.leaderboard, .practice, .howToPlay]

    var id: String { rawValue }

    /// Read by VoiceOver. Two are shortened under their keys.
    var name: String {
        switch self {
        case .map: "Map"
        case .arcade: "Arcade"
        case .friends: "Play with Friends"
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
        case .friends: Color(hex: 0xFF9433)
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
        case .friends: Color(hex: 0xA84E00)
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

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Home's colors: a sunny day, or the same place at night.
struct HomeColors {
    /// Outlines of keys.
    static let ink = Color(hex: 0x14102E)

    let sky: Color
    let skyMiddle: Color
    let hillBack: Color
    let hillFront: Color
    let cloud: Double
    let hasStars: Bool
    /// Names, the best score and the popups.
    let text: Color
    let pill: Color
    let pillText: Color
    // The game behind the menu is pale, without dark outlines, so the keys stand out.
    let topLine: Color
    let bar: Color
    let barEdge: Color
    let ring: Color
    let ringEdge: Color
    let ball: Color
    let ballEdge: Color
    let popup: Color
    let saw: Color
    let sawEdge: Color

    static let day = HomeColors(
        sky: Color(hex: 0x8FE0FF), skyMiddle: Color(hex: 0xD9F6FF),
        hillBack: Color(hex: 0x7FD66B), hillFront: Color(hex: 0x55B848),
        cloud: 0.95, hasStars: false,
        text: Color(hex: 0x1B1440), pill: .white, pillText: Color(hex: 0x1B1440),
        topLine: Color(hex: 0xF3AEB8), bar: Color(hex: 0x8CC6E4), barEdge: Color(hex: 0x74B3D6),
        ring: Color(hex: 0xFFEAA6), ringEdge: Color(hex: 0xE3C06A),
        ball: Color(hex: 0xFFB08E), ballEdge: Color(hex: 0xE58F6B), popup: Color(hex: 0x5C93B5),
        saw: Color(hex: 0x8FD58A), sawEdge: Color(hex: 0x74C46D)
    )

    static let night = HomeColors(
        sky: Color(hex: 0x121A52), skyMiddle: Color(hex: 0x2C3F96),
        hillBack: Color(hex: 0x235A4B), hillFront: Color(hex: 0x173F38),
        cloud: 0.12, hasStars: true,
        text: .white, pill: Color(hex: 0x1B1440), pillText: .white,
        topLine: Color(hex: 0x8A3F5C), bar: Color(hex: 0x4D5FB4), barEdge: Color(hex: 0x3C4C9C),
        ring: Color(hex: 0xE9D596), ringEdge: Color(hex: 0xA88C4C),
        ball: Color(hex: 0xD9785A), ballEdge: Color(hex: 0xB85C42), popup: Color(hex: 0xA9B4EA),
        saw: Color(hex: 0x2C5F52), sawEdge: Color(hex: 0x376F60)
    )
}

/// Whose ball stands on the bar at the top.
struct HomePlayer: Equatable {
    let name: String
    let avatar: String?
}

struct HomeView: View {
    let time: HomeTime
    let rings: Int
    let gems: Int
    let bestScore: Int
    /// What Play starts, such as "Map · Level 34".
    let playSubtitle: String
    let missionsToClaim: Int
    /// Nil with no profile yet.
    let player: HomePlayer?
    /// Players in the online team, or 0 with nobody else in it.
    let teamSize: Int
    let friendsOnline: Int
    /// Today's hot forge is still unused.
    let isForgeHot: Bool
    /// Something covers Home, so the game behind it can rest.
    let isCovered: Bool
    let menuScale: CGFloat
    let onPlay: () -> Void
    let onOpen: (HomeKey) -> Void
    /// Edits the profile, or makes one.
    let onPlayer: () -> Void

    var body: some View {
        home(time == .day ? .day : .night)
    }

    private func home(_ colors: HomeColors) -> some View {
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
                menu(layout, colors)
            }
            .frame(width: layout.width, height: layout.height, alignment: .topLeading)
            .scaleEffect(layout.scale, anchor: .topLeading)
            .offset(x: -insets.leading, y: -insets.top)
        }
    }

    private func menu(_ layout: HomeLayout, _ colors: HomeColors) -> some View {
        let left = layout.menu.lowerBound + HomeLayout.margin
        let right = layout.menu.upperBound - HomeLayout.margin
        return ZStack(alignment: .topLeading) {
            HomeTitle(scale: layout.titleScale)
                .frame(width: layout.width)
                .offset(y: layout.titleTop)
            if bestScore > 0 {
                best(colors)
                    .frame(width: layout.width)
                    .offset(y: layout.bestTop)
            }

            VStack(alignment: .leading, spacing: 5) {
                HomePill(icon: "home-ring", name: "Rings", count: rings, colors: colors)
                HomePill(icon: "home-gem", name: "Gems", count: gems, colors: colors)
            }
            .frame(width: HomeLayout.pillWidth, alignment: .leading)
            .offset(x: left, y: layout.barTop - 1)

            HomePlayerKey(player: player, layout: layout, isCovered: isCovered, action: onPlayer)
                .frame(width: layout.width)
                .offset(y: layout.playerTop)

            key(.settings, colors, side: HomeLayout.settingsKey, showsName: false)
                .offset(x: right - HomeLayout.settingsKey, y: layout.barTop)

            side(HomeKey.left, layout, colors)
                .offset(x: left, y: layout.sideTop)
            side(HomeKey.right, layout, colors)
                .offset(x: right - HomeLayout.sideKey, y: layout.sideTop)

            friendsKey(width: right - left)
                .offset(x: left, y: layout.friendsTop)

            HStack(alignment: .top, spacing: 0) {
                key(.map, colors, side: HomeLayout.bottomKey)
                Spacer(minLength: 0)
                playKey(width: layout.playWidth)
                Spacer(minLength: 0)
                key(.arcade, colors, side: HomeLayout.bottomKey)
            }
            .frame(width: right - left)
            .offset(x: left, y: layout.bottomTop)
        }
        .frame(width: layout.width, height: layout.height, alignment: .topLeading)
    }

    private func best(_ colors: HomeColors) -> some View {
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

    /// The orange key above Play. Says who's there: the team, else friends online.
    private func friendsKey(width: CGFloat) -> some View {
        Button {
            onOpen(.friends)
        } label: {
            HStack(spacing: 10) {
                Image(HomeKey.friends.icon)
                    .resizable()
                    .frame(width: 42, height: 42)
                Text(HomeKey.friends.name)
                    .font(.gameDisplay(16))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let company {
                    Text(company)
                        .font(.gameLabel(13))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background { Capsule().fill(.white) }
                }
            }
            .padding(.horizontal, 10)
            .foregroundStyle(HomeColors.ink)
        }
        .buttonStyle(HomeKeyStyle(
            size: CGSize(width: width, height: HomeLayout.friendsHeight), radius: 20, depth: 6,
            fill: HomeKey.friends.fill, edge: HomeKey.friends.edge, shine: 0.4
        ))
        .accessibilityLabel(spokenName(.friends))
    }

    private var company: String? {
        if teamSize > 0 { return "\(teamSize) in team" }
        return friendsOnline > 0 ? "\(friendsOnline) online" : nil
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

    private func side(_ keys: [HomeKey], _ layout: HomeLayout, _ colors: HomeColors) -> some View {
        VStack(spacing: layout.sideGap) {
            ForEach(keys) { key($0, colors, side: HomeLayout.sideKey) }
        }
    }

    private func key(_ key: HomeKey, _ colors: HomeColors, side: CGFloat, showsName: Bool = true) -> some View {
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
        case .friends where teamSize > 0: "Play with Friends, \(teamSize) in your team"
        case .friends where friendsOnline > 0: "Play with Friends, \(friendsOnline) online"
        case .inventory where isForgeHot: "Inventory, hot forge ready"
        default: key.name
        }
    }
}

/// Shiny blue STAY over LOW, which steps down with the ball on its W. A picture, so it's the same
/// on every phone: made from Docs/home-redesign/title.html.
private struct HomeTitle: View {
    let scale: CGFloat

    /// The picture has this much room above the letters.
    private static let margin: CGFloat = 8

    var body: some View {
        Image("home-title")
            .resizable()
            .interpolation(.high)
            .frame(width: 270 * scale, height: 164 * scale)
            .padding(.top, -Self.margin * scale)
            .frame(height: HomeLayout.titleHeight * scale, alignment: .top)
            .accessibilityElement()
            .accessibilityLabel("Stay Low")
            .accessibilityAddTraits([.isHeader, .isImage])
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
                .font(.gameLabel(15))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(colors.pillText)
                .contentTransition(.numericText(value: Double(count)))
                .animation(.snappy(duration: 0.25), value: count)
        }
        .padding(.leading, 7)
        .padding(.trailing, 11)
        .frame(height: HomeLayout.pillHeight)
        .background { Capsule().fill(colors.pill) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(count)")
    }
}

/// The player's ball, which drops onto a bar with their name when Home opens. Design: Docs/home-redesign.md.
private struct HomePlayerKey: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let player: HomePlayer?
    let layout: HomeLayout
    let isCovered: Bool
    let action: () -> Void

    @State private var drops = 0

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if player != nil { HomeRankShield() }
                Text(player?.name ?? "Add your name")
                    .font(.gameLabel(14.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(player == nil ? HomeColors.ink : .white)
            }
        }
        .buttonStyle(HomePlayerStyle(player: player, layout: layout, drops: drops))
        // Once each time Home opens, when nothing covers it.
        .onChange(of: isCovered, initial: true) { _, isCovered in
            if !isCovered, !reduceMotion, drops == 0 { drops = 1 }
        }
        .accessibilityLabel(player.map { "Your profile, \($0.name)" } ?? "Make a profile")
    }
}

/// The same gold shield for everyone until there are ranks (#15).
private struct HomeRankShield: View {
    var body: some View {
        let shield = Path { path in
            path.move(to: CGPoint(x: 8, y: 1.5))
            path.addLine(to: CGPoint(x: 14, y: 3.5))
            path.addLine(to: CGPoint(x: 14, y: 8.5))
            path.addQuadCurve(to: CGPoint(x: 8, y: 16.5), control: CGPoint(x: 14, y: 13.5))
            path.addQuadCurve(to: CGPoint(x: 2, y: 8.5), control: CGPoint(x: 2, y: 13.5))
            path.addLine(to: CGPoint(x: 2, y: 3.5))
            path.closeSubpath()
        }
        ZStack {
            shield.fill(Color(hex: 0xFFD21F))
            shield.stroke(HomeColors.ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        .frame(width: 16, height: 18)
        .accessibilityHidden(true)
    }
}

private struct HomePlayerStyle: ButtonStyle {
    let player: HomePlayer?
    let layout: HomeLayout
    let drops: Int

    private struct Pose {
        var y: CGFloat = 0
        var squash: CGFloat = 0
    }

    func makeBody(configuration: Configuration) -> some View {
        // The bar's top edge covers the foot of the ball.
        VStack(spacing: -2) {
            HomeBall(player: player, size: layout.ballSize)
                .keyframeAnimator(initialValue: Pose(), trigger: drops) { ball, pose in
                    ball
                        .scaleEffect(x: 1 + pose.squash * 0.12, y: 1 - pose.squash * 0.14, anchor: .bottom)
                        .offset(y: pose.y)
                } keyframes: { _ in
                    KeyframeTrack(\.y) {
                        // From above the screen.
                        MoveKeyframe(-(layout.playerTop + layout.ballSize + 10))
                        LinearKeyframe(-(layout.playerTop + layout.ballSize + 10), duration: 0.25)
                        CubicKeyframe(0, duration: 0.32, startVelocity: 0, endVelocity: 600)
                        CubicKeyframe(-14, duration: 0.17, startVelocity: -170, endVelocity: 0)
                        CubicKeyframe(0, duration: 0.17, startVelocity: 0, endVelocity: 170)
                    }
                    KeyframeTrack(\.squash) {
                        MoveKeyframe(0)
                        LinearKeyframe(0, duration: 0.55)
                        CubicKeyframe(1, duration: 0.05)
                        CubicKeyframe(0, duration: 0.12)
                        LinearKeyframe(0, duration: 0.17)
                        CubicKeyframe(0.4, duration: 0.05)
                        CubicKeyframe(0, duration: 0.14)
                    }
                }
                .offset(y: configuration.isPressed ? HomeLayout.nameLip - 1 : 0)
            configuration.label
                .padding(.horizontal, 12)
                .frame(minWidth: min(138, layout.nameWidth), minHeight: HomeLayout.nameBar, maxHeight: HomeLayout.nameBar)
                .modifier(HomeKeyFace(
                    radius: HomeLayout.nameBar / 2, depth: HomeLayout.nameLip, line: 2.5,
                    fill: Color(hex: player == nil ? 0xFFD21F : 0x1466D8), edge: Color(hex: player == nil ? 0xB87700 : 0x0A3A86),
                    shine: 0.35, isPressed: configuration.isPressed
                ))
        }
        .frame(maxWidth: layout.nameWidth)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// The player's avatar in a gold frame, or a + with no profile yet.
private struct HomeBall: View {
    let player: HomePlayer?
    let size: CGFloat

    private var isEmpty: Bool { player == nil }

    var body: some View {
        let face = size - 13
        ZStack {
            Circle().fill(HomeColors.ink)
            // The shine is what shows of a light circle above a lower one.
            Circle().fill(isEmpty ? .white : Color(hex: 0xFFE68F)).padding(2.5)
            Circle().fill(isEmpty ? .white : Color(hex: 0xFFC71F)).padding(2.5).offset(y: 2.5)
                .mask { Circle().padding(2.5) }
            Circle().fill(HomeColors.ink).frame(width: face, height: face)
            picture(face - 5)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func picture(_ side: CGFloat) -> some View {
        if let player, PlayerAvatar.known(player.avatar) != nil {
            // Some pictures have clear corners.
            AvatarView(avatar: player.avatar, name: player.name, size: side)
                .background { Circle().fill(Color(hex: 0xD9F6FF)) }
        } else {
            // The first letter, on the color of the player's own ball.
            Circle().fill(player == nil ? .white : Color(hex: 0xFF8C1F))
                .frame(width: side, height: side)
                .overlay {
                    if let player {
                        Text(player.name.prefix(1).uppercased()).font(.gameLabel(side * 0.55))
                    } else {
                        Image(systemName: "plus").font(.system(size: side * 0.5, weight: .heavy))
                    }
                }
                .foregroundStyle(HomeColors.ink)
        }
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
        VStack(spacing: 0) {
            configuration.label
                .frame(width: size.width, height: size.height)
                .modifier(HomeKeyFace(
                    radius: radius, depth: depth, line: line, fill: fill, edge: edge, shine: shine,
                    isPressed: configuration.isPressed
                ))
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

/// The outline, shine and lip of a key, around whatever it shows.
private struct HomeKeyFace: ViewModifier {
    let radius: CGFloat
    let depth: CGFloat
    let line: CGFloat
    let fill: Color
    let edge: Color
    let shine: Double
    let isPressed: Bool

    func body(content: Content) -> some View {
        let outer = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: radius - line, style: .continuous)
        content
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
            .offset(y: isPressed ? depth - 1 : 0)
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
            Canvas { context, size in HomePlace(colors: colors).draw(context, size) }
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
            HomePlace(colors: colors).drawSaw(context, size, turn: Double(game.seconds) * 0.45)
        }
    }

    // MARK: Game

    private func drawGame(_ game: HomeGame, _ context: GraphicsContext, _ size: CGSize) {
        // The line at the top that ends a run.
        context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 5)), with: .color(colors.topLine))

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
                layer.stroke(band, with: .color(colors.ringEdge), lineWidth: 7)
                layer.stroke(band, with: .color(colors.ring), lineWidth: 4.6)
            }
        }

        // Landing squashes the ball against the bar.
        let radius = HomeGame.ballRadius
        var ball = context
        ball.translateBy(x: game.ball.x, y: game.ball.y + radius)
        ball.scaleBy(x: 1 + game.squash * 0.22, y: 1 - game.squash * 0.25)
        let body = Path(ellipseIn: CGRect(x: -radius, y: -2 * radius, width: 2 * radius, height: 2 * radius))
        ball.fill(body, with: .color(colors.ball))
        ball.stroke(body, with: .color(colors.ballEdge), lineWidth: 2.4)
        ball.fill(
            Path(ellipseIn: CGRect(x: -6.6, y: -radius - 7.2, width: 7.2, height: 4.4)),
            with: .color(.white.opacity(0.85))
        )

        for popup in game.popups {
            var layer = context
            layer.opacity = Double(max(0, popup.alpha))
            layer.draw(
                Text(popup.text).font(.gameLabel(14)).foregroundStyle(colors.popup),
                at: CGPoint(x: popup.x, y: popup.y - 5)
            )
        }
    }
}

/// Home's sky, clouds, hills and saws. The menus stand in the same place.
struct HomePlace {
    let colors: HomeColors

    func draw(_ context: GraphicsContext, _ size: CGSize) {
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

    private static let blade: Path = {
        var path = Path()
        for i in 0..<11 {
            let angle = Double(i) / 11 * 2 * .pi
            let tip = CGPoint(x: 28 * cos(angle), y: 28 * sin(angle))
            if i == 0 { path.move(to: tip) } else { path.addLine(to: tip) }
            path.addLine(to: CGPoint(x: 20.2 * cos(angle + 0.43), y: 20.2 * sin(angle + 0.43)))
        }
        path.closeSubpath()
        return path
    }()

    /// Half sunk in the grass, in its colors.
    func drawSaw(_ context: GraphicsContext, _ size: CGSize, turn: Double) {
        for (i, x) in stride(from: CGFloat(0), to: size.width + 28, by: 48).enumerated() {
            let center = CGPoint(x: x, y: size.height - 4)
            let blade = Self.blade.applying(
                CGAffineTransform(translationX: center.x, y: center.y).rotated(by: CGFloat(turn) + CGFloat(i))
            )
            context.fill(blade, with: .color(colors.saw))
            context.stroke(blade, with: .color(colors.sawEdge), lineWidth: 1.5)
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - 8.4, y: center.y - 8.4, width: 16.8, height: 16.8)),
                with: .color(colors.hillFront)
            )
        }
    }
}
