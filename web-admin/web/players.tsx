import { useEffect, useState, type ReactNode } from "react";
import { api, count, date, plural, showId, time, type Entry, type Person, type Phone, type Player, type PlayerDetails } from "./api";
import { Details } from "./pages";
import { Loading, PersonLink, useAsk, useLoad, useMay } from "./ui";

const FILTERS: Record<string, string> = { all: "All players", online: "Online now", team: "In an online team", reported: "Reported", suspended: "Suspended", nophone: "No phone signed in" };
const GAME = { open: "In a team, places free", playing: "In a match", full: "In a full team" };
const ACCOUNTS: Record<string, string> = { gamecenter: "Game Center", apple: "Sign in with Apple", playgames: "Play Games", google: "Google", email: "Email" };
const REASONS: Record<string, string> = { name: "Name", voice: "Voice", cheating: "Cheating", other: "Other" };

const Tags = ({ player }: { player: Player }) => (
  <>
    {player.suspended && <span className="tag bad">Suspended</span>}{" "}
    {player.reports > 0 && <span className="tag warn">{plural(player.reports, "report")}</span>}{" "}
    {player.golden && player.id.length === 6 && <span className="tag">Golden ID</span>}{" "}
    {player.phones === 0 && <span className="tag">No phone</span>}
  </>
);

