# Plan: two new Game Center leaderboards for 1.3.0

Written December 7, 2026 against `develop` at 57496a1 (1.2.0 work). Picked from [leaderboard-ideas.md](leaderboard-ideas.md). Nothing here is built or created in App Store Connect yet.

## Why 1.3.0, not 1.2.0

`release/1.2.0` is frozen (review and crash fixes only). Each new board needs code, a build, testing and Apple's approval with a version, and a leaderboard ID can't be deleted once it has been submitted. So these come with 1.3.0, built on `develop`.

## The boards

| Display name | Leaderboard ID | Value sent | Source in code |
|---|---|---|---|
| Highest Score | `staylow_high_score` | Final points of the run | `score` |
| Rings in One Game | `staylow_rings_run` | Rings picked up in the run | `ringsCollected` |

The existing **Longest Survival** (`staylow_survival_seconds`) stays as it is.

Why these two:
- Both values already exist in `GameScene` and reset at each new run.
- Shop items don't inflate them. The Ring Doubler's extra rings go to `bonusRings`, not `ringsCollected`, and Head start raises the level and speed but not the points.
- They are single-run boards, so new players can compete (Apple advises against all-time totals).

## Rules

1. **Resume and Auto Burst count.** A run saved by Resume or by Auto Burst keeps its score, rings and time, like Longest Survival today. Gems and rings can only be earned in play, not bought, so this isn't pay-to-win. Look again once real scores arrive; a "No-Resume High Score" board is the fallback ([leaderboard-ideas.md](leaderboard-ideas.md), Later ideas).
2. **Send once per run**, when the run is finalized or recovered, as survival is sent today. Never at death as well.
3. **Skip points not yet banked at death don't count.** `score` already works this way.
4. **Burst scores every bar in play,** including bars below the screen. This adds to Highest Score; accept it for now (open point 5 in the ideas doc).

## App Store Connect setup

Create both boards under Game Center → Leaderboards → +.

| Field | Value |
|---|---|
| Type | Classic |
| Score format | Integer |
| Score submission type | Best Score |
| Sort order | High to Low |
| Score range | Leave empty |
| Image | Optional, 1024 × 1024 |

English (U.S.) localization:

| Board | Display name | Description | Suffix (singular / plural) |
|---|---|---|---|
| `staylow_high_score` | Highest Score | Your best score in a single game. | point / points |
| `staylow_rings_run` | Rings in One Game | Most rings collected in a single game. | ring / rings |

Then add both to the 1.3.0 version for review. Set the order to Highest Score, Longest Survival, Rings in One Game; keep Longest Survival as the default unless you decide otherwise (see Decisions).

## Code changes

| File | Change |
|---|---|
| `StayLow/GameCenter/GameCenterIDs.swift` | Add `leaderboardHighScore = "staylow_high_score"` and `leaderboardRingsRun = "staylow_rings_run"`. |
| `StayLow/GameCenter/GameCenterManager.swift` | Replace `submitSurvival(seconds:)` with `submitRun(seconds:score:rings:)`. Send each value to its own board; skip a value of 0. |
| `GameCenterManager.swift` | Pending scores: today one key, `pendingSurvivalSeconds.v2`, holds the best unsent survival time. Change it to one best-value key per board (for example `pendingScores.v1`, a dictionary from leaderboard ID to value), keep the higher value on each failure or while signed out, and send all of them in `flushPendingScore()`. Read the old key once and move it over, so a time queued by 1.2.0 isn't lost. |
| `StayLow/Game/GameScene.swift` → `saveRunResult()` | Add `"rings": ringsCollected` to the saved dictionary, so a run recovered after an app kill sends it. The guard `score > 0` stays. |
| `GameScene.swift` → `recoverSavedRun()` and `finalizeRunIfNeeded()` | Call `submitRun(seconds:score:rings:)` instead of `submitSurvival`. Achievements are unchanged. |
| `GameCenterManager.refreshPlayerDetails()` | Unchanged unless the Settings card should show the Highest Score rank (see Decisions). |

The Leaderboard screen's **Game Center Boards** button already opens the Game Center leaderboard list (`presentLeaderboards()`), so the new boards appear there without a new screen.

## Testing

On a TestFlight or development build, signed in to a sandbox Game Center account:

1. Play a run with rings and points. After Game Over, all three boards show the run: time, points, rings.
2. Play signed out, then sign in: the queued values are sent to all three boards.
3. Close the app on Game Over, reopen it: the recovered run reaches all three boards once.
4. Use a Ring Doubler: Rings in One Game shows the rings picked up, not the doubled amount.
5. Use Resume and Auto Burst in a run: the boards show the whole run.
6. Update from 1.2.0 with a survival time queued (play signed out on 1.2.0, then install 1.3.0 and sign in): the time is still sent.
7. Before submitting: Game Center → Leaderboards → ⋯ → Delete Test Data.

## Docs to update when it's built

- `review-notes.md` section 4: "three leaderboards (highest score, longest survival time, most rings in one game) and three survival achievements".
- `review-readiness.md`, `APP_STORE_CHECKLIST.md` (it still says Integer / "Seconds Survived" for the survival board; it is Elapsed Time / "Longest Survival"), `metadata.md` and `whats-new.md` for 1.3.0.
- `leaderboard-ideas.md`: mark these two as built.

## Decisions for you

1. **IDs.** `staylow_high_score` and `staylow_rings_run` are permanent once submitted. Confirm or rename them before creating anything.
2. **Default board and Settings card.** Longest Survival is the default board and the rank on the Settings → Game Center card. Highest Score is what most players look for; it could become the default, with the card showing its rank.
3. **What's New text** for 1.3.0 (your wording).

## Later

From [leaderboard-ideas.md](leaderboard-ideas.md):
- Ring Collector (all time): check whether 1.2.0's iCloud sync keeps the ring count through a reinstall first.
- Bars Passed and Bars Skipped: need new counters.
- Weekly High Score (a recurring board) once Highest Score has players.
