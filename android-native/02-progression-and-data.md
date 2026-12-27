# Stay Low for Android: progression, economy and saved data

Source: `StayLow/Game/` (`LevelMap`, `LevelProgress`, `Hearts`, `RingEconomy`, `DailyStreak`, `LocalLeaderboard`, `ShopCatalog`, `ShopStore`, `Challenges`, `ChallengeStore`, `AppSettings`, `CloudSync`), as of 1.5.3 (6). Screens are in [03](03-screens.md).

Two currencies, **rings** and **gems**. Both are earned in play only. There are no purchases, no ads and no analytics.

## 1. Earning and spending

| Source | Pays |
|---|---|
| Rings and gems collected in runs | 1 each (2 with a doubler) |
| First tutorial finished | 500 rings + 10 gems, once |
| Daily gift | 250, 250, 250, 300, 300, 350, 1,250 rings for days 1–7 |
| Missions | Section 5 |
| Map levels | 10 rings per new star; boss rewards in section 2 |
| Forge | 1,000 rings → 10 gems for the first forge of the day, 5 gems after |
| Matches | See [04](04-multiplayer-and-server.md) |

| Spent on | Price |
|---|---|
| Resume, first 5 ever | 250 rings, doubling with each resume in the same run |
| Resume, next 2 ever | 5 gems flat |
| Resume, later | 10 gems, doubling with each resume in the same run |
| Refill all hearts | 15 gems |
| Keep a broken streak | 5 gems per missed day |
| Shop | Section 4 |

- When the resume tier changes mid-run, the doubling starts over at the new tier's base price.
- Forge batch: `hot ? 10 + (n − 1) × 5 : n × 5`. "Hot" is the first forge of a local day. A clock moved back doesn't reheat it.
- Rings are banked on pause and on death. Gems are banked when picked up.

### Daily gift

- One claim per local calendar day. After day 7 the next claim is day 1.
- 1–2 missed days: pay 5 gems per missed day to continue, or restart at day 1. More missed days: restart.
- Clock moved back: nothing to claim, and the streak is kept.
- A brand-new install (no scores, no rings, no claim day) counts as having claimed day 1 today, without the rings. The first gift is day 2, tomorrow. The saved flag `dailyClaimIsPlaceholder` keeps this from overwriting a real streak from the cloud.

## 2. The map

116 levels in 10 zones. Every level always has the same layout. All values per level: [reference/levels.md](reference/levels.md).

| Zone | Name | Levels | New hurdle | Stars needed from the zone before |
|--:|---|---|---|--:|
| 1 | Sky | 1–20 | none | 0 |
| 2 | Edges | 21–30 | Side | 45 of 60 |
| 3 | Frost | 31–40 | Icy | 23 of 30 |
| 4 | Spring | 41–50 | Bouncy | 23 |
| 5 | Drift | 51–60 | Moving | 23 |
| 6 | Crumble | 61–70 | Crumbling | 23 |
| 7 | Mud | 71–80 | Sticky | 23 |
| 8 | Flicker | 81–90 | Blinking | 23 |
| 9 | Current | 91–100 | Conveyor | 23 |
| 10 | Boss Rush | 101–116 | none | 23 |

- A zone opens when every level of the zone before is passed **and** it holds enough stars (and that zone was itself open). Inside an open zone, a level opens when the one before is passed.
- **Current level:** the first unpassed level in an open zone, else the last open one.
- **Bosses:** 25, 30, 35 … 100 (bosses 1–16). Boss Rush replays them in order as 101–116 (bosses 17–32) with the same seed and hurdles: speed +20% and bars +30% at 101, and one more percentage point of each per level. The extra bars apply to the boss's base count, before the × 1.5. Their speed cap may pass 400 (540 at level 116).

### Formulas

Use these or copy the table. `d = (n − 1) / 99`.

```
start = 70 + (n−1)×1.4     ramp = 1.8 + 0.8d     cap = min(400, start + 110 + 60d)
boss:   start += 10        ramp ×= 1.3           cap = min(400, cap + 30)
minW = 110 − 35d           maxW = 200 − 60d      levels 12–20: minW −= 8, maxW −= 16
seed = 0x5EED0000 + n × 0x9E3779B9
base bars: n ≤ 5: 15 + (n−1)×5/4    n ≤ 20: 20 + (n−6)×15/14    else 30 + (n−21)×20/79   (integer division)
           boss: round(1.5 × regular(n−1))       from level 6: × 1.5, rounded
```

