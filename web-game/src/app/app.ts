/* The stage and what is on it: a page, or a run with its panels. */
import { reducedMotion, RunView } from "../draw/view";
import { Bot } from "../engine/bot";
import { GameEngine } from "../engine/engine";
import { type Field, STEP } from "../engine/types";
import { costsHeart, currentLevel, isUnlocked, levelsPassed, spendHeart } from "../rules/progress";
import { h, icon } from "./dom";
import { loadIcons } from "./parts";
import { heartsSheet, type MapArrival, mapScreen } from "./map";
import { homePage, howPage, matchPage, practicePage, settingsPage } from "./pages";
import { Play, type RunStart } from "./play";
import { loadSave, newSave, type Save, storeSave } from "./save";
import { Sound } from "./sound";

const PAGES = ["home", "map", "match", "practice", "settings", "how"] as const;
export type PageName = (typeof PAGES)[number];

/** Everything is laid out on a stage this wide and scaled to the window. */
const WIDTH = 390;
const MIN_HEIGHT = 640;
const MAX_HEIGHT = 844;
/** Buttons of a panel that comes up by itself wait this long: a thumb is still steering. */
const GUARD = 600;

export interface PanelOptions {
  tone?: "red";
  guard?: boolean;
  confetti?: boolean;
  /** A way out without choosing: a cross, a tap outside or Escape. */
  close?(): void;
  /** Comes up from the bottom. */
  sheet?: boolean;
  /** Its parts pop in one after another. */
  steps?: boolean;
}

export class App {
  save: Save = loadSave();
  readonly sound = new Sound();
  readonly canvas = h("canvas", { class: "stage__field", role: "img", aria: { label: "The game: a ball drops down through rising bars" } });
  readonly hud = h("div", { class: "stage__hud" });
  private readonly screen = h("div", { class: "stage__screen" });
  private readonly panel = h("div", { class: "stage__panel", hidden: true });
  private readonly stage = h("div", { class: "stage" }, this.canvas, this.hud, this.screen, this.panel);
  private scale = 1;
  field: Field = { width: WIDTH, height: MAX_HEIGHT };
  private run: Play | null = null;
  private leavePage: (() => void) | null = null;
  private closing: (() => void) | undefined;
  private arrival: MapArrival | undefined;
  private starting: RunStart | null = null;

  constructor(private readonly root: HTMLElement) {
    root.replaceChildren(this.stage);
    this.sound.set(this.save);
    loadIcons();
    this.fit();
    addEventListener("resize", () => this.resized());
    addEventListener("hashchange", () => this.route());
    addEventListener("keydown", (e) => {
      if (e.key === "Escape" && this.closing) this.closing();
      if (e.key === "Tab" && this.hasPanel) this.keepFocus(e);
    });
    this.panel.addEventListener("click", (e) => e.target === this.panel && this.closing?.());
    this.route();
  }

  // Progress

  change(edit: (save: Save) => void): void {
    edit(this.save);
    storeSave(this.save);
    this.sound.set(this.save);
  }
  erase(): void {
    this.save = newSave();
    this.change(() => {});
    this.go("home");
  }
  get currentLevel(): number {
    return currentLevel(this.save.map);
  }
  /** What Play on Home starts: the last one played. */
  get nextMode(): "arcade" | "map" {
    return this.save.lastMode ?? (levelsPassed(this.save.map) ? "map" : "arcade");
  }

  // The stage

  private fit(): void {
    const { clientWidth, clientHeight } = this.root;
    // A run keeps its field until it ends.
    const height = this.run?.field.height ?? Math.round(Math.min(MAX_HEIGHT, Math.max(MIN_HEIGHT, (WIDTH * clientHeight) / Math.max(1, clientWidth))));
    this.field = { width: WIDTH, height };
    this.scale = Math.min(clientWidth / WIDTH, clientHeight / height) || 1;
    this.stage.style.height = `${height}px`;
    this.stage.style.transform = `translate(-50%, -50%) scale(${this.scale})`;
  }
  private resized(): void {
    const before = this.field.height;
    this.fit();
    if (this.run) this.run.resize();
    // The map's sheets and the other pages are only laid out again when the shape changed.
    else if (this.field.height !== before && !this.hasPanel) this.route();
  }
  toField(clientX: number): number {
    return (clientX - this.stage.getBoundingClientRect().left) / this.scale;
  }

  // Pages

  /** The page is in the address, so the browser's Back works. */
  go(name: PageName): void {
    const hash = name === "home" ? "" : `#${name}`;
    if (location.hash === hash) return this.route();
    if (hash) location.hash = hash;
    else {
      history.pushState(null, "", location.pathname + location.search);
      this.route();
    }
  }
  showMap(arrival: MapArrival): void {
    this.arrival = arrival;
    this.go("map");
  }

  private route(): void {
    const name = location.hash.slice(1);
    if (name === "play") {
      if (this.starting) return this.begin(this.starting);
      // A reload, or Forward: there is no run to go back to.
      if (!this.run) history.replaceState(null, "", location.pathname + location.search);
      return this.run ? undefined : this.open("home");
    }
    this.open((PAGES as readonly string[]).includes(name) ? (name as PageName) : "home");
  }

  private clear(): void {
    this.closePanel();
    this.leavePage?.();
    this.leavePage = null;
    this.run?.stop();
    this.run = null;
    this.fit();
  }

