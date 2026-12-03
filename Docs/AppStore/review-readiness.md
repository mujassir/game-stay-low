# App Review readiness: Stay Low 1.2.0 (1)

Written December 4, 2026 for build 1, uploaded to TestFlight the same day. Checked against the App Review Guidelines and the code on `release/1.2.0`. App Store Connect and the website were not checked. The 1.1.0 (4) report is in [review-readiness-1.1.0.md](review-readiness-1.1.0.md).

**Verdict: not ready to submit yet.** 1.1.0 must be approved first (one version in review at a time). The code side is clean; still needed are the leaderboard fix, screenshots, a recording, website text and device testing.

## Checklist

| Area | Guideline | Status |
|---|---|---|
| Network and third-party code | 5.1.1 | OK. Apple Game Center and iCloud key-value storage only. No SDKs. |
| iCloud | 5.1.1, 5.1.2 | OK. Key-value storage in the player's own iCloud; the developer can't read it. Entitlement `com.apple.developer.ubiquity-kvstore-identifier` is in the archive. Explained in section 4 of the review notes. |
| App Privacy label | 5.1.1 | Should stay **Data Not Collected**: data in the player's own iCloud is not collected by the developer. Confirm in App Store Connect. |
| Permissions | 5.1.1 | OK. None requested, none declared. |
| Privacy manifest | 5.1.1, ITMS-91053 | OK. No tracking, UserDefaults CA92.1. iCloud key-value storage needs no reason code. |
| Purchases, virtual currency | 3.1.1 | OK. No In-App Purchase. The Shop spends gems, which are only earned in play. Fixed prices, no random items, confirm step on every purchase. Time-limited items say so before buying. |
| Accounts, user content | 5.1.1(v), 1.2 | Not applicable. |
| Export compliance | — | OK. `ITSAppUsesNonExemptEncryption = NO`. |
| Placeholder content | 2.1, 2.3 | OK. None found. |
| How to Play | 2.3.1 | **Open.** Page 2 explains Two thumbs only. One thumb is shown in Settings with an animation. Add One thumb to How to Play if you want (tutorial text needs your sign-off). |
| Game Center leaderboard | 2.1 | **To do (you).** `staylow_survival_seconds` still holds points sent by 1.0.0, so times look wrong (for example 1329:35). Settings hides the best time. Fix: a new leaderboard (for example `staylow_best_time`, Elapsed time) and point the app at it. |
| Game Center achievements | 2.1 | Settings shows achievement badges; check the three achievements are live with images. |
| Build | — | **Uploaded.** 1.2.0 (1). Check that processing finished. |
| iPad | 2.1, 2.3.3 | Same decision as 1.1.0: iPhone only, or test on iPad and supply iPad screenshots. |
| iPhone screenshots | 2.3.3 | **To do.** 1206 × 2622, including the Shop, Inventory and the Controls choice. |
| Screen recording | 2.1 | **To do (you).** Shot list below. |
| Review notes | 2.1 | **Written** in [review-notes.md](review-notes.md), 3,309 characters. |
| Description, keywords | 2.3.1, 2.3.7 | **Updated** in [metadata.md](metadata.md). |
| What's New | 2.3.12 | **Written** in [whats-new.md](whats-new.md). |
| Content Rights | 5.2 | Same as 1.1.0: third-party CC0 music and sounds. |
| Age rating, price, regions | 1.3 | Unchanged: 4+, free. No gambling or random paid items. |

## Website text to update

- Controls: Two thumbs and One thumb (Whole screen or Thumb strip).
- Shop and Inventory: Auto Burst, looks, doublers, head start; gems only, nothing sold for money.
- Progress kept in iCloud.
- Privacy page: progress is also kept in the player's own iCloud (key-value storage); items owned and Auto Burst saves are stored too.

## Device testing not done yet

The Debug build was tested on iPhone 17 Pro and iPhone 16e during development. On the TestFlight build:

- Controls: both types, both slide areas, Buttons on the right, quick flicks, the drag hint
- Shop: buying with and without enough gems, every item type
- Auto Burst at the top and at the saw, the pass and single saves
- Looks running out mid-run (they last to the end of the run)
- iCloud: reinstall restores progress, no second welcome bonus, two devices merge, signed out of iCloud
- Update from 1.1.0 keeps rings, gems, missions and settings
- Dark appearance, small iPhones, Reduce Motion (confetti and reward flights off)

## Screen recording: what to record

1. Delete Stay Low and install 1.2.0 from TestFlight, so the tutorial and welcome bonus show.
2. Start Screen Recording and open Stay Low from the Home Screen.
3. Step through the tutorial and tap Let's Begin. Play a round on Two thumbs: rings, a combo, Burst and 2×.
4. Die, tap Resume, die again, go to the Main Menu.
5. Settings: show both Controls, switch to One thumb, play a short round sliding.
6. Shop: buy Auto Burst and a look; Inventory: show them. Play until Auto Burst fires.
7. Missions (claim one), Leaderboard, How to Play, Settings → Game Center.
8. Stop, keep a lowercase `.mp4`, and make section 1 of the review notes match.
