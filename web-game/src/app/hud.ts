/* What is over the field during a run: counts, timers, Burst and 2× (GameOverlayView, PlayControls). */
import { picture } from "../draw/view";
import { swatch } from "../draw/swatch";
import type { GameEngine } from "../engine/engine";
import type { Match, MatchPlayer } from "../engine/match";
import { MAGNET_TIME, SLOWDOWN_TIME } from "../engine/types";
import { KIND, type SpecialKind } from "../rules/hurdles";
import { LIVES } from "../rules/lives";
import { ATTACK_TITLE, BOTH_IN_BONUS, isTeam, type MatchMode, MODE } from "../rules/match";
import { starGoal, stars as starsFor } from "../rules/stars";
import { clock, fmt, h } from "./dom";
import { menuIcon, setIcon } from "./parts";
import type { RunStart } from "./play";

const NOTE_TIME = 3;

/** The one number a match is about. */
export function matchNumber(mode: MatchMode, p: MatchPlayer): string {
  const { target, group } = MODE[mode];
  if (group !== "sprint") return clock(p.run.elapsed);
  return target && target <= 100 ? `${p.run.progress}/${target}` : fmt(p.run.score);
}

/** Writes only what changed: this runs for every picture. */
function text(el: HTMLElement, value: string): void {
  if (el.textContent !== value) el.textContent = value;
}
function show(el: HTMLElement, on: boolean): void {
  if (el.hidden === on) el.hidden = !on;
}

export class Hud {
  readonly el: HTMLElement;
  private readonly gems = h("b");
  private readonly rings = h("b");
  private readonly score = h("output", { class: "hud__score" });
  private readonly lives = h("div", { class: "hud__lives", role: "img" });
  private livesShown = -1;
  private readonly timers: { el: HTMLElement; left: (run: GameEngine) => number; total: number; name: string }[];
  private readonly burst = h("button", { type: "button", class: "round round--burst" }, h("i", { class: "round__fill" }), h("span", { aria: { hidden: "true" } }, "★"));
  private readonly speed = h("button", { type: "button", class: "round round--speed" }, h("small", { aria: { hidden: "true" } }, "▶▶"), h("span", { aria: { hidden: "true" } }, "2×"), h("em"));
  private readonly middle = h("div", { class: "hud__middle" });
  private readonly warning = h("div", { class: "hud__warning", role: "status" });
  private readonly note = h("div", { class: "hud__note", role: "status" });
  private noteLeft = 0;
  private readonly count = h("div", { class: "hud__count", role: "timer" }, h("b"), h("span", {}, "GET READY"));
  private readonly more: (() => void)[] = [];

  constructor(
    private readonly run: GameEngine,
    start: RunStart,
    match: Match | undefined,
    private readonly bankGems: () => number,
    controls: { slide: boolean; pause(): void; burst(): void; speed(): void },
  ) {
    const badge = (kind: "magnet" | "slowdown" | "shield", name: string, total: number, left: (r: GameEngine) => number) =>
      ({ el: h("div", { class: `timer timer--${kind}`, role: "img", hidden: true }, picture(kind, 22)), left, total, name });
    this.timers = [
      badge("magnet", "Magnet", MAGNET_TIME, (r) => r.magnetLeft),
      badge("slowdown", "Slowdown", SLOWDOWN_TIME, (r) => r.slowdownLeft),
      badge("shield", "Shield", LIVES.shieldSeconds, (r) => r.shieldLeft),
    ];
    // At once on touch, and by keyboard too.
    const press = (el: HTMLElement, act: () => void): void => {
      el.addEventListener("pointerdown", (e) => {
        e.preventDefault();
        e.stopPropagation();
        act();
      });
      el.addEventListener("click", (e) => e.detail === 0 && act());
    };
    press(this.burst, controls.burst);
    press(this.speed, controls.speed);
    this.speed.title = "Tap for 2× speed. Tap twice to have it always come back.";
    const pause = h("button", { type: "button", class: "hud__pause", onclick: controls.pause, aria: { label: "Pause" } }, h("i"), h("i"));
    this.el = h("div", { class: `hud ${controls.slide ? "hud--right" : ""} ${match ? "hud--match" : ""}` },
      h("div", { class: "hud__left" },
        h("div", { class: "hud__row" }, pause,
          // On a level they are on the pause and result panels instead.
          start.type !== "level" && h("span", { class: "count count--gem" }, picture("gem", 14), this.gems),
          start.type !== "level" && h("span", { class: "count count--ring" }, picture("ring", 14), this.rings)),
        !match && run.hasLives && this.lives,
        !match && h("div", { class: "hud__timers" }, ...this.timers.map((t) => t.el))),
      start.type === "practice" ? h("div", { class: "hud__score hud__score--word" }, "Practice") : start.type !== "level" && this.score,
      this.middle, this.warning, this.note,
      run.hasBurst && h("div", { class: "hud__keys" }, this.burst, run.hasDoubleSpeed && this.speed),
      this.count);
    if (start.type === "level") this.addLevel(start.level);
    if (match) this.addMatch(match);
    this.warning.hidden = this.note.hidden = true;
  }

