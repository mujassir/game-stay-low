/* The map's 116 levels (LevelMap.swift, LevelMap.kt). Every number comes from here, so a level plays the
   same every time and on every device. */
import { rolls } from "./course";

/** In the order the zones bring them in. */
export const HURDLES = ["side", "icy", "bouncy", "moving", "crumbling", "sticky", "blinking", "conveyor"] as const;
export type Hurdle = (typeof HURDLES)[number];
export type HurdleMix = Partial<Record<Hurdle, number>>;

export const LEVEL_COUNT = 116;
/** The last level of the nine main zones; Boss Rush comes after. */
export const MAIN_LEVEL_COUNT = 100;
/** Boss Rush: every boss again in order, from level 101. */
const REMATCHES = Array.from({ length: 16 }, (_, i) => 25 + i * 5);

export interface MapLevel {
  number: number;
  /** 1 to 10. */
  zone: number;
  /** Boss number (level 25 is boss 1), or null. */
  boss: number | null;
  /** Bars to clear before the gold finish bar rises. */
  goalBars: number;
  startSpeed: number;
  /** Speed gained per second of play. */
  speedRamp: number;
  maxSpeed: number;
  minBarWidth: number;
  maxBarWidth: number;
  /** Chance per bar of each hurdle; the rest are plain. */
  hurdles: HurdleMix;
  /** The hurdle this level brings in. */
  newHurdle: Hurdle | null;
  magnets: boolean;
  slowdowns: boolean;
  gems: boolean;
  seed: bigint;
  /** Boss Rush: the boss level this one replays. */
  rematchOf: number | null;
  /** Boss Rush: how much faster and longer than the original, as fractions. */
  extraSpeed: number;
  extraBars: number;
  /** Boss Rush: share of bars that are saw bars. */
  sawShare: number;
}

const rounded = (v: number): number => Math.floor(v + 0.5);

export const zoneNumber = (n: number): number => (n > MAIN_LEVEL_COUNT ? 10 : n <= 20 ? 1 : 2 + Math.floor((n - 21) / 10));

export const isBoss = (n: number): boolean => n > MAIN_LEVEL_COUNT || (n >= 25 && n % 5 === 0);

const regularGoal = (n: number): number =>
  n <= 5 ? 15 + Math.floor(((n - 1) * 5) / 4) : n <= 20 ? 20 + Math.floor(((n - 6) * 15) / 14) : 30 + Math.floor(((n - 21) * 20) / 79);

/** The bar count before the 1.5 that every level from 6 on gets. */
function baseGoal(n: number): number {
  if (n > MAIN_LEVEL_COUNT) {
    const i = n - MAIN_LEVEL_COUNT - 1;
    const bars = 0.3 + 0.01 * i;
    return rounded(baseGoal(REMATCHES[i]) * (1 + bars));
  }
  return isBoss(n) ? rounded(regularGoal(n - 1) * 1.5) : regularGoal(n);
}

const goalBars = (n: number): number => (n >= 6 ? rounded(baseGoal(n) * 1.5) : baseGoal(n));

/** A level's hurdles: its zone's new one, with older ones at low weight. */
function hurdleMix(n: number): { mix: HurdleMix; newHurdle: Hurdle | null } {
  const zone = zoneNumber(n);
  const mix: HurdleMix = {};
  if (zone < 2) return { mix, newHurdle: null };
  if (n === 100) {
    for (const h of HURDLES) mix[h] = 0.1;
    return { mix, newHurdle: null };
  }
  const current = HURDLES[zone - 2];
  const older = HURDLES.slice(0, zone - 2);
  const place = (n - 21) % 10;
  if (place <= 3) for (const h of older) mix[h] = 0.06;
  else if (place === 4) {
    mix[current] = 0.35;
    for (const h of older) mix[h] = 0.05;
  } else if (place <= 8) {
    mix[current] = 0.2 + (place - 5) * 0.1;
    for (const h of older) mix[h] = 0.06;
  } else {
    mix[current] = 0.4;
    older.reverse().forEach((h, i) => (mix[h] = [0.2, 0.1][i] ?? 0.04));
  }
  // Never more than 85% special bars. Summed in a fixed order, so the mix is always exactly the same.
  const total = HURDLES.reduce((sum, h) => sum + (mix[h] ?? 0), 0);
  if (total > 0.85) for (const h of HURDLES) if (mix[h] !== undefined) mix[h]! *= 0.85 / total;
  return { mix, newHurdle: place === 4 ? current : null };
}

function makeLevel(n: number): MapLevel {
  if (n > MAIN_LEVEL_COUNT) {
    // Boss Rush: 20% faster and 30% more bars at level 101, and 1% more of each for every level after.
    const i = n - MAIN_LEVEL_COUNT - 1;
    const original = makeLevel(REMATCHES[i]);
    const faster = 1.2 + 0.01 * i;
    return {
      ...original,
      number: n,
      zone: 10,
      boss: REMATCHES.length + i + 1,
      goalBars: goalBars(n),
      startSpeed: original.startSpeed * faster,
      speedRamp: original.speedRamp * faster,
      maxSpeed: original.maxSpeed * faster,
      newHurdle: null,
      rematchOf: original.number,
      extraSpeed: faster - 1,
      extraBars: 0.3 + 0.01 * i,
      sawShare: 0.08 + (0.07 * i) / 15,
    };
  }
  const boss = isBoss(n);
  const d = (n - 1) / 99; // 0 at level 1, 1 at level 100
  const start = 70 + (n - 1) * 1.4;
  const cap = Math.min(400, start + 110 + d * 60);
  const narrow = n >= 12 && n <= 20; // Zone 1's last levels: shorter bars before the hurdles start
  const { mix, newHurdle } = hurdleMix(n);
  return {
    number: n,
    zone: zoneNumber(n),
    boss: boss ? (n - 20) / 5 : null,
    goalBars: goalBars(n),
    startSpeed: start + (boss ? 10 : 0),
    speedRamp: (1.8 + d * 0.8) * (boss ? 1.3 : 1),
    maxSpeed: boss ? Math.min(400, cap + 30) : cap,
    minBarWidth: 110 - d * 35 - (narrow ? 8 : 0),
    maxBarWidth: 200 - d * 60 - (narrow ? 16 : 0),
    hurdles: mix,
    newHurdle,
    magnets: n >= 6,
    slowdowns: false, // a level's speed is part of its challenge
    gems: n >= 21,
    seed: 0x5eed0000n + BigInt(n) * 0x9e3779b9n,
    rematchOf: null,
    extraSpeed: 0,
    extraBars: 0,
    sawShare: 0,
  };
}

const LEVELS = Array.from({ length: LEVEL_COUNT }, (_, i) => makeLevel(i + 1));

export const level = (n: number): MapLevel => LEVELS[Math.min(LEVEL_COUNT, Math.max(1, n)) - 1];

/** A bar's hurdle from a roll in 0..<1; null is a plain bar. */
export function pickHurdle(mix: HurdleMix, roll: number): Hurdle | null {
  let edge = 0;
  for (const h of HURDLES) {
    edge += mix[h] ?? 0;
    if (mix[h] && roll < edge) return h;
  }
  return null;
}

/** Whether a bar is a saw bar (Boss Rush). Odd places only, so there is always a bar between two. */
export const hasSaw = (l: MapLevel, bar: number): boolean =>
  l.sawShare > 0 && bar % 2 === 1 && bar >= 5 && bar < l.goalBars - 1 && rolls(l.seed, bar).pick < l.sawShare * 2;
