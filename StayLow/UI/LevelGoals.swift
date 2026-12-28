import SwiftUI

// The level journey's shared pieces: words that grow with the phone's text size, picture goals,
// the ring meter and hearts. Rules: 15 pt is the least for anything to read; an icon goes with each
// number; gold is stars and rings, purple gems, green done, red hearts and bosses.

private struct GameWords: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        // Up to a quarter larger: the panels have to fit on the smallest phones.
        content.font(.system(size: size * min(1.25, max(1, scale)), weight: weight))
    }
}

extension View {
    /// Text to read, 15 pt or more, following the phone's text size.
    func gameWords(_ size: CGFloat = 15, _ weight: Font.Weight = .heavy) -> some View {
        modifier(GameWords(size: max(15, size), weight: weight))
    }
}

/// A row of stars: earned, still to earn, or no longer possible.
struct StarRow: View {
    let count: Int
    var of: Int?
    var size: CGFloat = 20

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<(of ?? count), id: \.self) { i in
                MenuIcon(i < count ? "star" : "star-off", size: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// What one of a level's stars, or its boss reward, asks for or gives: a picture and a word.
struct LevelGoal: Identifiable, Equatable {
    enum Picture: Equatable {
        case icons([String])
        /// The saw, rising and falling.
        case saw
    }

    let id: String
    var stars = 0
    let picture: Picture
    let word: String
    /// One line, shown on a tap and read by VoiceOver.
    let meaning: String
    /// Earned before.
    var done = false

    static func stars(_ level: MapLevel, earned: Int) -> [LevelGoal] {
        let percent = StarRating.threeStarPercent(level: level.number)
        let more = level.starGoal.map { ", and \($0.short)" } ?? ""
        return [
            LevelGoal(id: "1", stars: 1, picture: .icons(["check"]), word: "Finish", meaning: "Reach the finish", done: earned >= 1),
            LevelGoal(id: "2", stars: 2, picture: .icons(["home-ring"]), word: "50%", meaning: "Collect half of the rings", done: earned >= 2),
            LevelGoal(
                id: "3", stars: 3, picture: .icons(["home-ring", "no-resume"]), word: "\(percent)%",
                meaning: "\(percent)% of the rings without a resume\(more)", done: earned >= 3
            )
        ]
    }

    static func boss(_ level: MapLevel, progress: MapProgress) -> [LevelGoal] {
        guard let boss = level.boss else { return [] }
        var goals = [LevelGoal(id: "loot", stars: 2, picture: .icons(["home-ring", "home-gem"]), word: "Loot ×2", meaning: "Double the rings and gems you collect")]
        if !progress.passed(level.number), !progress.bonusPaid.contains(level.number) {
            let gems = LevelMap.bonusGems(boss: boss)
            goals.append(LevelGoal(id: "bonus", stars: 3, picture: .icons(["home-gem"]), word: "+\(gems)", meaning: "\(gems) gems on your first pass"))
        }
        goals.append(LevelGoal(id: "saw", picture: .saw, word: "Saw waves", meaning: "The saw rises and falls in waves"))
        return goals
    }
}

/// A row of goals. A tap explains one.
struct GoalTiles: View {
    @Environment(\.appTheme) private var theme

    let goals: [LevelGoal]
    var isBoss = false
    @Binding var explained: LevelGoal?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(goals) { goal in
                Button {
                    Haptics.ui()
                    withAnimation(.easeOut(duration: 0.15)) { explained = explained == goal ? nil : goal }
                } label: {
                    tile(goal)
                }
                .buttonStyle(.plain)
                .accessibilityLabel((goal.stars == 0 ? "" : goal.stars == 1 ? "1 star: " : "\(goal.stars) stars: ") + goal.meaning + (goal.done ? ", done" : ""))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ goal: LevelGoal) -> some View {
        VStack(spacing: 5) {
            StarRow(count: goal.stars, size: 19)
                .frame(height: 19)
            picture(goal)
                .frame(height: 38)
            Text(goal.word)
                .gameWords(16)
                .foregroundStyle(theme.game.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            shape.fill(fill(goal))
                .overlay { shape.strokeBorder(explained == goal ? theme.game.sky : .clear, lineWidth: 2.5) }
        }
        .contentShape(Rectangle())
    }

    private func fill(_ goal: LevelGoal) -> Color {
        if goal.done { return Color(hex: theme.isLight ? 0xDDF5D8 : 0x24603A) }
        if isBoss { return Color(hex: theme.isLight ? 0xFFE6E4 : 0x5A2A55) }
        return theme.secondaryStrongFill
    }

    @ViewBuilder
    private func picture(_ goal: LevelGoal) -> some View {
        switch goal.picture {
        case .icons(let names):
            HStack(spacing: 3) {
                ForEach(names, id: \.self) { MenuIcon($0, size: names.count > 1 ? 31 : 37) }
            }
        case .saw:
            RisingSaw()
        }
    }
}

/// A bit of the saw that rises and falls, as in a boss level.
private struct RisingSaw: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false
    private static let picture = SawStyle.stripImage(width: 66, height: 30)

    var body: some View {
        Image(uiImage: Self.picture)
            .offset(y: up || reduceMotion ? 6 : 17)
            .frame(width: 60, height: 38, alignment: .bottom)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { up = true }
            }
            .accessibilityHidden(true)
    }
}

/// The extra goal of some levels' third star, with its picture.
struct ExtraGoalRow: View {
    @Environment(\.appTheme) private var theme
    let goal: StarGoal
    var done = false

    var body: some View {
        HStack(spacing: 9) {
            StarRow(count: 3, size: 17)
            MenuIcon(goal.icon, size: 27)
            Text(goal.short.capitalizedFirst)
                .gameWords()
                .foregroundStyle(theme.game.text)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(done ? Color(hex: theme.isLight ? 0xDDF5D8 : 0x24603A) : theme.secondaryStrongFill)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("3 stars also need \(goal.text)")
    }
}

extension StarGoal {
    var icon: String {
        switch self {
        case .combos, .lowCombo, .combosOf: return "combo"
        case .fullBars: return "home-ring"
        case .landOn, .stayLow: return "landing"
        }
    }
}

extension StarRating.Missing {
    var icon: String {
        switch self {
        case .rings: return "home-ring"
        case .noResume: return "no-resume"
        case .noBurst: return "burst"
        case .goal(let goal): return goal.icon
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// How much of the rings came in, with a star at each share that earns one.
struct RingMeter: View {
    @Environment(\.appTheme) private var theme

    let level: Int
    let share: Double
    /// 0 to 1 while it fills.
    var filled: CGFloat = 1

    private static let height: CGFloat = 28
    /// Rounded down, so it never claims a star's share that wasn't reached.
    private var percent: Int { Int(share * 100 + 1e-6) }

    var body: some View {
        let shown = CGFloat(min(1, max(0, share))) * filled
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                Capsule().fill(theme.secondaryStrongFill)
                    .frame(height: Self.height)
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xFFE06A), Color(hex: 0xFFC51D)], startPoint: .top, endPoint: .bottom))
                    .frame(width: max(Self.height, geo.size.width * shown), height: Self.height)
                HStack(spacing: 5) {
                    MenuIcon("home-ring", size: 20)
                        .background { Circle().fill(.white).padding(-1.5) }
                    Text("\(percent)%")
                        .font(.gameLabel(16))
                        .monospacedDigit()
                        .foregroundStyle(share > 0.28 ? MenuInk.text : theme.game.text)
                }
                .padding(.leading, 6)
                .frame(height: Self.height)
                mark(StarRating.twoStarShare, stars: 2, width: geo.size.width)
                mark(StarRating.threeStarShare(level: level), stars: 3, width: geo.size.width)
            }
        }
        .frame(height: Self.height + 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rings \(percent) percent")
    }

    private func mark(_ at: Double, stars: Int, width: CGFloat) -> some View {
        let reached = share >= at - 1e-9
        return VStack(spacing: 0) {
            MenuIcon(reached ? "star" : "star-off", size: 20)
            Rectangle()
                .fill(MenuInk.text.opacity(0.35))
                .frame(width: 2, height: Self.height)
        }
        .frame(width: 20)
        .offset(x: width * CGFloat(at) - 10)
    }
}

