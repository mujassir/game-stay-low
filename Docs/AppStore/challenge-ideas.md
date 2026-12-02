# Stay Low: Game Center challenge ideas

Written December 2, 2026 from 1.0.0 (3) and Apple's docs; the game facts were checked again the same day against the code of 1.1.0 (3). This is a proposal: no Game Center challenge is built or created in App Store Connect.

The in-app Daily / Weekly / Overall goals are now called **Missions** (`StayLow/Game/Challenges.swift`) so they aren't confused with Game Center challenges. Missions run on the device, pay rings or gems, and don't use Game Center, so they need no Game Center setup or review submission. They already reward reaching levels, collecting rings, playing time and rounds, so the challenges below are best kept to single-game contests between friends. Full mission goals and rewards: [missions.md](../missions.md). Boards and fixes are in [leaderboard-ideas.md](leaderboard-ideas.md).

## How challenges work

- Friends compete for the best score on a leaderboard, and the system crowns the winner. Apple documents no fixed-goal option, so "collect 100 rings" is an achievement.
- Every challenge needs an active leaderboard. The game submits scores as usual; there is no separate challenge submit call.
- On a classic leaderboard the choices are 1 day, 3 days or 1 week. Those are options on one challenge, not three challenges.
- Limit: 20 challenges per app. Creating all 20 ideas below would leave no room.
- Apple advises against all-time totals, because they disadvantage new players. Keep **Ring Collector (lifetime)** a leaderboard only.

## 20 challenge ideas

All scores are for one game, and higher wins except #20. "Counter" means new tracking code. The last column is the work for the score value; the leaderboard and submit call are extra.

### Core

| # | Name | Score | Description | Work |
|---|---|---|---|---|
| 1 | High Score Duel | Final points | Score more than your friends in one game. | Ready: `score` |
| 2 | Ring Rush | Rings picked up | Grab the most rings in one game. | Ready: `ringsCollected` |
| 3 | Last Ball Standing | Seconds survived | Survive the longest: don't touch the top or the saw at the bottom. | Ready: `elapsed` |
| 4 | Bar Hopper | Bars landed on or skipped | Pass the most bars in one game. | Counter (`barsCleared` no longer counts Burst bars, but it does count bars dodged without a safe landing) |
| 5 | Skip Master | Skips banked by a landing | Skip the most bars and land safely. | Counters |

### Combos and landings

| # | Name | Score | Description | Work |
|---|---|---|---|---|
| 6 | Biggest Drop | Skip points banked in one landing | Bank the biggest combo in a single landing. | Counter at landing |
| 7 | Combo King | Landings that bank a 6× combo | Land the most 6× combos. | Counter |
| 8 | Chain Leap | Bars skipped in one drop | Skip the most bars in one drop, then land. | Counter (`skipStreak` counts every bar; it resets on landing) |
| 9 | Green Machine | Landings in the lower half | Make the most landings in the green zone. | Counter (`isInBonusZone`, the lower half) |
| 10 | Smooth Rider | Landings in a row with no skip | Land on bar after bar without skipping one. | Counter |

### Power-ups

| # | Name | Score | Description | Work |
|---|---|---|---|---|
| 11 | Double Trouble | Points earned while 2× is active | Score the most points with 2× on. | Counter |
| 12 | Fast Lane | Seconds with 2× active | Survive the longest at double speed. | Counter |
| 13 | Burst Boss | Bursts used | Set off the most Bursts in one game. | Counter (`blastUses` stops at 2) |
| 14 | Magnet Haul | Rings pulled in by Magnet | Pull in the most rings with Magnet. | Counter in `vacuumRingsOnBar` (since 1.1.0 (4) it also takes rings from bars already passed) |
| 15 | Bare Hands | Points with no Burst, 2×, Magnet or Slowdown used | Set a high score with no power-ups. | Flag; submit only clean runs |

### Sprints and nerve

| # | Name | Score | Description | Work |
|---|---|---|---|---|
| 16 | 60-Second Sprint | Banked points at 60 seconds of play | Score the most in your first 60 seconds. | Snapshot at `elapsed` = 60 |
| 17 | Ring Sprint | Rings at 60 seconds of play | Grab the most rings in your first 60 seconds. | Snapshot |
| 18 | One Life | Points up to the first death, top or bottom | Set a high score without Resume. | Snapshot at first death, in `kill(atBottom:)` |
| 19 | Red Line | Seconds in the top quarter of the screen | Spend the longest near the red line. | Counter (`ballZone` = `.topRed`) |
| 20 | Race to Level 5 | Seconds to reach level 5, lowest wins | Reach level 5 the fastest. | Snapshot; submit only if reached |

For the sprints, `elapsed` already stops during pause and countdown. A game that ends earlier uses its final value.

