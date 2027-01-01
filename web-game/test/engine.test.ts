import { describe, expect, it } from "vitest";
import { Bot } from "../src/engine/bot";
import { GameEngine, giftSlot } from "../src/engine/engine";
import { BALL_R, type Bar, BAR_GAP, type Effect, type PracticeOptions, type RunHost, type RunMode, STEP } from "../src/engine/types";
import { type BarKind, HurdlePlan, KIND, KINDS, type SpecialKind } from "../src/rules/hurdles";
import { level, pickHurdle } from "../src/rules/levels";
import { rolls } from "../src/rules/course";
import { hasLife, hasShield } from "../src/rules/lives";

const field = { width: 393, height: 852 };
const practice: PracticeOptions = {
  startLevel: 1, manyRings: false, gemsOften: false, magnetOften: false, slowdownOften: false, shieldOften: false, burstAlwaysFull: false, autoBurst: false, bars: [],
};

class Host implements RunHost {
  effects: Effect[] = [];
  gemCount = 0;
  deaths = 0;
  clears = 0;
  seen: SpecialKind[] = [];
  effect(e: Effect) { this.effects.push(e); }
  gems(n: number) { this.gemCount += n; }
  died() { this.deaths++; }
  cleared() { this.clears++; }
  metBar(kind: SpecialKind) { this.seen.push(kind); }
}
const start = (mode: RunMode, host: Host = new Host(), seed = 7n) => ({ e: new GameEngine(mode, field, host, mode.type === "level" ? undefined : seed), host });
const arcade = (host?: Host, seed?: bigint) => start({ type: "arcade" }, host, seed);
const run = (e: GameEngine, seconds: number, each?: () => void): void => {
  for (let i = 0; i < Math.round(seconds / STEP); i++) {
    each?.();
    e.step(STEP);
  }
};
const until = (e: GameEngine, done: () => boolean, each?: () => void): void => {
  for (let i = 0; i < 60 * 600 && !done(); i++) {
    each?.();
    e.step(STEP);
  }
  expect(done()).toBe(true);
};
/** Repeatable random numbers for the bots. */
const dice = (seed: number) => () => {
  seed = (seed * 16807) % 2147483647;
  return seed / 2147483647;
};
/** Puts the ball on (or just over) one bar of a kind, with nothing else near. */
function put(e: GameEngine, kind: BarKind, falling = false): Bar {
  const model = e.bars[0];
  const bar: Bar = {
    ...model, id: 9999, kind, hurdle: kind === "plain" ? null : KIND[kind].hurdle, x: 110, prevX: 110, y: 560, prevY: 560, w: 170, index: null, scored: true,
    rings: [], baseX: 110, amp: kind === "moving" ? 64 : 0, direction: 1, phase: 0,
  };
  e.bars = [bar];
  e.onBar = falling ? null : bar;
  e.ballX = bar.x + bar.w / 2;
  e.ballY = bar.y - BALL_R - (falling ? 30 : 0);
  return bar;
}

describe("the start", () => {
  it("lays out a 200 wide bar and ten more below", () => {
    const { e } = arcade();
    expect(e.bars).toHaveLength(11);
    e.bars.forEach((bar, i) => expect(bar.y).toBeCloseTo(852 * 0.75 + i * BAR_GAP, 9));
    expect(e.bars[0].rings).toEqual([]);
    for (const bar of e.bars.slice(1)) {
      expect(bar.w).toBeGreaterThanOrEqual(100);
      expect(bar.w).toBeLessThanOrEqual(190);
      expect(bar.x).toBeGreaterThanOrEqual(20);
      expect(bar.x + bar.w).toBeLessThanOrEqual(373.0001);
    }
    expect(e.ballY).toBeCloseTo(e.bars[0].y - BALL_R, 9);
    expect(e.lives).toBe(3);
  });

  it("gives the same run for the same seed and input", () => {
    const play = () => {
      const { e } = arcade(undefined, 99n);
      const bot = new Bot(e, undefined, dice(5));
      run(e, 50, () => bot.steer(STEP));
      return [e.score, e.rings, e.elapsed, e.ballX, e.ballY, e.state];
    };
    expect(play()).toEqual(play());
  });
});

