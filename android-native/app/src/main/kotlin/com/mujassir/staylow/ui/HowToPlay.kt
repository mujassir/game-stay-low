package com.mujassir.staylow.ui

import com.mujassir.staylow.engine.Hurdle
import com.mujassir.staylow.engine.LessonStep
import com.mujassir.staylow.engine.LevelMap
import com.mujassir.staylow.engine.MatchMode
import com.mujassir.staylow.progression.Economy

/** The page of How to Play that is open, or that a lesson goes back to. */
sealed interface HowToPage {
    /** The first launch: what the game is, then the lesson. */
    data object Welcome : HowToPage
    data object Chapters : HowToPage
    data class Chapter(val chapter: HowToChapter) : HowToPage
    data object Bars : HowToPage

    /** Two thumbs or One thumb, before a lesson that teaches rolling. The lesson comes back to [back]. */
    data class Controls(val steps: List<LessonStep>, val back: HowToPage) : HowToPage
}

/** The chapters of How to Play. iPhone: Game/HowToPlay.swift. [steps] are the steps of Learn by playing that go with it. */
enum class HowToChapter(val title: String, val summary: String, val card: LessonClip, val tint: TitleTint, val steps: List<LessonStep> = emptyList()) {
    BASICS("Basics", "Roll, drop, stay low", LessonClips.basicsCard, TitleTint.SKY, listOf(LessonStep.ROLL, LessonStep.DROP, LessonStep.RISE)),
    SCORE("Score", "Green zone, combos", LessonClips.scoreCard, TitleTint.GOLD, listOf(LessonStep.RINGS, LessonStep.COMBO)),
    POWER_UPS("Power-ups", "Burst, 2×, Magnet…", LessonClips.powerCard, TitleTint.FIRE, listOf(LessonStep.BURST)),
    LEVELS("Levels", "Stars, hearts, bosses", LessonClips.levelsCard, TitleTint.GREEN),
    FRIENDS("Friends", "${MatchMode.entries.size} ways to play", LessonClips.friendsCard, TitleTint.ORANGE),
    RINGS("Rings", "Gems and the Forge", LessonClips.scoreCard, TitleTint.GOLD);

    val lessons: List<HowToLesson> get() = HowToLesson.entries.filter { it.chapter == this }
    fun isDone(seen: Set<String>) = lessons.all { it.name in seen }

    companion object {
        /** The first chapter with something new in it. */
        fun next(seen: Set<String>) = entries.firstOrNull { !it.isDone(seen) }
    }
}

