# Stay Low for Android: platform and services

What each iOS service becomes on Android. The iOS column is fact, from the code of 1.5.3 (6). The Android column is a proposal. Store and SDK rules were checked on December 22, 2026; check them again when development starts.

**As built:** Play Integrity with a hardware key for App Attest, Block Store for Keychain, JmDNS for Bonjour, WebRTC for voice. **Phase 2 only** (see the [README](README.md#build-order)): App Attest, Keychain, Bonjour, WebRTC and invite links below; the microphone and local network permissions; and the account deletion, user content and 16 KB items in the Google Play list.

## 1. Replacements

| iOS | Used for | Android |
|---|---|---|
| SpriteKit | Playfield | Plain Kotlin engine drawn on one Compose `Canvas` (section 2) |
| SwiftUI | Menus, HUD | Jetpack Compose |
| UserDefaults | All saved data | DataStore or Room ([02](02-progression-and-data.md#8-saved-data-on-ios)) |
| iCloud key-value store | Sync, reinstall | Play Games Saved Games, plus Auto Backup |
| Game Center | 8 boards, 16 achievements | Play Games Services v2 |
| AVAudioPlayer | Music, sounds | Media3 ExoPlayer for music, SoundPool for effects |
| UIFeedbackGenerator | Haptics | `VibrationEffect` |
| App Attest | Anonymous sign-in to the relay | Play Integrity; **needs server work** ([04](04-multiplayer-and-server.md)) |
| Keychain | Player key | Android Keystore |
| Bonjour (`_staylow._tcp`) | Play Nearby | `NsdManager`; details in [04](04-multiplayer-and-server.md) |
| WebRTC (stasel 159.0.0) | Voice chat | A maintained prebuilt WebRTC for Android |
| Universal links, `staylow://` | Invites | App Links, same custom scheme |
| StoreKit review prompt | Rating | Play In-App Review |
| iTunes lookup | Check for update | Play In-App Updates |
| SF Pro, SF Symbols | Text, icons | **Must be replaced**: Apple's licence limits both to Apple platforms |

## 2. Rendering

Load: about 12–20 bars, up to 4 rings each, under 20 saw blades, and up to a few hundred short-lived pieces during a Burst.

- Engine: a pure Kotlin module with no Android imports. Input: `step(dt, controls)`. Output: a state object the renderer reads, and events (landed, picked up, died) for sound, haptics and effects.
- Renderer: one `Canvas`, driven by `withFrameNanos`. Read frame state **only in the draw phase**, so a frame redraws without recomposing.
- HUD: publish only values that changed. iOS learned this the hard way: publishing every frame rebuilt open menus and made buttons miss taps (commit 9d007ca).
- No allocation inside the loop: reuse arrays, pre-draw sprites as bitmaps.
- If a mid-range phone can't hold its refresh rate, move the playfield to a `SurfaceView` with its own thread. The engine doesn't change. Decide this with a measured prototype in step 1.1.
- Ship a Baseline Profile and test release builds: debug Compose is much slower.

## 3. App setup

| | Proposal | Why |
|---|---|---|
| Package name | `com.mujassir.staylow` | Same as iOS. Permanent once published |
| minSdk | 26 | Vibration amplitudes, adaptive icons; covers nearly all active phones |
| targetSdk | 36 or 37 | Google Play has required 36 for new apps since August 31, 2026 |
| compileSdk | 37.1 | Compose 1.13 needs it, with Android Gradle Plugin 9.1.1 or later |
| Orientation | Portrait | Same as iOS |
| `android:appCategory` | `game` | Android 17 ignores orientation locks on screens ≥ 600 dp for apps targeting 37, **except games** |
| Theme | Always light | iOS is locked to light |
| System bars | Hidden during a run (immersive), edge to edge | iOS hides the status bar everywhere |
| Screen on | Keep on during a run | iOS doesn't set this; a held thumb usually keeps the screen awake |
| Language | English only | iOS has no translations. Put text in `strings.xml` from day one |

Libraries: Kotlin 2.x with the Compose compiler plugin, Compose BOM, Navigation, DataStore or Room, kotlinx.serialization, OkHttp (HTTP and WebSocket), Media3, Play Games v2, Play Integrity, Play Review, Play App Update, WebRTC. Fix exact versions when development starts.

### Suggested modules

| Module | Holds | Android code |
|---|---|---|
| `:engine` | Course, physics, scoring, hurdles, match rules | None |
| `:progression` | Map, stars, hearts, economy, missions, shop, merge rules | None |
| `:data` | Storage, cloud save | Yes |
| `:net` | Relay, profiles, nearby, voice | Yes |
| `:app` | Compose screens, renderer, audio, haptics | Yes |

The first two can be tested on the JVM with the iOS unit tests ported over.

### Permissions

| Permission | When to ask |
|---|---|
| `INTERNET`, `ACCESS_NETWORK_STATE`, `VIBRATE` | Never (granted at install) |
| `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS` | Microphone only when voice chat is turned on |
| `ACCESS_LOCAL_NETWORK` | Only if targeting 37, when the player taps Host or Join nearby |
| Location or nearby Wi‑Fi | Avoid. iOS asks for location only to show the Wi‑Fi name as a game label; drop that label on Android |

The WebRTC library may add a camera permission to the merged manifest. Remove it.

## 4. Audio

Files and sources: [Docs/music-and-sound.md](../Docs/music-and-sound.md). All are CC0, so they can be reused. The `.m4a` files play on Android as they are.

| Rule on iOS | Value |
|---|---|
| Music volume | 0.9 × slider; × 0.2 while someone talks in voice chat (0.25 s down, 0.8 s up) |
| Play speed | `min(1 + 0.04 × ((level − 1) / 2), 1.2)`, integer division, only in play and countdown |
| Fade in / fade out on death | 0.6 s / 0.15 s |
| Music after a death | Back 5 s later, or at once on leaving Game Over |
| Death sound | Top or bottom version, at the music slider's volume |
| Pickup | At most one per 0.06 s, 4 overlapping, at the pickup slider's volume |
| Burst | Full volume |
| Music switch off | Silences effects too |

- Map levels speed the music up the same way, by bars cleared in the level.
- Music: ExoPlayer with `PlaybackParameters(speed, pitch = 1)`. Check that the loop has no gap; if it does, re-export the track as OGG.
- Effects: SoundPool, loaded at launch.
- iOS mixes with other apps' audio and obeys the silent switch. On Android, don't request audio focus for the game's own sound, set usage to `USAGE_GAME`, and decide whether to mute when the ringer is silent (Android doesn't do it for media).

## 5. Haptics

| Event | iOS | Android |
|---|---|---|
| Land | Light, 0.7 | `PRIMITIVE_TICK` 0.7 |
| Ring | Light, 0.55 | `PRIMITIVE_TICK` 0.55 |
| Leave a bar | Light, 0.35 | `PRIMITIVE_LOW_TICK` 0.35 |
| Button | Light, 0.45 | `PRIMITIVE_TICK` 0.45 |
| Start, magnet, slowdown, gem, level-up | Medium, 0.5 | `PRIMITIVE_CLICK` 0.5 |
| Burst | Heavy + success | `PRIMITIVE_THUD`, then a click |
| Death | Heavy + error | `PRIMITIVE_THUD`, then two clicks |
| Celebrate | Success, then medium 0.8 after 0.18 s | Two clicks, 0.18 s apart |

Check `areAllPrimitivesSupported` and fall back to `createOneShot` or predefined effects. Cheap motors blur quick ticks: consider skipping ring ticks closer than 0.06 s.

## 6. Leaderboards and achievements

Play Games makes its own IDs, so keep a table from these names to the generated ones. iOS and Android boards are **separate**; they can't be joined without a server of your own.

| Board (iOS ID) | Value |
|---|---|
| `staylow_survival_seconds` | Seconds survived |
| `staylow_high_score` | Score |
| `staylow_rings_run` | Rings picked up in a run, without the doubler |
| `staylow_games_played` | Lifetime runs of 5 s or more |
| `staylow_sprint_60` | Score at 60 s |
| `staylow_chain_leap` | Most bars skipped in one safe drop |
| `staylow_one_life` | Score at the first death |
| `staylow_biggest_drop` | Largest skip bonus in one landing |

Play Games time boards take **milliseconds**; iOS sends seconds. Either multiply by 1,000 or use a number board.

Achievements, in unlock order. Each is read from a board value, so the same rule covers a fresh run, queued scores and old bests. Names, texts, points and 1024-px art: [localizations.md](../Docs/AppStore/game-center/localizations.md).

| Achievement | Needs |
|---|---|
| `staylow_survive_30` / `60` / `120` | Survive that many seconds |
| `staylow_games_10` / `100` / `1000` | Games played; shows progress, so make them incremental |
| `staylow_chain_5` / `10` | Chain Leap |
| `staylow_drop_3000` / `10000` | Biggest Drop |
| `staylow_sprint_25k` | Sprint 60 |
| `staylow_score_100k` / `1m` | High score |
| `staylow_rings_500` / `1000` | Rings in one run |
| `staylow_onelife_250k` | One Life |

Behaviour to keep:
- Send every finished Arcade run once, when the player leaves Game Over, quits, or the run is recovered at next launch. Never send zeros.
- Signed out or offline: keep the best unsent value per board and send it later.
- At sign-in, read the player's bests, raise the local Games Played to match, and award anything already earned.
- Sign-in failures stay silent. Only a button tap shows a message.

Play Games v2 signs in automatically and has no sign-out. Google says not to use it as the game's main identity; the relay's own player ID stays the identity for multiplayer. Game Center's seven Challenges have no code in the app and no direct match on Android.

## 7. Rating, update and links

- **Rating:** ask on a quiet Home after a happy moment (new best score, 7-day streak, best level passing a multiple of 5), with ≥ 20 rounds and ≥ 3 play days, once per app version. Screen conditions are in [03](03-screens.md).
- **Update check:** only when the player taps it in Settings.
- **Web pages:** `https://mujassir.com/staylow/support/`, `/privacy/`, `/terms/`. They must mention Android before launch.
- **App Links:** `https://mujassir.com/staylow/join/?code=…` needs `/.well-known/assetlinks.json` on mujassir.com with the package name and the **Play App Signing** certificate's SHA-256 (not only the upload key's). Players without the app should get a Play Store link on that page.

## 8. Google Play

- [ ] Developer account. A **personal** account created after November 13, 2023 must run a closed test with at least 12 testers opted in for 14 days in a row before it can apply for production.
- [ ] App name (store name on iOS is "Stay Low 2D"), short text (80), full text (4,000). [metadata.md](../Docs/AppStore/metadata.md) is for 1.1.0 and out of date: it says no account and that all progress stays on the device.
- [ ] Icon 512 px; adaptive icon with separate foreground, background and one-colour layers. The iOS icon is one flat 1024 px image, so the layers must be made.
- [ ] Feature graphic 1024 × 500, phone and tablet screenshots taken on Android.
- [ ] Data safety form: player ID and name, avatar, friends list, reports, and voice passed on live but not recorded. Start from `StayLow/Resources/PrivacyInfo.xcprivacy`.
- [ ] Account deletion: if the app creates accounts, Play requires a way to delete them in the app **and** a web page to ask for it without the app. The relay already has `DELETE /v1/profile`; the web page is new work.
- [ ] User-generated content rules: report, block, terms, and handling of reports. iOS has these for online play.
- [ ] Content rating and target age. Voice chat with others affects both.
- [ ] Native libraries (WebRTC) must support 16 KB memory pages. Google's pages disagree on when updates are blocked (November 1, 2025 or February 1, 2027), so meet it from the start.
- [ ] Play App Signing; back up the upload key outside the repo.

## Sources

[Target API level](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en) · [Android 17 behaviour changes](https://developer.android.com/about/versions/17/behavior-changes-17) · [Compose August 2026 release](https://android-developers.googleblog.com/2026/08/jetpack-compose-august-2026-release.html?hl=be) · [Testing rule for new personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en) · [Play Games v1 removal](https://developer.android.com/games/pgs/deprecation?hl=en) · [Move to Play Games v2](https://developer.android.com/games/pgs/android/migrate-to-v2) · [Saved games](https://developer.android.com/games/pgs/android/saved-games) · [Play Integrity verdicts](https://developer.android.com/google/play/integrity/verdicts)

[Leaderboard formats](https://developers.google.com/games/services/common/concepts/leaderboards) · [Account deletion](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en) · [16 KB pages](https://developer.android.com/guide/practices/page-sizes)

From general knowledge, not checked: icon and graphic sizes, text limits, and the Apple font and symbol licence.
