package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Board
import com.mujassir.staylow.engine.LevelResult
import com.mujassir.staylow.engine.LevelReward
import com.mujassir.staylow.engine.LevelFeats
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.MapLevel
import com.mujassir.staylow.engine.PlayDelta
import com.mujassir.staylow.engine.PracticeOptions
import com.mujassir.staylow.engine.RunResult
import com.mujassir.staylow.engine.StarRating
import java.time.Clock
import java.time.LocalDate
import java.util.UUID

/**
 * The player's saved data and everything that changes it. Use it from one thread. [onChange] is called after
 * each change; both states are immutable, so they can be read at any time.
 */
class Profile(private val storage: Storage, private val clock: Clock = Clock.systemDefaultZone()) {
    var device: DeviceState
        private set
    var progress: SavedProgress
        private set
    var onChange: () -> Unit = {}

    val nowMs: Long get() = clock.millis()
    val today: LocalDate get() = LocalDate.now(clock)
    private val install get() = device.installId

    init {
        device = load(DEVICE_FILE) ?: DeviceState(installId = UUID.randomUUID().toString())
        // Before the first gift, a new install counts as having claimed day 1 today: a brand-new player has
        // nothing to be welcomed back to. The first gift is tomorrow's.
        progress = load(PROGRESS_FILE) ?: SavedProgress(
            missions = Missions(today),
            giftDay = today.toString(),
            giftStreak = 1,
            giftIsPlaceholder = true,
        )
        progress = progress.copy(missions = progress.missions.rolled(today))
        device = device.copy(hearts = device.hearts.settled(nowMs))
        if (device.review.milestone == null) {
            device = device.copy(review = device.review.copy(milestone = ReviewState.milestone(progress.missions.overall.bestLevel)))
        }
        saveDevice()
        saveProgress()
        recoverUnfinishedRun()
    }

    private inline fun <reified T> load(name: String): T? {
        val text = storage.read(name) ?: return null
        return runCatching { json.decodeFromString<T>(text) }.getOrElse {
            storage.setAside(name)
            null
        }
    }

    private fun saveDevice() = storage.write(DEVICE_FILE, json.encodeToString(DeviceState.serializer(), device))
    private fun saveProgress() = storage.write(PROGRESS_FILE, encoded())

    private fun update(change: SavedProgress.() -> SavedProgress) {
        val next = progress.change()
        if (next == progress) return
        progress = next
        saveProgress()
        onChange()
    }

    private fun updateDevice(change: DeviceState.() -> DeviceState) {
        val next = device.change()
        if (next == device) return
        device = next
        saveDevice()
        onChange()
    }

    // MARK: - Cloud save

    fun encoded(): String = json.encodeToString(SavedProgress.serializer(), progress)

    /** Combines another device's save into this one. False if it can't be read. */
    fun merge(text: String): Boolean {
        val other = runCatching { json.decodeFromString<SavedProgress>(text) }.getOrNull() ?: return false
        update { merged(other).let { it.copy(missions = it.missions.rolled(today)) } }
        return true
    }

    // MARK: - Rings and gems

    private fun SavedProgress.wallet(change: Wallet.() -> Wallet) =
        copy(wallets = wallets + (install to (wallets[install] ?: Wallet()).change()))

    private fun SavedProgress.earning(rings: Int = 0, gems: Int = 0) =
        if (rings <= 0 && gems <= 0) this
        else wallet { copy(ringsEarned = ringsEarned + rings.coerceAtLeast(0), gemsEarned = gemsEarned + gems.coerceAtLeast(0)) }

    private fun SavedProgress.spendingGems(count: Int) = wallet { copy(gemsSpent = gemsSpent + count) }
    private fun SavedProgress.spendingRings(count: Int) = wallet { copy(ringsSpent = ringsSpent + count) }

    fun earn(rings: Int = 0, gems: Int = 0) = update { earning(rings, gems) }

    /** Takes the gems and applies [purchase] in one save. False, changing nothing, without enough gems. */
    private fun pay(gems: Int, purchase: SavedProgress.() -> SavedProgress): Boolean {
        if (progress.gems < gems) return false
        update { spendingGems(gems).purchase() }
        return true
    }

    val forgeIsHot: Boolean get() = today.toString() > progress.hotForgeDay

