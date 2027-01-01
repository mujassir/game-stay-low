# Stay Low in the browser

The single-player game for `play.staylow.io`: TypeScript and a canvas, no framework. Everything runs in the player's browser; there is no server.

## Work on it

Needs Node 22 or newer.

```bash
npm install
```

```bash
npm run dev
```

`?bot` in the address of the dev server makes the runs play themselves, to look at what comes after them.

```bash
npm test
```

```bash
npm run typecheck
```

## Where things are

| Folder | What | From |
|---|---|---|
| `src/rules/` | Numbers and rules without state: the course, levels, special bars, stars, matches, hearts | `StayLow/Game/*.swift` |
| `src/engine/` | One run (`engine.ts`), computer players (`bot.ts`), a match (`match.ts`). No drawing, so it runs in tests | `GameScene.swift`, `Bot.kt`, `MatchCenter` |
| `src/draw/` | The canvas | `HurdleStyle.swift` and the other styles |
| `src/app/` | Pages, panels, steering, sound, the save | `StayLow/UI/*.swift` |

**The rules are the iPhone app's.** A rule changed there has to change here too. `test/rules.test.ts` checks the course and the levels against `android-native/reference/course-reference.json`, which the apps also use. Where iPhone and Android differ, this follows the iPhone.

The engine moves in steps of 1/60 second and the picture is drawn between two steps, so the game is the same on a 60 and a 120 Hz screen.

Progress is in `localStorage`, in this browser only (`src/app/save.ts`).

## Not here

Only in the apps: matches against people, accounts, leaderboards, missions, the daily gift, the Shop, Forge and Inventory, looks, abilities and ball weights, Head start and Auto Burst saves, and the guided first lesson. Matches here are against computer players.

## Put it online

It is a Cloudflare Worker with only files (`wrangler.jsonc`, headers in `public/_headers`). This publishes to production:

```bash
npm run deploy:production
```
