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
        case idle, dropping, glowing, popped
    }

    @State private var batch: Batch = .one
    @State private var phase: Phase = .idle
    @State private var lastGems = 0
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
    private var isAnimating: Bool { phase == .dropping || phase == .glowing }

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
            Text("Forge")
                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                .tracking(3)
                .textCase(.uppercase)
                .foregroundStyle(theme.primaryText)

            HStack(spacing: 24) {
                bank(icon: RingStyle.Icon(size: 16), count: rings, name: "rings")
                bank(icon: GemStyle.Icon(size: 18), count: leaderboard.totalGems, name: "gems")
            }

            furnace

            HStack(spacing: 8) {
                ForEach(Batch.allCases) { option in
                    batchButton(option)
                }
            }
            .disabled(isAnimating)

            exchangeRow

            Text(leaderboard.isForgeHot ? "Hot: \(RingEconomy.hotForgeGems) gems for today’s first forge" : "Hot again tomorrow")
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(leaderboard.isForgeHot ? Color(red: 0.95, green: 0.42, blue: 0.08) : theme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 8) {
                if !canForge, !isAnimating {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.divider)
                            Capsule()
                                .fill(RingStyle.gold)
                                .frame(width: geo.size.width * min(1, CGFloat(rings) / CGFloat(cost)))
                        }
                    }
                    .frame(height: 6)
                    .accessibilityHidden(true)
                }
                Text(note)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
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
        phase = .idle
        animation?.cancel()
        animation = Task { @MainActor in
            withAnimation(.easeIn(duration: 0.4)) { phase = .dropping }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.45)) { phase = .glowing }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            finishAnimation()
        }
    }

    private func finishAnimation() {
        animation?.cancel()
        Haptics.blast()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { phase = .popped }
    }

    // MARK: - Pieces

    private func bank(icon: some View, count: Int, name: String) -> some View {
        HStack(spacing: 7) {
            icon
            Text(count.formatted())
                .font(.system(size: 17, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(theme.primaryText)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) \(name)")
    }

    private func batchButton(_ option: Batch) -> some View {
        let selected = option == batch
        return Button {
            Haptics.ui()
            batch = option
        } label: {
            Text(option.rawValue)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(selected ? theme.appearanceSelectedText : theme.appearanceIdleText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(selected ? theme.appearanceSelectedFill : theme.appearanceIdleFill)
                }
                .contentShape(Rectangle())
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
        .font(.system(size: 22, weight: .bold, design: .monospaced))
        .monospacedDigit()
        .foregroundStyle(theme.primaryText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(cost) rings for \(gems) gems")
    }

    private var furnace: some View {
        let lit = phase == .glowing || phase == .popped
        let heat: Double = phase == .glowing ? 1 : (leaderboard.isForgeHot || lit ? 0.75 : 0.35)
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
                        endRadius: 72
                    )
                )
                .frame(width: 78, height: 66)
                .offset(y: 28)
                .opacity(heat)

            // Rings fall into the chimney.
            if phase == .idle || phase == .dropping {
                ForEach(0..<3, id: \.self) { index in
                    RingStyle.Icon(size: 18)
                        .offset(
                            x: CGFloat(index - 1) * 18,
                            y: phase == .dropping ? -60 : -104 - CGFloat(index % 2) * 8
                        )
                        .opacity(phase == .dropping ? 0 : (canForge ? 1 : 0.25))
                }
            }

            if phase == .popped {
                HStack(spacing: 6) {
                    GemStyle.Icon(size: 34)
                    Text("+\(lastGems)")
                        .font(.system(size: 24, weight: .heavy, design: .monospaced))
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
    }
}