  private open(name: PageName): void {
    this.clear();
    document.body.classList.remove("is-playing");
    this.screen.hidden = false;
    const { arrival } = this;
    this.arrival = undefined;
    if (name === "map") {
      const map = mapScreen(this, arrival);
      this.screen.replaceChildren(map.el);
      this.leavePage = () => map.stop();
      map.ready();
      return;
    }
    if (name === "home") this.leavePage = this.demo();
    const make = { home: homePage, match: matchPage, practice: practicePage, settings: settingsPage, how: (app: App) => howPage(app, false) }[name];
    this.screen.replaceChildren(make(this));
  }

  /** Home's picture: a game that plays itself, by day or by night. */
  private demo(): () => void {
    const hour = new Date().getHours();
    const view = new RunView(this.canvas, this.field, { zone: hour >= 6 && hour < 19 ? 1 : 8 });
    const fresh = (): [GameEngine, Bot] => {
      const run = new GameEngine({ type: "arcade" }, this.field);
      return [run, new Bot(run)];
    };
    let [run, bot] = fresh();
    for (let i = 0; i < 240; i++) {
      bot.steer(STEP);
      run.step(STEP);
    }
    let last = performance.now();
    let left = 0;
    let frame = 0;
    const tick = (now: number): void => {
      left += Math.min(0.1, Math.max(0, (now - last) / 1000));
      const dt = (now - last) / 1000;
      last = now;
      for (; left >= STEP; left -= STEP) {
        bot.steer(STEP);
        run.step(STEP);
      }
      if (run.lives < 3) [run, bot] = fresh();
      view.draw(run, left / STEP, dt);
      frame = requestAnimationFrame(tick);
    };
    if (reducedMotion()) view.draw(run, 1, 0);
    else frame = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(frame);
  }

  // Runs

  playArcade(): void {
    if (this.save.sawTutorial) return this.play({ type: "arcade" });
    this.clear();
    document.body.classList.remove("is-playing");
    this.screen.hidden = false;
    this.screen.replaceChildren(howPage(this, true));
  }
  /** A new level from Zone 2 on costs a heart. */
  playLevel(n: number): void {
    if (!isUnlocked(this.save.map, n)) return this.go("map");
    const paidHeart = costsHeart(this.save.map, n);
    if (paidHeart) {
      const hearts = spendHeart(this.save.hearts, Date.now());
      if (!hearts) {
        this.run?.stop();
        return heartsSheet(this);
      }
      this.change((s) => (s.hearts = hearts));
    }
    this.play({ type: "level", level: n, paidHeart });
  }
  play(start: RunStart): void {
    if (location.hash === "#play") return this.begin(start);
    this.starting = start;
    location.hash = "#play";
  }
  private begin(start: RunStart): void {
    this.starting = null;
    this.clear();
    this.change((s) => {
      if (start.type === "arcade") {
        s.lastMode = "arcade";
        s.sawTutorial = true;
      } else if (start.type === "level") s.lastMode = "map";
    });
    this.screen.hidden = true;
    this.screen.replaceChildren();
    document.body.classList.add("is-playing");
    this.run = new Play(this, start);
  }

  // Panels

  get hasPanel(): boolean {
    return !this.panel.hidden;
  }
  openPanel(label: string, content: (Node | string | null | undefined | false | 0)[], options: PanelOptions = {}): void {
    const { tone, guard, confetti, close, sheet, steps } = options;
    const dialog = h("div", { class: `dialog ${tone ? `dialog--${tone}` : ""} ${sheet ? "dialog--sheet" : ""} ${steps ? "dialog--steps" : ""}`, role: "dialog", tabIndex: -1, aria: { modal: "true", label } },
      close && h("button", { type: "button", class: "iconkey dialog__close", aria: { label: "Close" }, onclick: close }, icon("close", 20)),
      ...content.map((c) => c || null));
    this.closing = close;
    this.panel.replaceChildren(dialog, ...(confetti && !reducedMotion() ? [this.confetti()] : []));
    this.panel.classList.toggle("is-sheet", !!sheet);
    this.panel.hidden = false;
    this.screen.inert = this.hud.inert = true;
    const ready = (): void => {
      dialog.inert = false;
      (dialog.querySelector<HTMLElement>(".key.go:not(:disabled)") ?? dialog).focus({ preventScroll: true });
    };
    if (!guard) return ready();
    dialog.inert = true;
    setTimeout(() => dialog.isConnected && ready(), GUARD);
  }
  closePanel(): void {
    this.closing = undefined;
    this.panel.hidden = true;
    this.panel.replaceChildren();
    this.screen.inert = this.hud.inert = false;
  }
  /** Tab stays inside the panel. */
  private keepFocus(e: KeyboardEvent): void {
    const list = [...this.panel.querySelectorAll<HTMLElement>("button:not(:disabled), a[href]")].filter((el) => el.offsetParent);
    const at = list.indexOf(document.activeElement as HTMLElement);
    const to = at < 0 ? (e.shiftKey ? list.length - 1 : 0) : (at + (e.shiftKey ? -1 : 1) + list.length) % list.length;
    e.preventDefault();
    list[to]?.focus();
  }
  private confetti(): HTMLElement {
    const colors = ["#7be01e", "#ffd62e", "#0b78b8", "#8a1fd6", "#d95a05"];
    return h("div", { class: "confetti", aria: { hidden: "true" } }, ...Array.from({ length: 70 }, (_, i) => h("i", {
      style: {
        left: `${Math.random() * 100}%`, background: colors[i % colors.length], "--turn": `${Math.random() * 1080 - 540}deg`, "--drift": `${Math.random() * 120 - 60}px`,
        "animation-delay": `${Math.random() * 0.6}s`, "animation-duration": `${2 + Math.random() * 1.6}s`,
      },
    })));
  }
}
