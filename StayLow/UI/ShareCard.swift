import SwiftUI

/// What goes with a shared score or win: the player, the result, staylow.io and the stores. A score is a
/// moving picture (`ScoreCard`), a win a still one. Android: ui/ShareCard.kt, the same places. Never another player.
struct ShareCard {
    enum Result {
        /// `bars` were cleared in this run; `rank` is the season's, now.
        case score(Int, bars: Int, rank: SeasonRank, isNewBest: Bool)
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
        case let .score(score, bars, _, isNewBest): return ShareText.score(score, bars: bars, isNewBest: isNewBest)
        case let .win(mode): return ShareText.win(mode)
        }
    }

    /// A GIF's file for a score, a picture for a win.
    @MainActor func picture() async -> Any? {
        switch result {
        case let .score(score, bars, rank, isNewBest):
            guard let card = ScoreCard(name: name, avatar: avatar, score: score, bars: bars, rank: rank, isNewBest: isNewBest) else { return nil }
            return await Task.detached(priority: .userInitiated) { () -> URL? in
                guard let gif = card.gif() else { return nil }
                // One file, replaced each time. Apps read it while they send it.
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("stay-low.gif")
                do { try gif.write(to: file, options: .atomic) } catch { return nil }
                return file
            }.value
        case let .win(mode):
            return Self.image(WinCardView(name: name, avatar: avatar, mode: mode), scale: 1, isOpaque: true)
        }
    }

    @MainActor static func image(_ content: some View, scale: CGFloat, isOpaque: Bool) -> UIImage? {
        let renderer = ImageRenderer(content: content.frame(width: size.width, height: size.height).clipped().environment(\.appTheme, .menuDay))
        renderer.scale = scale
        renderer.isOpaque = isOpaque
        return renderer.uiImage
    }

    /// This player's result: its picture with its text. Just the text if the picture can't be made.
    /// Nothing if the task was cancelled meanwhile.
    @MainActor static func share(_ result: Result) async {
        let profile = PlayerProfile.shared
        let card = ShareCard(
            name: NearbyMatch.shared.displayName, avatar: profile.needsProfile ? nil : profile.me?.avatar, result: result
        )
        var items: [Any] = [card.text]
        if let picture = await card.picture() { items.insert(picture, at: 0) }
        guard !Task.isCancelled,
              let host = GameCenterManager.shared.topViewController(), !(host is UIActivityViewController) else { return }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // Save Image needs the photos permission, which Stay Low doesn't ask for.
        sheet.excludedActivityTypes = [.saveToCameraRoll, .assignToContact]
        // iPad shows it as a popover, which needs a place.
        sheet.popoverPresentationController?.sourceView = host.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.maxY - 80, width: 1, height: 1)
        host.present(sheet, animated: true)
    }
}

// MARK: - Pieces of both cards

/// The avatar, or the name's first letter, with a white edge around its `size`.
struct ShareFace: View {
    let name: String
    let avatar: String?
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(.white).frame(width: size * 1.125, height: size * 1.125)
            if PlayerAvatar.known(avatar) != nil {
                AvatarView(avatar: avatar, name: name, size: size)
            } else {
                Circle().fill(Color(hex: 0xE6F0FA)).frame(width: size, height: size)
                Text(name.prefix(1).uppercased()).font(.gameLabel(size * 0.475)).foregroundStyle(Color(hex: 0x1B1440))
            }
        }
    }
}

struct ShareStores: View {
    var body: some View {
        HStack(spacing: 26) {
            store("share-app-store", "App Store")
            store("share-google-play", "Google Play")
        }
    }

    private func store(_ icon: String, _ name: String) -> some View {
        HStack(spacing: 14) {
            Image(icon).resizable().frame(width: 54, height: 54)
            Text(name).font(.gameLabel(32)).foregroundStyle(Color(hex: 0x1B1440)).fixedSize()
        }
        .padding(.leading, 16)
        .padding(.trailing, 28)
        .frame(height: 78)
        .background {
            RoundedRectangle(cornerRadius: 24).fill(Color(hex: 0xA9CFE6)).offset(y: 6)
            RoundedRectangle(cornerRadius: 24).fill(.white)
        }
    }
}

// MARK: - A win

/// Everything has its place on 1080 × 1350.
struct WinCardView: View {
    let name: String?
    let avatar: String?
    let mode: MatchMode

    private let ink = Color(hex: 0x1B1440)
    private let middle = ShareCard.size.width / 2
    /// Inside the panel.
    private let room: CGFloat = 740

    var body: some View {
        ZStack {
            scene
            RaisedTitle(text: "Stay Low", size: 74, tint: .blue).position(x: middle, y: 92)
            RoundedRectangle(cornerRadius: 60).fill(Color(hex: 0xCFE0EE)).frame(width: 840, height: 790).position(x: middle, y: 657)
            RoundedRectangle(cornerRadius: 60).fill(.white).frame(width: 840, height: 790).position(x: middle, y: 645)
            if let name { ShareFace(name: name, avatar: avatar, size: 160).position(x: middle, y: 254) }
            result
            line("Play me!", y: 974, font: .gameLabel(40), color: Color(hex: 0x23853A))
            line("staylow.io", y: 1124, font: .gameDisplay(56), color: ink)
            ShareStores().position(x: middle, y: 1212)
        }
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

    // MARK: - In the panel

    /// The name, then the result, in the middle of the room there is.
    private var result: some View {
        let top: CGFloat = name == nil ? 280 : 352
        let nameHeight: CGFloat = name == nil ? 0 : 74
        let start = top + (940 - top - nameHeight - 423) / 2
        let y = start + nameHeight
        return ZStack {
            if let name { line(name, y: start + 30, font: .gameLabel(46), color: ink) }
            RaisedTitle(text: mode.isTeam ? "We Won!" : "I Won!", size: 96, tint: .gold).position(x: middle, y: y + 61)
            PlaceTrophy(place: 1, size: 200).position(x: middle, y: y + 245)
            line("\(mode.optionTitle) match", y: y + 395, font: .gameLabel(42), color: Color(hex: 0x5A5578))
        }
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

    /// A score's picture moves, so it takes a moment to make.
    @State private var making: Task<Void, Never>?

    var body: some View {
        Button {
            guard making == nil else { return }
            Haptics.ui()
            making = Task {
                await ShareCard.share(result)
                making = nil
            }
        } label: {
            HStack(spacing: 6) {
                Text(making == nil ? title : "Making your picture…")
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
        // Play Again was quicker: no share sheet over the new run.
        .onDisappear {
            making?.cancel()
            making = nil
        }
    }
}
