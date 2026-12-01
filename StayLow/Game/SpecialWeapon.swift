import Foundation

/// Named special weapons the player can charge or pick up.
enum SpecialWeapon: String, CaseIterable, Identifiable {
    case magnet
    case burst
    case slowdown

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .magnet: return "Magnet"
        case .burst: return "Burst"
        case .slowdown: return "Slowdown"
        }
    }
}
