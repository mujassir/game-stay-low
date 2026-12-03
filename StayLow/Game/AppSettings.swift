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
        case .tapSides: return "Two thumbs"
        case .slide: return "One thumb"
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

/// Settings kept in iCloud. The most recent change wins; tutorial seen stays seen.
struct SettingsSnapshot: CloudMergeable {
    /// When the player last changed a setting (seconds since 1970); 0 if never.
    var updatedAt: Double
    /// The install that made that change; breaks ties the same way on every device.
    var writer: String
    var musicEnabled: Bool
    var musicVolume: Double
    var pickupVolume: Double
    var hapticsEnabled: Bool
    var appearance: String
    var controlStyle: String
    var slideArea: String
    var buttonsOnRight: Bool?
    var tutorialSeen: Bool

    func merged(with other: SettingsSnapshot) -> SettingsSnapshot {
        var result = (updatedAt, writer) >= (other.updatedAt, other.writer) ? self : other
        result.tutorialSeen = tutorialSeen || other.tutorialSeen
        return result
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var musicEnabled: Bool {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: Keys.music)
            settingsChanged()
            SoundManager.shared.setBGMEnabled(musicEnabled)
        }
    }

    /// 0…1, scales the background music and the death sounds.
    @Published var musicVolume: Double {
        didSet {
            UserDefaults.standard.set(musicVolume, forKey: Keys.musicVolume)
            settingsChanged()
            SoundManager.shared.applyMusicVolume()
        }
    }

    /// 0…1, scales the pickup sound.
    @Published var pickupVolume: Double {
        didSet {
            UserDefaults.standard.set(pickupVolume, forKey: Keys.pickupVolume)
            settingsChanged()
        }
    }

    @Published var hapticsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(hapticsEnabled, forKey: Keys.haptics)
            settingsChanged()
        }
    }

    @Published var appearance: AppearanceMode {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: Keys.appearance)
            settingsChanged()
        }
    }

    @Published var controlStyle: ControlStyle {
        didSet {
            UserDefaults.standard.set(controlStyle.rawValue, forKey: Keys.controlStyle)
            settingsChanged()
        }
    }

    /// Used while `controlStyle` is Slide; kept while Tap sides is on. Read at the start of each run.
    @Published var slideArea: SlideArea {
        didSet {
            UserDefaults.standard.set(slideArea.rawValue, forKey: Keys.slideArea)
            settingsChanged()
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
            settingsChanged()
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
            syncWithCloud()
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
        static let updatedAt = "settings.updatedAt.v1"
        static let updatedBy = "settings.updatedBy.v1"
        static let cloud = "settings.sync.v1"
    }

    private init() {
        let defaults = UserDefaults.standard
        // A new install starts with music on; existing installs keep their choice.
        if defaults.object(forKey: Keys.music) == nil {
            musicEnabled = true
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
            // A new install starts in the light theme.
            appearance = .light
        }
        hasSeenTutorial = defaults.bool(forKey: Keys.tutorialSeen)
        // Players updating from 1.1.0 stay on Tap sides.
        controlStyle = defaults.string(forKey: Keys.controlStyle).flatMap { ControlStyle(rawValue: $0) } ?? .tapSides
        slideArea = defaults.string(forKey: Keys.slideArea).flatMap { SlideArea(rawValue: $0) } ?? .thumbStrip
        buttonsOnRightChoice = defaults.object(forKey: Keys.buttonsOnRight) as? Bool
        CloudSync.shared.observe(Keys.cloud) { [weak self] in
            self?.syncWithCloud()
        }
        syncWithCloud()
    }

    // MARK: - iCloud

    /// Set while settings from iCloud are applied, so they aren't saved as a new change.
    private var isApplyingCloud = false

    /// The player changed a setting on this device: it becomes the newest.
    private func settingsChanged() {
        guard !isApplyingCloud else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Keys.updatedAt)
        UserDefaults.standard.set(CloudSync.shared.deviceID, forKey: Keys.updatedBy)
        syncWithCloud()
    }

    private var snapshot: SettingsSnapshot {
        SettingsSnapshot(
            updatedAt: UserDefaults.standard.double(forKey: Keys.updatedAt),
            writer: UserDefaults.standard.string(forKey: Keys.updatedBy) ?? CloudSync.shared.deviceID,
            musicEnabled: musicEnabled,
            musicVolume: musicVolume,
            pickupVolume: pickupVolume,
            hapticsEnabled: hapticsEnabled,
            appearance: appearance.rawValue,
            controlStyle: controlStyle.rawValue,
            slideArea: slideArea.rawValue,
            buttonsOnRight: buttonsOnRightChoice,
            tutorialSeen: hasSeenTutorial
        )
    }

    /// Combines with iCloud and takes on the newest settings from there.
    private func syncWithCloud() {
        guard !isApplyingCloud else { return }
        let local = snapshot
        let merged = CloudSync.shared.sync(local, forKey: Keys.cloud)
        guard merged != local else { return }
        isApplyingCloud = true
        defer { isApplyingCloud = false }
        if musicEnabled != merged.musicEnabled { musicEnabled = merged.musicEnabled }
        if musicVolume != merged.musicVolume { musicVolume = merged.musicVolume }
        if pickupVolume != merged.pickupVolume { pickupVolume = merged.pickupVolume }
        if hapticsEnabled != merged.hapticsEnabled { hapticsEnabled = merged.hapticsEnabled }
        if let mode = AppearanceMode(rawValue: merged.appearance), mode != appearance { appearance = mode }
        if let style = ControlStyle(rawValue: merged.controlStyle), style != controlStyle { controlStyle = style }
        if let area = SlideArea(rawValue: merged.slideArea), area != slideArea { slideArea = area }
        if buttonsOnRightChoice != merged.buttonsOnRight { buttonsOnRightChoice = merged.buttonsOnRight }
        if merged.tutorialSeen && !hasSeenTutorial { hasSeenTutorial = true }
        UserDefaults.standard.set(merged.updatedAt, forKey: Keys.updatedAt)
        UserDefaults.standard.set(merged.writer, forKey: Keys.updatedBy)
    }
}
