# Multiplayer test cases

Every multiplayer scenario: which are tested automatically, and which need two phones.

The automatic tests run several copies of the app's real match engine in one test, joined through a
room in memory that follows the relay's rules (`StayLowTests/MatchLab.swift`). They need no network.
Server rules are tested in `Server/relay/test`.

## Online: before the match

`StayLowTests/MultiplayerLobbyTests.swift`

**Create and share**

| ID | Case |
|---|---|
| C1 | Share game code makes a game with only me and opens the share sheet once |
| C2 | Sharing again keeps the code |
| C3 | A code someone else holds is swapped for another |
| C4 | Creating offline says why |
| C5 | A suspended player and one without a profile cant host or join |
| C6 | My own code makes me captain again |

**Join**

| ID | Case |
|---|---|
| J1 | Joining with a code shows both on both phones |
| J2 | A wrong code says so and goes back |
| J3 | A fifth player is told the game is full |
| J4 | A game that started takes no one |
| J5 | Joining offline says why |
| J6 | A blocked player cant join and isnt told why |
| J7 | Coming back before the old connection drops is still one player |
| J8 | Joining another game leaves this one |
| J9 | An invite link shows a card then joins |

**Invite**

| ID | Case |
|---|---|
| I1 | Plus makes the game and invites once the room is open |
| I2 | Several pluses before the room is open all go out |
| I3 | A team member invites and everyone sees it |
| I4 | The captain takes off someone a team member invited |
| I5 | An invite that doesnt send comes off the list |
| I6 | An older server opens the share sheet instead |
| I7 | Invites last five minutes on every phone |
| I8 | Invited players hold their places |
| I9 | Starting or leaving takes back unanswered invites |
| I10 | A team member who leaves takes their invites along |

**Ready, game and start**

| ID | Case |
|---|---|
| R1 | Start waits for everyone |
| R2 | Only the captain picks the game and everyone sees it |
| R3 | Team games need their number of players |
| R4 | Everyone starts the same match |

**Leaving**

| ID | Case |
|---|---|
| L1 | The captain removes a player who is told and can come back |
| L2 | A guest leaving comes off every phone |
| L3 | The captain leaving ends the game for everyone |
| L4 | A guest with no signal shows then goes after five seconds |
| L5 | A guest whose connection breaks can use the code again |
| L6 | The captains room opens again with the same code |
| L7 | Leaving while joining is quiet |
| L8 | Blocking someone in the team parts us |

**Anything, in any order**

| ID | Case |
|---|---|
| X1 | Random lobbies stay the same on every phone |

## The match

`StayLowTests/MultiplayerMatchTests.swift`

**Playing**

| ID | Case |
|---|---|
| P1 | Scores reach every phone |
| P2 | Positions go out fifteen times a second at most |
| P3 | A burst hits the leader only |
| P4 | Each ball reaches everyone once, sent to the server only once |

**Finishing**

| ID | Case |
|---|---|
| F1 | Everyone agrees in every mode and number of players |
| F2 | A race ends for everyone when one gets there |
| F3 | No gems on the bars in a match |
| F4 | Watching and the lobby dont stop the match |

**Leaving a match**

| ID | Case |
|---|---|
| D1 | A guest leaving loses and the other wins |
| D2 | With three the others play on when a guest leaves |
| D3 | The captain leaving a match of two loses |
| D4 | With three the match is called off when the captain leaves |
| D5 | No signal for five seconds loses the match |
| D6 | A short hiccup changes nothing |
| D7 | A silent captain is noticed while the others play on |

**Tag Team**

| ID | Case |
|---|---|
| T1 | A partners rings bring you back |
| T2 | Both down ends the teams run |
| T3 | Both down at the same moment |
| T4 | The partner leaving while youre down ends your run |
| T5 | Two against two |

**Again**

| ID | Case |
|---|---|
| A1 | Rematch waits for everyone and starts clean |
| A2 | Rematch goes on without whoever left |
| A3 | No rematch without the captain or a full team |
| A4 | Between matches the captain changes the game and removes players |
| A5 | Ten matches in a row |

