import UIKit

/// iPad layout. Two scales, both 1 on iPhone, so nothing changes there:
/// - the HUD scale: the in-run HUD, buttons and thumb strip grow with the screen's width;
/// - the world scale: ball, bars and saw are sized so the playfield above the strip is
///   `fieldHeight` game points tall, as on iPhone.
enum GameLayout {
    static let isPad = UIDevice.current.userInterfaceIdiom == .pad

    /// The phone width the game was designed on.
    static let designWidth: CGFloat = 390

    /// Playfield height in game points on iPad, about the same as on iPhone.
    static let fieldHeight: CGFloat = 700

    /// One thumb strip height above the safe area, in HUD points: 112 on iPhone, half that on
    /// iPad, where the scaled-up strip would otherwise take too much of the screen.
    static let thumbStripHeight: CGFloat = isPad ? 56 : 112

    /// Shortest screen, in HUD points, that a wide iPad window (landscape or Stage Manager)
    /// may scale the HUD down to. Portrait iPads stay above it, so there the width alone decides.
    static let minimumHeight: CGFloat = 500

    /// Screen points per HUD point: the screen's width over the design width on iPad, 1 on iPhone.
    static func hudScale(for screen: CGSize) -> CGFloat {
        guard isPad, screen.width > 0, screen.height > 0 else { return 1 }
        return max(1, min(screen.width / designWidth, screen.height / minimumHeight))
    }

    /// Home screen and Game Over panel on iPad: as large as fits the screen (about 1.6 on a
    /// 13-inch iPad). 1 on iPhone.
    static func menuScale(for screen: CGSize) -> CGFloat {
        guard isPad, screen.width > 0, screen.height > 0 else { return 1 }
        return max(1, min(screen.width / 640, screen.height / 860))
    }

    /// Screen points per game point: on iPad, so the playfield between the top of the screen
    /// and the thumb strip is `fieldHeight` game points tall. 1 on iPhone.
    static func worldScale(for screen: CGSize, safeAreaBottom: CGFloat) -> CGFloat {
        guard isPad, screen.width > 0, screen.height > 0 else { return 1 }
        let strip = thumbStripHeight * hudScale(for: screen) + safeAreaBottom
        return max(1, (screen.height - strip) / fieldHeight)
    }
}
