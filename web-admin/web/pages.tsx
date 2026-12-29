import { useContext, useState, type FormEvent } from "react";
import { ROLES } from "../worker/roles";
import { api, count, date, plural, showId, time, type Entry, type Person } from "./api";
import { App, DayChart, Loading, PersonLink, useAsk, useLoad, useMay } from "./ui";

interface Stats {
  players: number;
  new_today: number;
  new_week: number;
  online: number;
  in_team: number;
  active_day: number;
  active_week: number;
  suspended: number;
  open_reports: number;
  push: { iphone: number; android: number };
  new_players: { day: number; n: number }[];
  reports: { day: number; n: number }[];
}

export function Dashboard() {
  const { data: s, error, reload } = useLoad<Stats>("stats");
  if (!s) return <Loading error={error} />;
  const tiles: [name: string, value: number, note: string, link?: string][] = [
    ["Online now", s.online, `${count(s.in_team)} in an online team`, "#/players?filter=online"],
    ["Reports to review", s.open_reports, s.open_reports === 1 ? "player" : "players", "#/reports"],
    ["Players", s.players, `${count(s.new_today)} new today, ${count(s.new_week)} in 7 days`, "#/players"],
    ["Active in 24 hours", s.active_day, `${count(s.active_week)} in 7 days`],
    ["Suspended", s.suspended, "players", "#/suspensions"],
    ["Notifications on", s.push.iphone + s.push.android, `${count(s.push.iphone)} Apple, ${count(s.push.android)} Android`],
  ];
  return (
    <>
      <div className="head"><h1>Dashboard</h1><button onClick={reload}>Refresh</button></div>
      <div className="tiles">
        {tiles.map(([name, value, note, link]) => {
          const inside = <><span>{name}</span><b>{count(value)}</b><small className="muted">{note}</small></>;
          return link ? <a className="tile" key={name} href={link}>{inside}</a> : <div className="tile" key={name}>{inside}</div>;
        })}
      </div>
      <div className="cols">
        <DayChart title="New players" days={s.new_players} unit="new player" />
        <DayChart title="Reports" days={s.reports} unit="report" />
      </div>
      <p className="muted small">Only players with an online profile are counted. Scores and progress stay on the phones and in Game Center.</p>
    </>
  );
}

interface Reported extends Person {
  reported_name: string;
  last: number;
  reporters: number;
  suspended: boolean;
  reasons: Record<"name" | "voice" | "cheating" | "other", number>;
  open: boolean;
  reviewed: { at: number; by: string } | null;
}

export function ReportsPage() {
  const [all, setAll] = useState(false);
  const { data, error, reload } = useLoad<{ players: Reported[] }>(`reports?all=${all ? 1 : 0}`);
  const { say } = useContext(App);
  const may = useMay();
  const review = async (id: string) => {
    try {
      await api("POST", `reports/${encodeURIComponent(id)}/review`);
      say("Marked as reviewed");
      await reload();
    } catch (problem) {
      say((problem as Error).message);
    }
  };
  return (
    <>
      <div className="head">
        <h1>Reports</h1>
        <select aria-label="Show" style={{ width: "auto" }} value={all ? "all" : "open"} onChange={(e) => setAll(e.target.value === "all")}>
          <option value="open">To review</option><option value="all">All, last 90 days</option>
        </select>
      </div>
      {!data ? <Loading error={error} /> : (
        <div className="panel flush">
          {data.players.length === 0 ? <p className="empty">{all ? "No reports in the last 90 days." : "Nothing to review."}</p> : (
            <div className="scroll"><table>
              <thead><tr><th>Player</th><th>Why</th><th>From</th><th>Last</th><th /></tr></thead>
              <tbody>{data.players.map((r) => (
                <tr key={r.id}>
                  <td><PersonLink person={r} />{r.name !== r.reported_name && <div className="muted small">Reported as “{r.reported_name}”</div>}</td>
                  <td>{Object.entries(r.reasons).filter(([, n]) => n > 0).map(([reason, n]) => <span key={reason}><span className="tag warn">{reason} {n}</span> </span>)}{r.suspended && <span className="tag bad">Suspended</span>}</td>
                  <td>{plural(r.reporters, "player")}</td>
                  <td>{date(r.last)}</td>
                  <td className="end">{r.open ? may("moderate") && <button onClick={() => review(r.id)}>Mark reviewed</button> : <span className="muted small">Reviewed by {r.reviewed!.by}, {date(r.reviewed!.at)}</span>}</td>
                </tr>
              ))}</tbody>
            </table></div>
          )}
        </div>
      )}
      <p className="muted small">Open a player to reset their name or suspend them. A new report brings them back to this list.</p>
    </>
  );
}

