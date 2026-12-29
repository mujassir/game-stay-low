// Accounts linked to a profile: Game Center, Sign in with Apple, Play Games, Google and
// email. A link gets the profile back on a new phone, and Google and email also on the
// other kind of phone. The relay keeps a keyed hash of each account's ID, nothing else
// about it. When the account already belongs to another profile, the player chooses:
// use that profile on this phone (switch), or join the two into one (merge).

import { appleRefreshToken, appleRevoke, LinkRefused, LinkUnavailable, maskEmail, methods, PROVIDERS, prove, type Provider } from "./accounts";
import { toBase64Url, utf8 } from "./bytes";
import { codeEmail } from "./codeEmail";
import type { Env } from "./env";
import { errorLog } from "./errorLog";
import { BadRequest, json, readJson, string } from "./http";
import { ring } from "./inbox";
import { deleteProfile, MAX_FRIENDS, MAX_SENT, problem, profileOf, publicProfile, type Profile } from "./profiles";
import { seal, unseal } from "./token";

/** How long the player has to choose between switch and merge. */
export const TICKET_SECONDS = 10 * 60;
export const CODE_MINUTES = 10;
export const MAX_CODE_TRIES = 5;
/** Between two codes to one phone. */
const CODE_AGAIN_MS = 60_000;
/** Phones that may be waiting on a code to the same address. */
const MAX_PHONES_PER_ADDRESS = 3;
const EMAIL = /^[^\s@]{1,64}@[^\s@.]+(\.[^\s@.]+)+$/;

const OFF = "Linking accounts isn't available yet.";
const LATER = "Couldn't check that right now. Try again in a moment.";

