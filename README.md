# Stay Low

Rising bars, falling ball — hit the top and it’s game over.

Native iPhone game built with **Swift**, **SpriteKit**, **SwiftUI**, and **GameKit** (Game Center).

## Bundle

- Display name: **Stay Low**
- Bundle ID: `com.mujassir.staylow`

## Requirements

- macOS with Xcode 16+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Apple Developer team for device installs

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
  -scheme "Stay Low" \
  -destination 'id=DEVICE_UDID' \
  -allowProvisioningUpdates \
  build
```

## Controls

- **Tap** title / game over to start
- **Hold left or right half** of the screen to move
- Walk off a bar to drop onto a lower one
- Stay away from the top

## Game Center

Leaderboard / achievement IDs live in `StayLow/GameCenter/GameCenterIDs.swift`.  
Configure the same IDs in App Store Connect — see [Docs/APP_STORE_CHECKLIST.md](Docs/APP_STORE_CHECKLIST.md).
