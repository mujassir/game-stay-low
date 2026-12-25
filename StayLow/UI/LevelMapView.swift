import SwiftUI

/// The 100-level map: a winding path down through nine zones, from the sky to the deep.
struct LevelMapView: View {
    @ObservedObject private var store = MapProgressStore.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The level just passed: plays the pass animation once.
    let celebration: LevelResult?
    /// After the animation, open the next level's card (the result screen's Next).
    let opensNext: Bool
    let onPlay: (Int) -> Void
    let onBack: () -> Void

    @State private var selected: Int?
    /// Where the player's ball sits; nil means the current level.
    @State private var markerLevel: Int?
    /// How far the ball has travelled along the road to the next level, 0 to 1.
    @State private var hop: CGFloat = 0
    /// The passed level's stars shown so far during the animation.
    @State private var revealedStars: Int?
    @State private var stampScale: CGFloat = 1
    @State private var bossShake = 0
    @State private var zoneBanner: MapZone?
    @State private var didAnimate = false
    /// A title this pass just earned: Champion or Legend.
    @State private var earnedTitle: MapTitle?

    init(celebration: LevelResult?, opensNext: Bool, onPlay: @escaping (Int) -> Void, onBack: @escaping () -> Void) {
        self.celebration = celebration
        self.opensNext = opensNext
        self.onPlay = onPlay
        self.onBack = onBack
        // Open on the moment before the pass: the ball still on the passed level, its
        // stars not in yet, so the first frame doesn't show the end of the animation.
        if let result = celebration {
            _markerLevel = State(initialValue: result.level)
            _revealedStars = State(initialValue: 0)
            _stampScale = State(initialValue: 0.2)
        }
    }

    private var game: GamePalette { theme.game }
    private var progress: MapProgress { store.progress }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            ScrollViewReader { proxy in
                GeometryReader { geo in
                ScrollView(.vertical) {
                    MapCanvas(
                        width: geo.size.width,
                        viewport: geo.size.height,
                        progress: progress,
                        markerLevel: markerLevel ?? progress.currentLevel,
                        hop: hop,
                        celebrating: celebration?.level,
                        revealedStars: revealedStars,
                        stampScale: stampScale,
                        bossShake: bossShake,
                        onTap: { level in
                            Haptics.ui()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selected = level }
                        }
                    )
                }
                .scrollIndicators(.hidden)
                }
                .task {
                    await centre(proxy, on: celebration?.level ?? progress.currentLevel)
                    await playPassAnimation(proxy)
                }
                .overlay(alignment: .top) {
                    if let zone = zoneBanner {
                        zoneUnlockedBanner(zone)
                            .padding(.top, 16)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    Button {
                        Haptics.ui()
                        withAnimation(.easeInOut(duration: 0.4)) {
                            proxy.scrollTo(MapSpot(level: progress.currentLevel), anchor: .center)
                        }
                    } label: {
                        Image(systemName: "scope")
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(game.text)
                            .frame(width: 48, height: 44)
                    }
                    .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 14, depth: 4))
                    .padding(16)
                    .accessibilityLabel("Go to current level")
                }
                .overlay(alignment: .bottomLeading) {
                    // Hearts only matter from Zone 2, so new players don't see them yet.
                    if progress.isZoneOpen(2) {
                        HeartsBadge()
                            .padding(16)
                    }
                }
            }
        }
        .overlay {
            if let level = selected {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .onTapGesture { closeCard() }
                    LevelCard(level: LevelMap.level(level), progress: progress, onStart: {
                        Haptics.ui()
                        selected = nil
                        onPlay(level)
                    }, onClose: closeCard)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .overlay {
            if let title = earnedTitle {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    titleCard(title)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                .transition(.opacity)
            }
        }
    }

    private func closeCard() {
        withAnimation(.easeOut(duration: 0.2)) { selected = nil }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.ui()
                onBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(game.text)
                    .frame(width: 44, height: 40)
            }
            .buttonStyle(GameKeyStyle(fill: game.key, edge: game.keyEdge, radius: 12, depth: 4))
            .accessibilityLabel("Back")

            Spacer(minLength: 0)

            VStack(spacing: 2) {
                Text("Map")
                    .font(.gameDisplay(20))
                    .textCase(.uppercase)
                    .foregroundStyle(game.text)
                Text("\(progress.levelsPassed) / \(LevelMap.levelCount) passed")
                    .font(.gameLabel(12))
                    .monospacedDigit()
                    .foregroundStyle(game.softText)
            }

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.system(size: 14, weight: .heavy))
                Text("\(progress.totalStars) / \(LevelMap.maxStars)")
                    .font(.gameLabel(14))
                    .monospacedDigit()
            }
            .foregroundStyle(game.gold)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background { Capsule().fill(game.key) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(progress.totalStars) of \(LevelMap.maxStars) stars")
        }
    }

    private func zoneUnlockedBanner(_ zone: MapZone) -> some View {
        VStack(spacing: 4) {
            Text("Zone \(zone.number) unlocked!")
                .font(.gameDisplay(18))
                .textCase(.uppercase)
                .foregroundStyle(game.onAccent)
            Text(zone.name)
                .font(.gameLabel(14))
                .foregroundStyle(game.onAccent.opacity(0.8))
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .background { Capsule().fill(game.accent) }
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
    }

    /// The tick and stars land on the passed level, the ball hops to the next one, and a
    /// boss ahead shakes. About two seconds; nothing plays without a pass.
    /// Puts a level in the middle of the screen. Repeated while the screen settles: the map
    /// opens during the result screen's fade, when its first layout isn't final yet.
    private func centre(_ proxy: ScrollViewProxy, on level: Int) async {
        for delay in [0, 60, 200] {
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { proxy.scrollTo(MapSpot(level: level), anchor: .center) }
        }
    }

    /// The tick and stars land on the passed level, then the ball travels along the road to
    /// the next one while the map follows it, and its card opens as the ball lands.
    private func playPassAnimation(_ proxy: ScrollViewProxy) async {
        guard let result = celebration, !didAnimate else { return }
        didAnimate = true
        let next = progress.currentLevel
        // The ball only travels on a first pass; a replay leaves it where it is.
        let travels = next == result.level + 1
        let newTitle = Self.titleEarned(by: result, now: progress.title)
        guard !reduceMotion else {
            markerLevel = nil
            revealedStars = nil
            stampScale = 1
            if let newTitle {
                proxy.scrollTo(MapSpot.finale, anchor: .center)
                earnedTitle = newTitle
            } else {
                proxy.scrollTo(MapSpot(level: next), anchor: .center)
                if opensNext { selected = next }
            }
            return
        }
        if !travels { markerLevel = nil }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { stampScale = 1 }
        Haptics.land()
        for star in 1...max(1, result.stars) {
            try? await Task.sleep(for: .milliseconds(240))
            withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) { revealedStars = star }
            Haptics.ring()
        }
        try? await Task.sleep(for: .milliseconds(300))
        revealedStars = nil
        if travels {
            withAnimation(.easeInOut(duration: 0.8)) {
                hop = 1
                proxy.scrollTo(MapSpot(level: next), anchor: .center)
            }
            try? await Task.sleep(for: .milliseconds(820))
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                markerLevel = nil
                hop = 0
            }
            Haptics.land()
            if LevelMap.isBoss(next) {
                withAnimation(.linear(duration: 0.4)) { bossShake += 1 }
            }
        }
        if let zone = result.unlockedZone {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { zoneBanner = LevelMap.zone(zone) }
            Haptics.celebrate()
            try? await Task.sleep(for: .milliseconds(1400))
            withAnimation(.easeOut(duration: 0.3)) { zoneBanner = nil }
        }
        if let newTitle {
            // The road is done: follow it down to the trophy and crown the player.
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeInOut(duration: 1.2)) { proxy.scrollTo(MapSpot.finale, anchor: .center) }
            try? await Task.sleep(for: .milliseconds(1300))
            Haptics.celebrate()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { earnedTitle = newTitle }
            return
        }
        if opensNext {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selected = next }
        }
    }

    /// The title a pass just earned: Champion with the last level's first pass, Legend with
    /// the last missing star.
    static func titleEarned(by result: LevelResult, now title: MapTitle?) -> MapTitle? {
        if title == .legend, result.stars > result.previousStars { return .legend }
        if title != nil, result.firstPass { return .champion }
        return nil
    }

    private func titleCard(_ title: MapTitle) -> some View {
        let gold = Color(red: 1.0, green: 0.8, blue: 0.2)
        return VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [gold.opacity(0.5), .clear], center: .center, startRadius: 8, endRadius: 80))
                    .frame(width: 160, height: 160)
                VStack(spacing: -6) {
                    if title == .legend {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 30, weight: .black))
                            .foregroundStyle(gold)
                    }
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 78, weight: .black))
                        .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.9, blue: 0.45), gold, Color(red: 0.85, green: 0.55, blue: 0.05)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(0.3), radius: 0, y: 3)
                }
            }
            GameTitle(text: title == .legend ? "You are a Legend!" : "You are the Champion!", size: 26, color: game.gold)
                .multilineTextAlignment(.center)
            Text(title == .legend
                 ? "All \(LevelMap.levelCount) levels with all \(LevelMap.maxStars) ★. Nobody plays it better."
                 : "You passed all \(LevelMap.levelCount) levels. Earn all \(LevelMap.maxStars) ★ to become a Legend.")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(game.softText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            MenuButton(title: "Continue", style: .primary) {
                Haptics.ui()
                withAnimation(.easeOut(duration: 0.25)) { earnedTitle = nil }
            }
        }
        .padding(22)
        .frame(maxWidth: 380)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(theme.panelFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(gold, lineWidth: 3)
                }
                .shadow(color: theme.panelShadow, radius: 24, y: 8)
        }
        .padding(.horizontal, 24)
    }
}