export function PlayersPage({ filter: first }: { filter: string }) {
  const [typed, setTyped] = useState("");
  const [query, setQuery] = useState({ q: "", filter: first in FILTERS ? first : "all", sort: "newest", page: 0 });
  useEffect(() => {
    const timer = setTimeout(() => setQuery((old) => (old.q === typed ? old : { ...old, q: typed, page: 0 })), 250);
    return () => clearTimeout(timer);
  }, [typed]);
  const { data, error } = useLoad<{ players: Player[]; total: number; pageSize: number }>(`players?${new URLSearchParams(Object.entries(query).map(([k, v]) => [k, String(v)]))}`);
  return (
    <>
      <div className="head"><h1>Players</h1>{data && <span className="muted">{plural(data.total, "player")}</span>}</div>
      <div className="row">
        <input type="search" aria-label="Search by name or ID" placeholder="Name or ID, like HAF-648" value={typed} onChange={(e) => setTyped(e.target.value)} />
        <select aria-label="Show" value={query.filter} onChange={(e) => setQuery({ ...query, filter: e.target.value, page: 0 })}>
          {Object.entries(FILTERS).map(([value, name]) => <option key={value} value={value}>{name}</option>)}
        </select>
        <select aria-label="Sort" value={query.sort} onChange={(e) => setQuery({ ...query, sort: e.target.value, page: 0 })}>
          <option value="newest">Newest first</option><option value="oldest">Oldest first</option><option value="name">By name</option>
        </select>
      </div>
      {!data ? <Loading error={error} /> : (
        <div className="panel flush">
          {data.players.length === 0 ? <p className="empty">No players match.</p> : (
            <div className="scroll">
              <table>
                <thead><tr><th>Player</th><th>Now</th><th>Joined</th><th>Phones</th><th /></tr></thead>
                <tbody>
                  {data.players.map((p) => (
                    <tr key={p.id}>
                      <td><PersonLink person={p} online={p.online} /></td>
                      <td>{p.game ? GAME[p.game] : p.online ? "Online" : <span className="muted">Offline</span>}</td>
                      <td>{date(p.created)}</td>
                      <td className="num">{p.phones}</td>
                      <td className="end"><Tags player={p} /></td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      )}
      {data && data.total > data.pageSize && (
        <div className="row">
          <button disabled={query.page === 0} onClick={() => setQuery({ ...query, page: query.page - 1 })}>Previous</button>
          <span className="muted">Page {query.page + 1} of {count(Math.ceil(data.total / data.pageSize))}</span>
          <button disabled={(query.page + 1) * data.pageSize >= data.total} onClick={() => setQuery({ ...query, page: query.page + 1 })}>Next</button>
        </div>
      )}
    </>
  );
}

export function PlayerPage({ id }: { id: string }) {
  const { data: p, error, reload } = useLoad<PlayerDetails>(`players/${encodeURIComponent(id)}`);
  const ask = useAsk(reload);
  const may = useMay();
  if (!p) return <Loading error={error} />;
  const path = `players/${p.id}`;

  const edit = () => ask.open({
    title: "Edit profile",
    text: "The player sees the change when they next open the game.",
    fields: (
      <>
        <label>Name<input name="name" defaultValue={p.name} maxLength={24} required /></label>
        <label>Avatar<input name="avatar" defaultValue={p.avatar ?? ""} pattern="[a-z]{0,20}" placeholder="None: shows their initial" /></label>
        <label className="check"><input type="checkbox" name="findable" defaultChecked={p.findable} />Others can find them by name</label>
      </>
    ),
    button: "Save",
    run: (form) => api("PATCH", path, { name: form.get("name"), avatar: form.get("avatar"), findable: form.get("findable") !== null }),
  });
  const resetName = () => ask.open({
    title: "Reset their name?",
    text: `“${p.name}” becomes “Player”. They can pick another.`,
    button: "Reset name",
    run: () => api("PATCH", path, { name: "Player" }),
    done: "Name reset",
  });
  const changeId = () => ask.open({
    title: "Change player ID",
    text: "Friends, reports and everything else come along. Nobody finds them by the old ID any more.",
    fields: (
      <>
        <label>New ID<input name="id" className="id" placeholder="HAF-648" autoComplete="off" required /></label>
        <label className="check"><input type="checkbox" name="golden" />Allow a golden ID, one kept back for later</label>
      </>
    ),
    button: "Change ID",
    run: async (form) => {
      const changed = await api<{ id: string }>("POST", `${path}/id`, { id: form.get("id"), golden: form.get("golden") !== null });
      location.hash = `#/players/${changed.id}`;
    },
    done: "ID changed",
  });
  const recover = () => ask.open({
    title: "Move to a new phone",
    text: (
      <>
        The game has no passwords, so this is how a player who lost their phone and linked no account gets back in. Ask them to open Stay Low on the new phone and tell you the ID it shows. That phone then gets {p.name}'s profile, and the one it has now is deleted. First make sure it's really them.
      </>
    ),
    fields: (
      <>
        <label>ID the new phone shows now<input name="phone" className="id" autoComplete="off" required /></label>
        <label className="check"><input type="checkbox" name="keepOld" />Keep the old phones signed in too</label>
      </>
    ),
    button: "Move profile",
    confirm: p.id,
    run: (form) => api("POST", `${path}/recover`, { phone: form.get("phone"), keepOld: form.get("keepOld") !== null }),
    done: "Profile moved",
  });
  const signOut = () => ask.open({
    title: "Sign out all phones?",
    text: "Each phone gets a new, empty profile when it next opens the game, and can't get this one back by itself. It comes back with “Move to a new phone”, or when someone signs in with an account linked to it: remove any that aren't the player's first.",
    button: "Sign out all",
    danger: true,
    confirm: p.id,
    run: () => api("POST", `${path}/signout`),
    done: "Signed out",
  });
  const unlink = (phone: Phone) => ask.open({
    title: "Sign out this phone?",
    text: "It gets a new, empty profile when it next opens the game. A phone set up from the same backup as one that stays signed in can get this profile back; to be sure, sign out all phones.",
    button: "Sign out",
    danger: true,
    run: () => api("DELETE", `${path}/phones/${encodeURIComponent(phone.pid)}`),
    done: "Signed out",
  });
  const removeLink = (provider: string) => ask.open({
    title: `Remove ${ACCOUNTS[provider] ?? provider}?`,
    text: "It no longer gets this profile back on a new phone. The player can link it again.",
    button: "Remove",
    danger: true,
    run: () => api("DELETE", `${path}/links/${provider}`),
    done: "Account removed",
  });
  const suspend = () => ask.open({
    title: `Suspend ${p.name}?`,
    text: "No online play, friends or profile, on any of their phones, until you end it. A match they are in now goes on.",
    fields: <label>Reason, for other admins<textarea name="reason" maxLength={500} required /></label>,
    button: "Suspend",
    danger: true,
    run: (form) => api("POST", `${path}/suspend`, { reason: form.get("reason") }),
    done: "Suspended",
  });
  const unsuspend = () => ask.open({ title: "End the suspension?", button: "End suspension", run: () => api("POST", `${path}/unsuspend`), done: "Suspension ended" });
  const remove = () => ask.open({
    title: `Delete ${p.name}?`,
    text: "Their profile, friends, blocks and phones go for good. Reports about them are kept for up to 90 days.",
    button: "Delete player",
    danger: true,
    confirm: p.id,
    run: async () => {
      await api("DELETE", path);
      location.hash = "#/players";
    },
    done: "Player deleted",
  });
  const drop = (kind: "friends" | "blocks", other: Person) => ask.open({
    title: kind === "friends" ? `End their friendship with ${other.name}?` : `Unblock ${other.name}?`,
    text: kind === "friends" ? "On both sides." : undefined,
    button: kind === "friends" ? "End friendship" : "Unblock",
    danger: true,
    run: () => api("DELETE", `${path}/${kind}/${other.id}`),
  });

  return (
    <>
      <a href="#/players" className="muted small">All players</a>
      <div className="head">
        <div>
          <h1>{p.name}</h1>
          <p className="row"><span className="id">{showId(p.id)}</span><span className="muted">{p.game ? GAME[p.game] : p.online ? "Online now" : "Offline"}</span><Tags player={p} /></p>
        </div>
        <div className="row">
          {may("moderate") && <button onClick={edit}>Edit</button>}
          {may("manage") && <button onClick={changeId}>Change ID</button>}
          {may("moderate") && (p.suspended ? <button onClick={unsuspend}>End suspension</button> : <button className="danger" onClick={suspend}>Suspend</button>)}
        </div>
      </div>
      <div className="cols">
        <section className="panel">
          <h2>Profile</h2>
          <div>
            <Item label="Joined">{date(p.created)}</Item>
            <Item label="Avatar">{p.avatar ?? "None"}</Item>
            <Item label="Can be found by name">{p.findable ? "Yes" : "No"}</Item>
          </div>
          {may("moderate") && p.name !== "Player" && <div className="row"><button onClick={resetName}>Reset name</button></div>}
        </section>
        <section className="panel">
          <h2>Phones signed in</h2>
          {p.phoneList.length === 0 ? <p className="muted">None. This profile comes back by moving it to a phone, or with a linked account.</p> : (
            <div>
              {p.phoneList.map((phone) => (
                <div className="item" key={phone.pid}>
                  <div>
                    <strong>{phone.platform === null ? "Phone" : phone.platform === "fcm" ? "Android" : "iPhone or iPad"}</strong> {phone.suspended !== null && <span className="tag bad">Suspended {date(phone.suspended)}</span>}
                    <div className="muted small">{phone.platform === null ? "Notifications off" : notifications(phone)}</div>
                    <div className="id muted">{phone.pid}</div>
                  </div>
                  {may("manage") && <button className="danger" onClick={() => unlink(phone)}>Sign out</button>}
                </div>
              ))}
            </div>
          )}
          {may("manage") && (
            <div className="row">
              <button onClick={recover}>Move to a new phone</button>
              {p.phoneList.length > 0 && <button className="danger" onClick={signOut}>Sign out all</button>}
            </div>
          )}
        </section>
        <section className="panel">
          <h2>Linked accounts</h2>
          {p.links.length === 0 ? <p className="muted">None. Without one, only we can bring this profile back on a new phone.</p> : (
            <div>{p.links.map((link) => (
              <div className="item" key={link.provider}>
                <div><strong>{ACCOUNTS[link.provider] ?? link.provider}</strong><div className="muted small">Since {date(link.since)}</div></div>
                {may("manage") && <button className="danger" onClick={() => removeLink(link.provider)}>Remove</button>}
              </div>
            ))}</div>
          )}
        </section>
        <Notes player={p} reload={reload} remove={(note) => ask.open({ title: "Remove this note?", button: "Remove", danger: true, run: () => api("DELETE", `${path}/notes/${note}`) })} />
        <section className="panel">
          <h2>Reports about them</h2>
          {p.reportList.length === 0 ? <p className="muted">None in the last 90 days.</p> : (
            <div>{p.reportList.map((r) => (
              <div className="item" key={r.id + r.created}>
                <PersonLink person={r} />
                <div className="small" style={{ textAlign: "right" }}><strong>{REASONS[r.reason] ?? r.reason}</strong><br /><span className="muted">{date(r.created)}, as “{r.reported_name}”</span></div>
              </div>
            ))}</div>
          )}
        </section>
        <People title="Friends and requests" none="None yet." people={p.friends} say={(f) => (f.state === "friends" ? `Since ${date(f.since)}` : f.state === "sent" ? "They asked" : "Asked them")} act={may("manage") ? (f) => drop("friends", f) : undefined} button="Remove" />
        <People title="Played with in the last 30 days" none="Nobody online." people={p.recent} say={(r) => date(r.played)} />
        <People title="Blocked by them" none="Nobody." people={p.blocks} say={(b) => date(b.since)} act={may("manage") ? (b) => drop("blocks", b) : undefined} button="Unblock" />
        <History entries={p.history} />
      </div>
      {may("manage") && <div className="row"><button className="danger" onClick={remove}>Delete player</button></div>}
      {ask.dialog}
    </>
  );
}

const Item = ({ label, children }: { label: string; children: ReactNode }) => <div className="item"><span className="muted">{label}</span><span>{children}</span></div>;

function notifications(phone: Phone): string {
  const on = [phone.invites && "friends' invites", phone.friends && "friend requests", phone.strangers && "other invites"].filter(Boolean);
  return on.length > 0 ? `Notifications: ${on.join(", ")}` : "Notifications off";
}

function People<T extends Person>({ title, none, people, say, act, button }: { title: string; none: string; people: T[]; say: (person: T) => string; act?: (person: T) => void; button?: string }) {
  const [all, setAll] = useState(false);
  return (
    <section className="panel">
      <div className="head"><h2>{title}</h2>{people.length > 0 && <span className="muted small">{people.length}</span>}</div>
      {people.length === 0 ? <p className="muted">{none}</p> : (
        <div>{(all ? people : people.slice(0, 8)).map((person) => (
          <div className="item" key={person.id}>
            <PersonLink person={person} />
            <span className="row"><span className="muted small">{say(person)}</span>{act && <button className="plain danger" onClick={() => act(person)}>{button}</button>}</span>
          </div>
        ))}</div>
      )}
      {!all && people.length > 8 && <div className="row"><button onClick={() => setAll(true)}>Show all {people.length}</button></div>}
    </section>
  );
}

function Notes({ player, reload, remove }: { player: PlayerDetails; reload: () => unknown; remove: (id: number) => void }) {
  const may = useMay();
  const [text, setText] = useState("");
  const [error, setError] = useState<string | null>(null);
  const add = async () => {
    try {
      await api("POST", `players/${player.id}/notes`, { text });
      setText("");
      setError(null);
      await reload();
    } catch (problem) {
      setError((problem as Error).message);
    }
  };
  return (
    <section className="panel">
      <h2>Notes for admins</h2>
      {player.notes.length === 0 ? <p className="muted">None. Players never see these.</p> : (
        <ul className="notes">{player.notes.map((note) => (
          <li key={note.id}>
            {note.text}
            <div><span className="muted small">{note.admin}, {time(note.created)}</span>{may("moderate") && <button className="plain small" onClick={() => remove(note.id)}>Remove</button>}</div>
          </li>
        ))}</ul>
      )}
      {may("moderate") && (
        <>
          <textarea aria-label="New note" value={text} maxLength={2000} onChange={(e) => setText(e.target.value)} />
          {error && <p className="error" role="alert">{error}</p>}
          <div className="row"><button disabled={!text.trim()} onClick={add}>Add note</button></div>
        </>
      )}
    </section>
  );
}

const History = ({ entries }: { entries: Entry[] }) => (
  <section className="panel">
    <h2>What admins did</h2>
    {entries.length === 0 ? <p className="muted">Nothing yet.</p> : (
      <div>{entries.map((e) => (
        <div className="item" key={e.id}><div><strong>{e.action}</strong><Details entry={e} /></div><span className="muted small" style={{ textAlign: "right" }}>{e.admin}<br />{time(e.at)}</span></div>
      ))}</div>
    )}
  </section>
);
