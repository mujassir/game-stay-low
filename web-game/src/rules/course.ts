/* The course: bar N of a seed is the same on every device (Course.swift, Course.kt). */

const M64 = (1n << 64n) - 1n;

/** Don't swap in a library SplitMix64: the first multiplier is the apps' own (…1CE5E9B9, not …1CE4E5B9). */
export class CourseRandom {
  private state: bigint;

  constructor(seed: bigint) {
    this.state = seed & M64;
  }

  next(): bigint {
    this.state = (this.state + 0x9e3779b97f4a7c15n) & M64;
    let z = this.state;
    z = ((z ^ (z >> 30n)) * 0xbf58476d1ce5e9b9n) & M64;
    z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & M64;
    return z ^ (z >> 31n);
  }

  /** A number in 0..<1. */
  unit(): number {
    return Number(this.next() >> 11n) / 2 ** 53;
  }
}

/** In the order they are drawn: never reorder, only add at the end. */
const ROLLS = ["width", "x", "gap", "rings", "gem", "magnet", "slowdown", "hurdle", "side", "pick"] as const;

/** The random choices for one bar, each in 0..<1. */
export type BarRolls = Record<(typeof ROLLS)[number], number>;

/** One generator per bar, so a bar never depends on how many rolls came before it. */
export function rolls(seed: bigint, bar: number): BarRolls {
  const rng = new CourseRandom(seed ^ ((BigInt(bar) * 0xd6e8feb86659fd93n) & M64));
  return Object.fromEntries(ROLLS.map((name) => [name, rng.unit()])) as BarRolls;
}

/** A seed that survives JSON as a whole number (below 2^53). */
export const newSeed = (): bigint => BigInt(Math.floor(Math.random() * 2 ** 53));

/** Bars made at the start of a run, before any rise. */
export const START_BARS = 10;

/** Matches: difficulty by the bar's place in the course, so bar N has the same size for every player. */
export const matchDifficulty = (bar: number): number => Math.min(1, Math.max(0, (bar - START_BARS) / 93));

/** The steel rooms. The order is shared with the apps: it decides which room a match gets. */
export const ROOMS = ["steel-panels", "factory-hall", "pipe-room", "gear-works", "vault"] as const;
export type Room = (typeof ROOMS)[number];
export const SOLO_ROOM: Room = "gear-works";

export const matchRoom = (seed: bigint): Room => ROOMS[Number(seed % BigInt(ROOMS.length))];