/// A scroll target for a level. Its own type, so it can't match the level nodes, whose ids
/// are the bare level numbers and whose frames cover the whole map.
private struct MapSpot: Hashable {
    let level: Int

    /// The trophy at the end of the map.
    static let finale = MapSpot(level: LevelMap.levelCount + 1)
}

// MARK: - Layout

/// Where everything sits on the map, top to bottom.
private enum MapLayout {
    static let rowHeight: CGFloat = 96
    static let zoneHeader: CGFloat = 150
    /// The trophy at the end of the road.
    static let finaleHeight: CGFloat = 420

    /// Top of each zone's band.
    static func zoneTop(_ zone: Int) -> CGFloat {
        var y: CGFloat = 0
        for z in 1..<zone {
            y += zoneHeader + CGFloat(LevelMap.zone(z).levels.count) * rowHeight
        }
        return y
    }

    static func zoneHeight(_ zone: Int) -> CGFloat {
        zoneHeader + CGFloat(LevelMap.zone(zone).levels.count) * rowHeight
    }

    static var totalHeight: CGFloat {
        finaleTop + finaleHeight
    }

    static var finaleTop: CGFloat {
        zoneTop(LevelMap.zones.count + 1)
    }

    /// Where the road runs into the trophy's band.
    static func finalePoint(width: CGFloat) -> CGPoint {
        CGPoint(x: width / 2, y: finaleTop + 40)
    }

    static func point(_ level: Int, width: CGFloat) -> CGPoint {
        let zone = LevelMap.zoneNumber(ofLevel: level)
        let index = level - LevelMap.zone(zone).levels.lowerBound
        let y = zoneTop(zone) + zoneHeader + (CGFloat(index) + 0.5) * rowHeight
        // A gentle zig-zag, wider in the middle of the screen.
        let swing = sin(Double(level) * 1.15) * 0.3
        let x = width * (0.5 + CGFloat(swing))
        return CGPoint(x: x, y: y)
    }

    /// The road between two levels: the curve both the path and the travelling ball follow.
    static func segment(_ level: Int, width: CGFloat) -> (CGPoint, CGPoint, CGPoint, CGPoint) {
        let a = point(level, width: width)
        let b = point(level + 1, width: width)
        let midY = (a.y + b.y) / 2
        return (a, CGPoint(x: a.x, y: midY), CGPoint(x: b.x, y: midY), b)
    }

    /// A point `t` of the way along the road from `level` to the next one.
    static func pointAlong(_ level: Int, t: CGFloat, width: CGFloat) -> CGPoint {
        guard t > 0, level < LevelMap.levelCount else { return point(level, width: width) }
        let (p0, c1, c2, p3) = segment(level, width: width)
        let u = 1 - t
        let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
        return CGPoint(x: a * p0.x + b * c1.x + c * c2.x + d * p3.x,
                       y: a * p0.y + b * c1.y + c * c2.y + d * p3.y)
    }
}