describe("speed", () => {
  const first = (mode: RunMode) => {
    const { e } = start(mode);
    e.step(STEP);
    return e.riseSpeed;
  };
  it("follows the kind of run", () => {
    expect(first({ type: "arcade" })).toBeCloseTo(70 + STEP * 1.8, 9);
    expect(first({ type: "arcade", gentle: true })).toBe(70); // never under 70, as on the iPhone with its special bars on
    const l = level(50);
    expect(first({ type: "level", level: l })).toBeCloseTo(l.startSpeed + STEP * l.speedRamp, 9);
    expect(first({ type: "practice", options: { ...practice, startLevel: 5 } })).toBeCloseTo(150 + STEP * 1.8, 9);
  });

  it("doubles in the lower 75%, by hand or by itself", () => {
    const { e } = arcade();
    e.tapDoubleSpeed();
    e.step(STEP);
    expect(e.riseSpeed).toBeCloseTo((70 + STEP * 1.8) * 2, 9);
    until(e, () => e.ballY <= field.height * 0.25);
    e.step(STEP);
    expect(e.doubleSpeed).toBe("off");
    e.tapDoubleSpeed();
    expect(e.doubleSpeed).toBe("off");
    e.armDoubleSpeed();
    expect(e.doubleSpeed).toBe("auto");
    expect(e.doubleSpeedActive).toBe(false);
    const map = start({ type: "level", level: level(3) }).e;
    map.tapDoubleSpeed();
    expect(map.doubleSpeed).toBe("off");
  });
});

describe("steering", () => {
  it("slides to the finger, and turns after three points", () => {
    const { e } = arcade();
    e.beginSlide();
    e.slide(40);
    e.step(STEP);
    const x = e.ballX;
    expect(x).toBeCloseTo(field.width / 2 + 260 * STEP, 9);
    e.slide(-2);
    e.step(STEP);
    expect(e.ballX).toBeGreaterThan(x);
    e.slide(-2);
    const turn = e.ballX;
    e.step(STEP);
    expect(e.ballX).toBeLessThan(turn);
  });

  it("stops where the finger pointed", () => {
    const { e } = arcade();
    e.beginSlide();
    e.slide(10);
    run(e, 0.5);
    expect(e.ballX).toBeCloseTo(field.width / 2 + 20, 6);
  });
});

it("waits through a pause and a countdown", () => {
  const { e } = start({ type: "level", level: level(65) });
  run(e, 1);
  const before = e.bars.map((b) => [b.x, b.y]);
  expect(e.pause()).toBe(true);
  run(e, 3.7);
  e.unpause();
  run(e, 2.9);
  expect(e.state).toBe("countdown");
  expect(e.bars.map((b) => [b.x, b.y])).toEqual(before);
  run(e, 0.2);
  expect(e.state).toBe("play");
});

describe("lives", () => {
  it("are in the course where the iPhone has them", () => {
    const at = (f: typeof hasLife, n: number) => Array.from({ length: n }, (_, i) => i).filter((i) => f(7n, i));
    expect(at(hasLife, 900)).toEqual([299, 377, 665, 793]);
    expect(at(hasShield, 460)).toEqual([90, 240, 336, 374]);
  });

  it("run out one by one, then a resume buys one more", () => {
    const { e, host } = arcade();
    until(e, () => e.lives === 2);
    expect(e.state).toBe("play");
    expect(host.deaths).toBe(0);
    run(e, 1.1);
    expect(e.awayLeft).toBe(0);
    expect(e.onBar?.w).toBe(200);
    expect(e.shieldLeft).toBeGreaterThan(1.8);
    until(e, () => e.state === "dead");
    expect(e.lives).toBe(0);
    expect(host.deaths).toBe(1);
    const score = e.score;
    expect(e.resume()).toBe(true);
    expect(e.lives).toBe(1);
    expect(Math.abs(e.ballY + BALL_R - field.height * 0.72)).toBeLessThanOrEqual(BAR_GAP);
    run(e, 3.5);
    expect(e.score).toBe(score);
    const ys = e.bars.map((b) => b.y).sort((a, b) => a - b);
    ys.slice(1).forEach((y, i) => expect(y - ys[i]).toBeGreaterThan(70));
  });

  it("a Shield takes one hit at the top and one at the saw", () => {
    const { e, host } = arcade();
    e.shieldLeft = 20;
    until(e, () => host.effects.some((f) => f.type === "shieldBreak"));
    expect(e.lives).toBe(3);
    expect(e.shieldLeft).toBe(0);
    const low = arcade();
    low.e.shieldLeft = 20;
    low.e.bars = [];
    low.e.onBar = null;
    until(low.e, () => low.host.effects.some((f) => f.type === "shieldBreak"));
    low.e.step(STEP);
    expect(low.e.lives).toBe(3);
    expect(low.e.ballY).toBeLessThan(field.height - 40);
  });
});

