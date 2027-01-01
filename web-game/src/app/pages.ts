/* Home and the pages before a run (HomeView, PracticeView, MatchPanel, SettingsView, TutorialView). */
import { swatch } from "../draw/swatch";
import { paint, picture } from "../draw/view";
import { drawBall, drawSaw } from "../draw/shapes";
import type { PracticeOptions } from "../engine/types";
import { KIND, KINDS } from "../rules/hurdles";
import { level as mapLevel } from "../rules/levels";
import { MODE, MODES } from "../rules/match";
import type { App } from "./app";
import { bank, button, fmt, h, icon, type Icon } from "./dom";
import { START_LEVELS } from "./save";
import { store } from "./store";

const page = (app: App, title: string, ...content: (Node | false | null)[]): HTMLElement =>
  h("section", { class: "page" },
    h("header", { class: "bar" }, h("button", { type: "button", class: "iconkey", aria: { label: "Back" }, onclick: () => app.go("home") }, icon("back")), h("h1", {}, title)),
    h("div", { class: "page__body" }, ...content));

export function homePage(app: App): HTMLElement {
  const { save } = app;
  const level = app.currentLevel;
  const map = app.nextMode === "map";
  const tile = (name: string, pic: Icon, run: () => void, wide = false): HTMLElement =>
    h("button", { type: "button", class: `tile ${wide ? "tile--wide" : ""}`, onclick: run }, icon(pic, 26), h("span", {}, name));
  return h("section", { class: "home" },
    h("div", { class: "home__top" }, bank(save.rings, save.gems),
      h("button", { type: "button", class: "iconkey", aria: { label: "Settings" }, onclick: () => app.go("settings") }, icon("gear"))),
    h("h1", { class: "home__title" }, h("span", {}, "stay"), h("span", {}, "low")),
    save.best > 0 && h("p", { class: "home__best" }, `BEST ${fmt(save.best)}`),
    h("button", { type: "button", class: "key go home__play", onclick: () => (map ? app.playLevel(level) : app.playArcade()) },
      h("span", {}, "PLAY"), h("small", {}, map ? `MAP · ${mapLevel(level).boss ? "BOSS" : "LEVEL"} ${level}` : "ARCADE")),
    h("div", { class: "home__tiles" },
      tile("Play the computer", "versus", () => app.go("match"), true),
      tile("Map", "map", () => app.go("map")), tile("Arcade", "endless", () => app.playArcade()),
      tile("Practice", "practice", () => app.go("practice")), tile("How to play", "help", () => app.go("how"))),
    h("a", { class: "home__store", href: store.url, target: "_blank", rel: "noopener noreferrer" }, store.long));
}

/** One choice out of a few. */
function chips<T extends string | number>(label: string, list: readonly (readonly [T, string])[], value: T, pick: (v: T) => void): HTMLElement {
  const keys = list.map(([v, text]) => h("button", { type: "button", class: "choice", aria: { pressed: String(v === value) }, onclick: () => {
    keys.forEach((k, i) => k.setAttribute("aria-pressed", String(list[i][0] === v)));
    pick(v);
  } }, text));
  return h("div", { class: "choices", role: "group", aria: { label } }, ...keys);
}
function toggle(name: string, on: boolean, change: (on: boolean) => void): HTMLElement {
  const box = h("input", { type: "checkbox", checked: on, role: "switch" });
  box.onchange = () => change(box.checked);
  return h("label", { class: "toggle" }, h("span", {}, name), box);
}

export function practicePage(app: App): HTMLElement {
  const { practice } = app.save;
  const SWITCHES: [keyof PracticeOptions & ("manyRings" | "gemsOften" | "magnetOften" | "slowdownOften" | "shieldOften" | "burstAlwaysFull" | "autoBurst"), string][] = [
    ["manyRings", "Many rings"], ["gemsOften", "Gems often"], ["magnetOften", "Magnet often"], ["slowdownOften", "Slowdown often"],
    ["shieldOften", "Shield often"], ["burstAlwaysFull", "Burst always full"], ["autoBurst", "Auto Burst"],
  ];
  const picks = KINDS.map((kind) => {
    const key = h("button", { type: "button", class: "pick", aria: { pressed: String(practice.bars.includes(kind)) } }, swatch({ kind }), h("span", {}, KIND[kind].name));
    key.onclick = () => {
      const on = !app.save.practice.bars.includes(kind);
      app.change((s) => (s.practice.bars = KINDS.filter((k) => (k === kind ? on : s.practice.bars.includes(k)))));
      key.setAttribute("aria-pressed", String(on));
    };
    return key;
  });
  return page(app, "Practice",
    h("p", { class: "lead" }, "No score. Rings and gems aren’t banked, and you can always continue."),
    h("h2", {}, "Speed level"), chips("Speed level", START_LEVELS.map((n) => [n, String(n)] as const), practice.startLevel, (n) => app.change((s) => (s.practice.startLevel = n))),
    h("h2", {}, "Special bars"), h("div", { class: "picks" }, ...picks),
    h("h2", {}, "Extras"),
    h("div", { class: "card" }, ...SWITCHES.map(([name, title]) => toggle(title, practice[name], (on) => app.change((s) => (s.practice[name] = on))))),
    h("div", { class: "page__foot" }, button({ text: "Start", kind: "go", run: () => app.play({ type: "practice" }) })));
}

