import { describe, expect, it } from "vitest";
import { lockReason, type MapStars, zoneLevels } from "../src/rules/progress";
import { missing, noFeats, starGoal } from "../src/rules/stars";

const passed = (zones: number[], stars: number): MapStars => Object.fromEntries(zones.flatMap(zoneLevels).map((n) => [n, stars]));

describe("words beside the pictures", () => {
  it("says a level's extra goal in a few words", () => {
    expect([20, 24, 34, 44, 54, 39, 89, 99, 94].map((n) => starGoal(n)!.short)).toEqual([
      "5x + 3x combos", "3x combo", "all rings on 4 bars", "3x combo from low down", "3 combos of 2x", "land on 5 icy bars",
      "fall through 7 ghost bars", "land on 8 special bars", "keep out of the top",
    ]);
  });
  it("names the next star's first thing to do", () => {
    expect(missing(1, 0.4, true, noFeats())).toEqual({ icon: "ring", text: "50% of the rings" });
    expect(missing(1, 0.55, true, noFeats())?.text).toBe("60% of the rings");
    expect(missing(1, 0.9, true, noFeats())).toEqual({ icon: "no-resume", text: "no resume" });
    expect(missing(5, 0.9, false, noFeats())).toEqual({ icon: "combo", text: "2x combo" });
    expect(missing(1, 0.9, false, noFeats())).toBeNull();
  });
  it("says why a level is locked", () => {
    expect(lockReason({}, 3)).toBe("Pass level 2 first");
    expect(lockReason({}, 21)).toBe("Finish Zone 1 first");
    expect(lockReason(passed([1], 1), 21)).toBe("25 more ★ from Zone 1");
    expect(lockReason(passed([1], 1), 25)).toBe("Open Zone 2 first");
    expect(lockReason(passed([1], 3), 21)).toBeNull();
  });
});
