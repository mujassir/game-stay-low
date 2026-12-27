# Stay Low: Game Center leaderboard ideas

Written December 2, 2026 from 1.0.0 (3); checked again the same day against the code of 1.1.0 (3). This is a proposal: nothing here is built or created in App Store Connect yet, except the existing survival leaderboard.

**Next:** Highest Score and Rings in One Game are planned for 1.3.0 in [leaderboards-1.3.0.md](leaderboards-1.3.0.md).

## Fixed: the survival board received points, not seconds

Builds up to 1.0.0 (3) sent the points total to `staylow_survival_seconds`. Since 1.1.0 (1) the app sends whole seconds survived, on game over and when recovering a run after an app kill, and drops any points still queued by an older build.

Not yet checked against Game Center. Before relying on it: submit a run on a real device and confirm the board shows the right time (it is set to elapsed time), and remove any wrong entries older builds left on the board, because Best Score keeps the highest.

The setup docs also disagree: `APP_STORE_CHECKLIST.md` says Integer / "Seconds Survived"; `review-readiness-build3.md` says elapsed time / "Longest Survival".

## Recommended set

| # | Display name | Leaderboard ID | Value submitted | Ready in code? |
|---|---|---|---|---|
| 1 | Highest Score | `staylow_high_score` | Final points of the run | Yes: `score` |
| 2 | Ring Collector | `staylow_rings_lifetime` | All rings picked up, all runs | Yes: Missions already count it |
| 3 | Rings in One Game | `staylow_rings_run` | Rings picked up in one run | Yes: `ringsCollected` |
| 4 | Bars Passed | `staylow_bars_passed_run` | Bars cleared in one run | Nearly: see definition |
| 5 | Bars Skipped | `staylow_bars_skipped_run` | Skips banked by a safe landing in one run | No: needs new counters |
| 6 | Longest Survival | `staylow_survival_seconds` | Seconds in one run | Yes: `elapsed` |

Assumption: "Ring Collector (Max All time)" means the lifetime total, since "per game" is listed separately. Bars Passed and Bars Skipped are single-run boards, so skill counts more than hours played.

## Definitions

**Highest Score.** `score` at the end of the run. Skip points still pending at death don't count.

**Ring Collector (lifetime).** Every ring picked up, including by Magnet. Don't use `LocalLeaderboard.totalRings`: it is a spendable balance that drops on ring resumes and in the Forge, and includes mission rewards and the daily and welcome gifts. Use `ChallengeStore.shared.progress.overall.rings`, which the "Collect 25,000 rings" mission uses: it adds 1 per pickup in play, never goes down, and leaves out gifts, rewards and the welcome bonus. It starts at 0 when Missions first run on the device, so rings picked up before 1.1.0 are not in it.

**Rings in One Game.** `ringsCollected`, reset at each new run and kept through Resume.

**Bars Passed.** Bars landed on plus bars skipped, each counted once (the starter and rescue bars are excluded). `barsCleared` no longer counts bars Burst destroys. It still counts bars skipped without a safe landing, so add a separate counter if those shouldn't count. Keep `barsCleared` for levels.

**Bars Skipped.** Bars passed without landing on them. Count them as pending, then add them to the total when skip points bank and drop them when they are discarded, so the board follows the same rule as the combo: no safe landing, no credit.

## Rules to settle before building