export function matchPage(app: App): HTMLElement {
  const { match } = app.save;
  const summary = h("p", { class: "lead" }, MODE[match.mode].summary);
  const players = h("div", {}, h("h2", {}, "Players"),
    chips("Players", [[2, "2"], [3, "3"], [4, "4"]] as const, match.players as 2 | 3 | 4, (n) => app.change((s) => (s.match.players = n))));
  players.hidden = MODE[match.mode].players !== undefined;
  const groups = ([["survive", "Survive"], ["sprint", "Sprint"], ["team", "Team"]] as const).map(([group, title]) => h("div", {}, h("h2", {}, title),
    h("div", { class: "choices", role: "group", aria: { label: title } }, ...MODES.filter((m) => MODE[m].group === group).map((m) =>
      h("button", { type: "button", class: "choice", data: { mode: m }, aria: { pressed: String(m === match.mode) }, onclick: () => {
        app.change((s) => (s.match.mode = m));
        for (const key of document.querySelectorAll<HTMLElement>("[data-mode]")) key.setAttribute("aria-pressed", String(key.dataset.mode === m));
        summary.textContent = MODE[m].summary;
        players.hidden = MODE[m].players !== undefined;
      } }, MODE[m].title)))));
  return page(app, "Play the computer", summary, ...groups, players,
    h("h2", {}, "Computer players"), chips("Computer players", [[0, "Easy"], [1, "Normal"], [2, "Hard"]] as const, match.skill as 0 | 1 | 2, (n) => app.change((s) => (s.match.skill = n))),
    h("h2", {}, "Special bars"), chips("Special bars", ["None", "1", "2", "3", "4", "All"].map((t, i) => [i, t] as const), match.bars, (n) => app.change((s) => (s.match.bars = n))),
    h("p", { class: "small" }, "A full Burst sends a speed spike, cold bars or a rising saw to the best rival. Matches with friends are in the app."),
    h("div", { class: "page__foot" }, button({ text: "Start match", kind: "go", run: () => app.play({ type: "match" }) })));
}

export function settingsPage(app: App): HTMLElement {
  const { save } = app;
  const erase = button({ text: "Erase progress", run: () => {
    if (!erase.classList.contains("is-sure")) {
      erase.classList.add("is-sure");
      erase.replaceChildren(h("span", {}, "Tap again to erase everything"));
      return;
    }
    app.erase();
  } });
  return page(app, "Settings",
    h("h2", {}, "Controls"),
    chips("Controls", [["sides", "Two thumbs"], ["slide", "One thumb"]] as const, save.control, (v) => app.change((s) => (s.control = v))),
    h("p", { class: "small" }, "Two thumbs: hold the left or right half of the screen. One thumb: slide anywhere, and the ball follows. The arrow keys always work."),
    h("h2", {}, "Sound"),
    h("div", { class: "card" }, toggle("Sounds", save.sound, (on) => app.change((s) => (s.sound = on))), toggle("Music", save.music, (on) => app.change((s) => (s.music = on)))),
    h("h2", {}, "Progress"),
    h("p", { class: "small" }, "Stars, rings, gems and your best score are kept in this browser only. They are not shared with the app."),
    erase);
}

/** The app's five tutorial pages, one under the other. `first`: before the first run ever. */
export function howPage(app: App, first: boolean): HTMLElement {
  const step = (pic: Node, title: string, ...text: (string | Node)[]): HTMLElement => h("article", { class: "card step" }, pic, h("div", {}, h("h2", {}, title), h("p", {}, ...text)));
  const key = (name: string): HTMLElement => h("kbd", {}, name);
  const scene = paint([64, 64], (c) => {
    c.beginPath();
    c.roundRect(0, 0, 64, 64, 12);
    c.clip();
    c.fillStyle = "#f5f5f0";
    c.fillRect(0, 0, 64, 64);
    c.fillStyle = "#c72e2e";
    c.fillRect(0, 0, 64, 4);
    c.fillStyle = "#1a1a1c";
    c.fillRect(12, 36, 40, 6);
    drawBall(c, 30, 28, "#ff8c1f", 8);
    c.scale(0.5, 0.5);
    drawSaw(c, 128, 128, 0.2, 0);
  });
  const powers = h("div", { class: "powers" }, ...([["magnet", "Magnet"], ["slowdown", "Slowdown"], ["shield", "Shield"], ["life", "Life"]] as const).map(([kind, name]) => h("span", {}, picture(kind, 28), name)));
  return page(app, "How to play",
    first && h("p", { class: "welcome" }, "Welcome Bonus: ", picture("ring", 18), " 500 rings ", picture("gem", 18), " 10 gems"),
    step(scene, "Stay low", "Bars rise forever and carry you up with them. Touch the red line at the top or the saw at the bottom and you lose a life."),
    step(h("span", { class: "step__mark" }, "◀ ▶"), "Hold to move", "Hold the left or right half of the screen to roll that way. Let go to stop. On a keyboard: ", key("←"), " ", key("→"), "."),
    step(h("span", { class: "step__mark" }, "+200"), "Walk off to drop", "Roll off the edge of a bar to fall to a lower one. Each landing is +100, or +200 in the lower half."),
    step(picture("ring", 48), "Rings and combos", "Rings are +25 each, and +100 for all 3 or 4 on a bar. Fall past several bars for a combo, double from the lower half. Land safely to keep it."),
    h("article", { class: "card" }, h("h2", {}, "Power-ups"), powers,
      h("p", {}, "Burst fills with rings; tap it or press ", key("space"), " to clear every bar. 2× (", key("X"), ") makes the bars rise faster and doubles points down low. ", key("P"), " pauses."),
    ),
    h("div", { class: "page__foot" }, button(first ? { text: "Let’s Begin", kind: "go", run: () => app.play({ type: "arcade" }) } : { text: "Back", run: () => app.go("home") })));
}
