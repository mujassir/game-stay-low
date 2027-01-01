/* What a player keeps: the map, hearts and what a resume costs (LevelProgress, Hearts and RingEconomy in Swift). */
import { LEVEL_COUNT, level, zoneNumber } from "./levels";

/** Stars by level number; missing is not passed. */
export type MapStars = Record<number, number>;

export interface Zone {
  number: number;
  first: number;
  last: number;
  /** Stars needed from the zone before. */
  starsToEnter: number;
}
export const ZONE_COUNT = 10;
export const zone = (number: number): Zone => {
  const first = number === 1 ? 1 : 21 + (number - 2) * 10;
  const last = number === 1 ? 20 : number === ZONE_COUNT ? LEVEL_COUNT : first + 9;
  return { number, first, last, starsToEnter: number === 1 ? 0 : number === 2 ? 45 : 23 };
};
export const zoneLevels = (number: number): number[] => {
  const { first, last } = zone(number);
  return Array.from({ length: last - first + 1 }, (_, i) => first + i);
};

export const zoneStars = (map: MapStars, number: number): number => zoneLevels(number).reduce((sum, n) => sum + (map[n] ?? 0), 0);
export const zonePassed = (map: MapStars, number: number): boolean => zoneLevels(number).every((n) => map[n]);
/** Every level of the zone before passed, and enough of its stars. */
export const isZoneOpen = (map: MapStars, number: number): boolean =>
  number <= 1 || (isZoneOpen(map, number - 1) && zonePassed(map, number - 1) && zoneStars(map, number - 1) >= zone(number).starsToEnter);

export function isUnlocked(map: MapStars, n: number): boolean {
  const z = zone(zoneNumber(n));
  return isZoneOpen(map, z.number) && (n === z.first || !!map[n - 1]);
}

/** Why a level can't be played yet. */
export function lockReason(map: MapStars, n: number): string | null {
  if (isUnlocked(map, n)) return null;
  const z = zone(zoneNumber(n));
  if (isZoneOpen(map, z.number)) return `Pass level ${n - 1} first`;
  if (n !== z.first) return `Open Zone ${z.number} first`;
  const before = z.number - 1;
  if (!zonePassed(map, before)) return `Finish Zone ${before} first`;
  // Enough stars there, but that zone itself is still closed.
  const more = z.starsToEnter - zoneStars(map, before);
  return more > 0 ? `${more} more ★ from Zone ${before}` : `Open Zone ${before} first`;
}

/** The first open level not passed yet; with none, the last open one. */
export function currentLevel(map: MapStars): number {
  let last = 1;
  for (let z = 1; z <= ZONE_COUNT && isZoneOpen(map, z); z++) {
    for (const n of zoneLevels(z)) {
      if (!map[n]) return n;
      last = n;
    }
  }
  return last;
}

export const totalStars = (map: MapStars): number => Object.values(map).reduce((a, b) => a + b, 0);
export const levelsPassed = (map: MapStars): number => Object.values(map).filter((n) => n > 0).length;

/** A level not passed yet costs a heart from Zone 2 on. Passing it gives the heart back. */
export const costsHeart = (map: MapStars, n: number): boolean => level(n).zone > 1 && !map[n];

export const MAX_HEARTS = 5;
export const HEART_REFILL = 20 * 60_000;
export const HEART_REFILL_GEMS = 15;
export interface Hearts {
  count: number;
  /** When the next missing heart began to refill, in milliseconds; null while full. */
  since: number | null;
}
export const fullHearts = (): Hearts => ({ count: MAX_HEARTS, since: null });

/** With the hearts that came back by `now`. A clock moved back gives nothing. */
export function settleHearts({ count, since }: Hearts, now: number): Hearts {
  if (count >= MAX_HEARTS || since === null) return { count: Math.min(count, MAX_HEARTS), since: null };
  if (now < since) return { count, since: since - now > HEART_REFILL ? now : since };
  const gained = Math.floor((now - since) / HEART_REFILL);
  const total = Math.min(MAX_HEARTS, count + gained);
  return { count: total, since: total === MAX_HEARTS ? null : since + gained * HEART_REFILL };
}
export function spendHeart(hearts: Hearts, now: number): Hearts | null {
  const { count, since } = settleHearts(hearts, now);
  return count > 0 ? { count: count - 1, since: since ?? now } : null;
}
export function refundHeart(hearts: Hearts, now: number): Hearts {
  const { count, since } = settleHearts(hearts, now);
  return count + 1 >= MAX_HEARTS ? fullHearts() : { count: count + 1, since };
}

export interface ResumePrice {
  tier: "rings" | "introGems" | "gems";
  cost: number;
}
/** Rings for the first 5 resumes ever, then 2 at 5 gems, then 10 gems. Doubles in a run, but for the 5 gem ones. */
export function resumePrice(resumesEver: number, inRun: number): ResumePrice {
  const times = 2 ** Math.min(inRun, 30);
  if (resumesEver < 5) return { tier: "rings", cost: 250 * times };
  if (resumesEver < 7) return { tier: "introGems", cost: 5 };
  return { tier: "gems", cost: 10 * times };
}

/** A player's first runs rise slower, and level 2 comes sooner. */
export const isGentle = (roundsPlayed: number): boolean => roundsPlayed < 3;

/** Three deaths in a row under 20 seconds: a free resume and a tip, once a day. */
export interface QuickDeaths {
  streak: number;
  lastHelp: string | null;
}
export function noteDeath(q: QuickDeaths, seconds: number, today: string): { next: QuickDeaths; help: boolean } {
  if (seconds >= 20) return { next: { ...q, streak: 0 }, help: false };
  const streak = q.streak + 1;
  const help = streak >= 3 && q.lastHelp !== today;
  return { next: help ? { streak: 0, lastHelp: today } : { ...q, streak }, help };
}
