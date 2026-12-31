import SwiftUI
import UIKit

// How to Play: a guidebook of short chapters where every picture moves, Learn by playing on the real
// play screen (LessonOverlay), and the bars found so far. Design: Docs/how-to-play.md.

struct TutorialView: View {
    /// Which page is open. Kept by the parent, so a lesson comes back to its chapter.
    indirect enum Page: Equatable {
        /// The first launch: what the game is, then the lesson.
        case welcome
        case chapters
        case chapter(HowToChapter)
        case bars
        /// Two thumbs or One thumb, before a lesson that teaches rolling. The lesson comes back to `back`.
        case controls(steps: [LessonStep], back: Page)
    }

    /// Where a chapter's key leads.
    enum Place { case map, friends, forge }

    @Binding var page: Page
    let onLearn: ([LessonStep]) -> Void
    let onOpen: (Place) -> Void
    /// Skip on the first launch, and Back from the chapters.
    let onClose: () -> Void

    @State private var demo: PowerUpDemo?

    private func go(_ next: Page) {
        withAnimation(.easeInOut(duration: 0.22)) { page = next }
    }

    /// Lessons that start with how to roll ask for the controls first.
    private func learn(_ steps: [LessonStep]) {
        if steps.contains(.roll) { go(.controls(steps: steps, back: page)) } else { onLearn(steps) }
    }

    var body: some View {
        ZStack {
            GameBackdrop()
                .ignoresSafeArea()

            Group {
                switch page {
                case .welcome:
                    WelcomePage(onLearn: { learn(LessonProgress.everything) }, onSkip: onClose)
                case .chapters:
                    ChaptersPage(onOpen: { go(.chapter($0)) }, onBars: { go(.bars) }, onLearn: { learn(LessonProgress.everything) }, onBack: onClose)
                case .chapter(let chapter):
                    ChapterPage(
                        chapter: chapter,
                        onChapter: { go(.chapter($0)) },
                        onBars: { go(.bars) },
                        onWatch: { chosen in withAnimation(.easeInOut(duration: 0.25)) { demo = chosen } },
                        onLearn: learn, onOpen: onOpen,
                        onBack: { go(.chapters) }
                    )
                    .id(chapter)
                case .bars:
                    BarsPage { go(.chapters) }
                case .controls(let steps, let back):
                    ControlsPage(
                        isFirst: back == .welcome, onPick: { onLearn(steps) }, onSkip: onClose,
                        onBack: { go(back) }
                    )
                }
            }
            .transition(.opacity)
            .accessibilityHidden(demo != nil)

            if let demo {
                PowerUpDemoView(demo: demo) {
                    withAnimation(.easeInOut(duration: 0.25)) { self.demo = nil }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
    }
}

// MARK: - First launch

private struct WelcomePage: View {
    @Environment(\.appTheme) private var theme
    let onLearn: () -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                SkipKey(action: onSkip)
            }
            .padding(.top, 8)

            Spacer(minLength: 8)
            GameTitle(text: "Stay Low", size: 40, tint: .green)
            Spacer(minLength: 12)
            PictureCard {
                LessonClipView(.drop, .tooHigh, .tooLow)
            } words: {
                VStack(spacing: 8) {
                    Text("Bars carry you up. Drop back down.")
                        .font(.gameDisplay(19))
                        .foregroundStyle(theme.game.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("Don’t touch the red line at the top or the saw at the bottom.")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(theme.game.softText)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            }
            Spacer(minLength: 12)
            MenuButton(title: "Learn by Playing", style: .primary, size: 22) {
                Haptics.ui()
                onLearn()
            }
            .padding(.bottom, 14)
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 16)
    }
}

/// Both ways to steer, each acting itself out. A tap picks one and starts the lesson with it.
private struct ControlsPage: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject private var settings = AppSettings.shared
    let isFirst: Bool
    let onPick: () -> Void
    let onSkip: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Controls", tint: .sky, onBack: onBack) {
                if isFirst { SkipKey(action: onSkip) }
            }
            .padding(.top, 8)
            .padding(.bottom, 12)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    Text("How do you want to play?")
                        .font(.gameDisplay(18))
                        .foregroundStyle(theme.game.text)
                    ForEach(ControlStyle.allCases) { card($0) }
                    Text("You can change it any time in Settings.")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.game.softText)
                }
                .multilineTextAlignment(.center)
                .padding(.top, 6)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 16)
    }

    private func card(_ style: ControlStyle) -> some View {
        let text = style == .slide ? "Slide it. The ball follows." : "Hold the left or right side of the screen."
        // A new player hasn't picked yet.
        let isPicked = !isFirst && settings.controlStyle == style
        return Button {
            Haptics.ui()
            settings.controlStyle = style
            onPick()
        } label: {
            PictureCard {
                LessonClipView([.roll], controls: style)
            } words: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(style.title).font(.gameDisplay(18)).foregroundStyle(theme.game.text)
                        Text(text).font(.system(size: 15, weight: .medium)).foregroundStyle(theme.game.softText)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 28, weight: .black))
                        .foregroundStyle(theme.game.accentInk)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isPicked { MenuIcon("check", size: 30).offset(x: 5, y: -6) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(style.title). \(text)")
        .accessibilityHint("Starts the lesson.")
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }
}

