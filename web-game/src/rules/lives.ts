/* Lives in an Arcade run, and the Life and Shield pickups (Lives.swift). */
import { CourseRandom } from "./course";

export const LIVES = {
  start: 3,
  most: 5,
  /** Points for a Life picked up with `most` lives already. */
  fullPoints: 500,
  /** After losing a life: how long the ball is away, and the Shield it comes back with. */
  awaySeconds: 1,
  returnShield: 2,
  /** The next ball drops in from above with a small hop. Only drawn: in the rules it is on its bar at once. */
  dropFall: 0.42,
  dropHop: 0.2,
  shieldSeconds: 20,
  /** The bubble blinks for its last seconds. */
  shieldWarning: 3,
  /** Upward speed off the saw when the Shield takes the hit. */
  shieldBounce: 700,
  lifeSize: 24,
  shieldSize: 30,
  bubbleSize: 40,
};

/** How far above its real place the ball is drawn, `time` after coming back. */
export function dropHeight(time: number, height: number): number {
  if (time < LIVES.dropFall) return height * (1 - (Math.max(0, time) / LIVES.dropFall) ** 2);
  const t = (time - LIVES.dropFall) / LIVES.dropHop;
  return t < 1 ? 16 * 4 * t * (1 - t) : 0;
}

/** Each stretch of `every` bars has one, at a place from the course's seed alone. */
function isPlace(seed: bigint, bar: number, first: number, every: number, salt: bigint): boolean {
  if (bar < first) return false;
  const stretch = BigInt(Math.floor((bar - first) / every));
  const rng = new CourseRandom(seed ^ salt ^ ((stretch * 0xd6e8feb86659fd93n) & 0xffffffffffffffffn));
  return Math.floor(((bar - first) % every) / 2) === Math.floor(rng.unit() * (every / 2));
}

/** On odd bars, which are the ones that can be special. */
export const hasLife = (seed: bigint, bar: number): boolean => bar % 2 === 1 && isPlace(seed, bar, 100, 200, 0x4c494645n);
/** On even bars, which are always plain. */
export const hasShield = (seed: bigint, bar: number): boolean => bar % 2 === 0 && isPlace(seed, bar, 60, 100, 0x534849454c44n);
