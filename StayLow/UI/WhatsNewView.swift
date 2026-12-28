import SwiftUI

/// What's New panel: a few items for one release and a single Continue button.
/// Shown once after an update on Home, and from Settings.
struct WhatsNewView: View {
    @Environment(\.appTheme) private var theme

    let release: WhatsNew.Release
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                GameTitle(text: "What's New", size: 32, tint: .blue)
                Text("Version \(release.version)")
                    .font(.gameLabel(12))
                    .tracking(0.3)
                    .textCase(.uppercase)
                    .foregroundStyle(theme.mutedText)
            }

            Text(release.headline)
                .font(.system(size: 15, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.softText)
                .fixedSize(horizontal: false, vertical: true)

            // Scrolls only when the items don't fit, so Continue always stays on screen.
            ViewThatFits(in: .vertical) {
                rows
                ScrollView { rows }
                    .scrollIndicators(.visible)
            }

            MenuButton(title: "Continue", style: .primary) {
                Haptics.ui()
                onContinue()
            }
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(release.items) { item in
                row(item)
            }
        }
        .padding(.vertical, 2)
    }

    private func row(_ item: WhatsNew.Item) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(theme.game.onAccent)
                .frame(width: 40, height: 40)
                .background {
                    MenuBox(fill: theme.game.accent, edge: theme.game.accentEdge, radius: 13, depth: 3)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.gameDisplay(15))
                    .foregroundStyle(theme.game.text)
                Text(item.detail)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.game.softText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.secondaryStrongFill) }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    WhatsNewView(release: WhatsNew.releases[0], onContinue: {})
        .padding(28)
        .environment(\.appTheme, .dark)
}
