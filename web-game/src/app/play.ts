/* One run on the screen, from its start to what comes after it. */
import { ROOMS, RunView } from "../draw/view";
import { swatch } from "../draw/swatch";
import { Bot } from "../engine/bot";
import { GameEngine } from "../engine/engine";
import { Match } from "../engine/match";
import { type Field, type RunHost, type RunMode, STEP } from "../engine/types";
import { newSeed } from "../rules/course";
import { KIND, type SpecialKind } from "../rules/hurdles";
import { level as mapLevel, LEVEL_COUNT, zoneNumber } from "../rules/levels";
import { isTeam, MODE } from "../rules/match";
import { costsHeart, isGentle, isZoneOpen, levelsPassed, noteDeath, refundHeart, resumePrice, totalStars, ZONE_COUNT } from "../rules/progress";
import { levelReward, missedReason, missing, starGoal, stars as starsFor } from "../rules/stars";
import type { App } from "./app";
import { type Action, bank, button, clock, fmt, h, icon, plural, tiles } from "./dom";
import { ballTrack, countUp, gain, heartPrice, heartsRow, menuIcon, pictureKey, ringMeter } from "./parts";
import { Hud, matchNumber } from "./hud";
import { Steering } from "./input";

export type RunStart = { type: "arcade" } | { type: "level"; level: number; paidHeart: boolean } | { type: "practice" } | { type: "match" };

/** The fall is seen first, then the panel. */
const PANEL_DELAY = 700;
const DOUBLE_TAP = 320;
const MATCH_COUNTDOWN = 3;

export class Play {
  readonly field: Field;
  private readonly run: GameEngine;
  private readonly match?: Match;
  private readonly view: RunView;
  private readonly hud: Hud;
  private readonly steering: Steering;
  private readonly off = new AbortController();
  private frame = 0;
  private last = 0;
  private left = 0;
  /** Matches have no pause in the rules: the whole match waits instead. */
  private matchHeld = false;
  private matchCount = 0;
  private timer = 0;
  private resumes = 0;
  /** The first death of this run has been counted. */
  private counted = false;
  private bestBefore: number;
  private lastTap = { at: 0, wasAuto: false };
  private watching = false;
  private over = false;
  private stopped = false;
  /** Sounds of the stars, still to come. */
  private cues: number[] = [];
  /** With `?bot` on the dev server the run plays itself, to look at what comes after it. */
  private bot: Bot | null = null;

  constructor(private readonly app: App, private readonly start: RunStart) {
    const { save } = app;
    this.field = app.field;
    this.bestBefore = save.best;
    const host: RunHost = {
      effect: (e) => this.view.add(e),
      sound: (cue) => app.sound.play(cue),
      gems: (n) => app.change((s) => (s.gems += n)),
      metBar: (kind) => this.met(kind),
      died: () => this.died(),
      cleared: () => this.later(() => this.levelPassed()),
    };
    const seed = newSeed();
    // Before the run: a level says its number as it is made.
    this.view = new RunView(app.canvas, this.field, start.type === "level" ? { zone: mapLevel(start.level).zone }
      : { room: start.type === "match" ? ROOMS[Number(seed % BigInt(ROOMS.length))] : ROOMS[0] });
    if (start.type === "match") {
      this.match = new Match({ ...save.match, seed }, this.field, host);
      this.run = this.match.you.run;
    } else {
      const mode: RunMode = start.type === "level" ? { type: "level", level: mapLevel(start.level) }
        : start.type === "practice" ? { type: "practice", options: save.practice } : { type: "arcade", gentle: isGentle(save.rounds) };
      this.run = new GameEngine(mode, this.field, host);
    }
    this.steering = new Steering(app.canvas, this.run, save.control, (x) => app.toField(x));
    this.hud = new Hud(this.run, start, this.match, () => app.save.gems, {
      slide: save.control === "slide", pause: () => this.pause(), burst: () => this.burst(), speed: () => this.speed(),
    });
    app.hud.replaceChildren(this.hud.el);
    if (import.meta.env.DEV && new URLSearchParams(location.search).has("bot")) this.bot = new Bot(this.run);
    const options = { signal: this.off.signal };
    addEventListener("keydown", (e) => this.key(e), options);
    document.addEventListener("visibilitychange", () => document.hidden && this.pause(), options);
    this.last = performance.now();
    this.frame = requestAnimationFrame((t) => this.tick(t));
  }

