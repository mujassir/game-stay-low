# App Review readiness: Stay Low 1.1.0 (4)

Updated December 3, 2026 for build 4. Checked on December 2, 2026 against the App Review Guidelines, the code, the archived build and the website. The full audit was on build 2; for build 3 only its changes (music, sounds, touch handling, How to Play) and the archive's settings were checked. For build 4 the text was matched to the code; the guidelines, website and App Store Connect were not checked again. The report for build 3 of 1.0.0 is in [review-readiness-build3.md](review-readiness-build3.md).

**Verdict: not ready to submit yet.** The code side is clean. Still needed: screenshots, a recording, website text, the iPad decision and a check of App Store Connect.

**Not checked:** App Store Connect. It asked for sign-in. Rows marked *last seen* come from the 1.0.0 (3) report. Processing of the 1.1.0 (4) upload is also unchecked.

## Checklist

| Area | Guideline | Status |
|---|---|---|
| Network and third-party code | 5.1.1 | OK. Only Apple Game Center. |
| Permissions | 5.1.1 | OK. None requested, none declared. |
| Privacy manifest | 5.1.1, ITMS-91053 | OK. No tracking, no data, UserDefaults CA92.1. |
| Accounts, purchases, user content | 5.1.1(v), 3.1.1, 1.2 | Not applicable. Rings and gems are only earned. |
| Export compliance | — | OK. `ITSAppUsesNonExemptEncryption = NO`. |
| Release build hygiene | ITMS-91306 | OK. Metal debug info off in Release; Game Center is the only entitlement. |
| Placeholder content | 2.1, 2.3 | OK. None found. |
| Review notes numbers | 2.1 | OK. Resume, Forge and daily gift match the code. |
| How to Play | 2.3.1 | **Fixed in build 3.** Redrawn; Magnet said "from level 5", now level 3. Build 4 adds the saw, the new combos and the new Magnet. |
| Build | — | **Uploaded.** 1.1.0 (4). Check that processing finished and attach it. |
| iPad | 2.1, 2.3.3 | **To do (you).** The archive supports iPhone and iPad, though the project means iPhone only (`project.yml` sets it at project level; the target default overrides it). Either set the target to iPhone only or test on iPad and supply iPad 13" screenshots. If an approved version already supports iPad, Apple may not allow dropping it. |
| iPhone screenshots | 2.3.3 | **To do.** 1206 × 2622. The ones in the repo show build 3, without the saw and the new combo label. |
| iPad 13" screenshots | 2.3.3 | **To do** if iPad stays. 2064 × 2752. The ones in the repo show build 3. |
| Screen recording | 2.1 | **To do (you).** Shot list below. The attached one shows the old build. |
| Review notes | 2.1 | **Updated** in [review-notes-1.1.0.md](review-notes-1.1.0.md). Section 1 describes the recording still to be made. |
| Description, keywords | 2.3.1, 2.3.7 | **Updated** in [metadata-1.1.0.md](metadata-1.1.0.md). No third-party names. |
| Content Rights | 5.2 | **To do (you).** All music and sounds are third-party (CC0; list in [music-and-sound.md](../music-and-sound.md)). Change "no third-party content" in App Information to yes, with rights to use it. |
| What's New | 2.3.12 | **Written** in [whats-new-1.1.0.md](whats-new-1.1.0.md). |
| Support, marketing, privacy URLs | 1.5, 5.1.1 | OK. All HTTP 200. |
| Website text | 2.3 | **To do (you).** See below. |
| Game Center leaderboard | 2.1 | **To do (you).** It now gets seconds. Confirm on a real device and remove old points entries. |
| Version string | — | **To do (you).** Last seen as 1.0.0; must be 1.1.0. |
| App Privacy, age rating, pricing, regions | 5.1.1, 1.3 | Last seen done: Data Not Collected (published), 4+, free, 145 regions. |
| Release option | — | Last seen as automatic after approval. |
| Device testing | 2.1 | **To do (you).** See below. |

## Website text to update

- Magnet is from level 3, not level 5, and pulls in all rings above the ball.
- Add the saw at the bottom, the new combos and the Sweep.
- Burst pulses when full; it does not blink.
- Resume: 250 rings for the first 5 resumes, then 5 gems for 2, then 10 gems. The 250 and 10 double within a round.
- Daily gift is a 7-day streak, 250 to 1,250 rings.
- Add gems, Missions and Forge.
- Privacy page: add gems and mission progress to what is stored on the device.
- "iPhone only", if iPad stays.

## Device testing not done yet

- Dark appearance: How to Play, Game Over and Resume
- Smaller iPhones: How to Play page 5 with the welcome bonus, and Forge
- iPad, if it stays
- Reduce Motion, and a partly filled Burst meter
- Build 4: the saw, combos, a Magnet picked up in play, and the magnet ball in the red zone
- Music, pickup sound and volume sliders by ear, and quick overlapping left and right touches
- Tinted and dark icons on the Home Screen

## Screen recording: what to record

1. Delete Stay Low and install the final build from TestFlight, so the tutorial and welcome bonus show.
2. Start Screen Recording, go to the Home Screen, open Stay Low.
3. Step through the five tutorial pages and tap Let's Begin.
4. Play a round: collect rings and a gem, land a combo, use Burst and 2×, then let the ball reach the top.
5. Tap Resume, play to Game Over again, go to the Main Menu.
6. Open Missions, Forge (turn rings into gems if there are 1,000), Leaderboard, How to Play and Settings.
7. Stop. Keep a lowercase `.mp4`, attach it, and make section 1 of the review notes match what it shows.

## Steps, in order

1. Decide on iPad.
2. Test build 4 on a device.
3. Take the screenshots and the recording.
4. Update the website.
5. In App Store Connect: set the version to 1.1.0, attach the build, paste the metadata and review notes, replace the screenshots and recording, and check the *last seen* rows.
6. Add the leaderboard and three achievements if they are not live, then Add for Review and Submit for Review.
