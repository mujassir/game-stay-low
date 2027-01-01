# Stay Low for Android: release notes

One entry for each version uploaded to Google Play, newest first. Every improvement or bug fix is added here in the same commit as its code. The version is `versionName (versionCode)`, and each upload needs a higher version code.

## 1.0.5 (9): not uploaded yet

**Improvements**

- **Share Score sends a moving picture.** The season shield turns and shines with gold rings going out behind it, in the rank's own colour. Below it are the score and how many bars were cleared, and your avatar asks "Can you beat it?". It no longer says Game Over, and the level and rings are gone. A record says New Best!. The line of text names the bars in place of the level. As on iPhone.
  - **A GIF of about 1.5 MB, 3 seconds, which loops.** Its first picture already shows everything, for apps that only show that one. While it is made the link says "Making your picture…".
  - **Bars** are the ones cleared in the run: a Head start's skipped bars don't count.
  - **Share Win** is as before.
  - **Checked:** tests draw all seven ranks, with and without a name, and read each GIF back. Not tried yet: sending one from a real phone, such as to WhatsApp.

## 1.0.4 (8): in Play Console since 2027-01-01

**For testers (Google Play text)**

> New first lesson: you play from the first second.
>
> Up to three profiles on one phone. Tap your picture on Home, then the yellow button.
>
> Link Google or email to get your player ID, name and friends back on a new phone.
>
> New season ranks, Silver to Legend, with rewards to claim. Your career is now a number.
>
> Use your own photo. Only you see it.
>
> Tap a friend or recent player to see their profile.
>
> Share your score or a win.
>
> Graphics in Settings: Battery saver, Balanced or Best.

**Improvements**

- **Guided Practice: a first lesson you play.** The first launch opens on the play screen, with no pages before it. Six goals, one at a time: drop, stay below the red line, land in the green half, a combo, Burst, then 20 seconds of free play. Two thumbs or One thumb is asked after the first two drops. A fall says what went wrong, and the bars come slower after it. Then comes Level 1; until now it was Arcade. As on iPhone.
  - **After three quick falls in a row,** Game Over shows what went wrong, Practice This (only that goal), the free resume and Back to Home. A failed map level adds the same card.
  - **Checked:** tests play the whole lesson and each goal on small phones to tablets, with real taps through the first launch and from Game Over. Pictures of every goal and card too. Not played on a phone yet.
- **Your own photo instead of your avatar.** Tap the pencil on your picture: Your photo has Use my Google photo, Upload a photo and, with one set, Remove photo. Below it is the avatar other players see. With a photo, You see and Others see stand side by side at the top. It shows on Home, the player's page, Arcade, your own row in teams and match results, and your card in Profiles. As on iPhone.
  - **Only you see it, on this phone.** It is never sent to our server or to other players, who see the avatar, and so does a shared score. No backup includes it.
  - **No photo permission.** Upload a photo opens Android's own photo picker, and the game gets just the one picture. It keeps the middle square, 512 × 512.
  - **Google:** linking Google, or signing in with it to get a profile back, brings the account's photo when you have none. It never replaces one you picked. Linked Account shows it beside Google. Use my Google photo links nothing.
  - **Each profile on the phone has its own.** It goes with Delete Profile, and when a linked account brings another profile here.
  - **Checked:** tests of keeping, replacing and deleting the photo, and of Google never replacing a picked one. On an Android 14 emulator, without sound: pick a photo, Home, Edit Player, Play with Friends, Profiles, after a restart, and Delete Profile. Not tried yet: a real Google account's photo, and a real phone.
