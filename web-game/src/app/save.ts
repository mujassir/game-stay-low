/* What stays between visits, in this browser only. */
import type { PracticeOptions } from "../engine/types";
import { KINDS, type SpecialKind } from "../rules/hurdles";
import { LEVEL_COUNT } from "../rules/levels";
import { type MatchMode, MODES } from "../rules/match";
import { fullHearts, type Hearts, type MapStars, MAX_HEARTS, type QuickDeaths } from "../rules/progress";

export const START_LEVELS = [1, 3, 5, 10, 15, 20];
const KEY = "staylow.save.v1";

export interface Save {
  rings: number;
  gems: number;
  best: number;
  /** Arcade runs played to an end. */
  rounds: number;
  map: MapStars;
  hearts: Hearts;
  /** Paid resumes ever: they set the price. */
  resumes: number;
  quickDeaths: QuickDeaths;
  lastMode: "arcade" | "map" | null;
  sawTutorial: boolean;
  /** Special bars met before. */
  metBars: SpecialKind[];
  /** sides: hold half of the screen. slide: the ball follows the finger. */
  control: "sides" | "slide";
  sound: boolean;
  music: boolean;
  practice: PracticeOptions;
  match: { mode: MatchMode; players: number; skill: number; bars: number };
}

/** A new player starts with the app's welcome bonus. */
export const newSave = (): Save => ({
  rings: 500, gems: 10, best: 0, rounds: 0, map: {}, hearts: fullHearts(), resumes: 0, quickDeaths: { streak: 0, lastHelp: null }, lastMode: null,
  sawTutorial: false, metBars: [], control: "sides", sound: true, music: false,
  practice: {
    startLevel: 1, manyRings: false, gemsOften: false, magnetOften: false, slowdownOften: false, shieldOften: false, burstAlwaysFull: false, autoBurst: false, bars: [],
  },
  match: { mode: "survive", players: 4, skill: 1, bars: 2 },
});

const isObject = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const count = (v: unknown, or: number, most = Number.MAX_SAFE_INTEGER): number =>
  typeof v === "number" && Number.isFinite(v) && v >= 0 ? Math.min(most, Math.floor(v)) : or;
const flag = (v: unknown, or: boolean): boolean => (typeof v === "boolean" ? v : or);
const oneOf = <T>(v: unknown, list: readonly T[], or: T): T => (list.includes(v as T) ? (v as T) : or);
const bars = (v: unknown): SpecialKind[] => KINDS.filter((kind) => Array.isArray(v) && v.includes(kind));

/** Anything missing or broken takes its first value, so an old or damaged save never stops the game. */
export function readSave(text: string | null): Save {
  const fresh = newSave();
  let raw: unknown;
  try {
    raw = JSON.parse(text ?? "");
  } catch {
    return fresh;
  }
  if (!isObject(raw)) return fresh;
  const part = (key: string): Record<string, unknown> => (isObject(raw[key]) ? raw[key] : {});
  const [hearts, quick, practice, match] = [part("hearts"), part("quickDeaths"), part("practice"), part("match")];
  const map: MapStars = {};
  for (const [n, stars] of Object.entries(part("map"))) {
    const level = Number(n);
    if (Number.isInteger(level) && level >= 1 && level <= LEVEL_COUNT && (stars === 1 || stars === 2 || stars === 3)) map[level] = stars;
  }
  return {
    rings: count(raw.rings, fresh.rings), gems: count(raw.gems, fresh.gems), best: count(raw.best, 0), rounds: count(raw.rounds, 0), map,
    hearts: { count: count(hearts.count, MAX_HEARTS, MAX_HEARTS), since: typeof hearts.since === "number" ? hearts.since : null },
    resumes: count(raw.resumes, 0),
    quickDeaths: { streak: count(quick.streak, 0), lastHelp: typeof quick.lastHelp === "string" ? quick.lastHelp : null },
    lastMode: oneOf(raw.lastMode, ["arcade", "map", null] as const, null),
    sawTutorial: flag(raw.sawTutorial, false), metBars: bars(raw.metBars), control: oneOf(raw.control, ["sides", "slide"] as const, "sides"),
    sound: flag(raw.sound, true), music: flag(raw.music, false),
    practice: {
      startLevel: oneOf(practice.startLevel, START_LEVELS, 1), manyRings: flag(practice.manyRings, false), gemsOften: flag(practice.gemsOften, false),
      magnetOften: flag(practice.magnetOften, false), slowdownOften: flag(practice.slowdownOften, false), shieldOften: flag(practice.shieldOften, false),
      burstAlwaysFull: flag(practice.burstAlwaysFull, false), autoBurst: flag(practice.autoBurst, false), bars: bars(practice.bars),
    },
    match: {
      mode: oneOf(match.mode, MODES, fresh.match.mode), players: oneOf(match.players, [2, 3, 4], 4), skill: oneOf(match.skill, [0, 1, 2], 1),
      bars: count(match.bars, fresh.match.bars, 5),
    },
  };
}

export const loadSave = (): Save => {
  try {
    return readSave(localStorage.getItem(KEY));
  } catch {
    return newSave(); // storage is off in this browser
  }
};
export const storeSave = (save: Save): void => {
  try {
    localStorage.setItem(KEY, JSON.stringify(save));
  } catch { /* full or off: this visit still works */ }
};
