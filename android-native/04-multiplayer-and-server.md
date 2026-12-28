# Stay Low for Android: multiplayer and server

Written December 22, 2026 from iOS 1.5.3 (6), commit `4ca3f26`, multiplayer protocol **11**. The Android side is now built in `:net` and `:app`, and the sign-in in `Server/relay`. It is tested on a computer, not yet between real phones or with an iPhone.

**All of this is phase 2** ([README](README.md#build-order)). Phase 1 needs only section 4, which map levels share.

How to read it:

- Plain statements are **facts** read from the code. Paths are given per section.
- **Verified** means it was also run for this document: the test vectors, the JSON samples and the decoding table come from the app's own Swift files compiled on their own.
- **Proposal** marks anything that doesn't exist yet. All server work is collected in [section 13](#13-server-changes).

## 1. Can Android play against iOS?

| Path | Today | What's missing |
|---|---|---|
| Online, staging relay | **Should work with no server change.** Dev sign-in is on, and iOS Debug builds use staging | An Android client |
| Online, production relay | **Blocked.** Production accepts only Apple App Attest, and rooms need a signed-in player with a profile | An Android sign-in on the server (13.1) |
| Nearby, same Wi‑Fi or phone hotspot | **Should work.** It is plain Bonjour/mDNS plus TCP with JSON lines; nothing Apple-only on the wire | An Android client; tests on real networks |
| Nearby, no network at all (phone to phone) | **Can't work.** iOS uses Apple's peer-to-peer Wi‑Fi (AWDL) | Nothing to build; offer online or a hotspot |
| Voice chat | Same relay calls and standard WebRTC | An Android client; same sign-in blocker in production |

Only iOS versions speaking protocol 11 can play with a protocol 11 client. 1.5.2 speaks 10 and 1.4.4 speaks 6; 1.5.3 is the first release with 11.

## 2. Architecture

Sources: `StayLow/Multiplayer/NearbyMatch.swift`, `MatchRules.swift`, `RelayClient.swift`, `OnlineMatchmaker.swift`.

- 2 to 4 players. The **captain** (host in the code) is a hub: guests talk only to the captain, who forwards their news.
- Every phone simulates **only its own ball** on a course made from a shared seed. Other balls are "ghosts" with no collision.
- There is no server simulation and no authoritative result. Each phone applies the same rules to the same results and reaches its own verdict.
- The same `NetMsg` messages are used nearby (TCP) and online (relay WebSocket). Only the framing differs.
- A captain may have a mix of TCP and relay links in one team. The code supports it, though the UI hides internet invites once someone joined nearby (`hasNearbyMembers`).

**Game id.** Each app launch makes `myID`: the first 8 characters of an uppercase UUID, e.g. `1A2B3C4D`. It is used in every message and as `member` on the relay. It isn't the public player ID (section 9). Android should produce the same shape: 8 uppercase hex characters.

## 3. Modes and rules

Source: `StayLow/Multiplayer/MatchRules.swift`; tests: `StayLowTests/MatchRulesTests.swift`.

| Wire value | Title | Ends when | Players | `progress` sent |
|---|---|---|---|---|
| `survive` | Survive · Classic | Last one alive | 2–4 | 0 |
| `suddenDeath` | Survive · Sudden Death | Last one alive; bars speed up | 2–4 | 0 |
| `lowGround` | Survive · Low Ground | Last one alive; out after 3 s in the top third | 2–4 | 0 |
| `sprint60` | Sprint · 60 sec | 60 s | 2–4 | 0 |
| `sprint120` | Sprint · 120 sec | 120 s | 2–4 | 0 |
| `rings100` | Sprint · 100 Rings | First to 100 rings | 2–4 | Rings collected |
| `bars100` | Sprint · 100 Bars | First to 100 bars | 2–4 | Bars cleared |
| `score10k` | Sprint · 10K Score | First to 10,000 points | 2–4 | Score |
| `tagDuo` | Tag Team · 2 Players | Both are down or out | exactly 2 | Rings collected |
| `tagTeam` | Tag Team 2v2 | One team is out | exactly 4 | Rings collected |

A new team starts on `survive`.

### Constants

| Rule | Value |
|---|---|
| Deaths count as the same time | Less than 0.5 s apart, then score decides |
| Race finishes count as the same time | Less than 0.05 s apart, then progress, then score |
| Win reward | 3 gems, only if the winner cleared at least 15 bars |
| Sudden Death | Rise speed × (1 + 0.15 × floor(elapsed / 10)); no cap on this factor |
| Low Ground | `ballY < playHeight / 3` for 3 s **in a row**; leaving the zone resets the timer |
| "Reconnecting…" | A link silent for more than 2 s |
| Player is dropped | A link silent for more than 5 s |
| Own forfeit | In the background for more than 5 s, checked on return |
| Start countdown | 3 s |
| Revive countdown | 3 s |

### Who wins: one player against another

Check in this order (`MatchRules.outcome`):

1. Only one forfeited: that one loses. Both: draw.
2. Both have score 0: draw.
3. Only one has `finished = true`: that one wins.
4. Then by mode:
   - Survive modes: if `|elapsed|` differs by 0.5 s or more, the longer run wins; else the higher score; equal is a draw.
   - `sprint60`, `sprint120`: the higher score; equal is a draw.
   - Races: if both finished and the times differ by 0.05 s or more, the **shorter** time wins. Else more progress, else the higher score, else a draw.

Against several players: any loss means lose; otherwise any draw means draw; otherwise win. Place = 1 + the number of opponents who beat you.

`finished` is set in two cases: this player reached the race target, or is the last one standing. So the last player in always wins a versus match, even a Sprint, whatever the scores. The match ends for them immediately instead of letting them play on (`endIfLastStanding`). This doesn't apply to `tagDuo`, nor to a race someone already finished.

### Tag Team

- Teams by place in the player list (captain first): places 1 and 3 against 2 and 4. In `tagDuo` both are team 0.
- Points × 1.2, rounded, while both partners are playing. Applied after the 2× doubling, to each award.
- **Down:** a player who dies while the partner is playing is down, not out. The partner must collect rings: 10 for that player's first rescue, then 50, 100, and 200 for every later one.
- There is no time limit. If the partner goes down, dies or leaves first, the downed player is out.
- **The downed phone decides.** It keeps the partner's `progress` from the moment it went down, and computes `got = clamp(partner.progress − start, 0, need)` from each `ball` message. It sends `rescueProgress` on change and `revived` when full.
- Rescuer's gems per revive in the match: 1, 2, then 5 for every later one. Given at once.
- Team gems for each partner: `min(5, floor(team score / 5000))`. Team score is the sum of both scores.
- Magnet and Slowdown pickups are shared: the partner gets the same effect for half the time (5 s). The receiver caps it at 10 s and keeps the longer of the current and new time.
- `tagTeam` result, in order: nobody scored = draw; a fully forfeited team loses; the team whose last player lasted longer wins (0.5 s window); then the higher team score. `tagDuo` always ends as a draw, shown as a joint result.

### Burst attacks

A full Burst sends one random attack to the highest-scoring living rival (never a teammate; in `tagDuo` there is none).

| Wire value | Effect after a 1.5 s warning |
|---|---|
| `speedSpike` | Rise speed × 1.5 for 3 s |
| `sawCreep` | The saw rises 70 points for 3 s, moving at 140 points per second both ways |
| `coldBars` | The next 3 bars below the ball that still have rings lose them |

A new attack replaces one still in its warning.

### What is different from an Arcade run

Source: `StayLow/Game/GameScene.swift`.

- No pause, gem or ring resume, Auto Burst, head start or gentle start. Looks (burst, landing and bar styles) still apply.
- Rings are banked and missions count. No local or Game Center scores.
- **Ring Doubler and Gem Doubler still work** in a match: they change what is banked, not match progress.
- Rise speed, in this order: `base = min(400, 70 + 1.8 × elapsed)`; with Slowdown `max(min(70, base), base − 100)`; × 2 while 2× is active; × Sudden Death factor; × 1.5 during a speed spike.
- `elapsed` is **simulated** time: each frame adds `min(0.033, real dt)`. The countdown uses the same clamp. A phone running below 30 fps falls behind real time. Android must clamp the same way, and must hold 30 fps or better to stay level with others.

## 4. The shared course

Sources: `StayLow/Game/Course.swift`, `GameScene.swift` (`makeBar`, `addBar`, `ensureBars`, `resetGame`), `StayLowTests/CourseTests.swift`.

### 4.1 Random numbers

All arithmetic is on **unsigned 64-bit integers that wrap**. Shifts are logical (`ushr` in Kotlin, or use `ULong`).

```text
next():
  state += 0x9E3779B97F4A7C15
  z = state
  z = (z xor (z >>> 30)) * 0xBF58476D1CE5E9B9
  z = (z xor (z >>> 27)) * 0x94D049BB133111EB
  return z xor (z >>> 31)

unit():  (next() >>> 11) as Double * 2^-53        // 0 <= unit < 1
```

> **Do not use a library SplitMix64.** The first multiplier here is `BF58476D1CE5E9B9`; the published algorithm uses `BF58476D1CE4E5B9`. The app's own constant is now part of the protocol and is locked by `testKnownValueIsStableAcrossBuilds`. A standard implementation gives a completely different course.

For each bar, start a fresh generator:

```text
seed_bar = matchSeed xor (barIndex * 0xD6E8FEB86659FD93)     // wrapping
rolls in this exact order:
  width, x, gap, rings, gem, magnet, slowdown, hurdle, side
```

`hurdle` and `side` are used only by map levels. The captain draws `matchSeed` uniformly from `0 ..< 2^53`.

### 4.2 Test vectors (verified in Swift; the generator and bar 0 of seed 42 also in Python)

`next()` from raw state 0, first five values:

```text
D5A9A2938991EEBA  4B9907044087A973  C2F4573440A956C0  047955C0865FB7A9  C84967D853295E47
```

Raw state 123456789, first three: `247DCB85745ED185`, `914CC6855AB94B3A`, `FB0BBF882EB733E4`.

Bar rolls, printed as shortest round-trip doubles. Compare for exact equality.

| Seed | Bar | width | x | gap | rings |
|---|---|---|---|---|---|
| 42 | 0 | 0.7761339919040373 | 0.2514506762507357 | 0.6348936457255714 | 0.5035798964187282 |
| 42 | 1 | 0.00780128340815589 | 0.8774611244178019 | 0.8794356332153948 | 0.6762060995609632 |
| 42 | 10 | 0.975585341850292 | 0.9444568392519839 | 0.03351821086404261 | 0.18433639298649185 |
| 42 | 30 | 0.8839816755521627 | 0.4932518821425239 | 0.4850753154061034 | 0.5528692535109082 |
| 42 | 103 | 0.911765083182387 | 0.24068536538969065 | 0.6618619989166925 | 0.24488261200608286 |
| 9007199254740991 | 0 | 0.9173069947092218 | 0.2388252774021613 | 0.7278453945264615 | 0.6403867605470683 |
| 9007199254740991 | 103 | 0.9974534090641096 | 0.995186947227956 | 0.9038538213293953 | 0.4615091071976546 |

| Seed | Bar | gem | magnet | slowdown | hurdle | side |
|---|---|---|---|---|---|---|
| 42 | 0 | 0.9808301507809056 | 0.9143491541121022 | 0.3719251184406246 | 0.6705167158986332 | 0.5851550547910132 |
| 42 | 10 | 0.0487230236396512 | 0.7629785697083051 | 0.07512117561682397 | 0.9728064722617866 | 0.5046310142976543 |
| 42 | 103 | 0.5381722904308581 | 0.6774486022980963 | 0.5552946754896718 | 0.9095241577543577 | 0.7251245881649655 |
| 9007199254740991 | 103 | 0.0774285937257786 | 0.8332453135647099 | 0.2761542022047532 | 0.4940499454658851 | 0.10565743858928134 |

### 4.3 From rolls to bars

Units are **game points**: on iPhone, one point; on iPad, the scaled point described in `GameLayout.swift`. `W` is the field width and `H` the full scene height in those units. `playHeight = H − bottomInset`, where the inset is the thumb strip plus the bottom safe area, or 0 without a strip. `y` grows downward from the top of the screen; a bar's `y` is its top edge.

`lerp(a, b, r) = a + r × (b − a)`.

| Thing | Rule |
|---|---|
| Start bar | Index −1, not from the seed. `y = startY = min(playHeight − 110, playHeight × 0.75)`, width 200, centred, no rings |
| Bars 0–9 | `y = startY + 78 × (index + 1)`; width `lerp(100, 190, width)` |
| Bars 10 and up | `d = clamp((index − 10) / 93, 0, 1)`; width `lerp(110 − 25d, 200 − 40d, width)` |
| Position, all bars | `x = lerp(20, max(21, W − w − 20), roll.x)` |
| Spacing, bars 0–10 | 78 |
| Spacing below bar 10 and later | `78 + lerp(−6, 10, gap of the upper bar)`, raised to at least 78 (see below) |
| Rings | Roll < 0.10: 0; < 0.32: 1; < 0.60: 2; < 0.82: 3; else 4 if the bar is at least 120 wide, else 3 |

**The gap has a catch.** Bars are made while `nextBarY < H + 200`. After that loop, `nextBarY = max(nextBarY, lowest bar + 78)`. In steady play one bar is made per frame, so a negative gap roll is always lifted to 78. If one call makes several bars (this happens after a Burst), the gaps between them are not lifted and can be as small as 72. Port the loop and the `max` exactly, rather than a closed formula.

Worked example, seed 42 on a field 390 wide, in steady play. Depth is measured from the start bar. These geometry values come from a Python copy of the rules above, not from the running game, so compare them within 0.001:

| Bar | Depth | Width | x | Rings |
|---|---|---|---|---|
| 0 | 78 | 169.8521 | 65.2983 | 2 |
| 1 | 156 | 100.7021 | 238.7492 | 3 |
| 9 | 780 | 170.9089 | 84.3050 | 2 |
| 10 | 858 | 197.8027 | 163.7438 | 1 |
| 11 | 936 | 177.3405 | 102.3095 | 2 |
| 12 | 1020.8755 | 188.7261 | 45.4524 | 3 |

Ring counts are before a gem or magnet removes rings it covers.

### 4.4 What must match, and what doesn't

| Must be identical | Why |
|---|---|
| Seed handling and all rolls, bit for bit | Otherwise phones play different courses |
| Bar index numbering | `ball.bar` refers to it |
| Bar width, ring count, spacing rules | Fair races |
| Rise speed, points, time clamp | Scores and survival times are compared directly |

Differences that exist by design:

- **Screen width.** Bars have the same width in points everywhere; only the free space beside them is scaled. A wider field means longer horizontal travel. Android should use a field close to iPhone's (390 points wide is the design width) and scale, not a raw dp width on tablets.
- **Screen height.** The shape of the field changes how much a player sees, and where the top third and lower half begin.
- **Pickups are not guaranteed to match.** The rolls match, but gem, magnet and slowdown spawns also depend on each phone's own state: level (magnet from 5, slowdown from 10), whether one is already on screen or active, and the 30 s slowdown wait. Every second level-up also puts a magnet on the lowest bar. Two iPhones differ in the same way.
- **Burst moves a phone ahead.** It removes all bars, but the course index keeps counting, so that phone's next bars have higher indices than others see at that time. The bar a Burst seats the ball on has no course index.
- **Rounding.** Positions use 64-bit floats. Because nothing is simulated in lockstep, small differences in the last digits are harmless. Use `Double` for the simulation anyway; `Float` would drift over long runs.

## 5. Messages

Source: `NetMsg` in `StayLow/Multiplayer/MatchRules.swift`. UTF-8 JSON.

### 5.1 Shape

Swift encodes an enum case as an object with **exactly one key**, the case name. Unnamed values use the key `_0`. A case with no values is an empty object. The samples below are real encoder output; key order is not fixed.

```json
{"hello":{"id":"5E6F7A8B","name":"Bo","appVersion":"1.5.3","protocolVersion":11}}
{"refused":{"_0":"That game is full."}}
{"invite":{"hostID":"1A2B3C4D","hostName":"Ana","mode":"survive"}}
{"decline":{}}
{"lobby":{"mode":"sprint60","players":[{"id":"1A2B3C4D","name":"Ana"},{"id":"5E6F7A8B","name":"Bo"}],"ready":["5E6F7A8B"]}}
{"addPlayer":{"from":"5E6F7A8B","playerID":"9C0D1E2F"}}
{"ready":{"from":"5E6F7A8B","isReady":true}}
{"start":{"seed":9007199254740991,"mode":"survive","startInMs":3000,"players":[{"id":"1A2B3C4D","name":"Ana"},{"id":"5E6F7A8B","name":"Bo"}]}}
{"ball":{"from":"1A2B3C4D","t":12.5,"x":0.25,"y":-12.1,"bar":7,"score":1200,"level":3,"progress":42,"sx":0.5,"sy":0.7}}
{"died":{"from":"5E6F7A8B","result":{"score":4000,"elapsed":33.3,"atBottom":false,"forfeit":false,"progress":42,"finished":false}}}
{"down":{"from":"1A2B3C4D","need":10,"deadline":0}}
{"rescueProgress":{"from":"1A2B3C4D","got":4}}
{"revived":{"from":"1A2B3C4D"}}
{"assist":{"from":"1A2B3C4D","to":"5E6F7A8B","assist":"magnet","seconds":5}}
{"attack":{"from":"1A2B3C4D","to":"5E6F7A8B","attack":"sawCreep"}}
{"rematch":{"from":"5E6F7A8B"}}
{"left":{"_0":"1A2B3C4D"}}
{"ping":{"_0":1234.5}}
{"pong":{"_0":1234.5}}
```

### 5.2 Fields and direction

| Message | From → to | Notes |
|---|---|---|
| `hello` | Guest → captain | First message. `appVersion` is ignored; `protocolVersion` must be equal |
| `refused` | Captain → guest | Text shown to the player. **If it contains the word `version`, iOS shows its "different versions" screen**, so keep that word only for that reason |
| `invite`, `decline` | Captain → nearby player, and back | Nearby only. iOS ignores `invite` on a relay link |
| `lobby` | Captain → guests | The full state, resent on every change. `ready` holds ids |
| `addPlayer` | Guest → captain | "Please ask this nearby player" |
| `ready` | Guest → captain | |
| `start` | Captain → guests | `players` is final: its order sets colours and teams |
| `ball` | Everyone | See 5.4 |
| `died` | Everyone | The run is over, for any reason, including time up |
| `down`, `rescueProgress`, `revived` | Downed player → everyone | iOS always sends `deadline: 0` and ignores it on receipt |
| `assist`, `attack` | One player → another, through the captain | Act only when `to` is you |
| `rematch` | Everyone | "I'm ready for another" |
| `left` | Everyone | From the captain with its own id, the game is over |
| `ping`, `pong` | Each link | Echo the number unchanged; it is the sender's own clock |

The captain forwards `ball`, `died`, `rematch`, `down`, `rescueProgress` and `revived` to all other guests, then handles them. It sends `attack` and `assist` only to the target. Everything else stays on its link. `from` is trusted and not checked against the connection.

### 5.3 Encoding rules for Kotlin (verified against the Swift decoder)

| Input | iOS result |
|---|---|
| Unknown extra field inside a case | Accepted |
| `"bar": null`, or `bar` left out | Both accepted |
| `sx`/`sy` left out | Accepted |
| Integer field sent as `1.0` | Accepted |
| Extra top-level key iOS doesn't know, beside a valid case | Accepted |
| **Any missing non-optional field**, even one with a default in Swift (`forfeit`, `progress`, `finished`) | **Message rejected** |
| `"decline"` or `{"decline":null}` | Rejected; must be `{"decline":{}}` |
| `{"ping":5}` | Rejected; must be `{"ping":{"_0":5}}` |
| Two known cases in one object | Rejected |
| Unknown case, or unknown `mode` value | Rejected |

A rejected message is dropped without an error or a disconnect.

For kotlinx.serialization this means:

- Write a custom serializer for the one-key wrapper. The default polymorphic `type` field doesn't fit.
- Set `encodeDefaults = true`; otherwise `forfeit: false` disappears and iOS drops every `died`.
- Set `ignoreUnknownKeys = true`. Treat missing optionals as null.
- Never send `NaN` or infinity.
- Send `seed` as a whole number below 2^53. Read it as `ULong` or `Long`, not `Double`.
- Swift escapes `/` as `\/`. Any JSON parser handles it.
- Never put a raw newline in a line; JSON escaping takes care of names.

### 5.4 The `ball` message

Sent at most every 1/15 s, only while this player's run is on (not in the countdown, down or out).

| Field | Meaning |
|---|---|
| `t` | Sender's `elapsed`. iOS ignores it on receipt |
| `bar` | The bar being ridden if it has a course index, else the nearest course bar at or below the ball. −1 is the start bar |
| `x`, `y` with `bar` | `x = (ballX − bar.x) / bar.w`; `y = ballY − bar.y`, in points. A ball resting on a bar has `y = −12.1` |
| `x`, `y` without `bar` | `x = (ballX − 20) / (W − 40)`; `y = ballY + courseScroll − courseStartY` |
| `sx`, `sy` | The ball on the sender's screen: `(ballX − 20) / (W − 40)` and `ballY / playHeight` |
| `score`, `level`, `progress` | Shown in the match HUD. `progress` also drives rescues |

`courseScroll` is how far the course has risen since the start; `courseStartY` is `startY`.

**Drawing a ghost** (`receiveGhost`, `updateGhosts`). The same as `GhostTrack.swift` and `evenOut` in `GameScene.swift` on iPhone:

1. Place it on this phone's copy of the named bar. After a Burst that bar may not be here: a ball sitting on one then sits on the bar about as high on this screen. Otherwise it isn't drawn.
2. Between two bars, go bit by bit from one screen's position to the other's (`Ghosts.kt`), as screens of different widths have their bars a little apart.
3. Play it back by the sender's clock, 0.1–0.4 s behind depending on the connection, moving only as a ball can: along its bar, over the edge, then down (`GhostTrack.kt`). When that isn't possible it goes out of sight for a moment, never flying or passing through a bar.

Ghost colours by place in `players` (`BallStyle.playerColors`): pink (1.0, 0.30, 0.66), blue (0.16, 0.42, 0.98), purple (0.58, 0.26, 0.92), cyan (0.0, 0.76, 0.86). Your own ball is always orange.

## 6. Match flow

Source: `NearbyMatch.swift`.

```text
idle → discovering → (setup) → hostLobby ─────────────→ playing → results
                   └→ joining → guestLobby ───────────→ playing → results
results → playing (rematch)        any → discovering / idle (leave)
```

### 6.1 Joining

1. The guest connects. Nearby: TCP is ready. Online: the relay's `welcome` arrived.
2. The guest sends `hello`, then one `ping` for a first round-trip time.
3. The captain checks, in order: same protocol, still in the lobby, fewer than 4 members. The refusal texts are "That phone has a different version of Stay Low.", "That game has already started." and "That game is full."
4. Accepted: the captain adds the player at the end of the list and broadcasts `lobby`. Players who were asked by the captain or came with a code are ready at once; players who tapped a game in the nearby list are not.
5. On the first `lobby` the guest enters the guest lobby. Online it now learns the captain's real id: `players[0].id`.
6. The captain can start when all guests are ready, there are at least 2 players, and Tag Team has exactly 2 or 4. Matches never start on their own.

After a refusal the captain closes the TCP link 1 s later, so the text arrives. On a relay link iOS doesn't kick; the refused guest closes it.

### 6.2 Start

- The captain sends `start` with `startInMs: 3000` and starts its own 3 s countdown.
- A guest counts `max(0.5, startInMs / 1000 − bestRTT / 2)` seconds. `bestRTT` is the lowest ping round trip on that link so far. Online this covers both relay legs.
- No clocks are compared; `elapsed` starts at 0 at each phone's own GO.

### 6.3 During a match

- A 0.25 s heartbeat sends a `ping` each second to every link with a known player, and checks silence. Any received line counts as hearing from them.
- Race: a player who reaches the target sends `died` with `finished: true`. The others end their runs when it arrives.
- A player who dies keeps receiving and may watch the others over a course that keeps rising at the plain pace.
- Each phone shows results once it has a result for itself and every opponent.
- iOS doesn't pause a match when the app loses focus. Android must keep the same rule: no pause, clear the held input, forfeit after more than 5 s in the background.

### 6.4 Leaving and dropped connections

| Event | What happens |
|---|---|
| Guest leaves or is silent for 5 s | The captain drops it and broadcasts `left(id)`. If mid-run, everyone gives it a forfeit result: last known score, `elapsed: 0` |
| Captain gone, 2-player match | The guest wins by forfeit |
| Captain gone, 3 or 4 players, mid-match | Match cancelled on all guests: no winner and no win gems |
| Captain gone in the lobby | Guests go back with "The host left the game." |
| Someone leaves in the results | Marked as gone; a rematch goes on with the rest if the mode still has enough players |

**There is no mid-match reconnection.** "Reconnecting…" only means the link has been quiet for 2 s. A closed TCP link or relay socket counts as leaving at once, without the 5 s wait. On Android, a switch between Wi‑Fi and mobile data will therefore end the player's match, as on iOS.

The one retry: a captain waiting in the lobby whose relay socket drops reopens the same room after 1 s. Guests who were in it must join again.

### 6.5 Rematch

- Each guest sends `rematch` from the results, or earlier once out of the run. The captain taps Start Game, which counts as its own.
- When everyone still there wants one, the captain sends a new `start` with a new seed and only those players, in the same order.
- The captain may change the mode in the results; it broadcasts `lobby`.
- New players can't join a team in its results. The captain must open a new lobby.

## 7. Play nearby

Source: `NearbyMatch.swift` ("Network" section), `StayLow/Info.plist`. It uses Network.framework, **not** MultipeerConnectivity.

| | |
|---|---|
| Service type | `_staylow._tcp`, default domain |
| Service name | The player's display name. mDNS may rename duplicates, e.g. "Ana (2)" |
| Port | Chosen by the system; found by resolving the service |
| Transport | Plain TCP, no TLS, `TCP_NODELAY` on |
| Framing | One JSON message per line, ended by `\n` (0x0A) |

TXT record:

| Key | Value |
|---|---|
| `id` | The game id. Entries without it, or with your own id, are ignored |
| `s` | `setup`, `open` (hosting), `in` (in someone's lobby), `play`, `home` (on the menus). Absent while looking at the list |
| `m` | With `open`: the mode's wire value |
| `n` | With `open`: player count, as text |
| `h` | With `in`: the captain's id |

Two ways in:

- **Join a listed game:** the guest connects to the captain and sends `hello`.
- **Ask to join:** the captain connects to the player and sends `invite`. The player answers on that same connection with `hello` or `decline`. No answer in 30 s closes it.

A listener accepts connections only when hosting an open lobby, or when free (list or menus) with no other invite waiting. Otherwise it closes them. iOS shows itself on the menus only if the player has opened Play Nearby before.

### Android notes

Built with JmDNS instead of `NsdManager`, for reliable TXT updates on every Android version, and a multicast lock while looking. The app targets SDK 36, so it doesn't need `ACCESS_LOCAL_NETWORK` yet. The notes below are from before it was built.

- `NsdManager` can register, browse and resolve this service. Use plain sockets for TCP. Listen on both IPv4 and IPv6 and try every resolved address.
- Android's documentation says apps targeting Android 17 (SDK 37) or later need the `ACCESS_LOCAL_NETWORK` runtime permission for local traffic, NSD included. There is a permission-free system picker, but it doesn't suit a live list of games. Below SDK 37, `INTERNET` is enough.
- On older Android versions NSD is known to be uneven, with TXT records and service updates especially. Test real devices at the minimum SDK. If updating the TXT record isn't available, unregister and register again; expect a short flicker in others' lists.
- iOS shows the Wi‑Fi name as a label, using the location permission. Skip this on Android: it needs location too, and nothing depends on it.
- Networks that isolate clients (cafés, hotels, schools) block this on any phone. The online path is the fallback.
- iPhone hotspot with Android joined, and the reverse, are both worth testing early; neither has been tried.
- Traffic is unencrypted and unauthenticated on the local network. This is a property of the current protocol.

## 8. Relay: sign-in and rooms

Sources: `Server/relay/src/index.ts`, `room.ts`, `token.ts`, `playerKey.ts`; `StayLow/Multiplayer/PlayerIdentity.swift`, `RelayClient.swift`. Cloudflare Worker with Durable Objects and D1.

| Environment | Base URL | Used by | Dev sign-in |
|---|---|---|---|
| Production | `https://relay.mujassir.com` | iOS Release builds | Off (403) |
| Staging | `https://relay-staging.mujassir.com` | iOS Debug builds | On |
| Local | `http://localhost:8787` (`wrangler dev`) | Launch argument | On |

The two have separate databases and token secrets. A Release iPhone and a staging Android build can never meet.

### 8.1 HTTP calls for sign-in

| Call | Body | 200 answer |
|---|---|---|
| `GET /health` | | `{"ok":true}` |
| `GET /v1/challenge` | | `{"challenge":"c1.<issued>.<random>.<mac>"}` |
| `POST /v1/player` | `{keyId, attestation, challenge}` | `{playerId, token, expiresAt}` |
| `POST /v1/token` | `{keyId, assertion, challenge}` | same |
| `POST /v1/player/dev` | `{deviceId}`, 1–100 characters | same |

- Challenges are signed, valid for 300 s and **not** single-use on their own.
- Tokens are `t1.<base64url JSON>.<base64url HMAC-SHA256>`, valid for 30 days. `expiresAt` is in Unix seconds. Treat the token as opaque.
- Send it as `Authorization: Bearer <token>`. WebSocket calls also accept `?token=`; don't use that on Android, since OkHttp can set headers and URLs end up in logs.
- iOS renews when under 1 hour is left, or once after a 401. HTTP timeout: 10 s.
- `playerId` here is the relay's private id (`pid`). Never show it or send it to others.

Android can use the dev sign-in on staging today: a random UUID kept on the device. It gives `pid = "dev-" + base64url(first 9 bytes of SHA-256(deviceId))`.

### 8.2 What App Attest does now

Android can't produce these values. They are listed because the replacement must give the same guarantees.

1. First launch online: the app makes an App Attest key. `clientDataHash = SHA-256(challenge as UTF-8)`. It posts `keyId` (base64 of 32 bytes: SHA-256 of the public key) and the CBOR attestation.
2. The server checks the certificate chain to Apple's root, the nonce `SHA-256(authData ‖ clientDataHash)`, the key id, SHA-256 of the app id, counter 0, the environment and the credential id.
3. It stores the public key (SPKI), counter and a new random 12-byte `pid` in a Durable Object named by the key id.
4. Renewal: an assertion with a DER ECDSA P-256 signature over SHA-256 of the nonce. The counter must go up, which stops replays.

So the server knows: genuine Apple device, unmodified app, a hardware key that can't be copied, and one stable `pid` per key. Answers: 409 for a key registered twice, 404 for an unknown key, 401 for the rest.

### 8.3 Opening a room

`GET /v1/rooms/<CODE>?role=host|guest&member=<game id>`, upgraded to WebSocket, with the bearer token.

- Codes match `^[ABCDEFGHJKMNPQRSTUVWXYZ]{3}[2-9]{3}$`: 3 letters without I, L, O, then 3 digits 2–9. Shown as `UYU-234`. The captain's app picks the code.
- `member` matches `^[A-Za-z0-9_-]{1,64}$`.
- Errors before the upgrade: 400 bad code, role or member; 401 "sign in again"; 426 not a WebSocket.
- The player needs a **profile** (section 9) and must not be banned. This is checked after the upgrade.

### 8.4 Frames

Text frames only; one `NetMsg` per frame, **without** the newline. Frames starting with `!` are relay events.

| Sender | Frame | Effect |
|---|---|---|
| Guest | `<json>` | Captain gets `<peer> <json>` |
| Captain | `<peer> <json>` | That guest gets `<json>` |
| Captain | `* <json>` | Every guest gets it. iOS sends per guest instead |
| Captain | `!{"t":"kick","peer":"g1a2B"}` | Removes that guest; it sees `hostLeft` |
| Captain | `!{"t":"close"}` | Closes the room. iOS just closes its socket |
| Relay → captain | `!{"t":"hosting","code":"UYU234"}` | The room is open |
| Relay → captain | `!{"t":"join","peer":"g1a2B"}`, `!{"t":"left","peer":"g1a2B"}` | |
| Relay → guest | `!{"t":"welcome","peer":"g1a2B"}` | Now send `hello` |
| Relay → guest | `!{"t":"hostLeft"}` | Then close 4001 |
| Relay → all | `!{"t":"players","players":[{"member":"1A2B3C4D","id":"7KQ4M2XP"}]}` | When someone joins: game id → public player ID |
| Relay → all | `!{"t":"voice","peers":[{"member":"1A2B3C4D","session":"…"}]}` | Who is in voice (section 10) |
| Relay → one | `!{"t":"error","error":"…"}` | Then a close, below |

`peer` is `g` plus 4 base64url characters. Ignore events you don't know.

| Error | Close code | Meaning |
|---|---|---|
| | 4001 | Captain left, or you were removed |
| | 4002 | Replaced by a newer socket of the same captain |
| `noProfile`, `suspended`, `unavailable` | 4003 | No profile; banned; someone in the room blocked you or you them |
| `notFound` | 4004 | No captain in that room |
| `taken` | 4009 | Another player hosts this code. For a fresh code, iOS picks another and retries |
| | 4013 | Frame over 8,192 characters |
| `full` | 4029 | Already 3 guests |

Behaviour to rely on:

- The same captain opening the code again gets a fresh room; old guests are let go.
- The relay stores no match state, sends no history, and has no message rate limit.
- A guest silently dropped by the captain's 5 s rule stays connected to the relay, but hears nothing and then drops the captain by the same rule.
- Dead-connection detection is the app's own `ping`. A WebSocket-level ping in OkHttp is optional; keep the app-level one either way.

### 8.5 Quick Match (not used by the app)

`GET /v1/match?mode=<mode>&v=<protocol>` as a WebSocket still exists on the relay (`matchmaker.ts`). It was removed from the iOS app, so Android shouldn't show it either. Events: `waiting` (`count`), `matched` (`code`, `role`, `size`) and `timeout`. A full group starts at once, a smaller one after 8 s, and it gives up at 45 s. Queues are separated by mode and protocol version. Blocks aren't applied there yet.

## 9. Profiles, friends and safety

Sources: `Server/relay/src/profiles.ts`, `safety.ts`, `names.ts`; `StayLow/Multiplayer/PlayerProfile.swift`, `PlayerName.swift`.

A profile has a public **player ID**: 6 characters from `ABCDEFGHJKMNPQRSTUVWXYZ23456789`, shown as `7KQ-M2X`. Older players have 8, shown as `7KQ4-M2XP`; accept both. Accept input in any case, with dashes or spaces. Names can repeat; IDs can't.

**The profile secret.** The app makes 32 random bytes as base64url without padding (43 characters) and saves it before the first call. The server stores only its SHA-256. The same secret brings the profile back after a reinstall or on a new phone. On iOS it lives in the Keychain and moves with a device transfer. Several devices may share one profile.

iOS sends nothing until the player agrees on the "Make a Profile" page. Keep that on Android.

All calls need the bearer token. Bodies are JSON up to 32 KB. Errors are `{"error":"<text>"}`; the profile ones are mostly written for players to read.

| Call | Body | 200 answer |
|---|---|---|
| `POST /v1/profile` | `{secret, name?, findable?, avatar?, gender?}` | `{id, name, findable, avatar, gender, nameRefused?}` |
| `DELETE /v1/profile` | | `{}` |
| `POST /v1/players/search` | `{query}` | `{players:[{id, name, avatar, relation}]}` |
| `GET /v1/friends` | | `{friends:[{id, name, avatar, gender, nickname, pinned, state}]}` |
| `POST /v1/friends/<ID>` | | `{state}`: sends a request, or accepts theirs |
| `PATCH /v1/friends/<ID>` | `{nickname?, pinned?}` | `{}`; private to us; `""` clears the nickname |
| `DELETE /v1/friends/<ID>` | | `{}`: removes, declines or withdraws |
| `GET /v1/recent` | | `{players:[{id, name, avatar, relation, played}]}`; `played` in ms |
| `GET /v1/blocks` | | `{players:[{id, name, avatar}]}` |
| `POST`, `DELETE /v1/blocks/<ID>` | | `{}` |
| `POST /v1/reports/<ID>` | `{reason}`: `name`, `voice`, `cheating`, `other` | `{}` |

`relation` and `state` are `none`, `friends`, `sent` or `received`.

Details that affect the client:

- `GET /v1/invites` (invites and requests, in `Server/relay/README.md`): ask every second on Arcade, Multiplayer, Friends and with a team, every 2 on other menus, every 5 in a run. Every 5 everywhere after `slow: true` or no answer, and every 30 with the live line open (`inviteWait`).
- `GET /v1/inbox` (WebSocket): the live line. It is open while the app is on screen and there is a profile, and the relay sends the invites and requests whenever they change (`InviteLine`).
- `POST /v1/profile` creates, recovers or updates; it is safe to repeat. An offensive name isn't an error: the old name (or "Player") stays and `nameRefused: true` comes back.
- New profiles are not findable by name unless `findable: true` is sent. The ID always finds them.
- `avatar`: `""` clears it. At most 20 letters, a to z. Values: the IDs of `Avatar` in `Players.kt`, the same as `PlayerAvatar` on iPhone. Show the first letter of the name for one you don't know.
- `gender` (`male`, `female`, or `""`) exists on the server and is shown to friends only. **The iOS app neither sends nor shows it.**
- Search by name needs at least 2 characters and matches the start of the name, ignoring case and accents.
- Blocking ends a friendship, hides both players from each other's search and recent list, and keeps them out of the same room. On iOS, a captain who blocks a member also kicks them; a guest who blocks leaves.
- Reports are allowed only about friends, requests or people met in a room.
- Names are cut to 24 characters. iOS also checks every name it receives and shows "Player" for offensive ones. Port the word lists from `names.ts` and `PlayerName.swift`, and keep all copies the same.

### Limits and status codes

| Limit | Value | Over the limit |
|---|---|---|
| Friends | 200 | 409 |
| Requests waiting | 50 | 409 |
| Search results | 20 | Cut off |
| Searches | 30 per minute | 429 |
| Friend requests | 20 per minute | 429 |
| Blocks | 500 | 409 |
| Reports | 10 different players a day; one per player per day, the last one counts | 429 |
| Recent list | 30 players, 30 days | Cut off |
| Reports kept | 90 days | Deleted daily |

| Status | Meaning |
|---|---|
| 400 | Bad body, ID, reason, or yourself |
| 401 | Token missing, expired or invalid: sign in once and retry |
| 403 | Banned; or a report about someone you never met |
| 404 | No profile yet, no such player (the same answer when they blocked you), or not friends |
| 409 | A list is full, or the request was withdrawn |
| 429 | Too many calls |
| 500 | Server problem |

**Bans** are set by hand in the database, per `pid`. They cover every device with the same profile and survive deleting it. A banned player can still delete their profile.

### Database (D1)

Source: `Server/relay/migrations/0001`–`0004`. Times are Unix milliseconds.

| Table | Columns | Key |
|---|---|---|
| `profiles` | `id`, `name`, `name_key` (folded), `findable`, `secret_hash` (unique), `created`, `avatar`, `gender` | `id` |
| `devices` | `pid`, `profile` | `pid` |
| `friends` | `profile`, `friend`, `state`, `nickname`, `pinned`, `since` | (`profile`, `friend`); two rows per pair |
| `recent` | `pid`, `other`, `played` | (`pid`, `other`); two rows per pair |
| `blocks` | `profile`, `blocked`, `since` | (`profile`, `blocked`) |
| `reports` | `reporter`, `reported`, `day`, `reason`, `reported_name`, `created` | (`reporter`, `reported`, `day`) |
| `bans` | `pid`, `since` | `pid` |

Nothing in this schema is specific to iOS. App Attest keys are kept in the `PlayerKey` Durable Object, not here.

## 10. Voice chat

Sources: `StayLow/Multiplayer/VoiceChat.swift`, `Server/relay/src/sfu.ts`, `index.ts` (`handleVoice`). Cloudflare Realtime SFU; the relay makes the SFU calls, so the app never sees its secret. Online rooms only.

Each player has one PeerConnection: it sends one microphone track and receives the others'. Settings: STUN `stun:stun.cloudflare.com:3478`, unified plan, max-bundle, no TURN. Candidates go inside the SDP, not separately.

All calls: `POST /v1/rooms/<CODE>/voice/<action>` with the bearer token, 15 s timeout.

| Action | Body | 200 answer |
|---|---|---|
| `publish` | `{offer: "<sdp>", mid: "0", member: "<game id>"}` | `{session, answer: "<sdp>"}` |
| `subscribe` | `{session, publishers: ["<session>", …]}`, 1–8 | `{offer?: "<sdp>", tracks: [{session, mid}]}` |
| `answer` | `{session, answer: "<sdp>"}` | `{}` |
| `leave` | `{}` | `{}` |

SDP values are plain strings, up to 24 KB. Errors: 400 bad request or the SFU refused it; 401; 403 not in this room or not your session; 502 SFU problem; 503 voice is off.

Flow:

1. Start once you're in the room and the team has a second member. Voice is **on by default**. Once per stay in a room: joining the same room again counts as new. In the background, wait until the player is back.
2. Ask for the microphone. If refused, still connect, muted, and only listen.
3. Add a send-only audio transceiver, set the local offer, and wait for ICE gathering, at most 1.5 s. Send `publish` and apply the answer.
4. On each `voice` event, `subscribe` to sessions you don't hear yet, leaving out your own. If an `offer` comes back, apply it, answer, wait for candidates again, and send `answer`. Run one such exchange at a time.
5. A publisher missing from `tracks` isn't ready yet. Retry after 0.5 s × attempts, at most 5 s apart, while they're in voice.
6. When connecting fails, the connection is lost, an exchange breaks after its `offer`, or `subscribe` answers 403: close and connect anew after 1, 2, 4, 8, then 15 s. Give up after 8 failures in a row, or at once on a 503.
7. Leaving the room leaves voice.

Muting disables the local track. "Stop hearing" a player disables their receiving track on this phone only. Voice volume is 0–2 (default 1). While someone talks, music is lowered: check levels every 0.2 s, `inbound-rtp` `audioLevel` above 0.02 × volume, held for 0.9 s.

### Android notes

Built with `io.github.webrtc-sdk:android`, in `WebRtcVoice.kt`. It hasn't carried real sound yet. The notes below are from before it was built.

- Needs a prebuilt WebRTC library. Google no longer publishes one for Android, so pick a maintained build and check its licence, ABI sizes and 16 KB page support before choosing. iOS uses WebRTC 159.
- Permissions: `RECORD_AUDIO` at runtime, `MODIFY_AUDIO_SETTINGS`, and Bluetooth routing permission where the audio API needs it. Ask when voice starts, with a short reason, not at launch.
- Use communication audio mode with echo cancellation, speaker by default, and headsets when connected. Restore the normal mode when voice ends. Check that game music still plays at a good quality, since communication mode can change routing and volume.
- iOS doesn't declare background audio. Do the same: no foreground service, and voice ends with the match.
- Google Play's data safety form must declare audio, and voice between strangers brings user-generated-content duties: report and block already exist.

## 11. Codes, invite links and App Links

Sources: `OnlineMatchmaker.swift`, `StayLowTests/InviteCodeTests.swift`, the live site (checked December 22, 2026).

- Link: `https://mujassir.com/staylow/join/?code=UYU-234&from=Alpha%20Team`. `from` is the captain's name, up to 24 characters, optional.
- Custom scheme: `staylow://join?code=UYU-234&from=…`.
- Accept a web link when the host is `mujassir.com` and the path starts with `/staylow/join`. Clean the code: upper case, drop everything outside the alphabet, keep 6 characters, then validate. Ignore the link if invalid.
- A valid link opens Multiplayer with a Join card; it doesn't join by itself. Joining then marks the player ready.
- Each phone remembers the last 20 codes it hosted. Opening your own link makes you captain again with that code.
- Shared text: `Race me in Stay Low! Tap to join my game: <link>`, a blank line, then `Or open Multiplayer, tap Enter Code and type UYU-234`.

For Android App Links (proposal):

- `https://mujassir.com/.well-known/assetlinks.json` returns **404 today**. It must list the Android package name and the SHA-256 fingerprint of the **Play App Signing** certificate, plus debug and upload certificates if links should open test builds. It must be served as JSON at that exact address.
- Add a verified intent filter for host `mujassir.com`, path prefix `/staylow/join`, and another for `staylow://join`.
- The join page needs a Google Play button for Android visitors. The website isn't in this repository.
- An invite isn't kept through a first install. The player opens the link again or types the code, as on iOS.

## 12. Versions

- `protocolVersion` must match exactly. There is no negotiation or range.
- Any change to the messages, generator, bar rules, speeds or scoring needs a new number **on both platforms**, released together. Players on different numbers can't play each other.
- Unknown cases are dropped silently, so a new message without a version change would fail quietly.
- Proposal: keep the vectors in section 4.2 and the JSON samples in 5.1 as one shared fixture file, tested by iOS, Android and the relay.

## 13. Server changes

13.1 is built as described, in `playIntegrity.ts`, `playerKey.ts` and `index.ts`, but not deployed or tried with Google. 13.2 isn't built. The relay stays compatible with iOS in all of them.

### 13.1 Android sign-in: required for production

**Verified from Google's documentation:** a standard Play Integrity request carries a `requestHash` (up to 500 bytes) which comes back inside the verdict. The server decodes the token at `playintegrity.googleapis.com/v1/<package>:decodeIntegrityToken`, using a service account with the `playintegrity` scope. Verdicts include `appRecognitionVerdict: "PLAY_RECOGNIZED"`, the package name, certificate digests, and `deviceRecognitionVerdict` containing `"MEETS_DEVICE_INTEGRITY"`.

Play Integrity proves the app and device but gives no lasting identity. Something must replace the App Attest key. **Proposed design:**

1. The app makes a non-exportable P-256 signing key in Android Keystore.
2. It gets a challenge from `GET /v1/challenge`.
3. It requests an integrity token with `requestHash = base64url(SHA-256("staylow-register-v1\n" + challenge + "\n" + base64url(SPKI)))`.
4. `POST /v1/player/android` with `{publicKey, integrityToken, challenge, signature}`:
   - `publicKey`: base64 of the X.509 SubjectPublicKeyInfo, which is what `PublicKey.getEncoded()` returns.
   - `signature`: base64 of a `SHA256withECDSA` signature over the UTF-8 bytes `"staylow-register-v1\n" + challenge`. Android gives DER; the server already has a DER-to-raw converter (`der.ts`).
5. The server checks the challenge, signature, `requestHash`, package, certificate digest and both verdicts. It then stores the key under SHA-256 of the SPKI with a new `pid`, and answers `{playerId, token, expiresAt}` like today.
6. Renewal: `POST /v1/token/android` with `{keyId, challenge, signature}`, where the signature covers `"staylow-token-v1\n" + challenge`. Keystore signatures have no counter, so the server must remember used challenges for that key for 5 minutes. Without this, a captured request could be replayed.

Server pieces this touches:

| Piece | Change |
|---|---|
| `index.ts` | Two new routes. The existing ones stay Apple-only |
| `playerKey.ts` | A platform field, and used challenges for Android keys |
| `token.ts` | A new `kind`, e.g. `play` |
| New module | Google access token (signed service-account JWT) with caching, and the decode call |
| `env.ts`, `wrangler.jsonc` | Package name, certificate digests, and the service account key **as a secret** |
| Tests | Bad package, bad hash, unrecognised app, weak device, replay |

To check before building: the daily request quota of the Play project, and how sideloaded and internal-test builds are judged. They may not be `PLAY_RECOGNIZED`, so staging should keep the dev sign-in.

Fallback if Google can't be reached: answer 503 and let the app retry. Don't skip the check.

### 13.2 Other changes

| Change | Needed? |
|---|---|
| Publish `assetlinks.json` and a Google Play button on the join page | Yes, for links |
| Rooms, voice, profiles, database schema | No change needed |
| Log or count sign-ins by platform, to see problems early | Useful |
| Limit messages per socket | Useful for both platforms; there is none today |
| Raise the 8 KB frame limit | Not needed; normal messages are far smaller |

## 14. Android client decisions (proposals)

- **Token and key:** the Keystore key can't be copied. Store the token in app-private storage, and leave it out of Auto Backup.
- **Profile secret:** it must survive reinstall and a new phone, or players lose their ID and friends. Block Store with cloud backup is the closest match to the iOS Keychain. Don't put it in plain Auto Backup files.
- **Sockets:** OkHttp for WebSocket and HTTPS. Handle all match state on one thread; the iOS code depends on main-thread ordering.
- **Clock:** use `SystemClock.elapsedRealtime()` for pings and silence. Never use wall time.
- **Lifecycle:** keep the match object outside any Activity, so a configuration change can't drop the sockets. Lock portrait.
- **Shared rewards:** gems and rings are local to each platform. No currency goes over the wire.

## 15. Test plan for cross-play

1. Unit tests: all vectors in 4.2, the worked example in 4.3, and every line in 5.1 both ways.
2. The outcome tests in `MatchRulesTests.swift`, copied case by case.
3. Android client against `wrangler dev`: join, refuse, kick, `hostLeft`, full, taken, no profile.
4. Staging with an iOS Debug build, for each of the 10 modes, with **each platform as captain once**. The two sides must show the same winner, place and scores.
5. Ghost positions: small phone against tablet, thumb strip on and off, and after a Burst.
6. Three and four mixed players: forwarding, colours, 2v2 teams, leaving mid-match, captain leaving.
7. Rescue in both directions; shared magnet and slowdown; each attack type.
8. 6 s in the background; Wi‑Fi to mobile data; a slow 30 fps phone against a 120 Hz phone.
9. Nearby on a home router, on an iPhone hotspot and on an Android hotspot.
10. Voice: iOS with Android, late joiner, microphone refused, Bluetooth headset.
11. Links: app installed, not installed, own link, invalid code.

## 16. Open questions for the owner

1. Decided December 22, 2026: Android launches with single player and levels; multiplayer comes in phase 2.
2. Which Android package name? `com.mujassir.staylow` would match iOS, but isn't decided. It is fixed forever once published, and App Links and Play Integrity both depend on it.
3. Should a player be able to use one profile on both an iPhone and an Android phone? The server allows several devices per profile, but the app has no way to move the secret between platforms.
4. Is it acceptable to refuse devices without Google Play services? The proposed sign-in would.
5. Should `gender` stay on the server? No app uses it, and Google Play's data safety form would have to cover it if Android did.
6. Scores and results come from the players' own phones, so a modified client could cheat. Is that acceptable for casual matches on both platforms?