/** One card in a chapter: a moving picture and a line or two. [demo] is the longer demo behind a power-up's picture. */
enum class HowToLesson(val chapter: HowToChapter, val title: String, private val hold: String, val clips: List<LessonClip> = emptyList(), val demo: PowerUp? = null) {
    ROLL(HowToChapter.BASICS, "Roll", "Hold the left or right side of the screen. Let go to stop.", listOf(LessonClips.roll)),
    DROP(HowToChapter.BASICS, "Drop", "Roll off the edge of a bar to fall to a lower one.", listOf(LessonClips.drop)),
    STAY_LOW(
        HowToChapter.BASICS, "Stay low", "Bars carry you up. Touch the red line or the saw and it’s over.", listOf(LessonClips.tooHigh, LessonClips.tooLow),
    ),
    LOW_PAYS_DOUBLE(
        HowToChapter.SCORE, "Low pays double", "A landing is +100, or +200 in the lower half of the screen.", listOf(LessonClips.lowPaysDouble),
    ),
    COMBO(HowToChapter.SCORE, "Fall past bars", "Skip 2 or more for a combo. It only counts if you land safely.", listOf(LessonClips.combo)),
    SWEEP(HowToChapter.SCORE, "Take the whole bar", "Rings are +25 each. Take all 3 or 4 on a bar for +100 more.", listOf(LessonClips.sweep)),
    BURST(
        HowToChapter.POWER_UPS, "Burst", "Fill it with rings, then tap: every bar breaks and you drop to the bottom. It costs 50 rings, then 100, then 150.",
        listOf(LessonClips.burst), PowerUp.BURST,
    ),
    DOUBLE(
        HowToChapter.POWER_UPS, "2×", "Bars rise twice as fast and points double, until you get near the top. Unlock it in the Shop.",
        listOf(LessonClips.double), PowerUp.DOUBLE_SPEED,
    ),
    MAGNET(HowToChapter.POWER_UPS, "Magnet", "Pulls in every ring above the ball for 10 seconds.", listOf(LessonClips.magnet), PowerUp.MAGNET),
    SLOWDOWN(
        HowToChapter.POWER_UPS, "Slowdown", "Slows the bars for 10 seconds. Get low while it lasts.", listOf(LessonClips.slowdown), PowerUp.SLOWDOWN,
    ),
    GOLD_BAR(HowToChapter.LEVELS, "Reach the gold bar", "Clear the bars, then land on the gold finish bar.", listOf(LessonClips.goldBar)),
    STARS(HowToChapter.LEVELS, "Stars", "Skipped rings count half."),
    HEARTS(HowToChapter.LEVELS, "Hearts", "From Zone 2, a try at a new level costs one. One comes back every 20 minutes."),
    BOSSES(HowToChapter.LEVELS, "Bosses", "Every 5th level from 25. The saw rises in waves.", listOf(LessonClips.boss)),
    BARS(
        HowToChapter.LEVELS, "Special bars", "Each zone brings a new kind of bar.",
        listOf(LessonClips.bar(Hurdle.ICY), LessonClips.bar(Hurdle.BOUNCY), LessonClips.bar(Hurdle.CRUMBLING)),
    ),
    TOGETHER(HowToChapter.FRIENDS, "Same bars, everyone", "You all fall through the same bars and see each other’s ball.", listOf(LessonClips.together)),
    SURVIVE(HowToChapter.FRIENDS, "Survive", "Last one standing wins. 3 kinds."),
    SPRINT(HowToChapter.FRIENDS, "Sprint", "Best in 60 or 120 seconds, or first to the goal."),
    TAG_TEAM(HowToChapter.FRIENDS, "Tag Team", "Your partner is down? Collect rings to bring them back."),
    KEEP_RINGS(HowToChapter.RINGS, "Rings are yours", "Every ring you touch goes to your bank, even if you fall.", listOf(LessonClips.keepRings)),
    FORGE(
        HowToChapter.RINGS, "The Forge",
        "${number(Economy.FORGE_RINGS)} rings make ${Economy.FORGE_GEMS} gems. The first of the day makes ${Economy.HOT_FORGE_GEMS}.",
    ),
    RESUME(HowToChapter.RINGS, "Resume", "Fell? Pay rings or gems to go on from where you were.", listOf(LessonClips.resume));

    fun text(slides: Boolean = false) = if (this == ROLL && slides) "Slide your thumb and the ball follows. It stops under it." else hold

    companion object {
        /** What was done in Learn by playing doesn't need reading again. */
        fun taughtBy(step: LessonStep) = when (step) {
            LessonStep.ROLL -> ROLL
            LessonStep.DROP -> DROP
            LessonStep.RINGS -> SWEEP
            LessonStep.COMBO -> COMBO
            LessonStep.BURST -> BURST
            LessonStep.RISE -> STAY_LOW
        }
    }
}

/** The kinds of bar, in the order the map brings them. A null [hurdle] is a plain bar. */
class HowToBar private constructor(val hurdle: Hurdle?, val zone: Int) {
    val title = hurdle?.title ?: "Plain bars"

    /** On its small card. */
    val name = title.removeSuffix(" bars")
    val text = hurdle?.hint ?: "Land on it, roll off it. Arcade has only these."
    private val from = if (hurdle == null) 1 else LevelMap.levels.first { it.newHurdle == hurdle }.number

    /** Found once the player gets to the level that brings it in. */
    fun isFound(level: Int) = level >= from

    companion object {
        val all = listOf(HowToBar(null, 1)) + LevelMap.hurdleOrder.mapIndexed { i, hurdle -> HowToBar(hurdle, i + 2) }
    }
}
