# Stay Low relay (#62)

A Cloudflare Worker for online multiplayer. It gives each phone an anonymous player ID, with App Attest and no sign-in screen. It also runs one room per invite code, where a Durable Object passes Stay Low's `NetMsg` lines between the captain and up to three guests. The match logic stays in the app (`NearbyMatch`), exactly as with Play Nearby.

| | |
|---|---|
| Production | `https://relay.staylow.io` (Release builds); `https://relay.mujassir.com` for older versions |
| Staging | `https://relay-staging.staylow.io`, also `https://relay-staging.mujassir.com` (Debug builds; simulators may use the dev sign-in) |
| Local | `npm run dev`, then launch the app with `-relayURL http://127.0.0.1:8787` |

## Develop

```bash
cd Server/relay
npm install --legacy-peer-deps
npm test          # vitest in the Workers runtime: App Attest, tokens, rooms over real WebSockets
npm run typecheck
npm run dev       # local relay; TOKEN_SECRET comes from .dev.vars (not committed)
```

## Deploy

Both environments need a token secret, set once:

```bash
npx wrangler secret put TOKEN_SECRET --env staging
npx wrangler secret put TOKEN_SECRET --env production
```

Then deploy:

```bash
npm run deploy:staging
npm run deploy:production
```

`routes` in `wrangler.jsonc` add the `relay(-staging).mujassir.com` custom domains, and the same names on `staylow.io`, with DNS on Cloudflare. Both names reach the same relay, players and rooms. Older versions of the apps use mujassir.com, so keep those. To change only the domains, without restarting the relay and cutting off games, run `npx wrangler triggers deploy --env production`. Changing `TOKEN_SECRET` signs every player out once; their next connection signs in again without them noticing.

## HTTP API

| Call | Body | Answer |
|---|---|---|
| `GET /v1/challenge` | | `{challenge}`, good for 5 minutes, signed and not stored |
| `POST /v1/player` | `{keyId, attestation, challenge}` (base64) | `{playerId, token, expiresAt}`: registers a new App Attest key |
| `POST /v1/token` | `{keyId, assertion, challenge}` (base64) | A new token for a registered key; the assertion counter must go up |
| `POST /v1/player/android` | `{publicKey, integrityToken, challenge, signature}` (base64) | Registers an Android phone's key, vouched for by Play Integrity. 503 until it's set up (below) |
| `POST /v1/token/android` | `{keyId, challenge, signature}` (base64) | A new token for a registered Android key; each challenge works once |
| `POST /v1/player/dev` | `{deviceId}` | A token without App Attest. Only where `ALLOW_DEV_PLAYERS` is `"true"` (local and staging) |
| `GET /v1/rooms/<CODE>?role=host\|guest&member=<id>` | WebSocket upgrade, `Authorization: Bearer <token>` (or `?token=`) | The room socket |

Codes match `^[ABCDEFGHJKMNPQRSTUVWXYZ]{3}[2-9]{3}$`, as `OnlineMatchmaker.makeCode()` makes them. Tokens last 30 days. The app attests over SHA-256 of the challenge's UTF-8 bytes. The server checks the attestation as Apple's "Validating apps that connect to your server" describes: chain to Apple's App Attestation root, nonce, key ID, app ID `KMW97A6XG2.com.mujassir.staylow`, counter 0, environment and credential ID.

### Android sign-in (Play Integrity)

Android's stand-in for App Attest: a key that can't leave the phone, and Google's word that the app
came from Google Play and the phone is genuine. It is off, and answers 503, until all three are set:

| Setting | Where |
|---|---|
| `ANDROID_PACKAGE` | `wrangler.jsonc`, already `com.mujassir.staylow` |
| `ANDROID_CERTIFICATES` | `wrangler.jsonc`: SHA-256 of Play's app signing certificate (Play Console, App integrity) as base64url without `=`. Several with commas |
| `PLAY_SERVICE_ACCOUNT` | Secret: the JSON key of a service account in the Google Cloud project linked to the app, with the Play Integrity API turned on |

