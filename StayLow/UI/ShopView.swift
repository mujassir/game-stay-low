import SwiftUI

/// Spends gems. Only sells: what the player owns, wears and has running is in Inventory.
struct ShopView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var leaderboard: LocalLeaderboard
    @ObservedObject private var shop = ShopStore.shared

    let onForge: () -> Void
    let onBack: () -> Void

    /// A purchase waiting for the player to confirm.
    private struct Purchase: Identifiable {
        let id = UUID()
        let title: String
        let gems: Int
        var whereFound = "Find it in Inventory."
        let buy: () -> Bool
    }

    @State private var confirming: Purchase?

    private var gems: Int { leaderboard.totalGems }

    /// Cheapest thing for sale, for the Forge link.
    private var cheapest: Int {
        let prices = ShopStore.autoBurstPacks.map(\.gems)
            + AutoBurstPass.allCases.map(\.gems)
            + HeadStart.allCases.map(\.gems)
            + Doubler.allCases.flatMap { $0.packs.map(\.gems) }
            + LookKind.allCases.flatMap { $0.passes.map(\.gems) }
        return prices.min() ?? 0
    }

    /// Something on the shelves. Tapping it opens its prices.
    private enum Item: String, Identifiable, CaseIterable {
        case autoBurst, headStart, doubleSpeed, rings, gems, burst, landing, bar

        var id: String { rawValue }

        var name: String {
            switch self {
            case .autoBurst: "Auto Burst"
            case .headStart: "Head start"
            case .doubleSpeed: "2× Speed"
            case .rings: Doubler.rings.title
            case .gems: Doubler.gems.title
            case .burst: LookKind.burst.title
            case .landing: LookKind.landing.title
            case .bar: LookKind.bar.title
            }
        }

        var icon: String {
            switch self {
            case .autoBurst: "burst"
            case .headStart: "head"
            case .doubleSpeed: "speed"
            case .rings: "home-ring"
            case .gems: "home-gem"
            case .burst: "effects"
            case .landing: "landing"
            case .bar: "bars"
            }
        }

        var prices: [Int] {
            switch self {
            case .autoBurst: ShopStore.autoBurstPacks.map(\.gems) + AutoBurstPass.allCases.map(\.gems)
            case .headStart: HeadStart.allCases.map(\.gems)
            case .doubleSpeed: [ShopStore.doubleSpeedGems]
            case .rings: Doubler.rings.packs.map(\.gems)
            case .gems: Doubler.gems.packs.map(\.gems)
            case .burst: LookKind.burst.passes.map(\.gems)
            case .landing: LookKind.landing.passes.map(\.gems)
            case .bar: LookKind.bar.passes.map(\.gems)
            }
        }
    }

    @State private var opened: Item?
    @State private var openedHeight: CGFloat = 420

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Shop", tint: .pink, onBack: onBack) {
                BankPills(rings: leaderboard.totalRings, gems: gems)
            }

            if gems < cheapest {
                Button {
                    Haptics.ui()
                    onForge()
                } label: {
                    HStack(spacing: 8) {
                        MenuIcon("flame", size: 26)
                        Text("Get gems in the Forge")
                            .font(.gameLabel(15))
                            .foregroundStyle(MenuInk.text)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(GameKeyStyle(fill: HomeKey.friends.fill, edge: HomeKey.friends.edge, radius: 15))
            }

            ScrollView(showsIndicators: false) {
                stall
                    .padding(.vertical, 2)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 8)
        .sheet(item: $opened) { item in
            ScrollView {
                prices(of: item)
                    .padding(.horizontal, 20)
                    .padding(.top, 34)
                    .padding(.bottom, 20)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { openedHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .presentationDetents([.height(openedHeight)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
            .presentationBackground(theme.panelFill)
            .environment(\.appTheme, theme)
            .modifier(ConfirmPurchase(confirming: $confirming, gems: gems))
        }
    }

    /// Asks before gems are spent.
    private struct ConfirmPurchase: ViewModifier {
        @Binding var confirming: Purchase?
        let gems: Int

        func body(content: Content) -> some View {
            content.alert(
                confirming.map { "Buy \($0.title)?" } ?? "",
                isPresented: Binding(
                    get: { confirming != nil },
                    set: { if !$0 { confirming = nil } }
                ),
                presenting: confirming
            ) { purchase in
                Button("Buy for \(purchase.gems) gems") {
                    if purchase.buy() {
                        Haptics.blast()
                    }
                    confirming = nil
                }
                Button("Cancel", role: .cancel) {
                    confirming = nil
                }
            } message: { purchase in
                Text("You have \(gems) gems. \(gems - purchase.gems) left after buying. \(purchase.whereFound)")
            }
        }
    }

    // MARK: - The stall

    private var stall: some View {
        VStack(spacing: 0) {
            sectionTitle("Power")
            shelf([.autoBurst, .headStart, .doubleSpeed])
            shelf([.rings, .gems])
            sectionTitle("Looks")
            shelf([.burst, .landing, .bar], isLast: true)
        }
        .padding(.top, 40)
        .padding(.horizontal, MenuInk.width)
        .padding(.bottom, 8)
        .background {
            MenuBox(
                fill: theme.isLight ? Color(hex: 0xFFF1D8) : theme.panelFill,
                edge: theme.isLight ? Color(hex: 0x9C6532) : theme.game.cardEdge ?? theme.game.keyEdge,
                radius: 18, depth: 5, shine: 0, rim: theme.cardRim
            )
        }
        .padding(.horizontal, 8)
        .padding(.top, 20)
        .overlay(alignment: .top) { Awning().frame(height: 62) }
    }

    private func shelf(_ items: [Item], isLast: Bool = false) -> some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(items) { ware($0) }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            // The plank, a little wider than the stall.
            if !isLast {
                MenuBox(fill: Color(hex: 0xC98A4E), edge: Color(hex: 0x7C4718), radius: 5, depth: 4, shine: 0.35, rim: Color(hex: 0xF3D3A8))
                    .frame(height: 15)
                    .padding(.horizontal, -8)
                    .padding(.bottom, 1)
                    .accessibilityHidden(true)
            }
        }
    }

    private func ware(_ item: Item) -> some View {
        let owned = item == .doubleSpeed && shop.ownsDoubleSpeed
        let locked = item == .doubleSpeed && !owned && shop.bestLevel < ShopStore.doubleSpeedRequiredLevel
        let price = item.prices.min() ?? 0
        let priceText = item.prices.count > 1 ? "from \(price)" : "\(price)"
        return Button {
            Haptics.ui()
            opened = item
        } label: {
            VStack(spacing: 7) {
                HStack(spacing: 3) {
                    MenuIcon(item.icon, size: 44)
                    if item == .rings || item == .gems {
                        Text("×2").font(.gameDisplay(19))
                    }
                }
                .padding(.bottom, 6)
                .frame(height: 52)
                .frame(minWidth: 76)
                .background(alignment: .bottom) {
                    MenuPlate(fill: Color(hex: theme.isLight ? 0xFFFAF0 : 0x3D4A9E), edge: Color(hex: theme.isLight ? 0xC9A06A : 0x141B52))
                        .frame(height: 14)
                }
                Text(item.name)
                    .font(.gameLabel(14))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 5) {
                    if owned {
                        MenuIcon("check", size: 20)
                        Text("Yours")
                    } else if locked {
                        MenuIcon("lock", size: 18)
                        Text("Level \(ShopStore.doubleSpeedRequiredLevel)")
                    } else {
                        MenuIcon("home-gem", size: 19)
                        Text(priceText)
                    }
                }
                .font(.gameLabel(15))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(MenuInk.text)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .padding(.bottom, 5)
                .background {
                    if owned || locked {
                        MenuBox(fill: Color(hex: 0xE3E9F2), edge: Color(hex: 0xA9B4C8), radius: 13, isKey: true)
                    } else {
                        MenuBox(fill: theme.game.accent, edge: theme.game.accentEdge, radius: 13, isKey: true)
                    }
                }
            }
            .foregroundStyle(theme.primaryText)
            .contentShape(Rectangle())
        }
        .buttonStyle(WareStyle())
        .accessibilityElement()
        .accessibilityLabel("\(item.name), \(owned ? "unlocked" : locked ? "opens at level \(ShopStore.doubleSpeedRequiredLevel)" : "\(priceText) gems")")
        .accessibilityHint("Opens its prices")
        .accessibilityAddTraits(.isButton)
    }

    private struct WareStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }

    /// Pink and white stripes with round ends, hanging from a rail.
    private struct Awning: View {
        var body: some View {
            Canvas { context, size in
                let count = 9
                let rail: CGFloat = 7, side: CGFloat = 5
                let width = (size.width - 4) / CGFloat(count)
                for i in 0..<count {
                    let isPink = i.isMultiple(of: 2)
                    let stripe = Path(
                        roundedRect: CGRect(x: 2 + CGFloat(i) * width, y: rail, width: width, height: size.height - rail - side),
                        cornerRadii: RectangleCornerRadii(bottomLeading: width / 2, bottomTrailing: width / 2)
                    )
                    context.fill(stripe.offsetBy(dx: 0, dy: side), with: .color(Color(hex: isPink ? 0xB5307C : 0xBFC8DD)))
                    context.fill(stripe, with: .linearGradient(
                        Gradient(colors: isPink ? [Color(hex: 0xF27BBB), Color(hex: 0xE64A9F)] : [Color(hex: 0xE9EDF7), .white]),
                        startPoint: CGPoint(x: 0, y: rail), endPoint: CGPoint(x: 0, y: size.height * 0.6)
                    ))
                }
            }
            .overlay(alignment: .top) {
                MenuBox(fill: Color(hex: 0xEE62AE), edge: Color(hex: 0xA82A70), radius: 7, depth: 3, shine: 0.4, isKey: true)
                    .frame(height: 16)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func prices(of item: Item) -> some View {
        switch item {
        case .autoBurst: autoBurstCard
        case .headStart: headStartCard
        case .doubleSpeed: doubleSpeedCard
        case .rings: doublerCard(.rings)
        case .gems: doublerCard(.gems)
        case .burst: lookCard(BurstStyle.self)
        case .landing: lookCard(LandingStyle.self)
        case .bar: lookCard(BarStyle.self)
        }
    }

    // MARK: - Power

    private var autoBurstCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            AutoBurstInfo()
            HStack(spacing: 8) {
                ForEach(ShopStore.autoBurstPacks) { pack in
                    let saves = pack.saves == 1 ? "1 save" : "\(pack.saves) saves"
                    priceButton(label: saves, gems: pack.gems) {
                        Purchase(title: "\(saves), Auto Burst", gems: pack.gems) {
                            shop.buy(pack)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                ForEach(AutoBurstPass.allCases) { pass in
                    priceButton(label: pass.label, gems: pass.gems) {
                        Purchase(title: "\(pass.title), 1 hour", gems: pass.gems) {
                            shop.buy(pass)
                        }
                    }
                }
            }
            if AutoBurstPass.allCases.contains(where: { shop.isActive($0) }) {
                Text("A pass is running: buying it again adds an hour.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
        }
    }

    private var headStartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            itemHeader(
                icon: "head",
                title: "Head start",
                blurb: "Start the next run at a higher level, with its speed. Score and time start at zero. One use per run."
            )
            HStack(spacing: 8) {
                ForEach(HeadStart.allCases) { option in
                    priceButton(
                        label: option.title,
                        gems: option.gems,
                        lockedNote: shop.canUse(option) ? nil : "Reach level \(option.requiredBestLevel)"
                    ) {
                        Purchase(title: "Head start, \(option.title)", gems: option.gems) {
                            shop.buy(option)
                        }
                    }
                }
            }
        }
    }

    private var doubleSpeedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            itemHeader(
                icon: "speed",
                title: "2× Speed",
                blurb: "Adds a 2× button next to Burst during play. Tap it to double the game speed and your score while you are in the lower part of the screen; it switches off when you climb above it. Double tap or hold to set it to Auto, so it turns back on by itself each time you drop low again. One-time unlock, yours to keep."
            )
            if shop.ownsDoubleSpeed {
                Label("Unlocked", systemImage: "checkmark.circle.fill")
                    .font(.gameLabel(14))
                    .foregroundStyle(theme.game.gold)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityLabel("2× Speed unlocked")
            } else {
                let price = ShopStore.doubleSpeedGems
                let level = ShopStore.doubleSpeedRequiredLevel
                let reached = shop.bestLevel >= level
                Label {
                    Text(reached
                         ? "Opens at level \(level). You've reached level \(shop.bestLevel), so it's yours to unlock."
                         : "Opens at level \(level). Your best so far is level \(shop.bestLevel): reach level \(level) in a run to unlock it.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: reached ? "lock.open.fill" : "lock.fill")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(reached ? theme.game.accentInk : theme.mutedText)
                priceButton(
                    label: "Unlock",
                    gems: price,
                    lockedNote: shop.bestLevel >= level ? nil : "Reach level \(level)"
                ) {
                    Purchase(title: "2× Speed", gems: price, whereFound: "The 2× button shows next to Burst in your next run.") {
                        shop.buyDoubleSpeed()
                    }
                }
            }
        }
    }

    private func doublerCard(_ doubler: Doubler) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            itemHeader(
                icon: doubler == .rings ? "home-ring" : "home-gem",
                title: doubler.title,
                blurb: doubler.blurb
            )
            HStack(spacing: 8) {
                ForEach(doubler.packs) { pack in
                    let length = TimePass.durationText(pack.duration)
                    priceButton(label: length, gems: pack.gems) {
                        Purchase(title: "\(doubler.title), \(length)", gems: pack.gems) {
                            shop.buy(doubler, pack: pack)
                        }
                    }
                }
            }
            if shop.isActive(doubler) {
                Text("Running now: buying adds the time on.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
        }
    }

    // MARK: - Looks

    /// Each style is sold for a time; buying while it runs adds the time on.
    private func lookCard<Style: LookStyle>(_ type: Style.Type) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                MenuIcon(Style.kind == .burst ? "effects" : Style.kind == .landing ? "landing" : "bars", size: 40)
                Text(Style.kind.title)
                    .font(.gameDisplay(20))
                    .foregroundStyle(theme.primaryText)
            }
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(Style.allCases).filter { !$0.isClassic }) { style in
                        lookRow(style, now: context.date)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lookRow<Style: LookStyle>(_ style: Style, now: Date) -> some View {
        let left = shop.remaining(style, now: now)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                LookSwatch(colors: style.swatch, width: 40)
                Text(style.title)
                    .font(.gameLabel(16))
                    .foregroundStyle(theme.primaryText)
                Spacer(minLength: 0)
                if left > 0 {
                    Text("\(TimePass.remainingText(left)) left")
                        .font(.gameLabel(12))
                        .monospacedDigit()
                        .foregroundStyle(theme.game.gold)
                }
            }
            Text(style.blurb)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(Style.passes) { pass in
                    let length = TimePass.durationText(pass.duration)
                    priceButton(label: length, gems: pass.gems, compact: true) {
                        Purchase(title: "\(style.title) (\(Style.kind.title.lowercased())), \(length)", gems: pass.gems) {
                            shop.buy(style, pass: pass)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Pieces

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.gameDisplay(16))
            .foregroundStyle(theme.primaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .accessibilityAddTraits(.isHeader)
    }

    private func itemHeader(icon: String, title: String, blurb: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            MenuIcon(icon, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.gameDisplay(20))
                    .foregroundStyle(theme.primaryText)
                Text(blurb)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// A price key. Greyed out with the gems missing, or with `lockedNote` when it can't be bought yet.
    private func priceButton(
        label: String?,
        gems price: Int,
        lockedNote: String? = nil,
        compact: Bool = false,
        purchase: @escaping () -> Purchase
    ) -> some View {
        let affordable = gems >= price
        let enabled = affordable && lockedNote == nil
        let note = lockedNote ?? (affordable ? nil : "Need \(price - gems) more")
        return Button {
            Haptics.ui()
            confirming = purchase()
        } label: {
            VStack(spacing: 4) {
                if let label {
                    Text(label)
                        .font(.gameLabel(14))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                HStack(spacing: 4) {
                    MenuIcon("home-gem", size: 19)
                    Text("\(price)")
                        .font(.gameDisplay(compact ? 16 : 18))
                        .monospacedDigit()
                }
                if let note {
                    HStack(spacing: 3) {
                        if lockedNote != nil { MenuIcon("lock", size: 14) }
                        Text(note)
                    }
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(enabled ? MenuInk.text : Color(hex: 0x4F566B))
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: compact ? 52 : 62)
        }
        .buttonStyle(GameKeyStyle(
            fill: enabled ? theme.game.accent : theme.game.keyOff,
            edge: enabled ? theme.game.accentEdge : Color(hex: 0xA9B4C8),
            radius: 14
        ))
        .disabled(!enabled)
        .accessibilityLabel("\(label ?? "Buy") for \(price) gems")
        .accessibilityHint(note ?? "")
    }
}

/// Icon, name and what Auto Burst does. `count` adds the saves on the right.
struct AutoBurstInfo: View {
    @Environment(\.appTheme) private var theme

    var count: Int?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            MenuIcon("burst", size: 44)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Auto Burst")
                        .font(.gameDisplay(18))
                        .foregroundStyle(theme.primaryText)
                    Spacer(minLength: 0)
                    if let count {
                        Text("×\(count)")
                            .font(.gameLabel(13))
                            .monospacedDigit()
                            .foregroundStyle(theme.game.gold)
                    }
                }
                Text("When the ball would die and Burst is full, Burst fires by itself. Each time uses a save, or buy an hour: one save in every run, or unlimited.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A look's colors on a little bar.
struct LookSwatch: View {
    let colors: (fill: UInt32, edge: UInt32)
    var width: CGFloat = 60

    var body: some View {
        MenuBox(fill: Color(hex: colors.fill), edge: Color(hex: colors.edge), radius: 7.5, depth: 3, shine: 0)
            .frame(width: width, height: 15)
            .accessibilityHidden(true)
    }
}

extension LookStyle {
    var swatch: (fill: UInt32, edge: UInt32) {
        switch (Self.kind, rawValue) {
        case (.burst, "classic"): (0xFF7A1F, 0xC24E00)
        case (.burst, "fireworks"): (0xE0389A, 0x8A1459)
        case (.burst, "gemShatter"): (0x9B4DFF, 0x5A1FB0)
        case (.burst, "lightning"): (0x4AA8FF, 0x1466D8)
        case (.landing, "dust"): (0xD8C9B0, 0xA8946F)
        case (.landing, "ripple"): (0x4FD0E8, 0x17839B)
        case (.landing, "stars"): (0xFFD62E, 0xB87700)
        case (.bar, "classic"): (0x4A4560, 0x2A2540)
        case (.bar, "neon"): (0x2BE0CC, 0x0E9C8E)
        case (.bar, "wood"): (0xB5753C, 0x8A5426)
        case (.bar, "ice"): (0xBFEFFF, 0x8FD0EA)
        case (.bar, "candy"): (0xFF8CC6, 0xD94F95)
        default: (0x40B6ED, 0x157FB6)
        }
    }
}