/// Two thumbs or One thumb, the same choice as in Settings.
private struct ControlsPicker: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ControlStyle.allCases) { style in
                Button {
                    Haptics.ui()
                    settings.controlStyle = style
                } label: {
                    GameChip(text: style.title, selected: settings.controlStyle == style)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(settings.controlStyle == style ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Controls")
    }
}

struct SkipKey: View {
    @Environment(\.appTheme) private var theme
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            Text("Skip")
                .font(.gameLabel(15))
                .foregroundStyle(theme.game.onKey)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
        }
        .buttonStyle(GameKeyStyle(fill: theme.game.key, edge: theme.game.keyEdge, radius: 15, depth: 5))
    }
}

/// A picture over its words, on one outlined card.
private struct PictureCard<Picture: View, Words: View>: View {
    @Environment(\.appTheme) private var theme
    var padding: CGFloat = 14
    @ViewBuilder let picture: () -> Picture
    @ViewBuilder let words: () -> Words

    var body: some View {
        VStack(spacing: 0) {
            picture()
            Rectangle().fill(theme.cardRim).frame(height: MenuInk.width)
            words().padding(padding)
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
        .padding(MenuInk.width)
        .background { GameCard(radius: 19) }
        .padding(.bottom, 5)
    }
}

// MARK: - The chapters

private struct ChaptersPage: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject private var store = HowToPlayStore.shared
    @ObservedObject private var map = MapProgressStore.shared

    let onOpen: (HowToChapter) -> Void
    let onBars: () -> Void
    let onLearn: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "How to Play", tint: .gold, onBack: onBack) {
                CountPill(text: "\(store.count) of \(HowToLesson.allCases.count)", label: "\(store.count) of \(HowToLesson.allCases.count) cards seen", showsRing: true)
            }
            .padding(.top, 8)
            .padding(.bottom, 12)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    WideCard(title: "Learn by playing", text: "The real game, one step at a time.", clips: [.learnCard]) { onLearn() }

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                        ForEach(HowToChapter.allCases) { chapter in
                            ChapterCard(chapter: chapter, store: store) { onOpen(chapter) }
                        }
                    }

                    let found = HowToBar.all.filter { $0.isFound(atLevel: map.progress.currentLevel) }.count
                    WideCard(title: "Bars", text: "\(found) of \(HowToBar.all.count) found on the map.", clips: [.barsCard]) { onBars() }
                }
                .padding(.bottom, 16)
            }

            MenuButton(title: store.next.map { "Next: \($0.title)" } ?? "Play the Lesson", style: .primary, size: 22) {
                Haptics.ui()
                if let next = store.next { onOpen(next) } else { onLearn() }
            }
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 16)
    }
}

private struct CountPill: View {
    @Environment(\.appTheme) private var theme
    let text: String
    let label: String
    var showsRing = false

