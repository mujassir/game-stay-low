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

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Shop")

            BankPills(rings: leaderboard.totalRings, gems: gems)

            if gems < cheapest {
                Button {
                    Haptics.ui()
                    onForge()
                } label: {
                    Label("Get gems in the Forge", systemImage: "flame.fill")
                        .font(.gameLabel(13))
                        .foregroundStyle(theme.game.flame)
                }
                .buttonStyle(.plain)
            }

            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    sectionTitle("Power")
                    autoBurstCard
                    headStartCard
                    doubleSpeedCard
                    ForEach(Doubler.allCases) { doubler in
                        doublerCard(doubler)
                    }

                    sectionTitle("Looks")
                        .padding(.top, 8)
                    lookCard(BurstStyle.self)
                    lookCard(LandingStyle.self)
                    lookCard(BarStyle.self)
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 560)

            MenuButton(title: "Back") {
                Haptics.ui()
                onBack()
            }
        }
        .padding(.vertical, 16)
        .alert(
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
        .padding(14)
        .background { GameCard() }
    }

    private var headStartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            itemHeader(
                icon: "forward.fill",
                tint: theme.game.accentInk,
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
        .padding(14)
        .background { GameCard() }
    }

    private var doubleSpeedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            itemHeader(
                icon: "hare.fill",
                tint: theme.game.accentInk,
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
        .padding(14)
        .background { GameCard() }
    }

    private func doublerCard(_ doubler: Doubler) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            itemHeader(
                icon: doubler == .rings ? "circle.circle.fill" : "diamond.fill",
                tint: doubler == .rings ? theme.game.gold : theme.game.gem,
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
        .padding(14)
        .background { GameCard() }
    }

    // MARK: - Looks

    /// Each style is sold for a time; buying while it runs adds the time on.
    private func lookCard<Style: LookStyle>(_ type: Style.Type) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Style.kind.title)
                .font(.gameDisplay(16))
                .foregroundStyle(theme.primaryText)
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(Style.allCases).filter { !$0.isClassic }) { style in
                        lookRow(style, now: context.date)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GameCard() }
    }

    private func lookRow<Style: LookStyle>(_ style: Style, now: Date) -> some View {
        let left = shop.remaining(style, now: now)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(style.title)
                    .font(.gameLabel(14))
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
            .font(.gameLabel(13))
            .textCase(.uppercase)
            .foregroundStyle(theme.mutedText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    private func itemHeader(icon: String, tint: Color, title: String, blurb: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(tint)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.gameDisplay(18))
                    .foregroundStyle(theme.primaryText)
                Text(blurb)
                    .font(.system(size: 13, weight: .medium))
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
                        .font(.gameLabel(13))
                        .textCase(.uppercase)
                }
                HStack(spacing: 4) {
                    GemStyle.Icon(size: 16)
                    Text("\(price)")
                        .font(.gameDisplay(compact ? 16 : 18))
                        .monospacedDigit()
                }
                if !compact || note != nil {
                    Text(note ?? " ")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(theme.primaryText)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: compact ? 48 : 76)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(theme.appearanceIdleFill)
            }
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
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
            BurstShape()
                .fill(Color(red: 1.0, green: 0.62, blue: 0.08))
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)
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
