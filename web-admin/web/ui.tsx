import { createContext, useCallback, useContext, useEffect, useRef, useState, type FormEvent, type ReactNode } from "react";
import { may, type NEEDS } from "../worker/roles";
import { api, showId, type Me, type Person } from "./api";

export const App = createContext<{ me: Me; say: (text: string) => void }>(null!);
export const useMay = () => {
  const { me } = useContext(App);
  return (need: keyof typeof NEEDS) => may(me.role, need);
};

/** Loads `path`, again when it changes or on `reload`. A late answer to an old path is dropped. */
export function useLoad<T>(path: string) {
  const [state, setState] = useState<{ path: string; data: T | null; error: string | null }>({ path, data: null, error: null });
  const newest = useRef(0);
  const reload = useCallback(async () => {
    const turn = ++newest.current;
    try {
      const data = await api<T>("GET", path);
      if (turn === newest.current) setState({ path, data, error: null });
    } catch (error) {
      if (turn === newest.current) setState({ path, data: null, error: (error as Error).message });
    }
  }, [path]);
  useEffect(() => {
    void reload();
    return () => void newest.current++;
  }, [reload]);
  return { data: state.data, error: state.error, stale: state.path !== path, reload };
}

export const Loading = ({ error }: { error: string | null }) => (error ? <p className="error" role="alert">{error}</p> : <p className="empty">Loading…</p>);

export function PersonLink({ person, online }: { person: Person; online?: boolean }) {
  const inside = (
    <>
      <span className={online ? "face on" : "face"} aria-hidden="true">{Array.from(person.name ?? "?")[0]?.toUpperCase()}</span>
      <span>
        <strong>{person.name ?? "Deleted player"}</strong>
        <span className="id muted">{showId(person.id)}</span>
      </span>
    </>
  );
  return person.name === null ? <span className="person">{inside}</span> : <a className="person" href={`#/players/${person.id}`}>{inside}</a>;
}

/** A question before a change. `run` does it; its error shows here and the dialog stays open. */
export interface Ask {
  title: string;
  text?: ReactNode;
  fields?: ReactNode;
  /** Must be typed to go on. */
  confirm?: string;
  button: string;
  danger?: boolean;
  run: (form: FormData) => Promise<unknown>;
  done?: string;
}

export function useAsk(after: () => unknown) {
  const [ask, setAsk] = useState<Ask | null>(null);
  return { open: setAsk, dialog: ask && <AskDialog ask={ask} close={() => setAsk(null)} after={after} /> };
}

function AskDialog({ ask, close, after }: { ask: Ask; close: () => void; after: () => unknown }) {
  const { say } = useContext(App);
  const ref = useRef<HTMLDialogElement>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [typed, setTyped] = useState("");
  useEffect(() => ref.current?.showModal(), []);
  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await ask.run(new FormData(event.currentTarget));
      close();
      say(ask.done ?? "Saved");
      await after();
    } catch (problem) {
      setError((problem as Error).message);
      setBusy(false);
    }
  };
  const ready = !ask.confirm || typed.toUpperCase().replace(/[\s-]/g, "") === ask.confirm;
  return (
    <dialog ref={ref} onClose={close} aria-labelledby="ask-title">
      <form onSubmit={submit}>
        <h2 id="ask-title">{ask.title}</h2>
        {ask.text && <div className="muted">{ask.text}</div>}
        {ask.fields}
        {ask.confirm && (
          <label>
            Type {showId(ask.confirm)} to go on
            <input value={typed} onChange={(e) => setTyped(e.target.value)} autoComplete="off" />
          </label>
        )}
        {error && <p className="error" role="alert">{error}</p>}
        <div className="row">
          <button type="button" onClick={close}>Cancel</button>
          <button className={ask.danger ? "solid" : "go"} disabled={busy || !ready}>{ask.button}</button>
        </div>
      </form>
    </dialog>
  );
}

/** One series by day: bars with a tooltip each, and the same as a table. */
export function DayChart({ title, days, unit }: { title: string; days: { day: number; n: number }[]; unit: string }) {
  const [over, setOver] = useState<number | null>(null);
  const most = Math.max(1, ...days.map((d) => d.n));
  const total = days.reduce((sum, d) => sum + d.n, 0);
  // Days are UTC.
  const label = (ms: number) => new Date(ms).toLocaleDateString(undefined, { day: "numeric", month: "short", timeZone: "UTC" });
  const says = (d: { day: number; n: number }) => `${label(d.day)}: ${d.n} ${unit}${d.n === 1 ? "" : "s"}`;
  return (
    <section className="panel">
      <div className="head">
        <h2>{title}</h2>
        <span className="muted small">{total.toLocaleString()} in 30 days, at most {most === 1 && total === 0 ? 0 : most} a day</span>
      </div>
      <div className="chart" onMouseLeave={() => setOver(null)}>
        <svg viewBox={`0 0 ${days.length * 10} 100`} preserveAspectRatio="none" role="img" aria-label={`${title}, by day. The table below has the numbers.`}>
          <line x1="0" x2={days.length * 10} y1="99.5" y2="99.5" vectorEffect="non-scaling-stroke" />
          {days.map((d, i) => {
            const height = d.n === 0 ? 0 : Math.max(2, (d.n / most) * 82);
            return (
              <g key={d.day} className="day" onMouseEnter={() => setOver(i)}>
                <rect x={i * 10} y="0" width="10" height="100" fill="transparent" />
                <rect className="bar" x={i * 10 + 1.5} y={99 - height} width="7" height={height} />
              </g>
            );
          })}
        </svg>
        {over !== null && <span className="tip" style={{ left: `clamp(60px, ${((over + 0.5) / days.length) * 100}%, calc(100% - 60px))` }}>{says(days[over])}</span>}
        <div className="axis"><span>{label(days[0].day)}</span><span>{label(days[days.length - 1].day)}</span></div>
      </div>
      <details>
        <summary>Show as a table</summary>
        <div className="scroll">
          <table>
            <thead><tr><th>Day (UTC)</th><th className="end">{title}</th></tr></thead>
            <tbody>{[...days].reverse().map((d) => <tr key={d.day}><td>{label(d.day)}</td><td className="end num">{d.n}</td></tr>)}</tbody>
          </table>
        </div>
      </details>
    </section>
  );
}
