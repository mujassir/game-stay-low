# Stay Low: badge ideas

Written December 2, 2026 from the code of 1.1.0 (3). This is a proposal: nothing here is built. Targets and rewards are starting points to tune.

## Purpose

Badges should reward **how** someone plays. Missions already reward **how much** they play (levels, rounds, hours, rings), so a "Reach level 20" badge would repeat a mission.

| | Missions | Badges |
|---|---|---|
| Question | What should I do today? | What kind of player am I? |
| Reward | Rings, gems | Status, a look |
| Feeling | Progress | Surprise and pride |

## Today

- Game Center: three achievements, for surviving 30, 60 and 120 seconds. They are reported at the end of a round and only if the player is signed in then; a round played signed out is not sent later.
- Missions: 4 daily, 5 weekly and 27 overall.
- In-game badges: none. The red dots on Missions count rewards to claim.

## Badge list

Set 1 is the suggested first release (12 badges).

| Badge | How to earn | Set |
|---|---|---|
| **Skill** | | |
| Six Pack | Land safely from a 6× combo | 1 |
| Cold Blood | Land three 4× or higher combos in one round | 1 |
| Low Rider | 20 landings in a row in the green zone (bottom half of the screen) | 1 |
| Close Call | Get out of the red zone (top quarter) 5 times in one round | 1 |
| Double Trouble | Play 60 seconds of one round with 2× active | 1 |
| **Style** | | |
| One Life | Reach level 10 without a Resume | 1 |
| Pacifist | Reach level 10 without using Burst | 1 |
| Last Breath | Use Burst while the ball is in the red zone | 1 |
| Purist | Reach level 5 without collecting a ring | Later: play-test first, rings sit on most paths |
| **Discovery** (hidden until earned) | | |
| First Gem | Find a gem on a bar | 1 |
| Rock Bottom | End a round on the saw at the bottom | 1 |
| Comeback | Resume, then beat your best score in that round | 1 |
| Blacksmith | Use the hot forge 7 days in a row | Later |
| **Dedication** | | |
| Full Week | Claim day 7 of the daily gift (the one forgiven missed day is fine) | 1 |
| Clean Sweep | Claim every daily mission in one day | Later |
| Completionist | Earn every other badge | Later |

No badges for daily login, rounds played or hours: missions cover them.

## Tiers

Bronze, Silver and Gold for three that can grow; the rest are one-offs.

| Badge | Bronze | Silver | Gold |
|---|---|---|---|
| Combo Master (safe 6× landings, all time) | 1 | 25 | 100 |
| One Life (level without a Resume) | 5 | 10 | 20 |
| Survivor (seconds in one round) | 60 | 120 | 300 |

Combo Master replaces Six Pack, and One Life is already in set 1. Survivor is extra, so set 1 becomes 13 if it is included.

## Rewards

- Best: a trail, burst effect or title that can't be bought with gems, linked to the looks idea in [gem-ideas.md](gem-ideas.md).
- Or small gems, once: about 2, 5 and 10 per tier. Overall missions already pay 652 gems, so badges shouldn't become a second gem source.
- Nothing is fine for hidden, funny badges.

## Where players see them

1. A short banner at Game Over, not during play.
2. A Badges grid with locked badges as outlines plus current progress, as a tab inside Leaderboard (no sixth main menu button).
3. One "almost there" line on Game Over, such as "2 landings from Low Rider".

## In-game first, Game Center second

- In-game works offline and without sign-in.
- Mirror the best 10 to 12 to Game Center so friends can see them. Apple's limit is 100 achievements and 1,000 points in total, at most 100 points each.
- Each Game Center achievement needs a name, descriptions, an image and points in App Store Connect.
- The review notes and the privacy page say three survival achievements, and the website lists them. Update all of these in the same release.
- Do this after 1.1.0 is approved, so its review notes stay true.

## What it needs in code

| Need | State |
|---|---|
| Rings, gems, magnets, rounds, best level, best score, play time | Counted already |
| Combo that landed, with its size | Not counted: `skipStreak` resets on landing |
| Landings in a row in the green zone | Not counted |
| Red zone escapes | Not counted: `ballZone` gives the zone |
| Seconds with 2× active | Not counted |
| Burst used in a round | `blastUses` exists per round, but stops counting at 2, so use a yes/no flag |
| Resume used in a round | `resumesUsed` goes back to 0 when the price tier changes, so a separate flag is needed |
| Cause of death | `diedAtBottom` |
| Hot forge days in a row | Only the last day is saved |

- Existing totals can award badges at once; new counters start from zero.
- Saved data would be a new on-device key. The privacy page's list of what stays on the device would need badge progress added.

## Decisions needed

- The first set (12 suggested)
- Rewards: looks, gems or nothing
- Whether to mirror to Game Center, and which ones
- Where the Badges screen lives

## Related

- [missions.md](missions.md), [gem-ideas.md](gem-ideas.md)
- Code: `StayLow/Game/GameScene.swift`, `StayLow/GameCenter/GameCenterManager.swift`
