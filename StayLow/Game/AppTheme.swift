import SwiftUI
import SpriteKit

struct AppTheme {
    let isLight: Bool

    var canvas: Color
    var primaryText: Color
    var secondaryText: Color
    var mutedText: Color
    var dimText: Color
    var softText: Color
    var hudLevel: Color
    var hudScore: Color
    var pauseIcon: Color
    var countdown: Color
    var countdownShadow: Color
    var scrimTitle: Color
    var scrimModal: Color
    var panelFill: Color
    var panelStroke: Color
    var gameOverPanelFill: Color
    var divider: Color
    var primaryButtonFill: Color
    var primaryButtonText: Color
    var secondaryButtonText: Color
    var secondaryStrongFill: Color
    var secondaryStroke: Color
    var secondaryStrongStroke: Color
    var controlLabel: Color
    var controlTint: Color
    var appearanceSelectedFill: Color
    var appearanceSelectedText: Color
    var appearanceIdleFill: Color
    var appearanceIdleText: Color
    var appearanceIdleStroke: Color
    var leaderboardTop: Color
    var materialScheme: ColorScheme
    var panelShadow: Color

    static let dark = AppTheme(
        isLight: false,
        canvas: .black,
        primaryText: .white,
        secondaryText: Color(white: 0.88),
        mutedText: Color(white: 0.55),
        dimText: Color(white: 0.42),
        softText: Color(white: 0.72),
        hudLevel: Color(white: 0.72),
        hudScore: Color(white: 0.42),
        pauseIcon: Color(white: 0.85),
        countdown: Color(white: 0.94),
        countdownShadow: .black.opacity(0.6),
        scrimTitle: Color.black.opacity(0.62),
        scrimModal: Color.black.opacity(0.82),
        panelFill: Color(white: 0.08).opacity(0.94),
        panelStroke: Color(white: 0.28),
        gameOverPanelFill: Color(white: 0.07).opacity(0.96),
        divider: Color(white: 0.18),
        primaryButtonFill: Color(white: 0.96),
        primaryButtonText: .black,
        secondaryButtonText: Color(white: 0.96),
        secondaryStrongFill: Color.white.opacity(0.10),
        secondaryStroke: Color(white: 0.35),
        secondaryStrongStroke: Color(white: 0.72),
        controlLabel: Color(white: 0.85),
        controlTint: Color(white: 0.85),
        appearanceSelectedFill: Color(white: 0.96),
        appearanceSelectedText: .black,
        appearanceIdleFill: Color.white.opacity(0.10),
        appearanceIdleText: Color(white: 0.85),
        appearanceIdleStroke: Color(white: 0.35),
        leaderboardTop: .white,
        materialScheme: .dark,
        panelShadow: .black.opacity(0.55)
    )

    static let light = AppTheme(
        isLight: true,
        canvas: Color(red: 0.96, green: 0.96, blue: 0.94),
        primaryText: Color(white: 0.08),
        secondaryText: Color(white: 0.18),
        mutedText: Color(white: 0.42),
        dimText: Color(white: 0.48),
        softText: Color(white: 0.28),
        hudLevel: Color(white: 0.28),
        hudScore: Color(white: 0.45),
        pauseIcon: Color(white: 0.18),
        countdown: Color(white: 0.10),
        countdownShadow: .white.opacity(0.55),
        scrimTitle: Color.white.opacity(0.72),
        scrimModal: Color.white.opacity(0.88),
        panelFill: Color.white.opacity(0.96),
        panelStroke: Color(white: 0.78),
        gameOverPanelFill: Color.white.opacity(0.97),
        divider: Color(white: 0.82),
        primaryButtonFill: Color(white: 0.10),
        primaryButtonText: .white,
        secondaryButtonText: Color(white: 0.12),
        secondaryStrongFill: Color.black.opacity(0.06),
        secondaryStroke: Color(white: 0.55),
        secondaryStrongStroke: Color(white: 0.28),
        controlLabel: Color(white: 0.18),
        controlTint: Color(white: 0.22),
        appearanceSelectedFill: Color(white: 0.10),
        appearanceSelectedText: .white,
        appearanceIdleFill: Color.black.opacity(0.05),
        appearanceIdleText: Color(white: 0.22),
        appearanceIdleStroke: Color(white: 0.70),
        leaderboardTop: Color(white: 0.08),
        materialScheme: .light,
        panelShadow: .black.opacity(0.18)
    )

    static func resolve(colorScheme: ColorScheme) -> AppTheme {
        colorScheme == .light ? .light : .dark
    }
}

private struct AppThemeKey: EnvironmentKey {
    static let defaultValue = AppTheme.dark
}

extension EnvironmentValues {
    var appTheme: AppTheme {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}

struct PlayfieldTheme {
    let background: SKColor
    let ink: SKColor
    let green: SKColor
    let danger: SKColor
    let ballHighlight: SKColor
    let popupStroke: SKColor
    let ring: SKColor

    static let dark = PlayfieldTheme(
        background: .black,
        ink: SKColor(red: 0.957, green: 0.957, blue: 0.941, alpha: 1),
        green: SKColor(red: 0.35, green: 0.85, blue: 0.45, alpha: 1),
        danger: SKColor(red: 0.706, green: 0.196, blue: 0.196, alpha: 1),
        ballHighlight: SKColor(white: 0, alpha: 0.2),
        popupStroke: .black,
        ring: SKColor(red: 1.0, green: 0.84, blue: 0.18, alpha: 1)
    )

    static let light = PlayfieldTheme(
        background: SKColor(red: 0.96, green: 0.96, blue: 0.94, alpha: 1),
        ink: SKColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 1),
        green: SKColor(red: 0.18, green: 0.62, blue: 0.32, alpha: 1),
        danger: SKColor(red: 0.78, green: 0.18, blue: 0.18, alpha: 1),
        ballHighlight: SKColor(white: 1, alpha: 0.28),
        popupStroke: .white,
        ring: SKColor(red: 0.92, green: 0.68, blue: 0.08, alpha: 1)
    )

    static func resolve(isLight: Bool) -> PlayfieldTheme {
        isLight ? .light : .dark
    }
}
