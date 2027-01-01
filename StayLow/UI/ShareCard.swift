import SwiftUI

/// The picture that goes with a shared score or win: the player, the result, staylow.io and the
/// stores. Android: ui/ShareCard.kt, the same places. Never another player.
struct ShareCard {
    enum Result {
        case score(Int, level: Int, rings: Int, isNewBest: Bool)
        case win(MatchMode)
    }

    static let size = CGSize(width: 1080, height: 1350)

    /// Nil when nobody chose one.
    let name: String?
    let avatar: String?
    let result: Result

    init(name: String, avatar: String?, result: Result) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = name.isEmpty || (avatar == nil && PlayerName.isStandIn(name)) ? nil : name
        self.avatar = avatar
        self.result = result
    }

    var text: String {
        switch result {
        case let .score(score, level, _, isNewBest): return ShareText.score(score, level: level, isNewBest: isNewBest)
        case let .win(mode): return ShareText.win(mode)
        }
    }

    @MainActor func picture() -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(card: self).environment(\.appTheme, .menuDay))
        renderer.scale = 1
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// This player's result: its picture with its text. Just the text if the picture can't be made.
    @MainActor static func share(_ result: Result) {
        guard let host = GameCenterManager.shared.topViewController(), !(host is UIActivityViewController) else { return }
        let profile = PlayerProfile.shared
        let card = ShareCard(
            name: NearbyMatch.shared.displayName, avatar: profile.needsProfile ? nil : profile.me?.avatar, result: result
        )
        var items: [Any] = [card.text]
        if let picture = card.picture() { items.insert(picture, at: 0) }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // Save Image needs the photos permission, which Stay Low doesn't ask for.
        sheet.excludedActivityTypes = [.saveToCameraRoll, .assignToContact]
        // iPad shows it as a popover, which needs a place.
        sheet.popoverPresentationController?.sourceView = host.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.maxY - 80, width: 1, height: 1)
        host.present(sheet, animated: true)
    }
}

/// Everything has its place on 1080 × 1350.
struct ShareCardView: View {
    let card: ShareCard

    private let ink = Color(hex: 0x1B1440)
    private let muted = Color(hex: 0x5A5578)
    private let tile = Color(hex: 0xE6F0FA)
    private let middle = ShareCard.size.width / 2
    /// Inside the panel.
    private let room: CGFloat = 740

    var body: some View {
        ZStack {
            scene
            RaisedTitle(text: "Stay Low", size: 74, tint: .blue).position(x: middle, y: 92)
            RoundedRectangle(cornerRadius: 60).fill(Color(hex: 0xCFE0EE)).frame(width: 840, height: 790).position(x: middle, y: 657)
            RoundedRectangle(cornerRadius: 60).fill(.white).frame(width: 840, height: 790).position(x: middle, y: 645)
            if let name = card.name { face(name) }
            result
            line(isScore ? "Can you beat it?" : "Play me!", y: 974, font: .gameLabel(40), color: Color(hex: 0x23853A))
            line("staylow.io", y: 1124, font: .gameDisplay(56), color: ink)
            HStack(spacing: 26) {
                store("share-app-store", "App Store")
                store("share-google-play", "Google Play")
            }
            .position(x: middle, y: 1212)
        }
        .frame(width: ShareCard.size.width, height: ShareCard.size.height)
        .clipped()
    }

    private var isScore: Bool {
        if case .score = card.result { return true }
        return false
    }

    // MARK: - Around the panel

