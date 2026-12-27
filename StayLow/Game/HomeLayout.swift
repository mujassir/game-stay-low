import Foundation

/// Where everything on Home goes. The edges and the bottom row keep their size on every screen and
/// the center grows. Values are Home's own points: `scale` screen points each.
struct HomeLayout: Equatable {
    static let margin: CGFloat = 14
    static let settingsKey: CGFloat = 46
    static let sideKey: CGFloat = 56
    static let bottomKey: CGFloat = 74
    static let playHeight: CGFloat = 86
    /// A side key with its lip and name.
    static let sideHeight: CGFloat = sideKey + 25
    /// "Play with Friends", with its lip and the space down to Play.
    static let friendsHeight: CGFloat = 58
    static let friendsRow: CGFloat = friendsHeight + 26
    static let titleHeight: CGFloat = 152
    static let bestHeight: CGFloat = 20

    /// iPad draws Home larger; the smallest screens draw it a little smaller.
    let scale: CGFloat
    /// The whole screen, safe areas included.
    let width: CGFloat
    let height: CGFloat
    /// The keys and pills stay within this width, centered on an iPad.
    let menu: ClosedRange<CGFloat>

    let barTop: CGFloat
    let titleTop: CGFloat
    let titleScale: CGFloat
    let bestTop: CGFloat
    /// Under the title, or the best score.
    let headerBottom: CGFloat
    let sideTop: CGFloat
    let sideGap: CGFloat
    let friendsTop: CGFloat
    /// Narrower on narrow phones, to keep its distance from Map and Arcade.
    let playWidth: CGFloat
    let bottomTop: CGFloat

    init(screen: CGSize, safeTop: CGFloat, safeBottom: CGFloat, menuScale: CGFloat, showsBest: Bool) {
        let fit = min(1, screen.width / menuScale / 360, (screen.height - safeTop - safeBottom) / menuScale / 664)
        scale = max(0.1, menuScale * fit)
        width = screen.width / scale
        height = screen.height / scale
        let menuWidth = min(width, 560)
        menu = (width - menuWidth) / 2...(width + menuWidth) / 2

        let top = max(safeTop / scale, 12)
        let bottom = safeBottom / scale
        barTop = top + 3
        bottomTop = height - bottom - 132
        friendsTop = bottomTop - Self.friendsRow
        let best = showsBest ? 6 + Self.bestHeight : 0
        let sides = 3 * Self.sideHeight
        // Short screens shrink the title first, then the space around it.
        titleScale = min(1, max(0.62, (friendsTop - barTop - 53 - best - sides - 24) / Self.titleHeight))
        titleTop = barTop + 53 + 15 * (titleScale - 0.62) / 0.38
        let titleBottom = titleTop + Self.titleHeight * titleScale
        bestTop = titleBottom + 6
        headerBottom = showsBest ? bestTop + Self.bestHeight : titleBottom

        playWidth = min(178, menuWidth - 2 * Self.margin - 2 * Self.bottomKey - 24)
        let free = friendsTop - headerBottom - sides
        sideGap = min(22, max(4, (free - 30) / 4))
        sideTop = headerBottom + max(0, free - 2 * sideGap) * 0.4
    }

    /// The game's lane, between the side keys.
    var lane: ClosedRange<CGFloat> {
        let edge = menu.lowerBound + Self.margin + Self.sideKey + 14
        let half = min(150, width / 2 - edge)
        return width / 2 - half...width / 2 + half
    }

    /// Bars fade out past these, so nothing crosses the title or Play with Friends.
    var gameTop: CGFloat { headerBottom + 16 }
    var gameBottom: CGFloat { friendsTop - 14 }

    /// Where the ball rolls off a bar.
    var gameTarget: CGFloat { gameTop + (gameBottom - gameTop) * 0.264 }
}

/// Home shows day or night by the player's own clock, wherever they are.
enum HomeTime: Equatable {
    case day, night

    /// Night is from 7 PM to 6 AM.
    init(at date: Date, calendar: Calendar = .current) {
        self = (6..<19).contains(calendar.component(.hour, from: date)) ? .day : .night
    }
}