/// Each zone's scene: sky, ground, and the things that live there.
struct ZoneLook {
    let top: Color
    let bottom: Color
    let ground: Color
    let decor: [(symbol: String, color: Color)]
    /// The zone banner's ribbon, when the ground is too pale to carry white text.
    var ribbon: Color? = nil

    static func of(_ zone: Int) -> ZoneLook {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        switch zone {
        case 1: return ZoneLook(top: c(0.45, 0.78, 1.0), bottom: c(0.68, 0.9, 1.0), ground: c(0.42, 0.8, 0.35),
                                decor: [("cloud.fill", .white), ("cloud.fill", .white), ("sun.max.fill", c(1, 0.85, 0.2)), ("bird.fill", c(0.4, 0.58, 0.85))])
        case 2: return ZoneLook(top: c(0.55, 0.62, 0.86), bottom: c(0.72, 0.76, 0.92), ground: c(0.42, 0.45, 0.62),
                                decor: [("mountain.2.fill", c(0.4, 0.43, 0.6)), ("flag.fill", c(1, 0.4, 0.35)), ("cloud.fill", .white)])
        case 3: return ZoneLook(top: c(0.62, 0.88, 1.0), bottom: c(0.86, 0.96, 1.0), ground: c(0.92, 0.97, 1.0),
                                decor: [("snowflake", c(0.3, 0.62, 0.9)), ("mountain.2.fill", c(0.45, 0.64, 0.84)), ("snowflake", c(0.2, 0.5, 0.85))],
                                ribbon: c(0.2, 0.48, 0.8))
        case 4: return ZoneLook(top: c(1.0, 0.72, 0.86), bottom: c(0.82, 0.95, 0.62), ground: c(0.45, 0.78, 0.3),
                                decor: [("camera.macro", c(1, 0.35, 0.6)), ("leaf.fill", c(0.3, 0.7, 0.25)), ("camera.macro", c(1, 0.8, 0.2)), ("ladybug.fill", c(0.9, 0.2, 0.2))])
        case 5: return ZoneLook(top: c(1.0, 0.8, 0.5), bottom: c(1.0, 0.9, 0.68), ground: c(0.92, 0.66, 0.35),
                                decor: [("wind", .white), ("sun.max.fill", c(1, 0.6, 0.15)), ("tornado", c(0.85, 0.6, 0.35))])
        case 6: return ZoneLook(top: c(0.86, 0.68, 0.52), bottom: c(0.94, 0.82, 0.68), ground: c(0.6, 0.42, 0.28),
                                decor: [("building.columns.fill", c(0.6, 0.45, 0.32)), ("mountain.2.fill", c(0.66, 0.48, 0.34)), ("hammer.fill", c(0.5, 0.36, 0.26))])
        case 7: return ZoneLook(top: c(0.62, 0.72, 0.4), bottom: c(0.76, 0.82, 0.52), ground: c(0.42, 0.36, 0.2),
                                decor: [("drop.fill", c(0.45, 0.38, 0.22)), ("tree.fill", c(0.3, 0.48, 0.2)), ("bubbles.and.sparkles.fill", c(0.85, 0.9, 0.6))])
        case 8: return ZoneLook(top: c(0.28, 0.2, 0.52), bottom: c(0.48, 0.34, 0.72), ground: c(0.2, 0.14, 0.38),
                                decor: [("sparkle", c(1, 0.95, 0.6)), ("moon.stars.fill", c(1, 0.9, 0.5)), ("bolt.fill", c(0.75, 0.6, 1))])
        case 10: return ZoneLook(top: c(0.32, 0.08, 0.12), bottom: c(0.6, 0.16, 0.14), ground: c(0.2, 0.05, 0.08),
                                 decor: [("crown.fill", c(1, 0.82, 0.2)), ("flame.fill", c(1, 0.5, 0.15)), ("bolt.fill", c(1, 0.9, 0.4)), ("flame.fill", c(1, 0.35, 0.2))])
        default: return ZoneLook(top: c(0.18, 0.62, 0.72), bottom: c(0.1, 0.42, 0.58), ground: c(0.05, 0.3, 0.45),
                                 decor: [("fish.fill", c(1, 0.65, 0.3)), ("water.waves", c(0.6, 0.9, 1)), ("bubbles.and.sparkles.fill", c(0.75, 0.95, 1)), ("fish.fill", c(1, 0.9, 0.4))])
        }
    }
}

/// Rolling hills along the bottom of a zone.
struct Hills: Shape {
    var bumps: Double
    var phase: Double

    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 0, y: rect.maxY))
            let steps = 48
            for i in 0...steps {
                let t = Double(i) / Double(steps)
                let wave = (sin(t * .pi * bumps + phase) + 1) / 2
                p.addLine(to: CGPoint(x: rect.width * t, y: rect.height * (0.15 + 0.85 * (1 - wave) * 0.7)))
            }
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

// MARK: - Canvas

private struct MapCanvas: View {
    let width: CGFloat
    /// Height of the visible part of the map.
    let viewport: CGFloat
    let progress: MapProgress
    let markerLevel: Int
    let hop: CGFloat
    let celebrating: Int?
    let revealedStars: Int?
    let stampScale: CGFloat
    let bossShake: Int
    let onTap: (Int) -> Void

    var body: some View {
        let markerZone = LevelMap.zoneNumber(ofLevel: markerLevel)
        // Worked out once here, not by every level on the map.
        let current = progress.currentLevel
        ZStack(alignment: .topLeading) {
            // Scroll targets: one row per level, laid out like the path, so scrolling to a
            // level lands on its node. Plain views, so they exist before their zone is drawn.
            VStack(spacing: 0) {
                ForEach(LevelMap.zones) { zone in
                    Color.clear.frame(height: MapLayout.zoneHeader)
                    ForEach(Array(zone.levels), id: \.self) { n in
                        Color.clear.frame(height: MapLayout.rowHeight).id(MapSpot(level: n))
                    }
                }
                Color.clear.frame(height: MapLayout.finaleHeight).id(MapSpot.finale)
            }
            .frame(width: width)
            .allowsHitTesting(false)

            // The map itself, one zone at a time: every zone keeps its full height, so the
            // scroll range is exact, but only the zones near the screen are drawn, so
            // scrolling stays smooth with every level on the road.
            VStack(spacing: 0) {
                ForEach(LevelMap.zones) { zone in
                    ZoneChunk(
                        zone: zone,
                        width: width,
                        progress: progress,
                        currentLevel: current,
                        markerLevel: markerLevel,
                        hop: hop,
                        celebrating: celebrating,
                        revealedStars: revealedStars,
                        stampScale: stampScale,
                        bossShake: bossShake,
                        onTap: onTap
                    )
                    .modifier(DrawWhenNear(height: MapLayout.zoneHeight(zone.number), viewport: viewport))
                    // The ball can hop over the edge into the next zone; keep it on top.
                    .zIndex(zone.number == markerZone ? 1 : 0)
                }
                MapFinale(progress: progress, width: width)
                    .modifier(DrawWhenNear(height: MapLayout.finaleHeight, viewport: viewport))
            }
            .frame(width: width)
        }
        .frame(width: width, height: MapLayout.totalHeight, alignment: .top)
    }
}