async function keyed(env: Env, text: string): Promise<string> {
  const key = await crypto.subtle.importKey("raw", utf8(env.LINK_SECRET!), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return toBase64Url(new Uint8Array(await crypto.subtle.sign("HMAC", key, utf8(text))));
}

/** What `links.account` holds for an account. */
export const accountHash = (env: Env, provider: Provider, id: string) => keyed(env, `${provider}:${id}`);

const isProvider = (text: string): text is Provider => (PROVIDERS as readonly string[]).includes(text);

/** The routes under /v1/links, for the player on phone `pid` with profile `me`. */
export async function handleLinks(request: Request, env: Env, path: string, pid: string, me: Profile): Promise<Response> {
  const method = request.method;
  if (path === "/v1/links" && method === "GET") return json(await listLinks(env, me.id));
  if (!env.LINK_SECRET) return problem(OFF, 503);
  if (!(await env.FRIEND_LIMIT.limit({ key: `link:${me.id}` })).success) return problem("Too many tries. Try again in a minute.", 429);

  if (path === "/v1/links/email/code" && method === "POST") return sendCode(request, env, pid);
  if (path === "/v1/links/resolve" && method === "POST") return resolve(request, env, pid, me);
  const provider = /^\/v1\/links\/([a-z]+)$/.exec(path)?.[1] ?? "";
  if (!isProvider(provider)) return problem("not found", 404);
  if (method === "DELETE") return unlink(env, me.id, provider);
  if (method === "POST") return link(request, env, pid, me, provider);
  return problem("not found", 404);
}

/**
 * GET /v1/links → {links: [{provider, since, label}], methods: [provider]}: what is linked, and what this relay can link.
 * `label`: a masked email address or the account's name, or null for a link from before labels.
 */
async function listLinks(env: Env, profile: string) {
  const rows = await env.DB.prepare("SELECT provider, created AS since, label FROM links WHERE profile = ? ORDER BY created, provider").bind(profile).all<{ provider: Provider; since: number; label: string | null }>();
  return { links: rows.results, methods: methods(env) };
}

/** What the player sees of a profile when choosing: `friends` is how many. */
async function card(env: Env, profile: Profile) {
  const friends = await env.DB.prepare("SELECT count(*) AS n FROM friends WHERE profile = ? AND state = 'friends'").bind(profile.id).first<number>("n");
  return { id: profile.id, name: profile.name, avatar: profile.avatar, friends: friends ?? 0 };
}

const profileById = (env: Env, id: string) => env.DB.prepare("SELECT id, name, findable, avatar, gender FROM profiles WHERE id = ?").bind(id).first<Profile>();

/** Nothing else leads to this profile but phone `pid`: no other phone, no linked account. */
async function onlyThisPhone(env: Env, profile: string, pid: string): Promise<boolean> {
  const other = await env.DB.prepare("SELECT 1 FROM devices WHERE profile = ?1 AND pid != ?2 UNION ALL SELECT 1 FROM links WHERE profile = ?1").bind(profile, pid).first();
  return other === null;
}

/**
 * POST /v1/links/<provider> {…proof} → {linked: true, links, methods}
 *                                    or {linked: false, found, mine, ticket}
 * The proof, by provider (src/accounts.ts):
 *   gamecenter  {playerId, publicKeyUrl, signature, salt, timestamp}
 *   apple       {identityToken, challenge, authorizationCode?}
 *   google      {idToken, challenge}
 *   playgames   {serverAuthCode}
 *   email       {code}, after POST /v1/links/email/code
 * `linked: false`: the account belongs to another profile, `found`. `mine.goes` says our own
 * profile would be deleted by a switch, as nothing else leads to it. POST /v1/links/resolve
 * with the ticket says what to do.
 */
async function link(request: Request, env: Env, pid: string, me: Profile, provider: Provider): Promise<Response> {
  if (!methods(env).includes(provider)) return problem(OFF, 503);
  const body = await readJson(request);
  let account: string;
  let label: string | null;
  if (provider === "email") {
    const checked = await checkCode(env, pid, string(body, "code", 20));
    if (checked instanceof Response) return checked;
    ({ account, label } = checked);
  } else {
    try {
      const proven = await prove(provider, body, env);
      account = await accountHash(env, provider, proven.id);
      label = proven.label;
    } catch (error) {
      if (error instanceof LinkRefused) return problem("That sign-in didn't work. Try again.", 401);
      if (error instanceof LinkUnavailable) {
        errorLog.add(pid, `link ${provider}`, error);
        return problem(LATER, 503);
      }
      throw error;
    }
  }

  const owner = () => env.DB.prepare("SELECT profile FROM links WHERE provider = ? AND account = ?").bind(provider, account).first<string>("profile");
  let linked = await owner();
  if (!linked) {
    const mine = await env.DB.prepare("SELECT 1 FROM links WHERE profile = ? AND provider = ?").bind(me.id, provider).first();
    if (mine) return problem("Another account of this kind is already linked. Remove it first.", 409);
    const code = provider === "apple" && typeof body.authorizationCode === "string" ? body.authorizationCode.slice(0, 2000) : null;
    const refresh = code ? await appleRefreshToken(env, code) : null;
    // Someone else may be linking the same account right now: the first one has it.
    await env.DB.prepare("INSERT INTO links (provider, account, profile, refresh, created, label) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING")
      .bind(provider, account, me.id, refresh, Date.now(), label)
      .run();
    linked = await owner();
  } else if (linked === me.id && label) {
    // Linked again: the name there may have changed, or the link is from before labels.
    await env.DB.prepare("UPDATE links SET label = ? WHERE provider = ? AND account = ?").bind(label, provider, account).run();
  }
  if (linked === me.id) return json({ linked: true, ...(await listLinks(env, me.id)) });
  const found = linked ? await profileById(env, linked) : null;
  if (!found) return problem(LATER, 503);
  const expires = Math.floor(Date.now() / 1000) + TICKET_SECONDS;
  return json({
    linked: false,
    found: await card(env, found),
    mine: { ...(await card(env, me)), goes: await onlyThisPhone(env, me.id, pid) },
    ticket: await seal(env.TOKEN_SECRET, `l1.${expires}.${pid}.${provider}.${account}`),
  });
}

/**
 * POST /v1/links/resolve {ticket, action: "switch" | "merge", keep?: "mine" | "found"}
 *   → {linked: true, profile, links, methods, leftOut?}
 * switch: this phone uses the found profile from now on. Ours is deleted when nothing else leads to it.
 * merge: the two become one, with the ID, name and avatar of `keep`. `leftOut`: friends that didn't fit.
 * The app must save its profile again afterwards, so its secret gets the new profile back.
 */
async function resolve(request: Request, env: Env, pid: string, me: Profile): Promise<Response> {
  const body = await readJson(request);
  const action = body.action;
  if (action !== "switch" && action !== "merge") throw new BadRequest("bad action");
  if (action === "merge" && body.keep !== "mine" && body.keep !== "found") throw new BadRequest("bad keep");
  const text = await unseal(env.TOKEN_SECRET, string(body, "ticket", 1000));
  const [version, expires, phone, provider, account] = text?.split(".") ?? [];
  if (version !== "l1" || phone !== pid || !(Number(expires) >= Date.now() / 1000)) return problem("That took too long. Sign in again.", 401);

  const linked = await env.DB.prepare("SELECT profile FROM links WHERE provider = ? AND account = ?").bind(provider, account).first<string>("profile");
  const found = linked ? await profileById(env, linked) : null;
  if (!found) return problem("That profile is gone. Sign in again.", 409);
  if (found.id === me.id) return json({ linked: true, profile: publicProfile(me), ...(await listLinks(env, me.id)) });

  let kept = found;
  let leftOut = 0;
  if (action === "switch") {
    const goes = await onlyThisPhone(env, me.id, pid);
    await env.DB.prepare("UPDATE devices SET profile = ? WHERE pid = ? AND profile = ?").bind(found.id, pid, me.id).run();
    if (goes) await deleteProfile(env, me.id);
  } else {
    kept = body.keep === "mine" ? me : found;
    leftOut = await merge(env, kept.id, kept === me ? found.id : me.id);
  }
  // Their other phones, and friends who had either on screen.
  for (const profile of [me.id, found.id]) ring(env, profile);
  const now = (await profileOf(env, pid)) ?? kept;
  return json({ linked: true, profile: publicProfile(now), ...(await listLinks(env, now.id)), ...(action === "merge" ? { leftOut } : {}) });
}

/** DELETE /v1/links/<provider> → {links, methods} */
async function unlink(env: Env, profile: string, provider: Provider): Promise<Response> {
  const refresh = await env.DB.prepare("SELECT refresh FROM links WHERE profile = ? AND provider = ?").bind(profile, provider).first<string | null>("refresh");
  await env.DB.prepare("DELETE FROM links WHERE profile = ? AND provider = ?").bind(profile, provider).run();
  if (refresh) await appleRevoke(env, refresh);
  return json(await listLinks(env, profile));
}

/** A profile goes: tells Apple, and gives what to delete with it. Before `devices`, which says which phones are its. */
export async function forgetLinks(env: Env, profile: string): Promise<D1PreparedStatement[]> {
  const apple = await env.DB.prepare("SELECT refresh FROM links WHERE profile = ? AND refresh IS NOT NULL").bind(profile).all<{ refresh: string }>();
  for (const { refresh } of apple.results) await appleRevoke(env, refresh);
  return [
    env.DB.prepare("DELETE FROM links WHERE profile = ?").bind(profile),
    env.DB.prepare("DELETE FROM email_codes WHERE pid IN (SELECT pid FROM devices WHERE profile = ?)").bind(profile),
  ];
}

// MARK: Email

/** " Me@Example.com " and "me@example.com" are one address. Null when it can't be one. */
export function cleanEmail(text: string): string | null {
  const email = text.trim().toLowerCase();
  return email.length <= 254 && EMAIL.test(email) ? email : null;
}

const codeHash = (env: Env, pid: string, code: string) => keyed(env, `code:${pid}:${code}`);

/** POST /v1/links/email/code {email} → {}: sends a 6-digit code there. Of the address only a masked form is kept ("mu•••r@gmail.com"). */
async function sendCode(request: Request, env: Env, pid: string): Promise<Response> {
  if (!env.EMAIL || !env.EMAIL_FROM) return problem(OFF, 503);
  const email = cleanEmail(string(await readJson(request), "email", 300));
  if (!email) return problem("That isn't an email address.", 400);
  const now = Date.now();
  const account = await accountHash(env, "email", email);
  const [last, waiting] = await Promise.all([
    env.DB.prepare("SELECT sent FROM email_codes WHERE pid = ?").bind(pid).first<number>("sent"),
    env.DB.prepare("SELECT count(*) AS n FROM email_codes WHERE account = ? AND pid != ? AND sent > ?").bind(account, pid, now - CODE_MINUTES * 60_000).first<number>("n"),
  ]);
  // Nobody gets a stream of our emails from one phone, or from many.
  if ((last !== null && last > now - CODE_AGAIN_MS) || waiting! >= MAX_PHONES_PER_ADDRESS) {
    return problem("Wait a minute before asking for another code.", 429);
  }
  const code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 1_000_000).padStart(6, "0");
  await env.DB.prepare("INSERT OR REPLACE INTO email_codes (pid, account, code_hash, tries, sent, label) VALUES (?, ?, ?, 0, ?, ?)")
    .bind(pid, account, await codeHash(env, pid, code), now, maskEmail(email))
    .run();
  try {
    await env.EMAIL.send({ to: email, from: env.EMAIL_FROM, ...codeEmail(code, CODE_MINUTES) });
  } catch (error) {
    await env.DB.prepare("DELETE FROM email_codes WHERE pid = ? AND sent = ?").bind(pid, now).run();
    errorLog.add(pid, "email code", error);
    return problem("Couldn't send the email. Check the address and try again.", 502);
  }
  return json({});
}

