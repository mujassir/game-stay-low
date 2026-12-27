# Game Center: achievement localizations (en-US)

Each achievement in App Store Connect needs an English (U.S.) localization with an image before it can go live.
Images are in `achievements/` (1024×1024 PNG, no alpha). Challenge images are in `challenges/` (3840×2160).

Regenerate the art with `python3 gc_art.py <out-dir> [ach|ch|all]`.

## New achievements (created, no localization yet)

| Achievement ID | Points | Name | Before earned | After earned | Image |
|---|---|---|---|---|---|
| staylow_games_10 | 10 | Warming Up | Play 10 games. | You played 10 games of Stay Low. | achievements/staylow_games_10.png |
| staylow_games_100 | 25 | Regular | Play 100 games. | You played 100 games of Stay Low. | achievements/staylow_games_100.png |
| staylow_games_1000 | 50 | Devoted | Play 1,000 games. | You played 1,000 games of Stay Low. | achievements/staylow_games_1000.png |
| staylow_score_100k | 25 | Six Figures | Score 100,000 points in one game. | You scored 100,000 points in one game. | achievements/staylow_score_100k.png |
| staylow_score_1m | 75 | Millionaire | Score 1,000,000 points in one game. | You scored 1,000,000 points in one game. | achievements/staylow_score_1m.png |
| staylow_rings_500 | 20 | Ring Collector | Collect 500 rings in one game. | You collected 500 rings in one game. | achievements/staylow_rings_500.png |
| staylow_rings_1000 | 50 | Ring Hoard | Collect 1,000 rings in one game. | You collected 1,000 rings in one game. | achievements/staylow_rings_1000.png |
| staylow_sprint_25k | 30 | Fast Start | Score 25,000 points in the first 60 seconds of a game. | You scored 25,000 points in the first 60 seconds. | achievements/staylow_sprint_25k.png |
| staylow_chain_5 | 15 | Leap of Faith | Skip 5 bars in one drop. | You skipped 5 bars in one drop. | achievements/staylow_chain_5.png |
| staylow_chain_10 | 40 | Free Fall | Skip 10 bars in one drop. | You skipped 10 bars in one drop. | achievements/staylow_chain_10.png |
| staylow_onelife_250k | 50 | No Second Chances | Score 250,000 points in one game without using a resume. | You scored 250,000 points without a resume. | achievements/staylow_onelife_250k.png |
| staylow_drop_3000 | 15 | Big Drop | Score 3,000 points in one landing. | You scored 3,000 points in one landing. | achievements/staylow_drop_3000.png |
| staylow_drop_10000 | 40 | Sky Dive | Score 10,000 points in one landing. | You scored 10,000 points in one landing. | achievements/staylow_drop_10000.png |

All are Hidden: No, Repeatable: No. Points: 85 existing + 445 new = 530 of 1,000.

## Existing achievements (replace image only)

| Achievement ID | Image |
|---|---|
| staylow_survive_30 | achievements/staylow_survive_30.png |
| staylow_survive_60 | achievements/staylow_survive_60.png |
| staylow_survive_120 | achievements/staylow_survive_120.png |

## Challenges (default image)

| Challenge | Image |
|---|---|
| High Score | challenges/staylow.challenge.highscore.png |
| Rings | challenges/staylow.challenge.rings.png |
| Survival | challenges/staylow.challenge.survival.png |
| 60-Second Sprint | challenges/staylow.challenge.sprint60.png |
| Chain Leap | challenges/staylow.challenge.chainleap.png |
| One Life | challenges/staylow.challenge.onelife.png |
| Biggest Drop | challenges/staylow.challenge.biggestdrop.png |

## Code

Every achievement is read from a leaderboard value (`StayLow/GameCenter/AchievementRules.swift`), using the same per-run values the boards get:

| Board | Achievements |
|---|---|
| Longest Survival (seconds) | survive_30, survive_60, survive_120 |
| Games Played (lifetime; runs of 5 s or more) | games_10, games_100, games_1000 (partial progress shown) |
| Highest Score | score_100k, score_1m |
| Rings in One Game | rings_500, rings_1000 |
| 60-Second Sprint (score at 60 s) | sprint_25k |
| Chain Leap (bars skipped in one safe drop) | chain_5, chain_10 |
| One Life (score at the first death) | onelife_250k |
| Biggest Drop (points banked in one landing) | drop_3000, drop_10000 |

They are reported after every run, when scores queued while signed out are sent, and at sign-in from the player's bests on each board, so earlier runs count. Playground runs are never recorded. The thresholds are estimates from the scoring curve (about 48k points at 60 s, about 1.28M at level 24).