  resize(): void {
    this.view.resize();
  }

  /** Ends it for good. What was collected stays. */
  stop(): void {
    if (this.stopped) return;
    this.stopped = true;
    this.bankRun();
    cancelAnimationFrame(this.frame);
    clearTimeout(this.timer);
    this.cues.forEach((t) => clearTimeout(t));
    this.off.abort();
    this.steering.stop();
    this.app.hud.replaceChildren();
  }

  // The loop

  private tick(now: number): void {
    const dt = Math.min(0.1, Math.max(0, (now - this.last) / 1000));
    this.last = now;
    const { run, match } = this;
    const before = run.state;
    if (this.matchCount > 0) this.matchCount = Math.max(0, this.matchCount - dt);
    const held = run.state === "paused" || this.matchHeld || this.matchCount > 0;
    if (!held) {
      this.left += dt;
      while (this.left >= STEP) {
        this.left -= STEP;
        this.bot?.steer(STEP);
        if (match) match.step(STEP);
        else run.step(STEP);
      }
    }
    if (before === "countdown" && run.state === "play") this.steering.apply();
    if (match?.over && !this.over) {
      this.over = true;
      this.later(() => this.matchResult());
    }
    this.view.draw(run, held ? 1 : this.left / STEP, dt, match);
    this.hud.update(held ? 0 : dt, this.matchHeld ? 0 : this.matchCount || (run.state === "countdown" ? run.countdown : 0));
    this.frame = requestAnimationFrame((t) => this.tick(t));
  }

  /** After the fall. Nothing comes up once the run is left. */
  private later(act: () => void, delay = PANEL_DELAY): void {
    clearTimeout(this.timer);
    this.timer = window.setTimeout(act, delay);
  }

  // Controls

  private key(e: KeyboardEvent): void {
    if (e.ctrlKey || e.metaKey || e.altKey || e.repeat) return;
    const pausing = e.code === "KeyP" || e.code === "Escape";
    if (this.isPaused && pausing) {
      e.preventDefault();
      return this.unpause();
    }
    if (this.app.hasPanel) return;
    if (pausing) this.pause();
    else if (e.code === "Space") this.burst();
    else if (e.code === "KeyX") this.speed();
    else return;
    e.preventDefault();
  }
  private burst(): void {
    if (!this.matchHeld && this.matchCount <= 0) this.run.burst();
  }
  /** One tap: on or off. A second one right after: it comes back by itself. */
  private speed(): void {
    const now = performance.now();
    if (now - this.lastTap.at < DOUBLE_TAP && !this.lastTap.wasAuto) {
      if (this.run.doubleSpeed !== "auto") this.run.armDoubleSpeed();
      this.lastTap.at = 0;
      return;
    }
    this.lastTap = { at: now, wasAuto: this.run.doubleSpeed === "auto" };
    this.run.tapDoubleSpeed();
  }

  private get isPaused(): boolean {
    return this.run.state === "paused" || this.matchHeld;
  }
  private pause(): void {
    if (this.isPaused) return;
    if (this.match) {
      // Once you are out there is a panel, and nothing to wait for.
      if (this.run.state === "dead" && !this.match.you.rescue) return;
      this.matchHeld = true;
      this.run.setMove("none");
    } else if (!this.run.pause()) return;
    this.pausePanel();
  }
  private unpause(): void {
    this.app.closePanel();
    if (this.matchHeld) {
      this.matchHeld = false;
      this.matchCount = MATCH_COUNTDOWN;
    } else this.run.unpause();
  }

