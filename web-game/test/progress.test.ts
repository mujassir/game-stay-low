import { describe, expect, it } from "vitest";
import { newSave, readSave } from "../src/app/save";
import { level } from "../src/rules/levels";
import {
  costsHeart, currentLevel, fullHearts, HEART_REFILL, isUnlocked, isZoneOpen, lockReason, type MapStars, noteDeath, refundHeart, resumePrice, settleHearts, spendHeart,
} from "../src/rules/progress";
import { levelReward, missedReason, noFeats, starGoal, stars } from "../src/rules/stars";

const passed = (to: number, each = 3): MapStars => Object.fromEntries(Array.from({ length: to }, (_, i) => [i + 1, each]));

describe("the map", () => {
  it("opens level by level", () => {
    expect(isUnlocked({}, 1)).toBe(true);
    expect(lockReason({}, 2)).toBe("Pass level 1 first");
    expect(currentLevel({ 1: 1 })).toBe(2);
  });
  it("opens a zone with enough stars", () => {
    expect(isZoneOpen(passed(20, 2), 2)).toBe(false);
    expect(lockReason(passed(20, 2), 21)).toBe("Earn 5 more ★ in Zone 1 to open this zone");
    expect(isZoneOpen(passed(20), 2)).toBe(true);
    expect(currentLevel(passed(20, 2))).toBe(20);
    expect(currentLevel(passed(20))).toBe(21);
    expect(lockReason(passed(20), 45)).toBe("Open Zone 3 first");
    expect(currentLevel(passed(116))).toBe(116);
  });
});

describe("hearts", () => {
  it("cost one from Zone 2 on, until the level is passed", () => {
    expect([costsHeart({}, 20), costsHeart({}, 21), costsHeart({ 21: 1 }, 21)]).toEqual([false, true, false]);
  });
  it("come back every 20 minutes", () => {
    const four = spendHeart(fullHearts(), 1000)!;
    expect(four).toEqual({ count: 4, since: 1000 });
    const three = spendHeart(four, 2000)!;
    expect(settleHearts(three, 1000 + HEART_REFILL)).toEqual({ count: 4, since: 1000 + HEART_REFILL });
    expect(settleHearts(three, 1000 + 9 * HEART_REFILL)).toEqual(fullHearts());
    expect(spendHeart({ count: 0, since: 0 }, 5)).toBeNull();
    expect(refundHeart(four, 3000)).toEqual(fullHearts());
  });
});

it("prices resumes", () => {
  expect(resumePrice(0, 0)).toEqual({ tier: "rings", cost: 250 });
  expect(resumePrice(2, 2).cost).toBe(1000);
  expect([resumePrice(5, 0), resumePrice(6, 3)].map((p) => p.cost)).toEqual([5, 5]);
  expect(resumePrice(7, 1)).toEqual({ tier: "gems", cost: 20 });
});

it("helps after three quick deaths, once a day", () => {
  let q = { streak: 0, lastHelp: null as string | null };
  const die = (seconds: number, day = "2027-01-01") => {
    const r = noteDeath(q, seconds, day);
    q = r.next;
    return r.help;
  };
  expect([die(5), die(5), die(30), die(5), die(5), die(5)]).toEqual([false, false, false, false, false, true]);
  expect([die(5), die(5), die(5), die(5, "2027-01-02")]).toEqual([false, false, false, true]);
});

describe("stars", () => {
  it("need rings, no resume and the goal", () => {
    expect([stars(1, 0.49, false), stars(1, 0.5, false), stars(1, 0.6, false), stars(21, 0.74, false), stars(1, 1, true), stars(5, 1, false, false)]).toEqual([1, 2, 3, 2, 2, 2]);
  });
  it("say why one was missed", () => {
    expect(missedReason(5, 0.9, false, { ...noFeats(), combos: [] })).toBe("★★★ needs a 2x combo: you landed none");
    expect(missedReason(1, 0.9, false, noFeats())).toBeNull();
  });
  it("have goals that take two different combos", () => {
    const goal = starGoal(20)!;
    expect(goal.isMet({ ...noFeats(), combos: [5] })).toBe(false);
    expect(goal.isMet({ ...noFeats(), combos: [3, 5] })).toBe(true);
    expect(starGoal(94)!.isLost({ ...noFeats(), wentHigh: true })).toBe(true);
  });
  it("pay, double for a boss", () => {
    expect(levelReward(level(1), { stars: 3, before: 1, rings: 20, gems: 1 })).toEqual({ extraRings: 0, extraGems: 0, bonusGems: 0, newStarRings: 20 });
    expect(levelReward(level(30), { stars: 3, before: 0, rings: 20, gems: 1 })).toEqual({ extraRings: 20, extraGems: 1, bonusGems: 7, newStarRings: 30 });
  });
});

describe("the save", () => {
  it("comes back as it was", () => {
    const save = { ...newSave(), rings: 7, map: { 1: 3, 2: 1 }, metBars: ["ice" as const], control: "slide" as const, hearts: { count: 2, since: 123 } };
    expect(readSave(JSON.stringify(save))).toEqual(save);
  });
  it("survives a damaged one", () => {
    for (const text of [null, "", "{", "[]", "null", "3"]) expect(readSave(text)).toEqual(newSave());
    const odd = readSave(JSON.stringify({ rings: -5, gems: "9", map: { 0: 3, 5: 9, 6: 2, x: 1 }, hearts: { count: 99 }, match: { mode: "nope", players: 7 }, practice: { bars: ["ice", "lava"] } }));
    expect(odd).toEqual({ ...newSave(), map: { 6: 2 }, practice: { ...newSave().practice, bars: ["ice"] } });
  });
});