/// Five hearts, and the time to the next. `losing` empties the last one lost as it appears.
struct HeartsRow: View {
    @ObservedObject private var store = HeartsStore.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var size: CGFloat = 30
    var losing = false
    @State private var lost = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let hearts = store.hearts.settled(now: context.date)
            let next = hearts.nextHeart(now: context.date)
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(0..<Hearts.max, id: \.self) { i in
                        let going = losing && !reduceMotion && i == hearts.count
                        ZStack {
                            MenuIcon(i < hearts.count ? "heart" : "heart-off", size: size)
                            if going {
                                MenuIcon("heart", size: size)
                                    .scaleEffect(lost ? 1.7 : 1)
                                    .opacity(lost ? 0 : 1)
                            }
                        }
                    }
                }
                if let next {
                    Label(countdown(to: next, now: context.date), systemImage: "clock.fill")
                        .gameWords()
                        .monospacedDigit()
                        .foregroundStyle(theme.game.softText)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(next.map { "\(hearts.count) of \(Hearts.max) hearts left, next in \(countdown(to: $0, now: context.date))" }
                                ?? "\(hearts.count) of \(Hearts.max) hearts left")
        }
        .task {
            try? await Task.sleep(for: .milliseconds(1100))
            withAnimation(.easeOut(duration: 0.5)) { lost = true }
        }
    }
}
