import CoreLocation
import Foundation
import NetworkExtension

/// The name of the Wi‑Fi network or Personal Hotspot this phone is joined to, for
/// labelling a Play Nearby game. iOS only shares it with Location allowed, so this asks
/// for When In Use first; no location is ever read or kept.
@MainActor
final class NetworkName: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [(String?) -> Void] = []

    override init() {
        super.init()
        manager.delegate = self
    }

    /// Calls back with the network name, or nil: no Wi‑Fi, Location not allowed, or the
    /// phone is the one sharing its hotspot (it can't see its own hotspot's name).
    /// Asks for Location only with `asks`: games online don't need the name.
    func fetch(asks: Bool, _ done: @escaping (String?) -> Void) {
        switch manager.authorizationStatus {
        case .notDetermined where asks:
            waiting.append(done)
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            read(done)
        default:
            done(nil)
        }
    }

    private func read(_ done: @escaping (String?) -> Void) {
        NEHotspotNetwork.fetchCurrent { network in
            let name = network?.ssid.trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                done(name?.isEmpty == false ? name : nil)
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard status != .notDetermined, !self.waiting.isEmpty else { return }
            let callbacks = self.waiting
            self.waiting = []
            for done in callbacks {
                if status == .authorizedWhenInUse || status == .authorizedAlways {
                    self.read(done)
                } else {
                    done(nil)
                }
            }
        }
    }
}
