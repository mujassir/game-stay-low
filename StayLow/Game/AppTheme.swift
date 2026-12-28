import SwiftUI
import SpriteKit

struct AppTheme {
    let isLight: Bool
    /// The menus' look: Home's place with ink outlines. The level map and the play screen don't have it.
    var isOutlined = false

    var canvas: Color
    var primaryText: Color
    var secondaryText: Color
    var mutedText: Color
    var dimText: Color
    var softText: Color
    var panelFill: Color
    var panelStroke: Color
    var gameOverPanelFill: Color
    var divider: Color
    var primaryButtonFill: Color
    var primaryButtonText: Color
    var secondaryButtonText: Color
    var secondaryStrongFill: Color
    var controlLabel: Color
    var controlTint: Color
    var appearanceSelectedFill: Color
    var appearanceSelectedText: Color
    var appearanceIdleFill: Color
    var appearanceIdleText: Color
    var leaderboardTop: Color
    var materialScheme: ColorScheme
    var panelShadow: Color

    static let dark = AppTheme(
        isLight: false,
        canvas: .black,
        primaryText: Color(red: 1.000, green: 1.000, blue: 1.000),
        secondaryText: Color(red: 0.894, green: 0.878, blue: 1.000),
        mutedText: Color(red: 0.635, green: 0.608, blue: 0.816),
        dimText: Color(red: 0.549, green: 0.522, blue: 0.741),
        softText: Color(red: 0.765, green: 0.741, blue: 0.910),
        panelFill: Color(red: 0.075, green: 0.059, blue: 0.180),
        panelStroke: Color(red: 0.239, green: 0.208, blue: 0.467),
        gameOverPanelFill: Color(red: 0.075, green: 0.059, blue: 0.180),
        divider: Color(red: 0.090, green: 0.075, blue: 0.184),
        primaryButtonFill: Color(red: 0.549, green: 1.000, blue: 0.149),
        primaryButtonText: Color(red: 0.063, green: 0.133, blue: 0.039),
        secondaryButtonText: Color(red: 1.000, green: 1.000, blue: 1.000),
        secondaryStrongFill: Color(red: 0.227, green: 0.196, blue: 0.439),
        controlLabel: Color(red: 1.000, green: 1.000, blue: 1.000),
        controlTint: Color(red: 0.373, green: 0.769, blue: 0.102),
        appearanceSelectedFill: Color(red: 0.549, green: 1.000, blue: 0.149),
        appearanceSelectedText: Color(red: 0.063, green: 0.133, blue: 0.039),
        appearanceIdleFill: Color(red: 0.165, green: 0.141, blue: 0.349),
        appearanceIdleText: Color(red: 0.765, green: 0.741, blue: 0.910),
        leaderboardTop: Color(red: 1.000, green: 0.839, blue: 0.180),
        materialScheme: .dark,
        panelShadow: .black.opacity(0.55)
    )

    static let light = AppTheme(
        isLight: true,
        canvas: Color(red: 0.96, green: 0.96, blue: 0.94),
        primaryText: Color(red: 0.106, green: 0.078, blue: 0.251),
        secondaryText: Color(red: 0.173, green: 0.141, blue: 0.341),
        mutedText: Color(red: 0.392, green: 0.361, blue: 0.549),
        dimText: Color(red: 0.420, green: 0.388, blue: 0.573),
        softText: Color(red: 0.267, green: 0.231, blue: 0.439),
        panelFill: Color(red: 0.949, green: 0.941, blue: 0.984),
        panelStroke: Color(red: 0.776, green: 0.749, blue: 0.902),
        gameOverPanelFill: Color(red: 0.949, green: 0.941, blue: 0.984),
        divider: Color(red: 0.875, green: 0.855, blue: 0.953),
        primaryButtonFill: Color(red: 0.482, green: 0.878, blue: 0.118),
        primaryButtonText: Color(red: 0.063, green: 0.133, blue: 0.039),
        secondaryButtonText: Color(red: 0.106, green: 0.078, blue: 0.251),
        secondaryStrongFill: Color(red: 0.910, green: 0.894, blue: 0.969),
        controlLabel: Color(red: 0.106, green: 0.078, blue: 0.251),
        controlTint: Color(red: 0.310, green: 0.682, blue: 0.063),
        appearanceSelectedFill: Color(red: 0.482, green: 0.878, blue: 0.118),
        appearanceSelectedText: Color(red: 0.063, green: 0.133, blue: 0.039),
        appearanceIdleFill: Color(red: 0.875, green: 0.855, blue: 0.953),
        appearanceIdleText: Color(red: 0.267, green: 0.231, blue: 0.439),
        leaderboardTop: Color(red: 0.580, green: 0.376, blue: 0.000),
        materialScheme: .light,
        panelShadow: .black.opacity(0.18)
    )

