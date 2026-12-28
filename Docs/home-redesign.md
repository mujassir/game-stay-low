# Stay Low: home screen redesign

Written December 27, 2026. Status: built on iPhone and Android. The first version (PR 119) had Map, Play and Arcade at the bottom and a flat title; this is the second, picked the same day. No release number yet. Tasks in issue #117.

![The picked home screen](home-redesign/home.png)

- Moving version: open [`home-redesign/prototype.html`](home-redesign/prototype.html) in a browser (it loads the Archivo font from Google Fonts).
- All the drawings, including the ones not picked: [design canvas](https://claude.ai/artifact/BJvQiab4EG3eczdkaZRPB8) (private to the owner).

## Goal

Make the home screen feel like a game. The game plays itself behind the menu, the buttons move to the edges to make room for it, and the icons and colors come from the game's own pieces.

## Picked

| | |
|---|---|
| Layout | "Multiplayer 3": three buttons down each side, the game down the center, a wide "Play with Friends", then Map, Play and Arcade |
| Background | "Sunny day" from 6 AM to 7 PM, and a starry night for the rest, by the phone's own clock |
| Title | Shiny blue STAY (title 9) over a gold LOW resting on a blue bar, with the ball for its O (changed 2026-12-28) |
| Buttons | Raised arcade keys, a color for each, with the new icons; yellow Play |

## Layout

Drawn at 390 × 844 points. On other sizes, keep the edges and the bottom row fixed and let the center grow.

| Where | What |
|---|---|
| Top left | Rings over gems |
| Top center | The player: their avatar as a ball (56 pt), on a bar with their name (28 pt) |
| Top right | Settings (46 pt key) |
| Under the player | Title, centered, at 86% |
| Left side | Missions, Inventory, Shop (56 pt keys) |
| Right side | Leaderboard, Practice, How to Play (56 pt keys) |
| Above the bottom row | Play with Friends (58 pt high, full width) |
| Bottom | Map (74 pt), Play (178 × 86 pt), Arcade (74 pt) |
| Bottom edge | Saws, half sunk in the grass |

The drawing shortens "Leaderboard" to "Ranks" and "How to Play" to "How to" so the names fit under the keys.

## The game in the background

- The ball rolls off a bar, drops to the next one and picks up rings, on its own, for as long as Home is open.
- It stays in the center lane, between the side keys. Bars fade out below the title and above Play with Friends, so nothing crosses the words or keys.
- It is only a picture: no touches, no sound, no haptics, and nothing is scored or saved.
- With Reduce Motion on, it shows one still frame.
- It stops when Home is not on screen or the app is in the background, to save battery.

## Colors

The game behind the menu is pale and has no dark outlines, so the keys stand out.

| | Day | Night |
|---|---|---|
| Sky, and its middle | `#8FE0FF`, `#D9F6FF` | `#121A52`, `#2C3F96`, with stars |
| Hills, back and front | `#7FD66B`, `#55B848` | `#235A4B`, `#173F38` |
| Bars, and their edge | `#8CC6E4`, `#74B3D6` | `#4D5FB4`, `#3C4C9C` |
| Rings, and their edge | `#FFEAA6`, `#E3C06A` | `#E9D596`, `#A88C4C` |
| Ball, and its edge | `#FFB08E`, `#E58F6B` | `#D9785A`, `#B85C42` |
| Saws, and their edge | `#8FD58A`, `#74C46D` | `#2C5F52`, `#376F60` |
| Names and best score | `#1B1440` | `#FFFFFF` |
| Ring and gem counters | white, text `#1B1440` | `#1B1440`, text white |

Play is `#FFD21F` with a `#B87700` edge, day and night. The title is one picture, made from [`home-redesign/title.html`](home-redesign/title.html), which says how.

## Icons

![The icon set](home-redesign/icons.png)

SVG files are in [`home-redesign/icons`](home-redesign/icons). Every key has a `#14102E` outline.

| Key | Icon | Fill | Edge |
|---|---|---|---|
| Play with Friends | Two players | `#FF9433` | `#A84E00` |
| Map | Folded map with a pin | `#12A8A4` | `#0B7476` |
| Arcade | Arcade machine | `#7A3CF0` | `#45199C` |
| Practice | Dumbbell | `#17A2E6` | `#0A5F8F` |
| Missions | Notepad with checkmarks | `#1466D8` | `#0A3A86` |
| Inventory | Backpack | `#7C4A25` | `#472610` |
| Shop | Shopping cart | `#E0389A` | `#8A1459` |
| Leaderboard | Trophy | `#3D4A86` | `#1F2856` |
| How to Play | Question mark | `#F2B400` | `#9C6A00` |
| Settings | Gear | `#D8323C` | `#841019` |

The picture shows the first version's icons beside the new ones.

## What the keys do and show

- **Play** starts the mode played last. Its second line says which: `Map · Level 34`, `Map · Boss 35` or `Arcade`.
- **The player's ball and name** open Edit Player, or Make a Profile when there is none (then a white ball with a +, on a yellow "Add your name" bar). The ball drops in and bounces once each time Home opens, not with Reduce Motion. The gold shield by the name is the same for everyone until there are ranks (#15).
- **Missions** badge: rewards ready to claim.
- **Inventory** flame: today's hot forge is unused.
- **Play with Friends** opens the friends and teams page (`ArcadeView`, `ArcadePage`). It says how many are in your online team, else how many friends are online, looked up on opening Home and each minute.
- **Arcade** starts the endless game for one player at once.
- VoiceOver names for every key, the title and Play.

## Decided while building

1. **Day and night** follow the clock on Home only. The rest of the app is always light.
2. **Best score:** small, under the title.
3. **"Stay down. Don't hit the top."** is gone.
4. **Short screens** draw the title smaller, down to 62%, then the player's ball, down to 36 points, before anything else moves closer.
5. **iPad and tablets:** the same layout, drawn larger like the other menus. The keys stay within the middle 560 points.
6. **Other menus** keep their icons and colors for now.
7. **Narrow phones** (under 390 points): Play gets narrower, so it keeps 12 points from Map and Arcade.

8. **The player on Home** (December 28, 2026) is "Profile 3" on the design canvas. Long names get smaller on iPhone, then end in "…".

## Where it is in the code

| | iPhone | Android |
|---|---|---|
| Sizes and places | `StayLow/Game/HomeLayout.swift` | `ui/HomeLayout.kt` |
| The self-playing game | `StayLow/Game/HomeGame.swift` | `game/HomeGame.kt` |
| Keys, title, sky and drawing | `StayLow/UI/HomeView.swift` | `ui/Home.kt`, `ui/HomeScene.kt` |
| Icons | `HomeIcons` in `Assets.xcassets` | `res/drawable/ic_home_*.xml` |
| Tests | `StayLowTests/HomeTests.swift` | `HomeTest.kt`, and Home in `InputTest.kt` |

The two layouts and games are the same, number for number: change both. In the app's copies of the icons, Map's dashed path is drawn as short lines, because Android's vector pictures have no dashes.

## Checking it

- Smallest and largest iPhone, and iPad: no key, name or score overlaps the title or Play.
- Day and night, Reduce Motion, larger text and VoiceOver.
- All three badges showing at once, and large ring and gem counts (such as 128,450).
- Opening and leaving Home many times: the background stops each time, and a run starts as fast as before.
