# Stay Low: marketing and launch plan

Written December 27, 2026, from `develop` (1.5.4, build 34, plus notifications), the live App Store listing (1.5.3), staylow.io and the shared chat "Apple Ads Account Setup". Dates are proposals.

## Goal

The game is already on the App Store (since December 6, 2026), so this is a **marketing launch**, not a first release. Proposed day: **Tuesday, January 26, 2027**.

**Freeze features now.** The game has more than enough. What is missing is proof (ratings, video, screenshots), a clear message, and numbers.

**Message:** *The bars are rising. How long can you stay low?* Competitive arcade, easy to learn, best with friends.

## Where it stands

| Area | Today | Gap |
|---|---|---|
| iPhone, iPad | 1.5.3 live, 1.5.4 in TestFlight | Notifications are on `develop` but came after build 34 |
| Android | 1.0.0, closed test | Production needs 12 testers opted in for 14 days in a row |
| Ratings | 0 (US, UK, UAE, Saudi Arabia) | Nothing to reassure someone arriving from an ad |
| Store text | Opens by explaining the rules; the map comes late | Lead with the hook, friends and 100 levels |
| Screenshots | 10 plain captures, from older versions | No captions, no online play, not the new Arcade look |
| Video | None ([#59](https://github.com/mujassir/game-stay-low/issues/59)) | Needed for the store, the site and social |
| staylow.io | Live, with a playable demo | Good base. Fixes below |
| Regions | Not in the EU (Germany and France checked), Korea, Vietnam, China | The EU is the largest one worth reopening |
| Measuring | Nothing in the game | Apple's own reports are enough to start |

## What to keep and change from the chat

- **Keep:** message before features, captioned screenshots, a 30-second video, custom product pages, small ad tests, retention over installs.
- **Subtitle:** "Dodge, Drop & Beat Your Friends" is 31 characters and the limit is 30. Use **"Drop, Dodge, Beat Your Friends"** (30).
- **Ratings prompt:** already built (`ReviewPrompt.swift`): 20 rounds, 3 days played, after a happy moment. With 0 ratings so far, asking people yourself matters more for now.
- **Website:** the chat could not open it. It doesn't need a rebuild.
- **TikTok and Meta install ads, tracking pixels:** leave out of the first test. Optimizing for installs there normally needs their SDK in the app, and pixels on the site. Both break "no tracking, no analytics", which is a selling point. Use those networks for free videos first.

## Phase 1: fix what a visitor or reviewer would trip on (December 28 to January 4)

**Must do**
- [ ] **Privacy page and notifications.** The next build collects a device ID for push notifications (`PrivacyInfo.xcprivacy`), but staylow.io/privacy never mentions notifications. Update the page and the App Privacy answers before submitting. Same for Play's data safety form.
- [ ] **Dead GitHub links.** staylow.io links to this repository in several places and says the game is open source. The repository is private, so visitors get a 404. Remove the links and the question, or make it public on purpose.
- [ ] **"No analytics" on the site.** In a browser, staylow.io tried to load Cloudflare's web analytics script. Turn it off in Cloudflare, or mention it on the privacy page.
- [ ] **Disappearing balls ([#61](https://github.com/mujassir/game-stay-low/issues/61)).** Still open, and matches are the main message. Play 5 full online matches on real phones, iPhone against Android included, and fix or close it.
- [ ] **Alert for reports.** The terms promise a review within 24 hours, but someone has to run a query by hand. Send an email from the relay when a report arrives.
- [ ] **Release 1.5.4** with a new build number and notifications. Its Arcade look should be live before screenshots and video are made.
- [ ] **Cloudflare billing alert**, and a check of the limits, before any traffic push.

**Start now, because they take time**
- [ ] **Android:** confirm 12 or more real testers have been opted in without a break. If they were in from December 25, the earliest day to apply is January 8. Aim for 20 in case some leave.
- [ ] **Apple featuring nomination:** App Store Connect, Featuring, Nominations. Apple asks for at least 3 weeks, so send it by **January 4**.
- [ ] **EU trader status:** decide whether to declare it and reopen the 27 countries. If you are a trader, your address (or PO box), phone and email show on the page.

## Phase 2: store page and assets (January 5 to 15)

**Text**

| Field | New text |
|---|---|
| Name | Stay Low 2D (keep: it has just begun to collect history, and invites use it) |
| Subtitle (30) | Drop, Dodge, Beat Your Friends |
| Promotional text (170) | The bars are rising. How long can you stay low? 100 levels, boss fights and live races for 2 to 4 players. No ads. Nothing to buy. |
| Keywords (100) | race,multiplayer,arcade,ball,falling,endless,reflex,boss,levels,one thumb,offline,voice,party |
| Marketing URL | https://staylow.io/ (now mujassir.com/staylow) |

Description opening:

> The bars are rising. How long can you stay low?
>
> Drop, dodge and chain combos through 100 levels, then take on Boss Rush. Or race friends live, 2 to 4 players, with voice chat.
>
> Free. No ads. Nothing to buy.

The site says "up to 4 friends", but four is the total, including you. Say "2 to 4 players".

**Screenshots** (real game screens, one caption each, 3 to 6 words)

| # | Caption | Screen |
|---|---|---|
| 1 | How long can you stay low? | Close call near the red line, new Arcade look |
| 2 | Race your friends live | 4-player match |
| 3 | 100 levels. 9 zones. | Map |
| 4 | Beat every boss | Boss level with rising saw |
| 5 | Clear the screen with Burst | Burst going off |
| 6 | No ads. Nothing to buy. | Home |

The Burst and match captures in `Docs/PlayStore/graphics/phone` show the right idea. The first three matter most, because search results show them.

**Video** (one 30-second master, then cuts)

| Time | Shot |
|---|---|
| 0–3 s | Ball escapes the red line by a hair. No logo |
| 3–8 s | Long drop, combo |
| 8–12 s | Burst |
| 12–19 s | 4-player match, last one standing |
| 19–25 s | Map, boss |
| 25–30 s | Win, then name |

Store version: 15 to 30 seconds, captured in the app. Social cuts: 9:16, 15 seconds, captions on, since many watch without sound.

**Two custom product pages:** *Friends* (screenshots 2, 1, 3) and *Levels* (3, 4, 1). Each has its own link for ads and posts.

**Website**
- [ ] First screen: shorter text and the App Store's official badge. On a phone the demo starts below the fold, so move it up.
- [ ] Add the video, a proper 1200 × 630 share image, and a Smart App Banner.
- [ ] Join page: someone invited without the game must get it and still find the code.

**One feature worth building: share your result.** Today players can share an invite or their ID, but not a score. Add Share to Game Over and match results: an image with score, ball and "Beat me on Stay Low". It is the cheapest source of new players.

## Phase 3: soft launch (January 16 to 25)

- [ ] Ask 30 to 50 people you know to play for a week, then rate it honestly if they like it. Never offer a reward for a rating. Target: **10 to 20 real ratings before spending on ads**.
- [ ] Watch 5 new players in silence: where do they stop in the first minute?
- [ ] Open TikTok, Instagram and YouTube accounts under one name. Post one clip a day: near misses, "can you beat this?", friends shouting on voice chat.
- [ ] Prepare a one-page press kit on the site: icon, screenshots, video, 100-word story, contact.
- [ ] Apple Ads: create the account and link it to App Store Connect. Check whether you qualify for the $100 credit; Apple limits it to certain countries.

**Go or no-go on January 25.** Launch only if:
1. No open bug that breaks a match.
2. 1.5.4 or later is live with the new page and video.
3. At least 10 ratings, averaging 4 or more.
4. Day 1 retention is 25% or more (needs enough installs to mean anything; below about 100, rely on watching people play).

If not, move the day. Nothing is lost by waiting.

## Phase 4: launch week (January 26 to February 1)

- **Day 1:** launch video everywhere, your own contacts, r/iosgaming and r/IndieGaming (read each one's self-promotion rules first), Product Hunt, TouchArcade forum.
- **Days 2 to 5:** "Beat the developer" challenge: a daily match with whoever joins by code, clipped into videos. It also fixes an empty-room problem: there is no random matching, so a new player needs a friend.
- **Android:** launch the same day only if Play has approved production. Otherwise make it a second launch.
- Reply to every review and support mail within a day.

## Phase 5: paid test (February, SAR 1,500 at most)

| Channel | Budget | How |
|---|---|---|
| Apple Ads, name | SAR 150 | "stay low" exact match |
| Apple Ads, category | SAR 600 | "falling ball game", "ball drop", "multiplayer arcade" |
| Apple Ads, discovery | SAR 350 | Search Match, to find words |
| Best free video, boosted | SAR 400 | Only one that already did well unpaid, to the *Friends* page |

- Start in Saudi Arabia, the UAE and one English-speaking country, in separate campaigns.
- Apple Ads reports installs without anything added to the app.
- Use the $100 credit first if you get it.
- After 2 weeks, stop any keyword that spent SAR 50 without an install.
- The game earns nothing, so ads can only be a cost for now. Spend to learn, not to grow, until purchases ([#37](https://github.com/mujassir/game-stay-low/issues/37)) are decided.

## What to measure

| Question | Source |
|---|---|
| Do people who see the page install? | App Store Connect, conversion rate |
| Do they come back after 1 and 7 days? | App Store Connect, retention (players who share data with developers) |
| Which post or ad worked? | Campaign links and custom product pages |
| Do they play with friends? | Relay: count of profiles and matches a day. Counts only, no new data |

Write the numbers down every Monday. Starting targets, to adjust after two weeks: page conversion 25%, day 1 retention 30%, day 7 retention 10%.

## After launch

1. Quick Match with bots ([#64](https://github.com/mujassir/game-stay-low/issues/64), [#67](https://github.com/mujassir/game-stay-low/issues/67)): removes the need for a friend. Tell players when they face a bot.
2. Arabic game and store page ([#35](https://github.com/mujassir/game-stay-low/issues/35)): a natural advantage in Saudi Arabia. Translating only the store page first is quick, but say the game is in English.
3. Daily Run ([#26](https://github.com/mujassir/game-stay-low/issues/26)): same course for everyone, made for sharing.
4. Optional supporter purchase ([#37](https://github.com/mujassir/game-stay-low/issues/37)). Changes "nothing to buy" everywhere.

## Decisions for the owner

1. Launch day: January 26?
2. Repository: remove the links, or make it public?
3. EU: declare trader status and open it?
4. Share button in the launch version? Recommended.
5. Ad budget: SAR 1,500 still right?

## Not checked

App Store Connect, Play Console, Cloudflare and TestFlight need your sign-in. No build was run on a phone. Sources for outside rules: [featuring](https://developer.apple.com/help/app-store-connect/manage-featuring-nominations/nominate-your-app-for-featuring/), [app previews](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications), [Apple Ads credit](https://ads.apple.com/app-store/help/billing/0032-apple-ads-promo-credit), [Play testing](https://support.google.com/googleplay/android-developer/answer/14151465), [EU trader status](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-compliance-information). Targets and budgets are judgement, not forecasts.
