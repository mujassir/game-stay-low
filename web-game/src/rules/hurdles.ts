/* The special bars: where they arrive, how hard they get and what they do to the ball (Skills.swift). */
import { HURDLES, type Hurdle, MAIN_LEVEL_COUNT } from "./levels";

/** Every special bar, in the order Arcade brings them. */
export const KINDS = ["moving", "crumbling", "conveyor", "ice", "sticky", "bouncy", "narrow", "hot", "blinking", "saw"] as const;
export type SpecialKind = (typeof KINDS)[number];
export type BarKind = "plain" | SpecialKind;

interface KindInfo {
  name: string;
  /** Shown when the bar is first met. */
  hint: string;
  /** Why a run ended on it. */
  deathLine: string;
  /** Arcade level where it first appears. */
  fromLevel: number;
  /** The map's hurdle with the same behaviour. */
  hurdle: Hurdle | null;
  /** The match level (1 to 5) that has it; Infinity for never. */
  matchLevel: number;
  /** Where it arrives in a match, in steps of 20 bars. */
  matchStart: number;
}

const info = (name: string, hint: string, deathLine: string, fromLevel: number, hurdle: Hurdle | null, matchLevel: number, matchStart: number): KindInfo =>
  ({ name, hint, deathLine, fromLevel, hurdle, matchLevel, matchStart });

export const KIND: Record<SpecialKind, KindInfo> = {
  moving: info("Moving", "It slides. Stay on it", "A moving bar slid away", 4, "moving", 1, 2),
  crumbling: info("Crumbling", "Don't wait", "A crumbling bar broke", 8, "crumbling", 2, 3),
  conveyor: info("Conveyor", "It pushes you. Steer back", "A conveyor pushed you off", 12, "conveyor", 3, 3),
  ice: info("Ice", "You keep sliding", "You slid off the ice", 12, "icy", 3, 4),
  sticky: info("Sticky", "It slows you. Leave early", "A sticky bar held you back", 15, "sticky", Infinity, 5),
  bouncy: info("Bouncy", "It throws you up", "A bouncy bar threw you up", 18, "bouncy", 4, 4),
  narrow: info("Narrow", "Small. Aim well", "You missed a narrow bar", 18, null, 4, 5),
  hot: info("Hot", "It burns. Leave fast", "A hot bar burned you", 25, null, 5, 5),
  blinking: info("Ghost", "You fall right through", "You fell through a ghost bar", 25, "blinking", 5, 5),
  saw: info("Saw", "Never land on it", "You hit a saw bar", 32, null, Infinity, 5),
};

/** Words for the map's hurdles. */
export const HURDLE_TEXT: Record<Hurdle, { title: string; hint: string }> = {
  side: { title: "Side bars", hint: "They hug a wall. Cross the screen to the open lane." },
  icy: { title: "Icy bars", hint: "The ball keeps sliding after you let go." },
  bouncy: { title: "Bouncy bars", hint: "Landing throws the ball back up toward the top." },
  moving: { title: "Moving bars", hint: "They slide side to side. The ball rides along." },
  crumbling: { title: "Crumbling bars", hint: "They break a moment after you land. Keep dropping." },
  sticky: { title: "Sticky bars", hint: "The ball moves at half speed while on them." },
  blinking: { title: "Ghost bars", hint: "The ball falls right through. A plain bar is always under them." },
  conveyor: { title: "Conveyor bars", hint: "They push the ball to one side." },
};

const share01 = (v: number): number => Math.min(1, Math.max(0, v));

/** How far along a bar is from its gentlest (0) to its hardest (1), 20 levels later. */
export const arcadeRamp = (level: number, kind: SpecialKind): number => share01((level - KIND[kind].fromLevel) / 20);

const firstMapLevel = (hurdle: Hurdle): number => 21 + HURDLES.indexOf(hurdle) * 10;

/** On the map: from the first level of the bar's zone to level 100. */
export const mapRamp = (level: number, hurdle: Hurdle): number =>
  share01((level - firstMapLevel(hurdle)) / (MAIN_LEVEL_COUNT - firstMapLevel(hurdle)));

/** The narrowest and widest a narrow bar is. The ball is 24 wide. */
export const narrowWidths = (ramp: number): [number, number] => [56 - 18 * ramp, 80 - 26 * ramp];

/** up: on the same bar again. aside: to a side with no bar above. onto: harder, to the bar above. */
export type JellyThrow = "up" | "aside" | "onto";
/** Sideways for each point up: 25 degrees off straight up. */
export const JELLY_SLOPE = 0.466;
/** How much harder `onto` throws: enough to get over the bar above. */
export const JELLY_LIFT = 1.3;

/** 1 to 3: how many of the throws there are. */
const stage = (steps: number): number => Math.min(3, Math.max(1, 1 + Math.trunc(steps)));
export const jellyStage = (level: number): number => stage((level - KIND.bouncy.fromLevel) / 5);
export const jellyMapStage = (level: number): number => stage((level - firstMapLevel("bouncy")) / 10);
export const pickThrow = (stages: number, roll: number): JellyThrow =>
  (["up", "aside", "onto"] as const)[Math.min(stages - 1, Math.floor(roll * stages))];