**Bad messages**

| ID | Case |
|---|---|
| B1 | Nonsense and strangers change nothing |
| B2 | Another version is told and turned away |

**With the real game**

| ID | Case |
|---|---|
| G1 | Two real games play a match to the end |
| G2 | No double speed in matches |

## Same Wi‑Fi

`StayLowTests/MultiplayerNearbyTests.swift`

| ID | Case |
|---|---|
| N1 | Ask to join then play and rematch |
| N2 | No thanks |
| N3 | Joining an open game and leaving |
| N4 | Asked player who doesnt answer can be asked again |

## Performance

`StayLowTests/MultiplayerPerformanceTests.swift`

**The other player's ball**

| ID | Case |
|---|---|
| S1 | The other ball keeps to the bars on every connection |
| S5 | After bursts the other ball still sits on bars |
| S6 | Late news rolls up to a speed limit then hides |
| S7 | Without news, a ball in the air falls on for a moment |
| S8 | A ball leaves over the edge when the other phone's bar is narrower |
| S9 | A ball thrown up by a bouncy bar or the Shield stays in sight |
| S10 | A jump up with no throw between still hides |
| S11 | Late news of the next bar: it rolls off and falls there in sight (iPhone) |
| S12 | Four bars down: drawn with a clear drop, out of sight with bars in the way (iPhone) |
| S13 | Without news it lands on the next bar and waits there (iPhone) |

**Work on the phone**

| ID | Case |
|---|---|
| S2 | Redraws per second |
| S3 | Traffic and time per second with four players |
| S4 | Main thread with the real screen |

## Performance limits

Two real games, steered by bots, 60 frames a second. Connections: good (30–50 ms a message), mobile
(50–140 ms, 1 in 20 takes 250 ms) and bad (80–250 ms, 1 in 20 takes 700 ms).

| What | Before | Now | Limit in the test |
|---|---|---|---|
| Other ball faster than a ball can move, in 58 s: mobile / bad | 120 / 134 times | 0 / 0 | 0 |
| Other ball floating: mobile / bad | 0.8% / 2.8% | 0% / 0% | 0 |
| Other ball falling through a bar: bad | 3 times | 0 | 0 |
| Other ball out of sight: good / mobile / bad | 0.5% / 0.6% / 0.9% | 2.7% / 4.4% / 6.8% | 5% / 5% / 25% |
| Screen redraws a second | about 60 | 5 | 15 |
| Main thread a frame, two games and the screen | 1.27 ms | 0.61 ms | measured only |
| Server on this Mac, 10 full rooms, 95% of moves within | not measured | 9 ms | 50 ms |

Times are from a debug build in the simulator on a Mac: good for comparing, not what a phone takes.

## By hand, on two phones

| ID | Case | What to see |
|---|---|---|
| H1 | Online match, one phone on Wi‑Fi and one on mobile data | The other ball rolls on its bars; it may blink out, never flies |
| H2 | The same with voice chat on, then muted | Play stays as smooth; voices are clear |
| H3 | Walk out of Wi‑Fi range in a match | "Reconnecting…", then on again, or lost after 5 seconds |
| H4 | A phone call, or the app in the background for 3 and for 10 seconds | Back in the match after 3; lost after 10 |
| H5 | + on a friend with the app open, in a run, and closed | Prompt in the middle; small alert at the top; nothing until opened |
| H6 | Invite link from WhatsApp or Messages | Opens the app on the Join card |
| H7 | Nearby, same Wi‑Fi: found within a few seconds, Ask to Join, play, rematch | All of it with no internet too |
| H8 | Nearby with Local Network turned off for Stay Low | Says how to turn it on |
| H9 | iPhone against iPad, and a small iPhone against a large one | The other ball sits on the same bars |
| H10 | iPhone against Android | The same, both ways |
| H11 | 15 minutes of matches in a row | The phone doesn't get hot; it stays smooth |
