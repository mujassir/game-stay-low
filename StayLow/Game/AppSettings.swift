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

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var musicEnabled: Bool {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: Keys.music)
            SoundManager.shared.setBGMEnabled(musicEnabled)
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

    /// False until the first-launch tutorial is finished or skipped.
    @Published var hasSeenTutorial: Bool {
        didSet {
            UserDefaults.standard.set(hasSeenTutorial, forKey: Keys.tutorialSeen)
        }
    }

    private enum Keys {
        // Bumped key so existing installs pick up the new default (music off).
        static let music = "settings.musicEnabled.v2"
        static let haptics = "settings.hapticsEnabled"
        static let appearance = "settings.appearance"
        static let tutorialSeen = "onboarding.tutorialSeen.v1"
    }

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Keys.music) == nil {
            musicEnabled = false
        } else {
            musicEnabled = defaults.bool(forKey: Keys.music)
        }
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
    }
}
