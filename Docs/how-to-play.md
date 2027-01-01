# How to Play

Built 2026-12-28 for iPhone and Android from the three ideas below, together: the guidebook is the page, learning by playing is for new players and one tap away for everyone, and the collection is its Bars page. ([#123](https://github.com/mujassir/game-stay-low/issues/123))

## What was built

- **First launch (Android):** a welcome page, then the controls, then **Learn by Playing**. Skip is always there. Finishing or skipping gives the welcome gift and starts the first Arcade run. The iPhone has Guided Practice instead, below.
- **Guidebook:** six chapters with 22 cards. A card counts as seen after 1.2 seconds on screen, or once its step is done in a lesson.
- **Learn by playing (Android):** six steps on the real play screen: roll, drop, rings, combo, Burst, then five rising bars. A pale ball shows the move until the player touches the screen. A miss starts the step again; nothing ends the lesson, and nothing in it is banked.
- **Try It:** Basics, Score and Power-ups each start only their own steps. Levels, Friends and Rings open the map, Play with Friends and the Forge.
- **Bars:** nine bars, found by reaching their zone on the map.
- **Controls (Android):** Two thumbs or One thumb is asked before the lesson, with a moving picture of each, and can be picked on the Roll card too. It is the same choice as in Settings; the words, hints and pictures follow it.

Every moving picture is a small run of the game with its real speeds, bars and points, so it can't show something the game doesn't do. With Reduce Motion on, each picture stands still at its most telling moment.

| | iPhone | Android |
|---|---|---|
| Chapters, words, bars | `Game/HowToPlay.swift` | `ui/HowToPlay.kt` |
| The moving pictures | `Game/LessonClips.swift`, `UI/LessonClipView.swift` | `ui/LessonClips.kt`, `ui/LessonClipView.kt`, `ui/HowToPlayPictures.kt` |
| The pages | `UI/TutorialView.swift` | `ui/HowToPlayPages.kt` |
| The lesson's steps | `Game/Lesson.swift`, `Game/GameScene.swift` | `engine/Lesson.kt`, `engine/GameEngine.kt` |
| Words and hints over the game | `UI/LessonOverlay.swift` | `ui/LessonOverlay.kt` |

# Guided Practice (iPhone, 2027-01-01)

Learn by playing rebuilt after feedback that it wasn't interactive or helpful, modelled on Practice: the game runs for real and a fall costs nothing. Android still has the six steps above.

![Guided Practice: ten screens](how-to-play/d-guided-practice.png)

| Goal | The game helps by | Done when |
|---|---|---|
| Drop to a lower bar | Bars stand still; a pale ball and the pressed side show the way | 2 drops |
| Stay below the red line | Bars start to rise, slowly | 5 bars |
| Land in the green half | The lower half is lit; +100 and +200 show | 3 low landings |
| Skip 2 bars in one drop | Two short bars, then a wide one, over and over | One combo |
| Tap Burst | Burst is full | One Burst |
| Now try it all | Nothing: a new player's first run | 20 seconds |

- **First launch** opens on the play screen. Finishing or skipping gives the welcome gift and starts Level 1. An invite link comes first.
- **Controls** are asked after the first two drops, in the whole lesson only.
- **A fall** says what went wrong and waits for Continue. Count so far is kept. Bars rise at 70% after the first fall on a goal, 50% after the second, and are wider.
- **Done by chance:** a combo made earlier counts for its goal. Low landings count too, but at least one is left to do with the half lit.
- **Try It** starts only its chapter's goals.
- **After three quick falls in a real run**, Game Over shows what went wrong, Practice This (only that goal), the free resume and Back to Home. A failed map level adds the same card.
- **Debug:** `-lessonDemo drop|stayLow|landLow|combo|burst|freePlay` starts at that goal.

# The three ideas

Drawn 2026-12-27 in the new Home look.

## A · Guidebook

Short chapters (Basics, Score, Power-ups, Levels, Friends, Rings) with the player's progress on each.

![Guidebook: the chapters, Score, Levels and Friends](how-to-play/a-guidebook.png)

## B · Learn by playing

The game teaches one step at a time on the real play screen: move, drop for a combo, use Burst. Skip is always there.

![Learn by playing: move, combo and Burst](how-to-play/b-learn-by-playing.png)

## C · Collection

Every bar, added when the player first meets it. Tapping one shows how it behaves.

![Collection: five bars found, four still locked](how-to-play/c-collection.png)

## Everything should move

The pictures are still. In the finished screens each one acts out its lesson in a short loop.

| Picture | What moves |
|---|---|
| A: chapters | A small loop on every chapter card |
| A: Score | The ball rolls off, falls into the green zone and +200 pops. It falls past two bars, then 2x Combo and +500 pop. It rolls through four rings, then Sweep +100 |
| A: Levels | The bar counter goes up, the ball lands on the gold bar and the flag waves. The stars fill, a heart comes back, the boss saw rises in waves |
| A: Friends | Three balls fall through the same bars, with names above them |
| B: move | The right side is pressed, the ball rolls right and drops |
| B: combo | The ball falls past three bars, 3x COMBO and +900 pop on landing |
| B: Burst | The button is tapped and every bar on the screen shatters |
| C: bars | Each found bar does its own thing: icy slides, bouncy bounces, moving moves |

- The ball only rolls and falls. It never jumps, so the arc to the gold bar in the Levels picture became a drop.
- With Reduce Motion on, each picture stays still, as drawn here.

`how-to-play/drawings` has the drawings as web pages, to copy sizes and colors from.
