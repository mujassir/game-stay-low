import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { CourseRandom, matchDifficulty, matchRoom, newSeed, ROOMS, rolls } from "../src/rules/course";
import { hasSaw, HURDLES, level, LEVEL_COUNT, pickHurdle } from "../src/rules/levels";
import { ringShare, stars, threeStarPercent } from "../src/rules/stars";

/** Numbers printed by the iPhone code. The Android tests read the same file. */
interface Reference {
  splitMixSeed0First3: string[];
  rolls: ({ seed: string; bar: number } & Record<string, number | string>)[];
  levels: {
    level: number; zone: number; goalBars: number; seed: string;
    startSpeed: number; speedRamp: number; maxSpeed: number; minBarWidth: number; maxBarWidth: number;
    magnets: boolean; slowdowns: boolean; gems: boolean; threeStarPercent: number;
    hurdles: Record<string, number>; courseHurdles: string[];
  }[];
}
const reference: Reference = JSON.parse(
  readFileSync(new URL("../../android-native/reference/course-reference.json", import.meta.url), "utf8"),
);

describe("the course, against the iPhone's numbers", () => {
  it("starts the generator the same way", () => {
    const rng = new CourseRandom(0n);
    expect(reference.splitMixSeed0First3).toHaveLength(3);
    for (const value of reference.splitMixSeed0First3) expect(rng.next()).toBe(BigInt(value.startsWith("0x") ? value : `0x${value}`));
  });

  it("gives every reference roll exactly", () => {
    expect(reference.rolls).toHaveLength(24);
    for (const { seed, bar, ...expected } of reference.rolls) expect(rolls(BigInt(seed), bar)).toMatchObject(expected);
  });

  it("makes every level the same", () => {
    expect(reference.levels).toHaveLength(LEVEL_COUNT);
    for (const r of reference.levels) {
      const l = level(r.level);
      const name = `level ${r.level}`;
      expect({
        zone: l.zone, goalBars: l.goalBars, seed: String(l.seed), magnets: l.magnets, slowdowns: l.slowdowns, gems: l.gems,
        percent: threeStarPercent(r.level), hurdles: Object.keys(l.hurdles).sort(),
      }, name).toEqual({
        zone: r.zone, goalBars: r.goalBars, seed: r.seed, magnets: r.magnets, slowdowns: r.slowdowns, gems: r.gems,
        percent: r.threeStarPercent, hurdles: Object.keys(r.hurdles).sort(),
      });
      for (const key of ["startSpeed", "speedRamp", "maxSpeed", "minBarWidth", "maxBarWidth"] as const) expect(l[key], `${name} ${key}`).toBeCloseTo(r[key], 6);
      for (const h of HURDLES) expect(l.hurdles[h] ?? 0, `${name} ${h}`).toBeCloseTo(r.hurdles[h] ?? 0, 6);
    }
  });

  it("puts the same hurdle on every bar of every level", () => {
    let bars = 0;
    for (const r of reference.levels) {
      const l = level(r.level);
      const got = Array.from({ length: l.goalBars }, (_, i) => pickHurdle(l.hurdles, rolls(l.seed, i).hurdle) ?? "plain");
      expect(got, `level ${r.level}`).toEqual(r.courseHurdles);
      bars += got.length;
    }
    expect(bars).toBeGreaterThan(5000);
  });
});

describe("matches", () => {
  it("picks the room from the seed, as the phones do", () => {
    expect([0n, 1n, 2n, 3n, 4n].map(matchRoom)).toEqual([...ROOMS]);
    expect(matchRoom(2n ** 53n - 1n)).toBe("factory-hall");
  });

  it("gets harder by the bar's place", () => {
    expect([0, 10, 103, 10_000].map(matchDifficulty)).toEqual([0, 0, 1, 1]);
  });

  it("makes seeds that survive JSON", () => {
    for (let i = 0; i < 200; i++) expect(newSeed()).toBeLessThan(2n ** 53n);
  });
});

it("puts saw bars only in Boss Rush, never two in a row, first or last", () => {
  for (let n = 1; n <= LEVEL_COUNT; n++) {
    const l = level(n);
    const at = Array.from({ length: l.goalBars }, (_, i) => i).filter((i) => hasSaw(l, i));
    if (n <= 100) expect(at, `level ${n}`).toEqual([]);
    else for (const i of at) expect(i % 2 === 1 && i >= 5 && i < l.goalBars - 1).toBe(true);
  }
  expect(level(101).sawShare).toBeCloseTo(0.08, 9);
  expect(level(116).sawShare).toBeCloseTo(0.15, 9);
});

it("rates stars as the apps do", () => {
  expect([0.49, 0.5, 0.59, 0.6].map((s) => stars(1, s, false))).toEqual([1, 2, 2, 3]);
  expect(stars(1, 0.9, true)).toBe(2);
  expect(stars(12, 0.69, false)).toBe(2);
  expect(stars(12, 0.7, false)).toBe(3);
  expect(ringShare(0, 0)).toBe(1);
  expect(ringShare(60, 50)).toBe(1);
  expect(ringShare(20, 50, 20)).toBeCloseTo(0.6, 9);
});
