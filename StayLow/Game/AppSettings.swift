import Foundation
import Combine
import SwiftUI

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

/// Whether Home and the menus are by day or by night.
enum MenuTheme: String, CaseIterable, Identifiable {
    /// As the phone's own Light or Dark.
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

    func time(systemIsDark: Bool) -> HomeTime {
        switch self {
        case .system: return systemIsDark ? .night : .day
        case .light: return .day
        case .dark: return .night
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
    /// nil from versions without voice volume.
    var voiceVolume: Double?
    var hapticsEnabled: Bool
    /// Older versions' look; `menuTheme` is today's.
    var appearance: String
    /// nil from versions without the choice.
    var menuTheme: String?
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

    /// 0…2, how loud other players are in voice chat; 1 as they sent it.
    @Published var voiceVolume: Double {
        didSet {
            UserDefaults.standard.set(voiceVolume, forKey: Keys.voiceVolume)
            settingsChanged()
            VoiceChat.shared.applyVolume()
        }
    }

    @Published var hapticsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(hapticsEnabled, forKey: Keys.haptics)
            settingsChanged()
        }
    }

    @Published var menuTheme: MenuTheme {
        didSet {
            UserDefaults.standard.set(menuTheme.rawValue, forKey: Keys.menuTheme)
            settingsChanged()
        }
    }

    /// This phone's own, not in iCloud: an old phone and a new one can differ.
    @Published var graphics: Graphics {
        didSet { UserDefaults.standard.set(graphics.rawValue, forKey: Keys.graphics) }
    }

    /// The phone's Low Power Mode is on.
    @Published private(set) var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var powerChanges: AnyCancellable?

    var graphicsInUse: Graphics { .inUse(chosen: graphics, isLowPower: isLowPower) }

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

    /// False until the first-launch tutorial is finished or skipped. The one setting that is the player's, not the phone's.
    @Published var hasSeenTutorial: Bool {
        didSet {
            guard !isChangingPlayer else { return }
            UserDefaults.player.set(hasSeenTutorial, forKey: Keys.tutorialSeen)
            if PlayerPlace.isFirst { syncWithCloud() }
        }
    }

    private enum Keys {
        // Bumped key so existing installs pick up the new default (music off).
        static let music = "settings.musicEnabled.v2"
        static let musicVolume = "settings.musicVolume.v1"
        static let pickupVolume = "settings.pickupVolume.v1"
        static let voiceVolume = "settings.voiceVolume.v1"
        static let haptics = "settings.hapticsEnabled"
        static let menuTheme = "settings.menuTheme.v1"
        static let graphics = "settings.graphics.v1"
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
        voiceVolume = defaults.object(forKey: Keys.voiceVolume) as? Double ?? 1
        if defaults.object(forKey: Keys.haptics) == nil {
            hapticsEnabled = true
        } else {
            hapticsEnabled = defaults.bool(forKey: Keys.haptics)
        }
        hasSeenTutorial = UserDefaults.player.bool(forKey: Keys.tutorialSeen)
        menuTheme = defaults.string(forKey: Keys.menuTheme).flatMap { MenuTheme(rawValue: $0) } ?? .system
        graphics = defaults.string(forKey: Keys.graphics).flatMap { Graphics(rawValue: $0) } ?? .balanced
        // Players updating from 1.1.0 stay on Tap sides.
        controlStyle = defaults.string(forKey: Keys.controlStyle).flatMap { ControlStyle(rawValue: $0) } ?? .tapSides
        slideArea = defaults.string(forKey: Keys.slideArea).flatMap { SlideArea(rawValue: $0) } ?? .thumbStrip
        buttonsOnRightChoice = defaults.object(forKey: Keys.buttonsOnRight) as? Bool
        powerChanges = NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        CloudSync.phone.observe(Keys.cloud) { [weak self] in
            self?.syncWithCloud()
        }
        syncWithCloud()
    }

    private var isChangingPlayer = false

    /// Someone else plays: everything stays but whether they know the game.
    func playerChanged() {
        isChangingPlayer = true
        hasSeenTutorial = UserDefaults.player.bool(forKey: Keys.tutorialSeen)
        isChangingPlayer = false
    }

