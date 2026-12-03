import Foundation
import Combine
import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// How the ball is steered.
enum ControlStyle: String, CaseIterable, Identifiable {
    /// Hold the left or right half of the screen (1.1.0 and earlier).
    case tapSides
    /// Put a thumb down anywhere and slide it; the ball follows the movement.
    case slide

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tapSides: return "Tap sides"
        case .slide: return "Slide"
        }
    }
}

/// Where a Slide run is played.
enum SlideArea: String, CaseIterable, Identifiable {
    /// Full-height playfield; slide anywhere.
    case wholeScreen
    /// The playfield ends above a strip at the bottom for the thumb and the buttons.
    case thumbStrip

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wholeScreen: return "Whole screen"
        case .thumbStrip: return "Thumb strip"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var musicEnabled: Bool {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: Keys.music)
            SoundManager.shared.setBGMEnabled(musicEnabled)
        }
    }

    /// 0…1, scales the background music and the death sounds.
    @Published var musicVolume: Double {
        didSet {
            UserDefaults.standard.set(musicVolume, forKey: Keys.musicVolume)
            SoundManager.shared.applyMusicVolume()
        }
    }

    /// 0…1, scales the pickup sound.
    @Published var pickupVolume: Double {
        didSet {
            UserDefaults.standard.set(pickupVolume, forKey: Keys.pickupVolume)
        }
    }

    @Published var hapticsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(hapticsEnabled, forKey: Keys.haptics)
        }
    }

    @Published var appearance: AppearanceMode {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: Keys.appearance)
        }
    }

    @Published var controlStyle: ControlStyle {
        didSet {
            UserDefaults.standard.set(controlStyle.rawValue, forKey: Keys.controlStyle)
        }
    }

    /// Used while `controlStyle` is Slide; kept while Tap sides is on. Read at the start of each run.
    @Published var slideArea: SlideArea {
        didSet {
            UserDefaults.standard.set(slideArea.rawValue, forKey: Keys.slideArea)
        }
    }

    /// The player's own choice; nil follows the control style.
    @Published private var buttonsOnRightChoice: Bool? {
        didSet {
            if let buttonsOnRightChoice {
                UserDefaults.standard.set(buttonsOnRightChoice, forKey: Keys.buttonsOnRight)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.buttonsOnRight)
            }
        }
    }

    /// Burst and 2× on the right. On with Slide, off with Tap sides, unless the player sets it.
    var buttonsOnRight: Bool {
        get { buttonsOnRightChoice ?? (controlStyle == .slide) }
        set { buttonsOnRightChoice = newValue }
    }

    /// The thumb strip is used by the next run.
    var usesThumbStrip: Bool {
        controlStyle == .slide && slideArea == .thumbStrip
    }

    /// False until the first-launch tutorial is finished or skipped.
    @Published var hasSeenTutorial: Bool {
        didSet {
            UserDefaults.standard.set(hasSeenTutorial, forKey: Keys.tutorialSeen)
        }
    }

    private enum Keys {
        // Bumped key so existing installs pick up the new default (music off).
        static let music = "settings.musicEnabled.v2"
        static let musicVolume = "settings.musicVolume.v1"
        static let pickupVolume = "settings.pickupVolume.v1"
        static let haptics = "settings.hapticsEnabled"
        static let appearance = "settings.appearance"
        static let tutorialSeen = "onboarding.tutorialSeen.v1"
        static let controlStyle = "settings.controlStyle.v1"
        static let slideArea = "settings.slideArea.v1"
        static let buttonsOnRight = "settings.buttonsOnRight.v1"
    }

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Keys.music) == nil {
            musicEnabled = false
        } else {
            musicEnabled = defaults.bool(forKey: Keys.music)
        }
        musicVolume = defaults.object(forKey: Keys.musicVolume) as? Double ?? 0.5
        pickupVolume = defaults.object(forKey: Keys.pickupVolume) as? Double ?? 0.25
        if defaults.object(forKey: Keys.haptics) == nil {
            hapticsEnabled = true
        } else {
            hapticsEnabled = defaults.bool(forKey: Keys.haptics)
        }
        if let raw = defaults.string(forKey: Keys.appearance),
           let mode = AppearanceMode(rawValue: raw) {
            appearance = mode
        } else {
            appearance = .system
        }
        hasSeenTutorial = defaults.bool(forKey: Keys.tutorialSeen)
        // Players updating from 1.1.0 stay on Tap sides.
        controlStyle = defaults.string(forKey: Keys.controlStyle).flatMap { ControlStyle(rawValue: $0) } ?? .tapSides
        slideArea = defaults.string(forKey: Keys.slideArea).flatMap { SlideArea(rawValue: $0) } ?? .thumbStrip
        buttonsOnRightChoice = defaults.object(forKey: Keys.buttonsOnRight) as? Bool
    }
}