/** The account the code proves, or what to tell the player. A right code works once. */
async function checkCode(env: Env, pid: string, typed: string): Promise<{ account: string; label: string | null } | Response> {
  const code = typed.replace(/\s/g, "");
  const row = await env.DB.prepare("SELECT account, code_hash, tries, sent, label FROM email_codes WHERE pid = ?").bind(pid).first<{ account: string; code_hash: string; tries: number; sent: number; label: string | null }>();
  if (!row || row.sent < Date.now() - CODE_MINUTES * 60_000 || row.tries >= MAX_CODE_TRIES) {
    return problem("That code has expired. Ask for a new one.", 401);
  }
  if (!/^[0-9]{6}$/.test(code) || (await codeHash(env, pid, code)) !== row.code_hash) {
    await env.DB.prepare("UPDATE email_codes SET tries = tries + 1 WHERE pid = ?").bind(pid).run();
    return problem("That code isn't right.", 401);
  }
  // Only the request that takes the row away may use it.
  const used = await env.DB.prepare("DELETE FROM email_codes WHERE pid = ? AND code_hash = ?").bind(pid, row.code_hash).run();
  return used.meta.changes > 0 ? { account: row.account, label: row.label } : problem("That code has expired. Ask for a new one.", 401);
}

// MARK: Two profiles into one

