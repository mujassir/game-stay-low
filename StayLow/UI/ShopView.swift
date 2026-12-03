import SwiftUI

/// Spends gems. Only sells: what the player owns is in Inventory.
struct ShopView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var leaderboard: LocalLeaderboard

    let onForge: () -> Void
    let onBack: () -> Void

    /// Pack waiting for the player to confirm.
    @State private var confirming: ShopStore.AutoBurstPack?

    private var gems: Int { leaderboard.totalGems }

    var body: some View {
        VStack(spacing: 16) {
            GameTitle(text: "Shop")

            BankPills(rings: leaderboard.totalRings, gems: gems)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    sectionTitle("Power")

                    VStack(alignment: .leading, spacing: 12) {
                        AutoBurstInfo()

                        HStack(spacing: 8) {
                            ForEach(ShopStore.autoBurstPacks) { pack in
                                packButton(pack)
                            }
                        }

                        if let cheapest = ShopStore.autoBurstPacks.map(\.gems).min(), gems < cheapest {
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
                    }
                    .padding(14)
                    .background { GameCard() }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 520)

            MenuButton(title: "Back") {
                Haptics.ui()
                onBack()
            }
        }
        .padding(.vertical, 16)
        .alert(
            confirming.map { "Buy \($0.saves) Auto Burst saves?" } ?? "",
            isPresented: Binding(
                get: { confirming != nil },
                set: { if !$0 { confirming = nil } }
            ),
            presenting: confirming
        ) { pack in
            Button("Buy for \(pack.gems) gems") {
                if ShopStore.shared.buy(pack) {
                    Haptics.blast()
                }
                confirming = nil
            }
            Button("Cancel", role: .cancel) {
                confirming = nil
            }
        } message: { pack in
            Text("You have \(gems) gems. \(gems - pack.gems) left after buying. Find your saves in Inventory.")
        }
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

    private func packButton(_ pack: ShopStore.AutoBurstPack) -> some View {
        let affordable = gems >= pack.gems
        return Button {
            Haptics.ui()
            confirming = pack
        } label: {
            VStack(spacing: 4) {
                Text("\(pack.saves) saves")
                    .font(.gameLabel(13))
                    .textCase(.uppercase)
                HStack(spacing: 4) {
                    GemStyle.Icon(size: 16)
                    Text("\(pack.gems)")
                        .font(.gameDisplay(18))
                        .monospacedDigit()
                }
                Text(affordable ? " " : "Need \(pack.gems - gems) more")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
            }
            .foregroundStyle(theme.primaryText)
            .frame(maxWidth: .infinity, minHeight: 76)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(theme.appearanceIdleFill)
            }
            .opacity(affordable ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!affordable)
        .accessibilityLabel("\(pack.saves) saves for \(pack.gems) gems")
        .accessibilityHint(affordable ? "" : "Needs \(pack.gems - gems) more gems")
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
                Text("When the ball would die and Burst is full, Burst fires by itself. Uses one save each time it fires.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
