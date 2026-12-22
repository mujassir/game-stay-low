# Stay Low for Android: build spec

Written December 22, 2026 from the iOS code at 1.5.3 (6), commit `4ca3f26`. **Status: documentation only. Development hasn't started.**

Goal: a native Android version in **Kotlin and Jetpack Compose** that plays the same as the iPhone game, and can later play online against it (phase 2).

The code was the source, not the older docs. Where they disagree, these files follow the code (see [Outdated docs](#outdated-docs)).

## The files

| File | Covers |
|---|---|
| [01-gameplay.md](01-gameplay.md) | Physics, controls, bars, scoring, power-ups, hurdles, drawing, effects |
| [02-progression-and-data.md](02-progression-and-data.md) | Rings and gems, map, stars, hearts, shop, missions, settings, saved data, sync rules |
| [03-screens.md](03-screens.md) | Every screen, its text, colours, layout and animations |
| [04-multiplayer-and-server.md](04-multiplayer-and-server.md) | Match modes, messages, relay, profiles, voice, server changes |
| [05-platform-and-services.md](05-platform-and-services.md) | iOS service → Android service, rendering, audio, haptics, Play Games, Google Play |
| [reference/levels.md](reference/levels.md) | All 116 map levels |
| [reference/course-reference.json](reference/course-reference.json) | Exact expected values for tests, made by running the iOS code |

"Android proposal" marks a suggestion. The tutorial art, power-up demo scripts and furnace drawing are summarised with file and line references, so those three still need the Swift open beside them. Everything else is what iOS does today.

## What the game is

A ball rides bars that rise forever. Walk off a bar to drop to a lower one. Touching the top or the saw at the bottom ends the run.

| Part | In short |
|---|---|
| Arcade | Endless run for score |
| Map | 116 fixed levels in 10 zones, 8 hurdles, 32 bosses, 3 stars each, hearts from zone 2 |
| Practice | Free play with options; nothing is kept |
| Multiplayer | 2–4 players, 10 modes, nearby or online, voice chat |
| Around it | Daily gift, 36 missions, Forge, Shop (gems only), inventory, friends, leaderboards |

No ads, no purchases, no analytics. English only. Portrait, always light.

## The five biggest risks

1. **The course generator isn't standard.** One constant differs from the published SplitMix64. A library version would change every map level and break matches with iPhones. Copy it exactly and test against the reference file.
2. **Online play is blocked in production** until the server accepts an Android sign-in. It accepts only Apple's App Attest today. Staging can be used for development.
3. **Gesture navigation.** The game is steered at the screen edges, where Android's back gesture lives. Prototype this first.
4. **Smoothness on cheap phones.** Compose must redraw the playfield every frame without rebuilding the interface. Measure a prototype before building on it.
5. **Apple's font and icons can't be used.** SF Pro Expanded and SF Symbols are limited to Apple platforms, so the look needs a new wide, heavy font and an icon set.

## Build order

Decided December 22, 2026: **phase 1 is single player and the level system; phase 2 is multiplayer.** The steps inside each phase are a proposal.

### Phase 1: single player and levels (first release)

| Step | Build | Done when |
|---|---|---|
| 1.0 | Decisions below, project setup, font and icons | Empty app runs on a phone |
| 1.1 | Engine, renderer, both control styles, saw, bars, rings | An Arcade run feels like the iPhone side by side, and holds the refresh rate on a mid-range phone |
| 1.2 | Scoring, power-ups, 2×, resume, effects, sound, haptics | Engine tests pass; Arcade is complete |
| 1.3 | Level system: map, 116 levels, hurdles, bosses, stars, hearts, results | All levels match the reference file |
| 1.4 | Home, tutorial, daily gift, missions, Forge, Shop, inventory, Practice, settings | Single player is complete |
| 1.5 | Play Games boards, achievements, cloud save, review, update | Progress survives a reinstall |
| 1.6 | Closed test and Google Play release | Live on Google Play |

**Left out of phase 1:** the Multiplayer and Friends pages, the multiplayer and Friends parts of the Arcade page, player profile, voice chat and its volume setting, invite links, and any multiplayer text in What's New. So phase 1 needs no server, no microphone or local network permission, no WebRTC, no Play Integrity, and no account deletion page.

**Keep ready for phase 2:** the engine takes a seed and reports the ball by bar number, uses the 0.033 s frame clamp, and stays free of Android code. Matches then add to it instead of changing it.

### Phase 2: multiplayer

| Step | Build | Done when |
|---|---|---|
| 2.1 | Server sign-in for Android ([04, section 13](04-multiplayer-and-server.md#13-server-changes-needed-proposals)) | An Android phone signs in to the live server |
| 2.2 | Profiles, friends, block, report, account deletion page | Same behaviour as iOS |
| 2.3 | Online matches, all 10 modes, invite links | An Android and an iPhone finish every mode with the same result |
| 2.4 | Nearby play | Works between both platforms on one Wi‑Fi |
| 2.5 | Voice chat | Works between both platforms |

Tablets and foldables get the scaled phone layout in phase 1; wider pages can come later.

## Tests to port

`StayLowTests/` covers rules that must match: Course, LevelMap, Hearts, MatchRules, RunStats, AchievementRules, NewPlayerHelp, PlaygroundBank, InviteCode, PlayerProfile. Port them as plain JVM tests, plus:

- every roll and every level in `course-reference.json`;
- a scripted run (fixed seed, fixed inputs, fixed 1/60 s steps) checked against numbers recorded from iOS. iOS has no such recording today, so one would have to be made.

## Decisions needed before development

| # | Question | Suggestion |
|--:|---|---|
| 1 | Is multiplayer in the first Android release? | **Decided: no.** Single player and levels first, multiplayer in phase 2 |
| 2 | Package name? Permanent once published | `com.mujassir.staylow` |
| 3 | Same repository or a new one? | **Decided: same one, in `android-native/`** |
| 4 | Google Play account: personal or organisation, and does it exist? | New personal accounts need 12 testers for 14 days, so start early |
| 5 | Oldest Android version? | Android 8 (API 26) |
| 6 | Should progress move between iPhone and Android? | Not at first: it needs accounts on the server |
| 7 | One player profile on both platforms? | Later: the server allows it, but neither app can move the secret |
| 8 | Refuse phones without Google Play services online? | Yes, at first |
| 9 | Font and icons? | An open-licence wide, black font; Material Symbols or drawn icons |
| 10 | Copy iOS quirks (below) or fix them? | Copy anything that changes scores or matches; fix the rest |

## iOS quirks found on the way

Not bugs to fix now, but worth knowing.

| Quirk | Where |
|---|---|
| The bar a Burst puts the ball on carries 4 rings, though a comment says nothing spawns there | `Course.swift` `BarRolls.none`, `GameScene.seatBallOnNextBar` |
| Moving and blinking bars keep their clock running during a pause, so they jump on resume | `GameScene.updateHurdles` |
| Matches count toward the "best score" and "best level" missions, and best level opens Shop items | `GameScene.flushPlay` |
| A negative gap roll almost never has an effect | `GameScene.ensureBars` |
| The gold catch line after a Burst is never shown | `GameScene.showVirtualFloor` |

## Outdated docs

Not changed, since text updates wait for your word.

| Doc | Says | Code |
|---|---|---|
| Main `README.md` | Version 1.1.0, one missed day forgiven, Light/Dark setting | 1.5.3, missed days cost gems, always light |
| `music-and-sound.md` | Music off by default | On for new installs |
| `hearts.md` | Planned | Shipped in 1.5.2 |
| `metadata.md` | No account; progress stays on the device | iCloud sync; player profiles for online play |
