import { StrictMode, useCallback, useEffect, useRef, useState, type FormEvent } from "react";
import { createRoot } from "react-dom/client";
import { may, type NEEDS } from "../worker/roles";
import { api, type Me } from "./api";
import icon from "./icon.svg";
import { AuditPage, BansPage, Dashboard, IdsPage, ReportsPage, SystemPage, TeamPage } from "./pages";
import { PlayerPage, PlayersPage } from "./players";
import "./style.css";
import { App } from "./ui";

const PAGES: { path: string; name: string; need?: keyof typeof NEEDS }[] = [
  { path: "", name: "Dashboard" },
  { path: "players", name: "Players" },
  { path: "reports", name: "Reports" },
  { path: "suspensions", name: "Suspensions" },
  { path: "ids", name: "Player IDs" },
  { path: "system", name: "System" },
  { path: "team", name: "Admins", need: "system" },
  { path: "audit", name: "Audit log", need: "system" },
];

const hash = () => location.hash.replace(/^#\/?/, "");

function Root() {
  const [me, setMe] = useState<Me | null | undefined>(undefined);
  const load = useCallback(() => api<Me>("GET", "me").then(setMe, () => setMe(null)), []);
  useEffect(() => {
    void load();
    const out = () => setMe(null);
    window.addEventListener("signed-out", out);
    return () => window.removeEventListener("signed-out", out);
  }, [load]);
  if (me === undefined) return null;
  return me ? <Shell me={me} signOut={() => api("POST", "logout").finally(() => setMe(null))} /> : <Login done={load} />;
}

function Login({ done }: { done: () => unknown }) {
  const [request, setRequest] = useState<string | null>(null);
  const [email, setEmail] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const code = String(new FormData(event.currentTarget).get("code") ?? "");
    setBusy(true);
    setError(null);
    try {
      if (request === null) setRequest((await api<{ request: string }>("POST", "login", { email })).request);
      else {
        await api("POST", "verify", { request, code });
        await done();
      }
    } catch (problem) {
      setError((problem as Error).message);
    }
    setBusy(false);
  };
  return (
    <main className="login">
      <form className="panel" onSubmit={submit}>
        <span className="brand"><img src={icon} alt="" />Stay Low Admin</span>
        {request === null ? (
          <label>Email<input key="email" name="email" type="email" autoComplete="email" required autoFocus value={email} onChange={(e) => setEmail(e.target.value)} /></label>
        ) : (
          <>
            <p className="muted">If {email} belongs to an admin, a code is on its way. It works for 10 minutes.</p>
            <label>6-digit code<input key="code" className="code" name="code" inputMode="numeric" autoComplete="one-time-code" pattern="[0-9 ]{6,7}" maxLength={7} required autoFocus /></label>
          </>
        )}
        {error && <p className="error" role="alert">{error}</p>}
        <button className="go" disabled={busy}>{request === null ? "Email me a code" : "Sign in"}</button>
        {request !== null && <button type="button" className="plain" onClick={() => { setRequest(null); setError(null); }}>Use another email, or get a new code</button>}
      </form>
    </main>
  );
}

function Shell({ me, signOut }: { me: Me; signOut: () => void }) {
  const [route, setRoute] = useState(hash);
  const [toast, setToast] = useState("");
  const timer = useRef(0);
  useEffect(() => {
    const change = () => {
      setRoute(hash());
      scrollTo(0, 0);
    };
    window.addEventListener("hashchange", change);
    return () => window.removeEventListener("hashchange", change);
  }, []);
  const say = useCallback((text: string) => {
    setToast(text);
    clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setToast(""), 3000);
  }, []);
  const [path, query] = route.split("?");
  const [section, id] = path.split("/");
  const page = PAGES.find((p) => p.path === section && (!p.need || may(me.role, p.need)));
  useEffect(() => void (document.title = `${page?.name ?? "Not found"} · Stay Low Admin`), [page]);
  return (
    <App.Provider value={{ me, say }}>
      <div className="shell">
        <header className="side">
          <a className="brand" href="#/"><img src={icon} alt="" />Stay Low Admin</a>
          <nav aria-label="Pages">
            {PAGES.filter((p) => !p.need || may(me.role, p.need)).map((p) => (
              <a key={p.path} href={`#/${p.path}`} aria-current={p === page ? "page" : undefined}>{p.name}</a>
            ))}
          </nav>
          <div className="who small">
            <span>{me.email}<br /><span className="muted">{me.role}</span></span>
            <button onClick={signOut}>Sign out</button>
          </div>
        </header>
        <main>
          {!page && <p className="empty">There's no such page.</p>}
          {page?.path === "" && <Dashboard />}
          {page?.path === "players" && (id ? <PlayerPage key={id} id={id} /> : <PlayersPage key={query} filter={new URLSearchParams(query).get("filter") ?? "all"} />)}
          {page?.path === "reports" && <ReportsPage />}
          {page?.path === "suspensions" && <BansPage />}
          {page?.path === "ids" && <IdsPage />}
          {page?.path === "system" && <SystemPage />}
          {page?.path === "team" && <TeamPage />}
          {page?.path === "audit" && <AuditPage />}
        </main>
      </div>
      <div role="status">{toast && <div className="toast">{toast}</div>}</div>
    </App.Provider>
  );
}

createRoot(document.getElementById("root")!).render(<StrictMode><Root /></StrictMode>);
