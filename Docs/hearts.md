# Stay Low: hearts for map levels

Written December 17, 2026 from the code of 1.5.0 (1). Status: planned, not started. No release number yet. Tasks in issue #56.

## Goal

Map levels can be retried without limit today, so a failed try costs nothing and a player can grind one hard level until they burn out. Hearts add a gentle cooldown: each try at a new map level costs a heart, and hearts come back over time.

Arcade, Practice and multiplayer stay unlimited, so a player is never locked out of the whole game. Gems get a new use: refilling hearts.

## Numbers

| | |
|---|---|
| Hearts | 5 |
| One heart back every | 20 min (a full refill takes 100 min) |
| Refill all hearts at once | 15 gems |

## Rules

- **What costs a heart.** A try costs a heart only when the level is a map level, has not been passed yet, and is in zone 2 or later. Everything else is free:
  - replaying a level already passed (to get more stars)
  - zone 1 (levels 1–20), so new players never meet the lock
  - Arcade, Practice, Nearby and Online
- **When the heart is taken.** It is taken **when the level starts** and **given back when the level is passed**. Quitting or force-quitting mid-run still costs the heart, so the cost can't be dodged.
- **Resumes.** A ring or gem resume continues the same try, so it costs no heart.
- **Out of hearts.** With 0 hearts, the level doesn't start; an **Out of hearts** sheet opens instead. This happens from Play on the map, Retry after a fail, Replay after a pass, and Home's Play. The sheet shows:
  - a countdown to the next heart
  - **Refill · 15 gems** (disabled without enough gems)
  - **Play Arcade**
  - **Close**
- **This device only.** Hearts are kept on this device and not synced through iCloud. If they were merged the way `MapProgress` is merged (keeping the best of each), two devices would double them.
- **Device clock.** Moving the clock forward refills hearts. That's accepted, as in most games. Moving it back gives nothing.

## How it works

Hearts are worked out from timestamps, not timers, so they stay right after the app is killed, put in the background or relaunched.

```swift
struct Hearts: Codable, Equatable {
    static let max = 5
    static let refill: TimeInterval = 20 * 60
    static let refillGems = 15

    var count = max
    var refillStart: Date?          // when the next missing heart began refilling

    mutating func settle(now: Date)  // add the hearts that came back; clock moved back → none
    mutating func spend(now: Date) -> Bool
    mutating func refund(now: Date) // never above max
    mutating func refillAll()
    func nextHeart(now: Date) -> Date?
    static func costs(level: Int, progress: MapProgress) -> Bool
}
```

## Changes

1. **`StayLow/Game/Hearts.swift` (new).** It holds two things:
   - the pure `Hearts` logic above
   - a `@MainActor HeartsStore` with `canStart(level)`, `charge(level)`, `refundIfCharged(level)` and `buyRefill()`
   `buyRefill()` uses `LocalLeaderboard.spendGems`. The store saves to UserDefaults under `hearts.v1`, following `MapProgressStore`'s pattern without the iCloud parts.
2. **`GameSession.requestLevel`** becomes the one gate: it returns `false` when there are no hearts. Otherwise it charges the heart and starts the level.
3. **`GameScene.completeLevel`** gives the heart back before `recordPass`.
4. **UI:**
   - `HeartsBadge` (`n/5` and a countdown) in the map's top bar
   - a heart-cost mark on the level card's start button
   - `OutOfHeartsSheet`, opened from each `requestLevel` call in `GameOverlayView`
5. **Tests: `StayLowTests/HeartsTests.swift`**, using fixed dates. They cover:
   - spending from full
   - one heart back after 20 min, all back after 100 min, never above 5
   - part of a refill period carrying over to the next heart
   - the clock moved back
   - a refund with hearts missing, and a refund at full
   - a full refill
   - the `costs` rules

Existing text (tutorial, What's New, README, store text) is left alone.

## Checking it

- The unit tests pass.
- In the simulator, with zone 2 unlocked through `MapProgressStore.debugSet`:
  - Start an unpassed zone-2 level and quit: hearts go to 4/5 and the countdown shows.
  - Pass a level: the heart comes back.
  - Fail 5 times: Retry opens the Out of hearts sheet.
  - Refill with gems: hearts go to 5/5 and the gem total drops by 15.
  - Play Arcade from the sheet: an Arcade run starts.
  - At 0 hearts, replay a passed level and a zone 1 level: both start.
  - Move the device clock forward 25 min: one heart comes back.