- **Share your score or a win.** Share Score is at the bottom of Game Over in Arcade, and Share Win at the bottom of a match you or your team won. Both send a picture with your name, profile picture and result, staylow.io and the store icons, and a line of text with the link. Never another player's name. Asked for by the testers. As on iPhone.
- **New season ranks, with 3D shields.** Silver, Gold, Platinum, Diamond, Ace, Master and Legend, with steps I to III in each but Legend. Same rules, numbers and pictures as iPhone.
  - **Ranks:** Master also needs 5 online wins in the month; Legend needs 10 wins and Arcade level 25. A new month starts two ranks below where the last one ended, never below Silver.
  - **Rewards:** 18 a month, one for each new step, in place of 30: 10,800 rings and 21 gems in all. Claim them on the Rank page.
  - **Career is a number, 1 to 21,** in place of titles. What it asks for and what it opens are as before.
  - **One Rank page** has the season on top and the career below; Abilities is the other tab. A new rank has its own pop-up. Home, the player's page and Game Over show the shield and the career number.
  - **Old saves:** points, career and medals are kept. A medal shows the new rank its points reach, never a lower place than it had.
  - **Checked:** tests of the rules, rewards, old saves and joined profiles, and pictures of the pages, small phone and dark look too. Not tried on a phone yet.
- **Rate Stay Low in Settings,** above What's New, once you have played on 3 different days. It opens the game's page on Google Play. As on iPhone, where it opens Write a Review on the App Store.
- **Graphics in Settings, and less battery use:** Battery saver, Balanced (the default) or Best. Home and the menus' moving pictures are drawn 30 times a second, 60 with Best, and Home stands still with Battery saver. Runs are drawn 60 times a second, up to 120 with Best, and never under 60; until now a fast screen drew everything as often as it could. The rules and the look of a run are the same with each. While the phone's own battery saver is on, the game uses Battery saver. The choice belongs to the phone. As on iPhone.
- **Up to three profiles on one phone.** A yellow button at the top right of Edit Player opens a card for each player, with Play as, and a last card with a big + to add one. Each profile has its own player ID, friends, levels, rings, gems, hearts and ranks, and starts from level 1. Sound, look, controls and notification choices belong to the phone.
  - **Only one profile can go without a linked account.** When there is one already, New Profile asks to link it, or the new one instead. The last account can't be removed while another profile has none, and two profiles can't use the same one.
  - **Play Games and the phone's backup** stay with the first profile. Notifications go to whoever plays.
  - **Delete Profile** with others on the phone removes that one completely, then asks who plays. Alone, it works as before.
- **Linked accounts: Google and email.** Edit Player has a Linked Account button: Google's own sheet, or a 6-digit code to an address. Either gets the player ID, name and friends back on a new phone. Levels, rings and gems aren't part of it. When the account already has a profile, use that one or join both into one, as on iPhone. It needs linking to be on at the server.
  - **Checked:** tests of adding, switching, linking either one, backing out, joining, deleting and no internet, with pictures of each page, small phone and dark look too, and email linking against our own server code. Google's own sheet and a game on a phone are not tried yet.
- **Get your profile back by signing in.** Make a Profile and New Profile have a "Played before?" card: Sign in with Google finds the profile that account is linked to and brings its player ID, name and friends to this phone. Levels, rings and gems aren't part of it. An account nobody linked says so, and nothing changes.
  - **Play Games** can be linked and signed in with too, by the phone's first profile. Both buttons stay hidden until `play_games_app_id` and `play_games_server_client` are filled in in `play_games.xml`; the server needs `PLAY_GAMES_CLIENT_ID` and `PLAY_GAMES_CLIENT_SECRET`.
  - **Checked:** tests against a stand-in server, with a closed sheet, an unknown account, a lost answer and a second profile. Not tried yet with a real Google or Play Games account.