describe("Burst", () => {
  const full = () => start({ type: "practice", options: { ...practice, burstAlwaysFull: true } });
  it("clears the screen and seats the ball", () => {
    const { e } = full();
    const bars = e.bars.length;
    expect(e.burst()).toBe(true);
    expect(e.score).toBe(bars * 200 + 200);
    expect(e.bars[0].y).toBe(field.height - 52);
    expect(e.bars[0].w).toBe(160);
    expect(e.onBar).toBe(e.bars[0]);
    run(e, 0.5);
    expect(e.state).toBe("play");
  });
  it("costs 50, 100, then 150", () => {
    const { e } = full();
    const costs = [e.burstCost];
    for (let i = 0; i < 3; i++) {
      e.burst();
      costs.push(e.burstCost);
    }
    expect(costs).toEqual([50, 100, 150, 150]);
  });
  it("needs its rings, and is never on the map", () => {
    expect(arcade().e.burst()).toBe(false);
    const { e } = start({ type: "level", level: level(10) });
    e.burstCharge = 999;
    expect(e.burst()).toBe(false);
  });
  it("saves a death in Practice with Auto Burst", () => {
    const { e, host } = start({ type: "practice", options: { ...practice, burstAlwaysFull: true, autoBurst: true } });
    run(e, 9);
    expect(e.state).toBe("play");
    expect(host.effects.some((f) => f.type === "burst" && f.auto)).toBe(true);
  });
});

it("banks nothing in Practice", () => {
  const { e, host } = start({ type: "practice", options: { ...practice, startLevel: 5, manyRings: true, gemsOften: true, magnetOften: true } }, new Host(), 3n);
  const bot = new Bot(e, undefined, dice(3));
  run(e, 40, () => {
    if (e.state === "dead") e.resume();
    bot.steer(STEP);
  });
  expect(e.rings).toBeGreaterThan(20);
  expect(e.takeRings()).toBe(0);
  expect(host.gemCount).toBe(0);
});

it("keeps gifts clear of rings", () => {
  expect(giftSlot(120, [])).toBe(60);
  for (let w = 85; w <= 200; w += 5) {
    for (let count = 1; count <= 4; count++) {
      const rings = Array.from({ length: count }, (_, i) => w / 2 - (count - 1) * 10 + i * 20);
      const x = giftSlot(w, rings);
      expect(x).toBeGreaterThanOrEqual(12);
      expect(x).toBeLessThanOrEqual(w - 12);
      if (w >= 170) for (const ring of rings) expect(Math.abs(ring - x)).toBeGreaterThanOrEqual(28);
    }
  }
});

