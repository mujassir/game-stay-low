# Stay Low for Android: gameplay engine

Source: `StayLow/Game/GameScene.swift` (all line-level behaviour), `Course.swift`, `LevelMap.swift`, `GameSession.swift`, `NewPlayerHelp.swift`, `RunStats.swift`, `UI/MovePadView.swift`, as of 1.5.3 (6).

Everything here is what the iOS code does, except paragraphs marked **Android proposal**.

## 1. World and units

- Origin is the top left. **y grows downward.** (SpriteKit is y-up; the iOS code converts when it draws. Compose is already y-down, so no conversion is needed.)
- One game point = one iOS point = **1 dp** on phones. All numbers below are game points, seconds, and points per second.
- `width`, `height`: the whole screen, edge to edge, including behind the system bars.
- `playHeight = height − bottomInset`. `bottomInset` is 0, or with the thumb strip: strip height (112) + bottom safe area. It is read when a run starts and stays fixed for that run.
- `bar.y` is the **top edge** of a bar. `ballX`, `ballY` are the ball's **centre**.

### Tablets

iPad draws the same game larger (`GameLayout.swift`). On phones all scales are 1.

| Scale | Formula | Used for |
|---|---|---|
| HUD | `max(1, min(screenW / 390, screenH / 500))` | HUD, buttons, thumb strip |
| Menu | `max(1, min(screenW / 640, screenH / 860))` | Home and Game Over panel |
| World | `max(1, (screenH − (56 × HUD + safeBottom)) / 700)` | Ball, bars, saw. The strip term is always subtracted, with or without a strip |

The strip is 56 HUD points high on tablets (112 on phones). The scene is `screen / world` game points in size. Thumb movement is divided by the world scale.

**Android proposal:** treat smallest width ≥ 600 dp as a tablet. Foldables can change size mid-run: pause the run, and keep the run's world size letterboxed until it ends.

## 2. Constants

| Name | Value |
|---|---|
| Bar spacing (base) | 78 |
| Bar height | 12, corner radius 6 |
| Ball radius | 12.1 |
| Ring drawn size / collision radius | 16 / 8 |
| Ring height above the bar's top | 26 |
| Ring spacing on a bar | 20 |
| Rings per bar | 0–4 |
| Side margin for bars | 20 |
| Saw reach above the playfield's bottom | 28 |
| Ball x range | `radius + 4` to `width − radius − 4` |
| Horizontal speed | 260 |
| Gravity / fall speed cap | 1600 / 780 |
| Speed given when leaving a bar | 40 downward |
| Base rise speed | 70, +1.8 per second, cap 400 |
| Bars per speed level | 20 |
| Magnet / Slowdown duration | 10 s each |
| Slowdown effect | −100 rise speed (5 levels × 20), never below 70 (or the base, if lower) |
| Burst cost | 50, then 100, then 150 for every later one in the run |
| Gem / Magnet / Slowdown drawn size | 22 / 22 / 30 |
| Pause after Resume | 3 s countdown |

## 3. Run states

`title → play ⇄ paused`, `paused → countdown → play`, `play → dead`, `dead → countdown → play` (resume), `play → cleared` (map level passed), and any → `title`.

| State | What moves |
|---|---|
| title | Nothing. The ball is hidden |
| countdown | Bars are frozen, the ball is locked to its bar. Fresh runs skip it; pause, resume after death (3 s) and matches use it |
| play | Everything |
| paused | Nothing; the saw blades stop too |
| dead | The ball falls on: `vy += 900·dt`. Bars freeze (in a match they keep rising for spectators) |
| cleared | Nothing |

Losing focus (`willResignActive`) releases the controls and pauses a run in `play` (not one in `countdown`). A match can't be paused.

## 4. The frame

`dt = min(0.033, time since last frame)`; the first frame of a fresh run or of a countdown has dt 0. SpriteKit runs at 60 fps by default and nothing in the code changes that.

**Android proposal:** step the simulation at a fixed 1/60 s with an accumulator and draw interpolated positions. That matches iOS feel on 90 and 120 Hz screens. Clamp a long frame to 0.033 s and drop the rest, as iOS does; don't catch up.

Order inside one `play` step. **Keep this order**: scoring and collisions depend on it.

