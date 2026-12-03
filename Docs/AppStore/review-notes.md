# App Review notes: Stay Low 1.2.0

For 1.2.0 (1), uploaded to TestFlight on December 4, 2026. The text for 1.1.0 (4) is in [review-notes-1.1.0.md](review-notes-1.1.0.md).

**Before using this text:**
- Section 1 describes a recording that still has to be made (shot list in [review-readiness.md](review-readiness.md)). Make it match what you record.
- Section 4 says the leaderboard is the longest survival time. The board still holds points sent by the first build; see the readiness report.

Paste the text below into App Store Connect → version page → App Review Information → Notes (plain text, under 4,000 characters).

```
1. SCREEN RECORDING
Attached: recorded on a physical iPhone from launch. It shows the tutorial, a round with both control types, Burst, 2x and Auto Burst, Game Over and Resume, then Missions, Inventory, Shop, Leaderboard, How to Play and Settings.

2. PURPOSE AND TARGET AUDIENCE
An arcade game for casual players of all ages. Bars rise and carry the ball up; the player moves left and right to drop to lower bars and must not touch the red line at the top or the saw at the bottom. No account, ads, purchases or internet needed.

3. SETUP AND MAIN FEATURES
No login or setup needed.
a) A 5-page tutorial on first launch; Let's Begin or Skip starts the first round with a one-time bonus of 500 rings and 10 gems.
b) Controls (Settings or Pause): Two thumbs (default) holds the left or right half to roll; One thumb slides anywhere, or in a strip below the playfield. If a Two thumbs player drags, the round pauses once to offer the choice.
c) Landings score +100 (+200 in the green zone), rings +25, and falling past several bars builds a combo.
d) Power-ups: Burst (filled by rings, clears all bars), 2x speed, Magnet (from level 3) and Slowdown (from level 10).
e) Touching the top or the saw ends the round. Game Over offers Resume (rings, later gems), Play Again, Leaderboard and Main Menu.
f) Rings and gems are only earned in play, missions, the daily gift and the Forge. They cannot be bought with money, sold or exchanged outside the game.
g) Shop: gems only, no In-App Purchase, no random items; each item shows what it gives and its gem price, with a confirm step.
   - Auto Burst: 1, 3 or 5 saves or a 1-hour pass. When Burst is full and the ball would die, Burst fires instead.
   - Looks for 1 or 7 days: Burst effects, landing effects, bar colours (Classic is free).
   - Ring Doubler (1 hour or 24 hours), Gem Doubler (30 minutes), and a head start at level 5 or 10.
h) Inventory: items owned, time left, and the Forge (1,000 rings into gems at a fixed rate).
i) Missions: Daily, Weekly and Overall goals with fixed rewards.
j) Daily gift from day 2 (7-day streak, 250 to 1,250 rings).
k) Settings: appearance, music, volumes, haptics, controls with an animation of each, and Game Center (name, photo, rank, achievements).

4. EXTERNAL SERVICES
Apple services only:
- Game Center: optional leaderboard (longest survival time) and three survival achievements.
- iCloud key-value storage: progress and settings are kept in the player's own iCloud so they survive a reinstall and match across devices. The developer has no access to it. Without iCloud the game works the same.
No other network requests, and no third-party SDKs, analytics, ads, payments or AI.

5. REGIONAL DIFFERENCES
None. English only.

6. REGULATED INDUSTRY / THIRD-PARTY MATERIAL
Not a regulated industry. Music and sounds are third-party, CC0 1.0 (public domain, commercial use allowed): "Sketchbook 2024-09-18" by Abstraction (Tallbeard Studios), https://tallbeard.itch.io/music-loop-bundle; from opengameart.org: "Secret Coin" by Aeva, "Power-Up Sound Effects" by Spring Spring, "Game Over Trumpet SFX" by 0new4y, "Game Over sound, old school" by den_yes. All graphics are made for the app.

Permissions: none requested.
Privacy policy: https://mujassir.com/staylow/privacy/
Support: https://mujassir.com/staylow/support/
```