/// Holds a part of the map's place at its full height, and draws it only while it is within
/// a screen of the visible part of the map.
private struct DrawWhenNear: ViewModifier {
    let height: CGFloat
    let viewport: CGFloat
    @State private var near = false

    func body(content: Content) -> some View {
        Color.clear
            .frame(height: height)
            .overlay(alignment: .top) {
                if near { content }
            }
            .onGeometryChange(for: Bool.self) { proxy in
                let frame = proxy.frame(in: .scrollView)
                return frame.maxY > -viewport && frame.minY < viewport * 2
            } action: { isNear in
                near = isNear
            }
    }
}

/// One zone of the map: its scene, its stretch of road, its banner, levels and fog, and the
/// player's ball when it is here. Drawn in the zone's own frame, from the zone's top.
private struct ZoneChunk: View {
    let zone: MapZone
    let width: CGFloat
    let progress: MapProgress
    let currentLevel: Int
    let markerLevel: Int
    let hop: CGFloat
    let celebrating: Int?
    let revealedStars: Int?
    let stampScale: CGFloat
    let bossShake: Int
    let onTap: (Int) -> Void

    var body: some View {
        let top = MapLayout.zoneTop(zone.number)
        let height = MapLayout.zoneHeight(zone.number)
        ZStack(alignment: .topLeading) {
            ZoneBand(zone: zone, progress: progress, width: width)
            // The road from the level before this zone to the one after it, cut at the
            // zone's edges, so the zones above and below carry on exactly where it stops.
            MapPath(
                pavedTo: markerLevel,
                hop: hop,
                finished: progress.title != nil,
                width: width,
                levels: max(1, zone.levels.lowerBound - 1)...min(LevelMap.levelCount, zone.levels.upperBound + 1),
                originY: top
            )
            .frame(width: width, height: height)
            .clipped()
            // The banner sits over the road, like a gate.
            ZoneBand(zone: zone, progress: progress, width: width, bannerOnly: true)
            // Whether the zone is open is the same for all its levels: worked out once.
            let open = progress.isZoneOpen(zone.number)
            ForEach(Array(zone.levels), id: \.self) { n in
                let level = LevelMap.level(n)
                let p = MapLayout.point(n, width: width)
                let passed = progress.passed(n)
                let unlocked = open && (n == zone.levels.lowerBound || progress.passed(n - 1))
                LevelNode(
                    level: level,
                    progress: progress,
                    unlocked: unlocked,
                    isCurrent: n == currentLevel && unlocked && !passed,
                    celebrating: celebrating == n,
                    revealedStars: celebrating == n ? revealedStars : nil,
                    stampScale: celebrating == n ? stampScale : 1,
                    bossShake: bossShake,
                    onTap: { onTap(n) }
                )
                .position(x: p.x, y: p.y - top)
            }
            // Clouds over a zone not reached yet.
            if zone.number > 1, !progress.isZoneOpen(zone.number) {
                LockedFog(width: width, height: height - MapLayout.zoneHeader)
                    .offset(y: MapLayout.zoneHeader)
            }
            // The player's ball, bouncing on the current level.
            if LevelMap.zoneNumber(ofLevel: markerLevel) == zone.number {
                PlayerMarker()
                    .modifier(FollowRoad(level: markerLevel, t: hop, width: width, originY: top))
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }
}

/// Places the ball above the road, `t` of the way from a level to the next, with a little
/// jump on the way.
private struct FollowRoad: ViewModifier, Animatable {
    let level: Int
    var t: CGFloat
    let width: CGFloat
    /// The top of the frame the ball is placed in, in map coordinates.
    var originY: CGFloat = 0

    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }

    func body(content: Content) -> some View {
        let p = MapLayout.pointAlong(level, t: t, width: width)
        let liftFrom: CGFloat = LevelMap.isBoss(level) ? 58 : 48
        let liftTo: CGFloat = LevelMap.isBoss(level + 1) ? 58 : 48
        let lift = liftFrom + (liftTo - liftFrom) * t + 26 * sin(t * .pi)
        return content.position(x: p.x, y: p.y - lift - originY)
    }
}

/// The end of the road: a trophy on a podium. Grey until every level is passed, gold for a
/// Champion, and glowing with a crown for a Legend (all three stars everywhere).
private struct MapFinale: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let progress: MapProgress
    let width: CGFloat

    @State private var glow = false

