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
    /// Where the player's ball sits; hops along the path after a pass.
    @State private var markerLevel: Int?
    /// The passed level's stars shown so far during the animation.
    @State private var revealedStars: Int?
    @State private var stampScale: CGFloat = 1
    @State private var bossShake = 0
    @State private var zoneBanner: MapZone?
    @State private var didAnimate = false

    private var game: GamePalette { theme.game }
    private var progress: MapProgress { store.progress }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    MapCanvas(
                        progress: progress,
                        markerLevel: markerLevel ?? progress.currentLevel,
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
                            proxy.scrollTo(progress.currentLevel, anchor: .center)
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
            withTransaction(instant) { proxy.scrollTo(level, anchor: .center) }
        }
    }

    private func playPassAnimation(_ proxy: ScrollViewProxy) async {
        guard let result = celebration, !didAnimate else { return }
        didAnimate = true
        let next = progress.currentLevel
        guard !reduceMotion else {
            markerLevel = next
            proxy.scrollTo(next, anchor: .center)
            if opensNext { selected = next }
            return
        }
        markerLevel = result.level
        revealedStars = 0
        stampScale = 0.2
        try? await Task.sleep(for: .milliseconds(350))
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { stampScale = 1 }
        Haptics.land()
        for star in 1...max(1, result.stars) {
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) { revealedStars = star }
            Haptics.ring()
        }
        try? await Task.sleep(for: .milliseconds(350))
        revealedStars = nil
        if next != result.level {
            withAnimation(.easeInOut(duration: 0.55)) {
                markerLevel = next
                proxy.scrollTo(next, anchor: .center)
            }
            try? await Task.sleep(for: .milliseconds(600))
            Haptics.land()
            if LevelMap.isBoss(next) {
                withAnimation(.linear(duration: 0.4)) { bossShake += 1 }
            }
        }
        if let zone = result.unlockedZone {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { zoneBanner = LevelMap.zone(zone) }
            Haptics.celebrate()
            try? await Task.sleep(for: .milliseconds(1600))
            withAnimation(.easeOut(duration: 0.3)) { zoneBanner = nil }
        }
        if opensNext {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selected = next }
        }
    }
}

// MARK: - Layout

/// Where everything sits on the map, top to bottom.
private enum MapLayout {
    static let rowHeight: CGFloat = 96
    static let zoneHeader: CGFloat = 150
    static let bottomPad: CGFloat = 120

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
        zoneTop(10) + bottomPad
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
}

/// Each zone's scene: sky, ground, and the things that live there.
private struct ZoneLook {
    let top: Color
    let bottom: Color
    let ground: Color
    let decor: [(symbol: String, color: Color)]

    static func of(_ zone: Int) -> ZoneLook {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        switch zone {
        case 1: return ZoneLook(top: c(0.45, 0.78, 1.0), bottom: c(0.68, 0.9, 1.0), ground: c(0.42, 0.8, 0.35),
                                decor: [("cloud.fill", .white), ("cloud.fill", .white), ("sun.max.fill", c(1, 0.85, 0.2)), ("bird.fill", c(0.4, 0.58, 0.85))])
        case 2: return ZoneLook(top: c(0.55, 0.62, 0.86), bottom: c(0.72, 0.76, 0.92), ground: c(0.42, 0.45, 0.62),
                                decor: [("mountain.2.fill", c(0.4, 0.43, 0.6)), ("flag.fill", c(1, 0.4, 0.35)), ("cloud.fill", .white)])
        case 3: return ZoneLook(top: c(0.62, 0.88, 1.0), bottom: c(0.86, 0.96, 1.0), ground: c(0.92, 0.97, 1.0),
                                decor: [("snowflake", .white), ("mountain.2.fill", c(0.7, 0.85, 0.95)), ("snowflake", c(0.5, 0.8, 1))])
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
        default: return ZoneLook(top: c(0.18, 0.62, 0.72), bottom: c(0.1, 0.42, 0.58), ground: c(0.05, 0.3, 0.45),
                                 decor: [("fish.fill", c(1, 0.65, 0.3)), ("water.waves", c(0.6, 0.9, 1)), ("bubbles.and.sparkles.fill", c(0.75, 0.95, 1)), ("fish.fill", c(1, 0.9, 0.4))])
        }
    }
}

/// Rolling hills along the bottom of a zone.
private struct Hills: Shape {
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
    @Environment(\.appTheme) private var theme

