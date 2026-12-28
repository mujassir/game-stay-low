import SwiftUI

/// In a map level: one bar to the finish with the count inside, and the stars a pass would earn now.
struct LevelHUD: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let level: Int
    let passed: Int
    let goal: Int
    let ringShare: Double
    let usedResume: Bool
    let usedBurst: Bool
    let feats: LevelFeats

    /// The most stars reached this run: a star only flashes the first time.
    @State private var best = 1
    @State private var flash = 0

    private var game: GamePalette { theme.game }
    private var starGoal: StarGoal? { LevelMap.level(level).starGoal }
    private var goalMet: Bool { starGoal?.isMet(feats) ?? true }
    private var isBoss: Bool { LevelMap.isBoss(level) }
    private var thirdLost: Bool { usedResume || usedBurst || (starGoal?.isLost(feats) ?? false) }

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 9) {
                bar
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { i in
                        MenuIcon(i < starsReached ? "star" : i == 2 && thirdLost ? "star-lost" : "star-off", size: 27)
                            .keyframeAnimator(initialValue: CGFloat(1), trigger: i == starsReached - 1 && !reduceMotion ? flash : 0) { view, scale in
                                view.scaleEffect(scale)
                            } keyframes: { _ in
                                CubicKeyframe(1.55, duration: 0.12)
                                SpringKeyframe(1, duration: 0.35, spring: .bouncy)
                            }
                    }
                }
            }
            if let starGoal {
                goalChip(starGoal)
            }
        }
        .padding(.top, 8)
        .onChange(of: starsReached) { _, stars in
            // The share swings while only a few rings have gone by.
            guard stars > best, passed >= 5 else { return }
            best = stars
            flash += 1
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var bar: some View {
        let share = goal > 0 ? min(1, CGFloat(passed) / CGFloat(goal)) : 0
        let colors: [Color] = isBoss ? [Color(hex: 0xFF9C96), Color(hex: 0xF4656A)] : [Color(hex: 0xFFE06A), Color(hex: 0xFFC51D)]
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white)
                    .shadow(color: MenuInk.shadow, radius: 2, y: 2)
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                    .frame(width: max(24, (geo.size.width - 6) * share))
                    .padding(3)
                    .opacity(share > 0 ? 1 : 0)
                Text("\(passed) / \(goal)")
                    .font(.gameDisplay(16))
                    .monospacedDigit()
                    .foregroundStyle(MenuInk.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 32)
    }

    private var starsReached: Int {
        StarRating.stars(level: level, ringShare: ringShare, usedResume: usedResume, usedBurst: usedBurst, goalMet: goalMet)
    }

    /// The extra ★★★ goal: its progress, ticked when met, struck through when lost.
    private func goalChip(_ goal: StarGoal) -> some View {
        let lost = goal.isLost(feats)
        let met = goal.isMet(feats) && !lost
        return HStack(spacing: 5) {
            MenuIcon(met ? "check" : goal.icon, size: 18)
            Text(goal.chip(feats))
                .font(.gameLabel(15))
                .monospacedDigit()
                .strikethrough(lost)
        }
        .foregroundStyle(MenuInk.text)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background { Capsule().fill(met ? Color(hex: 0xDDF5D8) : .white.opacity(0.9)) }
    }

    private var accessibilityText: String {
        var text = "Level \(level), \(passed) of \(goal) bars, \(Int(ringShare * 100)) percent of rings, \(starsReached) of 3 stars"
        if let starGoal {
            text += starGoal.isLost(feats) ? ", three star goal missed"
                : goalMet ? ", three star goal done" : ", three stars need \(starGoal.text)"
        }
        if usedResume || usedBurst { text += ", three stars no longer possible" }
        return text
    }
}