    var body: some View {
        HStack(spacing: 7) {
            if showsRing { MenuIcon("home-ring", size: 20) }
            Text(text)
                .font(.gameLabel(16))
                .monospacedDigit()
                .foregroundStyle(theme.game.text)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 36)
        .background { Capsule().fill(theme.isLight ? .white : Color(hex: 0x1B1440)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

private struct ChapterCard: View {
    @Environment(\.appTheme) private var theme
    let chapter: HowToChapter
    @ObservedObject var store: HowToPlayStore
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            PictureCard(padding: 10) {
                if chapter == .rings {
                    ForgePicture(isSmall: true).aspectRatio(1.7, contentMode: .fit)
                } else {
                    LessonClipView(chapter.card)
                }
            } words: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(chapter.title)
                        .font(.gameDisplay(16))
                        .foregroundStyle(theme.game.text)
                    Text(chapter.summary)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.game.softText)
                    HStack(spacing: 5) {
                        ForEach(chapter.lessons) { SeenDot(isOn: store.hasSeen($0), size: 13) }
                    }
                    .padding(.top, 3)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .overlay(alignment: .topTrailing) {
                if store.isDone(chapter) {
                    MenuIcon("check", size: 30).offset(x: 5, y: -6)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(chapter.title). \(chapter.summary)")
        .accessibilityValue("\(chapter.lessons.filter(store.hasSeen).count) of \(chapter.lessons.count) seen")
        .accessibilityAddTraits(.isButton)
    }
}

/// A ring once it's done.
private struct SeenDot: View {
    let isOn: Bool
    let size: CGFloat

    var body: some View {
        Circle().fill(isOn ? Color(hex: 0xFFC71F) : .white)
            .overlay { Circle().strokeBorder(Color(hex: isOn ? 0xD9950F : 0xA9B4CC), lineWidth: size * 0.16) }
            .frame(width: size, height: size)
    }
}

private struct WideCard: View {
    @Environment(\.appTheme) private var theme
    let title: String
    let text: String
    let clips: [LessonClip]
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.ui()
            action()
        } label: {
            HStack(spacing: 0) {
                LessonClipView(clips).frame(width: 140)
                Rectangle().fill(theme.cardRim).frame(width: MenuInk.width)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.gameDisplay(16)).foregroundStyle(theme.game.text)
                    Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.game.softText)
                }
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(theme.game.softText)
                    .padding(.trailing, 14)
            }
            .fixedSize(horizontal: false, vertical: true)
            .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
            .padding(MenuInk.width)
            .background { GameCard(radius: 19) }
            .padding(.bottom, 5)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(text)")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - One chapter

private struct ChapterPage: View {
    @Environment(\.appTheme) private var theme
    let chapter: HowToChapter
    let onChapter: (HowToChapter) -> Void
    let onBars: () -> Void
    let onWatch: (PowerUpDemo) -> Void
    let onLearn: ([LessonStep]) -> Void
    let onOpen: (TutorialView.Place) -> Void
    let onBack: () -> Void

    private var tint: TitleTint {
        switch chapter {
        case .basics: return .sky
        case .score, .rings: return .gold
        case .powerUps: return .fire
        case .levels: return .green
        case .friends: return .orange
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: chapter.title, tint: tint, onBack: onBack)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .padding(.horizontal, 16)
            tabs

            ScrollView(showsIndicators: false) {
                // Lazy, so only the pictures on screen play, and a card counts as seen once it's there.
                LazyVStack(spacing: 12) {
                    if chapter == .friends {
                        LessonCard(lesson: .together)
                        ModesCard()
                    } else {
                        ForEach(chapter.lessons) { lesson in
                            LessonCard(lesson: lesson, onWatch: lesson.demo.map { demo in { onWatch(demo) } }, onBars: lesson == .bars ? onBars : nil)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            MenuButton(title: keyTitle, style: .primary, size: 22) {
                Haptics.ui()
                switch chapter {
                case .basics, .score, .powerUps: onLearn(chapter.steps)
                case .levels: onOpen(.map)
                case .friends: onOpen(.friends)
                case .rings: onOpen(.forge)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 14)
            .padding(.horizontal, 16)
        }
        .frame(maxWidth: 420)
    }

    private var keyTitle: String {
        switch chapter {
        case .basics, .score: return "Try It"
        case .powerUps: return "Try Burst"
        case .levels: return "Open the Map"
        case .friends: return "Play with Friends"
        case .rings: return "Open the Forge"
        }
    }

    private var tabs: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(HowToChapter.allCases) { other in
                        Button {
                            Haptics.ui()
                            onChapter(other)
                        } label: {
                            GameChip(text: other.title, selected: other == chapter, size: 14, height: 40)
                                .fixedSize()
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(other == chapter ? .isSelected : [])
                        .id(other)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onAppear { reader.scrollTo(chapter, anchor: .center) }
        }
    }
}

/// Counts a card as seen after a moment on screen.
private struct MarksSeen: ViewModifier {
    let lessons: [HowToLesson]

    func body(content: Content) -> some View {
        content.task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            lessons.forEach(HowToPlayStore.shared.markSeen)
        }
    }
}

private struct LessonCard: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject private var settings = AppSettings.shared
    let lesson: HowToLesson
    var onWatch: (() -> Void)?
    var onBars: (() -> Void)?

    private var action: (() -> Void)? { onWatch ?? onBars }

    var body: some View {
        if let action {
            Button {
                Haptics.ui()
                action()
            } label: { card }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint(onWatch != nil ? "Plays a longer demo." : "Opens the bars.")
                .accessibilityAddTraits(.isButton)
        } else {
            card.accessibilityElement(children: lesson == .roll ? .contain : .combine)
        }
    }

    private var card: some View {
        PictureCard {
            switch lesson {
            case .stars: StarsPicture()
            case .hearts: HeartsPicture()
            case .forge: ForgePicture().aspectRatio(2, contentMode: .fit)
            default: LessonClipView(lesson.clips)
            }
        } words: {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lesson.title)
                        .font(.gameDisplay(18))
                        .foregroundStyle(theme.game.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(lesson.text(slides: settings.controlStyle == .slide))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.game.softText)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if action != nil {
                    Image(systemName: onWatch != nil ? "play.circle.fill" : "chevron.right")
                        .font(.system(size: onWatch != nil ? 28 : 17, weight: .black))
                        .foregroundStyle(theme.game.accentInk)
                }
            }
            if lesson == .roll {
                // The picture and the words above follow it.
                ControlsPicker().padding(.top, 8)
            }
        }
        .modifier(MarksSeen(lessons: [lesson]))
    }
}

/// Survive, Sprint and Tag Team, each with an icon that acts it out.
private struct ModesCard: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            ForEach([HowToLesson.survive, .sprint, .tagTeam]) { lesson in
                if lesson != .survive { Rectangle().fill(theme.divider).frame(height: 1.5) }
                HStack(spacing: 14) {
                    ModeIcon(lesson: lesson)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(lesson.title).font(.gameDisplay(16)).foregroundStyle(theme.game.text)
                        Text(lesson.text()).font(.system(size: 14, weight: .medium)).foregroundStyle(theme.game.softText)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background { GameCard(radius: 19) }
        .padding(.bottom, 5)
        .modifier(MarksSeen(lessons: [.survive, .sprint, .tagTeam]))
    }
}

/// 0 to 1 over and over, at the pace of `Graphics`; `still` with Reduce Motion on.
private struct Looping<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.graphics) private var graphics
    let seconds: Double
    let still: Double
    @ViewBuilder let content: (Double) -> Content

    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: graphics.pictureInterval, paused: reduceMotion)) { timeline in
            let share = (timeline.date.timeIntervalSince(start) / seconds).truncatingRemainder(dividingBy: 1)
            content(reduceMotion ? still : max(0, share))
        }
        .accessibilityHidden(true)
    }
}

