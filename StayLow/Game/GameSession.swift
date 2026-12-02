import Foundation
import Combine

enum DoubleSpeedMode: String, Equatable {
    /// Off — no 2×.
    case off
    /// Single-tap: active in lower 75%; leaving that range turns fully off (manual re-enable).
    case manual
    /// Double-tap / long-press: stays armed; reactivates automatically in the lower 75%.
    case auto
}

/// Bridge between SpriteKit and SwiftUI overlays.
@MainActor
final class GameSession: ObservableObject {
    @Published var state: GameState = .title
    /// Fell off the bottom, rather than touching the top. Set with `state` on death.
    var diedAtBottom = false
    @Published var elapsed: TimeInterval = 0
    @Published var score: Int = 0
    @Published var finalScore: Int = 0
    @Published var level: Int = 1
    @Published var barsCleared: Int = 0
    @Published var rings: Int = 0
    @Published var blastCharge: Int = 0
    @Published var blastCapacity: Int = 50
    @Published var magnetRemaining: TimeInterval = 0
    @Published var magnetDuration: TimeInterval = 10
    @Published var slowdownRemaining: TimeInterval = 0
    @Published var slowdownDuration: TimeInterval = 10
    @Published var dangerHot: Bool = false
    @Published var showControlsHint: Bool = false
    @Published var countdownRemaining: TimeInterval = 0
    @Published var doubleSpeedMode: DoubleSpeedMode = .off
    @Published var canContinueFromDeath: Bool = false
    @Published var resumePrice = RingEconomy.resumePrice(resumesEver: 0, fullPriceInRun: 0)

    var magnetActive: Bool { magnetRemaining > 0 }
    var slowdownActive: Bool { slowdownRemaining > 0 }
    var doubleSpeedEnabled: Bool { doubleSpeedMode != .off }

    weak var scene: GameScene?

    var blastReady: Bool { blastCharge >= blastCapacity }

    var isInRun: Bool {
        switch state {
        case .play, .paused, .countdown: return true
        default: return false
        }
    }

    func requestStart() {
        scene?.startPlay()
    }

    func requestPause() {
        scene?.pauseGame()
    }

    func requestResume() {
        scene?.resumeGame()
    }

    func requestContinueFromDeath() {
        scene?.resumeAfterDeath()
    }

    func requestBlast() {
        scene?.activateBlast()
    }

    func requestDoubleSpeedSingleTap() {
        scene?.doubleSpeedSingleTap()
    }

    func requestDoubleSpeedAuto() {
        scene?.doubleSpeedArmAuto()
    }

    func requestMenu() {
        clearMove()
        scene?.returnToTitle()
    }

    func setMove(left: Bool, right: Bool) {
        scene?.setMove(left: left, right: right)
    }

    func clearMove() {
        scene?.setMove(left: false, right: false)
    }

    func openGameCenter() {
        GameCenterManager.shared.presentDashboard()
    }

    func openGameCenterLeaderboards() {
        GameCenterManager.shared.presentLeaderboards()
    }
}
