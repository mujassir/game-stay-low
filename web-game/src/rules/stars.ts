/* Stars for a passed level, and what a pass pays (StarRating, StarGoal and LevelReward in LevelMap.swift). */
import { HURDLE_TEXT } from "./hurdles";
import type { Hurdle, MapLevel } from "./levels";

export const threeStarShare = (level: number): number => (level <= 5 ? 0.6 : level <= 10 ? 0.65 : level <= 20 ? 0.7 : 0.75);
export const threeStarPercent = (level: number): number => Math.round(threeStarShare(level) * 100);

/** Rings collected out of rings that appeared, plus half of those left on skipped bars. */
export const ringShare = (collected: number, appeared: number, skipped = 0): number =>
  appeared <= 0 ? 1 : Math.min(1, (collected + skipped * 0.5) / appeared);

/** 1 for passing, 2 with half the rings, 3 with 60–75%, no resume and the level's goal. */
export const stars = (level: number, share: number, usedResume: boolean, goalMet = true): 1 | 2 | 3 =>
  share >= threeStarShare(level) - 1e-9 && !usedResume && goalMet ? 3 : share >= 0.5 ? 2 : 1;

/** What a level's run did that a goal can ask for. */
export interface LevelFeats {
  /** Every combo landed, and those from a drop that started in the lower half. */
  combos: number[];
  lowCombos: number[];
  /** Bars whose rings were all collected. */
  fullBars: number;
  /** Safe landings on special bars, each bar once. */
  landings: Partial<Record<Hurdle, number>>;
  /** The ball went into the top quarter. */
  wentHigh: boolean;
}
export const noFeats = (): LevelFeats => ({ combos: [], lowCombos: [], fullBars: 0, landings: {}, wentHigh: false });

/** The picture beside a goal. */
export type StarIcon = "combo" | "ring" | "landing" | "no-resume";

export interface StarGoal {
  icon: StarIcon;
  /** A few words, beside the picture: "land on 5 icy bars". */
  short: string;
  /** "land on 5 icy bars": what ★★★ needs besides the rings. */
  text: string;
  isMet(f: LevelFeats): boolean;
  /** Can no longer be met this run. */
  isLost(f: LevelFeats): boolean;
  /** In the game: "4x", "Icy 3/5". */
  chip(f: LevelFeats): string;
  /** After a miss: "your best was 2x". */
  shortfall(f: LevelFeats): string;
}

const best = (list: number[]): string => (list.length ? `your best was ${Math.max(...list)}x` : "you landed none");
const atLeast = (list: number[], size: number): number => list.filter((n) => n >= size).length;
const goal = (g: Omit<StarGoal, "isLost"> & Partial<StarGoal>): StarGoal => ({ isLost: () => false, ...g });

/** Combos at least this big, largest first, each from its own drop. */
const combos = (...sizes: number[]): StarGoal => goal({
  icon: "combo",
  short: `${sizes.map((n) => `${n}x`).join(" + ")} ${sizes.length === 1 ? "combo" : "combos"}`,
  text: sizes.map((n) => `a ${n}x combo`).join(" and "),
  isMet: (f) => {
    const got = [...f.combos].sort((a, b) => b - a);
    return sizes.every((size, i) => (got[i] ?? 0) >= size);
  },
  chip: () => sizes.map((n) => `${n}x`).join(" + "),
  shortfall: (f) => best(f.combos),
});
const lowCombo = (size: number): StarGoal => goal({
  icon: "combo",
  short: `${size}x combo from low down`,
  text: `a ${size}x combo from the lower half`,
  isMet: (f) => atLeast(f.lowCombos, size) > 0,
  chip: () => `Low ${size}x`,
  shortfall: (f) => best(f.lowCombos),
});
const combosOf = (count: number, size: number): StarGoal => goal({
  icon: "combo",
  short: `${count} combos of ${size}x`,
  text: `${count} combos of ${size}x or more`,
  isMet: (f) => atLeast(f.combos, size) >= count,
  chip: (f) => `${size}x+ ${Math.min(count, atLeast(f.combos, size))}/${count}`,
  shortfall: (f) => `you landed ${atLeast(f.combos, size)}`,
});
const fullBars = (count: number): StarGoal => goal({
  icon: "ring",
  short: `all rings on ${count} bars`,
  text: `every ring on ${count} bars`,
  isMet: (f) => f.fullBars >= count,
  chip: (f) => `Full ${Math.min(count, f.fullBars)}/${count}`,
  shortfall: (f) => `you cleared ${f.fullBars}`,
});
const landOn = (hurdle: Hurdle | null, count: number): StarGoal => {
  const landed = (f: LevelFeats): number => (hurdle ? f.landings[hurdle] ?? 0 : Object.values(f.landings).reduce((a, b) => a + b, 0));
  const title = hurdle ? HURDLE_TEXT[hurdle].title : "Special bars";
  const ghost = hurdle === "blinking";
  return goal({
    icon: "landing",
    short: `${ghost ? "fall through" : "land on"} ${count} ${title.toLowerCase()}`,
    text: `${ghost ? "falling through" : "landing on"} ${count} ${title.toLowerCase()}`,
    isMet: (f) => landed(f) >= count,
    chip: (f) => `${title.replace(" bars", "")} ${Math.min(count, landed(f))}/${count}`,
    shortfall: (f) => `you ${ghost ? "fell through" : "landed on"} ${landed(f)}`,
  });
};
const stayLow = goal({
  icon: "landing",
  short: "keep out of the top",
  text: "staying out of the top quarter",
  isMet: (f) => !f.wentHigh,
  isLost: (f) => f.wentHigh,
  chip: () => "Stay low",
  shortfall: () => "you went too high",
});

