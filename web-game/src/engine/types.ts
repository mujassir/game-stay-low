import type { BarKind, JellyThrow, SpecialKind } from "../rules/hurdles";
import type { Hurdle, MapLevel } from "../rules/levels";
import type { Attack, MatchMode } from "../rules/match";

export const BALL_R = 12.1;
export const BAR_H = 12;
export const BAR_GAP = 78;
/** The saw's teeth, from the bottom of the field. */
export const SAW_H = 28;
/** Rings and most pickups float this far above their bar. */
export const HOVER = 26;
export const TOP_LINE = 8;
export const MAGNET_TIME = 10;
export const SLOWDOWN_TIME = 10;
/** The engine's step, in seconds. */
export const STEP = 1 / 60;

export interface Field {
  width: number;
  height: number;
}

export type RunState = "countdown" | "play" | "paused" | "dead" | "cleared";
export type DoubleSpeed = "off" | "manual" | "auto";

export type GiftKind = "gem" | "magnet" | "slowdown" | "life" | "shield";

/** y runs down from the top of the field; a bar's y is its top edge. */
export interface Bar {
  id: number;
  x: number;
  y: number;
  w: number;
  /** Where it was a step ago, to draw between steps. */
  prevX: number;
  prevY: number;
  kind: BarKind;
  hurdle: Hurdle | null;
  /** Its place in the course, -1 for the start bar; null for bars only this run has. */
  index: number | null;
  /** Ring centres, from the bar's left end. */
  rings: number[];
  /** Touching all of its rings pays extra. */
  sweepable: boolean;
  gift: { kind: GiftKind; x: number } | null;
  /** Counted: landed on or passed. */
  scored: boolean;
  isFinish: boolean;
  /** Moving: the middle of the swing, how far it goes and where it started. */
  baseX: number;
  amp: number;
  phase: number;
  /** Conveyor: -1 pushes left, 1 right. */
  direction: number;
  /** Crumbling: seconds left once landed on. */
  crumbleLeft: number | null;
  /** Hot: seconds left while the ball is on it. */
  hotLeft: number | null;
  /** False while a blinking bar is gone, and always for a ghost. */
  solid: boolean;
  /** Everywhere but in matches: the ball goes straight through. */
  isGhost: boolean;
  jelly: JellyThrow;
  jellySide: number;
  /** Saw: the end of the bar above that sticks out past the blades, and where a ball that missed that bar comes down. */
  openEdge: number;
  fallsFrom: number;
  opensRight: boolean;
  /** The ball dropped through it when its Shield broke at the top: it can't be landed on again. */
  passed: boolean;
  /** When the ball last landed on a bouncy bar, or went through a ghost: for drawing. */
  touchedAt: number | null;
}

export interface PracticeOptions {
  startLevel: number;
  manyRings: boolean;
  gemsOften: boolean;
  magnetOften: boolean;
  slowdownOften: boolean;
  shieldOften: boolean;
  burstAlwaysFull: boolean;
  autoBurst: boolean;
  bars: SpecialKind[];
}

export type RunMode =
  | { type: "arcade"; gentle?: boolean }
  | { type: "level"; level: MapLevel }
  | { type: "practice"; options: PracticeOptions }
  | { type: "match"; seed: bigint; mode: MatchMode; bars: number };

export type Tone = "ink" | "good" | "danger";

/** Things to draw that the rules don't need. */
export type Effect =
  | { type: "popup"; text: string; size: number; tone: Tone; x: number; y: number }
  | { type: "burst"; x: number; y: number; bars: Bar[]; points: number; auto: boolean }
  | { type: "crash"; x: number; y: number; final: boolean }
  | { type: "ring"; x: number; y: number }
  /** A magnet pulls a ring to the ball. */
  | { type: "pull"; x: number; y: number; delay: number }
  | { type: "gift"; kind: GiftKind; x: number; y: number }
  | { type: "shieldBreak"; x: number; y: number }
  | { type: "rocks"; bar: Bar; count: number; breaking: boolean }
  | { type: "flames"; x: number; y: number }
  | { type: "finish"; x: number; y: number };

export type Cue = "pickup" | "burst" | "death" | "deathBottom" | "lifeLost";

/** What a run tells the app around it. */
export interface RunHost {
  effect?(effect: Effect): void;
  sound?(cue: Cue): void;
  /** A special bar came on screen for the first time this run. */
  metBar?(kind: SpecialKind): void;
  /** Gems bank at once, so they survive a death. Not called in Practice. */
  gems?(count: number): void;
  died?(): void;
  cleared?(): void;
  /** Matches: a full Burst was used. */
  burst?(): void;
  /** Tag Team: a pickup that also goes to the partner. */
  assist?(kind: "magnet" | "slowdown", seconds: number): void;
}

export type { Attack, MatchMode };
