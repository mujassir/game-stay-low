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
                    if shop.autoBurstSaves > 0 {
                        autoBurstCard
                    } else {
                        emptyItems
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 420)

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

    private var autoBurstCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            AutoBurstInfo(count: shop.autoBurstSaves)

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

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.gameLabel(13))
            .textCase(.uppercase)
            .foregroundStyle(theme.mutedText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}