describe("special bars", () => {
  it("arrive in Arcade by level, each with a plain bar under it", () => {
    const { e } = arcade(undefined, 11n);
    const bars = new Map<number, Bar>();
    const note = () => e.bars.forEach((b) => b.index !== null && bars.set(b.index, b));
    // Ride nothing: only the course matters here.
    const course = e as unknown as { nextBarY: number; ensureBars(): void };
    for (note(); bars.size < 760; note()) {
      for (const b of e.bars) b.y -= 40;
      course.nextBarY -= 40;
      course.ensureBars();
    }
    for (const [index, bar] of bars) {
      if (bar.kind === "plain") continue;
      expect(Math.floor(index / 20) + 1, bar.kind).toBeGreaterThanOrEqual(KIND[bar.kind].fromLevel);
      expect(bars.get(index + 1)?.kind ?? "plain").toBe("plain");
      if (bar.kind === "narrow") expect(bar.w).toBeLessThanOrEqual(80);
    }
    const kinds = new Set([...bars.values()].map((b) => b.kind));
    for (const kind of KINDS) expect(kinds.has(kind), kind).toBe(true);
  });

  const put1 = (kind: BarKind, falling = false) => {
    const { e, host } = start({ type: "practice", options: { ...practice, bars: ["moving"] } });
    return { e, host, bar: put(e, kind, falling) };
  };
  it("conveyor pushes", () => {
    const { e } = put1("conveyor");
    const x = e.ballX;
    run(e, 0.5);
    expect(e.ballX - x).toBeCloseTo(42.5, 0);
  });
  it("ice keeps the ball sliding, also after the bar", () => {
    const { e } = put1("ice");
    e.setMove("right");
    run(e, 0.2);
    e.setMove("none");
    const x = e.ballX;
    run(e, 0.3);
    expect(e.ballX).toBeGreaterThan(x + 10);
    expect(e.iceLeft).toBeGreaterThan(2);
  });
  it("goo halves the speed", () => {
    const { e } = put1("sticky");
    const x = e.ballX;
    e.setMove("right");
    run(e, 0.2);
    expect(e.ballX - x).toBeCloseTo(26, 0);
  });
  it("crumbling breaks half a second after the landing", () => {
    const { e, bar } = put1("crumbling", true);
    until(e, () => e.onBar === bar);
    const from = e.elapsed;
    until(e, () => !e.bars.includes(bar));
    expect(e.elapsed - from).toBeCloseTo(0.5, 1);
  });
  it("hot burns after 2.5 seconds, and off it in time the ball is faster", () => {
    const { e } = put1("hot");
    run(e, 2.3);
    expect(e.state).toBe("play");
    expect(e.heat).toBeGreaterThan(0.85);
    run(e, 0.4);
    expect(e.state).toBe("dead");
    expect(e.deathBar).toBe("hot");
    const quick = put1("hot").e;
    quick.setMove("right");
    until(quick, () => !quick.onBar);
    const x = quick.ballX;
    quick.step(STEP);
    expect(quick.ballX - x).toBeCloseTo(260 * 1.4 * STEP, 6);
  });
  it("bouncy throws the ball back up", () => {
    const { e, bar } = put1("bouncy", true);
    until(e, () => bar.touchedAt !== null);
    const y = e.ballY;
    run(e, 0.2);
    expect(e.onBar).toBeNull();
    expect(e.ballY).toBeLessThan(y - 40);
  });
  it("a ghost can't be landed on", () => {
    const { e, bar } = put1("blinking", true);
    bar.isGhost = true;
    bar.solid = false;
    run(e, 0.6);
    expect(bar.touchedAt).not.toBeNull();
    expect(e.ballY).toBeGreaterThan(bar.y);
  });
  it("a saw bar ends the run from above only", () => {
    const { e } = put1("saw", true);
    run(e, 0.5);
    expect(e.state).toBe("dead");
    expect(e.deathBar).toBe("saw");
  });
  it("are new to the host once", () => {
    const { e, host } = put1("conveyor");
    run(e, 0.5);
    expect(host.seen).toEqual(["conveyor"]);
  });
  it("come to matches by the match's level", () => {
    expect(HurdlePlan.match(0, "survive").isEmpty).toBe(true);
    const all = HurdlePlan.match(5, "survive");
    expect(all.kinds(1)).toEqual([]);
    expect(all.kinds(3)).toEqual(["moving", "crumbling", "conveyor"]);
    expect(all.kinds(5)).toHaveLength(8);
    expect([1, 2, 5, 40].map((l) => Math.round(all.share(l) * 100))).toEqual([0, 10, 25, 25]);
    expect(HurdlePlan.match(5, "lowGround").kinds(9)).not.toContain("bouncy");
    expect(HurdlePlan.match(5, "suddenDeath").kinds(9)).toEqual(["moving", "crumbling", "conveyor", "ice", "bouncy"]);
  });
});

