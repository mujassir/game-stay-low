import Foundation
import UIKit
import UserNotifications

/// Notifications while Stay Low is closed: game invites and friend requests, pushed by the relay
/// (Server/relay/src/push.ts), and full hearts, set on this phone. An open app shows its own
/// prompts instead. Which ones to get belongs to this phone and isn't synced.
@MainActor
final class GameNotifications: NSObject, ObservableObject {
    static let shared = GameNotifications()

    enum Kind: String, CaseIterable {
        case invites, friends, strangers, hearts

        var title: String {
            switch self {
            case .invites: return "Friends' game invites"
            case .friends: return "Friend requests"
            case .strangers: return "Invites from recent players"
            case .hearts: return "Hearts full"
            }
        }

        /// Once notifications are allowed.
        var startsOn: Bool { self == .invites || self == .friends }
    }

    enum Permission {
        case unknown, notAsked, refused, allowed
    }

    /// A notification the player tapped.
    struct Opened: Equatable {
        enum About: String { case invite, request, accepted }
        let about: About
        /// The other player's public ID and name.
        let from: String
        let name: String
        /// The same one again is a new tap.
        var tap = UUID()

        init?(_ info: [AnyHashable: Any]) {
            guard let about = (info["kind"] as? String).flatMap(About.init), let from = info["from"] as? String else { return nil }
            self.about = about
            self.from = from
            name = PlayerName.shown(info["name"] as? String ?? "")
        }
    }

    @Published private(set) var permission = Permission.unknown
    @Published private(set) var choices: Set<Kind>
    /// The menus deal with it, then clear it.
    @Published var opened: Opened?
    /// "Know when friends invite you?" waits to be asked, before iOS asks its own question.
    @Published private(set) var isOffering = false

    private let defaults = UserDefaults.standard
    private var pushToken: String?

    private enum Keys {
        static func choice(_ kind: Kind) -> String { "notifications.\(kind.rawValue).v1" }
        static let offers = "notifications.offers.v1"
        static let offeredAt = "notifications.offeredAt.v1"
        static let sent = "notifications.sent.v1"
        static let sentAt = "notifications.sentAt.v1"
    }

    private override init() {
        let defaults = UserDefaults.standard
        choices = Set(Kind.allCases.filter { defaults.object(forKey: Keys.choice($0)) as? Bool ?? $0.startsOn })
        super.init()
    }