    static let menuDay: AppTheme = {
        var theme = AppTheme.light
        let ink = Color(hex: 0x1B1440), muted = Color(hex: 0x4F4A6B)
        theme.isOutlined = true
        theme.primaryText = ink
        theme.secondaryText = Color(hex: 0x3A3456)
        theme.mutedText = muted
        theme.dimText = muted
        theme.softText = Color(hex: 0x3A3456)
        theme.panelFill = .white
        theme.panelStroke = Color(hex: 0xB9CBDD)
        theme.gameOverPanelFill = .white
        theme.divider = Color(hex: 0xDCE6F2)
        theme.primaryButtonFill = Color(hex: 0xFFD21F)
        theme.primaryButtonText = ink
        theme.secondaryButtonText = ink
        theme.secondaryStrongFill = Color(hex: 0xE6F1FA)
        theme.controlLabel = ink
        theme.controlTint = Color(hex: 0x3E8F1C)
        theme.appearanceSelectedFill = Color(hex: 0xFFD21F)
        theme.appearanceSelectedText = ink
        theme.appearanceIdleFill = Color(hex: 0xE6F1FA)
        theme.appearanceIdleText = ink
        return theme
    }()

    static let menuNight: AppTheme = {
        var theme = AppTheme.dark
        let ink = Color(hex: 0x1B1440), muted = Color(hex: 0xC9D0F5)
        theme.isOutlined = true
        theme.secondaryText = Color(hex: 0xE4E8FF)
        theme.mutedText = muted
        theme.dimText = muted
        theme.softText = Color(hex: 0xE4E8FF)
        theme.panelFill = Color(hex: 0x26317D)
        theme.panelStroke = Color(hex: 0x3D4A9E)
        theme.gameOverPanelFill = Color(hex: 0x26317D)
        theme.divider = Color(hex: 0x3D4A9E)
        theme.primaryButtonFill = Color(hex: 0xFFD21F)
        theme.primaryButtonText = ink
        theme.secondaryButtonText = ink
        theme.secondaryStrongFill = Color(hex: 0x1B2464)
        theme.controlTint = Color(hex: 0x7FDB4B)
        theme.appearanceSelectedFill = Color(hex: 0xFFD21F)
        theme.appearanceSelectedText = ink
        theme.appearanceIdleFill = Color(hex: 0x1B2464)
        theme.appearanceIdleText = .white
        return theme
    }()

    static func menu(_ time: HomeTime) -> AppTheme { time == .day ? .menuDay : .menuNight }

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
    let popupStroke: SKColor
    let ring: SKColor

    static let dark = PlayfieldTheme(
        background: .black,
        ink: SKColor(red: 0.957, green: 0.957, blue: 0.941, alpha: 1),
        green: SKColor(red: 0.35, green: 0.85, blue: 0.45, alpha: 1),
        danger: SKColor(red: 0.706, green: 0.196, blue: 0.196, alpha: 1),
        popupStroke: .black,
        ring: SKColor(red: 1.0, green: 0.84, blue: 0.18, alpha: 1)
    )

    static let light = PlayfieldTheme(
        background: SKColor(red: 0.96, green: 0.96, blue: 0.94, alpha: 1),
        ink: SKColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 1),
        green: SKColor(red: 0.18, green: 0.62, blue: 0.32, alpha: 1),
        danger: SKColor(red: 0.78, green: 0.18, blue: 0.18, alpha: 1),
        popupStroke: .white,
        ring: SKColor(red: 0.92, green: 0.68, blue: 0.08, alpha: 1)
    )

    static func resolve(isLight: Bool) -> PlayfieldTheme {
        isLight ? .light : .dark
    }
}
