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
        case .map: Color(hex: 0x12A8A4)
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
        case .map: Color(hex: 0x0B7476)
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
    /// Dark words and signs on keys.
    static let ink = Color(hex: 0x1B1440)

    let sky: Color
    let skyMiddle: Color
    /// Each hill's top and bottom.
    let hillBack: [Color]
    let hillFront: [Color]
    let crest: Color
    let bush: [Color]
    let cloud: Double
    let hasStars: Bool
    /// Names, the best score and the popups.
    let text: Color
    let pill: Color
    let pillText: Color
    let topLine: Color
    let bar: Color
    let barEdge: Color
    let ring: Color
    let ringEdge: Color
    let ball: Color
    let ballEdge: Color
    let popup: Color

    static let day = HomeColors(
        sky: Color(hex: 0x86D6FF), skyMiddle: Color(hex: 0xDDF6FF),
        hillBack: [Color(hex: 0xBDF0A0), Color(hex: 0x86D673)], hillFront: [Color(hex: 0x97DF7E), Color(hex: 0x5DBE5C)],
        crest: Color(hex: 0xE2FFCB).opacity(0.8), bush: [Color(hex: 0xA5EE7E), Color(hex: 0x3FAE4C)],
        cloud: 0.95, hasStars: false,
        text: Color(hex: 0x1B1440), pill: .white, pillText: Color(hex: 0x1B1440),
        topLine: Color(hex: 0xF3AEB8), bar: Color(hex: 0x40B6ED), barEdge: Color(hex: 0x157FB6),
        ring: Color(hex: 0xFFC930), ringEdge: Color(hex: 0xD9950F),
        ball: Color(hex: 0xFF6A22), ballEdge: Color(hex: 0xC43C08), popup: Color(hex: 0x3F7BA0)
    )

    static let night = HomeColors(
        sky: Color(hex: 0x121A52), skyMiddle: Color(hex: 0x2C3F96),
        hillBack: [Color(hex: 0x2F7561), Color(hex: 0x235A4B)], hillFront: [Color(hex: 0x215347), Color(hex: 0x173F38)],
        crest: .white.opacity(0.14), bush: [Color(hex: 0x3A8468), Color(hex: 0x1C4C40)],
        cloud: 0.12, hasStars: true,
        text: .white, pill: Color(hex: 0x1B1440), pillText: .white,
        topLine: Color(hex: 0x8A3F5C), bar: Color(hex: 0x4D5FB4), barEdge: Color(hex: 0x3C4C9C),
        ring: Color(hex: 0xE9D596), ringEdge: Color(hex: 0xA88C4C),
        ball: Color(hex: 0xD9785A), ballEdge: Color(hex: 0xB85C42), popup: Color(hex: 0xA9B4EA)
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
    /// What waits for an answer, and what's new, in the notification list.
    var notices = 0
    /// Something covers Home, so the game behind it can rest.
    let isCovered: Bool
    let menuScale: CGFloat
    let onPlay: () -> Void
    let onOpen: (HomeKey) -> Void
    /// Edits the profile, or makes one.
    let onPlayer: () -> Void
    /// Opens the career and the season.
    var onLadder: () -> Void = {}
    /// Opens the notification list.
    var onBell: () -> Void = {}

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
                safeTop: insets.top, safeBottom: insets.bottom, menuScale: menuScale, showsBest: true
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
            // The career rank and the season tier, where the best score was (it is on the Leaderboard).
            HomeLadderKey(textColor: colors.text, action: onLadder)
                .frame(height: HomeLayout.bestHeight)
                .frame(width: layout.width)
                .offset(y: layout.bestTop)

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
            HomeBellKey(count: notices, colors: colors, action: onBell)
                .offset(x: right - HomeLayout.bellLeft, y: layout.barTop)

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
            size: CGSize(width: width, height: HomeLayout.friendsHeight), radius: HomeLayout.friendsHeight / 2, depth: 6,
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
            size: CGSize(width: width, height: HomeLayout.playHeight), radius: HomeLayout.playHeight / 2, depth: 7,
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
            size: CGSize(width: side, height: side), radius: side / 2, fill: key.fill, edge: key.edge,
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

/// The bell beside Settings: white like the pills, as it tells rather than leads somewhere. It
/// swings when something new comes in.
private struct HomeBellKey: View {
    let count: Int
    let colors: HomeColors
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swing = 0.0

    var body: some View {
        let side = HomeLayout.settingsKey
        Button(action: action) {
            Image("home-bell")
                .resizable()
                .scaledToFit()
                .frame(width: side * 0.675, height: side * 0.675)
                .rotationEffect(.degrees(swing), anchor: .top)
        }
        .buttonStyle(HomeKeyStyle(
            size: CGSize(width: side, height: side), radius: side / 2, fill: colors.pill,
            edge: colors.hasStars ? Color(hex: 0x4B58A8) : Color(hex: 0xA3B2CE), shine: colors.hasStars ? 0.12 : 0
        ))
        .overlay(alignment: .topTrailing) {
            NotificationBadge(count: count)
                .background { if count > 0 { Capsule().fill(.white).padding(-2) } }
                .offset(x: 5, y: -7)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityLabel(count > 0 ? "Notifications, \(count) new" : "Notifications")
        .onChange(of: count) { before, now in
            guard now > before, !reduceMotion else { return }
            swing = 18
            withAnimation(.interpolatingSpring(stiffness: 260, damping: 5)) { swing = 0 }
        }
    }
}

/// Shiny blue STAY over a gold LOW that rests on a bar, with the ball for its O. A picture, so it's the same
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
        .background { MenuBox(fill: colors.pill, edge: Color(hex: 0xA3B2CE), radius: 15, depth: 3, shine: 0, isKey: true, rim: colors.hasStars ? Color(hex: 0x7483D6) : .white).padding(.bottom, -3) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(count)")
    }
}

/// The player's ball, which drops onto a bar with their name when Home opens. Design: Docs/home-redesign.md.
private struct HomePlayerKey: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject private var store = ProgressStore.shared

    let player: HomePlayer?
    let layout: HomeLayout
    let isCovered: Bool
    let action: () -> Void

    @State private var drops = 0

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if player != nil { SeasonTrophy(tier: store.season.tier, size: 20) }
                Text(player?.name ?? "Add your name")
                    .font(.gameLabel(14.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(player == nil ? HomeColors.ink : .white)
            }
        }
        .buttonStyle(HomePlayerStyle(player: player, rank: player == nil ? nil : store.rank, layout: layout, drops: drops))
        // Once each time Home opens, when nothing covers it.
        .onChange(of: isCovered, initial: true) { _, isCovered in
            if !isCovered, !reduceMotion, drops == 0 { drops = 1 }
        }
        .accessibilityLabel(player.map { "Your profile, \($0.name), \(store.rank.name), \(store.season.tier.name) season" } ?? "Make a profile")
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
            shield.stroke(.white, style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
        }
        .frame(width: 16, height: 18)
        .accessibilityHidden(true)
    }
}

