# Google Play submission: Stay Low 2D

Prepared December 24, 2026, from `develop` at 19a894f. Submitted for review the same day: all 16 changes, with the closed test release.

**Saved in Play Console on December 24:** store listing, category, contact details, privacy policy, ads, advertising ID, government, financial, health, content rating (IARC terms accepted), sign-in details, target audience, data safety. In the store listing's AI asset declaration, the icon and feature graphic are labelled as made with AI and the screenshots are not. Managed publishing is off, so the test opens by itself once approved.

**Still open:** build 3 (submitted 2026-12-25, in review), then the steps left in the checklist and "Before production" below.

## Proposed answers in Play Console

| Form | Answer |
|---|---|
| Category | Game, Arcade |
| Contact email (public) | support@staylow.io. Play Console still has support@mujassir.com |
| Website | https://staylow.io/. Play Console still has https://mujassir.com/staylow/, which redirects |
| Privacy policy | https://staylow.io/privacy/. Play Console still has https://mujassir.com/staylow/privacy/, which redirects |
| Ads | No |
| Advertising ID | Not used (the release has no `AD_ID` permission) |
| Sign-in details | Saved: No, nothing is restricted (owner's decision, no sign-in needed). If a reviewer can't reach online play, change it to Yes and explain that it needs a second phone and a profile name |
| Target audience | 13–15, 16–17, 18 and over. Not designed for children |
| Government, financial, health | None |
| Content rating | Saved. Game. Mild violence against non-humans, because Google counts avoiding hazards such as the saw: fantastical, unrealistic, often, from a distance, no blood. Users interact; block and report yes; chat moderation no; friends-only limit no. Everything else no |
| Ratings given | ESRB Everyone, PEGI 7, USK 6, IARC 7+, Australia PG, Brazil and Korea all ages, Taiwan 6+, Saudi Arabia 7, Indonesia 13+ |

## Data safety

Collected: yes. Encrypted in transit: yes. Deletion can be asked for: yes, in the app and on the web page below. Shared with third parties: no (Cloudflare only works for us). Purpose: app functionality.

| Data | Play's type | Optional |
|---|---|---|
| Player name | Personal info: Name | Yes, only with a profile |
| Player ID | Personal info: User IDs | Yes |
| Install ID and security key | Device or other IDs | Yes |
| Friends, blocks, recently played, avatar, nicknames, reports, last time online | App activity: Other user-generated content / Other actions | Yes |
| Voice | Audio: Voice or sound recordings. Processed live only, never stored | Yes |

## Before the closed test

Done: upload key and signed build 1 (uploaded; Closed testing - Alpha release 1 (1.0.0) live, release 2 (1.0.0) live 2026-12-24, release 3 (1.0.0) submitted 2026-12-25), sign-in certificate added to `Server/relay/wrangler.jsonc` (deployed), deletion page and `assetlinks.json` live on mujassir.com (2026-12-24) and on staylow.io (2026-12-25). The page for testers is `staylow.io/android/`, and the old `mujassir.com/staylow/android/` redirects there; its form works since the support service was deployed (version 09d0cf99). Closed testing - Alpha: all 178 countries, feedback link is the support page, testers are the Google Groups `mujassir-app-testers@googlegroups.com` (ours) and `testers-community@googlegroups.com`, in place of the 47-person "Stay Low testers" email list. Someone must be in a group before they can join the test.

1. Cloud project `Stay Low` (ID `stay-low`, number 1007122174808, owner azanmujassir@gmail.com): made, Play Integrity API on, linked in Play Console. Service account `staylow-relay` made by the owner; its key is the relay's `PLAY_SERVICE_ACCOUNT` secret.
2. Project number is in `online.xml`; signed build 1 rebuilt with it (SHA-256 7e1f6f36…e2c3).
3. Done: relay deployed to production (version d96a0871; the one before is 60f70201). A made-up integrity token is refused with "bad integrity token", so the service account reaches Google. A real sign-in from the Play build worked on 2026-12-24.
4. Done: uploaded to Closed testing - Alpha, testers chosen, submitted for review 2026-12-24. The join link (https://play.google.com/apps/testing/com.mujassir.staylow) works once approved. The internal test was dropped before it started; an empty draft release is left there.
5. Build 1 was approved the same day. On a real phone, online sign-in and invites work, but the game closes when an online game starts: fixed in build 2, see [release-notes.md](release-notes.md). Test build 3 against an iPhone, with voice.
6. Send the testers the join link: at least 12 testers for 14 days in a row, then apply for production.

## Before production

1. **Build 4**, the first to use staylow.io ([release-notes.md](release-notes.md)). On real phones, check that a staylow.io invite opens the game by itself, that an old mujassir.com/staylow invite still does, and that an online match against an iPhone works with voice.
2. **Play Console:** change the contact email, website and privacy policy to the staylow.io ones above. Also check the feedback link and the data deletion page. This is a listing change, so Google reviews it.
3. **Keep the mujassir.com addresses running.** Builds 1 to 3 use them for the server, the pages and invites.
4. **Planned:** no Report, Block or menu for friends on the team and game over screens ([#107](https://github.com/mujassir/game-stay-low/issues/107)). The content rating answer "block and report yes" stays true: both remain in the Friends list, and for players who aren't friends.

Optional: Play Games IDs. Without them those buttons are hidden.

Tests: the net tests fail now and then on this Mac. `NearbyTest` failed once and passed once; `MatchCenterTest.tagTeamRescuesAPartner` plays a random game and fails about 3 times in 100 (13 of 400 repeats on 2026-12-25).
