import SwiftUI

/// Furnace: burns rings into gems.
struct ForgeView: View {
    @EnvironmentObject private var leaderboard: LocalLeaderboard
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onBack: () -> Void

    private enum Phase {
        /// Rings fly in, the fire flares, gems shoot out, then the total pops up.
        case idle, dropping, glowing, ejecting, popped
    }

    @State private var count = 1
    /// The bank's pills, from the furnace's middle, for rings and gems to fly between.
    @State private var ringPill = CGPoint(x: 58, y: -230)
    @State private var gemPill = CGPoint(x: 150, y: -230)
    @State private var pills: (rings: CGPoint, gems: CGPoint) = (.zero, .zero)
    @State private var furnaceCenter = CGPoint.zero
    @State private var phase: Phase = .idle
    @State private var lastGems = 0
    /// Bumped to launch the rings and the gems.
    @State private var ringRun = 0
    @State private var gemRun = 0
    @State private var animation: Task<Void, Never>?

    private var rings: Int { leaderboard.totalRings }

    private var most: Int { Swift.max(1, rings / RingEconomy.forgeRings) }
    private var times: Int { min(count, most) }

    private var cost: Int { RingEconomy.forgeCost(times: times) }
    private var gems: Int { RingEconomy.forgeGems(times: times, isHot: leaderboard.isForgeHot) }
    private var canForge: Bool { rings >= cost }
    private var isAnimating: Bool { phase == .dropping || phase == .glowing || phase == .ejecting }
    /// The bank fills when the forged gems land in it.
    private var shownGems: Int { leaderboard.totalGems - (isAnimating ? lastGems : 0) }

    private static let ringCount = 10
    private static let gemCount = 8
    private static let space = "forge"