1. **Resume.** A player's first 5 resumes ever cost 250 rings, the next 2 cost 5 gems each, and later ones 10 gems; the 250 and 10 double with each resume in the same run. There is no limit, but it gets expensive quickly. Score, rings, bars and time all carry over. Recommendation: count Resume runs at launch, because rings and gems can only be earned, not bought, and review after real data arrives.
2. **Skip farming after Burst (fixed).** Burst now puts the ball on the next bar, and the gold catch line is never shown any more (`showVirtualFloor()` has no caller), so there is nothing to farm on it.
3. **Magnet (settled).** The level-up magnet is now a game rule: one on every second level-up (levels 3, 5, 7…). Random magnets still start at level 5.
4. **When runs count (fixed).** Quitting from Pause records the run, and a run lost to an app kill on Pause or Game Over is recorded at the next launch. Scores are still sent when the player leaves Game Over, once per run. Don't also submit at death: if challenges are added, that could count as two attempts ([challenge-ideas.md](challenge-ideas.md)).
5. **Burst points (open).** Burst scores every bar in play, including bars below the screen. This affects Highest Score.
6. **Overlapping touches (fixed in 1.1.0 (3)).** A second finger was ignored while the first was down. Scores from earlier builds were set with the old controls; there is no need to reset the board for that.

## App Store Connect setup

Use these for every board in the set:

| Field | Value |
|---|---|
| Type | Classic |
| Score format | Integer (Longest Survival: elapsed time, to the second) |
| Score submission type | Best Score |
| Sort order | High to Low |
| Score range | Leave empty (narrowing it later permanently loses scores outside it) |
| Image | Optional; 1024 × 1024 RGB .png or .jpg |

English text:

| Board | Description | Score suffix (singular / plural) |
|---|---|---|
| Highest Score | Your best score in a single game. | point / points |
| Ring Collector | Every ring you have ever collected. | ring / rings |
| Rings in One Game | Most rings collected in a single game. | ring / rings |
| Bars Passed | Most bars passed in a single game. | bar / bars |
| Bars Skipped | Most bars skipped in a single game. Land safely to count them. | bar / bars |
| Longest Survival | Longest time survived in a single game. | — |

Apple's rules:

- Leaderboard IDs are permanent, so confirm them before creating anything.
- A board can't be deleted once it is submitted for review or live; it can be archived.
- Each board must be approved before players see it.
- Limit is 100 boards per app without sets.

Sources: [Manage leaderboards](https://developer.apple.com/help/app-store-connect/configure-game-center/configure-leaderboards), [Leaderboards reference](https://developer.apple.com/help/app-store-connect/reference/leaderboards/). How a submitted number maps to elapsed time wasn't stated there: check with a sandbox score.

## Build notes

- `GameCenterIDs.swift`: add the five IDs.
- `GameCenterManager.submitScore`: take a leaderboard ID and value, and keep one pending value per board for offline play (today there is one shared key).
- `GameScene`: add the passed and skipped counters, reset them in `resetGame()`.
- `saveRunResult()` keeps only score, level and seconds. Add each new board's value there, or a run recovered after an app kill won't submit it.
- Submit from `finalizeRunIfNeeded()` and `recoverSavedRun()`, where survival is sent today.
- Lifetime rings live with the mission progress in UserDefaults, so a reinstall or a second iPhone restarts the count. Best Score keeps the old record, but the total stops moving until it is beaten. Fix: on sign-in, start from the larger of the local count and the player's Game Center entry.
- Players see all boards in the Game Center leaderboard view that the app already opens; no new screen is needed.
- Update `review-notes.md` section 4, `review-readiness.md`, `metadata.md`, `README.md` and `APP_STORE_CHECKLIST.md`. Their single-leaderboard wording goes out of date.

## Suggested order

1. Add Highest Score (the survival value is fixed).
2. Add Rings in One Game and Ring Collector (both values are ready).
3. Add Bars Passed and Bars Skipped.

## Later ideas

- **Weekly High Score**: a recurring board with a 7-day reset, so new players can compete (Apple allows up to 30 days).
- **Highest Level**: `level` at the end of a run; Missions already keep the best one (`overall.bestLevel`). Close to Bars Passed, since a level is 20 cleared bars.
- **Best Combo Landing**: most skip points banked by one landing.
- **Most Rounds** and **Time Played**: Missions already count both (`overall.rounds`, `overall.seconds`). They reward time spent more than skill.
- **Magnets Collected**: lifetime count is ready (`overall.magnets`); a one-game count needs a new counter.
- **No-Resume High Score**: if Resume turns out to decide the main board.