    private var title: MapTitle? { progress.title }

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: title == .legend
                    ? [Color(red: 0.16, green: 0.08, blue: 0.3), Color(red: 0.42, green: 0.2, blue: 0.5)]
                    : [Color(red: 0.12, green: 0.1, blue: 0.24), Color(red: 0.26, green: 0.2, blue: 0.42)],
                startPoint: .top, endPoint: .bottom
            )
            stars
            VStack(spacing: 0) {
                Spacer().frame(height: 18)
                trophy
                Spacer().frame(height: 40)
                plaque
                Spacer(minLength: 0)
            }
        }
        .frame(width: width, height: MapLayout.finaleHeight)
        .clipped()
        .accessibilityElement(children: .combine)
        .onAppear {
            guard title != nil, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private var stars: some View {
        ZStack {
            ForEach(0..<14, id: \.self) { i in
                let seed = Double(i * 53 + 7)
                Image(systemName: i % 3 == 0 ? "sparkle" : "star.fill")
                    .font(.system(size: CGFloat(8 + (i * 5) % 10)))
                    .foregroundStyle(Color(red: 1, green: 0.92, blue: 0.6).opacity(title == nil ? 0.35 : 0.8))
                    .position(x: width * CGFloat((sin(seed) + 1) / 2 * 0.9 + 0.05),
                              y: CGFloat(20 + (i * 97) % 360))
            }
        }
        .frame(width: width, height: MapLayout.finaleHeight)
        .accessibilityHidden(true)
    }

    private var trophy: some View {
        let gold = Color(red: 1.0, green: 0.8, blue: 0.2)
        return ZStack {
            if title != nil {
                Circle()
                    .fill(RadialGradient(colors: [gold.opacity(0.55), .clear], center: .center, startRadius: 10, endRadius: 90))
                    .frame(width: 190, height: 190)
                    .scaleEffect(glow ? 1.12 : 0.92)
            }
            VStack(spacing: -6) {
                if title == .legend {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 34, weight: .black))
                        .foregroundStyle(gold)
                        .shadow(color: .black.opacity(0.3), radius: 0, y: 2)
                }
                Image(systemName: "trophy.fill")
                    .font(.system(size: 92, weight: .black))
                    .foregroundStyle(
                        title == nil
                            ? AnyShapeStyle(Color(white: 0.6))
                            : AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 0.9, blue: 0.45), gold, Color(red: 0.85, green: 0.55, blue: 0.05)], startPoint: .top, endPoint: .bottom))
                    )
                    .shadow(color: .black.opacity(0.35), radius: 0, y: 4)
                    .overlay {
                        if title == nil {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 22, weight: .heavy))
                                .foregroundStyle(.white.opacity(0.9))
                                .offset(y: -12)
                        }
                    }
            }
        }
        .frame(height: 170)
    }

    private var plaque: some View {
        let game = theme.game
        return VStack(spacing: 6) {
            Text(headline)
                .font(.gameDisplay(22))
                .textCase(.uppercase)
                .multilineTextAlignment(.center)
                .foregroundStyle(title == nil ? game.text : game.gold)
            Text(detail)
                .font(.gameLabel(13))
                .multilineTextAlignment(.center)
                .foregroundStyle(game.softText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                Label("\(progress.levelsPassed) / \(LevelMap.levelCount)", systemImage: "flag.checkered")
                Label("\(progress.totalStars) / \(LevelMap.maxStars)", systemImage: "star.fill")
            }
            .font(.gameLabel(13))
            .monospacedDigit()
            .foregroundStyle(game.gold)
            .padding(.top, 2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: 300)
        .background { GameCard(radius: 16) }
    }

    private var headline: String {
        switch title {
        case .legend: return "You are a Legend!"
        case .champion: return "You are the Champion!"
        case nil: return "The Champion's Trophy"
        }
    }

    private var detail: String {
        switch title {
        case .legend: return "Every level, every star. Nobody plays it better."
        case .champion: return "Every level passed. Earn all \(LevelMap.maxStars) ★ to become a Legend."
        case nil: return "Pass all \(LevelMap.levelCount) levels to become the Champion."
        }
    }
}

/// The player's ball over the current level, bouncing with a shadow below.
private struct PlayerMarker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    var body: some View {
        ZStack {
            Ellipse()
                .fill(.black.opacity(0.22))
                .frame(width: up ? 14 : 22, height: 6)
                .offset(y: 18)
            Image(uiImage: BallStyle.image(BallStyle.ownStartColor))
                .resizable()
                .frame(width: 30, height: 30)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 2)
                .offset(y: up ? -10 : 0)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { up = true }
        }
    }
}

