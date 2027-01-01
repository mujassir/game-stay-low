import Combine
import Foundation

/// The chapters of How to Play. Android: ui/HowToPlay.kt.
enum HowToChapter: String, CaseIterable, Identifiable {
    case basics, score, powerUps, levels, friends, rings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .basics: return "Basics"
        case .score: return "Score"
        case .powerUps: return "Power-ups"
        case .levels: return "Levels"
        case .friends: return "Friends"
        case .rings: return "Rings"
        }
    }

    var summary: String {
        switch self {
        case .basics: return "Roll, drop, stay low"
        case .score: return "Green zone, combos"
        case .powerUps: return "Burst, 2×, Magnet…"
        case .levels: return "Stars, hearts, bosses"
        case .friends: return "\(MatchMode.allCases.count) ways to play"
        case .rings: return "Gems and the Forge"
        }
    }

    var card: LessonClip {
        switch self {
        case .basics: return .basicsCard
        case .score: return .scoreCard
        case .powerUps: return .powerCard
        case .levels: return .levelsCard
        case .friends: return .friendsCard
        case .rings: return .scoreCard
        }
    }

    var lessons: [HowToLesson] { HowToLesson.allCases.filter { $0.chapter == self } }

    /// The steps of Learn by playing that go with it; none where there is nothing to try.
    var steps: [LessonStep] {
        switch self {
        case .basics: return [.drop, .stayLow]
        case .score: return [.landLow, .combo]
        case .powerUps: return [.burst]
        case .levels, .friends, .rings: return []
        }
    }
}

/// One card in a chapter: a moving picture and a line or two.
enum HowToLesson: String, CaseIterable, Identifiable {
    case roll, drop, stayLow
    case lowPaysDouble, combo, sweep
    case burst, double, magnet, slowdown
    case goldBar, stars, hearts, bosses, bars
    case together, survive, sprint, tagTeam
    case keepRings, forge, resume

    var id: String { rawValue }

    var chapter: HowToChapter {
        switch self {
        case .roll, .drop, .stayLow: return .basics
        case .lowPaysDouble, .combo, .sweep: return .score
        case .burst, .double, .magnet, .slowdown: return .powerUps
        case .goldBar, .stars, .hearts, .bosses, .bars: return .levels
        case .together, .survive, .sprint, .tagTeam: return .friends
        case .keepRings, .forge, .resume: return .rings
        }
    }

    var title: String {
        switch self {
        case .roll: return "Roll"
        case .drop: return "Drop"
        case .stayLow: return "Stay low"
        case .lowPaysDouble: return "Low pays double"
        case .combo: return "Fall past bars"
        case .sweep: return "Take the whole bar"
        case .burst: return "Burst"
        case .double: return "2×"
        case .magnet: return "Magnet"
        case .slowdown: return "Slowdown"
        case .goldBar: return "Reach the gold bar"
        case .stars: return "Stars"
        case .hearts: return "Hearts"
        case .bosses: return "Bosses"
        case .bars: return "Special bars"
        case .together: return "Same bars, everyone"
        case .survive: return "Survive"
        case .sprint: return "Sprint"
        case .tagTeam: return "Tag Team"
        case .keepRings: return "Rings are yours"
        case .forge: return "The Forge"
        case .resume: return "Resume"
        }
    }

    func text(slides: Bool = false) -> String {
        switch self {
        case .roll:
            return slides ? "Slide your thumb and the ball follows. It stops under it." : "Hold the left or right side of the screen. Let go to stop."
        case .drop: return "Roll off the edge of a bar to fall to a lower one."
        case .stayLow: return "Bars carry you up. Touch the red line or the saw and it’s over."
        case .lowPaysDouble: return "A landing is +100, or +200 in the lower half of the screen."
        case .combo: return "Skip 2 or more for a combo. It only counts if you land safely."
        case .sweep: return "Rings are +25 each. Take all 3 or 4 on a bar for +100 more."
        case .burst: return "Fill it with rings, then tap: every bar breaks and you drop to the bottom. It costs 50 rings, then 100, then 150."
        case .double: return "Bars rise twice as fast and points double, until you get near the top. Unlock it in the Shop."
        case .magnet: return "Pulls in every ring above the ball for 10 seconds."
        case .slowdown: return "Slows the bars for 10 seconds. Get low while it lasts."
        case .goldBar: return "Clear the bars, then land on the gold finish bar."
        case .stars: return "Skipped rings count half."
        case .hearts: return "From Zone 2, a try at a new level costs one. One comes back every 20 minutes."
        case .bosses: return "Every 5th level from 25. The saw rises in waves."
        case .bars: return "Each zone brings a new kind of bar."
        case .together: return "You all fall through the same bars and see each other’s ball."
        case .survive: return "Last one standing wins. 3 kinds."
        case .sprint: return "Best in 60 or 120 seconds, or first to the goal."
        case .tagTeam: return "Your partner is down? Collect rings to bring them back."
        case .keepRings: return "Every ring you touch goes to your bank, even if you fall."
        case .forge: return "\(RingEconomy.forgeRings.formatted()) rings make \(RingEconomy.forgeGems) gems. The first of the day makes \(RingEconomy.hotForgeGems)."
        case .resume: return "Fell? Pay rings or gems to go on from where you were."
        }
    }