The cap is worked out from the start speed before the boss's +10. "Rounded" is half away from zero; Kotlin's `roundToInt` agrees for positive numbers.

Hurdle mix by place in the zone (`(n − 21) % 10`): 0–3 older hurdles at 6% each; 4 (first boss) the new one 35%, older 5%; 5–8 the new one 20, 30, 40, 50%, older 6%; 9 (zone boss) the new one 40%, then 20%, 10%, 4%, 4%… for older ones from newest to oldest. Level 100: all eight at 10%. If the total is above 85%, all are scaled down to 85%.

### Stars

```
share = min(1, (collected + 0.5 × left on skipped bars) / appeared)     1 if no rings appeared
```

- ★ pass. ★★ share ≥ 50%. ★★★ share ≥ 60% (levels 1–5), 65% (6–10), 70% (11–20), 75% (21+), **and** no resume, **and** the level's extra goal if it has one. Compare the ★★★ share with a tolerance of 1e-9.
- "Appeared" counts rings on every bar made, including bars still below the screen at the finish.
- `usedBurst` also rules out ★★★, but Burst can't be used on the map.
- Extra goals are on 5, 10, 15, 20, 24, 29, 34 … 99:

| Goal | Rule |
|---|---|
| Combos `[a, b]` | That many separate drops, matched largest to largest |
| Low combo n | A combo ≥ n from a drop that started in the lower half |
| Several combos | `count` drops of ≥ `size` |
| Full bars n | Every ring touched on n bars that had 3+ rings |
| Land on n of a type | Each bar counted once; "special" is any hurdle |
| Stay low (level 94) | Never enter the top quarter |

A combo is 2 or more skipped bars.

### Rewards

- 10 rings per star earned for the first time on that level.
- Boss with ★★ or more: the run's rings and gems again (every pass).
- Boss with ★★★ on the **first pass**: `5 + 2 × (boss − 1)` gems, paid once per level: 5 at level 25 up to 35 at level 100, then 37–67 in Boss Rush.
- Every level passed: title **Champion**. All 348 stars: **Legend**.

### Hearts

5 hearts; one back every 20 min; 15 gems fills all. A try costs a heart only on a level not yet passed, in zone 2 or later. The heart is taken at the start and given back on a pass. Resumes are free of hearts. Quitting costs the heart.

Hearts are worked out from timestamps (`count`, `refillStart`), never timers, and **aren't synced**. Clock moved back: nothing is gained and the start time is kept, unless the start is more than 20 min in the future, in which case it moves to now. Test cases: `StayLowTests/HeartsTests.swift`.

## 3. Resume and help

