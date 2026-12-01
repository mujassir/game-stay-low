# Stay Low

Rising bars, falling ball — hit the top and it’s game over.

Native iPhone game built with **Swift**, **SpriteKit**, **SwiftUI**, and **GameKit** (Game Center).

## Bundle

- Display name: **Stay Low**
- Bundle ID: `com.mujassir.staylow`
- Version: **1.0.0 (1)**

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
- Skip combo: 2×→6× max; points only bank if you land safely
- Hit the top → game over

## Special gifts & tools

| Feature | Unlock / use | Effect |
| --- | --- | --- |
| **Burst** | Fill pip with rings (50 → 100 → 150 max) | Clears all bars when ready (blinks); catch on a bottom line |
| **Magnet** | After Level 5 | 10s — skipped bars auto-collect their rings |
| **Slowdown** | After Level 10 | 10s — game rise speed drops by 5 levels |
| **2×** | Bottom-left control | Double rise speed + double points in the lower 75%. Single tap = manual; double-tap / long-press = auto re-arm |
| **Resume** | Game Over | Continue for **250** rings from Ring Bank |
| **Welcome Back** | Once per day | Claim **250** free rings |

## Rings & leaderboard

- Run rings show top-left during play
- Lifetime **Ring Bank** funds Resume and shows on Game Over
- Local leaderboard + Game Center survival score / achievements

## Appearance

Settings → Appearance: **System**, **Light**, or **Dark**

## Game Center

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