  private addLevel(number: number): void {
    const { run } = this;
    const level = run.mode.type === "level" ? run.mode.level : null;
    if (!level) return;
    // One bar with the count inside, and the stars a pass would earn now (LevelHUD).
    const bar = h("i");
    const passed = h("b");
    const starIcons = [1, 2, 3].map(() => menuIcon("star-off", 27));
    const goal = starGoal(number);
    const goalIcon = menuIcon(goal?.icon ?? "check", 18);
    const goalText = h("span");
    const goalChip = h("span", { class: "goalchip" }, goalIcon, goalText);
    const row = h("div", { class: `hud__progress ${level.boss ? "is-boss" : ""}`, role: "img" }, h("span", { class: "hud__road" }, bar, passed), h("span", { class: "starrow" }, ...starIcons));
    this.el.classList.add("hud--level");
    this.middle.append(row, ...(goal ? [goalChip] : []));
    let best = 1;
    this.more.push(() => {
      const done = Math.min(run.barsPassed, level.goalBars);
      bar.style.width = done ? `max(24px, ${(100 * done) / level.goalBars}%)` : "0";
      text(passed, `${done} / ${level.goalBars}`);
      const lost = !!goal?.isLost(run.feats);
      const met = !goal || (goal.isMet(run.feats) && !lost);
      const n = starsFor(number, run.ringShare, run.usedResume, met);
      const thirdLost = run.usedResume || lost;
      starIcons.forEach((star, i) => setIcon(star, i < n ? "star" : i === 2 && thirdLost ? "star-lost" : "star-off"));
      // The share swings while only a few rings have gone by. A star flashes the first time only.
      if (n > best && done >= 5) {
        best = n;
        starIcons[n - 1].classList.add("is-new");
      }
      const label = `${level.boss ? "Boss" : "Level"} ${number}, ${done} of ${level.goalBars} bars, ${n} of 3 stars${thirdLost ? ", three stars no longer possible" : goal && !met ? `, three stars need ${goal.text}` : ""}`;
      if (row.ariaLabel !== label) row.ariaLabel = label;
      if (!goal) return;
      setIcon(goalIcon, met ? "check" : goal.icon);
      text(goalText, goal.chip(run.feats));
      goalChip.classList.toggle("is-met", met);
      goalChip.classList.toggle("is-lost", lost);
    });
  }

