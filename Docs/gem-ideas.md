# Stay Low: gem ideas

Written December 2, 2026 from the code of 1.1.0 (3). This is a proposal: nothing here is built. Every price under "Ideas" is a starting point to tune.

## The problem

Gems have one use: resuming after Game Over, from a player's sixth resume onward (5 gems for two resumes, then 10, doubling with each resume in the same round). Players earn gems from several places but have one place to spend them, so someone who rarely resumes has no reason to want them.

## Where gems come from today

| Source | Gems |
|---|---|
| Welcome bonus | 10, once |
| Found on bars | 5% chance on an eligible new bar, one on screen at a time |
| Daily missions | Up to 4 a day |
| Weekly missions | Up to 16 a week |
| Overall missions | 652 in total, each claimed once |
| Forge | 10 for the first 1,000 rings each day, then 5 per 1,000 |

Claiming every daily and weekly mission pays 44 gems a week. The first forge each day can add up to 70 a week, for 7,000 rings. Gems found on bars and Overall missions come on top.

## Role of each currency

- **Rings: everyday fuel.** Common, spent often, fill the Burst.
- **Gems: choice and status.** Rare, spent on things the player remembers.

## Ideas

| # | Idea | Suggested price | Player's reason | Affects scores |
|---|---|---|---|---|
| 1 | Rescue (exists) | 5 / 10, doubling | Don't lose this run | Yes |
| 2 | Looks | 15 to 150 each | Make it mine | No |
| 3 | Head start | 5 or 12 | Skip the slow part | Yes |
| 4 | Loadout | 3 or 5 per run | One serious try at a record | Yes |
| 5 | Streak saver | 5 | Don't lose my week | No |
| 6 | Mission swap | 1, once a day | This mission isn't for me | No |
| 7 | Permanent perks | 40 to 80 | A long-term goal | Yes |

### 1. Rescue (exists)
- Scenario: the player dies at level 19 with a best of 20. Ten gems is easy to justify.
- Add: show "1 level from your best" beside Resume, so the reason is visible.

### 2. Looks
- Ball trails, burst effects, bar styles, menu themes and app icons.
- Scenario: a player who never resumes wants the comet trail, is 12 gems short, and plays today's missions.
- The ball's color shows how close it is to the top, so offer trails and patterns, not ball colors. Blue, purple and yellow bars already mark a new level, so bar styles must stay distinct from them.

### 3. Head start
- Start at level 5 for 5 gems or level 10 for 12, only up to half the player's best level.
- Scenario: a player who often reaches level 20 finds the first minutes slow.
- The survival clock and score start at zero.

### 4. Loadout
- Pick one before a run: a half-full Burst (3), a Magnet at the start (3) or one Slowdown (5).
- Scenario: one serious try at a record.

### 5. Streak saver
- The gift already forgives one missed day per 7-day cycle, for free. This would cover one more, so the streak isn't reset.
- Scenario: the free miss is used, the player misses another day before day 7, and day 7 pays 1,250 rings.
- Small benefit, since only a second miss matters.

### 6. Mission swap
- Replace one daily mission, once a day. Needs a larger pool first: there are only 4 daily missions.

### 7. Permanent perks
- Slowdown lasts 11 s instead of 10 (40), Burst needs fewer rings (60), Forge gives 1 more gem (80). Three small tiers each.
- Risk: later scores become easier to reach than earlier ones.

## Keeping it fair

- Looks, streak saver and mission swap don't affect leaderboards.
- Head start, loadout and perks do. Resumed runs already count on the board; decide whether these runs count too, or are marked or left out.
- Keep gems earned only. Selling them would change "nothing to buy" in the App Store description, review notes, privacy policy and website, and needs In-App Purchase.

## Recommended order

1. **Looks:** 6 to 8 trails and burst effects. A goal for everyone, with no effect on balance.
2. **Head start:** helps the strongest players.
3. **Streak saver:** small, and only for a second missed day.

Leave perks until there is real play data.

A first set of looks costing 300 to 400 gems in total would take about 7 to 9 weeks from daily and weekly missions alone, or about 3 to 4 weeks with the daily first forge too. One-time Overall missions and gems found in play shorten that.

## Decisions needed

- Which ideas to build, and in what order
- Prices for the first set of looks
- Whether head start and loadout runs count on leaderboards

## Related

- [missions.md](missions.md): mission goals and rewards
- [AppStore/leaderboard-ideas.md](AppStore/leaderboard-ideas.md)
- Code: `StayLow/Game/RingEconomy.swift` (resume and Forge prices), `StayLow/Game/DailyStreak.swift` (daily gift)
