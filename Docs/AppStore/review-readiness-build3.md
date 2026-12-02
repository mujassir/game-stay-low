# App Review readiness: Stay Low 1.0.0 (3)

Checked on December 2, 2026 against the App Review Guidelines, the code, the website and the App Store Connect record (app 6841689693, listed as "Stay Low 2D").

**Update, later on December 2:** this report is for build 3. The code has changed since (Missions, Forge, gems, new Resume prices, Game Center moved into Settings, new icons) and was uploaded to TestFlight as 1.1.0 (1). Submitting that build needs: `review-notes.md` and `metadata.md` (updated; build 3 text kept in the `-build3` files), new screenshots, a new recording, website text, and the tutorial's Magnet level. The survival leaderboard now receives seconds; confirm it on a real device and remove any points entries left by older builds.

**Verdict:** the code, website and App Store Connect setup are ready. Seven steps below need you, then Add for Review → Submit for Review.

## Checklist

| Area | Guideline | Status |
|---|---|---|
| Crash-free on a physical device | 2.1 | OK. Played on iPhone 17 Pro to level 16 (screen recording). |
| Complete, no placeholder content | 2.1, 2.3 | OK. |
| Network and third-party code | 5.1.1 | OK. Only Apple Game Center. No SDKs, analytics, ads or other network calls. |
| Permissions | 5.1.1 | OK. None requested, none declared. |
| Privacy manifest | 5.1.1, ITMS-91053 | **Fixed.** `StayLow/Resources/PrivacyInfo.xcprivacy` (no tracking, no data, UserDefaults CA92.1). In build 3. |
| Accounts, purchases, UGC | 5.1.1(v), 3.1.1, 1.2 | Not applicable. |
| Export compliance | — | OK. `ITSAppUsesNonExemptEncryption = NO`. |
| Release build hygiene | ITMS-91306 | OK. Metal debug info off in Release. |
| Build | — | **Done.** Build 3 (1.0.0) attached to the version. |
| Version string | — | **Fixed.** App Store Connect said "1.0"; changed to "1.0.0" to match the build. |
| Description, promotional text, keywords | 2.3.1, 2.3.7 | **Done.** From `Docs/AppStore/metadata.md`; no third-party names. |
| Support / marketing / privacy URLs | 1.5, 5.1.1 | **Done.** mujassir.com/staylow/ pages, all HTTP 200. |
| Copyright | — | **Done.** 2026 Mujassir Nasir. |
| Subtitle, category | — | **Done.** "One-Thumb Falling Arcade"; Games → Casual, Action. |
| Content Rights | — | **Done.** No third-party content. |
| Age rating | 1.3 | **Done.** 4+ (all answers None/No). |
| App Privacy | 5.1.1 | **Published.** Data Not Collected, policy URL set. |
| Pricing | — | **Done.** Free. |
| Availability | — | **Done.** 145 countries/regions: China mainland, the 27 EU countries, Korea and Vietnam removed (Hong Kong, Macao, Taiwan kept). |
| China / EU compliance (Security Assessment, AIGC, DSA) | — | Not applicable now that those regions are removed. |
| Korea rating number (RCN) | — | Not applicable: Korea removed. |
| Vietnam game license | — | Not applicable: Vietnam removed. |
| Mac / Vision Pro availability | — | On (Apple's default). Turn off in Pricing and Availability if you don't want the iPhone app on Apple silicon Macs or Vision Pro. |
| Game Center | — | **Done.** Enabled on the version. Leaderboard `staylow_survival_seconds` (Longest Survival, elapsed time, high to low). Achievements `staylow_survive_30/60/120` (10/25/50 pts) with images. |
| Sign-in required | 2.1 | **Fixed.** Was checked; unchecked (no login). |
| Review notes | 2.1 | **Done.** Saved in App Store Connect (`Docs/AppStore/review-notes.md`). |
| Review contact (name, phone, email) | 2.1 | **Done** (you). |
| iPad 13-inch screenshots | 2.3.3 | **Uploaded for build 3.** Local files removed; new ones needed for the next build. |
| iPhone screenshots | 2.3.3 | **Uploaded.** 10 × 1206×2622 in Asset Library (iPhone with Dynamic Island, medium display), status "Add for Review": include them in the submission. Local files removed; new ones needed for the next build. |
| Screen recording | 2.1 | **Attached for build 3** (local file removed; record a new one). `stay_low_game_play.mp4` saved under App Review Information. Starts on the main menu, not at launch (notes say so). |
| Release option | — | Currently **Automatically release** after approval. Change to manual if you want to pick the day. |

## Your steps, in order

1. ~~Publish App Privacy~~ (done).
2. ~~Contact information~~ (done).
3. ~~Upload screenshots~~ (done; they're in Asset Library waiting to be added to the submission).
4. ~~Attach the screen recording~~ (done).
5. ~~Korea and Vietnam~~ (removed).
6. **Add for Review** on the version, then add the 10 screenshots (Asset Library), the leaderboard and the three achievements to the same submission.
7. **Submit for Review**.

## Screen recording: if you re-record

1. Delete Stay Low, install build 3 from TestFlight (so the tutorial and welcome bonus show).
2. Start Screen Recording, go to the Home Screen, open Stay Low.
3. Step through the tutorial and tap Let's Begin.
4. Play to Game Over, tap Resume (250 rings), play to Game Over again.
5. Open Leaderboard, How to Play and Settings.
6. Stop, AirDrop to the Mac, keep a lowercase `.mp4`, attach it, and update section 1 of the review notes to match.