/**
 * Everything of profile `gone` becomes `kept`'s, in one step; `gone` and its ID are no more.
 * Returns how many of `gone`'s friends and requests didn't fit.
 *   Friends     both lists; for a player on both, the closer tie wins, and a request each way makes friends.
 *               Nicknames and pins: `kept`'s first. Past MAX_FRIENDS (and MAX_SENT), `gone`'s newest stay out.
 *   Blocks      both lists, and a block ends a friendship.
 *   Invites     `gone`'s are dropped: they last minutes.
 *   Reports     follow to `kept`, and so do suspensions, which go by phone.
 *   Links       one account of each kind: `kept`'s stays where both have one.
 */
export async function merge(env: Env, kept: string, gone: string): Promise<number> {
  const q = (sql: string, ...values: unknown[]) => env.DB.prepare(sql).bind(...values);
  // Sign in with Apple links that won't move over.
  const dropped = await q(
    "SELECT refresh FROM links WHERE profile = ?1 AND provider = 'apple' AND refresh IS NOT NULL AND EXISTS (SELECT 1 FROM links WHERE profile = ?2 AND provider = 'apple')",
    gone, kept,
  ).all<{ refresh: string }>();

  const blockedEitherWay = "(SELECT blocked FROM blocks WHERE profile = ?1 UNION SELECT profile FROM blocks WHERE blocked = ?1)";
  const fromGone = (column: string) => `(SELECT g.${column} FROM friends g WHERE g.profile = ?2 AND g.friend = friends.friend)`;
  const count = q("SELECT count(*) AS n FROM friends WHERE profile = ?", gone);
  /** `gone`'s oldest of one kind stay, as many as `kept` has room for. */
  const fit = (state: string, max: number) =>
    q(
      `DELETE FROM friends WHERE profile = ?2 AND state = ?3 AND friend NOT IN (
         SELECT friend FROM friends WHERE profile = ?2 AND state = ?3 ORDER BY since, friend
         LIMIT max(0, ?4 - (SELECT count(*) FROM friends WHERE profile = ?1 AND state = ?3)))`,
      kept, gone, state, max,
    );

  const steps = [
    // Blocks, from either side. Nobody blocks themself.
    q("UPDATE OR IGNORE blocks SET profile = ?1 WHERE profile = ?2", kept, gone),
    q("UPDATE OR IGNORE blocks SET blocked = ?1 WHERE blocked = ?2", kept, gone),
    q("DELETE FROM blocks WHERE profile = ?2 OR blocked = ?2 OR (profile = ?1 AND blocked = ?1)", kept, gone),

    // Friends. First what can't stay: the two with each other, and anyone blocked.
    q("DELETE FROM friends WHERE (profile = ?1 AND friend = ?2) OR (profile = ?2 AND friend = ?1)", kept, gone),
    q(`DELETE FROM friends WHERE (profile IN (?1, ?2) AND friend IN ${blockedEitherWay}) OR (friend IN (?1, ?2) AND profile IN ${blockedEitherWay})`, kept, gone),
    // A player on both lists: friends if either was, or if one asked them and they asked the other.
    q(
      `UPDATE friends SET state = 'friends' WHERE profile = ?1 AND state != 'friends'
         AND EXISTS (SELECT 1 FROM friends g WHERE g.profile = ?2 AND g.friend = friends.friend AND (g.state = 'friends' OR g.state != friends.state))`,
      kept, gone,
    ),
    q(`UPDATE friends SET nickname = coalesce(nickname, ${fromGone("nickname")}), pinned = max(pinned, coalesce(${fromGone("pinned")}, 0)) WHERE profile = ?1`, kept, gone),
    q("DELETE FROM friends WHERE profile = ?2 AND friend IN (SELECT friend FROM friends WHERE profile = ?1)", kept, gone),
    // The rest of `gone`'s come over, while there's room.
    count,
    fit("friends", MAX_FRIENDS),
    fit("sent", MAX_SENT),
    count,
    q("UPDATE friends SET profile = ?1 WHERE profile = ?2", kept, gone),
    // The other players' side of each tie: theirs keeps their own nickname and pin.
    q("UPDATE OR IGNORE friends SET friend = ?1 WHERE friend = ?2", kept, gone),
    q("DELETE FROM friends WHERE friend = ?", gone),
    q("DELETE FROM friends WHERE friend = ?1 AND profile NOT IN (SELECT friend FROM friends WHERE profile = ?1)", kept),
    q(
      `UPDATE friends SET state = (SELECT CASE k.state WHEN 'sent' THEN 'received' WHEN 'received' THEN 'sent' ELSE 'friends' END
                                   FROM friends k WHERE k.profile = ?1 AND k.friend = friends.profile)
       WHERE friend = ?1`,
      kept,
    ),

    q("DELETE FROM invites WHERE profile = ?1 OR sender = ?1", gone),
    q("DELETE FROM asks WHERE profile = ?1 OR sender = ?1", gone),
    q("DELETE FROM pushes WHERE profile = ?1 OR sender = ?1", gone),
    q("UPDATE OR IGNORE reports SET reported = ?1 WHERE reported = ?2", kept, gone),
    q("UPDATE OR IGNORE reports SET reporter = ?1 WHERE reporter = ?2", kept, gone),
    q("DELETE FROM reports WHERE reporter = ?1 OR reported = ?1 OR reporter = reported", gone),
    q("UPDATE OR IGNORE links SET profile = ?1 WHERE profile = ?2", kept, gone),
    q("DELETE FROM links WHERE profile = ?", gone),
    // Phones, and with them push tokens, recently played and suspensions.
    q("UPDATE devices SET profile = ?1 WHERE profile = ?2", kept, gone),
    q("INSERT OR IGNORE INTO retired_ids (id, joined, since) VALUES (?, ?, ?)", gone, kept, Date.now()),
    q("DELETE FROM profiles WHERE id = ?", gone),
  ];
  const results = await env.DB.batch<{ n: number }>(steps);
  for (const { refresh } of dropped.results) await appleRevoke(env, refresh);
  const counted = steps.flatMap((step, index) => (step === count ? [results[index].results[0]?.n ?? 0] : []));
  return counted[0] - counted[1];
}