- **Ranks are on the player's page.** The career and season row is gone from Home. Tap your picture: Career and Season are two cards, each with how far the next step is, and a tap opens its page (Abilities is there too). Back returns to the player's page. Without a profile, the same cards are on Make a Profile. The small shield and cup by the name on Home stay, and so does Ranks, with the best scores.
- **A pencil on your picture** in Edit Player and New Profile opens the avatars on a page of their own. Nothing changes until Save or Create.
- **Settings no longer shows the player.** Tap your picture on Home for your name, avatar, linked account, profiles and Delete Profile; it shows your player ID too. Friends are under Play with Friends, and Share My Player ID is in the Friends page's "…" menu.
- **Players have a profile to look at.** A tap on the picture or name of a friend or a recent player, on Friends and on Play with Friends, opens it; "…" has View Profile too. It shows their picture, name (and your nickname for them), player ID, whether they are online, in a team or in a match, and when you last played together in the last 30 days. From there: Play Together, Nickname, Pin and Remove for a friend, Add Friend, Accept or Cancel Request for others, and Report and Block. As on iPhone. Nothing new is sent to or kept on the server.
- **Fixed: a recent player you removed as a friend** no longer still counts as one in their "…" menu.

## 1.0.3 (7): not uploaded yet

**For testers (Google Play text)**

> Saw bars in Arcade from level 32 and in Boss Rush: only one side is open, so drop there.
>
> Matches no longer have gems, and the other player's ball no longer flickers when it is thrown up.
>
> Fixed: the ball could fall through a bar at high speed.

**Improvements**

- **Saw bars, in Arcade from level 32 and in Boss Rush:** a bar with saw blades on top, from one wall across. Landing on it costs a life in Arcade and ends a Boss Rush run; a Shield throws the ball back up. Only one side is open, so look for it and drop there; a bar to land on is always below it. No rings on it, and passing it pays as a skipped bar.
  - **In Boss Rush** about 1 bar in 12 at level 101, up to 1 in 7 at level 116. The level card says so. Levels 1 to 100 are as before, and matches have none.
  - **Fair:** never two in a row, plain bars above and below, and the open side can always be reached from the bar two above, side bars and moving bars included, and a resume never puts one right under the ball. Burst clears them, and Practice on them starts from the Abilities page.
  - **Checked:** the tests ride every kind of bar two above one, side bars included, and get past the open side: every Boss Rush level at top speed, and Arcade, on small phones to wide tablets. Pictures of the screens too. Not played on a phone yet.
- **Fixed: falling through a bar at high speed.** From about 240 points a second, a bar could pass the ball between two frames, and the ball missed it.
- **No gems in matches.** There are none on the bars, and none for winning, rescues or the team's score. The gem count is hidden during a match. Rings, scores and career points are as before. As on iPhone.
- **Fixed: the other player's ball flickered when thrown up.** In matches it now stays in sight when a bouncy bar or the Shield throws it up. It may also catch up a little faster after late messages (395 points a second across, 1,075 down) before it goes out of sight. As on iPhone.

## 1.0.2 (6): not uploaded yet

**For testers (Google Play text)**

> One avatar less to pick: "Casual boy" is out of the 3D avatars. If you already use it, you keep it.

**Improvements**

- **One avatar less to pick.** "Casual boy" is out of the 3D avatars, as on iPhone. Players who already use it keep it.

## 1.0.1 (5): not uploaded yet

**For testers (Google Play text)**

> Career and season ranks: earn career points and titles that stay, and a new medal every month.
>
> A bell on Home with a notification list: answer friend requests and game invites, and see what you missed.
>
> Questions such as buying with gems come in the game's own look.

**Improvements**

