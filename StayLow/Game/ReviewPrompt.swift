import Foundation

/// When to ask for an App Store rating: only after real play, after a happy moment,
/// on Home, and at most once per version. iOS itself limits the prompt to 3 times a year.
@MainActor
final class ReviewPrompt {
    static let shared = ReviewPrompt()

    /// Real play first: runs and different days played.
    static let minRounds = 20
    static let minPlayDays = 3
    /// Every this many levels of best level counts as a milestone (5, 10, 15…).
    static let levelMilestoneStep = 5

    private enum Keys {
        static let pending = "review.pendingMoment.v1"
        static let askedVersion = "review.askedVersion.v1"
        static let milestone = "review.levelMilestone.v1"
        #if DEBUG
        /// Launch argument `-review.debugEligible YES` skips the play requirement in debug builds.
        static let debugEligible = "review.debugEligible"
        #endif
    }

    private let defaults = UserDefaults.standard

    private init() {
        // Start from the player's current best, so only milestones reached from now on count.
        if defaults.object(forKey: Keys.milestone) == nil {
            defaults.set(Self.milestone(forLevel: currentBestLevel), forKey: Keys.milestone)
        }
    }

    // MARK: - Happy moments

    /// A new best score, a 7-day streak or a level milestone: ask next time Home is quiet.
    func noteHappyMoment() {
        defaults.set(true, forKey: Keys.pending)
    }

    /// After a run: a new best level that passes the next milestone counts as a happy moment.
    func noteRunEnded() {
        let milestone = Self.milestone(forLevel: currentBestLevel)
        guard milestone > defaults.integer(forKey: Keys.milestone) else { return }
        defaults.set(milestone, forKey: Keys.milestone)
        noteHappyMoment()
    }

    static func milestone(forLevel level: Int) -> Int {
        level / levelMilestoneStep * levelMilestoneStep
    }

    // MARK: - Settings

    /// Settings has a Rate Stay Low row once the player has played on enough different days.
    /// It opens the App Store: iOS's own prompt may not show when asked for by a tap.
    static func showsRateRow(playDays: Int) -> Bool {
        playDays >= minPlayDays
    }

    // MARK: - Asking

    /// True when a happy moment is waiting, the player has played enough, and this
    /// version hasn't asked yet. Call only on a quiet Home screen.
    var shouldAsk: Bool {
        guard defaults.bool(forKey: Keys.pending) else { return false }
        guard defaults.string(forKey: Keys.askedVersion) != WhatsNew.appVersion else {
            // Already asked in this version: drop the moment instead of saving it for later.
            defaults.set(false, forKey: Keys.pending)
            return false
        }
        return hasPlayedEnough
    }

    /// Records that this version asked, whether or not iOS showed the prompt.
    func markAsked() {
        defaults.set(WhatsNew.appVersion, forKey: Keys.askedVersion)
        defaults.set(false, forKey: Keys.pending)
    }

    private var hasPlayedEnough: Bool {
        #if DEBUG
        if defaults.bool(forKey: Keys.debugEligible) { return true }
        #endif
        let progress = ChallengeStore.shared.progress
        return progress.overall.rounds >= Self.minRounds && progress.playDays >= Self.minPlayDays
    }

    private var currentBestLevel: Int {
        ChallengeStore.shared.progress.overall.bestLevel
    }
}