    /// Its picture, where that is a piece of play.
    var clips: [LessonClip] {
        switch self {
        case .roll: return [.roll]
        case .drop: return [.drop]
        case .stayLow: return [.tooHigh, .tooLow]
        case .lowPaysDouble: return [.lowPaysDouble]
        case .combo: return [.combo]
        case .sweep: return [.sweep]
        case .burst: return [.burst]
        case .double: return [.double]
        case .magnet: return [.magnet]
        case .slowdown: return [.slowdown]
        case .goldBar: return [.goldBar]
        case .bosses: return [.boss]
        case .bars: return [.bar(.icy), .bar(.bouncy), .bar(.crumbling)]
        case .together: return [.together]
        case .keepRings: return [.keepRings]
        case .resume: return [.resume]
        case .stars, .hearts, .survive, .sprint, .tagTeam, .forge: return []
        }
    }

    /// The longer demo behind a power-up's picture.
    var demo: PowerUpDemo? {
        switch self {
        case .burst: return .burst
        case .double: return .doubleSpeed
        case .magnet: return .magnet
        case .slowdown: return .slowdown
        default: return nil
        }
    }
}

/// The kinds of bar, in the order the map brings them.
struct HowToBar: Identifiable, Equatable {
    /// Nil is a plain bar.
    let hurdle: Hurdle?
    let zone: Int

    var id: Int { zone }

    static let all = [HowToBar(hurdle: nil, zone: 1)]
        + LevelMap.hurdleOrder.enumerated().map { HowToBar(hurdle: $0.element, zone: $0.offset + 2) }

    var title: String { hurdle?.title ?? "Plain bars" }
    /// On its small card.
    var name: String { title.replacingOccurrences(of: " bars", with: "") }
    var text: String { hurdle?.hint ?? "Land on it, roll off it. Arcade has only these." }

    /// Found once the player gets to the level that brings it in.
    func isFound(atLevel level: Int) -> Bool {
        guard let hurdle else { return true }
        return level >= (LevelMap.levels.first { $0.newHurdle == hurdle }?.number ?? .max)
    }
}

/// Which cards the player has seen. Kept on this device.
@MainActor
final class HowToPlayStore: ObservableObject {
    /// Whoever plays now: another player gets another one (`PhonePlayers`).
    static var shared = HowToPlayStore(defaults: .player)

    private static let key = "howToPlay.seen.v1"
    private let defaults: UserDefaults

    @Published private(set) var seen: Set<String>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        seen = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }

    func hasSeen(_ lesson: HowToLesson) -> Bool { seen.contains(lesson.id) }

    func markSeen(_ lesson: HowToLesson) {
        guard !hasSeen(lesson) else { return }
        seen.insert(lesson.id)
        defaults.set(seen.sorted(), forKey: Self.key)
    }

    /// What was done in Learn by playing doesn't need reading again.
    func markDone(_ steps: [LessonStep]) {
        for step in steps {
            switch step {
            case .drop:
                markSeen(.roll)
                markSeen(.drop)
            case .stayLow: markSeen(.stayLow)
            case .landLow: markSeen(.lowPaysDouble)
            case .combo: markSeen(.combo)
            case .burst: markSeen(.burst)
            case .freePlay: break
            }
        }
    }

    var count: Int { HowToLesson.allCases.filter(hasSeen).count }

    func isDone(_ chapter: HowToChapter) -> Bool { chapter.lessons.allSatisfy(hasSeen) }

    /// The first chapter with something new in it.
    var next: HowToChapter? { HowToChapter.allCases.first { !isDone($0) } }
}