1. `elapsed += dt`. Match limits: time up, race target, Sudden Death pop-up, Low Ground timer (see [04](04-multiplayer-and-server.md)).
2. Match attacks; on bosses, saw waves.
3. 60-second Sprint snapshot. Mission play time; flush to missions every 2 s of play.
4. 2×: in `manual`, turn off if the ball is above the lower 75%. On map levels, note if the ball was in the top quarter.
5. Rise speed (section 5). Move every bar up by `rise × dt`; also `nextBarY −= …` and `courseScroll += …`.
6. Map hurdles (section 9).
7. Ball horizontal movement (section 6), then clamp to the walls.
8. Ball vertical: ride, leave, or fall and land (section 7).
9. Count down Magnet, Slowdown and Slowdown spawn timers in real time (2× doesn't speed them up).
10. Bars now fully above the ball that were never used count as skipped.
11. If the ball is on a bar, bank pending skip points.
12. Collect rings, magnets; magnet pull; slowdowns; gems.
13. **Bottom death** if `ballY + radius ≥ sawTop`. Then **top death** if `ballY − radius ≤ 8`.
14. Add and remove bars. Report the ball to a match.

`sawTop = playHeight − 28 − sawRaise`.

## 5. Rise speed

```
base  = min(400, 70 + headStartSpeed + elapsed × 1.8)          Arcade, Practice, matches
base  = min(level.maxSpeed, level.startSpeed + elapsed × ramp) map levels
base ×= 0.8                                                    gentle runs
rise  = slowdown active ? max(min(70, base), base − 100) : base
rise ×= 2      while 2× is active
rise ×= match mode factor, and × the Speed Spike factor during an attack
```

`elapsed` carries on after a resume, so speed isn't reset.

- **Head start:** `headStartSpeed = (level − 1) × 20`, and the bar count starts at `(level − 1) × 20`.
- **Gentle runs:** the first 3 rounds ever (by lifetime rounds). Also level 2 comes after 10 bars instead of 20. A head start replaces it. Not on map levels, in Practice or in matches.

**Speed level** (Arcade): `level = (barsCleared + (gentle ? 10 : 0)) / 20 + 1`, integer division. It isn't shown during play. It drives music speed, magnets, slowdowns, missions, the local board and head-start limits. It does **not** drive rise speed, which grows with time.

## 6. Controls

Touches come from a full-screen pad. Fingers are kept in order; the **newest finger steers**, and lifting it hands control back to one still held. No finger: the ball stops.

- **Two thumbs** (`tapSides`, default): left half of the pad = left at 260, right half = right at 260. No acceleration.
- **One thumb** (`slide`): the ball heads for a target.
  - Finger takes over: target = ball x.
  - Finger moves `dx`: `target = clamp(target + dx × 2, minX, maxX)`.
  - Turning back: if `(target − ballX) × dx < 0`, add `|dx|` to a reverse counter. At 3 points, set target = ball x and clear the counter, then apply the move. Any move that isn't against the heading clears the counter.
  - Each step: `vx = clamp((target − ballX) / dt, −260, 260)`.
- **Drag hint:** in Two thumbs, two separate sideways drags of ≥ 44 points show the control choice once ever.

**Android proposal:** use `pointerInteropFilter` or a small native `View` for the pad and handle `ACTION_CANCEL`. Exclude the pad from system back gestures with `systemGestureExclusionRects`; Android caps that at 200 dp of height per edge, so the thumb area needs it most. This is a real risk for a game steered at the screen edges: test it early on a device with gesture navigation.

## 7. Landing, leaving and falling

- **Riding:** `ballY = bar.y − radius`. The ball leaves when `ballX < bar.x − 1` or `ballX > bar.x + w + 1`; then `vy = 40`.
- **Falling:** remember `prevBottom = ballY + radius`; `vy = min(780, vy + 1600·dt)`; `ballY += vy·dt`.
- **Landing** (only when `vy ≥ 0`). The first bar in list order that meets all of:
  - `bar.x − 2 < ballX < bar.x + w + 2`
  - the bar is solid (blinking bars)
  - `bar.y < sawTop` (a bar behind the saw can't save the ball)
  - `prevBottom ≤ bar.y + rise × dt + 4`, so above where the bar was a step ago: without the rise, a ball fell through some bars from about 240 a second. Only `bar.y + 4` when the ball is more than 1 past an end
  - `bar.y ≤ ballY + radius ≤ bar.y + 24`
- Leaving or bouncing off a bar records `dropStartedLow = ballY > playHeight × 0.5`.

Skips are scored before the landing is committed, so the combo includes every bar passed in that step.

## 8. Scoring

`points(n) = n × (2× active ? 2 : 1)`. In a team match with both partners in, the result is also × 1.2, rounded.

| Event | Points |
|---|---|
| Land on a bar not yet scored | `points(100)`, or `points(200)` in the lower half |
| Touch a ring | `points(25)` |
| Sweep: touch every ring of a bar that had 3 or 4 | `points(100)` more |
| Skip bars in one drop | 200, 300, 400, then 500 each; doubled if the drop started in the lower half; `points()` applied to each |
| Burst | `points(200)` per bar in the list, including those below the screen |
| Magnet-pulled ring | 0 points (still a ring) |

- A bar counts once (`scored`). Each scored bar adds 1 to `barsCleared`, except bars removed by Burst.
- **Skip points are pending** until a safe landing and are lost on death or Burst. A bar is skipped when the ball falls through its top, or when it ends up fully above the ball.
- On landing with 2 or more skips, show `"{n}x Combo"`, font size `22 + min(n, 6)`, green if the drop started low, else the ink colour.
- The start bar and the rescue bar are already scored: no land points.

**2×** (Arcade, Practice and matches, never on map levels; the button must be unlocked in the Shop, see [02](02-progression-and-data.md)):

| Input | From off | From manual | From auto |
|---|---|---|---|
| Single tap | manual, only if the ball is in the lower 75% | off | off |
| Double tap or long press | auto | auto | off |

Active means armed and `ballY > playHeight × 0.25`. Manual switches off when the ball goes above that line; auto stays armed and comes back.

### Level-up magnets

In Arcade, matches and Practice, when a scored bar raises the speed level and `(level − 1)` is even (levels 3, 5, 7…), put a magnet on the lowest bar and remove any other magnet waiting on a bar.

## 9. Bars and the course

### The generator

Each bar has 9 rolls in 0..<1, from its own generator, so a bar never depends on earlier bars.

```
state = seed XOR (barIndex × 0xD6E8FEB86659FD93)       64-bit wrapping
next(): state += 0x9E3779B97F4A7C15
        z = state
        z = (z XOR (z >>> 30)) × 0xBF58476D1CE5E9B9
        z = (z XOR (z >>> 27)) × 0x94D049BB133111EB
        return z XOR (z >>> 31)
unit(): (next() >>> 11) × 2⁻⁵³
order:  width, x, gap, rings, gem, magnet, slowdown, hurdle, side
```

> **Don't use a library SplitMix64.** The first multiplier here is `…1CE5E9B9`; the standard one is `…1CE4E5B9`. Java's `SplittableRandom` or any stock version gives a different course on every map level and breaks matches with iPhones. The iOS value can't be corrected without the same problem, so Android must copy it.

Check: seed 0 gives `0xD5A9A2938991EEBA`, `0x4B9907044087A973`, `0xC2F4573440A956C0`. More values, and the hurdle of every bar of every level, are in [reference/course-reference.json](reference/course-reference.json), produced by running the iOS code.

Use unsigned shifts (`ushr`, or `ULong`) and `Double` for rolls. `newSeed()` is random below 2⁵³, so it survives JSON.

### Making a bar

- Width = lerp(min, max, `width` roll). x = lerp(20, max(21, width of screen − w − 20), `x` roll).
- First 10 bars after the start bar: 100–190 wide, exactly 78 apart.
- Later bars, Arcade and Practice: `d = min(1, elapsed / 60)`, min `110 − 25d`, max `200 − 40d`.
- Later bars, matches: `d = clamp((barIndex − 10) / 93, 0, 1)`, same formula.
- Map levels: the level's own min and max, for every bar.
- Gap to the next bar: `78 + lerp(−6, 10, gap roll)`.

Bars are made while `nextBarY < height + 200` (full screen height, not `playHeight`) and removed at `y < −80`. After that, `nextBarY = max(nextBarY, lowest bar + 78)`. In steady play one bar is made at a time, so this lifts every smaller gap to 78; gaps down to 72 appear only when several bars are made in one call, such as after a Burst. Port the loop and the `max` as they are.

### Start of a run

Start bar: 200 wide, centred, no rings, at `startY = min(playHeight − 110, playHeight × 0.75)`. The ball sits on it. There are bars only below it.

### Pickups on a bar

Rings, by the `rings` roll: below 0.10 → 0; 0.32 → 1; 0.60 → 2; 0.82 → 3; else 4 if the bar is ≥ 120 wide, or 3. They sit in a tight group in the middle, 20 apart, each clamped to 8 from the bar's ends.

At most one special pickup per bar, checked in this order:

| Pickup | Chance | Conditions |
|---|---|---|
| Magnet | 10% | Speed level ≥ 5 (map: level ≥ 6); none active; none on any bar |
| Slowdown | 10% | Speed level ≥ 10 (never on the map); none active; none on any bar; 30 s of play since the last one appeared |
| Gem | 5% | None on any bar (map: level ≥ 21) |

- Practice "often" options use 30% and drop the level and wait rules.
- Place: candidates are both ends (margin `max(12, 14% of w)`), the middle, midpoints between rings, and 28 outside the outer rings. Take the one furthest from any ring; if still under 28 away, take the freer end. With no rings, the middle.
- A magnet or gem removes rings closer than 22 to it. The bar is "sweepable" if 3 or more rings remain.

Collected when the distance between centres is within:

| Pickup | Distance | Height above the bar |
|---|---|---|
| Ring | 24.1 | 26 |
| Magnet, gem | 27.1 | 26 |
| Slowdown | 56.1, or simply riding its bar | 18, or 48 above rings |

Pickups bob: `sin(t × 4.2 + phase) × 3` for rings (gem 3.8 / 3, magnet 3.6 / 2.5, slowdown 3.4 / 2.5). This is only visual; collisions ignore it.

### Power-ups

- **Magnet:** each step, every bar with `y > 0` that is fully above the ball gives up its rings. They count as rings, fill Burst and the bank, pay no points, and cancel that bar's Sweep.
- **Burst:** each ring adds 1 to the meter up to its cost. When fired:
  1. Meter to 0, cost steps up; pending skips lost.
  2. Score 200 per bar, clear all bars. They don't count toward the level.
  3. A new 160-wide bar appears at `playHeight − 52` under the ball (kept 20 from the sides) and the ball sits on it; this counts as a normal landing. The next bar comes 78 below.
  - This bar carries 4 rings: it uses the "no rolls" values (`rings` = 1), which read as 4 on a bar this wide. The code comment says nothing spawns, but rings do. Keep it for parity.
- **Auto Burst** (Arcade only): if Burst is full when the ball would die, it fires instead, paid by a pass or a save. Practice has its own free version.

### Hurdles (map levels only)

Which bar gets which hurdle: walk the mix in the fixed order side, icy, bouncy, moving, crumbling, sticky, blinking, conveyor, adding up chances, and take the first whose total is above the `hurdle` roll. Otherwise plain.

| Hurdle | Behaviour | Fill (sRGB 0–1) |
|---|---|---|
| Side | Width lerp(52%, 66% of screen, width roll); against the left wall if `side` < 0.5, else right | 0.55, 0.62, 0.82 |
| Icy | Speed changes by at most 520/s toward the wanted speed; with no thumb, `vx ×= 1 − 0.6·dt` | 0.5, 0.82, 1.0 |
| Bouncy | Landing sets `vy = −470` and the ball isn't on the bar. Counts as a landing, paid once | 1.0, 0.42, 0.74 |
| Moving | `x = baseX + amp × sin(t × 1.6 + phase)`, amp up to 64; carries the ball and the slide target | 1.0, 0.6, 0.2 |
| Crumbling | Breaks 0.6 s after landing; shakes ±1.5 meanwhile | 0.7, 0.5, 0.32 |
| Sticky | Top speed halved while riding | 0.5, 0.56, 0.16 |
| Blinking | 2.4 s cycle: solid 1.6 s, then gone. Opacity 0.18 while gone, 0.45 after 2.1 s as a warning. A ridden bar drops the ball | 0.72, 0.52, 1.0 |
| Conveyor | Pushes the ball 85/s, left if `side` < 0.5. Shows `‹ ‹ ‹` or `› › ›` | 0.2, 0.8, 0.7 |

`phase = side roll × 2π`. All hurdle bars have a 2.5 edge of (0.13, 0.13, 0.18). `t` is the animation clock. It starts at 0 each run.

> **iOS quirk:** `t` also runs during pause and countdown while the bars stand still. A moving bar therefore jumps to its new place, taking the ball along, on the first step after a pause, and a blinking bar can change state. **Android proposal:** stop `t` for hurdles whenever the run isn't in `play`.

### Saw bars (Arcade from level 32, and Boss Rush)

A bar with saw blades on top. The ball can't land on it: it has to drop past.

- **Hit:** while falling, the ball's centre between the bar's ends, `prevBottom ≤ bar.y + 12` and `ballY + radius ≥ bar.y − 6`. Checked before landing. It ends the run as the bottom saw does (Shield, Auto Burst, a life and Resume work), with "You hit a saw bar". The sides and the underside are harmless.
- **Where, Arcade:** one of the hurdles of the plan, at odd places only. It is in no match: its title is Legend, above every match level.
- **Where, map:** Boss Rush only. The bar at an odd `index ≥ 5`, before the last goal bar, is one when its `pick` roll < 2 × `sawShare`; `sawShare = 0.08 + 0.07 × i / 15` for level `101 + i`. The bars right above and below lose their hurdle.
- **Place:** from one wall to 28 inside the far end of the plain bar above. That end is the only way down: dropping straight off it always clears the blades, and the other end is over them. The open side is picked by `side` (right if ≥ 0.5) when both sides of the bar above have 80 of room, else it is the roomier one.
- **With the bar two above** (a side bar, for one): when the ball can leave it only more than 24 short of the bar between, the open side is the one nearer to where the ball drops. A moving bar counts from the middle of its swing.
- **The bar below** is moved, if needed, to reach from 10 inside the open end to 48 past it. When the ball can't get from the bar two above to the bar between (more than 24 short), it is also widened to within 48 of where that ball drops.
- **Nothing on it:** no rings, gifts or level-up magnet. Passing it pays as any skipped bar.
- **Resume, or back after losing a life:** one within 2.5 gaps under the rescue bar comes back as a plain bar without rings.
- **Look:** the bottom saw, small: a striped red bar (12 high) with blades 24 across, 16 apart, centred on its top edge.

### Finish and bosses

- After `goalBars` course bars, one gold bar fills the full width. Landing on it completes the level. No bars follow.
- Finish art: a white 96 × 26 FINISH plate, a shine line, a checkered flag at each end, and a gold house between two crossed-flag icons 78 below.
- **Bosses:** every 9 s of play (the first at 9 s) the saw rises by 70 for 3 s, moving at 140 per second both ways, so it's up after 0.5 s and gone 0.5 s after the 3 s end. Pop-up: "Saw rising!". Matches use the same effect as an attack.
- If a Burst or rescue bar replaces the finish bar, it's made again below.

## 10. Death and resume

On death: shake 12, flash 0.45, 24 particles, red shockwave, heavy haptic. Pending skips are lost, Magnet/Slowdown/2× end. Rings are banked at once so they can pay for a resume.

Resume puts the ball on a new 200-wide centred bar near `playHeight × 0.72`: it takes the slot of the nearest bar if one is within 78, else sits exactly there. Bars above it are marked scored so they don't pay as skips. Then a 3 s countdown. Score, rings, `elapsed` and Burst charge are kept.

**New player help:** 3 deaths in a row, each before 20 s, give one free resume and practice on what went wrong, at most once a day. A run of 20 s or more clears the streak. It applies in Arcade and on map levels, where the free resume still rules out ★★★.
- Top: "Red line trouble?" "Roll off the edge sooner." Practice This starts the lesson's goal Stay below the red line.
- Bottom: "Saw trouble?" "Wait for a bar below, then drop." Practice This starts Land in the green half.

**If the app is killed** on Pause or Game Over, the saved result (`run.unfinished.v1`) is recorded on next launch. Practice, matches and map levels aren't saved this way.

### Lives, and the Life and Shield pickups

Arcade alone starts with **3 lives**, 5 at most. Map levels have hearts, Practice deaths are free, and matches don't have lives yet. All numbers are first guesses (`Lives.kt`, `Lives.swift`).

**What saves the ball, in this order:** Shield, a full Auto Burst, a life, then Game Over with its Resume. A Resume gives 1 life.

**Losing a life:** the ball is away for 1 s while the bars keep rising, then sits on a rescue bar (as after a Resume) with a 2 s Shield and no countdown. Score, rings, Burst charge and elapsed time stay; pending skips, Magnet, Slowdown and 2× go. One Life and the career's levels without a Resume stop at the first life lost. For the new player help, a run that ends with its third life counts as elapsed ÷ 3.

**Shield:** 20 s in play time, or until the first hit. Another one starts the 20 s again. It blinks for the last 3 s.

| Hit | What happens |
|---|---|
| Saw, or a saw bar | The ball goes up at 700, about two bars |
| Top line | The ball drops through its bar, which can't be landed on again and pays no skip. A saw bar within 1.7 gaps under it comes back as a plain bar without rings |
| Hot bar burning out | The bar starts heating again |

**Life:** +1, or +500 points with 5 already.

**Where they are:** by the course's seed. One Life in every 200 bars from bar 100, on an odd bar, which is then never a saw bar. One Shield in every 100 bars from bar 60, on an even bar, which is always plain. They come before magnet, slowdown and gem, take the same slot rule and cover rings the same way. Practice has Shields but no Lives; "Shield often" uses the 30% chance on even bars.

## 11. What each mode counts

| | Arcade | Map level | Practice | Match |
|---|---|---|---|---|
| Rings and gems banked | Yes | Yes | No | Yes |
| Missions: time, rounds, rings, gems, magnets | Yes | Yes | No | Yes |
| Missions: best score, best level | Yes | No | No | **Yes** |
| Local top 10, global boards, achievements | Yes | No | No | No |
| Ring and Gem Doubler | Yes | Yes | No | Yes |
| Head start, Auto Burst | Yes | No | Own free Auto Burst | No |
| Burst / 2× | Yes / if owned | No / No | Yes | Yes |
| Resume | Paid | Paid; rules out ★★★ | Free | No (team rescue instead) |
| Pause | Yes | Yes | Yes | No |

Practice options: start level 1, 3, 5, 10, 15 or 20; many rings (4 per bar, 3 if under 120 wide); gems, magnet, slowdown, shield often; Burst always full; Auto Burst.

### Per-run stats for the global boards

- **Sprint 60:** banked score when `elapsed` first reaches 60, or the final score of a shorter run.
- **Chain Leap:** most bars skipped in one drop that landed safely.
- **One Life:** score at the first death.
- **Biggest Drop:** largest skip bonus banked in one landing.
- **Games Played:** +1 for runs of 5 s or more.

## 12. Drawing

### Order (z)

Shadow 1, bar 2, danger wash 4, danger line 5, rings 8, other pickups and other players' balls 9, ball 10, saw 11, shattered pieces 20, shockwaves 25, rays 26, magnet-pulled rings 40, combo pop-ups 80, Burst pop-up 90, flash 100. The map zone's scene is drawn behind everything.

### Playfield colours (sRGB 0–1)

The app is **always light**. The dark set exists in code but `preferredColorScheme(.light)` keeps it unused.

| | Light |
|---|---|
| Background | 0.96, 0.96, 0.94 |
| Ink (classic bars, text) | 0.10, 0.10, 0.11 |
| Green | 0.18, 0.62, 0.32 |
| Danger | 0.78, 0.18, 0.18 |
| Pop-up outline | white |
| Ring gold | 1.0, 0.84, 0.18 |

Danger line: 3 high at the top, danger at 50%. Danger wash: 36 high at 8%. Bar shadow: bar colour at 15%, 2.5 lower.

### Sprites

All sprites are drawn in code, so there are no image files to export. Geometry is in shares of the sprite's side.

| Sprite | Recipe | Source |
|---|---|---|
| Ball | Disc in colour mixed 45% black; inside a 6% rim, radial gradient (50% white mix → colour → 28% black mix) from (0.36, 0.32); two white gloss ovals. Own ball orange (1.0, 0.55, 0.12) | `BallStyle.swift` |
| Magnet ball | Red left, blue right, steel seam 6% wide, same shading | `BallStyle.swift` |
| Other players | Pink (1.0, 0.30, 0.66), blue (0.16, 0.42, 0.98), purple (0.58, 0.26, 0.92), cyan (0, 0.76, 0.86) | `BallStyle.swift` |
| Ring | Band 25% of the size, rim (0.66, 0.40, 0.02), gold gradient, white arc highlight | `RingStyle.swift` |
| Gem | 6 polygons in three purples | `GemStyle.swift` |
| Magnet, Slowdown | Horseshoe opening right; cyan badge with a tortoise | `MagnetStyle.swift`, `SlowdownStyle.swift` |
| Saw | 46-wide blades, 12 hooked teeth, about 30 apart, neighbours mirrored and turning opposite ways, one turn per 5 s; red striped base 14 high | `SawStyle.swift` |

**Android proposal:** draw each sprite once into an `ImageBitmap` at the device density, then only draw bitmaps in the game loop.

### Effects

| Effect | Detail |
|---|---|
| Shake | Random offset ±shake; decays 30/s. Death 12, Burst 16 |
| Flash | Full-screen, alpha = flash × 0.3; decays 1.5/s |
| Pickup pop | Scale to 1.55–1.8, fade, 0.12–0.20 s |
| Magnet pull | 0.38 s, cubic ease-in to the ball, staggered 0.045 s per ring |
| Shockwave | Circle grows to the screen height in 0.6 s, ease-out |
| Burst rays | 18 rays, 130–230 long, 0.45 s |
| Bar shatter | Pieces about 24 wide, delayed by distance ÷ 1500, 0.45–0.7 s |
| Combo pop-up | In 0.1 s to 1.28×, settle 0.1 s, rise 58 in 0.75 s with a fade |
| Burst pop-up | "BURST!" 50 pt gold, points below; "AUTO BURST!" 40 pt adds what paid for it |

**Reduce Motion** turns off shake on Burst, shockwaves, rays, shatter, landing effects, blade spin and crumble shake. On Android read `Settings.Global.ANIMATOR_DURATION_SCALE == 0`. Death shake and flash still happen on iOS even with Reduce Motion.

### Shop looks

Burst palettes, landing effects and bar colours: `LookEffects.swift`; landing motion: `spawnLandingEffect` in `GameScene.swift`.

| Bar style | Fill | Edge (1.5) |
|---|---|---|
| Neon | 0, 0.62, 0.56 | 0, 0.38, 0.34 |
| Wood | 0.55, 0.35, 0.18 | 0.35, 0.21, 0.10 |
| Ice | 0.45, 0.72, 0.95 | 0.18, 0.45, 0.75 |
| Candy | 1.0, 0.42, 0.68 | 0.75, 0.15, 0.42 |

| Burst | Waves | Rays and pieces |
|---|---|---|
| Classic | Orange (1.0, 0.56, 0.06), gold | Gold, orange; pieces keep the bar's colour |
| Fireworks | Red (1.0, 0.27, 0.35), blue (0.25, 0.65, 1.0) | Red, gold, green (0.30, 0.85, 0.40), blue, violet (0.80, 0.45, 1.0) |
| Gem Shatter | (0.50, 0.05, 0.86), (0.87, 0.58, 1.0) | Those two and (0.70, 0.18, 1.0) |
| Lightning | (0.20, 0.55, 1.0), white | White, (0.55, 0.85, 1.0), (0.20, 0.55, 1.0); pieces keep the bar's colour |

Landing effects: Dust (3 puffs each side, 0.35 s), Ripple (a flat ring growing 4×, 0.4 s), Stars (6 gold sparks, 0.45 s).

## 13. Unused code: don't port

- The gold **catch line** ("virtual floor"): `showVirtualFloor()` is never called. The Burst bar replaced it.
- `SpecialWeapon.swift`, the `barNodes` array and `bgm_stay_low.m4a`.
- The dark colour sets, unless you want a dark theme on Android.