/// `time` from `start` to `end` as 0 to 1, eased.
private func ease(_ time: Double, _ start: Double, _ end: Double) -> Double {
    let share = min(1, max(0, (time - start) / (end - start)))
    return share * share * (3 - 2 * share)
}

/// Up past its size and back, as something lands: 0 before `at`, 1 after.
private func popped(_ time: Double, at: Double) -> Double {
    let share = min(1, max(0, (time - at) / 0.07))
    return share == 0 ? 0 : share + 0.45 * sin(share * .pi)
}

private struct ModeIcon: View {
    let lesson: HowToLesson

    var body: some View {
        Looping(seconds: lesson == .sprint ? 4 : 2.4, still: 0.6) { time in
            switch lesson {
            case .sprint:
                // The hand goes round.
                ZStack {
                    Circle().fill(.white).overlay { Circle().strokeBorder(Color(hex: 0x1C5FC4), lineWidth: 3) }.frame(width: 34, height: 34)
                    Circle().trim(from: 0, to: time).stroke(Color(hex: 0x5AB8F5), lineWidth: 6).rotationEffect(.degrees(-90)).frame(width: 19, height: 19)
                    Capsule().fill(MenuInk.line).frame(width: 3, height: 13).offset(y: -5).rotationEffect(.degrees(time * 360))
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: 0x1C5FC4)).frame(width: 10, height: 4).offset(y: -20)
                }
            case .tagTeam:
                // Fills with the partner's rings, then beats.
                let fill = ease(time, 0.05, 0.65)
                Image(systemName: "heart.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Color(hex: 0xF2B8BE))
                    .overlay {
                        Image(systemName: "heart.fill").font(.system(size: 30)).foregroundStyle(Color(hex: 0xF0384A))
                            .mask(alignment: .bottom) { Rectangle().frame(height: 34 * fill) }
                    }
                    .overlay { Image(systemName: "heart").font(.system(size: 30, weight: .semibold)).foregroundStyle(Color(hex: 0xB3202F)) }
                    .scaleEffect(1 + 0.18 * max(0, sin((time - 0.65) / 0.35 * 2 * .pi)) * (time > 0.65 ? 1 : 0))
            default:
                MenuIcon("crown", size: 28)
                    .rotationEffect(.degrees(7 * sin(time * 2 * .pi)))
                    .offset(y: -2 * abs(sin(time * 2 * .pi)))
            }
        }
        .frame(width: 54, height: 54)
        .background { MenuBox(fill: color, edge: color, radius: 15, depth: 0, shine: 0) }
    }

    private var color: Color {
        switch lesson {
        case .sprint: return Color(hex: 0xD6F0FF)
        case .tagTeam: return Color(hex: 0xFFD9DD)
        default: return Color(hex: 0xFFEFB3)
        }
    }
}