  private pausePanel(): void {
    const { run, app, start } = this;
    const l = start.type === "level" ? mapLevel(start.level) : null;
    const name = l ? `${l.boss ? "Boss" : "Level"} ${l.number}` : "Paused";
    const sound = h("button", { type: "button", class: "key small" });
    const label = (): void => sound.replaceChildren(icon(app.save.sound ? "sound" : "mute", 20), app.save.sound ? "Sound on" : "Sound off");
    sound.onclick = () => {
      app.change((s) => (s.sound = !s.sound));
      label();
    };
    label();
    app.openPanel("Paused", [
      h("h2", { class: l?.boss ? "is-red" : "" }, name),
      tiles(l ? ["Bars", fmt(run.barsPassed), "sky"] : ["Level", String(run.level), "sky"], ["Rings", fmt(run.rings), "gold"],
        start.type === "practice" ? ["Time", clock(run.elapsed)] : ["Score", fmt(run.score)]),
      button({ text: "Resume", kind: "go", run: () => this.unpause() }),
      button(this.exit()),
      sound,
    ]);
  }
  /** The way out, by kind of run. */
  private exit(): Action {
    const { app, start } = this;
    switch (start.type) {
      case "level": return { text: "Map", run: () => app.go("map") };
      case "practice": return { text: "End Practice", run: () => app.go("practice") };
      case "match": return { text: "Leave match", run: () => app.go("match") };
      default: return { text: "Main Menu", run: () => app.go("home") };
    }
  }

  // Counting

  private met(kind: SpecialKind): void {
    if (this.app.save.metBars.includes(kind)) return;
    this.app.change((s) => s.metBars.push(kind));
    this.hud.showNote(kind);
  }

  /** Rings and the best score, whichever way the run ends. */
  private bankRun(): void {
    const rings = this.run.takeRings();
    this.app.change((s) => {
      s.rings += rings;
      if (this.start.type === "arcade") s.best = Math.max(s.best, this.run.score);
    });
  }

  private died(): void {
    // In a match the panel waits for what the others do.
    if (this.match) {
      this.later(() => this.outOfMatch());
      return;
    }
    this.bankRun();
    if (this.start.type === "practice") return this.later(() => this.practiceDeath());
    let help = false;
    this.app.change((s) => {
      if (this.start.type === "arcade" && !this.counted) s.rounds++;
      const noted = noteDeath(s.quickDeaths, this.run.elapsed, new Date().toLocaleDateString("sv"));
      s.quickDeaths = noted.next;
      help = noted.help;
    });
    this.counted = true;
    this.later(() => (this.start.type === "level" ? this.levelDeath(help) : this.gameOver(help)));
  }

  private comeBack(): void {
    this.app.closePanel();
    this.run.resume();
  }

  /** Three quick deaths in a row: once a day it is free. */
  private resumeKey(free: boolean, losesStar = false): HTMLElement {
    const { app } = this;
    if (free) return button({ text: "Resume · Free", run: () => this.comeBack() });
    const extra = losesStar ? h("span", { class: "starprice", role: "img", aria: { label: "rules out 3 stars" } }, menuIcon("star-lost", 26)) : undefined;
    const { tier, cost } = resumePrice(app.save.resumes, this.resumes);
    const kind = tier === "rings" ? "ring" : "gem";
    const short = cost - (kind === "ring" ? app.save.rings : app.save.gems);
    return button({
      text: "Resume", kind, price: { kind, cost }, extra, off: short > 0 && `Need ${plural(short, `more ${kind}`)}`,
      run: () => {
        app.change((s) => {
          if (kind === "ring") s.rings -= cost;
          else s.gems -= cost;
          s.resumes++;
        });
        this.resumes++;
        this.comeBack();
      },
    });
  }

