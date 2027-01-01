# Stay Low

iPhone game (Swift, SpriteKit + SwiftUI, in `StayLow/`) and Android game (Kotlin, Compose, in `android-native/`). The two apps share rules and numbers: a change to game rules goes into both.

How to work with the user, and the lessons to remind them of, are in `~/.claude/CLAUDE.md`.

## Branches

- New work starts from `develop` and goes back to it by pull request. Release branches are frozen.
- Use a worktree of its own for each session that edits or builds. Never two sessions in one folder.

## iPhone

- Tests (simulator "iPhone 18 Pro"):
  `xcodebuild test -project StayLow.xcodeproj -scheme StayLow -destination 'platform=iOS Simulator,id=BF389614-F9AF-47B0-B984-D89A23FFFFA1' -derivedDataPath <scratch>/dd CODE_SIGNING_ALLOWED=NO`
- Build for the user's iPhone 17 Pro:
  `xcodebuild build -project StayLow.xcodeproj -scheme StayLow -configuration Debug -destination 'platform=iOS,id=00008150-00181C201A43C01C' -derivedDataPath <scratch>/dd-device -allowProvisioningUpdates`
- Install and open:
  `xcrun devicectl device install app --device 00008150-00181C201A43C01C "<scratch>/dd-device/Build/Products/Debug-iphoneos/Stay Low.app"`, then
  `xcrun devicectl device process launch --device 00008150-00181C201A43C01C com.mujassir.staylow`
- A direct install uses the staging relay. TestFlight builds use production.
- Debug launch options: `-ladderDemo fresh|striker|almostRookie|monthEnd`, `-matchDemo <1-5>`.

## Android

- Before Gradle: `export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ANDROID_HOME="$HOME/Library/Android/sdk"`
- Tests and build, from `android-native/`:
  `./gradlew :engine:test :progression:test :net:test :app:testDebugUnitTest :app:assembleDebug`
- `NearbyTest` in `net` needs the local network and fails in a sandbox.
- Every Android change updates `Docs/PlayStore/release-notes.md` in the same commit.
- Debug option: `adb shell am start -n com.mujassir.staylow/.MainActivity --es ladderDemo <name>`, or `--es lessonDemo <goal>`.

## Rules

- Tutorial, README and store text stay as they are unless asked.
- Build numbers keep increasing across all versions.
- Staging and production deploys each need the user's own yes. Commit and push only when asked.