See [01, section 10](01-gameplay.md#10-death-and-resume). A free resume (new player help) doesn't raise the next price or count toward the resumes ever used.

## 4. Shop

Everything costs gems. Timed items run in **real time from purchase**, played or not; buying again adds time to what's left.

| Item | Options | Needs |
|---|---|---|
| Auto Burst saves | 1 for 4, 3 for 10, 5 for 15. Never expire | |
| Auto Burst pass, 1 hour | One save per run 12; unlimited 30 | |
| Ring Doubler | 1 hour 5; 1 day 20 | |
| Gem Doubler | 30 min 15 | |
| Head start | Level 5: 5; level 10: 12. Single use | Best level ≥ 10 / ≥ 20 |
| 2× Speed | 5, once, kept forever | Best level ≥ 10 |
| Burst effects: Fireworks, Gem Shatter, Lightning | 1 day 6; 7 days 20 | |
| Landing effects: Dust, Ripple, Stars | 1 day 3; 7 days 10 | |
| Bar styles: Neon, Wood, Ice, Candy | 1 day 8; 7 days 25 | |

- Classic looks are free. Buying a look also wears it. Looks and passes are read when a run starts, so one that ends mid-run lasts until the run ends. **Doublers are checked at each pickup**, so they can end mid-run.
- Auto Burst payment order: unlimited pass, per-run pass, then a save. It can be switched off in Inventory.
- Head start is picked in Inventory and used at the next Arcade run. With no uses left, the choice goes back to Off.
- "Best level" is the best Arcade speed level (missions' best, or the local board's).
- `grantDoubleSpeedToExistingPlayers()` is an iOS migration. Skip it on Android.

## 5. Missions

IDs, goals and rewards are listed in [Docs/missions.md](../Docs/missions.md), which matches the code. Port `Challenge.all` as data. Rules that are easy to miss:

- Days are local Gregorian dates `yyyy-MM-dd`; weeks start Monday. Keys only move forward, so a clock moved back reopens nothing.
- Daily "Beat your max level": target = best level at the day's first roll + 1 (at least 2).
- Weekly "Beat your max level 2 times": counts runs whose speed level goes above the week's starting best; once per run.
- "Play on 30 days" counts days with any play time. "4 days in a row" looks only at days in this week.
- Rounds count when a run starts.
- `bestGameRings` counts rings picked up, not the doubler's extra.

## 6. Local leaderboard

Top 10 Arcade runs: score, speed level, date. Sorted by score, then newer, then id. Zero scores aren't kept. "Best score" is the first entry.

## 7. Settings

| Setting | Default | Range |
|---|---|---|
| Music | **On for new installs** | |
| Background music | 50% | 0–100% |
| Pickup volume | 25% | 0–100% |
| Voice volume | 100% | 0–200% |
| Haptics | On | |
| Controls | Two thumbs | One thumb |
| One thumb area | Thumb strip | Whole screen |
| Buttons on the right | Follows the control style (on for One thumb) | Player's choice |

[music-and-sound.md](../Docs/music-and-sound.md) says music is off by default. The code now turns it on for new installs.

## 8. Saved data on iOS

`UserDefaults` keys, for reference. Android starts fresh, so it needs the same **fields**, not the same keys.

| Key | Content | In iCloud as |
|---|---|---|
| `leaderboard.ledgers.v1` | Per install: rings and gems earned and spent | `leaderboard.sync.v1` |
| `leaderboard.local.v1` | Top 10 | same |
| `leaderboard.dailyBonusClaimDay.v1`, `dailyStreakDay.v1` | Daily gift | same |
| `resume.totalUsed.v1`, `games.played.v1`, `forge.lastHotDay.v1`, `leaderboard.welcomeBonusClaimed.v1` | Counters and flags | same |
| `map.progress.v1` | Per level: stars, best ring share, passes; boss bonuses paid | `map.sync.v1` |
| `challenges.progress.v1` | Daily, weekly, overall counters and claims | `challenges.sync.v1` |
| `shop.ledgers.v2`, `shop.lookEnds.v1`, `shop.doublerEnds.v1`, `shop.autoBurstPassEnds.v1`, `shop.prefs.v1` | Shop | `shop.sync.v4` |
| `settings.*`, `onboarding.tutorialSeen.v1` | Settings | `settings.sync.v1` |
| `home.lastPlayed.v1` | What Home's Play starts | same key |
| `hearts.v1`, `playground.options.v1`, `run.unfinished.v1`, `pendingScores.v1`, `help.*`, `review.*`, `thumbDetector.asked.v2`, `cloud.deviceID.v1` | Device only | |

What's New and multiplayer keep a few more keys; see [03](03-screens.md) and [04](04-multiplayer-and-server.md).

### Merge rules

Two devices can play offline and then sync, so nothing stores a balance. The merge must give the same result from either side.

| Data | Rule |
|---|---|
| Wallet | Each install has its own ledger of totals that only grow. Merge = larger of each. Balance = sum earned − sum spent, shown as at least 0 |
| Shop counters | Same, per install: bought and used |
| Timed items | Later end time |
| Map | Per level, best of each field; union of paid bonuses |
| Missions | Newer day or week wins; the same period takes the larger counters and the union of claims. `startMaxLevel` takes the smaller |
| Daily gift | Latest claim day, then the further streak day |
| Top 10 | Union by id, best 10 |
| Settings, shop choices | Latest change wins, install id breaks ties. Tutorial seen stays seen |

**Android proposal:**
- Room or DataStore (Proto) for local data. Write wallet changes in a transaction with whatever they pay for.
- Cloud: one JSON file in Play Games **Saved Games** (`SnapshotsClient`), holding all sections above with a schema version. Merge with these rules on load and on conflict. It needs Play Games sign-in; without it, data stays local.
- Android Auto Backup as a fallback for reinstall. **Exclude the install id**: a restored id on two phones would make them share one ledger and lose earnings. On restore, make a new id and keep the old ledger as another install's.
- iOS progress can't move to Android: iCloud isn't reachable there. That would need accounts on the relay. See the open questions in the [README](README.md).