    /** Burns 1,000 rings a time into gems. Returns the gems, or null without enough rings. */
    fun forge(times: Int): Int? {
        val rings = times * Economy.FORGE_RINGS
        if (times <= 0 || progress.rings < rings) return null
        val hot = forgeIsHot
        val gems = Economy.forgeGems(times, hot)
        update {
            spendingRings(rings).earning(gems = gems).copy(hotForgeDay = if (hot) today.toString() else hotForgeDay)
        }
        return gems
    }

    fun canAfford(price: ResumePrice): Boolean =
        (if (price.usesRings) progress.rings else progress.gems) >= price.cost

    fun payResume(price: ResumePrice): Boolean {
        if (!canAfford(price)) return false
        update {
            val paid = if (price.usesRings) spendingRings(price.cost) else spendingGems(price.cost)
            paid.copy(resumesEver = resumesEver + 1)
        }
        return true
    }

    // MARK: - Gifts

    /** Today's gift, or null if it is taken. */
    val nextGift: DailyClaim?
        get() = DailyStreak.nextClaim(progress.giftStreak, progress.giftDay?.let { Days.between(it, today.toString()) })

    /**
     * Claims today's gift. After missed days, [keepStreak] pays gems to continue (null if the player can't);
     * otherwise the streak starts over at day 1.
     */
    fun claimGift(keepStreak: Boolean = false): DailyClaim? {
        val offer = nextGift ?: return null
        val keeps = offer.needsKeeping && keepStreak
        val claim = if (offer.needsKeeping && !keepStreak) DailyClaim(1) else offer
        if (keeps && progress.gems < offer.keepGems) return null
        update {
            (if (keeps) spendingGems(offer.keepGems) else this).earning(rings = claim.rings).copy(
                giftDay = today.toString(),
                giftStreak = claim.day,
                giftIsPlaceholder = false,
            )
        }
        if (claim.isFinalDay) noteHappyMoment()
        return claim
    }

    /** Once, for the first tutorial. */
    fun finishTutorial(claimsBonus: Boolean) = update {
        val seen = copy(tutorialSeen = true)
        if (claimsBonus && !welcomeClaimed) {
            seen.earning(Economy.WELCOME_RINGS, Economy.WELCOME_GEMS).copy(welcomeClaimed = true)
        } else {
            seen
        }
    }

    // MARK: - Missions

    /** Picks up a new day or week. */
    fun refreshMissions() = update { copy(missions = missions.rolled(today)) }

    fun recordPlay(delta: PlayDelta) = update { copy(missions = missions.recorded(delta, today)) }

    fun claim(mission: Mission): Boolean {
        val next = progress.missions.claimed(mission, today) ?: return false
        update { copy(missions = next).earning(mission.rings, mission.gems) }
        return true
    }

    fun claimableMissions(list: List<Mission> = Mission.all): Int = list.count { progress.missions.canClaim(it, today) }

    // MARK: - Shop

    private fun shop(change: ShopState.() -> ShopState): SavedProgress.() -> SavedProgress = { copy(shop = shop.change()) }

    private fun ShopState.choosing(change: ShopChoices.() -> ShopChoices): ShopState {
        val next = choices.change()
        return if (next == choices) this else copy(choices = next.copy(updatedAt = nowMs, updatedBy = install))
    }

    fun buy(pack: AutoBurstPack) =
        pay(pack.gems, shop { counted(install, ShopCounter.AUTO_BURST_BOUGHT, pack.saves) })

    /** Starts the time, or adds it to time already running. */
    private fun extended(end: Long?, by: Long) = maxOf(nowMs, end ?: 0) + by

    fun buy(pass: AutoBurstPass) =
        pay(pass.gems, shop { copy(passEnds = passEnds + (pass to extended(passEnds[pass], pass.durationMs))) })

    fun buy(doubler: Doubler, pack: TimePass) =
        pay(pack.gems, shop { copy(doublerEnds = doublerEnds + (doubler to extended(doublerEnds[doubler], pack.durationMs))) })

    /** Buying a look also puts it on. */
    fun buy(look: Look, pass: TimePass) = !look.isClassic && pay(
        pass.gems,
        shop {
            copy(lookEnds = lookEnds + (look to extended(lookEnds[look], pass.durationMs)))
                .choosing { copy(worn = worn + (look.kind to look)) }
        },
    )