/// Clouds hiding a zone that isn't open yet.
private struct LockedFog: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.45)], startPoint: .top, endPoint: .bottom)
            ForEach(0..<Int(height / 90), id: \.self) { i in
                let x = width * CGFloat((i * 37 % 10)) / 10
                Image(systemName: "cloud.fill")
                    .font(.system(size: CGFloat(60 + (i * 23 % 50))))
                    .foregroundStyle(.white.opacity(0.85))
                    .position(x: x, y: CGFloat(i) * 90 + 40)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Behind the play screen: a steel room, or in a map level a soft version of its zone's
/// scene, so the level feels like the place on the map. Kept faint, and a zone's scenery
/// stays along the edges, so bars, rings and pickups read the same as anywhere else.
struct PlayBackdrop: View {
    /// The map zone being played; nil in Arcade, Practice and battles.
    let zone: Int?
    /// The room without a zone; nil while no run is on.
    let room: ArcadeRoom?
    let isLight: Bool

    var body: some View {
        let base = Color(PlayfieldTheme.resolve(isLight: isLight).background)
        GeometryReader { geo in
            ZStack {
                base
                if let zone {
                    zoneScene(zone, size: geo.size)
                        .transition(.opacity)
                } else if let room {
                    Image(room.image(for: geo.size))
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .id(room)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: zone)
            .animation(.easeInOut(duration: 0.35), value: room)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func zoneScene(_ zone: Int, size: CGSize) -> some View {
        let look = ZoneLook.of(zone)
        // Light theme: the scene over the cream playfield. Dark: a tint over black, so white bars still stand out.
        let sky = isLight ? 0.5 : 0.34
        let decor = isLight ? 0.3 : 0.22
        return ZStack {
            LinearGradient(colors: [look.top, look.bottom], startPoint: .top, endPoint: .bottom)
                .opacity(sky)
            // Scenery down both edges, away from the middle where most of the play is.
            let count = 8
            ForEach(0..<count, id: \.self) { i in
                let item = look.decor[(i + zone) % look.decor.count]
                let seed = Double(i * 97 + zone * 31)
                let left = i % 2 == 0
                let jitter = CGFloat((sin(seed) + 1) / 2)
                let x = size.width * (left ? 0.05 + 0.06 * jitter : 0.89 + 0.06 * jitter)
                let y = size.height * (0.16 + 0.66 * (CGFloat(i) + 0.5) / CGFloat(count))
                let side = 22 + 14 * CGFloat((cos(seed * 1.7) + 1) / 2)
                Image(systemName: item.symbol)
                    .font(.system(size: side, weight: .bold))
                    .foregroundStyle(item.color)
                    .opacity(decor)
                    .position(x: x, y: y)
            }
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ZStack(alignment: .bottom) {
                    Hills(bumps: 3, phase: Double(zone))
                        .fill(look.ground.opacity(isLight ? 0.28 : 0.22))
                        .frame(height: 90)
                    Hills(bumps: 2, phase: Double(zone) * 2.1)
                        .fill(look.ground.opacity(isLight ? 0.4 : 0.3))
                        .frame(height: 62)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

/// A zone's scene: its sky, scenery on both sides of the path, hills, and the banner where the path enters it.
private struct ZoneBand: View {
    @Environment(\.appTheme) private var theme

    let zone: MapZone
    let progress: MapProgress
    let width: CGFloat
    /// Just the banner, drawn above the road; otherwise just the scene.
    var bannerOnly = false

    var body: some View {
        if bannerOnly {
            banner
                .padding(.top, 26)
                .padding(.horizontal, 20)
                .frame(width: width)
        } else {
            scene
        }
    }

    private var scene: some View {
        let height = MapLayout.zoneHeight(zone.number)
        let look = ZoneLook.of(zone.number)
        return ZStack(alignment: .top) {
            LinearGradient(colors: [look.top, look.bottom], startPoint: .top, endPoint: .bottom)
            scenery(height: height, look: look)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ZStack(alignment: .bottom) {
                    Hills(bumps: 3, phase: Double(zone.number))
                        .fill(look.ground.opacity(0.55))
                        .frame(height: 70)
                    Hills(bumps: 2, phase: Double(zone.number) * 2.1)
                        .fill(look.ground)
                        .frame(height: 50)
                }
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .allowsHitTesting(false)
    }

    /// Scenery along both edges, away from the path in the middle.
    private func scenery(height: CGFloat, look: ZoneLook) -> some View {
        let count = zone.levels.count + 2
        return ZStack {
            ForEach(0..<count, id: \.self) { i in
                let item = look.decor[(i + zone.number) % look.decor.count]
                let seed = Double(i * 97 + zone.number * 31)
                let left = i % 2 == 0
                let jitter = CGFloat((sin(seed) + 1) / 2)
                let x = width * (left ? 0.04 + 0.1 * jitter : 0.86 + 0.1 * jitter)
                let y = MapLayout.zoneHeader + (height - MapLayout.zoneHeader - 50) * (CGFloat(i) + 0.5) / CGFloat(count)
                let size = 22 + 20 * CGFloat((cos(seed * 1.7) + 1) / 2)
                Image(systemName: item.symbol)
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(item.color.opacity(0.85))
                    .shadow(color: .black.opacity(0.08), radius: 1, y: 2)
                    .position(x: x, y: y)
            }
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A ribbon with the zone's name, its stars, and what it needs or brings.
    private var banner: some View {
        let open = progress.isZoneOpen(zone.number)
        let look = ZoneLook.of(zone.number)
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: open ? "flag.fill" : "lock.fill")
                    .font(.system(size: 14, weight: .heavy))
                Text("Zone \(zone.number) · \(zone.name)")
                    .font(.gameDisplay(17))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.3), radius: 0, y: 1.5)
            .padding(.horizontal, 22)
            .padding(.vertical, 9)
            .background {
                Ribbon()
                    .fill(open ? (look.ribbon ?? look.ground) : Color(white: 0.45))
                    .shadow(color: .black.opacity(0.25), radius: 0, y: 4)
            }
            .zIndex(1)

            VStack(spacing: 4) {
                Text(subtitle(open: open))
                    .font(.gameLabel(12))
                    .foregroundStyle(theme.game.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Image(systemName: "star.fill")
                    Text("\(progress.zoneStars(zone)) / \(zone.maxStars)")
                        .monospacedDigit()
                }
                .font(.gameLabel(13))
                .foregroundStyle(theme.game.gold)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: 280)
            .background { GameCard(radius: 14) }
            .padding(.top, -4)
        }
        .accessibilityElement(children: .combine)
    }

    private func subtitle(open: Bool) -> String {
        if !open, zone.number > 1 {
            let previous = LevelMap.zone(zone.number - 1)
            let have = progress.zoneStars(previous)
            if !progress.zoneFullyPassed(previous) {
                return "Pass every level of Zone \(previous.number), and earn ★ \(zone.starsToEnter) there (\(have) so far)"
            }
            return "Needs ★ \(zone.starsToEnter) from Zone \(previous.number): \(max(0, zone.starsToEnter - have)) more to go"
        }
        if let hurdle = zone.hurdle {
            return "New at level \(zone.levels.lowerBound + 4): \(hurdle.title)"
        }
        if zone.number == 10 {
            return "Every boss again: faster, with more bars"
        }
        return "Learn the ropes. No bosses here."
    }
}

/// A banner with notched ends.
private struct Ribbon: Shape {
    func path(in rect: CGRect) -> Path {
        let notch: CGFloat = 10
        return Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - notch, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX + notch, y: rect.midY))
            p.closeSubpath()
        }
    }
}

/// The road through every level: paved gold up to the ball, a dashed trail after. While the
/// ball travels, the gold follows it onto the next stretch.
private struct MapPath: View {
    let pavedTo: Int
    let hop: CGFloat
    /// Every level passed: the last stretch to the trophy is paved too.
    let finished: Bool
    let width: CGFloat
    /// The levels whose road this draws.
    var levels: ClosedRange<Int> = 1...LevelMap.levelCount
    /// Map y drawn at the top of this view.
    var originY: CGFloat = 0

    var body: some View {
        let all = wholeRoad
        let paved = min(pavedTo, levels.upperBound)
        let done = finished ? all : (paved > levels.lowerBound ? curve(levels.lowerBound...paved) : Path())
        let stretch = pavedTo < LevelMap.levelCount && levels.contains(pavedTo) && levels.contains(pavedTo + 1)
            ? curve(pavedTo...(pavedTo + 1)) : Path()
        ZStack {
            // Road edge and surface.
            all.stroke(Color.black.opacity(0.16), style: StrokeStyle(lineWidth: 30, lineCap: .round, lineJoin: .round))
            all.stroke(Color(red: 1.0, green: 0.96, blue: 0.86), style: StrokeStyle(lineWidth: 22, lineCap: .round, lineJoin: .round))
            // The trail ahead.
            all.stroke(Color(red: 0.8, green: 0.72, blue: 0.56), style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [3, 12]))
            // The way already walked.
            done.stroke(Color(red: 1.0, green: 0.78, blue: 0.2), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
            done.stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [10, 14]))
            stretch.trim(from: 0, to: hop)
                .stroke(Color(red: 1.0, green: 0.78, blue: 0.2), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// This stretch of levels, then on to the trophy when it reaches the last level.
    private var wholeRoad: Path {
        var path = curve(levels)
        if levels.upperBound == LevelMap.levelCount {
            path.addPath(lastStretch)
        }
        return path
    }

    /// From the last level to the trophy.
    private var lastStretch: Path {
        Path { path in
            let a = local(MapLayout.point(LevelMap.levelCount, width: width))
            let b = local(MapLayout.finalePoint(width: width))
            let midY = (a.y + b.y) / 2
            path.move(to: a)
            path.addCurve(to: b, control1: CGPoint(x: a.x, y: midY), control2: CGPoint(x: b.x, y: midY))
        }
    }

    /// A map point in this view's frame.
    private func local(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x, y: p.y - originY)
    }

    private func curve(_ levels: ClosedRange<Int>) -> Path {
        Path { path in
            var previous = local(MapLayout.point(levels.lowerBound, width: width))
            path.move(to: previous)
            guard levels.count > 1 else { return }
            for n in (levels.lowerBound + 1)...levels.upperBound {
                let p = local(MapLayout.point(n, width: width))
                let midY = (previous.y + p.y) / 2
                path.addCurve(to: p, control1: CGPoint(x: previous.x, y: midY), control2: CGPoint(x: p.x, y: midY))
                previous = p
            }
        }
    }
}

/// One level on the road: a raised round button, or a castle-like gate for a boss.
private struct LevelNode: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let level: MapLevel
    let progress: MapProgress
    /// Open to play. Passed in, so each level doesn't work it out from the whole map.
    let unlocked: Bool
    /// The next level to play.
    let isCurrent: Bool
    let celebrating: Bool
    let revealedStars: Int?
    let stampScale: CGFloat
    let bossShake: Int
    let onTap: () -> Void

    @State private var pulse = false

    private var game: GamePalette { theme.game }
    private var stars: Int { revealedStars ?? progress.stars(level.number) }
    private var passed: Bool { progress.passed(level.number) }

    var body: some View {
        Button(action: onTap) {
            face
                .overlay(alignment: .top) {
                    starArc
                        .offset(y: level.isBoss ? -22 : -18)
                }
                .modifier(Shake(amount: isCurrent && level.isBoss ? CGFloat(bossShake) : 0))
        }
        .buttonStyle(NodePress())
        .accessibilityLabel(accessibilityText)
        .onAppear {
            guard isCurrent, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    /// Top face and the darker side below it.
    private var colors: (face: Color, side: Color) {
        if level.isBoss {
            if passed { return (Color(red: 0.95, green: 0.35, blue: 0.3), Color(red: 0.62, green: 0.16, blue: 0.14)) }
            if unlocked { return (Color(red: 0.98, green: 0.3, blue: 0.25), Color(red: 0.6, green: 0.12, blue: 0.1)) }
            return (Color(red: 0.62, green: 0.52, blue: 0.56), Color(red: 0.4, green: 0.32, blue: 0.36))
        }
        if passed { return (Color(red: 0.32, green: 0.8, blue: 0.32), Color(red: 0.16, green: 0.5, blue: 0.16)) }
        if isCurrent { return (Color(red: 1.0, green: 0.78, blue: 0.16), Color(red: 0.78, green: 0.5, blue: 0.0)) }
        return (Color(red: 0.86, green: 0.86, blue: 0.9), Color(red: 0.6, green: 0.6, blue: 0.68))
    }

    private var size: CGFloat { level.isBoss ? 70 : 52 }

    @ViewBuilder
    private var face: some View {
        let c = colors
        ZStack {
            if isCurrent {
                Circle()
                    .stroke(Color.white.opacity(0.9), lineWidth: 4)
                    .frame(width: size + 18, height: size + 18)
                    .scaleEffect(pulse ? 1.15 : 0.95)
                    .opacity(pulse ? 0.1 : 0.9)
            }
            // Side.
            nodeShape
                .fill(c.side)
                .frame(width: size, height: level.isBoss ? size * 0.9 : size)
                .offset(y: 6)
            // Face.
            nodeShape
                .fill(LinearGradient(colors: [c.face.opacity(0.85), c.face], startPoint: .top, endPoint: .bottom))
                .frame(width: size, height: level.isBoss ? size * 0.9 : size)
                .overlay {
                    nodeShape.stroke(Color.white.opacity(0.7), lineWidth: 3)
                }
                .overlay(alignment: .top) {
                    // Shine.
                    Ellipse()
                        .fill(Color.white.opacity(0.35))
                        .frame(width: size * 0.55, height: size * 0.18)
                        .padding(.top, size * 0.1)
                }
            label
        }
        .shadow(color: .black.opacity(0.2), radius: 3, y: 6)
        .overlay(alignment: .top) {
            if level.isBoss {
                Image(systemName: "crown.fill")
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.2))
                    .shadow(color: .black.opacity(0.3), radius: 0, y: 2)
                    .offset(y: -16)
                    .opacity(passed ? 0 : 1)
            }
        }
    }

    private var nodeShape: AnyShape {
        level.isBoss
            ? AnyShape(UnevenRoundedRectangle(topLeadingRadius: 35, bottomLeadingRadius: 12, bottomTrailingRadius: 12, topTrailingRadius: 35, style: .continuous))
            : AnyShape(Circle())
    }

    @ViewBuilder
    private var label: some View {
        if passed && !(celebrating && revealedStars == nil && stampScale < 1) {
            Image(systemName: "checkmark")
                .font(.system(size: level.isBoss ? 28 : 22, weight: .black))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 0, y: 2)
                .scaleEffect(celebrating ? stampScale : 1)
        } else if !unlocked {
            VStack(spacing: 0) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .heavy))
                Text("\(level.number)")
                    .font(.gameDisplay(level.isBoss ? 16 : 14))
                    .monospacedDigit()
            }
            .foregroundStyle(Color.white.opacity(0.9))
        } else {
            VStack(spacing: 0) {
                Text("\(level.number)")
                    .font(.gameDisplay(level.isBoss ? 22 : 20))
                    .monospacedDigit()
                if level.isBoss {
                    Text("BOSS")
                        .font(.gameLabel(10))
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.3), radius: 0, y: 2)
        }
    }

    /// Three stars in an arc above a passed level.
    private var starArc: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: "star.fill")
                    .font(.system(size: i == 1 ? 19 : 15, weight: .black))
                    .foregroundStyle(i < stars ? Color(red: 1.0, green: 0.82, blue: 0.15) : Color.black.opacity(0.25))
                    .overlay {
                        Image(systemName: "star")
                            .font(.system(size: i == 1 ? 19 : 15, weight: .black))
                            .foregroundStyle(i < stars ? Color(red: 0.75, green: 0.45, blue: 0.0) : .clear)
                    }
                    .rotationEffect(.degrees(Double(i - 1) * 18))
                    .offset(y: i == 1 ? -5 : 0)
                    .scaleEffect(celebrating && revealedStars == i + 1 ? 1.6 : 1)
            }
        }
        .opacity(passed || celebrating ? 1 : 0)
        .accessibilityHidden(true)
    }

    private var accessibilityText: String {
        var text = level.isBoss ? "Boss, level \(level.number)" : "Level \(level.number)"
        if passed {
            text += ", passed, \(stars) of 3 stars"
        } else if isCurrent {
            text += ", next to play"
        } else if !unlocked {
            text += ", locked"
        }
        return text
    }
}