- **Career and season ranks.** Two ladders, with the same rules and numbers as the iPhone app.
  - **Career:** Novice to Legend, three steps each. It never goes down. Points come from Arcade runs, map stars, matches and each season's end; a title also needs its parts done in the map, Arcade alone and multiplayer.
  - **Season:** Bronze to Ace, new each month (by UTC). 30 reward steps pay rings and gems. A new month starts two tiers below where the last one ended, and the old month leaves a medal.
  - **Badges:** each career title has its own shield, which gains points, blades, wings, a star and a crown from Novice to Legend, with one to three chevrons for the step. Each season tier is a trophy, from a bare cup for Bronze to a winged, crowned cup in navy and gold for Ace. On Home the shield sits on the corner of the profile picture and the trophy on the name bar. Checked on an emulator: Home, the Career page and the Season page.
  - **Where to see it:** the row under Home's title (it replaces the best score there) opens a page with Career, Season and Abilities. Game Over shows what the run gave to both ladders.
  - **New bars in Arcade alone:** moving from level 4, crumbling from 8, conveyor and ice from 12, bouncy and narrow from 18, hot and blinking from 25. A plain bar is always right under one. Practice has none, and matches have their own (below).
  - **Abilities with levels 1 to 10:** Brake, Light feet, Grip, Soft landing and Fast Burst. The player picks which one to unlock or level up on the Abilities page, and every level is a small step better (for example Brake: moving bars 6% slower a level).
    - **Ability points** pay for levels. They come from play only: each rank step +3, a new season tier in a month +2, 100 safe landings on one kind of special bar +1, all of the day's missions +1. Levels cost 1, 1, 2, 2, 3, 3, 4, 4, 5, 5 points.
    - **The title sets the top level:** Novice 2, Rookie 3, Striker 5, Veteran 6, Elite 8, Master 9, Legend 10.
    - **Gems** can buy at most 2 levels of each ability, for 10 gems times the level reached. The first level always takes Ability points, and gems never pass the title's top level.
    - **Reset** gives every Ability point back; levels bought with gems stay. The first reset is free, then 20 gems.
    - **Spending animation:** the Ability point and gem counts stay at the top of the Abilities tab while the list scrolls. When a level is bought, icons leave the count one by one as it counts down, fly to the level bar, and the new step fills and pops when they land; a chip under the count shows what it cost. Gems show as the game's own gem picture everywhere on the tab. With "reduce motion" on, the numbers and the bar change at once.
    - **Free today:** one ability plays 2 levels higher for one Arcade run a day.
    - **Ball weights:** Light and Heavy balls come with Striker and Veteran.
  - **Try and practice:** the Abilities page and the Game Over card start practice on one kind of bar. A locked ability is lent at level 5.
  - **Players from before:** they start with points for their map stars, best level and games played, once.
  - **Saved:** with the rest of the progress, so it follows the player through Play Games.
  - **Special bars in multiplayer matches.** Nobody picks them: the match works them out from who is playing.
    - **Each player's bar level:** career title (Novice 0 to Master and Legend 5) counted twice, plus season tier (Bronze 0 to Ace 5), divided by 3.
    - **The match level** is the average, rounded down, and never more than one above the lowest player. Level 0 is plain bars; 1 adds moving; 2 crumbling; 3 conveyor and ice; 4 bouncy and narrow; 5 hot and blinking.
    - **In the match:** the bars arrive by distance (moving from bar 20, the last kinds from bar 80), at most 10% to 25% of bars by level, with a plain bar right under each. Every phone gets the same bars from the match's seed.
    - **By game:** Low Ground has no bouncy bars. Sudden Death adds nothing after bar 60.
    - **Fair for all:** no abilities and the Standard ball in matches.
    - **Shown before the match:** the team's game row says "Bars: Moving, Crumbling", and changes as players join or leave.
    - **Older versions:** a match with a player on a version from before this has plain bars. iPhone and Android send the same fields, so mixed matches work.
    - **Counts for abilities:** safe landings on special bars in a match add to the landings that earn Ability points.
    - **Not checked on phones:** tests cover the rules, the start message and the bars in the game. No real match between two phones was played with these bars yet.
  - **Not in yet:** a month board with friends, and wins checked by the server. Sharing sends a line of text, not a picture. Phones report their own title and tier, so until the server holds the ladders a changed app could ask for easier bars.
  - **Checked:** 64 new tests pass (rules, saving, the bars in the game, levels and gems). On an emulator: the Home row, all three tabs, practice on conveyor bars, the free ability note, Game Over, the new title and month-end pop-ups, and levelling up two abilities with Ability points. Not checked by hand: a real multiplayer match, bars from level 4 up in a real run, and buying a level with gems or a reset on Android (both are covered by tests).