    fun canUse(headStart: HeadStart): Boolean = progress.bestLevel >= headStart.requiredLevel

    fun buy(headStart: HeadStart) =
        canUse(headStart) && pay(headStart.gems, shop { counted(install, ShopCounter.bought(headStart)) })

    val canUnlockDoubleSpeed: Boolean
        get() = !progress.shop.ownsDoubleSpeed && progress.bestLevel >= ShopState.DOUBLE_SPEED_LEVEL

    fun buyDoubleSpeed() = canUnlockDoubleSpeed &&
        pay(ShopState.DOUBLE_SPEED_GEMS, shop { counted(install, ShopCounter.DOUBLE_SPEED_BOUGHT) })

    fun wear(look: Look) {
        if (progress.shop.owns(look, nowMs)) update(shop { choosing { copy(worn = worn + (look.kind to look)) } })
    }

    fun setAutoBurst(on: Boolean) = update(shop { choosing { copy(autoBurst = on) } })
    fun setNextHeadStart(choice: HeadStart?) = update(shop { choosing { copy(nextHeadStart = choice) } })

    fun useAutoBurstSave(): Boolean {
        if (progress.shop.autoBurstSaves <= 0) return false
        update(shop { counted(install, ShopCounter.AUTO_BURST_USED) })
        return true
    }

    /** Spends one use of the chosen head start. Out of uses, the choice goes back to Off. */
    fun takeHeadStart(): HeadStart? {
        val choice = progress.shop.choices.nextHeadStart ?: return null
        if (progress.shop.uses(choice) <= 0 || !canUse(choice)) return null
        update(
            shop {
                val spent = counted(install, ShopCounter.used(choice))
                if (spent.uses(choice) == 0) spent.choosing { copy(nextHeadStart = null) } else spent
            },
        )
        return choice
    }

    fun isActive(doubler: Doubler): Boolean = progress.shop.remaining(doubler, nowMs) > 0

    // MARK: - Hearts and the map

    val hearts: Hearts get() = device.hearts.settled(nowMs)

    fun costsHeart(level: Int): Boolean = Hearts.costs(level, progress.map)
    fun canStart(level: Int): Boolean = !costsHeart(level) || hearts.count > 0

    fun spendHeart(): Boolean {
        val next = device.hearts.spent(nowMs) ?: return false
        updateDevice { copy(hearts = next) }
        return true
    }

    fun refundHeart() = updateDevice { copy(hearts = hearts.refunded(nowMs)) }

    fun refillHearts(): Boolean {
        if (hearts.isFull || !pay(Hearts.REFILL_GEMS) { this }) return false
        updateDevice { copy(hearts = Hearts()) }
        return true
    }

    /** Records a passed level and pays its rewards. */
    fun recordPass(
        level: MapLevel,
        ringShare: Double,
        runRings: Int,
        runGems: Int,
        usedResume: Boolean,
        feats: LevelFeats,
    ): LevelResult {
        val map = progress.map
        val previous = map.stars(level.number)
        val firstPass = previous == 0
        val stars = StarRating.stars(level.number, ringShare, usedResume, level.starGoal?.isMet(feats) ?: true)
        var reward = LevelReward.compute(level, stars, previous, firstPass, runRings, runGems)
        // Paid once, even if two devices both made a first pass.
        if (level.number in map.bonusPaid) reward = reward.copy(bonusGems = 0)
        val after = map.withPass(level.number, stars, ringShare, paidBonus = reward.bonusGems > 0)
        update {
            copy(map = after).earning(reward.extraRings + reward.newStarRings, reward.extraGems + reward.bonusGems)
        }
        return LevelResult(
            level = level.number,
            stars = stars,
            previousStars = previous,
            firstPass = firstPass,
            ringShare = ringShare,
            runRings = runRings,
            runGems = runGems,
            usedResume = usedResume,
            feats = feats,
            starGoal = level.starGoal,
            reward = reward,
            unlockedZone = LevelMap.zones.map { it.number }.firstOrNull { after.isZoneOpen(it) && !map.isZoneOpen(it) },
        )
    }

    // MARK: - Finished runs

    /** Keeps an unfinished Arcade run on disk, in case the app is closed before it is recorded. */
    fun keepUnfinished(result: RunResult, level: Int) = updateDevice {
        copy(unfinishedRun = UnfinishedRun(result, level).takeIf { result.score > 0 })
    }