export function BansPage() {
  const { data, error, reload } = useLoad<{ bans: { pid: string; since: number; id: string | null; name: string | null; avatar: string | null }[] }>("bans");
  const ask = useAsk(reload);
  const may = useMay();
  return (
    <>
      <h1>Suspensions</h1>
      {!data ? <Loading error={error} /> : (
        <div className="panel flush">
          {data.bans.length === 0 ? <p className="empty">Nobody is suspended.</p> : (
            <div className="scroll"><table>
              <thead><tr><th>Player</th><th>Phone</th><th>Since</th><th /></tr></thead>
              <tbody>{data.bans.map((b) => (
                <tr key={b.pid}>
                  <td>{b.id ? <PersonLink person={{ id: b.id, name: b.name, avatar: b.avatar }} /> : <span className="muted">No profile any more</span>}</td>
                  <td className="id">{b.pid}</td>
                  <td>{date(b.since)}</td>
                  <td className="end">{may("moderate") && <button onClick={() => ask.open({
                    title: "End the suspension?",
                    text: b.id ? "On all of this player's phones." : "This phone can play online again.",
                    button: "End suspension",
                    run: () => (b.id ? api("POST", `players/${b.id}/unsuspend`) : api("DELETE", `bans/${encodeURIComponent(b.pid)}`)),
                    done: "Suspension ended",
                  })}>End</button>}</td>
                </tr>
              ))}</tbody>
            </table></div>
          )}
        </div>
      )}
      {ask.dialog}
    </>
  );
}

interface Check {
  id: string;
  valid: boolean;
  golden: boolean;
  free: boolean;
  owner: { id: string; name: string } | null;
  /** The profile it was joined into. */
  retired: string | null;
}

export function IdsPage() {
  const [checked, setChecked] = useState<Check | null>(null);
  const [error, setError] = useState<string | null>(null);
  const { data, error: suggestError, reload } = useLoad<{ ids: string[] }>("ids/suggest");
  const check = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setError(null);
    try {
      setChecked(await api<Check>("GET", `ids/check/${encodeURIComponent(String(new FormData(event.currentTarget).get("id")).trim())}`));
    } catch (problem) {
      setError((problem as Error).message);
    }
  };
  return (
    <>
      <h1>Player IDs</h1>
      <div className="cols">
        <form className="panel" onSubmit={check}>
          <h2>Check an ID</h2>
          <label>ID<input name="id" className="id" placeholder="ACE-777" maxLength={12} required autoComplete="off" /></label>
          <div className="row"><button className="go">Check</button></div>
          {error && <p className="error" role="alert">{error}</p>}
          {checked && (
            <div className="row" role="status">
              <strong className="id">{showId(checked.id)}</strong>
              {!checked.valid ? <span className="tag bad">Not an ID: 6 letters and numbers, without I, L, O, 0 and 1</span> : (
                <>
                  {checked.golden && <span className="tag warn">Golden</span>}
                  {checked.free ? <span className="tag good">Free</span> : checked.owner ? <PersonLink person={{ ...checked.owner, avatar: null }} /> : checked.retired ? <span className="tag bad">Never again: joined into {showId(checked.retired)}</span> : <span className="tag bad">Was a deleted player's, with reports still kept</span>}
                </>
              )}
            </div>
          )}
          <p className="muted small">Golden IDs have a pattern, a word or a well-known number. New players never get one. To give an ID to a player, open the player and choose Change ID.</p>
        </form>
        <section className="panel">
          <div className="head"><h2>Free plain IDs</h2><button onClick={reload}>Others</button></div>
          {!data ? <Loading error={suggestError} /> : <div className="row">{data.ids.map((id) => <span className="tag id" key={id}>{showId(id)}</span>)}</div>}
        </section>
      </div>
    </>
  );
}