- **Lives in Arcade alone.** A run starts with 3 lives and can hold 5. The same rules and numbers as the iPhone app.
  - **Losing one:** the ball is out for a second while the bars keep rising, then comes back low on a wide bar with a 2-second Shield. Score, rings and the Burst charge stay. Game Over, and its Resume, come after the last life. A Resume gives one life.
  - **Shown as** small balls under the ring count. Hearts stay for map tries.
  - **Life pickup:** a ball with a plus. +1 life, or +500 points with 5 already. One in every 200 bars, from bar 100.
  - **Shield pickup:** a shield badge in a bubble. A bubble goes around the ball for 20 seconds or until its first hit: the saw throws the ball back up, the top line lets it drop through its bar, and a hot bar starts heating again. One in every 100 bars, from bar 60. It goes before Auto Burst and before a life.
  - **Boards and ranks:** One Life, and the career's levels without a Resume, stop at the first life lost. High scores will be higher than before, as a run now lasts longer.
  - **Practice** has a "Shield often" choice.
  - **Not in yet:** lives in matches (always 3, nobody picks), How to Play cards, and tuning after test play.
  - **Checked:** new tests for the rules and pickups pass, and pictures of the play screen were looked at. Not played on a phone yet.
- **A notification bell on Home.** It stands beside Settings and shows a red count of what waits for an answer and what is new.
  - **Waiting for you:** game invites, players who ask to join your team and friend requests, each with its buttons.
  - **Earlier:** new friends, invites you missed, season medals and new career titles, kept on the phone for 30 days. New friends and missed invites have **Invite** and **Invite Back**.
  - **Notifications:** tapping a friend request or "request accepted" notification now opens this list.
- **Questions in the game's own look.** Buying with gems, removing a friend, reporting and the other questions use the game's own cards. On Android they already did; the 14 system alerts replaced in this round were on iPhone.
- **Version 1.0.1.** What's New in the game still lists 1.0.0, so players who saw it are not shown it again.

## 1.0.0 (4): uploaded December 29, 2026

**For testers (Google Play text)**

> A new look: Home and every menu are redrawn, with new icons. Pick day or night in Settings.
>
> A new How to Play: learn in the real game, one step at a time.
>
> Your avatar and name are now at the top of Home. Tap them to change either one.
>
> Play with Friends is easier to use, and friends who are online come first.

**Improvements**

- **Levels are easier to read.** Bigger words, fewer of them, and pictures for the rest.
  - **Level card:** each star shows what it needs as a picture. Tap one for the full words. A boss card shows its loot, bonus gems and saw.
  - **During a level:** one bar shows your progress with the count inside, and the third star is crossed out once it can't be earned.
  - **Level passed:** the stars land one by one, with a sound and a buzz that grow. A meter shows the rings and where each star sits, and one line says what to try next time. Three stars bring light rays and confetti.
  - **Boss beaten:** the boss's badge breaks and a crown drops in.
  - **Level failed:** shows how far you got and how many hearts are left. Close to the end it says so.
  - **New zone:** the lock breaks open and the zone's sky fills the screen. Tap to skip.
  - Words on these screens grow up to 25% with the phone's text size. With animations turned off, the final picture shows at once.
- **A new home screen.**
  - **Play with Friends** has its own wide orange key. It shows how many friends are online, or how many are in your team, and opens the page that was called Arcade.
  - **Arcade** on Home now starts the endless game for one player at once.
  - **Day and night:** Home and the menus follow the phone's own light or dark look. Settings > **Theme** has System, Light and Dark. The map and the runs stay light.
  - **Clearer icons** and a new shiny title: the O in LOW is the ball, resting on a bar.
  - **Map** is teal, so it stands out from the green hills.
- **You're on the home screen.** Your avatar is a ball that drops onto a bar with your name, at the top center.
  - **Tap it** to change your name or avatar. With no profile yet it says **Add your name** and makes one.
  - **Rank shield:** every player with a profile has the same gold shield for now. Ranks come later.
  - **Moved:** gems are now under rings on the left, and the title is a little smaller.
