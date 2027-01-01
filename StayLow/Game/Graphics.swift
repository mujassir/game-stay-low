import SwiftUI

/// How often the pictures are drawn: smoother, or easier on the battery. The rules of a run,
/// and what it shows, are the same with each.
enum Graphics: String, CaseIterable, Identifiable {
    case saver
    case balanced
    case best

    var id: String { rawValue }

    var title: String {
        switch self {
        case .saver: return "Battery saver"
        case .balanced: return "Balanced"
        case .best: return "Best"
        }
    }

    var note: String {
        switch self {
        case .saver: return "Saves the most battery. Home stands still."
        case .balanced: return "The full look, easy on the battery."
        case .best: return "The smoothest picture. Uses more battery."
        }
    }

    /// In a run. Never under 60: the ball would answer the thumbs later. The screen may allow less than 120.
    var runFrames: Int { self == .best ? 120 : 60 }

    /// Seconds between the frames of Home's game and the menus' moving pictures.
    var pictureInterval: Double { self == .best ? 1.0 / 60 : 1.0 / 30 }

    /// Confetti: short, and too fast for 30 a second.
    var confettiInterval: Double { self == .saver ? 1.0 / 30 : 1.0 / 60 }

    /// The light that crosses a rank's shield once.
    var shineInterval: Double { self == .saver ? 1.0 / 30 : 1.0 / 60 }

    var homeMoves: Bool { self != .saver }

    /// Low Power Mode saves battery, whatever the player chose.
    static func inUse(chosen: Graphics, isLowPower: Bool) -> Graphics { isLowPower ? .saver : chosen }
}

private struct GraphicsKey: EnvironmentKey {
    static let defaultValue = Graphics.balanced
}

extension EnvironmentValues {
    /// The one in use now.
    var graphics: Graphics {
        get { self[GraphicsKey.self] }
        set { self[GraphicsKey.self] = newValue }
    }
}