    let progress: MapProgress
    let markerLevel: Int
    let celebrating: Int?
    let revealedStars: Int?
    let stampScale: CGFloat
    let bossShake: Int
    let onTap: (Int) -> Void

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                ForEach(LevelMap.zones) { zone in
                    ZoneBand(zone: zone, progress: progress, width: width)
                        .offset(y: MapLayout.zoneTop(zone.number))
                }
                MapPath(progress: progress, width: width)
                // Zone banners sit over the road, like a gate.
                ForEach(LevelMap.zones) { zone in
                    ZoneBand(zone: zone, progress: progress, width: width, bannerOnly: true)
                        .offset(y: MapLayout.zoneTop(zone.number))
                }
                ForEach(LevelMap.levels) { level in
                    LevelNode(
                        level: level,
                        progress: progress,
                        celebrating: celebrating == level.number,
                        revealedStars: celebrating == level.number ? revealedStars : nil,
                        stampScale: celebrating == level.number ? stampScale : 1,
                        bossShake: bossShake,
                        onTap: { onTap(level.number) }
                    )
                    .position(MapLayout.point(level.number, width: width))
                }
                // Scroll targets: one row per level, laid out like the path, so
                // scrolling to a level lands on its node.
                VStack(spacing: 0) {
                    ForEach(LevelMap.zones) { zone in
                        Color.clear.frame(height: MapLayout.zoneHeader)
                        ForEach(Array(zone.levels), id: \.self) { n in
                            Color.clear.frame(height: MapLayout.rowHeight).id(n)
                        }
                    }
                }
                .frame(width: width)
                .allowsHitTesting(false)
                // Clouds over zones not reached yet.
                ForEach(LevelMap.zones.filter { !progress.isZoneOpen($0.number) && $0.number > 1 }) { zone in
                    LockedFog(width: width, height: MapLayout.zoneHeight(zone.number) - MapLayout.zoneHeader)
                        .offset(y: MapLayout.zoneTop(zone.number) + MapLayout.zoneHeader)
                }
                // The player's ball, bouncing on the current level.
                PlayerMarker()
                    .position(markerPoint(width: width))
            }
        }
        .frame(height: MapLayout.totalHeight)
    }

    private func markerPoint(width: CGFloat) -> CGPoint {
        let p = MapLayout.point(markerLevel, width: width)
        let lift: CGFloat = LevelMap.isBoss(markerLevel) ? 58 : 48
        return CGPoint(x: p.x, y: p.y - lift)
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
                    .fill(open ? look.ground : Color(white: 0.45))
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

/// The road through every level: paved gold up to the current level, a dashed trail after.
private struct MapPath: View {
    let progress: MapProgress
    let width: CGFloat

    var body: some View {
        let current = progress.currentLevel
        let all = curve(1...LevelMap.levelCount)
        let done = curve(1...max(1, current))
        ZStack {
            // Road edge and surface.
            all.stroke(Color.black.opacity(0.16), style: StrokeStyle(lineWidth: 30, lineCap: .round, lineJoin: .round))
            all.stroke(Color(red: 1.0, green: 0.96, blue: 0.86), style: StrokeStyle(lineWidth: 22, lineCap: .round, lineJoin: .round))
            // The trail ahead.
            all.stroke(Color(red: 0.8, green: 0.72, blue: 0.56), style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [3, 12]))
            // The way already walked.
            done.stroke(Color(red: 1.0, green: 0.78, blue: 0.2), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
            done.stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [10, 14]))
        }
        .frame(width: width, height: MapLayout.totalHeight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func curve(_ levels: ClosedRange<Int>) -> Path {
        Path { path in
            var previous = MapLayout.point(levels.lowerBound, width: width)
            path.move(to: previous)
            guard levels.count > 1 else { return }
            for n in (levels.lowerBound + 1)...levels.upperBound {
                let p = MapLayout.point(n, width: width)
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
    let celebrating: Bool
    let revealedStars: Int?
    let stampScale: CGFloat
    let bossShake: Int
    let onTap: () -> Void

    @State private var pulse = false

    private var game: GamePalette { theme.game }
    private var stars: Int { revealedStars ?? progress.stars(level.number) }
    private var passed: Bool { progress.passed(level.number) }
    private var unlocked: Bool { progress.isUnlocked(level.number) }
    private var isCurrent: Bool { progress.currentLevel == level.number && unlocked && !passed }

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

            if let hurdle = level.newHurdle {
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
                ruleRow("★★★", "60% of the rings, no resume")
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
