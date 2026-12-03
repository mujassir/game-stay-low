# Release 1.1.0 (4): locked branch

This branch, `release/1.1.0`, holds Stay Low 1.1.0 (4) as uploaded to TestFlight on December 3, 2026. It is locked: new work goes on `develop`, not here.

**When:** submit 1.1.0 for review only after Apple approves 1.0.0 (3), the version in review now. App Store Connect allows one version in review at a time.

## Rules for this branch

- No new features or ideas. They go on `develop` (for example the sound defaults in [issue #17](https://github.com/mujassir/game-stay-low/issues/17)).
- Allowed: fixes that App Review asks for, fixes for crashes found while testing build 4, and doc changes for the submission.
- If code changes, raise `CURRENT_PROJECT_VERSION` in `project.yml` (build 5, 6…), upload again, and update the build number in the docs below.
- Merge every fix made here back into `develop`.

## Where everything is

| What | File |
|---|---|
| App Review notes (paste into App Review Information → Notes) | [review-notes-1.1.0.md](review-notes-1.1.0.md) |
| Readiness report, open items and recording shot list | [review-readiness-1.1.0.md](review-readiness-1.1.0.md) |
| Description, keywords, promotional text | [metadata-1.1.0.md](metadata-1.1.0.md) |
| What's New and TestFlight What to Test | [whats-new-1.1.0.md](whats-new-1.1.0.md) |
| Music and sound credits (Content Rights) | [../music-and-sound.md](../music-and-sound.md) |
| Game Center IDs and setup | [../APP_STORE_CHECKLIST.md](../APP_STORE_CHECKLIST.md) |
| Game Center achievement images | [game-center/](game-center/) |
| Screenshots (show build 3; retake for build 4) | [screenshots/](screenshots/) |

## Before submitting: still to do

From [review-readiness-1.1.0.md](review-readiness-1.1.0.md); all of these need you.

1. Decide on iPad: set the target to iPhone only, or test on iPad and supply iPad 13" screenshots. If the approved 1.0.0 supports iPad, Apple may not allow dropping it.
2. Test build 4 on a device: the saw, combos, Sweep, Magnet, music and volume sliders, dark appearance, small iPhones.
3. Confirm the Game Center leaderboard shows survival time in seconds; remove old points entries.
4. Retake the screenshots (iPhone 1206 × 2622, iPad 2064 × 2752 if iPad stays). The ones in the repo show build 3.
5. Record the screen recording from the shot list and make section 1 of the review notes match it.
6. Update the website text (list in the readiness report).
7. In App Store Connect, after 1.0.0 is approved:
   - Create version 1.1.0 and attach build 4 (check that processing finished).
   - Paste What's New, description, keywords and promotional text.
   - Replace the screenshots and the App Review recording.
   - Paste the review notes.
   - App Information → Content Rights: yes, it contains third-party content, with rights to use it (all CC0).
   - Check App Privacy (Data Not Collected), age rating 4+, price free, regions and the release option.
8. Add for Review → Submit for Review.

## After approval

- Merge `release/1.1.0` into `main` and tag it `v1.1.0`.
- Merge it into `develop` too, if it got any fixes.