    private var note: String {
        guard canForge else {
            return "\(rings.formatted()) / \(cost.formatted()) rings"
        }
        let left = rings - cost
        let resumes = RingEconomy.resumes(with: left, resumesEver: leaderboard.resumesEver)
        // No ring resumes left to pay for: the rest is only for forging.
        guard leaderboard.resumesEver < RingEconomy.ringResumes else {
            return "Leaves \(left.formatted()) rings."
        }
        let resumeText = resumes == 1 ? "1 resume" : "\(resumes) resumes"
        return "Leaves \(left.formatted()) rings: enough for \(resumeText)."
    }

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Forge", tint: .fire, onBack: onBack) {
                BankPills(rings: rings, gems: shownGems, space: Self.space) { rings, gems in
                    pills = (rings, gems)
                    placePills()
                }
            }

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    furnace
                    exchangeCard
                }
                .padding(.bottom, 8)
            }
            .scrollClipDisabled()
            .scrollBounceBehavior(.basedOnSize)

            Button {
                if isAnimating {
                    finishAnimation()
                } else {
                    forge()
                }
            } label: {
                Text(isAnimating ? "Skip" : "Forge")
                    .font(.gameDisplay(24))
                    .textCase(.uppercase)
                    .foregroundStyle(isAnimating || canForge ? MenuInk.text : Color(hex: 0x4F566B))
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            .buttonStyle(GameKeyStyle(
                fill: isAnimating || canForge ? HomeKey.friends.fill : theme.game.keyOff,
                edge: isAnimating || canForge ? HomeKey.friends.edge : Color(hex: 0xA9B4C8),
                radius: 22, depth: 8
            ))
            .disabled(!isAnimating && !canForge)
        }
        .padding(.vertical, 8)
        .frame(maxHeight: .infinity, alignment: .top)
        .coordinateSpace(name: Self.space)
        .onAppear { leaderboard.refreshForge() }
        .onDisappear { animation?.cancel() }
    }

    // MARK: - Forging

    private func forge() {
        // Rings and gems are exchanged now; the animation is only for show.
        guard let earned = leaderboard.forge(times: times) else { return }
        lastGems = earned
        Haptics.start()

        guard !reduceMotion else {
            finishAnimation()
            return
        }
        animation?.cancel()
        phase = .dropping
        ringRun += 1
        animation = Task { @MainActor in
            // Rings land one after another.
            try? await Task.sleep(for: .milliseconds(550))
            for _ in 0..<Self.ringCount {
                guard !Task.isCancelled else { return }
                Haptics.ring()
                try? await Task.sleep(for: .milliseconds(80))
            }
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.35)) { phase = .glowing }
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            Haptics.blast()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { phase = .ejecting }
            gemRun += 1
            try? await Task.sleep(for: .milliseconds(1550))
            guard !Task.isCancelled else { return }
            showTotal()
        }
    }

    private func finishAnimation() {
        animation?.cancel()
        Haptics.blast()
        showTotal()
    }

    private func showTotal() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { phase = .popped }
    }

    // MARK: - Pieces

    private func placePills() {
        guard pills.rings != .zero, furnaceCenter != .zero else { return }
        ringPill = CGPoint(x: pills.rings.x - furnaceCenter.x, y: pills.rings.y - furnaceCenter.y)
        gemPill = CGPoint(x: pills.gems.x - furnaceCenter.x, y: pills.gems.y - furnaceCenter.y)
    }

    private var exchangeCard: some View {
        VStack(spacing: 14) {
            HStack {
                amount("home-ring", cost, "rings in")
                Spacer(minLength: 4)
                Image(systemName: "arrow.right")
                    .font(.system(size: 26, weight: .black))
                    .foregroundStyle(HomeKey.friends.fill)
                Spacer(minLength: 4)
                amount("home-gem", gems, gems == 1 ? "gem out" : "gems out")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(cost) rings for \(gems) gems")

            if !canForge, !isAnimating {
                BallTrack(fraction: CGFloat(rings) / CGFloat(cost))
                    .accessibilityHidden(true)
            }

            HStack(spacing: 8) {
                stepKey("minus", "Fewer", to: times - 1)
                VStack(spacing: 2) {
                    Text(times == 1 ? "1 time" : "\(times) times")
                        .font(.gameDisplay(18))
                        .foregroundStyle(theme.primaryText)
                        .monospacedDigit()
                    Text(note)
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.mutedText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .lineLimit(3)
                .frame(maxWidth: .infinity)
                stepKey("plus", "More", to: times + 1)
                stepKey(nil, "Most", to: most)
            }
            .disabled(isAnimating)
        }
        .padding(14)
        .background { GameCard() }
    }

    private func amount(_ icon: String, _ number: Int, _ name: String) -> some View {
        HStack(spacing: 8) {
            MenuIcon(icon, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(number.formatted())
                    .font(.gameDisplay(22))
                    .monospacedDigit()
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
            }
        }
    }

    /// − and + change how many times to forge; Max is as many as the rings allow.
    private func stepKey(_ icon: String?, _ name: String, to target: Int) -> some View {
        let works = target >= 1 && target <= most && target != times
        return Button {
            Haptics.ui()
            count = target
        } label: {
            Group {
                if let icon {
                    Image(systemName: icon).font(.system(size: 18, weight: .black))
                } else {
                    Text("Max").font(.gameLabel(14))
                }
            }
            .foregroundStyle(works ? MenuInk.text : Color(hex: 0x6B7288))
            .frame(width: 48, height: 44)
        }
        .buttonStyle(GameKeyStyle(
            fill: works ? theme.game.key : theme.game.keyOff, edge: works ? theme.game.keyEdge : Color(hex: 0xA9B4C8), radius: 14
        ))
        .disabled(!works)
        .accessibilityLabel(name)
    }

    private var furnace: some View {
        ZStack {
            // Behind the chimney, so rings sink out of sight into it.
            if phase == .idle {
                waitingRings
            }
            ForEach(0..<Self.ringCount, id: \.self) { index in
                fallingRing(index)
            }
            .opacity(phase == .dropping ? 1 : 0)
            .accessibilityHidden(true)

            furnaceBody
            hotNote.offset(y: 98)

            ForEach(0..<Self.gemCount, id: \.self) { index in
                flyingGem(index)
                    .opacity(phase == .ejecting && index < lastGems ? 1 : 0)
            }
            .accessibilityHidden(true)

            if phase == .popped {
                HStack(spacing: 6) {
                    MenuIcon("home-gem", size: 34)
                    Text("+\(lastGems)")
                        .font(.gameDisplay(24))
                        .foregroundStyle(theme.primaryText)
                }
                .fixedSize()
                .offset(y: -108)
                .transition(.scale(scale: 0.2).combined(with: .opacity))
                .accessibilityLabel("Forged \(lastGems) gems")
            }
        }
        .frame(height: 216)
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .named(Self.space))
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center in
            furnaceCenter = center
            placePills()
        }
        .padding(.top, 30)
        .padding(.bottom, 10)
    }

    private var hotNote: some View {
        HStack(spacing: 6) {
            MenuIcon("flame", size: 20)
                .opacity(leaderboard.isForgeHot ? 1 : 0.35)
            Text(leaderboard.isForgeHot ? "Hot: \(RingEconomy.hotForgeGems) gems for today’s first forge" : "Hot again tomorrow")
                .font(.gameLabel(13))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(MenuInk.text)
        .padding(.horizontal, 14)
        .frame(height: 34)
        .background {
            MenuBox(
                fill: Color(hex: leaderboard.isForgeHot ? 0xFFD21F : 0xE3E9F2),
                edge: Color(hex: leaderboard.isForgeHot ? 0xB87700 : 0xA3B2CE), radius: 17, depth: 3, isKey: true
            )
        }
    }

    private var waitingRings: some View {
        ForEach(0..<3, id: \.self) { index in
            MenuIcon("home-ring", size: 20)
                .offset(x: CGFloat(index - 1) * 18, y: -112 - CGFloat(index % 2) * 7)
                .opacity(canForge ? 1 : 0.25)
        }
    }

    private struct Flight {
        var x: CGFloat
        var y: CGFloat
        var scale: CGFloat = 1
        var spin: Double = 0
        var opacity: Double = 1
    }

    /// From the ring bank, over the chimney, then down into it.
    private func fallingRing(_ index: Int) -> some View {
        let delay = 0.01 + Double(index) * 0.08
        let start = ringPill
        let side = CGFloat(index % 3 - 1) * 12

        return MenuIcon("home-ring", size: 22)
            .keyframeAnimator(
                initialValue: Flight(x: start.x, y: start.y, scale: 0.6, opacity: 0),
                trigger: ringRun
            ) { ring, flight in
                ring
                    .scaleEffect(flight.scale)
                    .rotationEffect(.degrees(flight.spin))
                    .offset(x: flight.x, y: flight.y)
                    .opacity(flight.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.x) {
                    LinearKeyframe(start.x, duration: delay)
                    CubicKeyframe(side, duration: 0.36)
                    LinearKeyframe(side, duration: 0.2)
                }
                KeyframeTrack(\.y) {
                    LinearKeyframe(start.y, duration: delay)
                    CubicKeyframe(-128, duration: 0.36)
                    CubicKeyframe(-58, duration: 0.2)
                }
                KeyframeTrack(\.scale) {
                    LinearKeyframe(0.6, duration: delay)
                    CubicKeyframe(1, duration: 0.36)
                    LinearKeyframe(0.85, duration: 0.2)
                }
                KeyframeTrack(\.spin) {
                    LinearKeyframe(0, duration: delay)
                    LinearKeyframe(300, duration: 0.56)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0, duration: delay)
                    LinearKeyframe(1, duration: 0.06)
                    LinearKeyframe(1, duration: 0.5)
                    LinearKeyframe(0, duration: 0.02)
                }
            }
    }

    /// Out of the mouth in an arc, a rest on the ground, then up to the gem bank.
    private func flyingGem(_ index: Int) -> some View {
        let count = max(1, min(Self.gemCount, lastGems))
        let delay = 0.01 + Double(index) * 0.05
        // Fan out evenly; a single gem lands straight ahead.
        let spread = count == 1 ? 0 : (CGFloat(index) / CGFloat(count - 1) - 0.5) * 230
        let end = gemPill

        return MenuIcon("home-gem", size: 28)
            .keyframeAnimator(
                initialValue: Flight(x: 0, y: 38, scale: 0.2, opacity: 0),
                trigger: gemRun
            ) { gem, flight in
                gem
                    .scaleEffect(flight.scale)
                    .rotationEffect(.degrees(flight.spin))
                    .offset(x: flight.x, y: flight.y)
                    .opacity(flight.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.x) {
                    LinearKeyframe(0, duration: delay)
                    LinearKeyframe(spread, duration: 0.44)
                    LinearKeyframe(spread, duration: 0.2)
                    CubicKeyframe(end.x, duration: 0.42)
                }
                KeyframeTrack(\.y) {
                    LinearKeyframe(38, duration: delay)
                    CubicKeyframe(-16 - CGFloat(index % 2) * 22, duration: 0.2)
                    CubicKeyframe(66, duration: 0.24)
                    LinearKeyframe(66, duration: 0.2)
                    CubicKeyframe(end.y, duration: 0.42)
                }
                KeyframeTrack(\.scale) {
                    LinearKeyframe(0.2, duration: delay)
                    CubicKeyframe(1, duration: 0.2)
                    LinearKeyframe(1, duration: 0.44)
                    CubicKeyframe(0.6, duration: 0.42)
                }
                KeyframeTrack(\.spin) {
                    LinearKeyframe(0, duration: delay)
                    LinearKeyframe(Double(spread) * 0.12, duration: 0.44)
                    LinearKeyframe(0, duration: 0.62)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0, duration: delay)
                    LinearKeyframe(1, duration: 0.05)
                    LinearKeyframe(1, duration: 0.97)
                    LinearKeyframe(0, duration: 0.06)
                }
            }
    }

    private var furnaceBody: some View {
        let lit = phase == .glowing || phase == .ejecting || phase == .popped
        let flaring = phase == .glowing || phase == .ejecting
        let heat: Double = flaring ? 1 : (leaderboard.isForgeHot || lit || isAnimating ? 0.75 : 0.35)

        return ZStack {
            // Chimney and its rim.
            Rectangle()
                .fill(LinearGradient(
                    stops: [.init(color: Color(hex: 0xB3BFD6), location: 0), .init(color: Color(hex: 0xE9EEF9), location: 0.35), .init(color: Color(hex: 0x8D9ABA), location: 1)],
                    startPoint: .leading, endPoint: .trailing
                ))
                .frame(width: 78, height: 44)
                .offset(y: -66)
            MenuBox(fill: Color(hex: 0xCDD6E8), edge: Color(hex: 0x7E8CAC), radius: 9, depth: 4)
                .frame(width: 100, height: 20)
                .offset(y: -90)

            Bricks()
                .frame(width: 232, height: 142)
                .offset(y: 22)

            // Mouth, with the fire in it.
            let mouth = UnevenRoundedRectangle(topLeadingRadius: 58, topTrailingRadius: 58, style: .continuous)
            mouth.fill(Color(hex: 0x3A0F12))
                .overlay {
                    mouth.fill(RadialGradient(
                        colors: [Color(hex: 0xFF8A1F), Color(hex: 0xFF5A1F).opacity(0)],
                        center: .bottom, startRadius: 4, endRadius: flaring ? 110 : 70
                    ))
                }
                .overlay(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: -14) {
                        MenuIcon("flame", size: flaring ? 56 : 42)
                        MenuIcon("flame", size: flaring ? 86 : 64).zIndex(1)
                        MenuIcon("flame", size: flaring ? 56 : 42)
                    }
                    .fixedSize()
                    .offset(y: 6)
                }
                .opacity(heat < 0.5 ? 0.75 : 1)
                .background { mouth.fill(Color(hex: 0x3A0F12)) }
                .clipShape(mouth)
                .overlay { mouth.strokeBorder(Color(hex: 0x9AA6C2), lineWidth: 9.5) }
                .overlay { mouth.strokeBorder(Color(hex: 0xD5DDEC), lineWidth: 8) }
                .overlay { mouth.strokeBorder(.white, lineWidth: 1.5) }
                .frame(width: 126, height: 88)
                .offset(y: 24)
            MenuBox(fill: Color(hex: 0xD5DDEC), edge: Color(hex: 0x7E8CAC), radius: 7, depth: 4)
                .frame(width: 154, height: 18)
                .offset(y: 72)
        }
        // Swells while the fire flares, then kicks back as the gems shoot out.
        .scaleEffect(
            x: phase == .glowing ? 1.07 : (phase == .ejecting ? 0.97 : 1),
            y: phase == .glowing ? 0.95 : (phase == .ejecting ? 1.04 : 1),
            anchor: .bottom
        )
        .shadow(color: Color(red: 1.0, green: 0.45, blue: 0.08).opacity(flaring ? 0.75 : 0), radius: 26)
    }
}