/** The levels whose ★★★ needs something more. */
const GOALS: Record<number, StarGoal> = {
  5: combos(2), 10: combos(3), 15: combos(4), 20: combos(5, 3),
  24: combos(3), 29: landOn("side", 5), 34: fullBars(4), 39: landOn("icy", 5), 44: lowCombo(3), 49: landOn("bouncy", 5),
  54: combosOf(3, 2), 59: landOn("moving", 6), 64: combos(5), 69: landOn("crumbling", 6), 74: fullBars(6), 79: landOn("sticky", 6),
  84: lowCombo(4), 89: landOn("blinking", 7), 94: stayLow, 99: landOn(null, 8),
};
export const starGoal = (level: number): StarGoal | null => GOALS[level] ?? null;

/** Why a star was missed; null when all three were earned. */
export function missedReason(level: number, share: number, usedResume: boolean, feats: LevelFeats): string | null {
  const got = `you got ${Math.floor(share * 100)}%`;
  if (share < 0.5) return `★★ needs 50% of the rings: ${got}`;
  if (share < threeStarShare(level) - 1e-9) return `★★★ needs ${threeStarPercent(level)}% of the rings: ${got}`;
  if (usedResume) return "★★★ needs no resume: you resumed";
  const g = starGoal(level);
  return g && !g.isMet(feats) ? `★★★ needs ${g.text}: ${g.shortfall(feats)}` : null;
}

/** The next star's first thing to do differently, after "Next time: "; null when all three were earned. */
export function missing(level: number, share: number, usedResume: boolean, feats: LevelFeats): { icon: StarIcon; text: string } | null {
  if (share < 0.5) return { icon: "ring", text: "50% of the rings" };
  if (share < threeStarShare(level) - 1e-9) return { icon: "ring", text: `${threeStarPercent(level)}% of the rings` };
  if (usedResume) return { icon: "no-resume", text: "no resume" };
  const g = starGoal(level);
  return g && !g.isMet(feats) ? { icon: g.icon, text: g.short } : null;
}

/** A boss's gems for three stars on the first pass. */
export const bonusGems = (boss: number): number => 5 + 2 * (boss - 1);

export interface LevelReward {
  /** Bosses with two stars or more: the run's rings and gems again. */
  extraRings: number;
  extraGems: number;
  bonusGems: number;
  newStarRings: number;
}

export function levelReward(level: MapLevel, run: { stars: number; before: number; rings: number; gems: number }): LevelReward {
  const doubled = level.boss !== null && run.stars >= 2;
  return {
    extraRings: doubled ? run.rings : 0,
    extraGems: doubled ? run.gems : 0,
    bonusGems: level.boss !== null && run.stars === 3 && run.before === 0 ? bonusGems(level.boss) : 0,
    newStarRings: Math.max(0, run.stars - run.before) * 10,
  };
}
