import UIKit

enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notify = UINotificationFeedbackGenerator()

    private static var enabled: Bool {
        let key = "settings.hapticsEnabled"
        if UserDefaults.standard.object(forKey: key) == nil { return true }
        return UserDefaults.standard.bool(forKey: key)
    }

    static func prepare() {
        light.prepare()
        medium.prepare()
        heavy.prepare()
        notify.prepare()
    }

    static func land() {
        guard enabled else { return }
        light.impactOccurred(intensity: 0.7)
    }

    static func ring() {
        guard enabled else { return }
        light.impactOccurred(intensity: 0.55)
    }

    static func blast() {
        guard enabled else { return }
        heavy.impactOccurred()
        notify.notificationOccurred(.success)
    }

    static func leaveBar() {
        guard enabled else { return }
        light.impactOccurred(intensity: 0.35)
    }

    static func death() {
        guard enabled else { return }
        heavy.impactOccurred()
        notify.notificationOccurred(.error)
    }

    static func start() {
        guard enabled else { return }
        medium.impactOccurred(intensity: 0.5)
    }

    /// A new best score.
    static func celebrate() {
        guard enabled else { return }
        notify.notificationOccurred(.success)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            medium.impactOccurred(intensity: 0.8)
        }
    }

    /// The `number`th star of a passed level: each lands harder.
    static func star(_ number: Int) {
        guard enabled else { return }
        switch number {
        case 1: light.impactOccurred(intensity: 0.8)
        case 2: medium.impactOccurred(intensity: 0.9)
        default: heavy.impactOccurred()
        }
    }

    static func ui() {
        guard enabled else { return }
        light.impactOccurred(intensity: 0.45)
    }
}