private struct HomePlayerStyle: ButtonStyle {
    let player: HomePlayer?
    /// The career shield on the corner of the picture.
    let rank: CareerRank?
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
                .overlay(alignment: .bottomTrailing) {
                    if let rank {
                        // Clear of the bar, which covers the foot of the ball.
                        RankShield(rank: rank, size: layout.ballSize * 0.4)
                            .alignmentGuide(.trailing) { $0[HorizontalAlignment.center] + layout.ballSize * 0.03 }
                            .padding(.bottom, layout.ballSize * 0.1)
                    }
                }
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
                    radius: HomeLayout.nameBar / 2, depth: HomeLayout.nameLip,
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
            Circle().fill(Color(hex: isEmpty ? 0xA3B2CE : 0xD9950F))
                .shadow(color: MenuInk.shadow, radius: 3, y: 2)
            Circle().fill(LinearGradient(
                colors: isEmpty ? [.white, .white] : [Color(hex: 0xFFE27A), Color(hex: 0xFFC930)], startPoint: .top, endPoint: .bottom
            ))
            .padding(.bottom, 2)
            .padding(.horizontal, 1)
            Circle().fill(.white).frame(width: face, height: face)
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

/// An arcade key with a white rim and a little shine. The face sinks into its lip when pressed.
/// It reports the face's width; the lip and the name below add to its height.
private struct HomeKeyStyle: ButtonStyle {
    let size: CGSize
    var radius: CGFloat = 17
    var depth: CGFloat = 5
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
                    radius: radius, depth: depth, fill: fill, edge: edge, shine: shine,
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

/// The rim, shine and side of a key, around whatever it shows.
private struct HomeKeyFace: ViewModifier {
    let radius: CGFloat
    let depth: CGFloat
    let fill: Color
    let edge: Color
    let shine: Double
    let isPressed: Bool

    func body(content: Content) -> some View {
        content
            .offset(y: isPressed ? depth - 1 : 0)
            .padding(.bottom, depth)
            .background { MenuBox(fill: fill, edge: edge, radius: radius, depth: depth, shine: shine, isPressed: isPressed) }
    }
}

// MARK: - Behind the menu

/// Sky, hills, the self-playing game and the saw. Nothing here is touched, heard or saved.
private struct HomeScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.graphics) private var graphics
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

