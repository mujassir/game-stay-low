# App Review notes: Stay Low 1.1.0

For 1.1.0 (4), uploaded to TestFlight on December 3, 2026. The text for 1.0.0 (3) is in [review-notes-build3.md](review-notes-build3.md).

**Before using this text:**
- This text needs build 4: the saw, combos, Sweep, volume sliders, pickup sound and single music track are not in build 3.
- Section 4 says the leaderboard is the longest survival time. The code now sends seconds; confirm the board shows a correct time on a real device.
- Section 1 describes a recording that still has to be made (shot list in [review-readiness-1.1.0.md](review-readiness-1.1.0.md)). Make it match what you record.

Paste the text below into App Store Connect → version page → App Review Information → Notes (plain text, under 4,000 characters).

```
1. SCREEN RECORDING
Attached in the App Review attachments: recorded on a physical iPhone, starting from launch. It shows the first-launch tutorial, a round of play (movement, landings, rings, combos, Burst and 2x), Game Over, Resume, and then Missions, Forge, Leaderboard, How to Play and Settings. Stay Low has no accounts, no user-generated content and no paid content.

2. PURPOSE AND TARGET AUDIENCE
Stay Low is a one-thumb arcade game for casual players of all ages. Bars rise up the screen and carry the ball with them; the player moves left and right to drop to lower bars and must never touch the red line at the top or the saw at the bottom. It is designed for short sessions: no account, no ads, no purchases and no internet connection needed to play.

3. SETUP AND MAIN FEATURES
No login, setup or sample files are needed.
a) On first launch a 5-page tutorial explains the rules. "Let's Begin" (or Skip) starts the first round and grants a one-time welcome bonus of 500 rings and 10 gems.
b) Hold the left or right half of the screen to roll the ball. Walk off a bar to fall to a lower one: +100 per landing, +200 in the green lower zone.
c) Collect gold rings on bars (+25 each, and +100 for touching all the rings on a bar of 3 or 4). Falling past several bars builds a combo, worth double from the lower half, that counts only if the ball lands safely.
d) Power-ups: Burst (filled by rings, clears all bars), 2x speed (bottom-left button), Magnet (on every second level-up from level 3, and at random from level 5) and Slowdown (from level 10).
e) Touching the top or the saw at the bottom ends the round. Game Over offers Resume, Play Again, Leaderboard and Main Menu.
f) Resume: the first 5 resumes ever cost 250 rings each, the next 2 cost 5 gems each, later ones 10 gems. The 250 and 10 double with each resume in the same round.
g) Rings and gems are earned in the game only. They cannot be bought, sold or exchanged for anything outside the game, and there is no random paid item.
h) Missions (main menu): Daily, Weekly and Overall goals with fixed ring or gem rewards. They are tracked on the device.
i) Forge (main menu): turns 1,000 rings into 10 gems for the first use each day, 5 gems after that. Fixed rates.
j) A daily Welcome Back gift (7-day streak, 250 to 1,250 rings) appears from the second day.
k) Main menu: Play, Missions, Forge, Leaderboard (local top 10 plus Game Center), How to Play (replays the tutorial), Settings (appearance, music and volume sliders, haptics, Game Center).

4. EXTERNAL SERVICES
The only external service is Apple Game Center (GameKit), used for an optional leaderboard (longest survival time) and three survival achievements (30, 60 and 120 seconds). Stay Low makes no other network requests and includes no third-party SDKs, analytics, advertising, authentication, payment or AI services. Gameplay uses SpriteKit and SwiftUI on the device. Scores, rings, gems, mission progress and settings are stored only on the device.

5. REGIONAL DIFFERENCES
None. The app works the same in every region where it is available. The interface is in English.

6. REGULATED INDUSTRY / THIRD-PARTY MATERIAL
Not a regulated industry. Music is off by default and can be turned on in Settings. All music and sounds are third-party, released under CC0 1.0 (public domain), which allows commercial use: "Sketchbook 2024-09-18" (menus and play) by Abstraction (Tallbeard Studios), https://tallbeard.itch.io/music-loop-bundle; and from opengameart.org, "Secret Coin" by Aeva (pickups), "Power-Up Sound Effects" by Spring Spring (Burst), "Game Over Trumpet SFX" by 0new4y and "Game Over sound, old school" by den_yes (end of a round). There is no other third-party content. All graphics are drawn in code or made for the app.

Permissions: none. Stay Low does not request camera, microphone, photos, location, contacts, tracking or notifications.
Privacy policy: https://mujassir.com/staylow/privacy/
Support: https://mujassir.com/staylow/support/
```
