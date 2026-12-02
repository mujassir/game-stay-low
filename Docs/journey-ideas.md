# Stay Low: journey ideas

Written December 2, 2026 from the code of 1.1.0 (3). This is a proposal: nothing here is built. Numbers are starting points to tune on a real phone.

## Goal

Let the player rest for a moment after an intense stretch, while still feeling they haven't lost and the run is continuing.

**Tension → arrival → breath → "let's go again"**

## Names

- **Journey:** a stretch of the run that ends at Home. Journeys continue one after another in **one continuous run**.
- **Speed level:** today's level, every 20 bars cleared.
- **Home:** the rest stop between two Journeys. It is not an ending.

Speed itself rises with time, not with the level: 70 at the start, +1.8 each second, up to 400. The level only counts bars, though the two climb together.

## Journeys

| Journey | Start speed | Speed levels | Speed near Home | Time | New bars and dangers | New power-ups |
|---|---|---|---|---|---|---|
| 1 | 70 (as now) | 10 | 250 | 100 s | None | Magnet, Slowdown (as now) |
| 2 | 110 | 12 | 285 | 97 s | Crumbling, Moving | None |
| 3 | 150 | 14 | 321 | 95 s | Ice, Spring | Safety Net, Wide bars |
| 4 | 180 | 15 | 345 | 91 s | Spiked edge | Shield |
| 5 | 200 | 16 | 364 | 91 s | Dropping ceiling | Freeze |

Each Journey starts slower than the last one ended, but faster than it started. Computed from today's speed formula with bars 80 points apart, without 2× or Slowdown, so real times will vary. The limit of 400 is not reached. After the last Journey, repeat with a higher start speed and all bars mixed.

Slowdown starts at level 10, so it would appear only at the end of Journey 1. Either keep that or start it earlier, such as level 7.

### New bars and power-ups

| Name | What it does |
|---|---|
| Crumbling bar | Cracks on landing and breaks after about 1 s |
| Moving bar | Slides side to side |
| Ice bar | The ball keeps rolling after the player lets go |
| Spring bar | Bounces the ball up, toward danger |
| Spiked edge | One end ends the run, the other is safe |
| Dropping ceiling | The red line comes down a little for 8 s, with a warning |
| Safety Net | Catch line at the bottom for 8 s (the line Burst uses already exists) |
| Wide bars | New bars are wider for 10 s |
| Shield | Saves the ball once from the red line; must be rare, or it removes the reason to Resume |
| Freeze | Bars stop for 2 s |

Show each danger before the ball reaches it and make it recognizable by shape: the ball's color shows height. Introduce one new thing at a time, alone and with a small label, and never on the first bar, the Resume bar or at Home. Wind, shaking and flashing need a calm version for Reduce Motion.

### Example: Journey 2 (12 speed levels)

1. Levels 1–2: plain bars, to get used to the new speed.
2. Level 3: the first Crumbling bar, alone.
3. Levels 4–5: Crumbling bars among plain ones.
4. Level 6: the first Moving bar.
5. Levels 7–10: both, up to 1 in 4 bars.
6. Levels 11–12: the last stretch, more rings, nothing new.

(These are levels within the Journey. On screen the count continues, so Journey 2 begins at Level 11.)

## Home

1. **Arrival:** in the last 20 bars the background warms and a house comes into view. The ball lands on a wide green platform and rolls in.
2. **Safe:** bars, red line and clock stop. The calm menu music plays.
3. **"You're home":** a small panel with the Journey completed, score so far and rings collected. No red, nothing from Game Over, no comparison with the best score.
4. **A gift:** pick one of three: half-full Burst, a Magnet for the start, or 2 gems.
5. **A peek:** what the next Journey adds, such as "Next: Crumbling bars".
6. **Leave when ready:** one Continue button with no timer, then the existing countdown.

### Keeping "I haven't lost"

- Score and level number continue.
- Rings are banked on arrival.
- A combo in progress is paid when the ball lands at Home.
- The HUD shows the Journey, with one house icon for each Home reached.
- Music starts again at normal speed, then builds as now.

## After a death

- Resume puts the ball back where it died, as now.
- The Resume price doubling starts over after each Home, so a long run stays affordable.
- Optional: "Back to Home" for a lower price. It adds a choice to Game Over, so leave it out of the first version. Home is a place to rest, not a checkpoint that removes the risk.

## What it needs in code

| Today | Needed |
|---|---|
| `elapsed` is the survival time, sets the bar speed, and narrows the bars during the first 60 s | A separate Journey clock for speed and difficulty, or a new Journey would start fast |
| The survival clock runs during play | Pause it at Home |
| Slowdown takes 100 off the speed, but never below 70 | Use the Journey's start speed as the floor |
| Music speed follows the level and reaches 1.2× at level 11 | Follow the Journey's own level, or Journey 2 would start at full music speed |
| Quitting a paused run ends and records it | Save the run at Home so the player can come back later (second step) |
| Resume keeps `elapsed` | Keep the Journey, its clock and its speed too |
| Bars are all plain | Bar types for later Journeys |

## Effects on the rest of the game

- **Survival board:** resting points and slower restarts make runs longer, so old times won't compare with new ones.
- **Achievements and missions:** the 120-second achievement and the missions up to level 50 still work, because the run and level count continue.
- **Gems:** 2 gems at each Home add a new source; check against [gem-ideas.md](gem-ideas.md).
- **Text:** the tutorial, App Review notes, App Store description and website describe one endless mode.

## Build order

1. Journey 1 → Home → Journey 2 with plain bars. It tests whether the rest feels good and the faster start still feels like the same game.
2. Save the run at Home.
3. Crumbling and Moving bars in Journey 2.
4. Journey 3: Ice, Spring, Safety Net, Wide bars.
5. Journeys 4 and 5.

## Decisions needed

- Length of each Journey and its start speed
- The Home gift, or none
- Whether "Back to Home" exists
- Whether the survival board is reset or replaced
- Whether Slowdown starts earlier in Journey 1

## Related

- [gem-ideas.md](gem-ideas.md), [badge-ideas.md](badge-ideas.md), [missions.md](missions.md), [music-and-sound.md](music-and-sound.md)
- Code: `StayLow/Game/GameScene.swift`, `StayLow/Game/SoundManager.swift`, `StayLow/Game/RingEconomy.swift`
