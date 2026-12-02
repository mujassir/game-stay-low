import Foundation

/// Resume costs and the Furnace rate. Pure logic.
enum RingEconomy {
    /// A player's first resumes ever are paid with rings, the next few with a flat
    /// gem price, and all later ones with the full gem price.
    static let ringResumes = 5
    static let introGemResumes = 2

    /// First ring resume in a run; each later one in that run doubles.
    static let resumeBaseCost = 250
    static let introGemCost = 5
    /// First full-price gem resume in a run; each later one in that run doubles.
    static let resumeBaseGems = 10

    enum ResumeTier: Equatable {
        case rings, introGems, gems
    }

    struct ResumePrice: Equatable {
        let tier: ResumeTier
        let cost: Int

        var usesRings: Bool { tier == .rings }
    }

    /// - Parameters:
    ///   - resumesEver: resumes paid for across all runs.
    ///   - fullPriceInRun: resumes in this run already paid at the doubling price of the current tier.
    static func resumePrice(resumesEver: Int, fullPriceInRun: Int) -> ResumePrice {
        // Shift is capped only to avoid integer overflow.
        let shift = min(fullPriceInRun, 30)
        if resumesEver < ringResumes {
            return ResumePrice(tier: .rings, cost: resumeBaseCost << shift)
        }
        if resumesEver < ringResumes + introGemResumes {
            return ResumePrice(tier: .introGems, cost: introGemCost)
        }
        return ResumePrice(tier: .gems, cost: resumeBaseGems << shift)
    }

    /// Rings burned per forge.
    static let forgeRings = 1_000
    /// Gems for the first forge of the day ("hot furnace").
    static let hotForgeGems = 10
    static let forgeGems = 5

    static func forgeCost(times: Int) -> Int {
        times * forgeRings
    }

    /// Gems for a batch; only its first forge can be hot.
    static func forgeGems(times: Int, isHot: Bool) -> Int {
        guard times > 0 else { return 0 }
        return isHot ? hotForgeGems + (times - 1) * forgeGems : times * forgeGems
    }

    /// How many ring resumes a balance covers within one run (250, then 500, then 1,000…).
    static func resumes(with rings: Int, resumesEver: Int) -> Int {
        var left = rings
        var cost = resumeBaseCost
        var count = 0
        while left >= cost, resumesEver + count < ringResumes {
            left -= cost
            cost *= 2
            count += 1
        }
        return count
    }
}
