# Stay Low admin portal

For the people who run Stay Low, at `https://staylow.io/admin`. A Cloudflare Worker with a small React app. It works on the relay's own database (`../Server/relay`), so changes count without touching or redeploying the relay.

| Page | What it does |
|---|---|
| Dashboard | Online now, players, activity, new players and reports by day |
| Players | Search by any part of a name or ID, and filter |
| A player | Edit name, avatar and "can be found by name"; change ID; phones signed in and linked accounts; recovery; suspend; delete; friends, blocks, recent players, reports, notes, and what admins did |
| Reports | One entry per reported player, until reviewed or reported again |
| Suspensions | Every suspended phone, also of deleted players |
| Player IDs | Is an ID golden, free or taken; free plain IDs |
| System | The relay's health, database counts, invite checks against the daily limit |
| Admins | Add, remove, change roles, end sessions. System admins only |
| Audit log | Every change and sign-in, kept a year. System admins only |

## Accounts without passwords

The game has no passwords, for players or here.

- **"Password reset" for a player** is *Move to a new phone*. They open the game on the new phone and tell us the ID it shows. That phone gets their old profile, and the old phones are signed out. A player who linked an account (Game Center, Apple, Google and so on) can do this alone in the game.
- **Sessions** are the phones signed in. *Sign out all* also makes the phone's kept secret useless, so a reinstall doesn't bring the profile back. A linked account still does: remove it too if it isn't the player's. A signed-out phone gets a new, empty profile.
- **Admins** get a 6-digit code by email: one use, 10 minutes, 5 tries, 6 codes an hour, only in the browser that asked. A session ends after a day unused, or 7 days.

## Roles

Each can do what the ones before it can (`worker/roles.ts`; the Worker checks every call).

| Role | Can |
|---|---|
| `viewer` | See everything but the last two pages |
| `moderator` | Names, reports, suspensions, notes |
| `admin` | IDs, phones, recovery, friends, blocks, deleting players |
| `system_admin` | Admins, their sessions, the audit log |

## Develop

```bash
cd web-admin
npm install
npm run db:seed     # local databases, with made-up players
npm run dev         # http://localhost:8787/admin/
npm test
npm run typecheck
```

Sign in as `dev@example.com`. The code is in the subject of the mail that `npm run dev` prints.

When the relay's tables change, a test here fails until `ID_COLUMNS` and `forgetProfile` in `worker/players.ts` have been looked at.

## Deploy

Not deployed yet. Changes made in production are to real players.

Once:

1. Email. The Worker sends from `admin@staylow.io`, so staylow.io needs Cloudflare Email Routing or Email Sending turned on. With Email Routing alone, each admin's address must be a verified destination address (dashboard, Email, Destination addresses).
2. Create the portal's database, and put the `database_id` it prints in `wrangler.jsonc` in place of `REPLACE_WITH_STAYLOW_ADMIN_ID`:

   ```bash
   npx wrangler d1 create staylow-admin
   ```

3. Make its tables. Only ever for `ADMIN`: the relay looks after `GAME`.

   ```bash
   npx wrangler d1 migrations apply ADMIN --env production --remote
   ```

4. Add the first system admin, in lower case. The others are added in the portal.

   ```bash
   npx wrangler d1 execute ADMIN --env production --remote --command "INSERT INTO admins (email, role, created) VALUES ('you@example.com', 'system_admin', unixepoch() * 1000)"
   ```

Then, and for every new version:

```bash
npm run deploy:production
```

The production relay's database must have all the relay's migrations (up to `0011_links.sql`), or players' pages fail.

If the relay has the `APPLE_SIGNIN_KEY` and `APPLE_SIGNIN_KEY_ID` secrets, set them here as well (`npx wrangler secret put <name> --env production`): with them Apple hears when deleting a player or a link here ends a Sign in with Apple link, as App Store rule 5.1.1(v) asks.

It takes only `staylow.io/admin` and `staylow.io/admin/*`; the rest stays with the website. The two share an origin, so a script on the website could act as a signed-in admin: keep third-party scripts off staylow.io.

If no code arrives, `npx wrangler tail --env production` shows "login code not sent" and why. The sign-in page can't say, or it would tell strangers who is an admin.
