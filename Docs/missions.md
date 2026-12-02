# Stay Low — Missions

Source of truth: `StayLow/Game/Challenges.swift`  
UI: Main menu → **Missions** (`StayLow/UI/ChallengesView.swift`)

Missions are **on-device** goals (not Game Center). Completing one unlocks a **Claim** button that pays **rings** or **gems** into the local banks. A red badge shows how many are ready to claim.

## Rules

| Period | Reset | Notes |
|--------|--------|--------|
| **Daily** | Local midnight | Unclaimed rewards are lost when the day rolls |
| **Weekly** | Monday (local, Gregorian week) | Unclaimed rewards are lost when the week rolls |
| **Overall** | Never | Each mission can be claimed **once** |

- Progress is saved in `UserDefaults` (`challenges.progress.v1`).
- Clock rolled backward does not reopen a claimed period.
- **Overall** has sub-tabs: **Levels → Time → Rounds → Collect** (Play Time / Play rounds / Collections).

### Special metrics

| Metric | How it works |
|--------|----------------|
| **Beat your max level** (Daily) | Freezes your best level at the start of the day. Goal = that level + 1. |
| **Beat your max level 2 times** (Weekly) | Freezes your best level at the start of the week. Counts distinct **runs** that reach that level + 1. Continues in the same run do not add a second count. |
| **Days since install** | Calendar days from install day to today (not “days played”). |
| **Play on N days** | Distinct local calendar days with any recorded play time. |
| **Play rounds** | Incremented when a new run starts (`startPlay`). |
| **Magnets** | Counted when a magnet pickup is collected in play. |

---

## Daily (4)

| ID | Goal | Target | Reward |
|----|------|--------|--------|
| `d.play1m` | Play for 1 minute | 60 seconds | **500 rings** |
| `d.rings1000` | Collect 1,000 rings in a day | 1,000 rings | **1 gem** |
| `d.game500` | Collect 500 rings in a single game | 500 rings (best game that day) | **1 gem** |
| `d.nextMax` | Beat your max level | Start-of-day max + 1 | **2 gems** |

**Daily total if all claimed:** 500 rings + 4 gems

---

## Weekly (5)

| ID | Goal | Target | Reward |
|----|------|--------|--------|
| `w.days4` | Play 4 days in a row | 4 consecutive play days | **5 gems** |
| `w.play30m` | Play for 30 minutes | 1,800 seconds | **3 gems** |
| `w.rings3000` | Collect 3,000 rings in play | 3,000 rings | **3 gems** |
| `w.rounds25` | Play 25 rounds | 25 rounds | **1,500 rings** |
| `w.beatMax2` | Beat your max level 2 times | 2 runs above start-of-week max | **5 gems** |

**Weekly total if all claimed:** 1,500 rings + 16 gems

---

## Overall

Claim once each. Sub-tabs below match the in-app order.

### Levels (10)

| ID | Goal | Target | Reward |
|----|------|--------|--------|
| `o.level5` | Reach level 5 | Level 5 | **1 gem** |
| `o.level10` | Reach level 10 | Level 10 | **3 gems** |
| `o.level15` | Reach level 15 | Level 15 | **8 gems** |
| `o.level20` | Reach level 20 | Level 20 | **15 gems** |
| `o.level25` | Reach level 25 | Level 25 | **20 gems** |
| `o.level30` | Reach level 30 | Level 30 | **25 gems** |
| `o.level35` | Reach level 35 | Level 35 | **30 gems** |
| `o.level40` | Reach level 40 | Level 40 | **35 gems** |
| `o.level45` | Reach level 45 | Level 45 | **40 gems** |
| `o.level50` | Reach level 50 | Level 50 | **50 gems** |

**Levels total:** 227 gems

### Play Time (8)

| ID | Goal | Target | Reward |
|----|------|--------|--------|
| `o.installed15` | 15 days since you installed | 15 days | **5 gems** |
| `o.installed30` | 30 days since you installed | 30 days | **10 gems** |
| `o.installed60` | 60 days since you installed | 60 days | **20 gems** |
| `o.installed180` | 180 days since you installed | 180 days | **40 gems** |
| `o.days30` | Play on 30 days | 30 play days | **20 gems** |
| `o.play10h` | Play for 10 hours | 36,000 seconds | **20 gems** |
| `o.play24h` | Play for 24 hours | 86,400 seconds | **35 gems** |
| `o.play100h` | Play for 100 hours | 360,000 seconds | **80 gems** |

**Play Time total:** 230 gems

### Play rounds (6)

| ID | Goal | Target | Reward |
|----|------|--------|--------|
| `o.rounds100` | Play 100 rounds | 100 rounds | **5 gems** |
| `o.rounds500` | Play 500 rounds | 500 rounds | **15 gems** |
| `o.rounds1000` | Play 1,000 rounds | 1,000 rounds | **30 gems** |
| `o.rounds5000` | Play 5,000 rounds | 5,000 rounds | **50 gems** |
| `o.score100k` | Score 100,000 in a round | 100,000 points | **15 gems** |
| `o.score1m` | Score 1 million in a round | 1,000,000 points | **50 gems** |

**Play rounds total:** 165 gems

### Collections (3)

| ID | Goal | Target | Reward |
|----|------|--------|--------|
| `o.rings25k` | Collect 25,000 rings in play | 25,000 rings | **15 gems** |
| `o.gems50` | Find 50 gems in play | 50 gems found | **10,000 rings** |
| `o.magnets50` | Collect 50 magnets | 50 magnet pickups | **15 gems** |

**Collections total:** 10,000 rings + 30 gems

---

## Reward totals (all Overall claimed once)

| Category | Rings | Gems |
|----------|------:|-----:|
| Levels | — | 227 |
| Play Time | — | 230 |
| Play rounds | — | 165 |
| Collections | 10,000 | 30 |
| **Overall total** | **10,000** | **652** |

Plus recurring Daily / Weekly payouts above.

---

## Related

- Game Center (separate from Missions): [AppStore/challenge-ideas.md](AppStore/challenge-ideas.md), [AppStore/leaderboard-ideas.md](AppStore/leaderboard-ideas.md)
- Progress / claim logic: `StayLow/Game/ChallengeStore.swift`
