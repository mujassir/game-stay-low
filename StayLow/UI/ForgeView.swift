import SwiftUI

/// Furnace: burns rings into gems.
struct ForgeView: View {
    @EnvironmentObject private var leaderboard: LocalLeaderboard
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onBack: () -> Void

    private enum Batch: String, CaseIterable, Identifiable {
        case one = "×1"
        case five = "×5"
        case max = "Max"

        var id: String { rawValue }
    }

    private enum Phase {
        /// Rings fly in, the fire flares, gems shoot out, then the total pops up.
        case idle, dropping, glowing, ejecting, popped
    }

    @State private var batch: Batch = .one
    @State private var phase: Phase = .idle
    @State private var lastGems = 0
    /// Bumped to launch the rings and the gems.
    @State private var ringRun = 0
    @State private var gemRun = 0
    @State private var animation: Task<Void, Never>?

    private var rings: Int { leaderboard.totalRings }

    private var times: Int {
        switch batch {
        case .one: return 1
        case .five: return 5
        case .max: return Swift.max(1, rings / RingEconomy.forgeRings)
        }
    }

    private var cost: Int { RingEconomy.forgeCost(times: times) }
    private var gems: Int { RingEconomy.forgeGems(times: times, isHot: leaderboard.isForgeHot) }
    private var canForge: Bool { rings >= cost }
    private var isAnimating: Bool { phase == .dropping || phase == .glowing || phase == .ejecting }
    /// The bank fills when the forged gems land in it.
    private var shownGems: Int { leaderboard.totalGems - (isAnimating ? lastGems : 0) }

    private static let ringCount = 10
    private static let gemCount = 8
    /// Ring and gem pills, relative to the furnace centre.
    private static let ringPill = CGPoint(x: -44, y: -178)
    private static let gemPill = CGPoint(x: 48, y: -178)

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
        VStack(spacing: 16) {
            GameTitle(text: "Forge")

            BankPills(rings: rings, gems: shownGems)

            furnace

            HStack(spacing: 8) {
                ForEach(Batch.allCases) { option in
                    batchButton(option)
                }
            }
            .disabled(isAnimating)

            exchangeRow

            Text(leaderboard.isForgeHot ? "Hot: \(RingEconomy.hotForgeGems) gems for today’s first forge" : "Hot again tomorrow")
                .font(.gameLabel(13))
                .foregroundStyle(leaderboard.isForgeHot ? theme.game.flame : theme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 8) {
                if !canForge, !isAnimating {
                    GameProgressBar(fraction: CGFloat(rings) / CGFloat(cost), color: RingStyle.gold)
                }
                Text(note)
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.mutedText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 12) {
                MenuButton(
                    title: isAnimating ? "Skip" : "Forge",
                    style: .primary,
                    isEnabled: isAnimating || canForge
                ) {
                    if isAnimating {
                        finishAnimation()
                    } else {
                        forge()
                    }
                }
                MenuButton(title: "Back") {
                    Haptics.ui()
                    onBack()
                }
            }
        }
        .padding(.vertical, 16)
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

    private func batchButton(_ option: Batch) -> some View {
        let selected = option == batch
        return Button {
            Haptics.ui()
            batch = option
        } label: {
            GameChip(text: option.rawValue, selected: selected, size: 15)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var exchangeRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                RingStyle.Icon(size: 20)
                Text(cost.formatted())
            }
            Image(systemName: "arrow.right")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(theme.mutedText)
            HStack(spacing: 6) {
                GemStyle.Icon(size: 22)
                Text(gems.formatted())
            }
        }
        .font(.gameDisplay(22))
        .monospacedDigit()
        .foregroundStyle(theme.primaryText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(cost) rings for \(gems) gems")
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

            ForEach(0..<Self.gemCount, id: \.self) { index in
                flyingGem(index)
                    .opacity(phase == .ejecting && index < lastGems ? 1 : 0)
            }
            .accessibilityHidden(true)

            if phase == .popped {
                HStack(spacing: 6) {
                    GemStyle.Icon(size: 34)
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
        .offset(y: 14)
        .padding(.top, 24)
    }

    private var waitingRings: some View {
        ForEach(0..<3, id: \.self) { index in
            RingStyle.Icon(size: 18)
                .offset(x: CGFloat(index - 1) * 18, y: -104 - CGFloat(index % 2) * 8)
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
        let start = Self.ringPill
        let side = CGFloat(index % 3 - 1) * 12

        return RingStyle.Icon(size: 20)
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
        let end = Self.gemPill

        return GemStyle.Icon(size: 28)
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
        let brick = Color(red: 0.36, green: 0.27, blue: 0.25)
        let brickDark = Color(red: 0.24, green: 0.18, blue: 0.17)

        return ZStack {
            // Chimney, rim and body.
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(brickDark)
                .frame(width: 62, height: 34)
                .offset(y: -62)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(brick)
                .frame(width: 80, height: 12)
                .offset(y: -82)
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(brick)
                .frame(width: 148, height: 112)
                .offset(y: 8)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(brickDark)
                .frame(width: 168, height: 14)
                .offset(y: 68)

            // Mouth.
            UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous)
                .fill(Color(red: 0.09, green: 0.05, blue: 0.05))
                .frame(width: 88, height: 74)
                .offset(y: 24)
            UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous)
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 1.0, green: 0.90, blue: 0.40),
                            Color(red: 1.0, green: 0.45, blue: 0.08),
                            Color(red: 0.55, green: 0.10, blue: 0.04)
                        ],
                        center: .bottom,
                        startRadius: 2,
                        endRadius: flaring ? 110 : 72
                    )
                )
                .frame(width: 78, height: 66)
                .offset(y: 28)
                .opacity(heat)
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