```bash
npx wrangler secret put PLAY_SERVICE_ACCOUNT --env production
```

Play Console shows the certificate as hex with colons. This turns it into what goes in `ANDROID_CERTIFICATES`:

```bash
echo "AA:BB:…" | tr -d ':' | xxd -r -p | base64 | tr '+/' '-_' | tr -d '='
```

## Room wire protocol

Text frames, one `NetMsg` JSON line per frame, without the newline.

| From | Frame | What happens |
|---|---|---|
| guest | `<line>` | The captain gets `<peer> <line>` |
| captain | `<peer> <line>` | That guest gets `<line>` |
| captain | `* <line>` | Every guest gets `<line>` |
| relay → captain | `!{"t":"hosting","code":"UYU234"}` | The room is yours |
| relay → captain | `!{"t":"join","peer":"g1a2B"}` / `!{"t":"left","peer":…}` | A guest came or went |
| relay → captain | `!{"t":"join","peer":"g1a2B","copies":true}` | The same, and the relay gives this guest the other guests' balls: see below |
| relay → guest | `!{"t":"welcome","peer":"g1a2B"}` | You're in; say hello |
| relay → everyone | `!{"t":"players","players":[{"member","id"}]}` | When someone joins: each player's id in the game and their public player ID, to report or block them |
| relay → guest | `!{"t":"hostLeft"}` then close 4001 | The captain left; the room is gone |
| relay → anyone | `!{"t":"error","error":"notFound"\|"full"\|"taken"}` then close 4004 / 4029 / 4009 | No captain, already 3 guests, or another player's code |
| relay → anyone | `!{"t":"error","error":"noProfile"\|"suspended"\|"unavailable"}` then close 4003 | They need a profile first, are banned, or they and someone in the room are blocked |
| captain | `!{"t":"close"}` | Closes the room for everyone |
| captain | `!{"t":"kick","peer":"g1a2B"}` | That guest is out, as if the captain left |

**Copies.** An app that connects with `&copies=1` takes the other guests' `{"ball":…}` lines straight from the relay, so they don't go through the captain's phone. The captain still gets them all. It happens only between a captain and a guest that both asked; the captain passes balls on to any other guest, as before. A ball is copied only if its `from` is the sender's own `member`. All other messages go through the captain. A copied ball says nothing about the captain, so a guest doesn't count it as a sign the captain is still there.

Frames over 8 KB close the socket (4013). A captain reconnecting with the same player ID replaces their old socket (4002), and the old guests are let go. A room stores nothing; it disappears when its last socket closes.

## Costs

See issue #62. A live match never hibernates (ball updates every 67 ms), so time used is most of the bill. The ways the issue lists to keep it down apply here: close rooms when a match ends, keep lobbies short, and set a billing alert.

## Voice chat (#63)

Voice goes through a Cloudflare Realtime SFU app. The relay keeps the app secret and makes
every SFU call; clients (iOS and Android, over plain HTTPS and WebRTC) do WebRTC with
`rtc.live.cloudflare.com` and use `stun:stun.cloudflare.com:3478`. One PeerConnection per
player: it publishes a `mic` track and receives the others'.

The relay adds `usedtx=1` to every SDP from the SFU (`src/quietVoice.ts`), so a phone sends about
a tenth of the data while its player is silent or muted. No app change is needed.

All `POST /v1/rooms/<CODE>/voice/<action>` with `Authorization: Bearer <token>`. Only players
connected to the room may use them, and only with the room's own sessions.