    fun recordRun(result: RunResult, level: Int) {
        val games = progress.gamesPlayed + if (result.countsAsGame) 1 else 0
        val values = result.copy(gamesPlayed = if (result.countsAsGame) games else 0).boardScores
        update {
            copy(
                topRuns = if (result.score <= 0) topRuns else SavedProgress.ranked(
                    topRuns + TopRun(UUID.randomUUID().toString(), result.score, level, nowMs),
                ),
                gamesPlayed = games,
                boardBests = boardBests.mergedWith(values, ::maxOf),
            )
        }
        updateDevice { copy(unfinishedRun = null, pendingScores = pendingScores.mergedWith(values, ::maxOf)) }
    }

    private fun recoverUnfinishedRun() {
        val run = device.unfinishedRun ?: return
        recordRun(run.result, run.level)
    }

    /** Play Games took these values; newer ones stay queued. */
    fun scoresSent(sent: Map<Board, Int>) = updateDevice {
        copy(pendingScores = pendingScores.filter { (board, value) -> value > (sent[board] ?: 0) })
    }

    /** The player's bests on Play Games, read at sign-in: carries Games Played on after a reinstall. */
    fun raiseBests(values: Map<Board, Int>) = update {
        copy(
            boardBests = boardBests.mergedWith(values, ::maxOf),
            gamesPlayed = maxOf(gamesPlayed, values[Board.GAMES_PLAYED] ?: 0),
        )
    }

    // MARK: - Settings and help

    fun changeSettings(change: Settings.() -> Settings) = update {
        val next = settings.change()
        if (next == settings) this else copy(settings = next.copy(updatedAt = nowMs, updatedBy = install))
    }

    /** What Home's Play starts: the mode played last, else the map once a level is passed. */
    val playMode: PlayMode
        get() = progress.lastPlayed?.mode ?: if (progress.map.levelsPassed > 0) PlayMode.MAP else PlayMode.ARCADE

    fun setPlayMode(mode: PlayMode) = update {
        if (lastPlayed?.mode == mode) this else copy(lastPlayed = LastPlayed(mode, nowMs, install))
    }

    fun setPractice(options: PracticeOptions) = updateDevice { copy(practice = options) }

    /** True when this death should bring the quick-death help. */
    fun noteDeath(elapsed: Double): Boolean {
        val (tracker, offer) = device.quickDeaths.afterDeath(elapsed, today.toString())
        updateDevice { copy(quickDeaths = tracker) }
        return offer
    }

    fun changeNotify(change: NotifyState.() -> NotifyState) = updateDevice { copy(notify = notify.change()) }
    fun changeTogether(change: TogetherState.() -> TogetherState) = updateDevice { copy(together = together.change()) }
    fun markSlideTipShown() = updateDevice { copy(slideTipShown = true) }
    fun markHowToSeen(cards: Collection<String>) = updateDevice { copy(howToSeen = howToSeen + cards) }
    fun markVersionSeen(version: String) = updateDevice { copy(seenVersion = version) }

    // MARK: - Rating

    fun noteHappyMoment() = updateDevice { copy(review = review.copy(happyMoment = true)) }

    /** After a run: passing a new level milestone is a happy moment. */
    fun noteRunEnded() {
        val milestone = ReviewState.milestone(progress.missions.overall.bestLevel)
        if (milestone <= (device.review.milestone ?: 0)) return
        updateDevice { copy(review = review.copy(milestone = milestone, happyMoment = true)) }
    }

    /** Ask only on a quiet Home. */
    fun shouldAskForReview(version: String): Boolean {
        if (!device.review.happyMoment) return false
        if (device.review.askedVersion == version) {
            // Already asked in this version: drop the moment instead of saving it for later.
            updateDevice { copy(review = review.copy(happyMoment = false)) }
            return false
        }
        return progress.missions.overall.rounds >= ReviewState.MIN_ROUNDS &&
            progress.missions.playDays >= ReviewState.MIN_PLAY_DAYS
    }

    fun markReviewAsked(version: String) =
        updateDevice { copy(review = review.copy(happyMoment = false, askedVersion = version)) }

    companion object {
        const val PROGRESS_FILE = "progress.json"

        /** Left out of backups: a restored install id on two phones would make them share one wallet. */
        const val DEVICE_FILE = "device.json"
    }
}
