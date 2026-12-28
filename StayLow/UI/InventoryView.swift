import SwiftUI

/// What the player owns, and the Forge.
struct InventoryView: View {
    @EnvironmentObject private var leaderboard: LocalLeaderboard
    @ObservedObject private var shop = ShopStore.shared

    let onForge: () -> Void
    let onShop: () -> Void
    let onBack: () -> Void

    /// What's on the brown backpack is light, day and night.
    private let pack = AppTheme.menuDay
    private static let paper = Color(hex: 0xFFF6EA)
    private static let paperText = Color(hex: 0x5A4330)

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Inventory", tint: .brown, onBack: onBack) {
                BankPills(rings: leaderboard.totalRings, gems: leaderboard.totalGems)
            }

            forgeCard

            // The backpack stands on the ground; what's in it scrolls.
            ScrollView(showsIndicators: false) {
                VStack(spacing: 13) {
                    sectionTitle("Items")
                    if ownsAnyItem {
                        if hasAutoBurst {
                            autoBurstCard
                        }
                        doublerCards
                        if hasHeadStarts {
                            headStartCard
                        }
                    } else {
                        emptyItems
                    }

                    lookPicker(BarStyle.self)
                    lookPicker(BurstStyle.self)
                    lookPicker(LandingStyle.self)
                }
                .padding(.horizontal, 14)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .environment(\.appTheme, pack)
            .clipShape(Self.packShape)
            .background {
                Self.packShape.fill(LinearGradient(
                    colors: [Color(hex: 0xD09A68), Color(hex: 0xE3B485), Color(hex: 0xDDAB7A), Color(hex: 0xC68F5C)],
                    startPoint: .leading, endPoint: .trailing
                ))
                .overlay { Self.packShape.strokeBorder(Color(hex: 0xFBE3C8), lineWidth: MenuInk.width) }
                .overlay {
                    Self.packShape.inset(by: 6)
                        .strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .background { Self.packShape.fill(Color(hex: 0x9C6532)).offset(y: 5) }
                .background(alignment: .top) { handle }
            }
            .padding(.top, 20)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 8)
        .onAppear { leaderboard.refreshForge() }
    }

    private static let packShape = UnevenRoundedRectangle(
        topLeadingRadius: 42, bottomLeadingRadius: 26, bottomTrailingRadius: 26, topTrailingRadius: 42, style: .continuous
    )

    private var handle: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous)
        return shape.stroke(Color(hex: 0xA9713F), lineWidth: 12)
            .background { shape.stroke(Color(hex: 0x6E4220), lineWidth: 13).offset(y: 3) }
            .overlay { shape.stroke(.white.opacity(0.28), lineWidth: 2).offset(y: -3) }
            .frame(width: 84, height: 40)
            .offset(y: -18)
            .accessibilityHidden(true)
    }

    // MARK: - Forge

    /// Opens the Forge screen.
    private var forgeCard: some View {
        Button {
            Haptics.ui()
            onForge()
        } label: {
            HStack(spacing: 12) {
                MenuIcon("flame", size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Forge")
                        .font(.gameDisplay(20))
                    Text(leaderboard.isForgeHot ? "Hot: \(RingEconomy.hotForgeGems) gems for today’s first forge" : "Hot again tomorrow")
                        .font(.system(size: 13, weight: .bold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    MenuIcon("home-ring", size: 20)
                    Text(RingEconomy.forgeRings.formatted())
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .black))
                    MenuIcon("home-gem", size: 20)
                    Text("\(leaderboard.isForgeHot ? RingEconomy.hotForgeGems : RingEconomy.forgeGems)")
                }
                .font(.gameLabel(14))
                .monospacedDigit()
                .fixedSize()
            }
            .foregroundStyle(MenuInk.text)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        }
        .buttonStyle(GameKeyStyle(fill: HomeKey.friends.fill, edge: HomeKey.friends.edge, radius: 20, depth: 7))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the Forge")
    }

    private static var paperCard: some View {
        MenuBox(fill: paper, edge: Color(hex: 0xB98654), radius: 18, depth: 4, shine: 0).padding(.bottom, -4)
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
                MenuIcon("head", size: 28)
                Text("Head start, next run")
                    .font(.gameLabel(16))
                    .foregroundStyle(pack.primaryText)
                Spacer(minLength: 0)
                Text(HeadStart.allCases.map { "L\($0.level) ×\(shop.headStartUses[$0] ?? 0)" }.joined(separator: "  "))
                    .font(.gameLabel(13))
                    .monospacedDigit()
                    .foregroundStyle(pack.game.gold)
            }
            HStack(spacing: 6) {
                headStartChip(nil)
                ForEach(HeadStart.allCases) { option in
                    headStartChip(option)
                }
            }
        }
        .padding(12)
        .background { Self.paperCard }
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
                            MenuIcon(doubler == .rings ? "home-ring" : "home-gem", size: 36)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(doubler.title)
                                    .font(.gameLabel(16))
                                    .foregroundStyle(pack.primaryText)
                                Text("\(TimePass.remainingText(left)) left")
                                    .font(.system(size: 13, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Self.paperText)
                            }
                            Spacer(minLength: 0)
                            Text("×2")
                                .font(.gameDisplay(20))
                                .foregroundStyle(pack.primaryText)
                        }
                        .padding(12)
                        .background { Self.paperCard }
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
                                .foregroundStyle(pack.game.gold)
                        }
                    }
                }
            }

            Toggle(isOn: $shop.autoBurstEnabled) {
                Text(shop.autoBurstEnabled ? "On" : "Off: Burst waits for you")
                    .font(.gameLabel(15))
                    .foregroundStyle(pack.controlLabel)
            }
            .toggleStyle(BallToggleStyle())
            .onChange(of: shop.autoBurstEnabled) { _, _ in Haptics.ui() }
        }
        .padding(12)
        .background { Self.paperCard }
    }

    private var emptyItems: some View {
        VStack(spacing: 14) {
            Text("Nothing here yet. Items you buy in the Shop show up here.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(pack.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            MenuButton(title: "Go to Shop") {
                Haptics.ui()
                onShop()
            }
        }
        .padding(16)
        .background { Self.paperCard }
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
                sectionTitle("Looks · " + Style.kind.title)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                    ForEach(bought) { style in
                        lookChip(style, worn: worn, now: now)
                    }
                }
                if let ranOut {
                    Text("\(ranOut.title) ran out, so Classic is back. Buy more time in the Shop.")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MenuInk.text)
                        .fixedSize(horizontal: false, vertical: true)
                } else if bought.count == 1 {
                    Text("More in the Shop.")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MenuInk.text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
            VStack(spacing: 6) {
                LookSwatch(colors: style.swatch)
                    .opacity(running ? 1 : 0.4)
                Text(style.title)
                    .font(.gameLabel(14))
                Text(status)
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(running ? MenuInk.text : Color(hex: 0x4F566B))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 74)
        }
        .buttonStyle(GameKeyStyle(
            fill: style == worn ? pack.game.accent : running ? pack.game.key : pack.game.keyOff,
            edge: style == worn ? pack.game.accentEdge : Color(hex: 0xD9C3AD),
            radius: 14
        ))
        .disabled(!running)
        .accessibilityLabel("\(style.title), \(status)")
        .accessibilityAddTraits(style == worn ? .isSelected : [])
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.gameDisplay(16))
            .foregroundStyle(MenuInk.text)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}