interface System {
  relay: { url: string; ok: boolean; status: number | null; ms: number | null };
  tables: { name: string; rows: number }[];
  checks: { today: number; limit: number };
}
const TABLES: Record<string, string> = { profiles: "Players", devices: "Phones signed in", links: "Linked accounts", friends: "Friend links, one from each side", recent: "Played together, one from each side", blocks: "Blocks", reports: "Reports", bans: "Suspended phones", invites: "Game invites waiting", asks: "Asks to join waiting", push_tokens: "Phones with notifications" };

export function SystemPage() {
  const { data: s, error, reload } = useLoad<System>("system");
  if (!s) return <Loading error={error} />;
  return (
    <>
      <div className="head"><h1>System</h1><button onClick={reload}>Refresh</button></div>
      <div className="cols">
        <section className="panel">
          <h2>Online game server</h2>
          <div className="row">{s.relay.ok ? <span className="tag good">Working</span> : <span className="tag bad">{s.relay.status ? `Error ${s.relay.status}` : "No answer"}</span>}{s.relay.ms !== null && <span className="muted">{s.relay.ms} ms</span>}</div>
          <p className="muted small">{s.relay.url}</p>
        </section>
        <section className="panel">
          <h2>Invite checks today</h2>
          <p><strong>{count(s.checks.today)}</strong> <span className="muted">of {count(s.checks.limit)}</span></p>
          <p className="muted small">{s.checks.today >= s.checks.limit ? "Over the limit: phones ask only every 5 seconds until midnight UTC." : "Past the limit, phones ask less often until midnight UTC."}</p>
        </section>
      </div>
      <section className="panel flush">
        <h2>Database</h2>
        <table><tbody>{s.tables.map((t) => <tr key={t.name}><td>{TABLES[t.name] ?? t.name}</td><td className="end num">{count(t.rows)}</td></tr>)}</tbody></table>
      </section>
    </>
  );
}

const ROLE_SAYS: Record<string, string> = { viewer: "Sees everything but the admin pages", moderator: "Also names, reports, suspensions and notes", admin: "Also IDs, phones, friends and deleting players", system_admin: "Also admins, their sessions and the audit log" };
const RoleSelect = ({ value }: { value: string }) => (
  <label>Role<select name="role" defaultValue={value}>{ROLES.map((role) => <option key={role} value={role}>{role}: {ROLE_SAYS[role]}</option>)}</select></label>
);

export function TeamPage() {
  const { me } = useContext(App);
  const team = useLoad<{ admins: { email: string; role: string; created: number; created_by: string | null }[] }>("team");
  const sessions = useLoad<{ sessions: { id: string; email: string; browser: string; created: number; used: number; current: boolean }[] }>("sessions");
  const ask = useAsk(() => Promise.all([team.reload(), sessions.reload()]));
  return (
    <>
      <div className="head">
        <h1>Admins</h1>
        <button className="go" onClick={() => ask.open({
          title: "Add an admin",
          text: "They sign in with a code sent to this email.",
          fields: <><label>Email<input name="email" type="email" required /></label><RoleSelect value="moderator" /></>,
          button: "Add",
          run: (form) => api("POST", "team", { email: form.get("email"), role: form.get("role") }),
          done: "Admin added",
        })}>Add admin</button>
      </div>
      {!team.data ? <Loading error={team.error} /> : (
        <div className="panel flush"><div className="scroll"><table>
          <thead><tr><th>Email</th><th>Role</th><th>Added</th><th /></tr></thead>
          <tbody>{team.data.admins.map((a) => (
            <tr key={a.email}>
              <td>{a.email} {a.email === me.email && <span className="tag">You</span>}</td>
              <td title={ROLE_SAYS[a.role]}>{a.role}</td>
              <td>{date(a.created)}{a.created_by && <div className="muted small">by {a.created_by}</div>}</td>
              <td className="end">{a.email !== me.email && (
                <>
                  <button className="plain" onClick={() => ask.open({ title: `Role of ${a.email}`, fields: <RoleSelect value={a.role} />, button: "Save", run: (form) => api("PATCH", `team/${encodeURIComponent(a.email)}`, { role: form.get("role") }) })}>Change role</button>
                  <button className="plain danger" onClick={() => ask.open({ title: `Remove ${a.email}?`, text: "They are signed out at once.", button: "Remove", danger: true, run: () => api("DELETE", `team/${encodeURIComponent(a.email)}`), done: "Admin removed" })}>Remove</button>
                </>
              )}</td>
            </tr>
          ))}</tbody>
        </table></div></div>
      )}
      <h2>Signed in now</h2>
      {!sessions.data ? <Loading error={sessions.error} /> : (
        <div className="panel flush"><div className="scroll"><table>
          <thead><tr><th>Admin</th><th>Browser</th><th>Since</th><th>Last used</th><th /></tr></thead>
          <tbody>{sessions.data.sessions.map((s) => (
            <tr key={s.id}>
              <td>{s.email}</td><td title={s.browser}>{browser(s.browser)}</td><td>{time(s.created)}</td><td>{time(s.used)}</td>
              <td className="end">{s.current ? <span className="tag">This one</span> : <button className="plain danger" onClick={() => ask.open({ title: `End ${s.email}'s session?`, button: "End session", danger: true, run: () => api("DELETE", `sessions/${s.id}`), done: "Session ended" })}>End</button>}</td>
            </tr>
          ))}</tbody>
        </table></div></div>
      )}
      {ask.dialog}
    </>
  );
}

