# Stay Low for Android: screens and UI

UI specification taken from the iOS code at version 1.5.3 (build 6). It covers what is on every screen, the exact text, the states, and how things move. Game physics and scoring are in `01-gameplay.md`; multiplayer messages and server calls are documented separately.

**How to read this**

- Everything is a fact from the iOS code unless marked **Android proposal**.
- Sizes are iOS points. Use the same number as **dp** (**sp** for text).
- Paths are relative to `StayLow/` in the iOS project, with line numbers where they help.
- "UPPERCASE" means the text is stored in normal case and drawn uppercase. Quoted copy is as stored. Curly and straight apostrophes are kept as they are in the code.
- `{x}` is a value filled in at runtime. Numbers use the locale's grouping separator (`1,250`).
- Section 14 lists iOS-only features, dead code, and places where the code and older docs disagree.

## Contents

1. [Structure and navigation](#1-structure-and-navigation)
2. [Design tokens](#2-design-tokens)
3. [Shared components](#3-shared-components)
4. [Home](#4-home)
5. [In the run: HUD and controls](#5-in-the-run-hud-and-controls)
6. [Pause, countdown and results](#6-pause-countdown-and-results)
7. [Level map](#7-level-map)
8. [Tutorial and power-up demos](#8-tutorial-and-power-up-demos)
9. [Economy screens: Missions, Forge, Inventory, Shop, daily gift](#9-economy-screens)
10. [Leaderboard, Practice, Settings, What's New](#10-leaderboard-practice-settings-whats-new)
11. [Arcade and multiplayer](#11-arcade-and-multiplayer)
12. [Player profile and Friends](#12-player-profile-and-friends)
13. [Tablets, accessibility, reduce motion, haptics](#13-tablets-accessibility-reduce-motion-haptics)
14. [iOS-only features, dead code, discrepancies](#14-ios-only-features-dead-code-discrepancies)

---

## 1. Structure and navigation

### 1.1 One screen, layered

The app has no navigation controller. One root view stacks three layers (`App/ContentView.swift`):

1. `PlayBackdrop`: a steel room (#99), or a faint zone scene in a map level (§7.9).
2. The game canvas (SpriteKit).
3. `GameOverlayView` (`UI/GameOverlayView.swift`): every menu, the HUD and every overlay.

What the overlay shows depends on `session.state`, plus a `menuScreen` value used only in the `title` state.

| `session.state` | Overlay |
|---|---|
| `title` | A menu page (`menuScreen`) |
| `countdown` | Countdown over the playfield (after a resume, and at the start of a match) |
| `play` | HUD and touch pad |
| `paused` | Pause panel, or the "Sliding?" panel |
| `dead` | Game Over, level death, practice death, or a match panel |
| `cleared` | Level complete panel |

`menuScreen` values: `root` (Home), `map`, `arcade`, `playground` (Practice), `challenges` (Missions), `inventory`, `shop`, `forge`, `leaderboard`, `settings`, `nearby` (Multiplayer), `friends`. Menu pages swap instantly, with no transition.

`menuScreen` survives state changes. That is how Game Over's Leaderboard button works: it sets `menuScreen = leaderboard`, then returns to `title`.

App-wide: portrait only (phone and tablet), status bar hidden, **always light theme** (`preferredColorScheme(.light)` and `UIUserInterfaceStyle = Light`).

**Android proposal:** one Activity, one Compose root holding the game surface, with the overlay driven by a `StateFlow` of session state and a saved `menuScreen`. Navigation-Compose adds little here, because pages overlay a running canvas and have no transitions. Go edge-to-edge, hide the system bars, and lock to portrait. From Android 16 (target API 36), orientation locks are ignored on displays 600dp and wider, **except for apps marked as games** (`android:appCategory="game"`), so set that flag. Resizing and foldables still need testing (§13.1).

### 1.2 Navigation graph

```
Home ── Play ──────────► map level or Arcade run (whichever was played last)
  ├─ Map ──────────────► level card ─► level run ─► Level complete / Level death ─► Map
  ├─ Arcade ─► run ─► Game Over
  ├─ Play with Friends ─┬ Multiplayer ─► team pages ─► match ─► match panel ─► Lobby or Home
  │          ├ Invite / Enter Code ─► Multiplayer, with that action already started
  │          └ Friends
  ├─ Practice ─► practice run ─► practice death ─► Practice
  ├─ Missions
  ├─ Inventory ─┬ Forge
  │             └ Shop ─► Forge
  ├─ Shop ─► Forge
  ├─ Leaderboard
  ├─ How to Play (tutorial) ─► power-up demo
  └─ Settings ─┬ Friends
               ├ Make a Profile / Edit Player (sheets)
               └ What's New
```

### 1.3 Back targets, and system Back on Android

iOS has only on-screen buttons. The last column is an **Android proposal**.

| Screen | On-screen Back goes to | System Back (proposal) |
|---|---|---|
| Home | none | Default: leave the app |
| Map | Home | Same; close the level card or Out of hearts sheet first |
| Arcade, Practice, Missions, Inventory, Shop, Leaderboard, Settings | Home | Same |
| Forge | Where it was opened from (Inventory, Shop or Home) | Same |
| Friends | Where it was opened from (Multiplayer, Settings or Arcade) | Same; a sub-page returns to Friends first |
| Multiplayer list | Arcade | Same |
| Multiplayer: Pick a Game | Team page | Same |
| Multiplayer: team page or joining | Leaves the team | Ask "Leave team?" first. iOS leaves without asking, but an accidental Back gesture is far more likely on Android |
| Run (`play`) | Pause button | Pause |
| Match in progress | No pause exists | Ignore, or show a leave confirmation. Never pause |
| Countdown | none | Pause in a solo run; ignore in a match |
| Paused | Main Menu, Map or End Practice | Resume. Return to the menu only by button |
| Game Over, level death, practice death | Buttons | Main Menu / Map / Practice, and only once the buttons are unlocked (§6.4) |
| Level complete | Buttons | Map |
| Match panel | Lobby / Exit | Lobby |
| Watching a match | Options | Options (back to the panel) |
| Tutorial | Skip | First launch: ignore on page 1, otherwise previous page. Replay: close |
| Power-up demo | "Close demo" | Close |
| Welcome Back | Claim / Decide later | Same as "Decide later" |
| What's New | Continue only | Same as Continue |
| Alerts and sheets | Cancel | Cancel; blocked while saving |

Use `BackHandler`, or predictive back callbacks, at the same level as the overlay.

### 1.4 Layer order

Bottom to top (`GameOverlayView.body`, lines 72–358):

1. Danger gradient at the top edge.
2. Thumb strip, when the run has one.
3. Touch pad, only in `play`.
4. Level header and score.
5. Pause, bank counts, timers, Burst and 2× (or bank counts only, when paused or counting down).
6. Match HUD, attack warning, low-ground warning, rescue heart.
7. Countdown.
8. Scrim, then the menu page or panel.
9. Confetti, or "You Win!" (z 30).
10. Welcome Back (z 40).
11. What's New (z 45).
12. Tutorial (z 50).
13. Nearby invite banner (z 60): only in `title`, and not over the tutorial.

**Scrim** (lines 2059–2077). `title`: opaque `GameBackdrop`. Other menu states: canvas colour at 82%. `paused`, `cleared` and `dead` add a system blur (`ultraThinMaterial`) at 55%. When the lobby is open over a match, the backdrop is opaque and the match runs on unseen. The scrim is hidden until the Game Over panel appears, and while watching a match.

**Android proposal:** a plain 88–90% scrim looks almost the same. Real blur (`RenderEffect`, API 31+) is optional.

**Panel width:** at most 420, with 24 side margins in non-title states. Title pages have 28 side margins; the Map and Home have 0.

### 1.5 Launch and overlay sequence

(`GameOverlayView`, lines 365–600)

1. **Tutorial never seen:** the lesson starts straight away on the play screen ([Guided Practice](../Docs/how-to-play.md#guided-practice-2027-01-01)). Skipping or finishing it **starts Level 1**. The first time, it also grants the welcome bonus (500 rings and 10 gems). For a brand-new player, the current version's What's New is marked seen.
2. **Otherwise:** show What's New if this version has unseen notes. After Continue, check Welcome Back.
3. **Welcome Back** needs all of: state `title`, a claim available, not deferred, no What's New, no tutorial. It is checked again on returning to `title`, when the app comes to the foreground, after closing a replayed tutorial, and on leaving the Forge for Home. "Decide later" defers it for 30 minutes, in memory only.
4. **Rating prompt:** when Home has been quiet (nothing over it) for 1.2 s and `ReviewPrompt.shouldAsk` is true. That needs at least 20 rounds, at least 3 play days, a pending "happy moment", and not having asked in this version. Happy moments: a new best, claiming day 7, or reaching a best-level milestone (every 5 levels).
5. **Existing player** means: tutorial seen, or total rings above 0, or any leaderboard entry.

Panels in this group fade and scale from 0.96: in over 0.22 s ease-out, out over 0.18 s. The tutorial fades over 0.2 s.

**Deep links:** `https://mujassir.com/staylow/join/?code=…` and `staylow://join?code=…`. The link waits until state is `title`, closes the tutorial, opens Multiplayer and shows a Join card there. A player's own link makes them captain again with the same code.

**App going to the background:** steering is cleared, and a run in `play` pauses. In a match the pause request is made too; see the gameplay and multiplayer docs for what a match does with it.

**Music by state:** `play`/`countdown` game music; `dead` a death sound (different for top and bottom); `title`/`paused`/`cleared` menu music.

---

## 2. Design tokens

### 2.1 Colours

The shipping app only ever uses **Light**. The dark values exist and are complete, but no user can reach them (§14). They are listed so a later dark theme matches.

**Game palette** (`UI/GameStyle.swift`)

| Token | Light | Dark | Used for |
|---|---|---|---|
| `canvas` | `#F2F0FB` | `#0B0920` | Menu background |
| `text` | `#1B1440` | `#FFFFFF` | Main text |
| `softText` | `#443B70` | `#C3BDE8` | Secondary text |
| `accent` | `#7BE01E` | `#8CFF26` | Primary key face |
| `accentEdge` | `#458D08` | `#4C9A0C` | Primary key lip |
| `onAccent` | `#10220A` | `#10220A` | Text on accent |
| `accentInk` | `#3B8206` | `#8CFF26` | Small lime icons and text |
| `key` | `#FFFFFF` | `#2A2459` | Neutral key and card face |
| `keyEdge` | `#C6BFE6` | `#181437` | Neutral key lip, outlines |
| `gold` | `#946000` | `#FFD62E` | Rings, best, stars |
| `gem` | `#8A1FD6` | `#CB82FF` | Gems |
| `flame` | `#D95A05` | `#FF8A2B` | Forge, hearts, warnings, bosses |
| `sky` | `#0B78B8` | `#4FC8FF` | Level, info |
| `glow` | `#B9A6FF` | `#5B3BFF` | Backdrop glow, logo shadow |

**App theme** (`Game/AppTheme.swift`)

| Token | Light | Dark |
|---|---|---|
| `canvas` (behind the playfield) | `#F5F5F0` | `#000000` |
| `primaryText`, `controlLabel`, `secondaryButtonText` | `#1B1440` | `#FFFFFF` |
| `secondaryText` | `#2C2457` | `#E4E0FF` |
| `mutedText` | `#645C8C` | `#A29BD0` |
| `dimText` | `#6B6392` | `#8C85BD` |
| `softText` | `#443B70` | `#C3BDE8` |
| `panelFill`, `gameOverPanelFill` | `#F2F0FB` | `#130F2E` |
| `panelStroke` | `#C6BFE6` | `#3D3577` |
| `divider` | `#DFDAF3` | `#17132F` |
| `primaryButtonFill`, `appearanceSelectedFill` | `#7BE01E` | `#8CFF26` |
| `primaryButtonText`, `appearanceSelectedText` | `#10220A` | `#10220A` |
| `secondaryStrongFill` | `#E8E4F7` | `#3A3270` |
| `controlTint` (switches, sliders) | `#4FAE10` | `#5FC41A` |
| `appearanceIdleFill` | `#DFDAF3` | `#2A2459` |
| `appearanceIdleText` | `#443B70` | `#C3BDE8` |
| `leaderboardTop` | `#946000` | `#FFD62E` |
| `panelShadow` | black 18% | black 55% |

**Playfield**

| Token | Light | Dark |
|---|---|---|
| `background` | `#F5F5F0` | `#000000` |
| `ink` (bars) | `#1A1A1C` | `#F4F4F0` |
| `green` | `#2E9E52` | `#59D973` |
| `danger` | `#C72E2E` | `#B43232` |
| `popupStroke` | white | black |
| `ring` | `#EBAD14` | `#FFD62E` |

**Fixed colours**

| Use | RGB, 0–1 |
|---|---|
| Notification badge | .90, .18, .20 |
| Game Over title | .78, .18, .18 (dark: 1, .30, .34) |
| Game Over panel stroke | .75, .22, .22 at 85% |
| Danger gradient | .70, .16, .16 at 35% |
| Magnet timer | .90, .18, .20 |
| Slowdown timer | .15, .72, .78 |
| Burst gold, top to bottom | 1, .90, .36 → 1, .56, .06 |
| Burst ready lip / halo | .70, .34, 0 / 1, .62, .08 |
| 2× Auto face / lip | .06, .46, .86 / .02, .26, .56 |
| Own ball | 1, .55, .12 |
| Other players' balls, in order | pink 1, .30, .66; blue .16, .42, .98; purple .58, .26, .92; cyan 0, .76, .86 |
| "Blocked" red | .80, .16, .24 |

### 2.2 Type

All text is the iOS system font (San Francisco), which is **not licensed for use on Android**.

| Style | iOS | Android proposal |
|---|---|---|
| `gameDisplay(size)` | System, black weight, **expanded width** | Bundle a wide black face: Roboto Flex (wght 900–1000, wdth 151) or Archivo Expanded Black |
| `gameLabel(size)` | System, heavy | Roboto Flex 800 |
| Body | System medium / semibold / bold | Roboto Flex 500 / 600 / 700 |
| Small badges | System rounded, heavy or bold | Nunito 800, or the label face |

- Nearly all titles, buttons and labels are UPPERCASE. Uppercase with the current locale.
- Labels on settings rows, statuses and small buttons have 0.3 tracking. IDs and codes have 1.5.
- Every changing number uses equal-width digits: `fontFeatureSettings = "tnum"`.
- Sizes are fixed: the iOS app ignores the system text size. Many single-line texts shrink to fit (minimum 0.4–0.85 of size). In Compose use `BasicText` with `TextAutoSize`. **Android proposal:** support font scaling up to about 1.3 on scrolling pages; keep the HUD fixed.

### 2.3 Shape, depth, spacing

| Item | Value |
|---|---|
| Large key (Play) | radius 22, depth 8 |
| Menu button, home tile | radius 18, depth 5 |
| Multiplayer key / Single Player key | radius 20 depth 7 / radius 16 depth 6 |
| Small key (Back, Invite, Share) | radius 12, depth 4 |
| Pause, mic | radius 13, depth 3 |
| Chip | radius 12, depth 3 |
| Card | radius 18 (14 for stat tiles, 16 for mission rows) |
| Panel | radius 24, 2 stroke, shadow radius 24 y 10 (Game Over: 28, y 12) |
| Panel padding | 22 horizontal; 28 vertical (26 for level complete and What's New) |
| Page | 16–18 between sections, 16 top and bottom |
| Minimum touch target | 44 (a few rows and icons are 32–40). **Android proposal:** 48dp targets, same visual size |

Corners are iOS "continuous" curves. Ordinary rounded corners are close enough.

### 2.4 Motion

SwiftUI `spring(response r, dampingFraction d)` is Compose `spring(dampingRatio = d, stiffness = (2π / r)²)`:

| response | 0.2 | 0.22 | 0.25 | 0.28 | 0.3 | 0.35 | 0.4 | 0.45 |
|---|---|---|---|---|---|---|---|---|
| stiffness | 987 | 816 | 632 | 504 | 439 | 322 | 247 | 195 |

| iOS | Compose |
|---|---|
| `phaseAnimator`, `repeatForever` | `rememberInfiniteTransition` |
| `keyframeAnimator` | `Animatable` with `keyframes` |
| `TimelineView(.animation)` | `withFrameNanos` loop driving a `Canvas` |
| `TimelineView(.periodic)` | A ticking `produceState` |
| `.numericText` content transition | `AnimatedContent` sliding digits |
| `matchedGeometry`, sheets with detents | Not used anywhere |

### 2.5 Icons

iOS uses SF Symbols, which **may not be shipped on Android**. Replace them with Material Symbols (Rounded, Fill 1, weight 700) or custom vectors.

| SF Symbol | Suggested Material Symbol |
|---|---|
| `play.fill`, `pause` (drawn), `forward.fill` | `play_arrow`, two capsules, `fast_forward` |
| `map.fill`, `infinity`, `figure.play`, `target` | `map`, `all_inclusive`, `directions_run`, `target` |
| `backpack.fill`, `bag.fill`, `trophy.fill` | `backpack`, `shopping_bag`, `trophy` |
| `questionmark.circle.fill`, `gearshape.fill`, `house.fill` | `help`, `settings`, `home` |
| `flame.fill`, `crown.fill`, `star.fill` / `star` | `local_fire_department`, `crown`, `star` filled / outlined |
| `heart.fill`, `heart.slash.fill`, `lock.fill`, `lock.open.fill` | `favorite`, `heart_broken`, `lock`, `lock_open` |
| `chevron.left/right`, `arrow.*`, `xmark`, `checkmark`, `plus`, `ellipsis` | `chevron_*`, `arrow_*`, `close`, `check`, `add`, `more_horiz` |
| `scope`, `flag.fill`, `flag.checkered` | `my_location`, `flag`, `sports_score` |
| `person.2.fill`, `person.fill`, `magnifyingglass`, `pin.fill`, `hand.raised` | `group`, `person`, `search`, `keep`, `block` |
| `square.and.arrow.up`, `keyboard`, `doc.on.doc`, `pencil` | `share`, `keyboard`, `content_copy`, `edit` |
| `mic.fill`, `mic.slash.fill`, `speaker.wave.2.fill`, `speaker.slash.fill` | `mic`, `mic_off`, `volume_up`, `volume_off` |
| `wifi`, `iphone.radiowaves.left.and.right`, `envelope.open.fill` | `wifi`, `phonelink_ring`, `drafts` |
| `eye.fill`, `clock.fill`, `hourglass`, `exclamationmark.triangle.fill` | `visibility`, `schedule`, `hourglass_top`, `warning` |

Drawn in code on iOS, to redraw as vectors: ring, gem, magnet, slowdown tortoise, ball, saw (`Game/*Style.swift`), the Burst star, the furnace, the thumb, hills and ribbon.

- **Burst star** (`UI/PlayControls.swift`): 11 points, inner radius 0.62 of outer, first point straight up.
- **Ring**: gold `1,.84,.18`, rim `.66,.40,.02`, gradient `1,.96,.56` → gold → `.95,.62,.04`, band a quarter of the size, with a highlight arc.
- **Gem**: facets in `.70,.18,1`, `.87,.58,1`, `.50,.05,.86` and `.78,.36,1`.
- **Magnet**: horseshoe opening right; red `.90,.18,.20`, blue `.18,.42,.92`, body `.72,.74,.78`.
- **Slowdown**: cyan `.10,.85,.92` disc, deep `.02,.55,.62`, cream tortoise, ink `.05,.18,.22`.

---

## 3. Shared components

(`UI/GameStyle.swift` unless noted; the last seven are in `UI/GameOverlayView.swift`)

| Component | Spec |
|---|---|
| **Raised key** `GameKeyStyle` | A face over a lip of the same shape, offset down by `depth`. Pressed: the face moves down by `depth` over 0.08 s ease-out. No ripple. The lip is included in the layout height. In Compose: `Modifier.drawBehind` for the lip, `offset` from `interactionSource`, `indication = null` |
| **MenuButton** | Full width, min height 54, `gameDisplay` 16 UPPERCASE, h-padding 12. Primary: `accent`/`accentEdge`, text `#10220A`. Secondary: `key`/`keyEdge`. Disabled: 38% opacity |
| **GameTile** | Icon over label. Height 92 by default. Icon size 0.3 × height in a frame of 0.34 × height, in the tint colour. Label 13 UPPERCASE. Gap 8. Badge at the top right, offset (6, −6) |
| **NotificationBadge** | Red capsule, white rounded bold 12, min width 22. Hidden at 0. Accessibility: "{n} to claim" |
| **BankPills** | Two capsules in `key`, gap 10, min height 38, h-padding 14. Ring icon 18, gem icon 19, number 16 in gold / gem. Number changes roll over 0.25 s. A "bump" scales to 1.16 in 0.07 s and back in 0.22 s. Accessibility: "Rings {n}", "Gems {n}" |
| **GameBackdrop** | `canvas`, plus a radial `glow` at 40% centred at (0.5, 0.26), radius 10 to 360 |
| **GameTitle** | `gameDisplay`, default 30, UPPERCASE, one line, shrinks to 0.6. Heading for screen readers |
| **BackButton** | `chevron.left` 18 bold on a 44×44 key, radius 12, depth 4. Label "Back" |
| **PageHeader** | Centred title (52 side padding, min height 44) with Back at the top left |
| **GameChip** | Full-width key, height 44, label 14 UPPERCASE. Selected: accent. Unselected: white with a 1.5 `keyEdge` outline. 0.15 s ease-out |
| **GameCard** | `key` fill, radius 18, optional 2 outline |
| **GameProgressBar** | Height 10 capsule on a `divider` track. Hidden from screen readers |
| **Stat tile** | Label 12 UPPERCASE `mutedText`; value 24 black, shrinks to 0.5; min height 68; card radius 14 |
| **Toggle row** | Label 14 UPPERCASE, switch on the right in `controlTint`. The whole row toggles. Padding 4 / 12 |
| **Volume row** | Label 12 and "{n}%" on the right; slider in 5% steps |
| **Choice row** | Title 14 UPPERCASE; chips with gap 6; optional note 11 below |
| **TouchGuard** | Wraps end-of-run buttons: 35% opacity and disabled for **1 s**, then fades in over 0.2 s. Stops a steering thumb from pressing a button |
| **PopIn** | Scale 0.8 → 1, y 24 → 0, fade; spring .4/.65, delayed 0.08 s per item. Reduce motion: 0.25 s fade |
| **ResumeButton** | §6.5 |

---

## 4. Home

`HomeView`, `UI/HomeView.swift`; sizes and places in `Game/HomeLayout.swift`. Design, colors and icons: [`Docs/home-redesign.md`](../Docs/home-redesign.md).

1. **Background**, the whole screen: sky, hills, saw strip, and a game that plays itself between the side keys (`Game/HomeGame.swift`). A picture only: no touches, sound or score. One still frame with Reduce Motion; it rests while something covers Home.
2. **Bank pills**, top left: rings over gems, white capsules, 30 high. Read as "Rings {n}", "Gems {n}". **The player**, top center: their avatar as a gold-framed ball on a blue bar with a gold shield and their name. Opens Edit Player, read as "Your profile, {name}". With no profile: a +, on a yellow "Add your name" bar, read as "Make a profile", which it opens.
3. **Title**: a picture, `home-title`. Read as "Stay Low".
4. Only if the best score is above 0: crown and "BEST {score}", 14.
5. **Play** key: 178 × 86, narrower on narrow phones. "Play" 30 UPPERCASE. Subtitle 13 UPPERCASE: "Map · Level {n}", "Map · Boss {n}" or "Arcade". Accessibility: "Play, {subtitle}".
6. **Keys**, each with its name below:

| Place | Key | Name shown | Opens |
|---|---|---|---|
| Top right (46, no name) | Settings | | Settings |
| Left (56) | Missions | Missions | Missions. Badge: missions ready to claim, read as "Missions, {n} to claim" |
| Left | Inventory | Inventory | Inventory. Flame badge while today's hot forge is unused, read as "Inventory, hot forge ready" |
| Left | Shop | Shop | Shop |
| Right (56) | Leaderboard | Ranks | Leaderboard |
| Right | Practice | Practice | Practice setup |
| Right | How to Play | How to | Tutorial replay |
| Bottom (74) | Map | Map | Level map |
| Bottom | Arcade | Arcade | A run at once, or the tutorial if it was never seen |
| Above the bottom row (58, full width) | Play with Friends | On the key | The team page (`arcade`). Shows "{n} in team", else "{n} online"; read as "Play with Friends, {n} in your team" or "…, {n} online" |

Sizes don't follow the phone's text size: everything has its fixed place.

**Day and night:** Home is sunny from 6 AM to 7 PM and a starry night for the rest, by the phone's clock (`HomeTime`).

**What Play does.** It starts the mode played last (`LastPlayed`, `Game/GameSession.swift` 214). With nothing stored: Map if any map level has been passed, otherwise Arcade.

- Map starts the current level directly, without the level card. With no hearts left for it, it opens the Map with the Out of hearts sheet.
- Arcade starts a run, or the tutorial if it was never seen.

---

## 5. In the run: HUD and controls

### 5.1 Layout

Sizes are for phones. On tablets the whole HUD is scaled (§13.1). Everything respects the safe area except the thumb strip, touch pad and danger gradient.

| Position | Element |
|---|---|
| Top edge, full width | Danger gradient, 48 high, shown while the ball is close to the top (0.2 s) |
| Top left (8, 8) | Pause, then gems, then this run's rings. Gap 8 |
| Under it, gap 10 | Magnet timer, slowdown timer, doubler badges |
| Top centre | Map levels only: level HUD |
| Top right | Score |
| Top centre, 64 down | Matches only: match chip and warnings (§11.7) |
| Bottom corner, or thumb strip | Burst and 2×. **Not in map levels** |

- **Pause:** two 5×16 capsules on a 40×38 key inside a 44 target. "Pause". Absent in matches; an online match with voice shows the mic there (§11.10).
- **Counts:** gem icon 14 and ring icon, numbers 15 in `gem` and `gold`. Gems show the bank. In Practice they show gems picked up this practice, from 0. While paused or counting down, only these counts remain (18 from the top, 16 from the left).
- **Score:** 20, right-aligned, shrinks to 0.6. Accessibility: "Score {n}". In Practice it is the word "Practice" at 14.
- **Magnet / slowdown timers:** 44 badge with a 36 ring, 3.2 round stroke starting at 12 o'clock and running down, 22% track, icon 18. They scale and fade in over 0.2 s. Accessibility: "Magnet {n} seconds", "Slowdown {n} seconds".
- **Doubler badges**, refreshed every 30 s: "2× rings · 42 min" (gold) and "2× gems · 12 min" (gem). 11 rounded heavy on a capsule. Accessibility: "Ring Doubler, 42 min left".
- **Arcade's speed level is not shown during play**, only on Pause and Game Over.

### 5.2 Burst button

(`UI/PlayControls.swift`)

- 52 round key, lip 4, star 26. Gold fills from the bottom by `charge / capacity` (spring .35/.7).
- **Not ready:** disabled; star in `text` at 30–65% by charge; 2.5 `keyEdge` ring. Accessibility: "Burst charge {n} of {m}".
- **Ready:** white star with a brown hard shadow, white ring, orange lip. The star pulses 0.95–1.22 every 0.4 s, and a halo grows to 1.5 while fading over 0.8 s. Accessibility: "Burst ready".
- **Auto Burst badge** at the top right (8, −4), when Auto Burst is armed: "×{n}" saves, or "∞" with the unlimited pass. In Practice, "∞" if its Auto Burst option is on. Never in matches. Accessibility: "Auto Burst, {n} saves", "Auto Burst, unlimited", "Auto Burst on".

### 5.3 2× button

- Same 52 size. `forward.fill` 12 over "2×" 16. Before it is unlocked in the Shop, an **invisible placeholder** keeps its space, so Burst doesn't move.

| Mode | Look | Set by |
|---|---|---|
| Off | Plain key | Single tap when on |
| Manual | Lime, "ON" tag | Single tap |
| Auto | Blue, "AUTO" tag | Double tap, or 0.45 s long press |

- Accessibility: "2x speed off / manual / auto". Hint: "Single tap for manual 2x in the lower 75%. Double tap or long press for auto re-enable."
- **Android note:** `combinedClickable` delays single taps while it waits for a second. Prefer acting on the first tap at once and upgrading to Auto on a second tap.

### 5.4 Where the buttons go

| Controls | Place |
|---|---|
| Two thumbs | Bottom left, Burst above 2×, gap 12, 14 from the side, 22 from the bottom |
| One thumb, Whole screen | The same stack, bottom right |
| One thumb, Thumb strip | Side by side in the strip, gap 12, 18 from the side, vertically centred. Right by default, or left with "Buttons on the right" off |

**Thumb strip:** 112 high plus the bottom safe area (56 on iPad), `canvas` fill, 2 `divider` line on top, with a faint chevron–dot–chevron in the middle at 35%. The playfield ends above it. The strip is fixed when a run starts; changing the setting mid-run applies to the next run.

### 5.5 Touch control

(`UI/MovePadView.swift`) The pad covers the **whole screen** in both styles, under the buttons. It tracks raw touches.

- The **newest finger steers**. Lifting it hands control back to the finger still down.
- **Two thumbs:** holding the left half rolls left, the right half rolls right. Judged by the finger's current x, so sliding across the middle changes direction. Lifting the last finger stops the ball.
- **One thumb:** the ball's target moves by the finger's sideways movement, wherever the finger is. A new finger starts again from the ball's position. Lifting does **not** cancel: the ball finishes the move, so quick flicks work.
- Leaving `play` clears all touches and input.

**Android proposal:** one `pointerInput` with `awaitPointerEventScope`, tracking pointer IDs in order. Treat `ACTION_CANCEL` as a lift. Use historical positions for smooth sliding. Set `systemGestureExclusionRects` for the thumb strip so sliding near the edge doesn't trigger Back (Android caps this at 200dp per edge). Haptic and visual feedback stay as on iOS.

### 5.6 Level HUD (map levels)

(`UI/LevelResultViews.swift` 1–121) Centred, spacing 5, 10 from the top:

1. "Level {n}", or "Boss · {n}" in flame. 13 UPPERCASE.
2. Progress bar 80 wide and "{passed}/{goal}" 11.
3. Chips on `key` at 80%:
   - **Ring share:** ring icon, "{n}%", three small stars. Gold at 3 stars, sky at 2, soft otherwise.
   - A crossed-out ↺ after a resume, and a crossed-out Burst if used: the third star is gone.
   - **Star goal**, on the 20 levels that have one: "4x", "5x + 3x", "Low 3x", "2x+ 1/3", "Full 2/4", "Icy 3/5", "Special 3/8" or "Stay low". A tick and lime when met; struck through in flame when lost.

Accessibility: "Level {n}, {p} of {g} bars, {s} percent of rings", then ", three star goal missed" / ", three star goal done" / ", three stars need {goal}", then ", three stars no longer possible".

### 5.7 Text drawn on the playfield

These popups are drawn by the game canvas, not Compose. Behaviour is in `01-gameplay.md`; the copy is listed here for translation: "LEVEL {n}", "BOSS · LEVEL {n}", "FINISH", "BURST!", "AUTO BURST!" (with "Unlimited pass", "This run's pass save", saves left or "No saves left", or "Practice"), "Head start: Level {n}", "Faster!", "Saw rising!", "Last one standing!", "Partner rescued! +{n} gem(s)", "Partner down! Get rings!", "{n}x Combo", and score numbers.

---

## 6. Pause, countdown and results

### 6.1 Countdown

(lines 933–965) Shown for 3 s after any resume, and before a match. **Fresh solo runs and map levels start with no countdown.**

Canvas veil at 55%. The number is 140 in `accent` with an 8 hard shadow in `accentEdge`. Each new number scales in from 1.35 (spring .28/.62). "GET READY" 18 below. Touches pass through. The bank counts stay visible.

### 6.2 Pause

(lines 1554–1595) Panel with title "Paused" 34, three stat tiles, and buttons.

| Run | Tiles | Buttons |
|---|---|---|
| Arcade | Level, Rings, Score | Resume (primary), Main Menu |
| Map level | Level, Rings, Bars | Resume, Map |
| Practice | Level, Rings, Time (m:ss) | Resume, End Practice |

Main Menu ends the run and records it like a Game Over. Matches can't be paused.

### 6.3 "Sliding?" suggestion

Shown instead of Pause, **once ever**, when a Two thumbs player drags sideways 44 or more with two separate touches since launch (`Game/ThumbDetector.swift`).

- Title "Sliding?" 30.
- "Two thumbs steers by holding a side. To steer by sliding, pick One thumb."
- The Controls chips and, for One thumb, the Slide area chips (height 40) with the note "From the next run".
- Controls preview (§10.4).
- Resume (primary).
- "You can change this any time in Settings." 12.

### 6.4 Game Over (Arcade)

(lines 1669–1882) Red-stroked panel, sitting 80 above centre when there is room.

**Reveal:**

| At | What |
|---|---|
| 0 | The ball falls; nothing over the playfield |
| 700 ms | Panel: scale 0.8 → 1, up from 100 below, fade; spring .4/.72. Title scales from 1.6 |
| 1,050 ms | Score counts up from 0 over 0.55 s ease-out; tiles and pills pop in |
| 1,650 ms | Buttons pop in, locked for 1 s by TouchGuard |

Reduce motion: everything fades in together over 0.25 s. TouchGuard still applies.

**Content:**

1. "Game Over" 32, red. After beating a best from an earlier run it becomes "New Best!" in gold, throbbing to 1.08 every 0.8 s with an orange glow, with confetti and a haptic. A first-ever run never counts as a new best.
2. "Score" 13 and the number: 54, or 44 / 38 / 34 from 1 million / 10 million / 100 million.
3. Only if the score is at least 80% of the best: "Congrats! {n} over your old best", "You matched your best" or "{n} to beat your best". 14 gold.
4. Tiles: Level, Rings.
5. Bank pills.
6. **Play Again** (primary).
7. Tiles (height 70): Leaderboard, Main Menu.
8. **Resume** button, or the quick-death help.
9. **Share Score**, a small link: "I scored {n} in Stay Low and reached level {n}! Can you beat it? https://staylow.io", or "New best in Stay Low: {n}, level {n}! …" after a new best. It goes with a picture (`ui/ShareCard.kt`, 1080 × 1350): STAY LOW, the player's avatar and name, Game Over or New Best!, score, level, rings, "Can you beat it?", staylow.io, and the App Store and Google Play icons. No avatar: the name's first letter. No chosen name: neither.

**Confetti** (`UI/ConfettiBurst.swift`): 110 pieces from both bottom corners, speed 1,500–2,150, angle 58–80° inwards, drag 2.2, fluttering. 4.2 s, fading over the last 0.6 s. Colours: accent, gold, sky, gem, flame. Not shown with reduce motion.

**Quick-death help** (`Game/NewPlayerHelp.swift`): after 3 deaths in a row under 20 s each, at most once a day. Game Over then shows only the title, the score and this. A failed map level shows the card above its usual buttons:

- A card: "Red line trouble?" "Roll off the edge sooner." (died at the top) or "Saw trouble?" "Wait for a bar below, then drop." (died at the bottom), with **Practice This**: only that goal of the lesson, then a new run.
- "Resume · Free" (primary).
- Text button "Back to Home".

### 6.5 Resume button

(lines 2257–2329) "Resume", currency icon 24, price. Min height 54, 3 outline.

- **Price:** rings for a player's first 5 resumes ever (250, doubling within a run), then 2 at 5 gems, then 10 gems, doubling within a run (`Game/RingEconomy.swift`).
- **Rings:** fill `1,.96,.80`, edge `1,.84,.18`, text `.42,.25,0`.
- **Gems:** fill `.95,.89,1`, edge `.54,.16,.86`, text `.30,.05,.52`.
- **Can't afford:** greyer, disabled, icon 20, with "Need {n} more rings" or "Need {n} more gems" (singular for 1). Rings disabled: fill `.96,.94,.88`, edge `.87,.82,.64`. Gems disabled: fill `.93,.91,.96`, edge `.78,.71,.87`.
- Accessibility: "Resume for {n} rings", plus the shortfall.

### 6.6 Level death

(lines 1884–1957) Same red panel, rising 80 with a fade at 700 ms.

1. "Level {n}" or "Boss · Level {n}" 30, red.
2. "{passed} / {goal} bars" 26, and a progress bar up to 220 wide.
3. If a retry costs a heart: the hearts line (§7.8).
4. If passed before: "Best" and three small stars. Accessibility: "Best {n} of 3 stars".
5. **Retry** (primary), **Map**, then "Resume · Free" or the Resume button.
6. "Resuming rules out ★★★" 12.

Buttons sit behind TouchGuard. Retry with no hearts opens the Map with the Out of hearts sheet.

### 6.7 Level complete

(`UI/LevelResultViews.swift` 123–260) Enters with scale from 0.85 and a fade.

1. "Level {n} passed" (accentInk) or "Boss beaten!" (flame), 26.
2. Three stars, 44, the middle one 8 higher.
3. "Rings {n}%" 16 gold, then why a star was missed:
   - "★★ needs 50% of the rings: you got {n}%"
   - "★★★ needs {60|65|70|75}% of the rings: you got {n}%"
   - "★★★ needs no resume and no Burst", "★★★ needs no resume: you resumed", "★★★ needs no Burst: you used Burst"
   - "★★★ needs {goal}: {shortfall}". Shortfalls: "your best was {n}x", "you landed none", "you landed {n}", "you cleared {n}", "you landed on {n}", "you went too high".
4. Reward card, only the rows that apply: "Boss ×2" ("+{n} rings, +{n} gems", or "nothing collected"), "Bonus" ("+{n} gems"), "New stars" ("+{n} rings").
5. Bank pills.
6. **Next** (primary), then **Replay** and **Map** side by side.

| At | What |
|---|---|
| 450 ms | First star (spring .3/.5, ring haptic) |
| +320 ms each | Next stars |
| After the last | Rewards fade in, 0.35 s. Celebration haptic with 3 stars or a bonus |
| +400 ms | Buttons (spring .4/.75) |

Next opens the Map, plays the pass animation and then opens the next level's card. Map plays the animation only.

### 6.8 Practice death

Neutral panel. "Practice" 32, tiles Time and Deaths (flame), **Continue** (primary, free), **End Practice**. Fades in at 700 ms.

---

## 7. Level map

`UI/LevelMapView.swift`. Data: `Game/LevelMap.swift`. **116 levels in 10 zones, up to 348 stars.**

### 7.1 Frame

- **Top bar:** Back (44×40), centred "Map" 20 with "{n} / 116 passed" 12, and a star pill "{n} / 348" 14 gold. Accessibility: "{n} of 348 stars".
- The map scrolls edge to edge, without a scroll bar, and opens centred on the current level.
- **Bottom right:** a 48×44 key with the `scope` icon, "Go to current level". Scrolls over 0.4 s.
- **Bottom left:** the hearts badge, only once Zone 2 is open.

### 7.2 Zones

| # | Name | Levels | New bar type | Opens with |
|---|---|---|---|---|
| 1 | Sky | 1–20 | none | always |
| 2 | Edges | 21–30 | Side bars | 45 ★ in Zone 1 |
| 3 | Frost | 31–40 | Icy bars | 23 ★ in the zone before |
| 4 | Spring | 41–50 | Bouncy bars | 23 ★ |
| 5 | Drift | 51–60 | Moving bars | 23 ★ |
| 6 | Crumble | 61–70 | Crumbling bars | 23 ★ |
| 7 | Mud | 71–80 | Sticky bars | 23 ★ |
| 8 | Flicker | 81–90 | Blinking bars | 23 ★ |
| 9 | Current | 91–100 | Conveyor bars | 23 ★ |
| 10 | Boss Rush | 101–116 | none; every boss again | 23 ★ |

Every zone also needs all levels of the one before it passed.

**Zone scenes** (RGB 0–1):

| # | Sky top | Sky bottom | Ground | Scenery |
|---|---|---|---|---|
| 1 | .45,.78,1 | .68,.90,1 | .42,.80,.35 | cloud (white) ×2, sun 1,.85,.2, bird .4,.58,.85 |
| 2 | .55,.62,.86 | .72,.76,.92 | .42,.45,.62 | mountain .4,.43,.6, flag 1,.4,.35, cloud white |
| 3 | .62,.88,1 | .86,.96,1 | .92,.97,1 | snowflake .3,.62,.9, mountain .45,.64,.84, snowflake .2,.5,.85. Ribbon .2,.48,.8 |
| 4 | 1,.72,.86 | .82,.95,.62 | .45,.78,.3 | flower 1,.35,.6, leaf .3,.7,.25, flower 1,.8,.2, ladybird .9,.2,.2 |
| 5 | 1,.8,.5 | 1,.9,.68 | .92,.66,.35 | wind white, sun 1,.6,.15, tornado .85,.6,.35 |
| 6 | .86,.68,.52 | .94,.82,.68 | .6,.42,.28 | columns .6,.45,.32, mountain .66,.48,.34, hammer .5,.36,.26 |
| 7 | .62,.72,.4 | .76,.82,.52 | .42,.36,.2 | drop .45,.38,.22, tree .3,.48,.2, bubbles .85,.9,.6 |
| 8 | .28,.2,.52 | .48,.34,.72 | .2,.14,.38 | sparkle 1,.95,.6, moon and stars 1,.9,.5, bolt .75,.6,1 |
| 9 | .18,.62,.72 | .10,.42,.58 | .05,.3,.45 | fish 1,.65,.3, waves .6,.9,1, bubbles .75,.95,1, fish 1,.9,.4 |
| 10 | .32,.08,.12 | .6,.16,.14 | .2,.05,.08 | crown 1,.82,.2, flame 1,.5,.15, bolt 1,.9,.4, flame 1,.35,.2 |

### 7.3 Geometry

Top to bottom, Zone 1 first. Each zone is a 150 header plus 96 per level; the finale is 420.

- Level `n` sits at `x = width × (0.5 + 0.3 × sin(1.15 n))` and `y = zoneTop + 150 + (index + 0.5) × 96`, where `index` is its place in the zone from 0.
- The road between two levels is a cubic curve whose two control points sit at the mid y, below the first level and above the second.
- **Scenery** item `i` of (levels + 2) alternates left and right edges. With `seed = 97i + 31·zone` and `jitter = (sin seed + 1)/2`: `x = width × (0.04 + 0.1·jitter)` on the left or `(0.86 + 0.1·jitter)` on the right; size `22 + 20·(cos(1.7·seed) + 1)/2`; 85% opacity. The symbol is `decor[(i + zone) % count]`.
- **Hills** at the bottom of each zone: two waves of 48 steps. Back: height 70, 3 bumps, ground at 55%. Front: height 50, 2 bumps, solid.

**Performance:** iOS draws only zones within one screen of the viewport. In Compose, use a `LazyColumn` with one item per zone and draw road and scenery with `drawWithCache`. The road must be drawn past each zone's edge and clipped, so the pieces join; the player's ball needs a higher z-index than neighbouring zones.

### 7.4 Drawing

**Road**, bottom to top, round caps:

| Stroke | Width | Colour |
|---|---|---|
| Edge | 30 | black 16% |
| Surface | 22 | 1,.96,.86 |
| Trail ahead | 5, dash 3/12 | .80,.72,.56 |
| Walked | 14 | 1,.78,.20 |
| Walked shine | 4, dash 10/14 | white 45% |

**Zone banner**, 26 from the top of the zone, above the road: a ribbon with 10-deep notched ends, holding a flag (or lock) and "Zone {n} · {name}" 17 white UPPERCASE. Ribbon colour is the ground colour, or grey .45 when locked. Below it, a card up to 280 wide with "{stars} / {max}" and one of:

- "Learn the ropes. No bosses here." (Zone 1)
- "New at level {n}: {bar type}" (Zones 2–9; `n` is the zone's 5th level)
- "Every boss again: faster, with more bars" (Boss Rush)
- Locked: "Pass every level of Zone {p}, and earn ★ {need} there ({have} so far)"
- Locked, all passed: "Needs ★ {need} from Zone {p}: {n} more to go"

**Locked zones** are covered by white fog (70% → 45%) with clouds every 90.

**Level nodes:** 52 circle, or 70×63 gate for a boss (top corners 35, bottom 12). 6 lip, 3 white outline at 70%, a shine at the top, soft shadow.

| Node | Face | Side | Content |
|---|---|---|---|
| Passed | .32,.80,.32 | .16,.50,.16 | White tick, 22 |
| Current | 1,.78,.16 | .78,.50,0 | Number 20; white ring pulsing 0.95–1.15 every 0.9 s |
| Locked | .86,.86,.90 | .60,.60,.68 | Lock 11 and number 14 |
| Boss passed | .95,.35,.30 | .62,.16,.14 | Tick 28 |
| Boss open | .98,.30,.25 | .60,.12,.10 | Number 22, "BOSS" 10, crown on top |
| Boss locked | .62,.52,.56 | .40,.32,.36 | Lock, number 16, crown |

- Passed levels have three stars in an arc above (15, 19, 15; tilted −18°, 0°, 18°).
- Pressing scales to 0.92 and drops 3 (spring .2/.6). **Locked nodes can be tapped**: the card explains why.
- Accessibility: "Level {n}" or "Boss, level {n}", then ", passed, {s} of 3 stars" / ", next to play" / ", locked".

**Player marker:** the orange ball, 30, floating 48 above the level (58 above a boss), bouncing 10 every 0.45 s over a shrinking shadow.

### 7.5 Pass animation

(lines 197–283) After Level complete. The map opens showing the moment before the pass.

1. The tick stamps in from 0.2 (spring .3/.5), land haptic.
2. Stars appear one per 240 ms, each swelling to 1.6, ring haptic.
3. After 300 ms, on a first pass, the ball travels the road over 0.8 s with a 26-high hop. The road turns gold behind it and the map follows. Land haptic.
4. If the next level is a boss, it shakes sideways by 6 for 0.4 s.
5. If a zone opened: a lime banner "Zone {n} unlocked!" with the zone's name slides down for 1.4 s, celebration haptic.
6. If a title was earned: scroll to the finale over 1.2 s, then the title card.
7. Otherwise, after Next: the next level's card opens (spring .3/.85).

A replay does steps 1–2 only. Reduce motion jumps to the end state.

### 7.6 Level card

(lines 1320–1511) Slides up from the bottom over a 45% black dim. Panel radius 24, up to 420 wide; flame outline for bosses. Tapping outside or X closes it (0.2 s).

1. "Level {n}" or "Boss · Level {n}" 22, "Zone {z} · {name}" 13, close button.
2. Best stars (24) and "{n} bars".
3. One of:
   - Boss Rush: "Boss {n} again", "+{n}% speed, +{n}% bars". Under it: "Saw bars", "Never land on them. Drop past the open side."
   - A bar type's first level: "New: {type}" and its hint.
   - Otherwise, if the level has special bars: "Bars" and their icons.
4. Rules card:
   - ★ "Pass the level"
   - ★★ "Collect 50% of the rings"
   - ★★★ "{p}% of the rings, no resume", plus ", {goal}" on goal levels. `p` is 60 (levels 1–5), 65 (6–10), 70 (11–20), 75 (21 and up).
   - Bosses: "Boss" "★★ or more doubles the rings and gems you collect"; "Bonus" "★★★ first try: +{n} gems" (until passed); "Saw" "The saw rises in waves".
5. **Start**, or **Play Again** if passed. If it costs a heart: "Costs 1 heart · back when you pass" (read as "Costs 1 heart, given back when you pass").
6. If locked, the reason instead of the button:
   - "Pass every level of Zone {p} to open this zone"
   - "Earn {n} more ★ in Zone {p} to open this zone"
   - "Open Zone {z} first"
   - "Pass level {n−1} first"

| Bar type | Hint | SF Symbol |
|---|---|---|
| Side bars | They hug a wall. Cross the screen to the open lane. | `arrow.left.to.line` |
| Icy bars | The ball keeps sliding after you let go. | `snowflake` |
| Bouncy bars | Landing throws the ball back up toward the top. | `arrow.up.and.down` |
| Moving bars | They slide side to side. The ball rides along. | `arrow.left.arrow.right` |
| Crumbling bars | They break a moment after you land. Keep dropping. | `square.split.diagonal` |
| Sticky bars | The ball moves at half speed while on them. | `drop.fill` |
| Blinking bars | Solid only while shown. Time your drop. | `eye.slash` |
| Conveyor bars | They push the ball to one side. | `chevron.right.2` |

**Star goals** by level (`LevelMap.starGoals`):

| Goal text | Levels |
|---|---|
| a 2x combo / a 3x combo / a 4x combo / a 5x combo | 5 / 10, 24 / 15 / 64 |
| a 5x combo and a 3x combo | 20 |
| a 3x combo from the lower half / a 4x combo from the lower half | 44 / 84 |
| 3 combos of 2x or more | 54 |
| every ring on 4 bars / 6 bars | 34 / 74 |
| landing on 5 side bars / 5 icy bars / 5 bouncy bars | 29 / 39 / 49 |
| landing on 6 moving bars / 6 crumbling bars / 6 sticky bars | 59 / 69 / 79 |
| landing on 7 blinking bars / 8 special bars | 89 / 99 |
| staying out of the top quarter | 94 |

### 7.7 Finale and titles

At the end of the road, a night-sky band (420) with a 92 trophy and a plaque card up to 300 wide.

| State | Trophy | Headline | Detail |
|---|---|---|---|
| Not finished | Grey, locked | The Champion's Trophy | Pass all 116 levels to become the Champion. |
| All passed | Gold, pulsing glow | You are the Champion! | Every level passed. Earn all 348 ★ to become a Legend. |
| All 348 stars | Gold, crown, purple sky | You are a Legend! | Every level, every star. Nobody plays it better. |

**Title card**, once, over a 55% dim: trophy with a glow, headline 26 gold, **Continue**. Texts: "You passed all 116 levels. Earn all 348 ★ to become a Legend." or "All 116 levels with all 348 ★. Nobody plays it better."

### 7.8 Hearts

(`UI/HeartsViews.swift`, `Game/Hearts.swift`) 5 hearts, one back every 20 minutes. Levels not yet passed cost one from Zone 2 on; passing gives it back. All three views update every second.

- **Badge** on the map: heart, count, and "m:ss" to the next one. "{n} of 5 hearts, next in m:ss".
- **Hearts line** on level death: "{n} hearts left", "1 heart left" or "No hearts left" (broken heart), then "· next in m:ss".
- **Out of hearts sheet**, centred over a 45% dim; tapping outside closes it:
  1. Close button, heart 44.
  2. "Out of hearts" 22, or "Hearts are back" if one returned while it was open.
  3. "Next heart in m:ss", or "{n} of 5 hearts".
  4. "New levels from Zone 2 cost a heart. Pass the level and you get it back. Replays are free."
  5. **Refill ◆ 15** (primary). Without enough gems: disabled, with "You have {n} gems". It becomes **Back to the map** once there are hearts.
  6. **Play Arcade**.

### 7.9 Play backdrop in map levels

(`PlayBackdrop`, lines 847–914) The zone's scene behind the playfield, kept faint: sky at 50%, 8 scenery items along the edges at 30% (sizes 22–36), hills 90 and 62 high at 28% and 40%. Fades over 0.35 s when the zone changes. Arcade and Practice show the Gear works room; a match shows one of five rooms, picked from its seed so everyone sees the same (#99). Drawings: `Docs/Art/arcade_backgrounds.py`.

---

## 8. Tutorial and power-up demos

### 8.1 Tutorial

`UI/TutorialView.swift`. Full screen, 5 pages, swipeable (`HorizontalPager`).

- **Top:** "{n} / 5" on the left; "Skip" capsule on the right, hidden on the last page.
- **Page:** illustration, title 28, body 16 (up to 440 wide).
- **Bottom:** page dots (8; the current one 24 wide), then a button: "Next", and on the last page "Let’s Begin" (first launch) or "Back" (replay).
- Tapping anywhere on a page goes to the next one, except on the last. Page changes take 0.25 s.

| # | Title | Body | Illustration |
|---|---|---|---|
| 1 | Stay low | Bars rise forever and carry you up with them. Touch the red line at the top or the saw at the bottom and it’s game over. | Bars and ball rising 16 every 1.4 s; "Don’t touch" on the red line; saw below |
| 2 | Hold to move | Hold the left or right half of the screen to roll that way. Let go to stop. | Two hands, "Left" and "Right", pressing in turn (1.1 s) |
| 3 | Walk off to drop | Roll off the edge of a bar to fall to a lower one. Each landing is +100, or +200 in the green zone. | Ball falling to the green zone every 1.2 s; "+100", "+200" |
| 4 | Rings and combos | Rings are +25 each, and +100 for all 3 or 4 on a bar. Fall past several bars for a combo, double from the lower half. Land safely to keep it. | Still: "3x Combo", "+25" |
| 5 | Power-ups | Use these to get out of trouble and score bigger. | Four tiles, below |

Illustrations are a 260×190 playfield drawn at 1.15×, radius 22, with a 5 white frame. They are hidden from screen readers, except the tiles.

**Page 5 tiles** (height 140, two per row). Tapping one plays its demo.

| Tile | Tag | Text |
|---|---|---|
| Burst | Button | Fill it with rings, tap to clear every bar. |
| 2× | Button | Faster rise. Double points down low. |
| Magnet | From level 3 | Pulls in all rings above the ball. |
| Slowdown | From level 10 | Slows the game for 10 seconds. |

Accessibility: "{title}, {tag}. {text}", hint "Plays a short demo."

**First launch:** a gold-outlined badge replaces page 5's body: "Welcome Bonus", 500 rings, 10 gems.

### 8.2 Power-up demos

`UI/PowerUpDemoView.swift`. A scripted animation, not the real game.

- "Close demo" (back arrow), title (Burst, 2×, Magnet, Slowdown) 24, "Demo" 13.
- A 320×520 playfield, scaled to fit, using the real Burst and 2× buttons.
- A caption card (17, min height 66) that crossfades and is announced to screen readers.
- **Replay** (primary) appears when it ends; its space is reserved.
- **Spotlight:** 30% dim with a hole around the thing being explained (72 circle for buttons, 56 for pickups, or the lower zone) and a pulsing gold ring.
- A hand taps the button when the script does: once, or twice for Auto.

| Demo | Captions in order |
|---|---|
| Burst | "Picking up rings fills Burst." → "Burst is full — tap it!" → "Stuck going up? Hit Burst." → "Burst clears every bar and drops you safely to the bottom." |
| 2× | "Tap 2× to double the speed and your points." → "Works while you’re in the lower part of the screen." → "Climb too high and it switches off." → "Double tap or hold for Auto — it turns back on each time you drop low again." |
| Magnet | "Grab the Magnet when you see it." → "It pulls in every ring above you." → "Great for filling Burst fast." → "Unlocks at level 3." |
| Slowdown | "Grab Slowdown when things get fast." → "Everything slows for 10 seconds — time to get low." → "Unlocks at level 10." |

The full scripts (positions, holds, easings) are plain data in lines 143–375 and port directly. Each step has a caption, a highlight, a change to the scene, an easing and a hold time.

**Burst effect in the demo**, matching the game: two shockwaves (12 and 6 wide, 0.6 s, the second 0.09 s later), 18 rays (0.45 s), bars breaking into pieces as the wave reaches them (1,200 per second), a flash at 30%, a shake that fades within about half a second, and "BURST!" with the points for 1.2 s. It wears the player's own Burst look. Reduce motion keeps only the flash and the text.

---

## 9. Economy screens

All four pages share a header, bank pills and 16 spacing.

### 9.1 Missions

`UI/ChallengesView.swift`; list in `Game/Challenges.swift`.

- Tabs: Daily, Weekly, Overall, each with a badge counting missions ready to claim. Overall has a second row: Levels, Time, Rounds, Collect.
- A note: "New missions at midnight." / "New missions every Monday." / "Claim each one once."
- **Row** (card radius 16; lime outline when claimable): title 15, progress bar (gold, lime when full), progress 12, reward, and a 70×44 button: "Claim", or a tick once claimed. Disabled until complete.

| Progress for | Text |
|---|---|
| Time up to 1 minute | "{v} / 60 s" |
| Minutes / hours | "{v} / 30 min", "{v} / 10 h" (one decimal) |
| Days | "{v} / 4 days" |
| Beat your max level | "Today {v} / {t} · Max {m}"; title gains ": reach level {t}" |
| Beat it several times | "{v} / 2 · Max {m}" |
| Anything else | "{v} / {t}" |

**Claiming:** strong haptic, then up to 8 rings or 5 gems pop out of the button and arc into the bank pill (0.07 s apart, 0.55 s flight, curving sideways). The bank counts up and bumps as each lands. With reduce motion, the number just changes.

Accessibility: "Claim {title}" or "{title}, claimed"; "Reward {n} rings".

### 9.2 Forge

`UI/ForgeView.swift`. Turns 1,000 rings into 5 gems. The first forge each day is hot: 10 gems.

1. Furnace drawing with three rings waiting above it.
2. Chips: ×1, ×5, Max.
3. "{rings} → {gems}" 22.
4. "Hot: 10 gems for today’s first forge" (flame) or "Hot again tomorrow".
5. A note: "Leaves {n} rings: enough for {k} resumes." ("1 resume"); "Leaves {n} rings." once the player has used up ring resumes; or, if short, a progress bar and "{have} / {need} rings".
6. **Forge**, which reads **Skip** during the animation.

The exchange happens at once; the animation is only for show, and the gem pill holds the old number until it ends.

| At | What |
|---|---|
| 0 | 10 rings fly from the ring pill into the chimney, 0.08 s apart, 0.56 s each |
| 550 ms | Ring haptics, 10 × 80 ms |
| 1,350 ms | Furnace glows and swells, 0.35 s |
| 2,000 ms | Strong haptic; up to 8 gems arc out, rest, then fly to the gem pill (spring .3/.5) |
| 3,550 ms | "+{n}" pops up (spring .35/.55) |

The furnace is drawn with rounded rectangles (lines 366–420) and has no image asset. Reduce motion goes straight to the total.

### 9.3 Inventory

`UI/InventoryView.swift`

1. **Forge card**, always at the top, flame outline when hot: "Forge", "1,000 → 5", hot note, chevron.
2. **Items**, only what the player has:
   - **Auto Burst:** saves "×{n}", description (as in the Shop), running passes "1 per run: {time} left" / "Unlimited: {time} left", and a switch reading "On" or "Off: Burst waits for you".
   - **Head start:** "L5 ×{n}  L10 ×{n}", "Next run", and chips Off, Level 5, Level 10. Unavailable ones are 40% and disabled.
   - **Running doublers:** name and "{time} left".
   - Nothing owned: "Nothing here yet. Items you buy in the Shop show up here." and **Go to Shop**.
3. **Looks:** Burst effect, Landing effect, Bar style. Chips show Classic ("Free") and every style ever bought ("{time} left" or "Ran out"). Tap to wear.
   - After one expires: "{style} ran out, so Classic is back. Buy more time in the Shop."
   - Only Classic: "More in the Shop."

Time left reads "42 min", "3 h 20 min" or "2 d 4 h", and updates every 30 s.

### 9.4 Shop

`UI/ShopView.swift`; prices in `Game/ShopCatalog.swift` and `Game/ShopStore.swift`. **Everything costs gems. There are no real-money purchases.**

If the player can't afford the cheapest item, a link "Get gems in the Forge" appears under the pills.

**Power**

| Card | Text | Options |
|---|---|---|
| Auto Burst | When the ball would die and Burst is full, Burst fires by itself. Each time uses a save, or buy an hour: one save in every run, or unlimited. | 1 save 4 · 3 saves 10 · 5 saves 15 · "1 hour, 1 per run" 12 · "1 hour, unlimited" 30 |
| Head start | Start the next run at a higher level, with its speed. Score and time start at zero. One use per run. | Level 5: 5 (needs best level 10) · Level 10: 12 (needs 20) |
| 2× Speed | Adds a 2× button next to Burst during play. Tap it to double the game speed and your score while you are in the lower part of the screen; it switches off when you climb above it. Double tap or hold to set it to Auto, so it turns back on by itself each time you drop low again. One-time unlock, yours to keep. | Unlock 5 (needs level 10) |
| Ring Doubler | Rings you collect in runs count twice. The clock runs whether you play or not. | 1 hour 5 · 1 day 20 |
| Gem Doubler | Gems you find on bars count twice. The clock runs whether you play or not. | 30 min 15 |

**Looks** (time-limited; buying again adds time and puts the look on)

| Kind | 1 day / 7 days | Styles |
|---|---|---|
| Burst effect | 6 / 20 | Fireworks "Bursts of every color." · Gem Shatter "Bars break into purple gem pieces." · Lightning "Blue and white flashes." |
| Landing effect | 3 / 10 | Dust "Puffs at the ball's sides." · Ripple "A ring spreads over the bar." · Stars "Gold sparks." |
| Bar style | 8 / 25 | Neon "Bright teal with a glowing edge." · Wood "Warm brown planks." · Ice "Pale blue with a frosty edge." · Candy "Pink with a white edge." |

**States and notes**

- Price keys show a note when disabled (45%): "Reach level {n}" or "Need {n} more".
- Auto Burst running: "A pass is running: buying it again adds an hour." Doubler running: "Running now: buying adds the time on."
- 2× Speed: "Opens at level 10. Your best so far is level {n}: reach level 10 in a run to unlock it.", or "Opens at level 10. You've reached level {n}, so it's yours to unlock.", or a gold "Unlocked".

**Confirm dialog:** "Buy {item}?" / "You have {n} gems. {m} left after buying. Find it in Inventory." / **Buy for {p} gems** / Cancel. For 2×, the last sentence is "The 2× button shows next to Burst in your next run." Item names: "3 saves, Auto Burst", "Auto Burst, unlimited, 1 hour", "Head start, Level 5", "Ring Doubler, 1 day", "Fireworks (burst effect), 7 days". Buying gives a strong haptic.

### 9.5 Welcome Back (daily gift)

`UI/DailyGiftView.swift`. Panel up to 340 wide over a 55% dim. Tapping outside does nothing.

1. "Welcome Back" 28, "Day {n} of 7" 13.
2. Seven day marks (27; day 7 is 38 with "+1,000"). Done: gold with a tick. Today: 3 gold outline.
3. Ring icon and the amount, 36. Days 1–7 pay 250, 250, 250, 300, 300, 350, 1,250.
4. A message and buttons:

| State | Message | Buttons |
|---|---|---|
| Ready | Your daily gift is ready. | **Claim** |
| Claimed | Come back tomorrow for {n} rings. | **Continue** |
| Missed 1–2 days | You missed a day. Keep your streak for 5 gems? / You missed 2 days. Keep your streak for 10 gems? | **Keep streak · {n} gems**, Start over, "Decide later" |

If the player can't afford to keep the streak, that button is disabled and a link appears: "You have {n}. Get gems in the Forge". Leaving the Forge returns to Home and the offer.

Claiming day 7 sends 14 rings bursting outward over 0.9 s, with a strong haptic.

---

## 10. Leaderboard, Practice, Settings, What's New

### 10.1 Leaderboard

The player's own best 10 Arcade runs, stored on the device. Lines 1215–1294.

- Columns "#", "SCORE", "DATE" ("DEC 22"), "LV". The top row is gold and heavier.
- Empty: "No scores yet.\nPlay a run to set a record."
- **Game Center Boards** opens Apple's boards. iOS-only: **Android proposal** "World Boards", opening Google Play Games.

### 10.2 Practice

Lines 2005–2050.

- "No score. Rings and gems aren’t banked, and you can always continue."
- Speed: 1, 3, 5, 10, 15, 20 (default 1).
- Switches, all off by default and remembered: Many rings, Gems often, Magnet often, Slowdown often, Burst always full, Auto Burst.
- **Start** (primary), fixed at the bottom.

### 10.3 Settings

Lines 1296–1500; storage in `Game/AppSettings.swift`. A scrolling page of cards. Changes apply at once; rows that appear or disappear slide over 0.22 s.

| Card | Row | Control | Default | Shown when |
|---|---|---|---|---|
| Sound | Music | Switch | **On** | always |
| | Background music | 0–100% | 50% | Music on |
| | Pickup music | 0–100%; plays a sample on release | 25% | Music on |
| | Voice chat | 0–200% | 100% | always |
| | Haptics | Switch | On | always |
| Controls | Controls | "Two thumbs" / "One thumb" | Two thumbs | always |
| | Slide area | "Whole screen" / "Thumb strip" | Thumb strip | One thumb |
| | Preview | Animation | | always |
| | Buttons on the right | Switch | On | One thumb with Thumb strip |
| Player | §12.1 | | | always |
| Game Center | §10.5 | | | always |
| About | Version | "{version}" | | always |
| | Check for Update | see below | | always |
| | What's New | Opens the panel | | This version has notes |
| | Send Feedback | `https://mujassir.com/staylow/support/` | | always |
| | Privacy Policy | `https://mujassir.com/staylow/privacy/` | | always |
| | Terms of Use | `https://mujassir.com/staylow/terms/` | | always |

- The Music switch covers the pickup sound too: its volume row is hidden with it.
- **Check for Update** becomes "Checking…", then "You're up to date", "Update to {version}", or "Couldn't check. Try again" with "Open App Store". iOS uses Apple's lookup service. **Android proposal:** Play In-App Updates, and "Open Play Store".
- iOS also syncs settings through iCloud; the newest change wins.
- There is **no appearance setting**, no language setting and no reset.

### 10.4 Controls preview

`UI/ControlsPreview.swift`. A 360×150 picture, looping every 2.4 s, of thumbs steering a ball. Frozen when reduce motion is on.

- **Two thumbs:** the left thumb holds, then the right; the held half tints lime and the ball rolls that way.
- **One thumb:** one thumb slides side to side and the ball follows slightly behind. Shows the thumb strip and the button side as set.

Accessibility: "Hold the left or right half of the screen to roll the ball that way." / "Slide one thumb left or right and the ball follows."

### 10.5 Game Center card (iOS-only)

`UI/GameCenterCard.swift`. Status "Connected" or "Offline"; photo, name and "@{alias}" or "Signed in"; "World rank #{n}"; up to 4 achievements ("{n} of {m}"), earned first; **Open Game Center** or **Sign In**. Signed out: "Not signed in", "Sign in to Game Center in your iPhone Settings to join the world leaderboard."

There is also an app-wide alert titled "Game Center" with OK, showing "Sign in to Game Center in Settings, then try again." or "Couldn’t open Game Center right now."

**Android proposal:** the same card on Google Play Games Services v2 (sign-in, leaderboards, achievements), with new copy.

### 10.6 What's New

`UI/WhatsNewView.swift`, copy in `Game/WhatsNew.swift`.

- Panel up to 380 wide over a 55% dim that ignores taps. "What's New" 30, "Version {v}", the headline "New in Stay Low", item cards (40 lime disc with an icon, title 15, text 14), **Continue**. The list scrolls only if it doesn't fit.
- Shows the newest release at or below the app's version, once, if it is newer than the last one seen. New installs never see it. Versions compare part by part (1.10 is above 1.9).
- Current notes (1.5.3): **Friends Anywhere** "Send an invite link or enter a friend's code. No Game Center sign-in needed." · **Voice Chat** "Talk with your team in online games. Set the volume in Settings." · **Add Friends** "Find players by name or ID, or add someone you just played." · **Player Profile** "Pick a name and an avatar in Settings, and share your player ID."

**Android proposal:** ship the mechanism with an empty list. The iOS history (1.3.0–1.5.3) means nothing to a new Android player.

---

## 11. Arcade and multiplayer

### 11.1 Arcade

`UI/ArcadeView.swift`

1. Titled "Play with Friends". The endless game alone starts from Arcade on Home, not here.
2. **Play Together** card, lilac gradient (`.91,.88,.99` → `.85,.81,.97`), radius 22:
   - The player's avatar and three dashed "+" seats (56). A seat does the same as Invite. Hidden from screen readers.
   - "Play Together" 24, "Up to 4 players, nearby or online."
   - **Multiplayer** key (min height 62), then **Invite** and **Enter Code**.
3. **Friends** button, with a red count of waiting requests.
4. "Games to play together": Survive "Last one standing wins." · Sprint "Best score, or first to the target." · Tag Team "Rescue your partner with rings."

### 11.2 Game modes

(`Multiplayer/MatchRules.swift`)

| Section | Button | Full title | Summary |
|---|---|---|---|
| Survive | Classic (default) | Survive · Classic | Last one standing wins. |
| | Sudden Death | Survive · Sudden Death | Last one standing. The bars speed up every 10 seconds. |
| | Low Ground | Survive · Low Ground | Last one standing. 3 seconds in the top third and you're out. |
| Sprint | 60 sec | Sprint · 60 sec | Best score in 60 seconds. |
| | 120 sec | Sprint · 120 sec | Best score in 120 seconds. |
| | 100 Rings | Sprint · 100 Rings | First to collect 100 rings wins. |
| | 100 Bars | Sprint · 100 Bars | First to clear 100 bars wins. |
| | 10K Score | Sprint · 10K Score | First to 10,000 points wins. |
| Team | 2 Players | Tag Team · 2 Players | You and a partner on one team. When one of you is down, the other rescues you by collecting rings. Last as long as you can together. |
| | 2 v 2 | Tag Team 2v2 | Two teams of two. When you're down, your partner rescues you by collecting rings. The team that lasts longer wins. |

2 to 4 players. Tag Team needs exactly 2 or 4.

### 11.3 Multiplayer page

`UI/NearbyView.swift`. One page whose title and content follow the match phase. The keyboard covers the bottom instead of pushing the page up.

| Phase | Title | Bottom button |
|---|---|---|
| Looking | Multiplayer | none (**Exit** during a match) |
| Joining | Joining | none |
| Captain's team | Battle Game | **Start Game**, enabled when everyone is ready |
| Member's team | {captain}'s Team | **Ready** ⇄ **Ready ✓** |
| Team page during a match | Battle Game / {captain}'s Team | **Start Game** / **Ready** |
| Choosing a game | Pick a Game | none |

Under the title: the Wi‑Fi or hotspot name, when known. In a team, Back is labelled "Leave team".

### 11.4 Looking for players

Top to bottom, only what applies:

1. **Invite link card:** "{name} invited you to race" or "You're invited to race", "Game {ABC-123} · over the internet", **Join**, "Not now".
2. **Problem card** (flame outline):

| Problem | Text |
|---|---|
| Permission off | Multiplayer needs Local Network. Turn it on in Settings → Stay Low → Local Network, then try again. **Open Settings**, **Try Again** |
| Different versions | The phones have different versions of Stay Low. Update them all, then try again. |
| Connection lost | The connection was lost. Make sure the phones are near each other and try again. |
| Captain left | The host left the game. |
| Refused | That phone has a different version of Stay Low. / That game has already started. / That game is full. |
| Code problems | No game with code {code} is waiting. Check the code, and that your friend still has their game open. / Game {code} is full. / Couldn't join game {code}. / That code is in use by another game. Share a new invite link. |
| Own link while busy | You're in another game. Leave it, then open your invite link again. |
| Not allowed online | You need a player profile to play online. Make one in Settings. / You can't play online: this player is suspended for breaking the rules. Contact support if you think that's a mistake. |
| Couldn't start | Couldn't start Multiplayer. / Couldn't look for nearby players. |

3. **Your match** card, when one is still running: "Your match · {mode}", each player with Playing / Out / Left and score, then **Watch** or **See Results**.
4. **Your name** field.
5. **Friends** button (not during a match).
6. **Players nearby** with a spinner. Empty: "Looking for players…" or "Not looking right now." Each row has a name and one of:
   - a **+** button (40), "Add {name}"; after asking: "Asked…", then "Said no" or "No answer" with + again
   - "Captain · {mode}" and **Join**
   - "Playing" and **Watch**
   - a status: Looking, Home, Starting a game, "Captain · {n}/4", Joined, "In {name}'s game", "In a game", Playing
7. A hint: "Tap + to add a player. The first to add someone is the captain and picks the game." or, with nobody there, "Other phones show up here when Stay Low is open. Works on the same Wi‑Fi, on one phone's Personal Hotspot, or near each other with no network." During a match, a captain may see "You're the captain: you can add players again once the others finish."
8. **Friends anywhere:** "Play over the internet. Share a link on WhatsApp or Messages, or enter a friend's code."
   - Once hosting: "Your code" and "ABC-123" (20, selectable), with a spinner until it is ready.
   - **Share Invite Link**, then **Share Again**. Opens the system share sheet with: "Race me in Stay Low! Tap to join my game: {link}", a blank line, "Or open Multiplayer, tap Enter Code and type {ABC-123}".
   - **Enter Code** (not while hosting). Dialog "Join with Code": "Enter the code your friend shared, like UYU-234." / Code / Join / Cancel.

Joining shows a spinner with "Joining {name}'s game…", or "Joining game ABC-123…".

**Profile first:** Share, Enter Code and Join by link need a player profile. Without one, the Make a Profile sheet (§12.2) opens, then the action continues.

### 11.5 Team page

1. **Members card** (lime outline), "{mode} · {n}/4" (no count for 2-player Tag Team). Each row: avatar 38 and the name plus "(you)", a voice button (§11.10), "Ready" / "Joined" (plus " · Team 1" or " · Team 2" in 2 v 2), and for the captain ✕ to take the player off. Tapping someone else's name opens Add Friend (or where the request stands), and online also Report and Block.
2. A hint. Captain:
   - "Add players below with +. Up to 4."
   - "{mode} needs {n} players ({have}/{n})."
   - "Waiting for {names} to tap Ready."
   - "Everyone's ready." In 2 v 2: "Everyone's ready. Teams: 1st and 3rd against 2nd and 4th."

   Member: "Tap Ready when you are. {captain} starts the game." or "Waiting for {captain} to start. Tap again if you're not ready."
3. **Game card:** "Game", title, summary, and "Tap to change the game." (captain; opens Pick a Game) or "{captain} picks the game."
4. "Reconnecting…" when needed.
5. **Add players**, while there is room. Empty: "No one else nearby right now." Members can add too; the captain's phone sends the request.
6. The **Friends anywhere** card, for the captain, unless someone joined from nearby.

**Pick a Game:** three cards (Survive, Sprint, Team) with chips, two or three per row. The active section is outlined and shows its summary. Picking one returns to the team.

### 11.6 Nearby invite banner

(`InviteBanner`, `UI/MatchViews.swift`) Slides down over any menu page (spring .35/.85): "{captain} asks you to join", "{mode} · {summary}", **Cancel** and **Join**. Never over the tutorial or a run.

### 11.7 Match HUD

- **Players**, 58 from the top, on `key` at 50% (the text is solid): up to two lines on each side, each with the ball, name and the one number the game is about. You are first on the left. Two players: one each side. Three: two left, one right. 2 v 2: your team left, the other right. 50% when out, down or gone.

| Mode | The number |
|---|---|
| Survive, Tag Team | The time so far; then how long they lasted. Once you are out: "Still in" |
| 100 Rings, 100 Bars | "{n}/100" |
| Timed Sprint, 10K Score | Points |
| Down, or left | "Down", "Left" |

- **In the middle:** a timed Sprint's time left (flame under 10 s), or "×1.2" while both partners are in. Below: "Reconnecting…".
- **Balls button**, top left after the microphone: shows or hides the other players' balls on this phone. Two balls; the back one is a dashed ring when they are hidden. The choice is kept. While watching, the balls always show.
- **Attack warning** (flame capsule, 1.5 s before it hits): "Speed spike incoming!", "Cold bars incoming!", "Saw creep incoming!". Springs in (.3/.7).
- **Low Ground warning:** "Get low! 2.9", counting down from 3.0.
- **Rescue heart** (Tag Team), 112 from the top on the right: a heart filling from the bottom, and "{got}/{need}". Accessibility: "You're down, {name} is collecting rings. …" or "Rescue {name}, pick up rings. …"
- Map level HUD, Auto Burst badge and Pause never show in matches.

### 11.8 After going out

(`MatchPanel`) Appears 700 ms after dying. In Tag Team, no panel shows while a rescue is possible.

**Waiting:** "You're Out", "Time's Up", "Finished!", "Last One Standing!" or "Race Over". Then "{name} is still playing.", "{n} players are still playing." or "Finishing…"; a table of everyone with Out, Playing, Left or Reconnecting…, and the number the game is about ("–" for a time still running); a spinner; **Watch** (primary), **Lobby**, **Exit**.

**Watching:** the panel is replaced by a bar at the bottom: "Watching {name}", "Watching · {n} still in" or "Finishing…", with **Options** to bring the panel back.

**Results:**

- A big gold, silver or bronze trophy with your place on it.
- Headline 34: "You Win!" (lime), "Draw", "2nd Place" or "3rd Place"; "You Lose" only in last place. 2 v 2: "Your Team Wins!", "Your Team Lost". 2-player Tag Team: "Game Over".
- The mode's name, then **why it ended this way** (`MatchVerdict`, the same words on both platforms): a title and a sentence. "Last One Standing", "First to 100 Rings", "Best Score", "Most Rings", "Decided by Score", "Lasted Longer", "{name} Left", "Nobody Scored", "Too Close to Call". When the last one in wins a Sprint: "Everyone else was out, so {name} wins. The rings didn’t decide it."
- A ranked table with a numbered trophy for the top three, place, name, "Still in", "Out", "Out early" or "Left" ("Team 1" in 2 v 2), and **one number only**: Time in Survive and Tag Team, Rings or Bars in those races, Score in the others.
- Teams: "Your team made {k} rescues."
- Gems won: "+{n} gems for the win, rescues, and a team score of {n}" (only the parts that apply), or "Clear 15 bars to earn gems for a win."
- Rematch note: "{names} want a rematch!", "{names} left.", "{name} left the match.", "Everyone else left." or "The host left the match."
- **Rematch** (then "Waiting…"), **Lobby**, **Exit**.
- After a win only, **Share Win**, a small link: "I won a {mode} match in Stay Low! Play me: https://staylow.io", or "My team won…". Its picture has I Won! or We Won!, the gold cup, the mode and "Play me!" in place of the score. Never another player's name.

**Winner:** first a trophy, "You Win!" 52 and the reason, with confetti for 2.4 s, then the results.

**Cancelled:** "Match Ended", "The host left, so this match doesn't count.", Lobby and Exit.

### 11.9 Lobby during or after a match

The team page again, over the match. Rows show "Playing" with **Watch**, or Ready / Not ready / Left. No Add players.

- Hints: "{names} still playing. Start the next game once they're out and Ready." (captain); "{names} still playing. Tap Ready for the next game."; "No one left to play. Go back to add players."; "{captain} left the team."; "Waiting for {names} to tap Ready."; "Everyone's ready."; "Waiting for {captain} to start."
- Game card note while playing, for the captain: "You can change the game once the match is over."

### 11.10 Voice chat

(`UI/VoiceViews.swift`) Online games only. On by default when a team forms.

- **In play:** a mic key where Pause would be. 50% while connecting. Muted: crossed-out mic in grey. "Mute" / "Unmute".
- **Team rows:** your row has a mic (mutes you); others have a speaker (silences them on your phone only): "Stop hearing this player" / "Hear this player".
- Microphone refused: the mic is crossed out, and in play disabled, "Microphone not allowed". In the team it can be tapped, "Turn on microphone": Android asks if it hasn't yet, else "Microphone is off" with **Open Settings**. Once allowed, voice connects again with it. The player can still listen.
- After a problem the game connects again by itself, with the mic at 50% meanwhile. No screen says so; after eight failed tries, or when the server has no voice, the mic disappears.

iOS permission text: "Voice chat in online games: your team hears you only while you have voice chat on." Android's `RECORD_AUDIO` dialog has no custom text. **Android proposal:** show that sentence first, when the player joins their first online team.

---

## 12. Player profile and Friends

### 12.1 Player card (Settings)

`UI/FriendsView.swift` 5–100

**No profile:** "Make a profile to have a player ID, add friends and play online." (or "You deleted your profile. Make a new one to have a player ID and friends."), and **Make a Profile**.

**With one:**

- Avatar 50, name, "7KQ4-M2XP" (selectable, read letter by letter), and a pencil key that opens Edit Player.
- If the name was refused: "That name isn't allowed, so other players see “{name}”. Tap the pencil to pick another."
- **Friends**, with a red count, and **Share ID** side by side: "Add me on Stay Low! My player ID is {id}. In the game, open Arcade, tap … and Find Players."
- **Edit Player:** name, avatar and **Find me by name**, all kept only on Save. Below them "Delete Profile" → "Delete your profile?" / "This removes your player ID and all your friends for good. Your scores, levels and gems stay on this phone." / Delete / Cancel.
- Errors: the message and "Try again".

### 12.2 Make a Profile (sheet)

`UI/PlayerSafetyViews.swift` 80–200

1. "Make a Profile". "Online games and friends need a player profile. No email or password."
2. Name (up to 24 characters), filled in with the current name.
3. **Find me by name**, on by default. The last row of the name card, under a line.
4. Facts: "Players in your online games see your name, avatar and player ID." / "Our server keeps your profile, friends, blocks and who you played with in the last 30 days." / "Voice chat is live and never recorded." / "Delete your profile any time in Settings."
5. "By making a profile you agree to the Terms of Use: no offensive names, abuse or cheating. See also the Privacy Policy." (both linked)
6. **Not Now** and **Make It** ("Saving…"). Errors in red above, such as "That name isn't allowed. Pick another."

Can't be dismissed while saving.

### 12.3 Edit Player (sheet)

`UI/PlayerCardViews.swift`. Avatar 88; Name with "Other players see this name." and, under a line, **Find me by name**; a pencil on the picture opens Choose Avatar (below); **Cancel** and **Save** ("Saving…"). Tapping the chosen avatar again clears it, leaving the name's first letter.

**Choose Avatar** (`AvatarPage` in `ui/Profiles.kt`), top to bottom:

1. The avatar, 88. With an own photo, "You see" (the photo) and "Others see" (the avatar) side by side.
2. **Your photo:** "Use my Google photo", "Upload a photo" (Android's photo picker, no permission) and, with one set, "Remove photo". Under them "Only you see it, on this phone." Kept at once, without Save.
3. **Avatar other players see:** three groups, **3D** (30), **2D** (32) and **Objects** (16), 4 per row.
4. **Done**.

The photo (`OwnPhoto.kt`) is a 512 × 512 JPEG among that player's own files. It never goes to the relay or to other players, no backup includes it, and it goes with the profile. Signing in with Google brings that account's photo only when there is none.

3D and 2D are square pictures cut to a circle, in `drawable-nodpi`, copied from the iPhone's `Avatars` in `Assets.xcassets`. `Avatar` in `Players.kt` lists their IDs and names. Warrior girl and Demon boss are out of the picker, but still drawn for players who have them. Objects:

| Avatar | Colour | Avatar | Colour |
|---|---|---|---|
| cat | .93,.45,.13 | bear | .68,.42,.10 |
| dog | .55,.36,.20 | paw | .40,.33,.78 |
| hare | .85,.27,.55 | bolt | .80,.53,0 |
| tortoise | .16,.56,.29 | flame | .90,.30,.08 |
| bird | .10,.51,.86 | star | .55,.20,.85 |
| fish | .04,.55,.60 | crown | .72,.47,0 |
| lizard | .37,.55,.06 | moon | .20,.22,.55 |
| ladybug | .84,.16,.20 | leaf | .13,.60,.43 |

White symbol at 58% of the circle. The IDs are shared with the server, so Android must use the same ones. An unknown ID falls back to the first letter.

### 12.4 Friends

`UI/FriendsView.swift` 185–680. Four pages behind one header; pull to refresh. Pages change over 0.2 s.

| Page | Content |
|---|---|
| **Friends** | "Your friends" (pinned ones have a pin) and "Recently played" (online games; "2 hr ago"). Empty: "No friends yet. Find players by name, or swap player IDs with a friend." and **Find Players** |
| **Find Players** | Search box "Name or player ID"; searches from 2 characters, 0.4 s after typing stops. None: "No players found. Names can hide from search; a player ID always works." |
| **Requests** | "Friend requests" (**Accept**; Decline in "…") and "Waiting for an answer" (**Cancel**). Empty: "No friend requests right now." |
| **Blocked** | "Blocked players" (**Unblock**). Empty: "You haven't blocked anyone. To block a player, tap … next to their name." |

- The "…" at the top right of Friends opens: Find Players, Friend Requests ({n}), Blocked Players. It has a red count.
- **Rows:** avatar 36, name (or nickname), then real name or time · ID. Buttons by relation: **Add**, **Accept**, "Asked", "Friends".
- **Friend menu:** Pin to Top / Unpin, Nickname, Remove Friend, Report, Block. Other people: Report, Block.
- **Nickname:** "Only you see it. Leave it empty to show {name}." Save / Cancel.
- **Remove friend?** "You and {name} won't be friends any more." Remove / Cancel.
- No profile: "Make a player profile to add friends and play online." and **Make a Profile**.

Section colours: friends lime, recent gold, requests flame, waiting `softText`, blocked red, search sky. Cards have a 55% outline and a 6% tint.

### 12.5 Report and Block

`UI/PlayerSafetyViews.swift`

- **Report player:** "What's wrong with {name}? They won't know you reported them." Offensive name / Abusive voice chat / Cheating / Something else / Cancel.
- **Report sent:** "Thanks, we'll look into it. You can also block {name}." Block Too / Done.
- **Block player?** "You and {name} won't be able to join each other's online games, find each other or be friends." Block / Cancel. In a team it adds "They'll be taken off your team." (captain) or "You'll leave this team." (member).
- **That didn't work:** the error, or "Try again in a moment." OK.

Material dialogs hold at most three buttons comfortably. **Android proposal:** show the report reasons as a list or a bottom sheet.

**Implementation warning.** iOS had a bug where an open "…" menu was rebuilt by every score update and lost taps. In Compose, keep menu state out of anything that changes per frame, and give rows stable keys.

---

## 13. Tablets, accessibility, reduce motion, haptics

### 13.1 Tablets

(`Game/GameLayout.swift`) Phones use 1 for every scale. iPads draw the phone layout larger:

| Scale | Formula | Applies to |
|---|---|---|
| HUD | max(1, min(width / 390, height / 500)) | In-run HUD, buttons, thumb strip |
| Menu | max(1, min(width / 640, height / 860)) | Menu pages and panels |
| World | max(1, (height − strip) / 700) | Ball, bars, saw |

- The thumb strip is 56 instead of 112 before scaling.
- Home fills the screen, with its keys in the middle 560 × menu scale. Panels stay 420 × menu scale wide. Other pages use the full width.

**Android proposal:** apply these when the smallest width is 600dp or more, by overriding `LocalDensity` for each layer. That scales touch areas and text together, unlike `graphicsLayer`. Recalculate when the window changes (split screen, foldables), but never in the middle of a run: the course is laid out for the starting size.

### 13.2 Accessibility

- Labels are given with each element above. Decorative art, scenery and confetti are hidden from screen readers.
- Titles are headings. Selected chips, tabs and looks are marked selected. Stat tiles and rows are read as one item.
- Demo captions are announced as they change: use a polite live region.
- The game itself can't be played with a screen reader on iOS, and nothing announces score or danger.
- **Gaps to fix on Android (proposal):** level nodes don't say which zone they belong to; volume sliders and toggle rows need `Role.Switch` semantics on the whole row; 11–12sp notes are hard to read.

### 13.3 Reduce motion

On Android, read `Settings.Global.ANIMATOR_DURATION_SCALE == 0` (or the "Remove animations" setting).

| Normal | Reduced |
|---|---|
| Game Over sequence, pop-ins | One 0.25 s fade |
| Confetti on a new best and "You Win!" | None |
| Level stars, map pass animation | End state at once |
| Forge animation | Straight to the total |
| Flying rewards | Number changes |
| Burst pulse and halo, New Best throb, node pulse, marker bounce, trophy glow | Still |
| Tutorial art, controls preview, demo ring and hand | Still |
| Burst effect | Flash and text only |

Demo scenes still move with reduce motion on. The iOS code doesn't check it for day 7's ring burst or the countdown pop. **Android proposal:** cover those too.

### 13.4 Haptics used by the UI

(`Game/Haptics.swift`) All off when the Haptics setting is off.

| Name | iOS | When | Android proposal |
|---|---|---|---|
| ui | Light, 45% | Every button | `HapticFeedbackConstants.CONTEXT_CLICK` |
| ring | Light, 55% | Ring, star landing | `PRIMITIVE_TICK` 0.5 |
| land | Light, 70% | Landing, map stamp | `PRIMITIVE_TICK` 0.8 |
| leaveBar | Light, 35% | Leaving a bar | `PRIMITIVE_LOW_TICK` 0.4 |
| start | Medium, 50% | Run start, resume, claim | `PRIMITIVE_CLICK` 0.5 |
| blast | Heavy + success | Burst, purchase, mission claim | `EFFECT_HEAVY_CLICK` |
| death | Heavy + error | Death | `EFFECT_HEAVY_CLICK`, then a double click |
| celebrate | Success, then medium 80% after 0.18 s | New best, 3 stars, zone unlocked | `EFFECT_DOUBLE_CLICK` |

Primitives need API 30 and hardware support; fall back to predefined effects.

---

## 14. iOS-only features, dead code, discrepancies

### 14.1 iOS-only: needs an Android answer

| iOS | Where | Android proposal |
|---|---|---|
| Game Center sign-in, boards, achievements | Settings, Leaderboard, launch | Play Games Services v2 |
| App Store update check | Settings | Play In-App Updates |
| App Store rating prompt | Home | Play In-App Review |
| Local Network permission and its copy | Multiplayer | Nearby devices or Wi‑Fi permissions, depending on the transport; rewrite the text |
| Location permission, to read the Wi‑Fi name | Multiplayer | Drop the network name; it isn't worth a location prompt |
| "Personal Hotspot", "iPhone Settings", "Messages" | Copy | Reword |
| iCloud sync of settings, progress, What's New | Everywhere | Not a UI matter, but no iOS screen mentions it |
| SF Symbols, San Francisco | Everywhere | §2.2, §2.5 |

### 14.2 Dead or unreachable UI: don't port

- **Dark theme.** Complete, but the app is forced to light.
- **"New Game" setup screen** (`NearbyView.setup`, with its **Ready** button and "Ready opens your game so players nearby can join. You start it once they’re in."). Only `NearbyMatch.startGame()` leads to it, and nothing calls that. The "Starting a game" status comes from the same phase.
- **Open-game card** (`NearbyView.gameCard`, lines 467–501, with "Host", "Joined", "Full"). Never used.
- `GameSession.showControlsHint` is published by the game but no view reads it.
- `MatchMode.sprintTitle`, and an empty "Ask to Join" section.

### 14.3 Code and docs disagree

The code is what ships; follow it.

| Topic | Code | Elsewhere |
|---|---|---|
| Music on a new install | On | Older docs and a code comment say off |
| Appearance setting | None, always light | README describes one |
| Map size | 116 levels, 10 zones, 348 stars | A What's New item says "100 levels in 9 zones, then Boss Rush" (right, but counted differently); some comments say nine zones |
| Demo ball colour | Red, orange or green by height | The real ball is always orange. Use orange |
| Tutorial page 2 | Teaches Two thumbs only | One thumb is never taught, except by the "Sliding?" panel |
| Level card, ★★★ | "no resume" | Burst also rules it out in the code, though map levels have no Burst button |
| "Find me by name" | On when making a profile | The Settings switch shows On until the profile loads. Show it disabled instead |

### 14.4 Open questions

1. Keep "always light", or offer dark on Android? The palette exists, but the map, tutorial and Arcade card were never checked in it.
2. Play Games Services at launch, or later? It decides the Settings card, the Leaderboard button and the achievements row.
3. Should Android and iOS players meet in online games? The UI assumes it works (codes, links, IDs, avatars), and "different versions" copy would need care.
4. Should leaving a team by system Back ask first (§1.3)?
5. Which display typeface? It sets the look of every title and the logo.
6. Tablets: scale the phone layout up as iOS does, or design wider pages?