    // MARK: - iCloud

    /// Set while settings from iCloud are applied, so they aren't saved as a new change.
    private var isApplyingCloud = false

    /// The player changed a setting on this device: it becomes the newest.
    private func settingsChanged() {
        guard !isApplyingCloud else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Keys.updatedAt)
        UserDefaults.standard.set(CloudSync.phone.deviceID, forKey: Keys.updatedBy)
        syncWithCloud()
    }

    private var snapshot: SettingsSnapshot {
        SettingsSnapshot(
            updatedAt: UserDefaults.standard.double(forKey: Keys.updatedAt),
            writer: UserDefaults.standard.string(forKey: Keys.updatedBy) ?? CloudSync.phone.deviceID,
            musicEnabled: musicEnabled,
            musicVolume: musicVolume,
            pickupVolume: pickupVolume,
            voiceVolume: voiceVolume,
            hapticsEnabled: hapticsEnabled,
            // Always light; the field stays so older versions read synced settings.
            appearance: "light",
            menuTheme: menuTheme.rawValue,
            controlStyle: controlStyle.rawValue,
            slideArea: slideArea.rawValue,
            buttonsOnRight: buttonsOnRightChoice,
            // iCloud's is the first player's.
            tutorialSeen: UserDefaults.standard.bool(forKey: Keys.tutorialSeen)
        )
    }

    /// Combines with iCloud and takes on the newest settings from there.
    private func syncWithCloud() {
        guard !isApplyingCloud else { return }
        let local = snapshot
        let merged = CloudSync.phone.sync(local, forKey: Keys.cloud)
        guard merged != local else { return }
        isApplyingCloud = true
        defer { isApplyingCloud = false }
        if musicEnabled != merged.musicEnabled { musicEnabled = merged.musicEnabled }
        if musicVolume != merged.musicVolume { musicVolume = merged.musicVolume }
        if pickupVolume != merged.pickupVolume { pickupVolume = merged.pickupVolume }
        if let volume = merged.voiceVolume, volume != voiceVolume { voiceVolume = volume }
        if hapticsEnabled != merged.hapticsEnabled { hapticsEnabled = merged.hapticsEnabled }
        if let theme = merged.menuTheme.flatMap({ MenuTheme(rawValue: $0) }), theme != menuTheme { menuTheme = theme }
        if let style = ControlStyle(rawValue: merged.controlStyle), style != controlStyle { controlStyle = style }
        if let area = SlideArea(rawValue: merged.slideArea), area != slideArea { slideArea = area }
        if buttonsOnRightChoice != merged.buttonsOnRight { buttonsOnRightChoice = merged.buttonsOnRight }
        if merged.tutorialSeen {
            UserDefaults.standard.set(true, forKey: Keys.tutorialSeen)
            if PlayerPlace.isFirst, !hasSeenTutorial { hasSeenTutorial = true }
        }
        UserDefaults.standard.set(merged.updatedAt, forKey: Keys.updatedAt)
        UserDefaults.standard.set(merged.writer, forKey: Keys.updatedBy)
    }
}

/// The phone's own Light or Dark. StayLowApp keeps the app light (the playfield), for its views,
/// windows and scene alike, so only the screen still tells.
@MainActor
final class SystemLook: ObservableObject {
    static let shared = SystemLook()

    @Published private(set) var isDark = SystemLook.screenIsDark
    private var checks: Set<AnyCancellable> = []

    private static var screenIsDark: Bool { UIScreen.main.traitCollection.userInterfaceStyle == .dark }

    private init() {
        // Back from Settings or Control Center.
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.check() }
            .store(in: &checks)
        // The screen doesn't say when it changes by itself, at sunset.
        Timer.publish(every: 5, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.check() }
            .store(in: &checks)
    }

    private func check() {
        // In the background, iOS tries both looks for its pictures of the app.
        guard UIApplication.shared.applicationState == .active else { return }
        let now = Self.screenIsDark
        if now != isDark { isDark = now }
    }
}
