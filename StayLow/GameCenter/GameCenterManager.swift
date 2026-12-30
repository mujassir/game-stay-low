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

    /// Best unsent value per board, by leaderboard ID: kept while signed out or when sending fails.
    private let pendingScoresKey = "pendingScores.v1"
    /// 1.2.0's queue, survival seconds only; moved into `pendingScoresKey` once.
    private let legacyPendingSurvivalKey = "pendingSurvivalSeconds.v2"
    private var isPresentingGameCenter = false
    private var didConfigureAuthHandler = false
    /// Game Center answered the launch sign-in (signed in, or failed).
    private var signInAnswered = false

    /// For something that needs Game Center (an invite link opened at launch): while the
    /// launch sign-in is still going, wait for it (`didSignIn` picks the work up) instead
    /// of showing "Sign in to Game Center"; otherwise the usual sign-in prompt.
    func signInOrWait() {
        if didConfigureAuthHandler, !signInAnswered { return }
        presentDashboard()
    }

    private override init() {
        super.init()
        // Older builds queued points here instead of seconds.
        UserDefaults.standard.removeObject(forKey: "pendingSurvivalScore")
        migrateLegacyPendingScore()
    }

    private func migrateLegacyPendingScore() {
        let defaults = UserDefaults.standard
        let seconds = defaults.integer(forKey: legacyPendingSurvivalKey)
        defaults.removeObject(forKey: legacyPendingSurvivalKey)
        guard seconds > 0 else { return }
        queue([GameCenterIDs.leaderboardSurvival: seconds])
    }

    /// Call on launch. Failures stay silent — no alert spam.
    func authenticate() {
        let player = GKLocalPlayer.local

        if player.isAuthenticated {
            isAuthenticated = true
            localPlayerName = player.displayName
            localPlayerAlias = player.alias
            authErrorMessage = nil
            didSignIn()
            return
        }

        guard !didConfigureAuthHandler else { return }
        didConfigureAuthHandler = true

        player.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in
                guard let self else { return }

                if let error {
                    self.signInAnswered = true
                    self.authErrorMessage = error.localizedDescription
                    self.isAuthenticated = false
                    // Silent — cancelled / unavailable Game Center is common in sim & offline.
                    return
                }

                if let viewController {
                    self.presentAuth(viewController)
                    return
                }

                self.signInAnswered = true
                self.isAuthenticated = player.isAuthenticated
                self.localPlayerName = player.isAuthenticated ? player.displayName : ""
                self.localPlayerAlias = player.isAuthenticated ? player.alias : ""
                self.authErrorMessage = nil
                if player.isAuthenticated {
                    self.didSignIn()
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
            let order = AchievementRules.order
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
                statusMessage = Self.signInPrompt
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

    /// Sends one finished run to every board it has a value for. Call once per run, when it is
    /// finalized or recovered. Every run is sent, not only personal bests, so challenges see each attempt.
    /// The Game Center account is the first player's: runs of the others aren't sent.
    func submitRun(_ run: RunResult) {
        guard PlayerPlace.isFirst else { return }
        let scores = run.leaderboardScores
        submit(scores)
        reportAchievements(for: scores)
    }

    private func submit(_ scores: [String: Int]) {
        guard !scores.isEmpty else { return }
        guard GKLocalPlayer.local.isAuthenticated else {
            queue(scores)
            return
        }
        for (id, value) in scores {
            Task {
                do {
                    try await GKLeaderboard.submitScore(
                        value,
                        context: 0,
                        player: GKLocalPlayer.local,
                        leaderboardIDs: [id]
                    )
                } catch {
                    self.queue([id: value])
                }
            }
        }
    }

    /// Keeps the higher of the queued and new value for each board.
    private func queue(_ scores: [String: Int]) {
        var pending = pendingScores
        for (id, value) in scores where value > (pending[id] ?? 0) {
            pending[id] = value
        }
        UserDefaults.standard.set(pending, forKey: pendingScoresKey)
    }

    private var pendingScores: [String: Int] {
        UserDefaults.standard.dictionary(forKey: pendingScoresKey) as? [String: Int] ?? [:]
    }

    /// Reports every achievement these leaderboard values earn (see `AchievementRules`).
    /// Signed out, nothing is lost: the values wait in the score queue and are reported on sign-in.
    private func reportAchievements(for scores: [String: Int]) {
        guard GKLocalPlayer.local.isAuthenticated else { return }
        let progress = AchievementRules.progress(for: scores)
        guard !progress.isEmpty else { return }

        let achievements = progress.map { id, percent in
            let a = GKAchievement(identifier: id)
            a.percentComplete = percent
            a.showsCompletionBanner = true
            return a
        }

        GKAchievement.report(achievements) { _ in }
    }

    private static let signInPrompt = "Sign in to Game Center in Settings, then try again."

    private func didSignIn() {
        // Signed in now: the sign-in prompt no longer applies.
        if statusMessage == Self.signInPrompt { statusMessage = nil }
        flushPendingScores()
        playerChanged()
    }

    /// Someone else plays, or the account signed in.
    func playerChanged() {
        guard PlayerPlace.isFirst, GKLocalPlayer.local.isAuthenticated else { return }
        Task { await syncFromLeaderboards() }
    }

    private func flushPendingScores() {
        let pending = pendingScores
        guard !pending.isEmpty else { return }
        UserDefaults.standard.removeObject(forKey: pendingScoresKey)
        submit(pending)
        reportAchievements(for: pending)
    }

    /// Reads the player's best on every board. Keeps the higher of Game Center's Games Played and
    /// the local count, so a reinstall or a new phone carries on, and awards any achievement those
    /// bests already earn (runs played before an achievement existed count too).
    private func syncFromLeaderboards() async {
        var bests: [String: Int] = [:]
        do {
            let boards = try await GKLeaderboard.loadLeaderboards(IDs: GameCenterIDs.allLeaderboards)
            for board in boards {
                // One board failing shouldn't stop the others.
                guard let loaded = try? await board.loadEntries(for: [GKLocalPlayer.local], timeScope: .allTime),
                      let score = loaded.0?.score else { continue }
                bests[board.baseLeaderboardID] = score
            }
        } catch {
            // Offline or the boards aren't live yet: the local count stands.
        }
        // Someone else plays by now.
        guard PlayerPlace.isFirst else { return }
        if let count = bests[GameCenterIDs.leaderboardGamesPlayed] {
            LocalLeaderboard.shared.raiseGamesPlayed(to: count)
        }
        bests[GameCenterIDs.leaderboardGamesPlayed] = LocalLeaderboard.shared.gamesPlayed
        reportAchievements(for: bests)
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

    func topViewController(base: UIViewController? = nil) -> UIViewController? {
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
