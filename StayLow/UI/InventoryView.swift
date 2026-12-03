import SwiftUI

/// What the player owns, and the Forge.
struct InventoryView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var leaderboard: LocalLeaderboard
    @ObservedObject private var shop = ShopStore.shared

    let onForge: () -> Void
    let onShop: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Inventory")

            BankPills(rings: leaderboard.totalRings, gems: leaderboard.totalGems)

            forgeCard

            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    sectionTitle("Items")
                    if ownsAnyItem {
                        if hasAutoBurst {
                            autoBurstCard
                        }
                        if hasHeadStarts {
                            headStartCard
                        }
                        doublerCards
                    } else {
                        emptyItems
                    }

                    sectionTitle("Looks")
                        .padding(.top, 8)
                    lookPicker(BurstStyle.self)
                    lookPicker(LandingStyle.self)
                    lookPicker(BarStyle.self)
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 460)

            MenuButton(title: "Back") {
                Haptics.ui()
                onBack()
            }
        }
        .padding(.vertical, 16)
        .onAppear { leaderboard.refreshForge() }
    }

    // MARK: - Forge

    /// Opens the Forge screen.
    private var forgeCard: some View {
        Button {
            Haptics.ui()
            onForge()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(theme.game.flame)
                    .frame(width: 34)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Forge")
                        .font(.gameDisplay(18))
                        .foregroundStyle(theme.primaryText)
                    HStack(spacing: 6) {
                        RingStyle.Icon(size: 14)
                        Text(RingEconomy.forgeRings.formatted())
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(theme.mutedText)
                        GemStyle.Icon(size: 15)
                        Text("\(RingEconomy.forgeGems)")
                    }
                    .font(.gameLabel(13))
                    .monospacedDigit()
                    .foregroundStyle(theme.secondaryText)
                    Text(leaderboard.isForgeHot ? "Hot: \(RingEconomy.hotForgeGems) gems for today’s first forge" : "Hot again tomorrow")
                        .font(.gameLabel(12))
                        .foregroundStyle(leaderboard.isForgeHot ? theme.game.flame : theme.mutedText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(theme.mutedText)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GameCard(outline: leaderboard.isForgeHot ? theme.game.flame.opacity(0.6) : .clear) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the Forge")
    }

    // MARK: - Items

    private var hasHeadStarts: Bool {
        shop.headStartUses.values.contains { $0 > 0 }
    }

    private var hasPass: Bool {
        AutoBurstPass.allCases.contains { shop.isActive($0) }
    }

    private var hasAutoBurst: Bool {
        shop.autoBurstSaves > 0 || hasPass
    }

    private var ownsAnyItem: Bool {
        hasAutoBurst || hasHeadStarts || Doubler.allCases.contains { shop.isActive($0) }
    }

    /// Uses left, and which one the next run takes.
    private var headStartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Head start")
                    .font(.gameDisplay(18))
                    .foregroundStyle(theme.primaryText)
                Spacer(minLength: 0)
                Text(HeadStart.allCases.map { "L\($0.level) ×\(shop.headStartUses[$0] ?? 0)" }.joined(separator: "  "))
                    .font(.gameLabel(13))
                    .monospacedDigit()
                    .foregroundStyle(theme.game.gold)
            }
            Text("Next run")
                .font(.gameLabel(12))
                .textCase(.uppercase)
                .foregroundStyle(theme.mutedText)
            HStack(spacing: 6) {
                headStartChip(nil)
                ForEach(HeadStart.allCases) { option in
                    headStartChip(option)
                }
            }
        }
        .padding(14)
        .background { GameCard() }
    }

    private func headStartChip(_ option: HeadStart?) -> some View {
        let selected = shop.nextHeadStart == option
        let available = option.map { (shop.headStartUses[$0] ?? 0) > 0 && shop.canUse($0) } ?? true
        return Button {
            guard !selected else { return }
            Haptics.ui()
            shop.nextHeadStart = option
        } label: {
            GameChip(text: option?.title ?? "Off", selected: selected, size: 13, height: 38)
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .opacity(available ? 1 : 0.4)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Running doublers with their time left.
    private var doublerCards: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(spacing: 10) {
                ForEach(Doubler.allCases) { doubler in
                    let left = shop.remaining(doubler, now: context.date)
                    if left > 0 {
                        HStack {
                            Text(doubler.title)
                                .font(.gameDisplay(18))
                                .foregroundStyle(theme.primaryText)
                            Spacer(minLength: 0)
                            Text("\(TimePass.remainingText(left)) left")
                                .font(.gameLabel(13))
                                .monospacedDigit()
                                .foregroundStyle(doubler == .rings ? theme.game.gold : theme.game.gem)
                        }
                        .padding(14)
                        .background { GameCard() }
                    }
                }
            }
        }
    }

    private var autoBurstCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            AutoBurstInfo(count: shop.autoBurstSaves > 0 ? shop.autoBurstSaves : nil)

            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(AutoBurstPass.allCases) { pass in
                        let left = shop.remaining(pass, now: context.date)
                        if left > 0 {
                            Text("\(pass == .unlimited ? "Unlimited" : "1 per run"): \(TimePass.remainingText(left)) left")
                                .font(.gameLabel(13))
                                .monospacedDigit()
                                .foregroundStyle(theme.game.gold)
                        }
                    }
                }
            }

            Toggle(isOn: $shop.autoBurstEnabled) {
                Text(shop.autoBurstEnabled ? "On" : "Off: Burst waits for you")
                    .font(.gameLabel(13))
                    .textCase(.uppercase)
                    .foregroundStyle(theme.controlLabel)
            }
            .tint(theme.controlTint)
            .onChange(of: shop.autoBurstEnabled) { _, _ in Haptics.ui() }
        }
        .padding(14)
        .background { GameCard() }
    }

    private var emptyItems: some View {
        VStack(spacing: 14) {
            Text("Nothing here yet. Items you buy in the Shop show up here.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            MenuButton(title: "Go to Shop") {
                Haptics.ui()
                onShop()
            }
        }
        .padding(.vertical, 20)
    }

    // MARK: - Looks

    /// Classic and every style ever bought, with its time left; tap one that's running to wear it.
    private func lookPicker<Style: LookStyle>(_ type: Style.Type) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let bought = Array(Style.allCases).filter { $0.isClassic || shop.everBought($0) }
            let worn = shop.worn(Style.self, now: now)
            let ranOut = shop.picked(Style.self).flatMap { $0 != worn ? $0 : nil }
            VStack(alignment: .leading, spacing: 8) {
                Text(Style.kind.title)
                    .font(.gameLabel(13))
                    .textCase(.uppercase)
                    .foregroundStyle(theme.controlLabel)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 6)], spacing: 8) {
                    ForEach(bought) { style in
                        lookChip(style, worn: worn, now: now)
                    }
                }
                if let ranOut {
                    Text("\(ranOut.title) ran out, so Classic is back. Buy more time in the Shop.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                } else if bought.count == 1 {
                    Text("More in the Shop.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GameCard() }
        }
    }

    private func lookChip<Style: LookStyle>(_ style: Style, worn: Style, now: Date) -> some View {
        let left = shop.remaining(style, now: now)
        let running = style.isClassic || left > 0
        let status = style.isClassic ? "Free" : (running ? "\(TimePass.remainingText(left)) left" : "Ran out")
        return Button {
            guard style != worn else { return }
            Haptics.ui()
            shop.wear(style)
        } label: {
            VStack(spacing: 3) {
                GameChip(text: style.title, selected: style == worn, size: 12, height: 38)
                Text(status)
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(running && !style.isClassic ? theme.game.gold : theme.mutedText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(.plain)
        .disabled(!running)
        .opacity(running ? 1 : 0.45)
        .accessibilityLabel("\(style.title), \(status)")
        .accessibilityAddTraits(style == worn ? .isSelected : [])
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.gameLabel(13))
            .textCase(.uppercase)
            .foregroundStyle(theme.mutedText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}