/// The oven's brick wall.
private struct Bricks: View {
    var body: some View {
        Canvas { context, size in
            let shape = UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: 28)
            let line = MenuInk.width
            let wall = shape.path(in: CGRect(origin: .zero, size: size).insetBy(dx: line / 2, dy: line / 2))
            context.fill(wall, with: .color(Color(hex: 0xC9705E)))
            var inside = context
            inside.clip(to: wall)
            let brick = CGSize(width: 44, height: 22)
            for row in 0...Int(size.height / brick.height) {
                for column in -1...Int(size.width / brick.width) + 1 {
                    let x = CGFloat(column) * brick.width - (row.isMultiple(of: 2) ? 0 : brick.width / 2)
                    let rect = CGRect(x: x, y: CGFloat(row) * brick.height, width: brick.width - 2.5, height: brick.height - 2.5)
                    let isLight = (row * 3 + column * 5) % 4 == 0
                    inside.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(Color(hex: isLight ? 0xF5AB97 : 0xEC8D77)))
                    let shine = CGRect(x: rect.minX + 5, y: rect.minY + 3, width: 20, height: 2.5)
                    inside.fill(Path(roundedRect: shine, cornerRadius: 1.25), with: .color(.white.opacity(0.28)))
                }
            }
            context.stroke(wall, with: .color(MenuInk.rim), lineWidth: line)
        }
    }
}
