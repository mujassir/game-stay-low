package com.mujassir.staylow.progression

import com.mujassir.staylow.engine.Ability
import com.mujassir.staylow.engine.BallWeight
import com.mujassir.staylow.engine.BarKind
import com.mujassir.staylow.engine.Board
import com.mujassir.staylow.engine.Handling
import com.mujassir.staylow.engine.HurdlePlan
import com.mujassir.staylow.engine.RunSkills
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
import java.time.ZoneOffset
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

    // Above `init`, which may already set them.
    /** The last finished run or match, for Game Over. */
    var lastReward: LadderReward? = null
        private set

    /** A new season rank to celebrate (Gold, not Gold II); cleared when its popup closes. */
    var pendingSeasonRank: SeasonRank? = null
        private set

    /** A career number that unlocks something; cleared when its popup closes. */
    var pendingTitle: CareerRank? = null
        private set

    /** A season that just ended; cleared when its recap closes. */
    var pendingRecap: SeasonMedal? = null
        private set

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
        refreshLadders(seed = true)
        recoverUnfinishedRun()
    }

    /** Another player plays now: whatever still arrives late for this one is dropped. */
    fun close() {
        isClosed = true
    }

    private var isClosed = false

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
        if (isClosed) return
        val next = progress.change()
        if (next == progress) return
        progress = next
        saveProgress()
        onChange()
    }

    private fun updateDevice(change: DeviceState.() -> DeviceState) {
        if (isClosed) return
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
        refreshLadders(seed = true)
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
        update {
            val paid = copy(missions = next).earning(mission.rings, mission.gems)
            // The season: once a day for the day's three missions, and for each weekly one.
            val (ladders, _) = paid.ladders.refreshed(ladderDay)
            when (mission.period) {
                Period.DAILY -> if (dailyForSeason.all(next::isClaimed)) paid.copy(ladders = ladders.withDailyMissions(ladderDay)) else paid
                Period.WEEKLY -> paid.copy(ladders = ladders.withWeeklyMission(ladderDay))
                Period.OVERALL -> paid
            }
        }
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
        val rankBefore = ladders.rank
        update {
            copy(map = after, ladders = ladders.withMap(after.totalStars, after.levelsPassed))
                .earning(reward.extraRings + reward.newStarRings, reward.extraGems + reward.bonusGems)
        }
        noteTitle(rankBefore)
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
    fun keepUnfinished(result: RunResult, level: Int, levelBeforeResume: Int = level, landings: Map<BarKind, Int> = emptyMap()) =
        updateDevice {
            copy(unfinishedRun = UnfinishedRun(result, level, levelBeforeResume, landings).takeIf { result.score > 0 })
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
        recordLadderRun(run.level, run.result.seconds, run.levelBeforeResume, run.landings, deathBar = null)
        recordRun(run.result, run.level)
    }

    // MARK: - Career and season

    /** The season's day: UTC, so a month ends at the same moment for everyone. */
    val ladderDay: LocalDate get() = LocalDate.now(clock.withZone(ZoneOffset.UTC))
    val ladders: LadderState get() = progress.ladders
    val rank: CareerRank get() = ladders.rank
    val season: Season get() = ladders.seasonOn(ladderDay)
    val abilities: Set<Ability> get() = ladders.abilities
    val seasonDaysLeft: Int get() = Season.daysLeft(ladderDay)

    fun closeSeasonRankPopup() {
        pendingSeasonRank = null
        onChange()
    }

    fun closeTitlePopup() {
        pendingTitle = null
        onChange()
    }

    fun closeSeasonRecap() {
        pendingRecap = null
        onChange()
    }

    private fun noteSeasonRank(reward: LadderReward) {
        if (reward.seasonAfter.tier > reward.seasonBefore.tier) {
            pendingSeasonRank = reward.seasonAfter
            onChange()
        }
    }

    private fun noteTitle(before: CareerRank) {
        val after = rank
        if (after.title > before.title) {
            pendingTitle = after
            note(Notice.rankUp(after, nowMs))
            onChange()
        }
    }

    /**
     * At launch and each time the app comes back: a new month's season, with the medal and career points of the
     * one that ended. [seed] also gives a player from before ranks their starting points: only at launch and when
     * a cloud save arrives, never in the middle of play, where a first run's own progress would pass for it.
     */
    fun refreshLadders(seed: Boolean = false) {
        val before = rank
        var ended: SeasonMedal? = null
        update {
            val seeded = if (seed) ladders.seededFrom(map.totalStars, map.levelsPassed, bestLevel, gamesPlayed) else ladders
            val (next, medal) = seeded.refreshed(ladderDay)
            ended = medal
            copy(ladders = next)
        }
        ended?.let {
            pendingRecap = it
            note(Notice.seasonEnded(it, nowMs))
            onChange()
        }
        noteTitle(before)
    }

    /** A finished Arcade single run. */
    fun recordLadderRun(level: Int, seconds: Int, levelBeforeResume: Int, landings: Map<BarKind, Int>, deathBar: BarKind?): LadderReward {
        refreshLadders()
        val before = rank
        val (next, reward) = ladders.withArcadeRun(level, seconds, levelBeforeResume, landings, deathBar, ladderDay)
        lastReward = reward
        update { copy(ladders = next) }
        noteSeasonRank(reward)
        noteTitle(before)
        return reward
    }

    /** What [recordLadderRun] would give, for Game Over: the run isn't recorded until the player leaves, because a Resume may carry it on. */
    fun previewLadderRun(level: Int, seconds: Int, levelBeforeResume: Int, landings: Map<BarKind, Int>, deathBar: BarKind?): LadderReward {
        val (now, _) = ladders.refreshed(ladderDay)
        return now.withArcadeRun(level, seconds, levelBeforeResume, landings, deathBar, ladderDay).second
    }

    /** A finished multiplayer match. */
    fun recordLadderMatch(match: LadderMatch, landings: Map<BarKind, Int> = emptyMap()): LadderReward {
        refreshLadders()
        val before = rank
        val result = ladders.withMatch(match, device.winStreak, ladderDay, landings)
        lastReward = result.reward
        updateDevice { copy(winStreak = result.winStreak) }
        update { copy(ladders = result.state) }
        noteSeasonRank(result.reward)
        noteTitle(before)
        return result.reward
    }

    /** Claims a reward of the season and pays it. False when it isn't reached yet or was claimed before. */
    fun claimSeasonReward(reward: Int): Boolean {
        val next = ladders.withRewardClaimed(reward, ladderDay) ?: return false
        val (rings, gems) = Season.reward(reward)
        update { copy(ladders = next).earning(rings, gems) }
        return true
    }

    /** Rewards reached and not claimed yet. */
    val seasonRewardsToClaim: List<Int> get() = season.let { s -> (1..s.rewardsReached).filter { it !in s.claimed } }

    /** Hurdles and handling for a single Arcade run that starts now. Uses up the day's free taste. */
    fun beginArcadeRun(): RunSkills {
        val day = ladderDay.toString()
        val (levels, taste) = ladders.book.runLevels(day)
        if (taste != null) update { copy(ladders = ladders.copy(book = ladders.book.copy(tasteDay = day))) }
        return RunSkills(HurdlePlan.arcade, Handling(weight, levels), taste)
    }

    /** The ability that plays two levels higher on today's next Arcade run, if the taste is unused. */
    val tasteToday: Ability? get() = ladders.book.taste(ladderDay.toString())

    /** Practice on one bar, with one ability lent at a middle level: the "Try it" and "Practice" buttons. */
    fun practiceSkills(bar: BarKind, lend: Ability? = null): RunSkills {
        val plan = HurdlePlan(setOf(bar), mapOf(bar to 1), fixedShare = 0.6)
        val own = ladders.book.levels
        val levels = if (lend == null) own else own + (lend to maxOf(own[lend] ?: 0, Ability.TRY_LEVEL))
        return RunSkills(plan, Handling(weight, levels), lend)
    }

    /** Skill points left to spend. */
    val skillPoints: Int get() = ladders.skillPoints

    /** Buys the next level of [ability] with Skill points. */
    fun upgradeAbility(ability: Ability): Boolean {
        val next = ladders.withUpgrade(ability) ?: return false
        update { copy(ladders = next) }
        return true
    }

    /** Buys the next level of [ability] with gems: at most two levels of each ability, ever. */
    fun upgradeAbilityWithGems(ability: Ability): Boolean {
        val price = ladders.gemPrice(ability) ?: return false
        return pay(price) { copy(ladders = ladders.withGemLevel(ability)) }
    }

    /** Gives every spent Skill point back; gem levels stay. Free the first time, then gems. */
    fun resetAbilities(): Boolean {
        val book = ladders.book
        if (book.spent <= 0) return false
        val price = book.resetPrice
        if (price == 0) {
            update { copy(ladders = ladders.copy(book = ladders.book.reset())) }
            return true
        }
        return pay(price) { copy(ladders = ladders.copy(book = ladders.book.reset())) }
    }

    /** The worn ball weight, or Standard when the title doesn't cover it. */
    val weight: BallWeight
        get() = device.ballWeight.takeIf { ladders.book.owns(it, rank.title) } ?: BallWeight.STANDARD

    fun setWeight(weight: BallWeight) {
        if (ladders.book.owns(weight, rank.title)) updateDevice { copy(ballWeight = weight) }
    }

    /** True the first time the player meets [bar]; the "new bar" note shows once. */
    fun meet(bar: BarKind): Boolean {
        if (bar == BarKind.PLAIN || bar in ladders.book.met) return false
        update { copy(ladders = ladders.copy(book = ladders.book.copy(met = ladders.book.met + bar))) }
        return true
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

    /** Sound, controls and look belong to the phone: whoever plays next has them as they were left. */
    fun takeSettings(phone: Settings) = changeSettings {
        if (phone.copy(updatedAt = updatedAt, updatedBy = updatedBy) == this) this else phone
    }

    /** What Home's Play starts: the mode played last, else the map once a level is passed. */
    val playMode: PlayMode
        get() = progress.lastPlayed?.mode ?: if (progress.map.levelsPassed > 0) PlayMode.MAP else PlayMode.ARCADE

    fun setPlayMode(mode: PlayMode) = update {
        if (lastPlayed?.mode == mode) this else copy(lastPlayed = LastPlayed(mode, nowMs, install))
    }

    fun setGraphics(graphics: Graphics) = updateDevice { copy(graphics = graphics) }

    fun setPractice(options: PracticeOptions) = updateDevice { copy(practice = options) }

    /** True when this death should bring the quick-death help. */
    fun noteDeath(elapsed: Double): Boolean {
        val (tracker, offer) = device.quickDeaths.afterDeath(elapsed, today.toString())
        updateDevice { copy(quickDeaths = tracker) }
        return offer
    }

    fun changeNotify(change: NotifyState.() -> NotifyState) = updateDevice { copy(notify = notify.change()) }

    /** For the notification list. */
    fun note(notice: Notice) = changeNotices { adding(notice, nowMs) }
    fun changeNotices(change: NoticeLog.() -> NoticeLog) = updateDevice { copy(notices = notices.change()) }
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

    /** Settings has a Rate Stay Low row once the player has played on enough different days. */
    val showsRateRow: Boolean get() = progress.missions.playDays >= ReviewState.MIN_PLAY_DAYS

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

    /** Tests and the debug build's demo players: replaces the ladders. */
    fun debugSetLadders(change: LadderState.() -> LadderState) {
        val before = rank
        update { copy(ladders = ladders.change().settled()) }
        noteTitle(before)
    }

    companion object {
        /** The day's missions that pay the season: all but "beat your max level", which not every day allows. */
        val dailyForSeason: List<Mission> = Mission.list(Period.DAILY).filter { it.metric != Metric.NEXT_MAX_LEVEL }

        const val PROGRESS_FILE = "progress.json"

        /** Left out of backups: a restored install id on two phones would make them share one wallet. */
        const val DEVICE_FILE = "device.json"
    }
}
