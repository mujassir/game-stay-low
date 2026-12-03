# Release 1.2.0 (1): locked branch

This branch, `release/1.2.0`, holds Stay Low 1.2.0 (1) as uploaded to TestFlight on December 4, 2026. It was cut from `develop` after [PR #25](https://github.com/mujassir/game-stay-low/pull/25). It is locked (protected on GitHub): new work goes on `develop`, not here. Release tasks: [issue #18](https://github.com/mujassir/game-stay-low/issues/18).

**When:** submit 1.2.0 for review only after Apple approves 1.1.0, which itself waits for 1.0.0. App Store Connect allows one version in review at a time.

## What's in 1.2.0

Milestone [1.2.0](https://github.com/mujassir/game-stay-low/milestone/2): #10 controls, #11 Auto Burst, #12 Shop and Inventory, #16 iCloud, #17 sound defaults, #21 looks, doublers and head start, plus the drag hint, New Best celebration, claim animation and the Game Center card in Settings.

## Rules for this branch

- No new features or ideas. They go on `develop` (1.3.0 milestone and later).
- Allowed: fixes App Review asks for, crash fixes found while testing build 1, and doc changes for the submission.
- If code changes, raise `CURRENT_PROJECT_VERSION` in `project.yml` (build 2, 3…), upload again, and update the build number in the docs below.
- Merge every fix made here back into `develop`.

## Where everything is

| What | File |
|---|---|
| App Review notes (paste into App Review Information → Notes) | [review-notes.md](review-notes.md) |
| Readiness report, open items and recording shot list | [review-readiness.md](review-readiness.md) |
| Description, keywords, promotional text | [metadata.md](metadata.md) |
| What's New and TestFlight What to Test | [whats-new.md](whats-new.md) |
| 1.1.0 versions of these | `*-1.1.0.md` in this folder |
| Music and sound credits (Content Rights) | [../music-and-sound.md](../music-and-sound.md) |
| Game Center IDs and setup | [../APP_STORE_CHECKLIST.md](../APP_STORE_CHECKLIST.md) |

## Archive and upload

```bash
xcodegen generate
xcodebuild -project StayLow.xcodeproj -scheme StayLow -configuration Release \
  -destination generic/platform=iOS -archivePath build/StayLow-1.2.0-1.xcarchive \
  archive -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/StayLow-1.2.0-1.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist -exportPath build/export-1.2.0-1 \
  -allowProvisioningUpdates
```

## Before submitting: still to do

From [review-readiness.md](review-readiness.md); all of these need you.

1. Paste the TestFlight What to Test from [whats-new.md](whats-new.md) on build 1.
2. Fix the Game Center leaderboard: create a new time leaderboard and switch the app to it (a build 2), or accept the old points on the board.
3. Test build 1 on devices (list in the readiness report).
4. Take the screenshots and the recording.
5. Update the website and the privacy page (iCloud).
6. After 1.1.0 is approved, in App Store Connect: create version 1.2.0, attach the build, paste What's New, description, keywords, promotional text and review notes, replace screenshots and recording, check App Privacy (Data Not Collected), age rating, price, regions and release option.
7. Add for Review → Submit for Review.

## After approval

- Merge `release/1.2.0` into `main` through a pull request, tag `v1.2.0` and create the GitHub release.
- Merge any fixes from here into `develop`.
- Remove the **dev complete** label and close #10, #11, #12, #16, #17 and #21.