    /// Before launch ends, so the tap that opened the app is heard.
    func start() {
        UNUserNotificationCenter.current().delegate = self
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // The game shows what still waits.
                UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                Task { await self?.refresh() }
            }
        }
    }

    // MARK: - Permission and choices

    func isOn(_ kind: Kind) -> Bool { permission == .allowed && choices.contains(kind) }

    /// A switch in Settings, or the offer when hearts run out.
    func set(_ kind: Kind, on: Bool) {
        if on { choices.insert(kind) } else { choices.remove(kind) }
        defaults.set(on, forKey: Keys.choice(kind))
        if on, permission != .allowed {
            allow()
        } else {
            changed()
        }
    }

    /// iOS asks once. After a no only its settings can allow them.
    func allow() {
        Task {
            if permission == .refused {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { await UIApplication.shared.open(url) }
                return
            }
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            await refresh()
        }
    }

    /// The player may have changed it in iOS's settings.
    func refresh() async {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: permission = .notAsked
        case .denied: permission = .refused
        default: permission = .allowed
        }
        if permission == .allowed { UIApplication.shared.registerForRemoteNotifications() }
        changed()
    }

    private func changed() {
        planHearts()
        syncWithRelay()
    }

    // MARK: - The offer

    private static let mostOffers = 2
    private static let betweenOffers: TimeInterval = 7 * 24 * 60 * 60

    /// The player added a friend or asked one into a game: a good moment to ask.
    func offer() {
        guard permission == .notAsked, Self.mayOffer(times: defaults.integer(forKey: Keys.offers), last: defaults.object(forKey: Keys.offeredAt) as? Date, now: .now) else { return }
        isOffering = true
    }

    nonisolated static func mayOffer(times: Int, last: Date?, now: Date) -> Bool {
        times < mostOffers && last.map { now.timeIntervalSince($0) >= betweenOffers } ?? true
    }

    func answerOffer(yes: Bool) {
        isOffering = false
        defaults.set(defaults.integer(forKey: Keys.offers) + 1, forKey: Keys.offers)
        defaults.set(Date.now, forKey: Keys.offeredAt)
        if yes { allow() }
    }

    // MARK: - The relay

    func gotToken(_ token: Data) {
        pushToken = token.map { String(format: "%02x", $0) }.joined()
        syncWithRelay()
    }

    private struct Address: Codable, Equatable {
        let platform: String
        let token: String
        let invites: Bool
        let friends: Bool
        let strangers: Bool
    }

    private struct Empty: Decodable {}

    /// Again after a week, so the relay knows the phone still has the game.
    private static let sendAgainAfter: TimeInterval = 7 * 24 * 60 * 60
    private var isSyncing = false
    private var changedMeanwhile = false

    /// Tells the relay where to reach this phone and about what, or that it shouldn't any more.
    /// Only with a profile. Quiet: what failed is sent the next time the app opens.
    func syncWithRelay() {
        guard !isSyncing else {
            changedMeanwhile = true
            return
        }
        isSyncing = true
        Task {
            repeat {
                changedMeanwhile = false
                await sendAddress()
            } while changedMeanwhile
            isSyncing = false
        }
    }

    private func sendAddress() async {
        guard let me = PlayerProfile.shared.me, !PlayerProfile.shared.needsProfile else {
            // A deleted profile took its phones along.
            defaults.removeObject(forKey: Keys.sent)
            return
        }
        let wantsAny = [Kind.invites, .friends, .strangers].contains(where: isOn)
        if wantsAny, let pushToken {
            let address = Address(platform: Self.platform, token: pushToken, invites: isOn(.invites), friends: isOn(.friends), strangers: isOn(.strangers))
            let sending = [RelayConfig.baseURL.absoluteString, me.id, address.platform, address.token, "\(address.invites) \(address.friends) \(address.strangers)"].joined(separator: " ")
            if defaults.string(forKey: Keys.sent) == sending,
               let sentAt = defaults.object(forKey: Keys.sentAt) as? Date, abs(sentAt.timeIntervalSinceNow) < Self.sendAgainAfter { return }
            guard let _: Empty = try? await PlayerIdentity.shared.call("PUT", "v1/push", body: address) else { return }
            defaults.set(sending, forKey: Keys.sent)
            defaults.set(Date.now, forKey: Keys.sentAt)
        } else if !wantsAny, permission != .unknown, defaults.string(forKey: Keys.sent) != nil {
            guard let _: Empty = try? await PlayerIdentity.shared.call("DELETE", "v1/push") else { return }
            defaults.removeObject(forKey: Keys.sent)
        }
    }

    /// Apple keeps apps installed from Xcode apart from those of the App Store and TestFlight.
    private static let platform: String = {
        #if targetEnvironment(simulator)
        return "apns-sandbox"
        #else
        // App Store and TestFlight builds carry no profile.
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let data = try? Data(contentsOf: url) else { return "apns" }
        return isDevelopment(profile: data) ? "apns-sandbox" : "apns"
        #endif
    }()

    /// A provisioning profile is a property list inside a signature.
    nonisolated static func isDevelopment(profile: Data) -> Bool {
        String(decoding: profile, as: UTF8.self)
            .range(of: #"<key>aps-environment</key>\s*<string>development</string>"#, options: .regularExpression) != nil
    }

    /// Someone else plays on this phone: its notifications are theirs now. `before`: who it was, unless
    /// their profile is gone.
    func playerChanged(from before: PlayerIdentity?) {
        opened = nil
        defaults.removeObject(forKey: Keys.sent)
        if let before {
            Task { let _: Empty? = try? await before.call("DELETE", "v1/push") }
        }
        changed()
    }

    // MARK: - Hearts

    private static let heartsID = "hearts.full"

    /// Set again whenever the hearts change, for when they're all back.
    func planHearts() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.heartsID])
        guard isOn(.hearts), let full = HeartsStore.shared.hearts.fullAt(now: .now) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Your hearts are full"
        content.body = "All \(Hearts.max) are back. Ready for the next level?"
        content.sound = .default
        content.threadIdentifier = "hearts"
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, full.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: Self.heartsID, content: content, trigger: trigger))
    }
}

extension GameNotifications: UNUserNotificationCenterDelegate {
    /// With the game open: it has its own prompts.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let opened = Opened(info) { self.opened = opened }
                completionHandler()
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        GameNotifications.shared.start()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        GameNotifications.shared.gotToken(deviceToken)
    }
}
