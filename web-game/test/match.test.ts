import { describe, expect, it } from "vitest";
import { Bot, SKILLS } from "../src/engine/bot";
import { Match, type MatchOptions } from "../src/engine/match";
import { STEP } from "../src/engine/types";
import { matchOutcome, MODES, outcome, place, rescueCost, type RunResult, teamOutcome } from "../src/rules/match";

const field = { width: 390, height: 760 };
const result = (score: number, elapsed: number, more: Partial<RunResult> = {}): RunResult => ({ score, elapsed, progress: 0, finished: false, ...more });
const options = (more: Partial<MatchOptions> = {}): MatchOptions => ({ mode: "survive", players: 4, skill: 1, bars: 0, seed: 77n, ...more });
/** Plays it out with a bot in your place. */
function play(o: MatchOptions, seconds = 900, skill = SKILLS[1]) {
  const match = new Match(o, field, {});
  const bot = new Bot(match.you.run, skill);
  let time = 0;
  for (; time < seconds && !match.over; time += STEP) {
    bot.steer(STEP);
    match.step(STEP);
  }
  return { match, time };
}

describe("who wins", () => {
  it("lasting longer, then the score", () => {
    expect(outcome("survive", result(10, 30), result(99, 20))).toBe("win");
    expect(outcome("survive", result(10, 30), result(99, 30.4))).toBe("lose");
    expect(outcome("survive", result(0, 30), result(0, 20))).toBe("draw");
  });
  it("the target first, then the progress", () => {
    expect(outcome("rings100", result(5, 40, { finished: true, progress: 100 }), result(9, 40, { progress: 99 }))).toBe("win");
    expect(outcome("rings100", result(5, 40, { progress: 80 }), result(9, 40, { progress: 99 }))).toBe("lose");
  });
  it("one player at most", () => {
    const all = [result(10, 30), result(10, 30), result(5, 30)];
    expect(all.map((_, i) => matchOutcome("sprint60", all, i))).toEqual(["draw", "draw", "lose"]);
    expect(all.map((_, i) => place("sprint60", all, i))).toEqual([1, 1, 3]);
  });
  it("the team that lasts", () => {
    expect(teamOutcome([result(1, 10), result(1, 50)], [result(99, 40), result(99, 41)])).toBe("win");
    expect(teamOutcome([result(1, 10), result(1, 50)], [result(99, 40), result(99, 50.2)])).toBe("lose");
    expect([0, 1, 2, 3, 9].map(rescueCost)).toEqual([10, 50, 100, 200, 200]);
  });
});

describe("a match", () => {
  for (const mode of MODES) {
    it(`ends: ${mode}`, () => {
      const { match, time } = play(options({ mode, bars: 3 }));
      expect(match.over).toBe(true);
      expect(match.players).toHaveLength(mode === "tagDuo" ? 2 : 4);
      expect(match.players.every((p) => p.run.state === "dead")).toBe(true);
      if (mode === "sprint60") expect(time).toBeLessThan(63.5);
      if (mode === "tagDuo") expect(match.outcome).toBeNull();
      else expect(["win", "lose", "draw"]).toContain(match.outcome);
      expect(match.table[0].place).toBe(1);
    });
  }

  it("gives everyone the same bars", () => {
    const match = new Match(options({ bars: 5 }), field, {});
    const course = (i: number) => match.players[i].run.bars.map((b) => [b.index, b.kind, b.x, b.w]);
    for (let i = 1; i < 4; i++) expect(course(i)).toEqual(course(0));
  });

  it("shows the others on your bars", () => {
    const match = new Match(options(), field, {});
    for (let t = 0; t < 5; t += STEP) match.step(STEP);
    for (const p of match.players.slice(1)) {
      const at = match.ballOf(p, 1);
      if (!at || !p.run.onBar) continue;
      const bar = match.you.run.bars.find((b) => b.index === p.run.onBar!.index)!;
      expect(at.y).toBeCloseTo(bar.y - 12.1, 6);
      expect(at.x - bar.x).toBeCloseTo(p.run.ballX - p.run.onBar.x, 6);
    }
  });

  it("brings a partner back with rings", () => {
    let revived = 0;
    for (let i = 0; i < 6; i++) revived += play(options({ mode: "tagDuo", seed: BigInt(i) }), 900).match.players.reduce((sum, p) => sum + p.rescues, 0);
    expect(revived).toBeGreaterThan(0);
  });

  it("is harder against better players", () => {
    const wins = SKILLS.map((_, skill) => {
      let lasted = 0;
      for (let i = 0; i < 30; i++) {
        const match = new Match(options({ skill, seed: BigInt(i * 7) }), field, {});
        for (let t = 0; t < 600 && !match.over; t += STEP) match.step(STEP);
        lasted += Math.max(...match.players.slice(1).map((p) => p.run.elapsed));
      }
      return Math.round(lasted / 30);
    });
    console.log("seconds the best computer player lasts:", wins);
    expect(wins[0]).toBeLessThan(wins[1]);
    expect(wins[1]).toBeLessThan(wins[2]);
  }, 60_000);
});