it("keeps its rules through long Arcade runs", () => {
  let bursts = 0;
  let longest = 0;
  for (let seed = 1n; seed <= 12n; seed++) {
    const { e, host } = arcade(undefined, seed);
    const bot = new Bot(e, undefined, dice(Number(seed)));
    let last = 0;
    let broken = "";
    for (let i = 0; i < 60 * 180; i++) {
      bot.steer(STEP);
      e.step(STEP);
      if (e.score < last) broken = "score fell";
      if (e.burstCharge > e.burstCost) broken = "too much charge";
      for (const kind of ["gem", "magnet", "slowdown"]) if (e.bars.filter((b) => b.gift?.kind === kind).length > 1) broken = `two ${kind}s`;
      if (e.state === "play" && Math.max(...e.bars.map((b) => b.y)) < field.height) broken = "no bars below";
      if (e.state === "play" && (e.ballX < 16 || e.ballX > field.width - 16)) broken = "left the field";
      if (!Number.isFinite(e.ballX + e.ballY + e.score)) broken = "not a number";
      last = e.score;
      if (e.state === "dead") e.resume();
    }
    expect(broken, `seed ${seed}`).toBe("");
    expect(e.barsCleared).toBeGreaterThan(20);
    bursts += host.effects.filter((f) => f.type === "burst").length;
    longest = Math.max(longest, e.elapsed);
  }
  expect(bursts).toBeGreaterThan(0);
  expect(longest).toBeGreaterThan(60);
});

describe("map levels", () => {
  it("can all be finished", () => {
    for (let n = 1; n <= 116; n++) {
      const l = level(n);
      const { e, host } = start({ type: "level", level: l });
      const bot = new Bot(e, undefined, dice(n));
      for (let i = 0; i < 60 * 400 && e.state !== "cleared"; i++) {
        bot.steer(STEP);
        e.step(STEP);
        if (e.state === "dead") e.resume();
      }
      expect(e.state, `level ${n}`).toBe("cleared");
      expect(host.clears).toBe(1);
      if (!host.deaths) expect(e.barsPassed, `level ${n}`).toBe(l.goalBars);
      expect(e.usedResume).toBe(host.deaths > 0);
      expect(e.ringShare).toBeGreaterThanOrEqual(0);
      expect(e.ringShare).toBeLessThanOrEqual(1);
    }
  }, 60_000);

  it("use their own course", () => {
    for (const n of [1, 25, 60, 79, 100]) {
      const l = level(n);
      const { e } = start({ type: "level", level: l });
      e.bars.slice(1).forEach((bar, i) => {
        // Under a ghost bar there is always a plain one.
        expect(bar.hurdle, `level ${n}`).toBe(e.bars[i].isGhost ? null : pickHurdle(l.hurdles, rolls(l.seed, bar.index!).hurdle));
        if (bar.hurdle === "side") expect(bar.x === 0 || Math.abs(bar.x + bar.w - field.width) < 1e-9).toBe(true);
      });
    }
  });

  it("put the finish back below the ball after a resume near the end", () => {
    const { e } = start({ type: "level", level: level(1) });
    const bot = new Bot(e, undefined, dice(1));
    until(e, () => e.barsPassed >= 12, () => {
      if (e.state === "dead") e.resume();
      bot.steer(STEP);
    });
    e.setMove("none");
    until(e, () => e.state !== "play");
    e.resume();
    expect(e.bars.find((b) => b.isFinish)!.y).toBeGreaterThanOrEqual(e.ballY + BAR_GAP);
  });

  it("raise a boss's saw in waves", () => {
    const { e, host } = start({ type: "level", level: level(25) });
    const bot = new Bot(e, undefined, dice(2));
    let highest = 0;
    run(e, 30, () => {
      if (e.state === "dead") e.resume();
      bot.steer(STEP);
      if (e.elapsed < 8.9) expect(e.sawRaise).toBe(0);
      highest = Math.max(highest, e.sawRaise);
    });
    expect(highest).toBe(70);
    expect(host.effects.some((f) => f.type === "popup" && f.text === "Saw rising!")).toBe(true);
  });
});