  private tip(help: boolean): HTMLElement | null {
    const { run, app } = this;
    const bar = run.deathBar;
    if (bar) {
      return h("div", { class: "card card--row" }, swatch({ kind: bar }, 46), h("p", {}, h("b", {}, KIND[bar].deathLine), h("br"), KIND[bar].hint),
        this.start.type === "arcade" && button({
          text: "Practice", kind: "small",
          run: () => {
            app.change((s) => (s.practice.bars = [bar]));
            app.play({ type: "practice" });
          },
        }));
    }
    if (!help) return null;
    const [title, text] = run.diedAtBottom ? ["Saw trouble?", "Wait for a bar below, then drop."] : ["Red line trouble?", "Roll off the edge sooner."];
    return h("div", { class: "card card--help" }, h("b", {}, title), h("p", {}, text));
  }

  // What comes after

  private gameOver(help: boolean): void {
    const { run, app } = this;
    const { save } = app;
    const record = this.bestBefore > 0 && run.score > this.bestBefore;
    const gap = run.score - this.bestBefore;
    const near = !this.bestBefore || run.score < this.bestBefore * 0.8 ? null
      : gap > 0 ? `Congrats! ${fmt(gap)} over your old best` : gap === 0 ? "You matched your best" : `${fmt(-gap)} to beat your best`;
    const share = `${record ? `New best in Stay Low: ${fmt(run.score)}, level ${run.level}!` : `I scored ${fmt(run.score)} in Stay Low and reached level ${run.level}!`} Can you beat it? https://staylow.io`;
    const score = h("output", { aria: { label: fmt(run.score) } });
    const top = [
      h("h2", { class: record ? "is-gold" : "is-red" }, record ? "New Best!" : "Game Over"),
      h("p", { class: "result" }, h("small", {}, "Score"), score),
      near && h("p", { class: "near" }, near),
    ];
    const options = { tone: "red", guard: true, confetti: record, steps: true } as const;
    // After a few quick deaths: what went wrong and one free resume. Nothing else, so a new player sees what to do.
    if (help) {
      app.openPanel("Game Over", [...top, this.tip(true), button({ text: "Resume · Free", kind: "go", run: () => this.comeBack() }), h("button", { type: "button", class: "link", onclick: () => app.go("home") }, "Back to Home")], options);
      countUp(score, 0, run.score, 350);
      return;
    }
    app.openPanel("Game Over", [
      ...top,
      tiles(["Level", String(run.level), "sky"], ["Rings", fmt(run.rings), "gold"]),
      bank(save.rings, save.gems),
      this.tip(false),
      button({ text: "Play Again", kind: "go", run: () => app.play({ type: "arcade" }) }),
      button({ text: "Main Menu", run: () => app.go("home") }),
      this.resumeKey(false),
      this.shareLink("Share Score", share),
    ], options);
    countUp(score, 0, run.score, 350);
  }

  private shareLink(title: string, text: string): HTMLElement {
    const link = h("button", { type: "button", class: "link" }, title);
    link.onclick = async () => {
      try {
        if (navigator.share) await navigator.share({ text });
        else {
          await navigator.clipboard.writeText(text);
          link.textContent = "Copied";
        }
      } catch { /* closed without sharing, or not allowed here */ }
    };
    return link;
  }

  private levelDeath(help: boolean): void {
    const { run, app, start } = this;
    if (start.type !== "level") return;
    const l = mapLevel(start.level);
    const done = Math.min(run.barsPassed, l.goalBars);
    const share = done / l.goalBars;
    const left = Math.max(1, l.goalBars - done);
    const close = share >= 0.8;
    const costs = costsHeart(app.save.map, l.number);
    const bar = run.deathBar;
    app.openPanel(`${l.boss ? "Boss" : "Level"} ${l.number} ended`, [
      h("h2", { class: close ? "is-orange" : "is-red" }, close ? "So close!" : `${l.boss ? "Boss" : "Level"} ${l.number}`),
      h("div", { class: "howfar" },
        h("output", {}, close ? `Just ${plural(left, "bar")} to go` : `${done} / ${l.goalBars} bars`),
        bar && h("p", {}, KIND[bar].deathLine), ballTrack(share)),
      costs && heartsRow(app),
      help && !bar && this.tip(true),
      button({ text: "Retry", kind: "go", extra: costs ? heartPrice() : undefined, run: () => app.playLevel(l.number) }),
      button({ text: "Map", run: () => app.go("map") }),
      this.resumeKey(help, true),
    ], { tone: "red", guard: true });
  }