    private var scene: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x58B9F7), location: 0), .init(color: Color(hex: 0xBFEAFF), location: 0.7),
                    .init(color: Color(hex: 0xD8F4FF), location: 1)
                ],
                startPoint: .top, endPoint: .bottom
            )
            bar(x: -60, y: 330, width: 250)
            bar(x: 900, y: 250, width: 260)
            bar(x: -70, y: 760, width: 160)
            bar(x: 985, y: 700, width: 200)
            Circle()
                .fill(RadialGradient(
                    stops: [
                        .init(color: Color(hex: 0xFFC27A), location: 0), .init(color: Color(hex: 0xFF8C1F), location: 0.55),
                        .init(color: Color(hex: 0xC95E08), location: 1)
                    ],
                    center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 44
                ))
                .frame(width: 56, height: 56)
                .position(x: 988, y: 222)
            saw.fill(Color(hex: 0xAAB2C0))
            saw.stroke(Color(hex: 0x6D7686), lineWidth: 3)
        }
    }

    private func bar(x: CGFloat, y: CGFloat, width: CGFloat) -> some View {
        Capsule().fill(Color(hex: 0x31404A)).frame(width: width, height: 26).position(x: x + width / 2, y: y + 13)
    }

    private var saw: Path {
        Path { path in
            let bottom = ShareCard.size.height
            for tooth in 0..<28 {
                let x = CGFloat(tooth) * 40
                path.move(to: CGPoint(x: x - 10, y: bottom + 4))
                path.addLine(to: CGPoint(x: x + 4, y: bottom - 40))
                path.addLine(to: CGPoint(x: x + 30, y: bottom + 4))
                path.closeSubpath()
            }
        }
    }

    private func store(_ icon: String, _ name: String) -> some View {
        HStack(spacing: 14) {
            Image(icon).resizable().frame(width: 54, height: 54)
            Text(name).font(.gameLabel(32)).foregroundStyle(ink).fixedSize()
        }
        .padding(.leading, 16)
        .padding(.trailing, 28)
        .frame(height: 78)
        .background {
            RoundedRectangle(cornerRadius: 24).fill(Color(hex: 0xA9CFE6)).offset(y: 6)
            RoundedRectangle(cornerRadius: 24).fill(.white)
        }
    }

    // MARK: - In the panel

    private func face(_ name: String) -> some View {
        ZStack {
            Circle().fill(.white).frame(width: 180, height: 180)
            if PlayerAvatar.known(card.avatar) != nil {
                AvatarView(avatar: card.avatar, name: name, size: 160)
            } else {
                Circle().fill(tile).frame(width: 160, height: 160)
                Text(name.prefix(1).uppercased()).font(.gameLabel(76)).foregroundStyle(ink)
            }
        }
        .position(x: middle, y: 254)
    }

    /// The name, then the result, in the middle of the room there is.
    private var result: some View {
        let top: CGFloat = card.name == nil ? 280 : 352
        let nameHeight: CGFloat = card.name == nil ? 0 : 74
        let start = top + (940 - top - nameHeight - (isScore ? 457 : 423)) / 2
        let y = start + nameHeight
        return ZStack {
            if let name = card.name { line(name, y: start + 30, font: .gameLabel(46), color: ink) }
            switch card.result {
            case let .score(score, level, rings, isNewBest):
                RaisedTitle(text: isNewBest ? "New Best!" : "Game Over", size: 70, tint: isNewBest ? .gold : .red)
                    .position(x: middle, y: y + 45)
                line("SCORE", y: y + 132, font: .gameLabel(30), color: muted)
                line(score.formatted(), y: y + 234, font: .gameDisplay(150), color: ink)
                stat("LEVEL", level, x: 359, y: y + 395)
                stat("RINGS", rings, x: 721, y: y + 395)
            case let .win(mode):
                RaisedTitle(text: mode.isTeam ? "We Won!" : "I Won!", size: 96, tint: .gold).position(x: middle, y: y + 61)
                PlaceTrophy(place: 1, size: 200).position(x: middle, y: y + 245)
                line("\(mode.optionTitle) match", y: y + 395, font: .gameLabel(42), color: muted)
            }
        }
    }

    private func stat(_ title: String, _ value: Int, x: CGFloat, y: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.gameLabel(26)).foregroundStyle(muted)
            Text(value.formatted()).font(.gameDisplay(46)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.4)
        }
        .padding(.horizontal, 18)
        .frame(width: 338, height: 124)
        .background(tile, in: RoundedRectangle(cornerRadius: 28))
        .position(x: x, y: y)
    }

    private func line(_ text: String, y: CGFloat, font: Font, color: Color) -> some View {
        Text(text)
            .font(font)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .frame(width: room)
            .position(x: middle, y: y)
    }
}

/// A small link that opens the share sheet, for the end screens.
struct ShareLine: View {
    @Environment(\.appTheme) private var theme

    let title: String
    let result: ShareCard.Result

    var body: some View {
        Button {
            Haptics.ui()
            ShareCard.share(result)
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.gameLabel(14))
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 13, weight: .bold))
            }
            .foregroundStyle(theme.softText)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
