import Foundation

/// A saved value that two devices can combine without losing progress.
/// `merged(with:)` must give the same result whichever side calls it, so devices agree.
protocol CloudMergeable: Codable, Equatable {
    func merged(with other: Self) -> Self
}

/// Keeps progress in the player's iCloud key-value store as well as on the phone, so it
/// comes back after deleting and reinstalling the app, and follows the player to a new iPhone.
/// Signed out of iCloud, the store stays local and the game works as before.
@MainActor
final class CloudSync {
    static let shared = CloudSync()

    private let store = NSUbiquitousKeyValueStore.default
    private var handlers: [String: () -> Void] = [:]

    /// Identifies this install in the ring and gem ledger. A reinstall gets a new one.
    let deviceID: String

    private init() {
        let key = "cloud.deviceID.v1"
        if let saved = UserDefaults.standard.string(forKey: key) {
            deviceID = saved
        } else {
            deviceID = UUID().uuidString
            UserDefaults.standard.set(deviceID, forKey: key)
        }

        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store,
            queue: .main
        ) { [weak self] note in
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String]
            MainActor.assumeIsolated {
                self?.deliver(keys)
            }
        }
        store.synchronize()
    }

    /// Calls `onChange` when another device, or iCloud after a reinstall, changes `key`.
    func observe(_ key: String, onChange: @escaping () -> Void) {
        handlers[key] = onChange
    }

    /// Combines `local` with what iCloud holds, saves the result there if it changed, and returns it.
    func sync<T: CloudMergeable>(_ local: T, forKey key: String) -> T {
        let remote = store.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
        let merged = remote.map { local.merged(with: $0) } ?? local
        if merged != remote, let data = try? JSONEncoder().encode(merged) {
            store.set(data, forKey: key)
        }
        return merged
    }

    /// What iCloud holds for `key`, without changing it.
    func stored<T: CloudMergeable>(_ type: T.Type, forKey key: String) -> T? {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func deliver(_ keys: [String]?) {
        let changed = keys ?? Array(handlers.keys)
        for key in changed {
            handlers[key]?()
        }
    }
}
