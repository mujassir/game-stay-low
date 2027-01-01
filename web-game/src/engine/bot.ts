/* A player that plays by itself (Bot.kt, with a human's slips added): the computer players, Home's picture and the tests. */
import type { GameEngine, Move } from "./engine";
import { BALL_R, type Bar } from "./types";

export interface Skill {
  /** Lets go of a bar once it is this far up: 0 is the top, 1 the bottom. */
  dropAt: number;
  /** Chance a second of not paying attention, and for how long. It grows as the bars speed up. */
  slips: number;
  slipTime: number;
  /** Seconds between two looks at the screen. */
  reaction: number;
}
export const PERFECT: Skill = { dropAt: 0.62, slips: 0, slipTime: 0, reaction: 0 };
/** Easy, normal and hard computer players. */
export const SKILLS: readonly Skill[] = [
  { dropAt: 0.5, slips: 0.1, slipTime: 1.1, reaction: 0.1 },
  { dropAt: 0.56, slips: 0.05, slipTime: 1, reaction: 0.06 },
  { dropAt: 0.6, slips: 0.02, slipTime: 0.9, reaction: 0.03 },
];

export class Bot {
  /** The bar it last rode: it must not climb back on. */
  private left: Bar | null = null;
  private wait = 0;
  private slip = 0;
  private burstWait = 0;

  constructor(private readonly engine: GameEngine, private readonly skill: Skill = PERFECT, private readonly random: () => number = Math.random) {}

  steer(dt: number): void {
    const e = this.engine;
    if (e.state !== "play") return;
    this.useBurst(dt);
    if (this.slip > 0) {
      this.slip -= dt;
      return;
    }
    this.wait -= dt;
    if (this.wait > 0) return;
    this.wait = this.skill.reaction;
    const look = this.skill.reaction || dt;
    if (this.random() < this.skill.slips * look * (1 + e.elapsed / 45)) {
      this.slip = this.skill.slipTime * (0.5 + this.random());
      if (this.random() < 0.5) e.setMove("none");
      return;
    }
    this.choose();
  }

  /** A moment after it is full, or to get out of trouble. */
  private useBurst(dt: number): void {
    const e = this.engine;
    if (!e.hasBurst || e.burstCharge < e.burstCost) {
      this.burstWait = 2 + this.random() * 6;
      return;
    }
    this.burstWait -= dt;
    if (this.burstWait <= 0) e.burst();
  }

  private choose(): void {
    const e = this.engine;
    const { width, height } = e.field;
    const floor = height - 30 - e.sawRaise;
    const bar = e.onBar;
    const nearest = (list: Bar[], from: (b: Bar) => number): Bar | undefined => list.sort((a, b) => from(a) - from(b))[0];
    if (bar) {
      this.left = bar;
      const below = e.bars.filter((b) => b.y > bar.y + 1 && b.y < floor && !b.isGhost).sort((a, b) => a.y - b.y);
      const saw = below[0]?.kind === "saw" ? below[0] : null;
      const under = below.find((b) => b.kind !== "saw");
      const hurry = bar.hurdle === "crumbling" || bar.kind === "hot";
      if (!under || (bar.y > height * this.skill.dropAt && !hurry)) return this.aim(bar.x + bar.w / 2);
      if (saw) return this.aim(saw.opensRight ? bar.x + bar.w + 16 : bar.x - 16);
      const cost = (x: number): number =>
        x < 17 || x > width - 17 ? 10_000 : Math.abs(under.x + under.w / 2 - x) + Math.abs(e.ballX - x) * 0.3;
      const [l, r] = [bar.x - 16, bar.x + bar.w + 16];
      return this.aim(cost(l) <= cost(r) ? l : r);
    }
    // Clear of the bar it left, or it lands on it again.
    const last = this.left;
    if (last && last.y + 4 >= e.ballY + BALL_R) return this.aim(e.ballX > last.x + last.w / 2 ? last.x + last.w + 16 : last.x - 16);
    const saw = nearest(e.bars.filter((b) => b.kind === "saw" && b.y + 24 > e.ballY), (b) => b.y);
    if (saw && saw.y - e.ballY < 100) return this.aim(saw.openEdge + (saw.opensRight ? 14 : -14));
    const under = nearest(
      e.bars.filter((b) => b !== last && b.solid && b.kind !== "saw" && b.y > e.ballY && b.y < floor),
      (b) => b.y - e.ballY + Math.max(0, b.x - e.ballX, e.ballX - b.x - b.w) * 2,
    );
    if (under) this.aim(Math.min(under.x + under.w - 10, Math.max(under.x + 10, e.ballX)));
    else e.setMove("none");
  }

  private aim(x: number): void {
    const off = x - this.engine.ballX;
    const move: Exclude<Move, "slide"> = Math.abs(off) <= 3 ? "none" : off < 0 ? "left" : "right";
    this.engine.setMove(move);
  }
}
