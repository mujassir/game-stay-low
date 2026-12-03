import Foundation
import GameKit
import UIKit
import Combine

/// One achievement as the Settings card shows it.
struct AchievementBadge: Identifiable, Equatable {
    let id: String
    let title: String
    /// What it takes, for a locked badge.
    let detail: String
    let earned: Bool
    let image: UIImage?
}

@MainActor
final class GameCenterManager: NSObject, ObservableObject {
    static let shared = GameCenterManager()

    @Published var isAuthenticated = false
    @Published var localPlayerName: String = ""
    /// Game Center nickname; often the same as the display name.
    @Published var localPlayerAlias: String = ""
    @Published var playerPhoto: UIImage?
    /// The player's entry on the survival board, once loaded.
    @Published var survivalRank: Int?
    @Published var survivalBestSeconds: Int?
    /// The game's achievements, earned or not, in the order they unlock.
    @Published var achievements: [AchievementBadge] = []
    @Published var authErrorMessage: String?
    /// User-facing prompt — only set from explicit Game Center button taps.
    @Published var statusMessage: String?

    private let pendingScoreKey = "pendingSurvivalSeconds.v2"
    private var isPresentingGameCenter = false
    private var didConfigureAuthHandler = false

    private override init() {
        super.init()
        // Older builds queued points here instead of seconds.
        UserDefaults.standard.removeObject(forKey: "pendingSurvivalScore")
    }

