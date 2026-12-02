# Stay Low

Rising bars, falling ball — hit the top or the saw at the bottom and it’s game over.

Native iPhone game built with **Swift**, **SpriteKit**, **SwiftUI**, and **GameKit** (Game Center).

## Bundle

- Display name: **Stay Low**
- Bundle ID: `com.mujassir.staylow`
- Version: **1.1.0 (4)**

## Requirements

- macOS with Xcode 16+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Apple Developer team for device / TestFlight installs

## Generate & run

```bash
cd /Users/mujassir/Documents/game-dev/game-stay-low
xcodegen generate
open StayLow.xcodeproj
```

Connect an iPhone, select it as the run destination, then Run.

Or from CLI (replace UDID):

```bash
xcodegen generate
xcodebuild \
  -project StayLow.xcodeproj \
  -scheme StayLow \
  -destination 'id=DEVICE_UDID' \
  -allowProvisioningUpdates \
  build
```

## How to play

- Bars rise forever — ride them, then drop
- **Hold left or right half** of the screen to move
- Walk off a bar to fall onto a lower one
- Land = +100 (+200 in the green / lower zone)
- Collect gold rings on bars (+25 each; bars often hold several, up to 4)
- Touch every ring of a bar that has 3 or 4: Sweep, +100
- Skip combo: 200, 300, 400, then 500 for each further bar skipped in one drop, added up. Double if the drop started in the lower half. Points only bank if you land safely
- Landing after 2 or more skips shows “2x Combo”, “3x Combo”…, the number of bars skipped
- Game Over shows how far you were from your best score when it was close
- Touch the top or the saw at the bottom → game over

## Special gifts & tools

| Feature | Unlock / use | Effect |
| --- | --- | --- |
| **Burst** | Fill pip with rings (50 → 100 → 150 max) | Clears all bars when ready (blinks); the ball moves onto the next bar at the bottom. Cleared bars don’t count toward levels |
| **Magnet** | Every 2nd level-up (3, 5, 7…); random after Level 5 | 10s — pulls in the rings of every bar on screen above the ball, at pickup and as you drop (no points or Sweep for these). The ball turns red and blue, with a border in the zone color |
| **Slowdown** | After Level 10 | 10s — game rise speed drops by 5 levels |
| **2×** | Bottom-left control | Double rise speed + double points in the lower 75%. Single tap = manual; double-tap / long-press = auto re-arm |
| **Resume** | Game Over | First **5** resumes ever: **250** rings. Next **2**: **5** gems each. After that: **10** gems. The 250-ring and 10-gem prices double with each resume in the same run |
| **Welcome Back** | Once per day | 7-day streak: **250, 250, 250, 300, 300, 350, 250 + 1,000** rings, then repeats. One missed day forgiven per cycle |

## Missions

Main menu → **Missions**: Daily, Weekly (from Monday) and Overall, with progress and a Claim button each.
A red count on the menu shows how many are ready. Unclaimed Daily and Weekly rewards expire when the period ends.
Overall is split into **Levels**, **Time**, **Rounds**, and **Collect**.

Full goals, targets, and rewards: [Docs/missions.md](Docs/missions.md)  
Code: `StayLow/Game/Challenges.swift`

## Music and sound

Off by default (Settings → Music). Tracks, speeds, timing, volumes and sources: [Docs/music-and-sound.md](Docs/music-and-sound.md)

## Forge

Main menu → **Forge** burns **1,000 rings** into gems: **10** for the first forge each day, **5** after (×1, ×5 or Max). One way only.

## Rings & leaderboard

- Main menu shows **Ring Bank** and **Gem Bank** at the top
- **Gem Bank** and run rings show top-left during play
- Purple **gems** appear on bars at random (about 1 in 20, one on screen at a time) and bank as soon as they are collected
- Lifetime **Ring Bank** (first 5 resumes, Forge) and **Gem Bank** (later resumes) show on Game Over
- Local leaderboard + Game Center survival time (seconds) / achievements

## Appearance

Settings → Appearance: **System**, **Light**, or **Dark**

## Game Center

Open it from Settings → **Game Center** (or Leaderboard → Game Center Boards).

Leaderboard / achievement IDs live in `StayLow/GameCenter/GameCenterIDs.swift`.  
Configure the same IDs in App Store Connect — see [Docs/APP_STORE_CHECKLIST.md](Docs/APP_STORE_CHECKLIST.md).

## TestFlight

Archive + upload (App Store Connect / TestFlight):

```bash
xcodegen generate
xcodebuild -scheme StayLow -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/StayLow.xcarchive \
  archive -allowProvisioningUpdates

xcodebuild -exportArchive \
  -archivePath build/StayLow.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export \
  -allowProvisioningUpdates
```

See [Docs/APP_STORE_CHECKLIST.md](Docs/APP_STORE_CHECKLIST.md) for signing and App Store Connect steps.
