/* The kinds of match, and who wins (MatchRules.swift). */
export const MODES = ["survive", "suddenDeath", "lowGround", "sprint60", "sprint120", "rings100", "bars100", "score10k", "tagDuo", "tagTeam"] as const;
export type MatchMode = (typeof MODES)[number];

interface ModeInfo {
  title: string;
  summary: string;
  group: "survive" | "sprint" | "team";
  /** Players, when it isn't up to the host. */
  players?: number;
  timeLimit?: number;
  target?: number;
}

export const MODE: Record<MatchMode, ModeInfo> = {
  survive: { group: "survive", title: "Classic", summary: "Last one standing wins." },
  suddenDeath: { group: "survive", title: "Sudden Death", summary: "Last one standing. The bars speed up every 10 seconds." },
  lowGround: { group: "survive", title: "Low Ground", summary: "Last one standing. 3 seconds in the top third and you're out." },
  sprint60: { group: "sprint", title: "60 sec", summary: "Best score in 60 seconds.", timeLimit: 60 },
  sprint120: { group: "sprint", title: "120 sec", summary: "Best score in 120 seconds.", timeLimit: 120 },
  rings100: { group: "sprint", title: "100 Rings", summary: "First to collect 100 rings wins.", target: 100 },
  bars100: { group: "sprint", title: "100 Bars", summary: "First to clear 100 bars wins.", target: 100 },
  score10k: { group: "sprint", title: "10K Score", summary: "First to 10,000 points wins.", target: 10_000 },
  tagDuo: { group: "team", title: "Tag Team", summary: "You and a partner. When one of you is down, the other brings them back by collecting rings.", players: 2 },
  tagTeam: { group: "team", title: "2 v 2", summary: "Two teams of two. Your partner brings you back with rings. The team that lasts longer wins.", players: 4 },
};
export const isTeam = (mode: MatchMode): boolean => MODE[mode].group === "team";

/** Sudden Death: how much faster the bars rise after this long. */
export const riseFactor = (mode: MatchMode, elapsed: number): number => (mode === "suddenDeath" ? 1 + 0.15 * Math.floor(Math.max(0, elapsed) / 10) : 1);

export const LOW_GROUND_LIMIT = 3;
export const LOW_GROUND_ZONE = 1 / 3;
/** Tag Team: points count this much more while both partners are in. */
export const BOTH_IN_BONUS = 1.2;
/** Rings the partner needs, by how often they brought this player back. */
export const rescueCost = (rescues: number): number => [10, 50, 100, 200][Math.min(rescues, 3)];
/** 1st and 3rd against 2nd and 4th. Two players are one team. */
export const team = (index: number, mode: MatchMode): number => (mode === "tagDuo" ? 0 : index % 2);

/** Sent by a full Burst: a short warning, then the effect. */
export const ATTACKS = ["speedSpike", "coldBars", "sawCreep"] as const;
export type Attack = (typeof ATTACKS)[number];
export const ATTACK_TITLE: Record<Attack, string> = { speedSpike: "Speed spike", coldBars: "Cold bars", sawCreep: "Saw creep" };
export const ATTACK = { warning: 1.5, duration: 3, speedFactor: 1.5, coldBars: 3, sawRise: 70 };

export interface RunResult {
  score: number;
  elapsed: number;
  progress: number;
  /** Reached the target, or the last one left in. */
  finished: boolean;
}
export type Outcome = "win" | "lose" | "draw";

const compare = (mine: number, theirs: number): Outcome => (mine === theirs ? "draw" : mine > theirs ? "win" : "lose");
/** Deaths closer than this count as at the same time; then the score decides. */
const SAME_TIME = 0.5;

/** One player against another. */
export function outcome(mode: MatchMode, me: RunResult, them: RunResult): Outcome {
  if (me.score === 0 && them.score === 0) return "draw";
  if (me.finished !== them.finished) return me.finished ? "win" : "lose";
  const gap = me.elapsed - them.elapsed;
  if (MODE[mode].timeLimit) return compare(me.score, them.score);
  if (MODE[mode].target) {
    if (me.finished && Math.abs(gap) >= 0.05) return gap < 0 ? "win" : "lose";
    return me.progress !== them.progress ? compare(me.progress, them.progress) : compare(me.score, them.score);
  }
  return Math.abs(gap) >= SAME_TIME ? (gap > 0 ? "win" : "lose") : compare(me.score, them.score);
}

/** 1 for first: one more than the players who beat this one. */
export const place = (mode: MatchMode, all: RunResult[], index: number): number =>
  1 + all.filter((other, i) => i !== index && outcome(mode, all[index], other) === "lose").length;

/** Against everyone: at most one player wins. */
export function matchOutcome(mode: MatchMode, all: RunResult[], index: number): Outcome {
  const unbeaten = all.map((_, i) => i).filter((i) => place(mode, all, i) === 1);
  if (!unbeaten.length) return "draw"; // they beat each other in a circle
  return !unbeaten.includes(index) ? "lose" : unbeaten.length === 1 ? "win" : "draw";
}

/** The team whose last player stayed in longer wins, then the higher team score. */
export function teamOutcome(us: RunResult[], them: RunResult[]): Outcome {
  const lasted = (side: RunResult[]): number => Math.max(...side.map((r) => r.elapsed));
  const score = (side: RunResult[]): number => side.reduce((sum, r) => sum + r.score, 0);
  const gap = lasted(us) - lasted(them);
  return Math.abs(gap) >= SAME_TIME ? (gap > 0 ? "win" : "lose") : compare(score(us), score(them));
}