    private var isStill: Bool { reduceMotion || !graphics.homeMoves || isCovered || scenePhase != .active }

    var body: some View {
        ZStack {
            Canvas { context, size in HomePlace(colors: colors).draw(context, size) }
            TimelineView(.animation(minimumInterval: graphics.pictureInterval, paused: isStill)) { timeline in
                picture(of: player.frame(layout, at: timeline.date, isStill: isStill))
            }
        }
        .frame(width: layout.width, height: layout.height)
        .allowsHitTesting(false)
    }

    private func picture(of game: HomeGame) -> some View {
        Canvas { context, size in
            drawGame(game, context, size)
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
            let round = rect.height / 2
            layer.fill(Path(roundedRect: rect.offsetBy(dx: 0, dy: 3.5), cornerRadius: round), with: .color(colors.barEdge))
            layer.fill(Path(roundedRect: rect, cornerRadius: round), with: .color(colors.bar))
            layer.fill(
                Path(roundedRect: CGRect(x: rect.minX + 6, y: rect.minY + 2, width: max(0, rect.width - 14), height: 2.5), cornerRadius: 1.25),
                with: .color(.white.opacity(0.4))
            )
            layer.stroke(Path(roundedRect: rect, cornerRadius: round), with: .color(.white.opacity(0.75)), lineWidth: 1.3)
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
        ball.fill(body, with: .radialGradient(
            Gradient(colors: [Color(hex: 0xFFB37A), colors.ball, colors.ballEdge]),
            center: CGPoint(x: -radius * 0.3, y: -radius * 1.45), startRadius: 0, endRadius: radius * 1.6
        ))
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

/// Home's sky, clouds, hills and bushes. The menus stand in the same place.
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
        hill(context, size, middle: 768, swing: 45, start: 4.14, turns: 1.5, tones: colors.hillBack)
        hill(context, size, middle: 803.5, swing: 39, start: 5.24, turns: 1, tones: colors.hillFront)
        bush(context, x: 24, y: size.height - 24, scale: 0.95)
        bush(context, x: size.width * 0.52, y: size.height - 8, scale: 0.8)
        bush(context, x: size.width - 22, y: size.height - 30, scale: 1.05)
    }

    private func cloud(_ context: GraphicsContext, x: CGFloat, y: CGFloat, scale: CGFloat, opacity: Double) {
        var path = Path()
        path.addEllipse(in: CGRect(x: 0, y: 12, width: 28, height: 28))
        path.addEllipse(in: CGRect(x: 12, y: 0, width: 38, height: 38))
        path.addEllipse(in: CGRect(x: 43, y: 10, width: 30, height: 30))
        path.addRect(CGRect(x: 14, y: 24, width: 44, height: 16))
        let place = CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale)
        if !colors.hasStars {
            context.fill(path.applying(place.translatedBy(x: 0, y: 3)), with: .color(Color(hex: 0xB4DFF5).opacity(opacity * 0.8)))
        }
        context.fill(path.applying(place), with: .color(.white.opacity(opacity)))
    }

    /// A wave across the bottom. `middle` and `swing` are the drawing's, on a screen 844 high.
    private func hill(
        _ context: GraphicsContext, _ size: CGSize, middle: CGFloat, swing: CGFloat,
        start: Double, turns: Double, tones: [Color]
    ) {
        var path = Path()
        var crest = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for i in 0...60 {
            let share = Double(i) / 60
            let y = size.height - 844 + middle + swing * CGFloat(sin(start + share * turns * 2 * .pi))
            let point = CGPoint(x: size.width * CGFloat(share), y: y)
            path.addLine(to: point)
            if i == 0 { crest.move(to: point) } else { crest.addLine(to: point) }
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        let top = size.height - 844 + middle - swing
        context.fill(path, with: .linearGradient(
            Gradient(colors: tones), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + swing * 2 + 20)
        ))
        context.stroke(crest, with: .color(colors.crest), lineWidth: 2.5)
    }

    private func bush(_ context: GraphicsContext, x: CGFloat, y: CGFloat, scale: CGFloat) {
        let place = CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale)
        for leaf in [CGRect(x: -28, y: -4, width: 22, height: 22), CGRect(x: 6, y: -4, width: 22, height: 22), CGRect(x: -17, y: -17, width: 34, height: 34)] {
            let rect = leaf.applying(place)
            context.fill(Path(ellipseIn: rect), with: .radialGradient(
                Gradient(colors: colors.bush), center: CGPoint(x: rect.midX - rect.width * 0.12, y: rect.minY + rect.height * 0.25),
                startRadius: 0, endRadius: rect.width * 0.8
            ))
        }
    }
}