  private levelPassed(): void {
    const { run, app, start } = this;
    if (start.type !== "level") return;
    this.bankRun();
    const l = mapLevel(start.level);
    const before = app.save.map[l.number] ?? 0;
    const goal = starGoal(l.number);
    const share = run.ringShare;
    const got = starsFor(l.number, share, run.usedResume, !goal || goal.isMet(run.feats));
    const reward = levelReward(l, { stars: got, before, rings: run.rings, gems: run.gemsFound });
    const from = app.currentLevel;
    const banked = { rings: app.save.rings, gems: app.save.gems };
    const nextZone = zoneNumber(l.number) + 1;
    const wasOpen = nextZone > ZONE_COUNT || isZoneOpen(app.save.map, nextZone);
    app.change((s) => {
      s.map[l.number] = Math.max(before, got);
      s.rings += reward.extraRings + reward.newStarRings;
      s.gems += reward.extraGems + reward.bonusGems;
      if (start.paidHeart) s.hearts = refundHeart(s.hearts, Date.now());
    });
    const { map } = app.save;
    const zone = !wasOpen && isZoneOpen(map, nextZone) ? nextZone : undefined;
    const title = got > before && totalStars(map) === LEVEL_COUNT * 3 ? "Legend" : !before && levelsPassed(map) === LEVEL_COUNT ? "Champion" : undefined;
    const rings = reward.extraRings + reward.newStarRings;
    const gems = reward.extraGems + reward.bonusGems;
    const doubled = reward.extraRings > 0 || reward.extraGems > 0;
    const next = missing(l.number, share, run.usedResume, run.feats);
    const why = missedReason(l.number, share, run.usedResume, run.feats);
    const great = got === 3 || l.boss !== null;
    const pills = bank(app.save.rings, app.save.gems);
    app.openPanel(l.boss ? "Boss beaten" : `Level ${l.number} passed`, [
      l.boss !== null && h("div", { class: "crowned" }, menuIcon("crown", 78)),
      h("h2", { class: l.boss ? "is-flame" : "is-lime" }, l.boss ? "Boss beaten!" : `Level ${l.number} passed`),
      h("div", { class: `bigstars ${great ? "is-great" : ""}`, role: "img", aria: { label: `${got} of 3 stars` } },
        ...[1, 2, 3].map((i) => h("span", {}, menuIcon("star-off", i === 2 ? 98 : 80), i <= got && menuIcon("star", i === 2 ? 98 : 80)))),
      ringMeter(l.number, share),
      next && h("p", { class: "nexttime", title: why ?? "" }, menuIcon(next.icon, 26), `Next time: ${next.text}`),
      (rings > 0 || gems > 0) && h("div", { class: "gains" }, rings > 0 && gain("ring", rings), gems > 0 && gain("gem", gems), doubled && h("b", { class: "times" }, "×2")),
      pills,
      h("div", { class: "trio" },
        pictureKey("replay", "Replay", () => app.playLevel(l.number)),
        button({ text: "Next", kind: "go", run: () => app.showMap({ from, open: true, zone, title }) }),
        pictureKey("map", "Map", () => app.showMap({ from, open: false, zone, title }))),
    ], { guard: true, confetti: great });
    const [ringCount, gemCount] = pills.querySelectorAll("b");
    countUp(ringCount, banked.rings, app.save.rings, 1400);
    countUp(gemCount, banked.gems, app.save.gems, 1400);
    for (let i = 1; i <= got; i++) this.cues.push(window.setTimeout(() => app.sound.play(`star${i as 1 | 2 | 3}`), 150 + 250 * i));
    if (great) this.cues.push(window.setTimeout(() => app.sound.play("win"), 400 + 250 * got));
  }