  private addMatch(match: Match): void {
    const { mode } = match.options;
    const rows = match.players.map((p) => {
      const value = h("b");
      const el = h("div", { class: "player" }, picture("ball", 12, p.color), h("span", {}, p.name), value);
      this.more.push(() => {
        const dead = p.run.state === "dead";
        text(value, p.rescue && !p.out ? "Down" : matchNumber(mode, p));
        el.classList.toggle("is-out", dead);
      });
      return el;
    });
    // Two teams: yours on the left. Otherwise the first half.
    const isLeft = (i: number): boolean => (mode === "tagTeam" ? match.players[i].team === 0 : i < Math.ceil(rows.length / 2));
    this.el.append(h("div", { class: "hud__players" },
      h("div", {}, ...rows.filter((_, i) => isLeft(i))), h("div", {}, ...rows.filter((_, i) => !isLeft(i)))));
    this.el.append(h("div", { class: "hud__timers hud__timers--match" }, ...this.timers.map((t) => t.el)));
    const chip = h("div", { class: "hud__chip" });
    const rescue = h("div", { class: "hud__rescue", hidden: true }, h("span", { aria: { hidden: "true" } }, "♥"), h("b"));
    this.middle.classList.add("hud__middle--match");
    this.middle.append(chip, rescue);
    const { timeLimit } = MODE[mode];
    this.more.push(() => {
      const left = timeLimit ? Math.max(0, Math.ceil(timeLimit - this.run.elapsed)) : 0;
      text(chip, timeLimit ? clock(left) : this.run.bothIn && isTeam(mode) ? `×${BOTH_IN_BONUS}` : "");
      show(chip, !!chip.textContent);
      chip.classList.toggle("is-low", !!timeLimit && left < 10);
      const down = match.players.find((p) => p.team === match.you.team && p.rescue && !p.out);
      show(rescue, !!down && isTeam(mode));
      if (down?.rescue) text(rescue.querySelector("b")!, `${down === match.you ? "Partner gets rings" : "Rescue"} ${down.rescue.got}/${down.rescue.cost}`);
    });
  }

  /** A new kind of bar: a note at the top for a moment. */
  showNote(kind: SpecialKind): void {
    this.note.replaceChildren(swatch({ kind }, 46), h("div", {}, h("b", {}, `New: ${KIND[kind].name} bar`), h("span", {}, KIND[kind].hint)));
    this.note.hidden = false;
    this.noteLeft = NOTE_TIME;
  }

  /** `waiting`: seconds to show in a countdown, or 0. */
  update(dt: number, waiting: number): void {
    const { run } = this;
    text(this.gems, fmt(run.mode.type === "practice" ? run.practiceGems : this.bankGems()));
    text(this.rings, fmt(run.rings));
    text(this.score, fmt(run.score));
    if (run.hasLives && run.lives !== this.livesShown) {
      this.livesShown = run.lives;
      this.lives.replaceChildren(...Array.from({ length: Math.max(run.lives, LIVES.start) }, (_, i) => {
        const ball = picture("ball", 13);
        if (i >= run.lives) ball.style.opacity = "0.2";
        return ball;
      }));
      this.lives.setAttribute("aria-label", run.lives === 1 ? "1 life" : `${run.lives} lives`);
    }
    for (const t of this.timers) {
      const left = t.left(run);
      show(t.el, left > 0);
      if (left <= 0) continue;
      t.el.style.setProperty("--left", String(Math.min(1, left / t.total)));
      const label = `${t.name} ${Math.ceil(left)} seconds`;
      if (t.el.ariaLabel !== label) t.el.ariaLabel = label;
    }
    if (run.hasBurst) {
      const part = run.burstCharge / run.burstCost;
      this.burst.style.setProperty("--part", String(part));
      this.burst.classList.toggle("is-ready", part >= 1);
      const label = part >= 1 ? "Burst ready" : `Burst charge ${run.burstCharge} of ${run.burstCost}`;
      if (this.burst.ariaLabel !== label) this.burst.ariaLabel = label;
    }
    if (this.speed.dataset.mode !== run.doubleSpeed) {
      this.speed.dataset.mode = run.doubleSpeed;
      this.speed.ariaLabel = `2× speed ${run.doubleSpeed}`;
      text(this.speed.querySelector("em")!, { off: "", manual: "ON", auto: "AUTO" }[run.doubleSpeed]);
    }
    const high = run.highWarning;
    const warning = run.incomingAttack ? `${ATTACK_TITLE[run.incomingAttack]} incoming!` : high !== null ? `Get low! ${high.toFixed(1)}` : "";
    text(this.warning, warning);
    show(this.warning, !!warning);
    if (this.noteLeft > 0 && !waiting) {
      this.noteLeft -= dt;
      if (this.noteLeft <= 0) this.note.hidden = true;
    }
    show(this.count, waiting > 0);
    if (waiting > 0) text(this.count.querySelector("b")!, String(Math.ceil(waiting)));
    for (const update of this.more) update();
  }
}
