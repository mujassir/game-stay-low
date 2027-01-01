/* A match against computer players. Each one plays a run of its own on the same course, as phones do in the apps;
   this keeps the time, the attacks and the rescues, and says who won (MatchCenter). */
import { type Attack, ATTACKS, isTeam, type MatchMode, matchOutcome, MODE, type Outcome, place, rescueCost, team, teamOutcome } from "../rules/match";
import { Bot, type Skill, SKILLS } from "./bot";
import { GameEngine } from "./engine";
import { BALL_R, type Bar, type Field, type RunHost } from "./types";

export interface MatchOptions {
  mode: MatchMode;
  /** You included. */
  players: number;
  /** 0 to 2. */
  skill: number;
  /** 0 to 5: which special bars the match has. */
  bars: number;
  seed: bigint;
}

export interface MatchPlayer {
  name: string;
  color: string;
  team: number;
  run: GameEngine;
  /** Out for good. */
  out: boolean;
  /** Tag Team: down, and how many rings the partner has toward the rescue. */
  rescue: { got: number; cost: number } | null;
  rescues: number;
}

/** The player's ball first. */
export const COLORS = ["#ff8c1f", "#3b9dff", "#ff4da8", "#8a5cff"];
const NAMES = ["Mia", "Leo", "Zoe", "Sam", "Ava", "Max", "Noa", "Kai", "Ivy", "Eli"];
const START_COUNTDOWN = 3;

export class Match {
  readonly players: MatchPlayer[];
  over = false;
  private readonly bots: (Bot | null)[];

  constructor(readonly options: MatchOptions, field: Field, host: RunHost) {
    const { mode, seed, bars } = options;
    const count = MODE[mode].players ?? options.players;
    const names = [...NAMES].sort(() => Math.random() - 0.5);
    this.players = Array.from({ length: count }, (_, i) => {
      const own: RunHost = i === 0 ? host : {};
      const run = new GameEngine({ type: "match", seed, mode, bars }, field, {
        ...own,
        burst: () => this.attack(i),
        assist: (kind, seconds) => this.assist(i, kind, seconds),
        sound: (cue) => own.sound?.(cue),
      });
      run.beginCountdown(START_COUNTDOWN);
      return { name: i === 0 ? "You" : names[i], color: COLORS[i], team: isTeam(mode) ? team(i, mode) : i, run, out: false, rescue: null, rescues: 0 };
    });
    this.bots = this.players.map((p, i) => (i === 0 ? null : new Bot(p.run, vary(SKILLS[options.skill]))));
  }

  get you(): MatchPlayer {
    return this.players[0];
  }
  private isIn(p: MatchPlayer): boolean {
    return p.run.state === "play" || p.run.state === "countdown";
  }
  private partner(p: MatchPlayer): MatchPlayer | undefined {
    return isTeam(this.options.mode) ? this.players.find((other) => other !== p && other.team === p.team) : undefined;
  }

  step(dt: number): void {
    this.players.forEach((p, i) => {
      this.bots[i]?.steer(dt);
      const before = p.run.rings;
      p.run.step(dt);
      const partner = this.partner(p);
      if (partner?.rescue && this.isIn(p)) this.rescue(partner, p.run.rings - before);
    });
    if (!this.over) this.settle();
  }

  /** Plays the rest at once, for a player who is out and doesn't want to watch. */
  skipToEnd(): void {
    for (let i = 0; i < 60 * 60 * 30 && !this.over; i++) this.step(1 / 60);
    for (const p of this.players) p.run.endMatch();
    this.over = true;
  }