| action | body | reply |
| --- | --- | --- |
| `publish` | `{offer, mid, member}` | `{session, answer}` (new session with our mic) |
| `subscribe` | `{session, publishers: [session…]}` | `{offer?, tracks: [{session, mid}]}` |
| `answer` | `{session, answer}` | `{}` (our answer to the SFU's offer) |
| `leave` | `{}` | `{}` |

`member` is the player's game id (`MatchPlayer.id`). The room tells every socket who is in
voice with `!{"t":"voice","peers":[{"member","session"}]}`, on each change and to a guest
who just joined. Leaving the room leaves voice. Without `REALTIME_APP_ID` and
`REALTIME_APP_SECRET` the routes answer 503.

Setup: create an app in the dashboard (Realtime → Serverless SFU), put its App ID in
`REALTIME_APP_ID` for the environment, and the secret with
`npx wrangler secret put REALTIME_APP_SECRET --env staging` (or `production`).

## Profiles, friends and safety (#71, #66)

Kept in D1 (`DB`, schema in `migrations/`). A profile has a public, unique 8-character player
ID (3 letters and 3 numbers, shown as `HAF-648`; every other ID is golden and kept back, see `src/goldenIds.ts`; some players have a mixed 6, `7KQ-M2X`, and players from before 2027 have 8, `7KQ4-M2XP`) and a name that may repeat. It belongs to the player, not the App
Attest key: the phone keeps a secret in its Keychain that gets the profile back after a
reinstall. The relay's own player ids are never sent to other players.

All with `Authorization: Bearer <token>`. Errors are `{error}`, in words the app can show.

| Call | Body | Answer |
|---|---|---|
| `POST /v1/profile` | `{secret, name?, findable?, avatar?, gender?}` | `{id, name, findable, avatar, gender, nameRefused?}`: makes, gets back or changes our profile |
| `DELETE /v1/profile` | | Deletes it, with friends, blocks, recent players and the reports it sent |
| `POST /v1/players/search` | `{query}` | `{players: [{id, name, avatar, relation}]}`: exactly one by ID, or up to 20 whose name starts with it |
| `GET /v1/friends` | | `{friends: [{id, name, avatar, gender, nickname, pinned, state, online}]}` (`gender` and `online` for friends only), `state`: `friends`, `sent` or `received` |
| `POST /v1/friends/<ID>` | | `{state}`: asks, or accepts their request |
| `PATCH /v1/friends/<ID>` | `{nickname?, pinned?}` | Only we see these |
| `DELETE /v1/friends/<ID>` | | Removes, declines or takes back |
| `GET /v1/recent` | | `{players: [{id, name, avatar, relation, played, online}]}`: shared an online room in the last 30 days |
| `POST /v1/invites/<ID>` | `{code}` | Asks a friend, or someone from an online game in the last 30 days, into the room with this code. Good for 5 minutes, or up to 30 while they are in a game or another team and the sender is still online |
| `GET /v1/invites` | | `{invites: [{id, name, avatar, code, friend}], requests: [{id, name, avatar}], sent: [{id, code, status}], slow}`: games and friend requests waiting for an answer, and how those we asked stand: `invited`, `playing`, `team`, `declined` or `offline` (#98). With `/v1/inbox` open the iPhone app asks every 30 seconds. Without it, every second on the multiplayer screens, every 2 on others and every 5 in a run; with `slow: true` (over 60,000 checks today) every 5 everywhere. This also shows the player online, for 75 seconds |
| `GET /v1/inbox` | WebSocket | The live line, one Durable Object per profile (`src/inbox.ts`). The relay sends `{invites, requests, sent}` as above whenever they change; the app sends nothing but WebSocket pings. Opening it shows the player online; closing the player's last one, as the iPhone app does when it is closed, ends that at once |
| `POST /v1/invites` | `{status}` | `free`, `playing` or `team`: the app says it while an invite waits, whenever it changes. Only those who invited us see it |
| `DELETE /v1/invites/<ID>` | | Answers that friend's invite. With `?declined=1` it was a no, and they are told |
| `DELETE /v1/invites/<ID>/sent` | | Takes back our own invite to that friend |
| `POST /v1/game` | `{game}` | `open`, `playing` (a match is on, with a place in the next one), `full` or `none`: the online team this player is in, said when the app starts and whenever it changes. Friends and recent players see it as `game` in `/v1/friends` and `/v1/recent`, while the player is online |
| `POST /v1/asks/<ID>` | | Asks to join that player's team, one at a time. Good for 5 minutes, or up to 30 while their match is on. 409 when the team is full or gone; 429 for a minute after a no. `GET /v1/invites` and the live line then have `asks: [{id, name, publicName, avatar, friend}]` for them and `asked: [{id, status}]` for us: `asked`, `playing`, `accepted`, `declined`, `full` or `gone` |
| `DELETE /v1/asks/<ID>?answer=yes` | | Our answer to that player, `yes` or `no`. After a yes the app sends them an ordinary invite, which ends the ask |
| `DELETE /v1/asks/<ID>/sent` | | Takes back our own ask |
| `PUT /v1/push` | `{platform, token, invites, friends, strangers}` | Where to reach this phone (`apns`, `apns-sandbox` or `fcm`) and what its player wants: friends' invites, friend requests and answers, invites from recent players who aren't friends |
| `DELETE /v1/push` | | No more notifications on this phone |
| `GET /v1/blocks` | | `{players: [{id, name, avatar}]}` |
| `POST` / `DELETE /v1/blocks/<ID>` | | Blocks / unblocks. Neither can find or ask the other, or join a room the other is in |
| `POST /v1/reports/<ID>` | `{reason}` | `name`, `voice`, `cheating` or `other`; kept 90 days (a daily cron clears old ones) |

Blocks don't yet keep players out of each other's Quick Match groups (#66). Rooms need a profile, so every
player in one can be reported and blocked. A new profile can't be found by name until the player turns it on.

### Push notifications

`npm run dev` can't reach Apple, which speaks only HTTP/2: try iPhone notifications on staging.

`src/push.ts` tells phones without the game open about a game invite, a friend request, or a yes to
one. It goes straight to Apple and Google. Each is off until its secrets are set:

| Secret | What |
|---|---|
| `APNS_KEY` | The text of the `.p8` file of an APNs key (developer.apple.com, Keys), for both Sandbox and Production |
| `APNS_KEY_ID` | That key's ID |
| `FCM_SERVICE_ACCOUNT` | The JSON key of a service account that may send with Firebase Cloud Messaging |

```bash
npx wrangler secret put APNS_KEY --env staging < AuthKey_XXXXXXXXXX.p8
npx wrangler secret put APNS_KEY_ID --env staging
npx wrangler secret put FCM_SERVICE_ACCOUNT --env staging < service-account.json
```

An invite's notification runs out with the invite. The same player can cause one invite notification
a minute and one of each friend kind a day for the same person, and 20 in an hour in all. Tokens Apple or Google call dead are
deleted, and so are those not saved again for 60 days.

### Linked accounts

`src/links.ts` links outside accounts to a profile, so it comes back on a new phone; Google and email
also carry it between iPhone and Android. The relay keeps a keyed hash of each account's ID or email
address, never the ID or address. Progress (levels, gems, ranks) is not part of a profile and doesn't move.

| Call | Body | What |
|---|---|---|
| `GET /v1/links` | | `{links: [{provider, since, label}], methods: [provider]}`: what is linked, and what this relay can link. `label` says which account: a masked email address (`mu•••r@gmail.com`) or its name there; null for a link from before labels |
| `POST /v1/links/<provider>` | the proof, below | `{linked: true, links, methods}`, or `{linked: false, found, mine, ticket}` when the account is on another profile |
| `POST /v1/links/email/code` | `{email}` | Sends a 6-digit code: 10 minutes, 5 tries, one a minute per phone |
| `POST /v1/links/resolve` | `{ticket, action, keep?}` | `switch`: this phone uses the found profile. `merge`: the two become one, with the ID, name and avatar of `keep` (`mine` or `found`). `{linked: true, profile, links, methods, leftOut?}` |
| `DELETE /v1/links/<provider>` | | Removes the link |

| Provider | Phones | Proof | Checked against |
|---|---|---|---|
| `gamecenter` | iPhone | `{playerId, publicKeyUrl, signature, salt, timestamp}` from GameKit's `fetchItems(forIdentityVerificationSignature:)`, with `teamPlayerID` | Apple's certificate at `static.gc.apple.com` |
| `apple` | iPhone | `{identityToken, challenge, authorizationCode?}` | Apple's keys, our bundle ID |
| `playgames` | Android | `{serverAuthCode}` from `requestServerSideAccess` | Google, with the web client's secret |
| `google` | both | `{idToken, challenge}` | Google's keys, `GOOGLE_CLIENT_IDS` |
| `email` | both | `{code}` | The code we sent |

For `apple` and `google` the app takes a challenge from `GET /v1/challenge` and gives it to the sign-in as
its nonce, as it is. A ticket is good for 10 minutes, on the phone it was made for. After a switch or merge
the app saves its profile again (`POST /v1/profile`), so its secret gets the new profile back.

A switch deletes the profile the phone leaves when no other phone or link leads to it (`mine.goes`). A merge
joins friends (the closer tie wins; past the limits the newest of the profile that goes stay out, counted in
`leftOut`), blocks (a block ends a friendship), reports, links (one account of each kind: the kept profile's
stays) and phones, with their suspensions. The ID that goes is kept in `retired_ids` and never given out again.

Linking is off until `LINK_SECRET` is set, and each kind until its own settings are:

| Setting | What |
|---|---|
| `LINK_SECRET` (secret) | Keys the hashes. Make it once (`openssl rand -base64 32`) and **never change it**: every link would be lost |
| `GOOGLE_CLIENT_IDS` (var) | The OAuth client IDs of the iPhone app, the Android app and the web client, with commas |
| `PLAY_GAMES_CLIENT_ID` (var), `PLAY_GAMES_CLIENT_SECRET` (secret) | The web client Play Games makes server codes for |
| `APPLE_SIGNIN_KEY`, `APPLE_SIGNIN_KEY_ID` (secrets) | A Sign in with Apple key's `.p8` text and ID. Links work without them, but only with them does Apple hear when a link or profile is deleted, as App Store rule 5.1.1(v) asks |
| `EMAIL` (`send_email` binding), `EMAIL_FROM` (var) | Cloudflare Email Service, with staylow.io onboarded to it, and the sender, e.g. `noreply@staylow.io`. Sending to any address needs the Workers Paid plan |

```jsonc
// wrangler.jsonc, in each environment that sends codes:
"send_email": [{ "name": "EMAIL" }],
```

Game Center and Sign in with Apple need no settings. The checks for Play Games and Game Center are written
from Apple's and Google's documentation and tested against stand-ins: try each against the real service on
staging before production.

### Database

Each environment has its own. Create it once, add the `database_id` it prints to
`wrangler.jsonc`, then apply the migrations before deploying code that needs them:

```bash
npx wrangler d1 create staylow-staging
npx wrangler d1 migrations apply DB --env staging --remote
npx wrangler d1 migrations apply DB --local     # for npm run dev
```

### Reports

```bash
npx wrangler d1 execute DB --env staging --remote --command \
  "SELECT reported, reported_name, reason, count(*) AS n, datetime(max(created)/1000, 'unixepoch') AS last FROM reports GROUP BY reported, reason ORDER BY n DESC"
```

To suspend a player (`7KQ4M2XP`): no rooms, friends or profile, on any of their phones, also
after they delete it. To undo, `DELETE FROM bans` for the same `pid`s.

```bash
npx wrangler d1 execute DB --env staging --remote --command \
  "INSERT OR IGNORE INTO bans (pid, since) SELECT pid, unixepoch() * 1000 FROM devices WHERE profile = '7KQ4M2XP'"
```