function browser(agent: string): string {
  const name = /Edg\//.test(agent) ? "Edge" : /Firefox\//.test(agent) ? "Firefox" : /Chrome\//.test(agent) ? "Chrome" : /Safari\//.test(agent) ? "Safari" : "Browser";
  const system = /iPhone|iPad/.test(agent) ? "iOS" : /Android/.test(agent) ? "Android" : /Mac OS/.test(agent) ? "Mac" : /Windows/.test(agent) ? "Windows" : /Linux/.test(agent) ? "Linux" : "";
  return system ? `${name} on ${system}` : name;
}

export function Details({ entry }: { entry: Entry }) {
  if (!entry.details) return null;
  const say = (value: unknown): string => (value === null || value === "" ? "none" : value === true || value === 1 ? "yes" : value === false || value === 0 ? "no" : String(value));
  const text = Object.entries(entry.details).map(([key, value]) =>
    value && typeof value === "object" && "to" in value && "from" in value ? `${key}: ${say(value.from)} → ${say(value.to)}` : `${key}: ${typeof value === "number" ? value : say(value)}`,
  );
  return <div className="muted small" style={{ overflowWrap: "anywhere" }}>{text.join(", ")}</div>;
}

export function AuditPage() {
  const [before, setBefore] = useState<number[]>([]);
  const last = before[before.length - 1];
  const { data, error } = useLoad<{ entries: Entry[]; more: boolean }>(`audit${last ? `?before=${last}` : ""}`);
  if (!data) return <><h1>Audit log</h1><Loading error={error} /></>;
  const isPlayer = (target: string | null) => target !== null && !target.includes("@");
  return (
    <>
      <h1>Audit log</h1>
      <div className="panel flush">
        {data.entries.length === 0 ? <p className="empty">Nothing yet.</p> : (
          <div className="scroll"><table>
            <thead><tr><th>When</th><th>Admin</th><th>What</th><th>About</th></tr></thead>
            <tbody>{data.entries.map((e) => (
              <tr key={e.id}>
                <td>{time(e.at)}</td><td>{e.admin}</td><td><strong>{e.action}</strong><Details entry={e} /></td>
                <td>{isPlayer(e.target) ? <a className="id" href={`#/players/${e.target}`}>{showId(e.target!)}</a> : e.target}</td>
              </tr>
            ))}</tbody>
          </table></div>
        )}
      </div>
      <div className="row">
        <button disabled={before.length === 0} onClick={() => setBefore(before.slice(0, -1))}>Newer</button>
        <button disabled={!data.more} onClick={() => setBefore([...before, data.entries[data.entries.length - 1].id])}>Older</button>
      </div>
      <p className="muted small">Kept for a year.</p>
    </>
  );
}