    /// Call on launch. Failures stay silent — no alert spam.
    func authenticate() {
        let player = GKLocalPlayer.local

        if player.isAuthenticated {
            isAuthenticated = true
            localPlayerName = player.displayName
            localPlayerAlias = player.alias
            authErrorMessage = nil
            flushPendingScore()
            return
        }

        guard !didConfigureAuthHandler else { return }
        didConfigureAuthHandler = true

        player.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in
                guard let self else { return }

                if let error {
                    self.authErrorMessage = error.localizedDescription
                    self.isAuthenticated = false
                    // Silent — cancelled / unavailable Game Center is common in sim & offline.
                    return
                }

                if let viewController {
                    self.presentAuth(viewController)
                    return
                }

                self.isAuthenticated = player.isAuthenticated
                self.localPlayerName = player.isAuthenticated ? player.displayName : ""
                self.localPlayerAlias = player.isAuthenticated ? player.alias : ""
                self.authErrorMessage = nil
                if player.isAuthenticated {
                    self.flushPendingScore()
                }
            }
        }
    }

    /// Loads the player's photo and survival-board entry, for the Settings card.
    func refreshPlayerDetails() async {
        let player = GKLocalPlayer.local
        guard player.isAuthenticated else {
            playerPhoto = nil
            survivalRank = nil
            survivalBestSeconds = nil
            achievements = []
            return
        }
        await loadAchievements()
        localPlayerName = player.displayName
        localPlayerAlias = player.alias
        if playerPhoto == nil {
            playerPhoto = try? await player.loadPhoto(for: .small)
        }
        do {
            let boards = try await GKLeaderboard.loadLeaderboards(IDs: [GameCenterIDs.leaderboardSurvival])
            guard let board = boards.first else { return }
            let (entry, _, _) = try await board.loadEntries(
                for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1)
            )
            survivalRank = entry?.rank
            survivalBestSeconds = entry?.score
        } catch {
            // Offline or not set up: the card just leaves these out.
        }
    }

    private func loadAchievements() async {
        do {
            let descriptions = try await GKAchievementDescription.loadAchievementDescriptions()
            let progress = (try? await GKAchievement.loadAchievements()) ?? []
            let earned = Set(progress.filter(\.isCompleted).map(\.identifier))
            let order = [GameCenterIDs.achieveSurvive30, GameCenterIDs.achieveSurvive60, GameCenterIDs.achieveSurvive120]
            let sorted = descriptions
                .filter { !$0.isHidden || earned.contains($0.identifier) }
                .sorted { (order.firstIndex(of: $0.identifier) ?? .max) < (order.firstIndex(of: $1.identifier) ?? .max) }
            var badges: [AchievementBadge] = []
            for description in sorted {
                let isEarned = earned.contains(description.identifier)
                let image = isEarned ? try? await description.loadImage() : nil
                badges.append(AchievementBadge(
                    id: description.identifier,
                    title: description.title,
                    detail: isEarned ? description.achievedDescription : description.unachievedDescription,
                    earned: isEarned,
                    image: image
                ))
            }
            achievements = badges
        } catch {
            // Offline: keep what was shown before.
        }
    }

    func presentAchievements() {
        presentGameCenter(state: .achievements)
    }

    /// Opens the native Game Center UI safely (UIKit present — SwiftUI sheets crash GK controllers).
    func presentDashboard() {
        presentGameCenter(state: .dashboard)
    }

    func presentLeaderboards() {
        presentGameCenter(state: .leaderboards)
    }

    private func presentGameCenter(state: GKGameCenterViewControllerState) {
        statusMessage = nil

        if !GKLocalPlayer.local.isAuthenticated {
            authenticate()
            if !GKLocalPlayer.local.isAuthenticated {
                statusMessage = "Sign in to Game Center in Settings, then try again."
            }
            return
        }

        guard !isPresentingGameCenter else { return }
        guard let host = topViewController() else {
            statusMessage = "Couldn’t open Game Center right now."
            return
        }

        isPresentingGameCenter = true
        let gcVC = GKGameCenterViewController(state: state)
        gcVC.gameCenterDelegate = self
        host.present(gcVC, animated: true)
    }

    func submitSurvival(seconds: Int) {
        guard seconds > 0 else { return }

        if !GKLocalPlayer.local.isAuthenticated {
            let previous = UserDefaults.standard.integer(forKey: pendingScoreKey)
            if seconds > previous {
                UserDefaults.standard.set(seconds, forKey: pendingScoreKey)
            }
            return
        }

        Task {
            do {
                try await GKLeaderboard.submitScore(
                    seconds,
                    context: 0,
                    player: GKLocalPlayer.local,
                    leaderboardIDs: [GameCenterIDs.leaderboardSurvival]
                )
            } catch {
                let previous = UserDefaults.standard.integer(forKey: pendingScoreKey)
                if seconds > previous {
                    UserDefaults.standard.set(seconds, forKey: pendingScoreKey)
                }
            }
        }
    }

    func reportSurvivalAchievements(seconds: Int) {
        guard GKLocalPlayer.local.isAuthenticated else { return }

        var progress: [String: Double] = [:]
        if seconds >= 30 { progress[GameCenterIDs.achieveSurvive30] = 100 }
        if seconds >= 60 { progress[GameCenterIDs.achieveSurvive60] = 100 }
        if seconds >= 120 { progress[GameCenterIDs.achieveSurvive120] = 100 }
        guard !progress.isEmpty else { return }

        let achievements = progress.map { id, percent in
            let a = GKAchievement(identifier: id)
            a.percentComplete = percent
            a.showsCompletionBanner = true
            return a
        }

        GKAchievement.report(achievements) { _ in }
    }

    private func flushPendingScore() {
        let pending = UserDefaults.standard.integer(forKey: pendingScoreKey)
        guard pending > 0 else { return }
        UserDefaults.standard.removeObject(forKey: pendingScoreKey)
        submitSurvival(seconds: pending)
    }

    private func presentAuth(_ viewController: UIViewController) {
        guard let host = topViewController() else { return }
        if host.presentedViewController != nil {
            host.dismiss(animated: false) {
                host.present(viewController, animated: true)
            }
        } else {
            host.present(viewController, animated: true)
        }
    }

    private func topViewController(base: UIViewController? = nil) -> UIViewController? {
        let base = base ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController

        if let nav = base as? UINavigationController {
            return topViewController(base: nav.visibleViewController)
        }
        if let tab = base as? UITabBarController {
            return topViewController(base: tab.selectedViewController)
        }
        if let presented = base?.presentedViewController {
            return topViewController(base: presented)
        }
        return base
    }
}

extension GameCenterManager: GKGameCenterControllerDelegate {
    nonisolated func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        Task { @MainActor in
            gameCenterViewController.dismiss(animated: true)
            self.isPresentingGameCenter = false
        }
    }
}