// MARK: - Pictures that aren't play

/// The sky behind a picture.
private struct PictureSky: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0xA9E6FF), Color(hex: 0xDDF6FF)], startPoint: .top, endPoint: .bottom)
    }
}

/// The stars come in one by one, each with what it takes.
private struct StarsPicture: View {
    private static let rows = ["Finish the level", "Collect half the rings", "60 to 75%, no resume"]

    var body: some View {
        Looping(seconds: 5, still: 0.8) { time in
            VStack(alignment: .leading, spacing: 9) {
                ForEach(0..<3, id: \.self) { row in
                    let at = 0.06 + 0.24 * Double(row)
                    HStack(spacing: 5) {
                        ForEach(0..<3, id: \.self) { place in
                            ZStack {
                                MenuIcon("star-off", size: 27)
                                if place <= row {
                                    let pop = popped(time, at: at + 0.045 * Double(place))
                                    MenuIcon("star", size: 27).scaleEffect(pop).opacity(pop > 0 ? 1 : 0)
                                }
                            }
                        }
                        Text(Self.rows[row])
                            .font(.gameLabel(14))
                            .foregroundStyle(MenuInk.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.leading, 6)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(1 - ease(time, 0.95, 1) * 0.6)
        }
        .background { PictureSky() }
        .accessibilityElement()
        .accessibilityLabel("One star: finish the level. Two: collect half the rings. Three: 60 to 75 percent, with no resume.")
    }
}

/// A try takes a heart, and the clock brings it back.
private struct HeartsPicture: View {
    var body: some View {
        Looping(seconds: 5, still: 0.3) { time in
            let isLost = time > 0.12 && time < 0.8
            let refill = ease(time, 0.25, 0.8)
            HStack(spacing: 12) {
                ForEach(0..<Hearts.max, id: \.self) { place in
                    let isLast = place == Hearts.max - 1
                    let pop = isLast && time >= 0.8 ? popped(time, at: 0.8) : 1
                    ZStack {
                        Image(systemName: "heart.fill").foregroundStyle(Color(hex: 0xF6C9CE))
                        if !isLast || !isLost {
                            Image(systemName: "heart.fill").foregroundStyle(Color(hex: 0xF0384A)).scaleEffect(max(0.01, pop))
                        }
                        Image(systemName: "heart").fontWeight(.semibold).foregroundStyle(Color(hex: 0xB3202F))
                    }
                    .font(.system(size: 31))
                    .overlay(alignment: .bottom) {
                        if isLast, isLost {
                            Text("\(max(1, Int((20 * (1 - refill)).rounded(.up)))) min")
                                .font(.gameLabel(11))
                                .monospacedDigit()
                                .foregroundStyle(MenuInk.text)
                                .fixedSize()
                                .offset(y: 17)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 96)
        }
        .background { PictureSky() }
    }
}

/// Rings go into the fire and gems come out.
private struct ForgePicture: View {
    var isSmall = false

    var body: some View {
        GeometryReader { geo in
            let scale = isSmall ? 0.62 : 1
            let middle = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.56)
            Looping(seconds: 3.2, still: 0.75) { time in
                ZStack {
                    PictureSky()
                    MenuIcon("flame", size: 74 * scale)
                        .scaleEffect(x: 1 + 0.05 * sin(time * 8 * .pi), y: 1 + 0.09 * sin(time * 6 * .pi) + 0.2 * max(0, 1 - abs(time - 0.56) * 14), anchor: .bottom)
                        .position(middle)
                    ForEach(0..<5, id: \.self) { i in
                        let share = ease(time, 0.04 + 0.07 * Double(i), 0.28 + 0.07 * Double(i))
                        MenuIcon("home-ring", size: 26 * scale)
                            .scaleEffect(1 - 0.5 * share)
                            .position(
                                x: 26 * scale + (middle.x - 26 * scale) * share,
                                y: middle.y - 14 * scale - sin(share * .pi) * 34 * scale
                            )
                            .opacity(share > 0 && share < 1 ? 1 : 0)
                    }
                    let out = ease(time, 0.56, 0.74)
                    MenuIcon("home-gem", size: 36 * scale)
                        .scaleEffect(0.4 + 0.6 * out)
                        .position(
                            x: middle.x + (geo.size.width - 40 * scale - middle.x) * out,
                            y: middle.y - 10 * scale - sin(out * .pi) * 30 * scale
                        )
                        .opacity(out > 0 ? 1 - ease(time, 0.94, 1) : 0)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

// MARK: - The bars

private struct BarsPage: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject private var map = MapProgressStore.shared
    let onBack: () -> Void

    @State private var chosen = HowToBar.all[0]

    private func isFound(_ bar: HowToBar) -> Bool { bar.isFound(atLevel: map.progress.currentLevel) }

    var body: some View {
        let found = HowToBar.all.filter(isFound).count
        VStack(spacing: 0) {
            PageHeader(title: "Bars", tint: .sky, onBack: onBack) {
                CountPill(text: "\(found) of \(HowToBar.all.count)", label: "\(found) of \(HowToBar.all.count) bars found")
            }
            .padding(.top, 8)
            .padding(.bottom, 12)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(HowToBar.all) { bar in cell(bar) }
                    }
                    PictureCard {
                        LessonClipView(.bar(chosen.hurdle)).id(chosen.id)
                    } words: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(chosen.title).font(.gameDisplay(18)).foregroundStyle(theme.game.text)
                            Text(chosen.text).font(.system(size: 15, weight: .medium)).foregroundStyle(theme.game.softText)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                }
                .padding(.bottom, 16)
            }
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 16)
        .onAppear {
            // The newest one first.
            chosen = HowToBar.all.last(where: isFound) ?? chosen
        }
    }

    @ViewBuilder
    private func cell(_ bar: HowToBar) -> some View {
        if isFound(bar) {
            let isChosen = bar == chosen
            Button {
                Haptics.ui()
                withAnimation(.easeOut(duration: 0.15)) { chosen = bar }
            } label: {
                VStack(spacing: 2) {
                    LessonClipView(.smallBar(bar.hurdle))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    Text(bar.name).font(.gameDisplay(13)).foregroundStyle(theme.game.text)
                    Text("Zone \(bar.zone)").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.game.softText)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(7)
                .frame(maxWidth: .infinity)
                .background { GameCard(radius: 16, outline: isChosen ? Color(hex: 0xF7B500) : .clear) }
                .padding(.bottom, 5)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(bar.title), Zone \(bar.zone)")
            .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        } else {
            VStack(spacing: 2) {
                ZStack {
                    LessonClipView(.smallBar(nil), isPaused: true).hidden()
                    Capsule().fill(Color(hex: 0xA9B4CC))
                        .overlay { Capsule().strokeBorder(MenuInk.rim, lineWidth: 2) }
                        .frame(width: 58, height: 14)
                }
                Text("???").font(.gameDisplay(13)).foregroundStyle(theme.game.softText)
                HStack(spacing: 4) {
                    MenuIcon("lock", size: 12)
                    Text("Zone \(bar.zone)").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.game.softText)
                }
            }
            .padding(7)
            .frame(maxWidth: .infinity)
            .background { MenuBox(fill: theme.game.keyOff, edge: theme.game.keyEdge, radius: 18, depth: 5, shine: 0).padding(.bottom, -5) }
            .padding(.bottom, 5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Not found yet. Zone \(bar.zone)")
        }
    }
}

#Preview {
    TutorialView(page: .constant(.chapters), onLearn: { _ in }, onOpen: { _ in }, onClose: {})
        .environment(\.appTheme, .menuDay)
}