## Recommended first five

1. **High Score Duel (1)**: the clearest contest, and its value is ready.
2. **Ring Rush (2)**: its value is ready.
3. **Last Ball Standing (3)**: the board exists and now receives seconds.
4. **60-Second Sprint (16)**: short, and Resume and ring banks matter less.
5. **Chain Leap (8)**: rewards the game's main skill.

Next: 18, 6, 9, 11 and 4. The Burst and magnet points that held back 5, 7, 14 and 20 are settled below; they still need their counters.

## Settle first

- **Survival value (fixed since 1.1.0 (1)).** The survival leaderboard now receives seconds. Remove any points entries left from older builds before #3.
- **Burst farming (fixed).** Burst now puts the ball on the next bar, and the gold catch line is never shown any more (`showVirtualFloor()` has no caller).
- **Burst points (open).** Burst scores every bar in play, including bars below the screen, so it can pay a lot at the start of a run. This affects 1 and 16.
- **Magnet (settled).** The level-up magnet is now a game rule: one on every second level-up (levels 3, 5, 7…). It counts for 2 and 14.
- **Burst and levels (fixed).** Burst-cleared bars no longer count toward levels, so #20 is fair.
- **Resume.** A player's first 5 resumes ever cost 250 rings, the next 2 cost 5 gems each, and later ones 10 gems; the 250 and 10 double with each resume in the same run. There is still no limit, so players with a big bank get more tries. Consider One Life (#18) as the fair version.
- **When to submit (mostly fixed).** Apple says to submit the latest score of each attempt when gameplay ends, after any revive decision. Today's submit on leaving Game Over fits that. Quitting from Pause now records the run, and a run lost to an app kill on Pause or Game Over is sent at the next launch. That saved run holds only score, level and seconds, so add any new value to it. Send each attempt once: submitting at death and again after Resume could count as two attempts.
- **Overlapping touches (fixed in 1.1.0 (3)).** A second finger now steers right away. Use a build with this fix as the minimum game version, so everyone competes with the same controls.
- **Best score per attempt.** Apple wants each attempt's latest score. Don't filter to personal bests in code. The offline store keeps only the best pending value, so check how late scores behave in challenges.

## App Store Connect setup

| Field | Value |
|---|---|
| Reference name | Same as the display name |
| Challenge ID | `staylow.challenge.<name>`, e.g. `staylow.challenge.highscore`; permanent |
| Leaderboard | One per challenge; whether several can share one isn't stated |
| Leaderboard submission type | Best Score |
| Leaderboard type | Classic for 1-day, 3-day and 1-week choices |
| Repeatable | Decide per challenge: see below |
| Image | 3840 × 2160 RGB .png or .jpg, no transparency |
| Minimum game version | The build that first submits correct values |

Apple allows alphanumerics, spaces and periods in challenge IDs, so these use periods, not the underscores in the leaderboard IDs.

**Repeatable.** Non-repeatable challenges allow one try, and the current leaderboard score carries in. Repeatable ones allow 1, 3 or unlimited tries, and older scores don't count, which is fairer. Apple's GameKit page says repeatable needs a recurring leaderboard, while the reference page pairs tries with a 1-day length. Check this in App Store Connect before creating boards, because a board's type decides the available durations.

**Review.** Challenges must be approved. The first time, submit them in the same submission as the app version; later ones can go alone.

## App work

- The challenge APIs need iOS 26; the app supports iOS 17. Guard new calls with `if #available(iOS 26, *)`.
- The core adoption need is an active leaderboard. An in-app button is optional: `GKAccessPoint.shared.triggerForPlayTogether()` opens the system challenge list, and `trigger(challengeDefinitionID:)` opens one challenge.
- New counters reset in `resetGame()` and survive Resume, except #18. Submit them from `finalizeRunIfNeeded()`.
- A mission counter is not a challenge score: `pendingPlay` is cleared every 2 seconds of play, so one-game counts need their own variable.
- Update `review-notes.md`, `metadata.md` and the readiness doc before submitting.

## Sources

- [Creating engaging challenges from leaderboards](https://developer.apple.com/documentation/gamekit/creating-engaging-challenges-from-leaderboards)
- [Choosing a leaderboard for your challenges](https://developer.apple.com/documentation/gamekit/choosing-a-leaderboard-for-your-challenges)
- [GKChallengeDefinition](https://developer.apple.com/documentation/gamekit/gkchallengedefinition)
- [Challenges reference](https://developer.apple.com/help/app-store-connect/reference/challenges/)
- [Manage challenges](https://developer.apple.com/help/app-store-connect/configure-game-center/manage-challenges)
- [Submit Game Center components](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-game-center-components)

The App Store Connect help pages (the last three) were read through an automated summary, so confirm limits and field rules in App Store Connect.