  private practiceDeath(): void {
    const { run, app } = this;
    app.openPanel("Practice", [
      h("h2", {}, "Practice"),
      tiles(["Time", clock(run.elapsed)], ["Deaths", String(run.deaths), "flame"]),
      this.tip(false),
      button({ text: "Continue", kind: "go", run: () => this.comeBack() }),
      button({ text: "End Practice", run: () => app.go("practice") }),
    ], { guard: true });
  }

  // Matches

  private outOfMatch(): void {
    const match = this.match!;
    const { you } = match;
    // Back in already, or the partner can still do it.
    if (this.over || this.watching || !you.out) return;
    const left = match.players.filter((p) => p.run.state !== "dead");
    this.app.openPanel("You're Out", [
      h("h2", { class: "is-red" }, "You're Out"),
      h("p", { class: "near" }, left.length === 1 ? `${left[0].name} is still playing.` : `${left.length} players are still playing.`),
      button({
        text: "See the result", kind: "go",
        run: () => {
          match.skipToEnd();
          this.over = true;
          this.matchResult();
        },
      }),
      button({ text: "Watch", run: () => this.watch() }),
      button({ text: "Exit", run: () => this.app.go("home") }),
    ], { tone: "red", guard: true });
  }
  private watch(): void {
    this.watching = true;
    this.app.closePanel();
  }

  private matchResult(): void {
    const match = this.match!;
    const { app, run } = this;
    const { mode } = match.options;
    const { table } = match;
    const result = match.outcome;
    this.bankRun();
    const mine = table.find((r) => r.player === match.you)!.place;
    const title = mode === "tagDuo" ? "Game Over"
      : isTeam(mode) ? { win: "Your Team Wins!", lose: "Your Team Lost", draw: "Draw" }[result!]
      : result === "win" ? "You Win!" : result === "draw" ? "Draw" : mine === table.length ? "You Lose" : `${["", "1st", "2nd", "3rd"][mine] ?? `${mine}th`} Place`;
    const rescues = match.players.filter((p) => p.team === match.you.team).reduce((sum, p) => sum + p.rescues, 0);
    const rows = isTeam(mode) ? [...table].sort((a, b) => a.player.team - b.player.team) : table;
    app.openPanel(title, [
      result === "win" && h("div", { class: "trophy" }, icon("trophy", 56)),
      h("h2", { class: result === "win" ? "is-lime" : result === "lose" ? "is-red" : "" }, title),
      h("p", { class: "near" }, MODE[mode].title),
      h("ol", { class: "card table" }, ...rows.map(({ player, place }) =>
        h("li", { class: player === match.you ? "is-you" : "" },
          h("i", {}, mode === "tagTeam" ? `Team ${player.team + 1}` : mode === "tagDuo" ? "" : String(place)),
          h("span", { class: "dot", style: { background: player.color } }), h("span", {}, player.name), h("b", {}, matchNumber(mode, player))))),
      isTeam(mode) && h("p", { class: "small" }, `Your team made ${plural(rescues, "rescue")}.`),
      run.rings > 0 && h("p", { class: "small" }, `You keep your ${plural(run.rings, "ring")}.`),
      button({ text: "Rematch", kind: "go", run: () => app.play({ type: "match" }) }),
      button({ text: "Change match", run: () => app.go("match") }),
      button({ text: "Exit", run: () => app.go("home") }),
    ], { tone: result === "lose" ? "red" : undefined, guard: true, confetti: result === "win" });
  }
}

