# Menus in the Home look

Built 2026-12-27 for iPhone and Android, after the new Home ([home-redesign.md](home-redesign.md)).
Redrawn 2026-12-28 closer to the level map: white rims instead of dark outlines, soft shadows, a little shine.

## What changed

| Screen | Look |
|---|---|
| Missions | Notepad with checkboxes and crossed-out lines (version A). Tabs: Daily, Weekly, Global |
| Shop | Market stall with shelves (version A). An item opens its prices in a bottom sheet |
| Forge | Brick oven. −, + and Max pick how many times to forge |
| Daily gift | Full page with a road, a stop for each day |
| Leaderboard | Podium for the best three |
| Practice, Inventory, Settings, How to Play, What's New | White-rimmed cards, rounded keys, shiny titles |
| Play with Friends, Nearby, Friends, profile sheets | Orange title and team card |
| Pause, Game Over, results | Same cards and keys, always by day |

## What stays as it was

- The level map, with its Level card, champion popup and Out of hearts sheet.
- The run screen: score, buttons, controls and the 3-2-1 countdown.

## Rules

- **Day and night** follow Theme in Settings, on Home too: System (the phone's own Light or Dark, the default), Light or Dark. Panels over a run and the controls picture in Settings are always by day.
- **Colors** come from a palette: `MenuDay` and `MenuNight` for menus, and the old one for the run and the map. A screen takes its palette from its surroundings, so shared parts fit both looks.
- **Icons** are drawn once in `menu-redesign/icons.py`, which writes the files of both apps. Change them only there.

## Where it is

| | iPhone | Android |
|---|---|---|
| Boxes, titles, switches | `StayLow/UI/MenuLook.swift` | `ui/MenuLook.kt` |
| Palettes | `StayLow/UI/GameStyle.swift` | `ui/Theme.kt` |
| Pictures of every screen | Simulator | `ScreenshotTest.kt` (`*Shots`) |