- **Every menu in the new Home look.** Blue sky by day and stars by night, cards with soft white rims, rounded keys and big shiny titles. The level map, the run screen and its controls keep their look.
  - **Missions** is a notepad. The **Overall** tab is now called **Global**; the missions and rewards in it are the same.
  - **Shop** is a market stall. Tap an item to see its prices in a sheet at the bottom.
  - **Forge** is a brick oven with a Skip key. Choose how many times to forge with − and +, or Max, instead of ×1, ×5 and Max.
  - **Daily gift** is a full page: a road with seven stops, one for each day, paved up to today.
  - **Leaderboard, Practice, Inventory, Settings, Play with Friends** and the panels over a run (Pause, Game Over, results) are redrawn to match.
- **A new How to Play, where everything moves.** ([#123](https://github.com/mujassir/game-stay-low/issues/123))
  - **Learn by playing:** new players are taught on the real play screen, one step at a time: roll, drop, rings, combo, Burst, then rising bars. A miss just starts the step again. Skip is always there.
  - **Two thumbs or One thumb:** the lesson first shows both and asks which one you want, then teaches you that way.
  - **Guidebook:** six short chapters (Basics, Score, Power-ups, Levels, Friends, Rings), 22 cards in all, showing which ones you have seen. Every picture acts out its lesson.
  - **Try It:** a chapter's key starts its own steps, or opens the map, Play with Friends or the Forge.
  - **Bars:** the nine kinds of bar, each added when you reach its zone on the map. Tap one to see what it does.
  - **Remove animations:** with it on in the phone's settings, the pictures stand still.
- **Ask to join a friend's team.** Players who are in an online team show a group icon with a + in Play with Friends. Tapping it asks them; when they let you in, your game joins by itself.
  - **Full teams:** the icon shows a lock. If the team fills up while you wait, or they say no, an alert at the top says so and fades out.
  - **During a match:** the question waits until their team is back on the team page.
  - **Needs:** the new server version, and both players on this version. Others keep the normal +.
- **Play with Friends is easier to use.**
  - **Your player ID** is at the top. A long press copies it. New players get a shorter one, 6 characters like A3B-C9D; older 8-character IDs keep working. Needs the new server version.
  - **No profile yet?** The page offers to make one as soon as it opens. The name starts as Player and four digits until you type your own, and a tap anywhere around it starts typing.
  - **The team's card** is now blue, with an orange **Start Game** key and a proper **Leave Game** key. **Share Game Code** is smaller.
  - **Fixed:** Home no longer says "1 in team" after everyone else has left.
- **Online players on top.** Friends and Recently Played, in Play with Friends and on the Friends page, list whoever is online first. The rest keep their order: pinned friends then by name, and the latest game first.
- **Notifications while the game is closed.** ([#75](https://github.com/mujassir/game-stay-low/issues/75))
  - **Game invites and friend requests:** a friend's invite, a new friend request and an accepted one now reach a closed game. Tapping an invite opens its question; if it is over, the game says so.
  - **Asked at the right moment:** after you add or invite a friend, never at first launch. Android 12 and older doesn't ask.
  - **Your choice:** Settings > Notifications has a switch for each kind. Invites from recent players who aren't friends start off.
  - **Hearts full:** off until you turn it on, in Settings or when your hearts run out. Android may show it some minutes late, and restarting the phone forgets it until the game is next opened.
  - **Needs:** the new server version, and a build with the Firebase values filled in. Without them only Hearts full shows in Settings.
- **Stay Low's own address, staylow.io.** Invite links, the support, privacy and terms pages, and the server for online games now use it.
  - **Old invites still work:** links to mujassir.com/staylow from older versions open the game as before.
  - **Players on older versions:** a staylow.io invite opens the web page first, where they tap Open Stay Low.
  - **Nothing is lost:** both addresses reach the same server, so friends, profiles and games are shared.
- **No menu for friends in a team or after a match.** ([#107](https://github.com/mujassir/game-stay-low/issues/107)) A friend's menu there only held Report and Block, so it is gone. Both are still in the Friends list, and other players keep their menu.


## 1.0.0 (3): submitted December 25, 2026, closed testing

**For testers (Google Play text)**

> When you invite a friend, you now see what they are doing: Invited, In a game, Busy, Declined or Offline.
>
> New look: Arcade is now set in a gear works, and every multiplayer match takes place in one of five steel rooms.
>
> Clearer match results: a proper trophy, why the winner won, and only the number that game is about.
>
> During a match you see everyone's name and progress, and a new button hides the other players' balls.

**Improvements**

- **Five steel rooms behind Arcade and matches.** ([#99](https://github.com/mujassir/game-stay-low/issues/99))
  - **Playing alone:** Arcade and Practice are always in Gear works. Map levels keep their own scenes.
  - **Matches:** each one is in Steel panels, Factory hall, Pipe room, Gear works or Vault, picked at random. Everyone in the match sees the same room, on Android and iPhone. A player on an older version still sees the plain background.
  - **Tablets:** each room has its own drawing for the wider screen.
- **Match results that explain themselves.**
  - **Trophy:** a big gold, silver or bronze cup with your place on it, and one for each of the top three in the list.
  - **Why the winner won:** for example "First to 100 Rings", or "Last One Standing" when the winner had fewer rings but everyone else was out.
  - **One number for each game:** time in Survive and Tag Team, rings or bars in those races, points in the others.
  - **Headline:** "You Lose" is only for last place. Others see "2nd Place" or "3rd Place".
- **Everyone's name and progress during a match,** two on the left and two on the right, on half see-through white boxes.
- **What's New** now opens from Settings, with the main changes in this version.
- **A button to show or hide the other players' balls.** It only changes your own screen, and your choice is kept. While you watch after going out, the balls always show.

**Bug fixes**

- **An invited player always showed "Waiting".** ([#98](https://github.com/mujassir/game-stay-low/issues/98))
  - **What happened:** if you invited someone who was already playing, your screen only said "Waiting", so you couldn't tell whether to wait or ask someone else.
  - **Fix:** the label under their name says how they stand, and changes by itself. "Busy" means they are in another team. "Declined" shows for 5 seconds, then they leave the list and you can ask again.
  - **Also:** an invite to someone in a game or another team now waits up to 30 minutes instead of 5, and they get the full 5 minutes to answer once they are free.
  - **Needs:** the new server version, and the new app on both phones. Until both have it, an invited player shows "Invited" or "Offline" only.
  - **Checked:** on the staging server, between an Android emulator and an iPhone simulator, in both directions.

## 1.0.0 (2): submitted December 24, 2026, closed testing

**For testers (Google Play text)**

> Fixed: the game closed when you joined an online game, or when a friend joined yours. Thank you for reporting it!

**Bug fixes**

- **The game closed when an online game started.** Reported by a tester on December 24, 2026, on a Samsung S25.
  - **What happened:** the Android game closed when joining an iPhone player's game, and also when an iPhone player accepted an Android player's invite.
  - **Affected:** every online game with voice chat in 1.0.0 (1) from Google Play. Test builds from Android Studio were fine, so it was missed.
  - **Cause:** making the app smaller for release removed a class (`org.jni_zero.JniZero`) that the voice library needs when it starts.
  - **Fix:** the release build now keeps that class (`app/proguard-rules.pro`).
  - **Checked:** the crash was reproduced on an emulator without the fix. With it, voice starts on Android 10 and on the newest Android, and two emulators finished an online match on a release build. Still to check: Android against iPhone, on real phones.

## 1.0.0 (1): December 24, 2026, closed testing

**For testers (Google Play text)**

> The first Android test of Stay Low. Climb the map of 100 levels, play endless Arcade, or play with friends. Please tell us what doesn't work.

**Known problems**

- The game closes when an online game starts. Fixed in 1.0.0 (2).