/** What the bars do to the ball: the Standard ball, with no abilities. */
export const HANDLING = {
  crumbleTime: (ramp: number): number => 0.5 - 0.25 * ramp,
  /** Every player of a match has the same time. */
  matchCrumbleTime: 0.6,
  hotTime: (ramp: number): number => 2.5 - 1.3 * ramp,
  matchHotTime: 2,
  /** How long ice and goo stay with the ball after the bar. */
  effectTime: (ramp: number): number => 3 + 3 * ramp,
  /** Off a hot bar in time: the ball is faster for a while. */
  hotBoost: 1.4,
  hotBoostTime: (ramp: number): number => 3 + 3 * ramp,
  conveyorPush: 85,
  iceFriction: 0.6,
  iceAnswer: 520,
  bounceSpeed: 470,
};

/** Saw bars: blades on top, from one wall, so the ball must drop past the one open side. */
export const SAW_BARS = {
  /** How far the bar above sticks out past the blades. */
  clearance: 28,
  /** Room beside the bar above that makes a side good enough to choose by chance. */
  sideRoom: 80,
  /** How far a ball dropping off the bar two above can steer to the bar between. */
  steer: 24,
  /** A saw bar this many gaps under a rescue bar, or a broken Shield's drop, comes back as a plain one. */
  rescueGaps: 2.5,
  dropGaps: 1.7,
  /** The bar below reaches from just inside the open edge to this far past it. */
  landingInside: 10,
  landingReach: 48,
  /** The teeth cut this far above the bar. */
  teeth: 6,
};

const FIRST_SHARE = 0.1;
/** Levels at a new bar's start during which it comes more often and the bars rise a little slower. */
const EASE_LEVELS = 2;

/** Which special bars a run may have, and how often. */
export class HurdlePlan {
  constructor(
    /** The level each bar starts at. */
    readonly start: ReadonlyMap<SpecialKind, number>,
    private readonly options: { fixedShare?: number; maxShare?: number; ramp?: number } = {},
  ) {}

  get isEmpty(): boolean {
    return this.start.size === 0;
  }

  kinds(level: number): SpecialKind[] {
    return KINDS.filter((kind) => level >= (this.start.get(kind) ?? Infinity));
  }

  /** Share of bars at `level` that are special. It grows from the first bar's level on. */
  share(level: number): number {
    const active = this.kinds(level);
    if (!active.length) return 0;
    const { fixedShare, maxShare = 0.3, ramp = 6 } = this.options;
    if (fixedShare !== undefined) return fixedShare;
    const oldest = Math.min(...active.map((kind) => this.start.get(kind)!));
    return Math.min(maxShare, FIRST_SHARE + ((maxShare - FIRST_SHARE) * (level - oldest)) / ramp);
  }

  /** `roll` and `pick` come from the course, so a seed gives every player the same bars. */
  kind(level: number, roll: number, pick: number): BarKind {
    const active = this.kinds(level);
    if (!active.length || roll >= this.share(level)) return "plain";
    const pool = [...active, ...active.filter((kind) => this.start.get(kind)! + EASE_LEVELS > level)];
    return pool[Math.min(pool.length - 1, Math.floor(pick * pool.length))];
  }

  /** Level steps of rise speed to take off while a bar is new, so two kinds of difficulty don't arrive together. */
  easedSteps(level: number): number {
    return [...this.start.values()].some((from) => level >= from && level < from + EASE_LEVELS) ? 1 : 0;
  }

  static readonly none = new HurdlePlan(new Map());
  static readonly arcade = new HurdlePlan(new Map(KINDS.map((kind) => [kind, KIND[kind].fromLevel])));

  /** Practice on the picked bars: most of them, from the start. */
  static practice(kinds: readonly SpecialKind[]): HurdlePlan {
    return kinds.length ? new HurdlePlan(new Map(kinds.map((kind) => [kind, 1])), { fixedShare: 0.6 }) : HurdlePlan.none;
  }

  /** A match at level 0 (plain bars) to 5, arriving by distance. */
  static match(level: number, mode: string): HurdlePlan {
    const l = Math.min(5, Math.max(0, level));
    const kinds = KINDS.filter((kind) =>
      KIND[kind].matchLevel <= l &&
      // Thrown up in Low Ground is out through no fault of the player.
      !(mode === "lowGround" && kind === "bouncy") &&
      // Sudden Death is hard by its speed: nothing new after bar 60.
      !(mode === "suddenDeath" && KIND[kind].matchStart > 4));
    if (!kinds.length) return HurdlePlan.none;
    return new HurdlePlan(new Map(kinds.map((kind) => [kind, KIND[kind].matchStart])), { maxShare: [0, 0.1, 0.14, 0.18, 0.22, 0.25][l], ramp: 3 });
  }
}