/// A node sinks a little when pressed.
private struct NodePress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .offset(y: configuration.isPressed ? 3 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

private struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(amount * .pi * 6), y: 0))
    }
}

// MARK: - Level card

/// A level's goal, stars and what it brings, with Start.
struct LevelCard: View {
    @Environment(\.appTheme) private var theme

    let level: MapLevel
    let progress: MapProgress
    let onStart: () -> Void
    let onClose: () -> Void

    private var game: GamePalette { theme.game }

    var body: some View {
        let stars = progress.stars(level.number)
        let unlocked = progress.isUnlocked(level.number)
        VStack(spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(level.isBoss ? "Boss · Level \(level.number)" : "Level \(level.number)")
                        .font(.gameDisplay(22))
                        .textCase(.uppercase)
                        .foregroundStyle(level.isBoss ? game.flame : game.text)
                    Text("Zone \(level.zone) · \(LevelMap.zone(level.zone).name)")
                        .font(.gameLabel(13))
                        .foregroundStyle(game.softText)
                }
                Spacer(minLength: 8)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(game.softText)
                        .frame(width: 36, height: 36)
                        .background { Circle().fill(game.key) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: i < stars ? "star.fill" : "star")
                        .font(.system(size: 24, weight: .heavy))
                        .foregroundStyle(i < stars ? game.gold : game.softText.opacity(0.4))
                }
                Spacer()
                Label("\(level.goalBars) bars", systemImage: "flag.checkered")
                    .font(.gameLabel(15))
                    .foregroundStyle(game.text)
            }
            .accessibilityElement(children: .combine)

            if let original = level.rematchOf {
                rematchBox(original)
            } else if let hurdle = level.newHurdle {
                hurdleBox(hurdle, isNew: true)
            } else if !level.hurdles.isEmpty {
                HStack(spacing: 8) {
                    Text("Bars")
                        .font(.gameLabel(12))
                        .textCase(.uppercase)
                        .foregroundStyle(game.softText)
                    ForEach(LevelMap.hurdleOrder.filter { level.hurdles[$0] != nil }) { hurdle in
                        Image(systemName: hurdle.symbol)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(game.sky)
                            .accessibilityLabel(hurdle.title)
                    }
                    Spacer()
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                ruleRow("★", "Pass the level")
                ruleRow("★★", "Collect 50% of the rings")
                ruleRow("★★★", level.starGoal.map {
                    "\(StarRating.threeStarPercent(level: level.number))% of the rings, no resume, \($0.text)"
                } ?? "\(StarRating.threeStarPercent(level: level.number))% of the rings, no resume")
                if let boss = level.boss {
                    Divider().padding(.vertical, 2)
                    ruleRow("Boss", "★★ or more doubles the rings and gems you collect")
                    if !progress.passed(level.number), !progress.bonusPaid.contains(level.number) {
                        ruleRow("Bonus", "★★★ first try: +\(LevelMap.bonusGems(boss: boss)) gems")
                    }
                    ruleRow("Saw", "The saw rises in waves")
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GameCard(radius: 14) }

            if unlocked {
                MenuButton(title: progress.passed(level.number) ? "Play Again" : "Start", style: .primary, action: onStart)
                if Hearts.costs(level: level.number, progress: progress) {
                    Label("Costs 1 heart · back when you pass", systemImage: "heart.fill")
                        .font(.gameLabel(12))
                        .foregroundStyle(game.softText)
                        .accessibilityLabel("Costs 1 heart, given back when you pass")
                }
            } else {
                Text(lockedReason)
                    .font(.gameLabel(14))
                    .foregroundStyle(game.softText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
        }
        .padding(18)
        .frame(maxWidth: 420)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.panelFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(level.isBoss ? game.flame.opacity(0.7) : theme.panelStroke, lineWidth: 2)
                }
                .shadow(color: theme.panelShadow, radius: 20, y: 8)
        }
    }

    private var lockedReason: String {
        let zone = LevelMap.zone(level.zone)
        if level.number == zone.levels.lowerBound, level.zone > 1 {
            let previous = LevelMap.zone(level.zone - 1)
            if !progress.zoneFullyPassed(previous) {
                return "Pass every level of Zone \(previous.number) to open this zone"
            }
            let missing = zone.starsToEnter - progress.zoneStars(previous)
            return "Earn \(missing) more ★ in Zone \(previous.number) to open this zone"
        }
        if level.number > zone.levels.lowerBound, !progress.isZoneOpen(level.zone) {
            return "Open Zone \(level.zone) first"
        }
        return "Pass level \(level.number - 1) first"
    }

    /// Boss Rush: which boss comes back, and how much harder.
    private func rematchBox(_ original: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(game.onAccent)
                .frame(width: 46, height: 46)
                .background { RoundedRectangle(cornerRadius: 12).fill(game.flame) }
            VStack(alignment: .leading, spacing: 3) {
                Text("Boss \(original) again")
                    .font(.gameLabel(15))
                    .foregroundStyle(game.text)
                Text("+\(Int((level.extraSpeed * 100).rounded()))% speed, +\(Int((level.extraBars * 100).rounded()))% bars")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(game.softText)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func hurdleBox(_ hurdle: Hurdle, isNew: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: hurdle.symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(game.onAccent)
                .frame(width: 46, height: 46)
                .background { RoundedRectangle(cornerRadius: 12).fill(game.gold) }
            VStack(alignment: .leading, spacing: 3) {
                Text(isNew ? "New: \(hurdle.title)" : hurdle.title)
                    .font(.gameLabel(15))
                    .foregroundStyle(game.text)
                Text(hurdle.hint)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(game.softText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func ruleRow(_ head: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(head)
                .font(.gameLabel(13))
                .foregroundStyle(game.gold)
                .frame(width: 44, alignment: .leading)
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(game.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
