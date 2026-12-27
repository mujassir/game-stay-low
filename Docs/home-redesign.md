# Stay Low: home screen redesign

Written December 27, 2026 from the code of 1.5.4 (34) on `develop`. Status: built on iPhone and Android. The iPhone version still has to be built in Xcode and checked on a device. No release number yet. Tasks in issue #117.

![The picked home screen](home-redesign/home.png)

- Moving version: open [`home-redesign/prototype.html`](home-redesign/prototype.html) in a browser (it loads the Archivo font from Google Fonts).
- All the drawings, including the ones not picked: [design canvas](https://claude.ai/artifact/BJvQiab4EG3eczdkaZRPB8) (private to the owner).

## Goal

Make the home screen feel like a game. The game plays itself behind the menu, the buttons move to the edges to make room for it, and the icons and colors come from the game's own pieces.

## Picked

| | |
|---|---|
| Layout | "A in Candy sky": three buttons down each side, the game down the center, Map, Play and Arcade at the bottom |
| Background | "Sunny day": blue sky, clouds, green hills |
| Title | "LOW 2 · Color bands": navy STAY, LOW in green, yellow and orange-red bands |
| Buttons | Raised arcade keys, a color for each, with the new icons; yellow Play |

## Layout

Drawn at 390 × 844 points. On other sizes, keep the edges and the bottom row fixed and let the center grow.

| Where | What |
|---|---|
| Top left | Rings and gems |
| Top right | Settings (46 pt key) |
| Under the top row | Title, centered |
| Left side | Missions, Inventory, Shop (56 pt keys) |
| Right side | Leaderboard, Practice, How to Play (56 pt keys) |
| Bottom | Map (74 pt), Play (178 × 86 pt), Arcade (74 pt) |
| Bottom edge | Saw strip |

The drawing shortens "Leaderboard" to "Ranks" and "How to Play" to "How to" so the names fit under the keys.

## The game in the background

- The ball rolls off a bar, drops to the next one and picks up rings, on its own, for as long as Home is open.
- It stays in the center lane, between the side keys. Bars fade out below the title and above Play, so nothing crosses the words or keys.
- It is only a picture: no touches, no sound, no haptics, and nothing is scored or saved.
- With Reduce Motion on, it shows one still frame.
- It stops when Home is not on screen or the app is in the background, to save battery.

## Colors

| | Fill | Edge |
|---|---|---|
| Sky | `#8FE0FF`, `#D9F6FF` in the middle | |
| Hills | `#7FD66B` back, `#55B848` front | |
| Clouds | `#FFFFFF` | |
| STAY | `#1B1440` | `#FFFFFF` |
| LOW, top to bottom | `#7BE01E` to 38%, `#FFD21F` to 60%, `#FF5A36` | `#14102E` outline and drop |
| Play | `#FFD21F`, text `#1B1440` | `#B87700` |
| Bars | `#1B1440` | `#5FB4DC` |
| Ball | `#FF5A1F` | `#14102E` |

## Icons

![The icon set](home-redesign/icons.png)

SVG files are in [`home-redesign/icons`](home-redesign/icons). Every key has a `#14102E` outline.

| Key | Icon | Fill | Edge |
|---|---|---|---|
| Map | Bars to climb down, with a flag | `#2FB84F` | `#176B2B` |
| Arcade | Joystick | `#7A3CF0` | `#45199C` |
| Practice | Bouncing ball | `#17A2E6` | `#0A5F8F` |
| Missions | Gold ring with a check | `#1466D8` | `#0A3A86` |
| Inventory | Loot chest | `#7C4A25` | `#472610` |
| Shop | Gem stall | `#E0389A` | `#8A1459` |
| Leaderboard | Podium of bars, ball on top | `#3D4A86` | `#1F2856` |
| How to Play | Ball with a question mark | `#F2B400` | `#9C6A00` |
| Settings | Saw blade | `#D8323C` | `#841019` |

## Must keep from today's Home

The drawing leaves these out or shows only part of them:

- **Play** starts the mode played last. Its second line says which: `Map · Level 34`, `Map · Boss 35` or `Arcade`.
- **Missions** badge: rewards ready to claim.
- **Inventory** flame: today's hot forge is unused.
- **Arcade** badge: players in your online team.
- VoiceOver names for every key, the title and Play.

## Decided while building

1. **Dark mode** (iPhone; Android is always light): a deep blue sky with stars over dark hills, in the same layout.
2. **Best score:** small, under the title.
3. **"Stay down. Don't hit the top."** is gone.
4. **Small sizes:** the title keeps its three bands. It is never drawn below 80% of its size on Home.
5. **iPad and tablets:** the same layout, drawn larger like the other menus. The keys stay within the middle 560 points.
6. **Other menus** keep their icons and colors for now.
7. **Narrow phones** (under 390 points): Play gets narrower, so it keeps 12 points from Map and Arcade.

## Where it is in the code

| | iPhone | Android |
|---|---|---|
| Sizes and places | `StayLow/Game/HomeLayout.swift` | `ui/HomeLayout.kt` |
| The self-playing game | `StayLow/Game/HomeGame.swift` | `game/HomeGame.kt` |
| Keys, title, sky and drawing | `StayLow/UI/HomeView.swift` | `ui/Home.kt`, `ui/HomeScene.kt` |
| Icons | `HomeIcons` in `Assets.xcassets` | `res/drawable/ic_home_*.xml` |
| Tests | `StayLowTests/HomeTests.swift` | `HomeTest.kt`, and Home in `InputTest.kt` |

The two layouts and games are the same, number for number: change both. In the app's copies of the icons, Practice's dashed path is drawn as short lines, because Android's vector pictures have no dashes.

## Checking it

- Smallest and largest iPhone, and iPad: no key, name or score overlaps the title or Play.
- Light and dark mode, Reduce Motion, larger text and VoiceOver.
- All three badges showing at once, and large ring and gem counts (such as 128,450).
- Opening and leaving Home many times: the background stops each time, and a run starts as fast as before.