/// After the finish bar: the stars land one by one, each harder, then what the pass paid flies to
/// the bank. A tap shows the end at once.
struct LevelCompletePanel: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var leaderboard: LocalLeaderboard

    let result: LevelResult
    let onNext: () -> Void
    let onReplay: () -> Void
    let onMap: () -> Void

    @State private var shownStars = 0
    @State private var bossDown = false
    @State private var bossRattles: CGFloat = 0
    @State private var meter: CGFloat = 0
    @State private var showsRewards = false
    @State private var showsButtons = false
    /// All three stars, or a boss.
    @State private var isGreat = false
    @State private var confetti = false
    @State private var skipped = false

    @State private var flights: [RewardFlight] = []
    /// Paid already, but still on its way to the bank pills.
    @State private var ringsComing: Int
    @State private var gemsComing: Int
    @State private var ringsBump = 0
    @State private var gemsBump = 0
    @State private var gainCenter: CGPoint = .zero
    @State private var bank: (rings: CGPoint, gems: CGPoint) = (.zero, .zero)

    private static let space = "levelComplete"

    init(result: LevelResult, onNext: @escaping () -> Void, onReplay: @escaping () -> Void, onMap: @escaping () -> Void) {
        self.result = result
        self.onNext = onNext
        self.onReplay = onReplay
        self.onMap = onMap
        _ringsComing = State(initialValue: result.reward.extraRings + result.reward.newStarRings)
        _gemsComing = State(initialValue: result.reward.extraGems + result.reward.bonusGems)
    }

    private var game: GamePalette { theme.game }
    private var level: MapLevel { LevelMap.level(result.level) }
    private var rings: Int { result.reward.extraRings + result.reward.newStarRings }
    private var gems: Int { result.reward.extraGems + result.reward.bonusGems }

    var body: some View {
        VStack(spacing: 14) {
            if level.isBoss { bossMark }

            GameTitle(text: level.isBoss ? "Boss beaten!" : "Level \(result.level) passed", size: 27, tint: level.isBoss ? .fire : .green)

            stars

            RingMeter(level: result.level, share: result.ringShare, filled: meter)

            if let missing = StarRating.missing(
                level: result.level, ringShare: result.ringShare, usedResume: result.usedResume, usedBurst: result.usedBurst,
                goal: result.starGoal, feats: result.feats
            ) {
                nextTime(missing)
                    .opacity(showsRewards ? 1 : 0)
            }

            if rings > 0 || gems > 0 { gains }

            BankPills(
                rings: max(0, leaderboard.totalRings - ringsComing), gems: max(0, leaderboard.totalGems - gemsComing),
                ringsBump: ringsBump, gemsBump: gemsBump, space: Self.space
            ) { rings, gems in
                bank = (rings, gems)
            }

            buttons
        }
        .contentShape(Rectangle())
        .onTapGesture { skipped = true }
        .coordinateSpace(name: Self.space)
        .overlay {
            ForEach(flights) { flight in
                RewardFlightView(flight: flight, to: flight.kind == .rings ? bank.rings : bank.gems) { land(flight) }
            }
            .allowsHitTesting(false)
        }
        .overlay {
            if confetti {
                ConfettiBurst(colors: [Color(hex: 0xFFD21F), Color(hex: 0xEE4B52), Color(hex: 0x4CC35A), Color(hex: 0x8A45F0), Color(hex: 0x3EA8EA)])
                    // Past the panel, over the whole screen.
                    .padding(.horizontal, -50)
                    .padding(.vertical, -140)
            }
        }
        .task(id: skipped) { await reveal() }
    }

    // MARK: Parts

    /// The boss's badge breaks, and a crown drops in its place.
    private var bossMark: some View {
        ZStack {
            if bossDown {
                if !reduceMotion { SparkBurst(count: 22, reach: 130, colors: [Color(hex: 0xEE4B52), Color(hex: 0xFF9C96), .white]) }
                MenuIcon("crown", size: 78)
                    .transition(.asymmetric(insertion: .offset(y: -160).combined(with: .opacity), removal: .opacity))
            } else {
                MenuBox(fill: Color(hex: 0xEE4B52), edge: Color(hex: 0xB3262F), radius: 26, depth: 6)
                    .overlay {
                        Text("\(result.level)")
                            .font(.gameDisplay(26))
                            .foregroundStyle(.white)
                            .padding(.bottom, 6)
                    }
                    .frame(width: 84, height: 72)
                    .modifier(Rattle(count: bossRattles))
                    .transition(.scale(scale: 1.5).combined(with: .opacity))
            }
        }
        .frame(height: 78)
        .accessibilityHidden(true)
    }

    private var stars: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                let size: CGFloat = i == 1 ? 98 : 80
                ZStack {
                    MenuIcon("star-off", size: size)
                    if i < shownStars {
                        MenuIcon("star", size: size)
                            .transition(reduceMotion || skipped ? .opacity : .scale(scale: 2.1).combined(with: .opacity))
                        if !reduceMotion, !skipped {
                            SparkBurst(count: 10 + 7 * i, reach: 74 + 26 * CGFloat(i))
                        }
                    }
                }
                .padding(.bottom, i == 1 ? 10 : 0)
                .zIndex(i < shownStars ? Double(i) : 0)
            }
        }
        .background {
            if isGreat, !reduceMotion { LightRays() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(result.stars) of 3 stars")
    }

    /// The missing star as something to try.
    private func nextTime(_ missing: StarRating.Missing) -> some View {
        HStack(spacing: 8) {
            MenuIcon(missing.icon, size: 26)
            Text("Next time: \(missing.text)")
                .gameWords(16)
                .foregroundStyle(game.text)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 8)
        .background { Capsule().fill(theme.secondaryStrongFill) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((StarRating.missedReason(
            level: result.level, ringShare: result.ringShare, usedResume: result.usedResume, usedBurst: result.usedBurst,
            goal: result.starGoal, feats: result.feats
        ) ?? "").replacingOccurrences(of: "★★★", with: "3 stars").replacingOccurrences(of: "★★", with: "2 stars"))
    }

    private var gains: some View {
        HStack(spacing: 18) {
            if rings > 0 { gain("home-ring", rings, game.gold) }
            if gems > 0 { gain("home-gem", gems, game.gem) }
            if result.reward.doubled {
                Text("×2")
                    .font(.gameDisplay(18))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(Color(hex: 0xD93A42)) }
            }
        }
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .named(Self.space))
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { gainCenter = $0 }
        .scaleEffect(showsRewards ? 1 : 0.6)
        .opacity(showsRewards ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(gainText)
    }

    private func gain(_ icon: String, _ amount: Int, _ color: Color) -> some View {
        HStack(spacing: 6) {
            MenuIcon(icon, size: 32)
            Text("+\(amount.formatted())")
                .font(.gameDisplay(26))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private var gainText: String {
        var parts: [String] = []
        if rings > 0 { parts.append("\(rings) rings") }
        if gems > 0 { parts.append("\(gems) gems") }
        return "You earned " + parts.joined(separator: " and ") + (result.reward.doubled ? ", doubled for the boss" : "")
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            PictureKey(icon: "replay", label: "Replay", action: onReplay)
            MenuButton(title: "Next", style: .primary, size: 20, action: onNext)
            PictureKey(icon: "home-map", label: "Map", action: onMap)
        }
        .opacity(showsButtons ? 1 : 0.35)
        .allowsHitTesting(showsButtons)
    }

    // MARK: Showing it

    private func reveal() async {
        guard !reduceMotion, !skipped else { return finish() }
        guard await pause(400) else { return }
        // Never waits for the stars; only for the thumb to leave the playfield.
        withAnimation(.easeOut(duration: 0.25)) { showsButtons = true }
        if level.isBoss {
            withAnimation(.linear(duration: 0.4)) { bossRattles += 1 }
            Haptics.land()
            guard await pause(420) else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { bossDown = true }
            Haptics.blast()
            guard await pause(300) else { return }
        }
        withAnimation(.easeOut(duration: 0.3 * Double(result.stars) + 0.2)) { meter = 1 }
        for star in 1...max(1, result.stars) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.5)) { shownStars = star }
            Haptics.star(star)
            SoundManager.shared.playStar(star)
            guard await pause(300) else { return }
        }
        if result.stars == 3 || level.isBoss {
            isGreat = true
            confetti = true
            Haptics.celebrate()
            SoundManager.shared.playWin()
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { showsRewards = true }
        guard await pause(350) else { return }
        if gainCenter != .zero {
            flights = RewardFlight.burst(.rings, total: rings, from: gainCenter).filter { $0.amount > 0 }
                + RewardFlight.burst(.gems, total: gems, from: gainCenter).filter { $0.amount > 0 }
        } else {
            settleBank()
        }
        // The confetti is long gone by now.
        if confetti, await pause(4300) { confetti = false }
    }

    /// False once a tap has ended the show.
    private func pause(_ milliseconds: Int) async -> Bool {
        try? await Task.sleep(for: .milliseconds(milliseconds))
        return !Task.isCancelled
    }

    private func finish() {
        withAnimation(.easeOut(duration: 0.15)) {
            shownStars = result.stars
            bossDown = true
            meter = 1
            showsRewards = true
            showsButtons = true
        }
        confetti = false
        flights = []
        settleBank()
    }

    private func settleBank() {
        ringsComing = 0
        gemsComing = 0
    }

    private func land(_ flight: RewardFlight) {
        guard flights.contains(where: { $0.id == flight.id }) else { return }
        flights.removeAll { $0.id == flight.id }
        SoundManager.shared.playPickup()
        switch flight.kind {
        case .rings:
            ringsComing = max(0, ringsComing - flight.amount)
            ringsBump += 1
        case .gems:
            gemsComing = max(0, gemsComing - flight.amount)
            gemsBump += 1
        }
    }
}

/// A round key with just a picture.
struct PictureKey: View {
    @Environment(\.appTheme) private var theme

    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MenuIcon(icon, size: 36)
                .frame(width: 62, height: 58)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 22, depth: 6))
        .accessibilityLabel(label)
    }
}