  /** Who is out, and whether that ends the match. */
  private settle(): void {
    const { mode } = this.options;
    for (const p of this.players) {
      if (this.isIn(p) || p.out) continue;
      const partner = this.partner(p);
      if (partner && this.isIn(partner)) {
        if (!p.rescue) {
          p.rescue = { got: 0, cost: rescueCost(p.rescues) };
          if (partner === this.you) this.say("Partner down! Get rings!", "danger");
        }
      } else {
        p.out = true;
        if (partner) partner.out = true;
      }
    }
    for (const p of this.players) p.run.bothIn = !!this.partner(p) && this.isIn(p) && this.isIn(this.partner(p)!);

    const left = this.players.filter((p) => this.isIn(p) || (p.rescue && !p.out));
    const sides = new Set(left.map((p) => p.team));
    const raceWon = !!MODE[mode].target && this.players.some((p) => p.run.finished);
    const last = mode !== "tagDuo" && sides.size === 1;
    if (left.length && !last && !raceWon) return;
    this.over = true;
    for (const p of left) {
      if (last && !raceWon && p === this.you) this.say("Last one standing!", "good");
      p.run.endMatch(last && !raceWon);
      p.out = true;
    }
  }

  private rescue(down: MatchPlayer, rings: number): void {
    const r = down.rescue!;
    r.got += rings;
    if (r.got < r.cost) return;
    down.rescue = null;
    down.rescues++;
    down.run.revive();
    if (down !== this.you) this.say("Partner rescued!", "good");
  }

  /** A full Burst sends one attack to the best rival still in, never to a teammate. */
  private attack(from: number): void {
    const sender = this.players[from];
    const rivals = this.players.filter((p) => p.team !== sender.team && this.isIn(p)).sort((a, b) => b.run.score - a.run.score);
    if (!rivals.length) return;
    const attack: Attack = ATTACKS[Math.floor(Math.random() * ATTACKS.length)];
    rivals[0].run.receiveAttack(attack);
    if (sender === this.you) sender.run.noteAttackSent(attack, rivals[0].name);
  }
  private assist(from: number, kind: "magnet" | "slowdown", seconds: number): void {
    const partner = this.partner(this.players[from]);
    partner?.run.receiveAssist(kind, seconds, this.players[from].name);
  }
  private say(text: string, tone: "good" | "danger"): void {
    this.you.run.say(text, tone);
  }

  /** Where another player's ball is on your screen: by the bar it is on, or the next one below it. Null when yours has none near. */
  ballOf(p: MatchPlayer, blend: number): { x: number; y: number } | null {
    const { run } = p;
    if (!this.isIn(p)) return null;
    const mine = this.you.run.bars;
    const twin = (bar: Bar): Bar | undefined => (bar.index === null ? undefined : mine.find((b) => b.index === bar.index));
    const own = run.onBar ? [run.onBar] : [];
    for (const bar of [...own, ...run.bars.filter((b) => b.y >= run.ballY).sort((a, b) => a.y - b.y)]) {
      const here = twin(bar);
      if (!here) continue;
      const at = (now: number, before: number): number => before + (now - before) * blend;
      const x = at(here.x, here.prevX) + at(run.ballX - bar.x, run.prevBallX - bar.prevX);
      const y = at(here.y, here.prevY) + at(run.ballY - bar.y, run.prevBallY - bar.prevY);
      return y > -BALL_R && y < run.field.height + BALL_R ? { x, y } : null;
    }
    return null;
  }

  get outcome(): Outcome | null {
    const { mode } = this.options;
    if (mode === "tagDuo") return null; // you can only last longer
    const results = this.players.map((p) => p.run.result);
    if (!isTeam(mode)) return matchOutcome(mode, results, 0);
    const side = (t: number) => results.filter((_, i) => this.players[i].team === t);
    return teamOutcome(side(0), side(1));
  }
  /** Players with their places, first to last. Teams have none. */
  get table(): { player: MatchPlayer; place: number }[] {
    const results = this.players.map((p) => p.run.result);
    return this.players.map((player, i) => ({ player, place: place(this.options.mode, results, i) })).sort((a, b) => a.place - b.place);
  }
}

/** No two computer players are quite the same. */
const vary = (s: Skill): Skill => {
  const by = (v: number, share: number): number => v * (1 - share + 2 * share * Math.random());
  return { dropAt: by(s.dropAt, 0.08), slips: by(s.slips, 0.4), slipTime: by(s.slipTime, 0.2), reaction: s.reaction };
};
