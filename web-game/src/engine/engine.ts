/* One run: the rules of GameScene.swift, without its drawing. The steps keep the order they have there.
   Call step(STEP) 60 times a second and draw between prev and current places. */
import { matchDifficulty, newSeed, type BarRolls, rolls as courseRolls } from "../rules/course";
import {
  arcadeRamp, type BarKind, HANDLING, HurdlePlan, JELLY_LIFT, JELLY_SLOPE, jellyMapStage, jellyStage, type JellyThrow, KIND, mapRamp,
  narrowWidths, pickThrow, SAW_BARS, type SpecialKind,
} from "../rules/hurdles";
import { hasSaw, type Hurdle, type MapLevel, pickHurdle } from "../rules/levels";
import { dropHeight, hasLife, hasShield, LIVES } from "../rules/lives";
import { type Attack, ATTACK, ATTACK_TITLE, BOTH_IN_BONUS, isTeam, LOW_GROUND_LIMIT, LOW_GROUND_ZONE, type MatchMode, MODE, riseFactor, type RunResult } from "../rules/match";
import { noFeats, ringShare } from "../rules/stars";
import {
  BALL_R, type Bar, BAR_GAP, BAR_H, type DoubleSpeed, type Field, type GiftKind, HOVER, MAGNET_TIME, type PracticeOptions, type RunHost,
  type RunMode, type RunState, SAW_H, SLOWDOWN_TIME, TOP_LINE, type Tone,
} from "./types";

const GRAVITY = 1600;
const MAX_FALL = 780;
const MOVE_SPEED = 260;
const MARGIN = 20;
const BARS_PER_LEVEL = 20;
const SPEED_PER_LEVEL = 20;
const LAND_POINTS = 100;
const RING_POINTS = 25;
const SWEEP_POINTS = 100;
const SWEEP_MIN = 3;
/** Points for each bar skipped in one drop; the last value repeats. */
const SKIP_POINTS = [200, 300, 400, 500];
const BURST_COSTS = [50, 100, 150];
const RING_R = 8;
const RING_SPACING = 20;
/** A gift keeps this far from rings; a ring nearer than GIFT_COVERS goes. */
const GIFT_CLEARANCE = 28;
const GIFT_COVERS = 22;
/** Practice: "often" is this chance per bar. */
const OFTEN = 0.3;
const SLOWDOWN_WAIT = 30;
const SLIDE_GAIN = 2;
const SLIDE_TURN = 3;
/** Bosses: seconds between the saw's rises. */
const SAW_WAVE = 9;
const RESUME_COUNTDOWN = 3;
/** The next bar after a Burst sits this far from the bottom. */
const SEAT = 52;

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const lerp = (a: number, b: number, t: number): number => a + t * (b - a);

/** Nothing spawns on bars made without rolls. */
const NO_ROLLS: BarRolls = { width: 0.5, x: 0.5, gap: 0.5, rings: 1, gem: 1, magnet: 1, slowdown: 1, hurdle: 1, side: 0.5, pick: 0.5 };

interface BarSpec {
  x: number;
  y: number;
  w: number;
  scored?: boolean;
  ringCount?: number;
  rolls?: BarRolls;
  index?: number | null;
  hurdle?: Hurdle | null;
  kind?: BarKind;
  isFinish?: boolean;
}

export type Move = "none" | "left" | "right" | "slide";

export class GameEngine {
  state: RunState = "play";
  bars: Bar[] = [];
  ballX = 0;
  ballY = 0;
  prevBallX = 0;
  prevBallY = 0;
  onBar: Bar | null = null;

  score = 0;
  rings = 0;
  elapsed = 0;
  barsCleared = 0;
  burstCharge = 0;
  doubleSpeed: DoubleSpeed = "off";
  magnetLeft = 0;
  slowdownLeft = 0;
  shieldLeft = 0;
  lives = 0;
  /** Seconds until the ball is back after losing a life. */
  awayLeft = 0;
  countdown = 0;
  riseSpeed = 70;
  /** 0 to 1: how near a hot bar is to burning the ball. */
  heat = 0;
  iceLeft = 0;
  stickyLeft = 0;
  boostLeft = 0;
  /** How far the saw has risen. */
  sawRaise = 0;
  incomingAttack: Attack | null = null;
  diedAtBottom = false;
  /** The special bar that ended the run. */
  deathBar: SpecialKind | null = null;
  deaths = 0;
  /** Practice: gems picked up, shown but never banked. */
  practiceGems = 0;
  /** Bosses' double: gems found in this level. */
  gemsFound = 0;

  // Map levels
  feats = noFeats();
  usedResume = false;
  /** Course bars passed so far. */
  barsPassed = 0;
  private ringsAppeared = 0;
  private ringsSkipped = 0;
  private skippedBars = new Set<number>();
  private landedBars = new Set<number>();
  private finishSpawned = false;
  private sawWaveWait = SAW_WAVE;

  // Matches
  /** Seconds since the start while this player is down and the bars go on. */
  private downClock: number | null = null;
  /** Tag Team: the partner is in the run too. */
  bothIn = false;
  finished = false;
  private highTime = 0;
  private speedUps = 0;
  private attackWarning = 0;
  private spikeLeft = 0;
  private sawCreepLeft = 0;

  seed = 0n;
  private plan = HurdlePlan.none;
  private nextIndex = 0;
  private lastGap = 0.5;
  private nextBarY = 0;
  private nextId = 1;
  private velX = 0;
  private velY = 0;
  private move: Move = "none";
  private slideX = 0;
  private slideBack = 0;
  private pendingSkip = 0;
  private skipStreak = 0;
  private startedLow = false;
  private burstUses = 0;
  private ringsBanked = 0;
  private startSpeed = 0;
  private slowdownWait = 0;
  /** Seconds of play: what the bars' swings and blinks follow, so they wait through a pause. */
  private hurdleTime = 0;
  private lastTouch: { kind: SpecialKind; at: number } | null = null;
  private met = new Set<SpecialKind>();
  private drop: { time: number; height: number } | null = null;
  private jellyFlight: { up: number; side: number; rise: number } | null = null;
  private burned = false;

  constructor(readonly mode: RunMode, readonly field: Field, private readonly host: RunHost = {}, seed?: bigint) {
    this.seed = seed ?? (mode.type === "level" ? mode.level.seed : mode.type === "match" ? mode.seed : newSeed());
    if (mode.type === "arcade") this.plan = HurdlePlan.arcade;
    else if (mode.type === "practice") this.plan = HurdlePlan.practice(mode.options.bars);
    else if (mode.type === "match") this.plan = HurdlePlan.match(mode.bars, mode.mode);
    if (this.hasLives) this.lives = LIVES.start;
    const startY = Math.min(field.height - 110, field.height * 0.75);
    this.onBar = this.addBar({ x: field.width / 2 - 100, y: startY, w: 200, scored: true, index: -1 });
    for (let i = 1; i <= 10; i++) this.makeBar(startY + i * BAR_GAP);
    this.nextBarY = startY + 11 * BAR_GAP;
    this.placeBall(field.width / 2, startY - BALL_R);
    if (mode.type === "practice") {
      const levels = Math.max(1, mode.options.startLevel) - 1;
      this.barsCleared = levels * BARS_PER_LEVEL;
      this.startSpeed = levels * SPEED_PER_LEVEL;
      if (mode.options.burstAlwaysFull) this.burstCharge = this.burstCost;
    }
    if (mode.type === "level") {
      const { boss, number } = mode.level;
      this.popup(boss ? `BOSS · LEVEL ${number}` : `LEVEL ${number}`, 28, boss ? "danger" : "ink", field.width / 2, startY - 90);
    }
  }

  // Facts

  private get mapLevel(): MapLevel | null {
    return this.mode.type === "level" ? this.mode.level : null;
  }
  private get practice(): PracticeOptions | null {
    return this.mode.type === "practice" ? this.mode.options : null;
  }
  get matchMode(): MatchMode | null {
    return this.mode.type === "match" ? this.mode.mode : null;
  }
  /** Arcade only: map levels have hearts, Practice is free and matches have their own rules. */
  get hasLives(): boolean {
    return this.mode.type === "arcade";
  }
  private get isGentle(): boolean {
    return this.mode.type === "arcade" && !!this.mode.gentle;
  }
  get level(): number {
    return Math.floor((this.barsCleared + (this.isGentle ? 10 : 0)) / BARS_PER_LEVEL) + 1;
  }
  get burstCost(): number {
    return BURST_COSTS[Math.min(this.burstUses, BURST_COSTS.length - 1)];
  }
  get hasBurst(): boolean {
    return this.mode.type !== "level";
  }
  get hasDoubleSpeed(): boolean {
    return this.mode.type === "arcade" || this.mode.type === "practice";
  }
  get doubleSpeedActive(): boolean {
    return this.doubleSpeed !== "off" && this.hasDoubleSpeed && this.belowTopQuarter;
  }
  get sawTop(): number {
    return this.field.height - SAW_H - this.sawRaise;
  }
  get minX(): number {
    return BALL_R + 4;
  }
  get maxX(): number {
    return this.field.width - BALL_R - 4;
  }
  private get inLowerHalf(): boolean {
    return this.ballY > this.field.height * 0.5;
  }
  /** 2× works here, and a star goal means this line by "the top quarter". */
  private get belowTopQuarter(): boolean {
    return this.ballY > this.field.height * 0.25;
  }
  /** How far above its place the next ball is drawn as it drops in. */
  get dropHeight(): number {
    return this.drop ? dropHeight(this.drop.time, this.drop.height) : 0;
  }
  /** Map levels: the share of rings that counts toward the stars. */
  get ringShare(): number {
    return ringShare(this.rings, this.ringsAppeared, this.ringsSkipped);
  }
  /** Out for now, with the bars going on. */
  get isDown(): boolean {
    return this.downClock !== null;
  }
  /** How far a match player is toward the target. */
  get progress(): number {
    switch (this.matchMode) {
      case "rings100": case "tagDuo": case "tagTeam": return this.rings;
      case "bars100": return this.barsCleared;
      case "score10k": return this.score;
      default: return 0;
    }
  }
  get result(): RunResult {
    return { score: this.score, elapsed: this.elapsed, progress: this.progress, finished: this.finished };
  }
  /** Seconds of play so far, for what is drawn in time with the bars. */
  get clock(): number {
    return this.hurdleTime;
  }
  /** Share of a bar's time used up: 0 to 1. */
  wear(bar: Bar): number {
    if (bar.crumbleLeft !== null) return clamp(1 - bar.crumbleLeft / this.crumbleTime, 0, 1);
    return bar.hotLeft !== null ? clamp(1 - bar.hotLeft / this.hotTime, 0, 1) : 0;
  }

  private ramp(kind: SpecialKind): number {
    const hurdle = KIND[kind].hurdle;
    return this.mapLevel && hurdle ? mapRamp(this.mapLevel.number, hurdle) : arcadeRamp(this.level, kind);
  }
  private get crumbleTime(): number {
    return this.matchMode ? HANDLING.matchCrumbleTime : HANDLING.crumbleTime(this.ramp("crumbling"));
  }
  private get hotTime(): number {
    return this.matchMode ? HANDLING.matchHotTime : HANDLING.hotTime(this.ramp("hot"));
  }
  /** Points for a pickup, a landing or a skip. */
  private points(base: number): number {
    const doubled = base * (this.doubleSpeedActive ? 2 : 1);
    return this.bothIn && this.matchMode && isTeam(this.matchMode) ? Math.round(doubled * BOTH_IN_BONUS) : doubled;
  }

  /** Rings not in the player's bank yet. Practice never banks. */
  takeRings(): number {
    if (this.practice) return 0;
    const taken = this.rings - this.ringsBanked;
    this.ringsBanked = this.rings;
    return taken;
  }

  // Input

  setMove(move: Exclude<Move, "slide">): void {
    this.move = move;
  }
  /** A finger took over: the target starts at the ball, so it doesn't jump. */
  beginSlide(): void {
    this.slideX = this.ballX;
    this.slideBack = 0;
    this.move = "slide";
  }
  slide(dx: number): void {
    if (this.move !== "slide") this.beginSlide();
    // Turning back starts again from the ball, so it changes direction at once. A few points of turn are jitter.
    if ((this.slideX - this.ballX) * dx < 0) {
      this.slideBack += Math.abs(dx);
      if (this.slideBack >= SLIDE_TURN) {
        this.slideX = this.ballX;
        this.slideBack = 0;
      }
    } else this.slideBack = 0;
    this.slideX = clamp(this.slideX + dx * SLIDE_GAIN, this.minX, this.maxX);
  }

  /** Off → on (in the lower 75%), on or auto → off. */
  tapDoubleSpeed(): void {
    if (this.state !== "play" || this.awayLeft > 0 || !this.hasDoubleSpeed) return;
    if (this.doubleSpeed !== "off") this.doubleSpeed = "off";
    else if (this.belowTopQuarter) this.doubleSpeed = "manual";
  }
  /** Auto: comes back by itself whenever the ball is in the lower 75%. */
  armDoubleSpeed(): void {
    if (this.state !== "play" || this.awayLeft > 0 || !this.hasDoubleSpeed) return;
    this.doubleSpeed = this.doubleSpeed === "auto" ? "off" : "auto";
  }

  pause(): boolean {
    if (this.state !== "play" || this.matchMode) return false;
    this.move = "none";
    this.state = "paused";
    return true;
  }
  unpause(): void {
    if (this.state === "paused") this.beginCountdown();
  }
  beginCountdown(seconds = RESUME_COUNTDOWN): void {
    this.move = "none";
    this.countdown = seconds;
    this.state = "countdown";
  }

  /** After a death, once it is paid for. */
  resume(): boolean {
    if (this.state !== "dead" || this.matchMode) return false;
    this.usedResume = true;
    // A Resume buys one more life, not a new set.
    if (this.hasLives) this.lives = 1;
    this.comeBackOnRescueBar();
    return true;
  }
  private comeBackOnRescueBar(): void {
    this.placeOnRescueBar();
    this.endPickups();
    this.beginCountdown();
  }
  private endPickups(): void {
    this.doubleSpeed = "off";
    this.magnetLeft = this.slowdownLeft = 0;
    this.dropPendingSkips();
  }

  // The loop

  step(dt: number): void {
    this.prevBallX = this.ballX;
    this.prevBallY = this.ballY;
    for (const bar of this.bars) {
      bar.prevX = bar.x;
      bar.prevY = bar.y;
    }
    switch (this.state) {
      case "play":
        this.play(dt);
        break;
      case "countdown":
        this.countdown = Math.max(0, this.countdown - dt);
        if (this.countdown <= 0) this.state = "play";
        break;
      case "dead":
        this.velY += 900 * dt;
        this.ballY += this.velY * dt;
        if (this.downClock !== null) this.goOnWithoutBall(dt);
        break;
    }
  }

  private play(dt: number): void {
    this.elapsed += dt;
    this.hurdleTime += dt;
    if (this.matchMode && this.playMatch(this.matchMode, dt)) return;
    if (this.mapLevel?.boss) this.updateSawWaves(dt);
    if (this.matchMode || this.mapLevel?.boss) this.updateAttacks(dt);

    if (this.doubleSpeed === "manual" && !this.belowTopQuarter) this.doubleSpeed = "off";
    if (this.mapLevel && !this.belowTopQuarter) this.feats.wentHigh = true;

    this.riseSpeed = this.currentRise();
    this.rise(dt);
    if (this.awayLeft > 0) {
      this.awayLeft = Math.max(0, this.awayLeft - dt);
      this.ensureBars();
      if (this.awayLeft <= 0) this.comeBack();
      return;
    }

    if (this.mapLevel || !this.plan.isEmpty) {
      this.updateHurdles(dt);
      if (this.burned) {
        this.burned = false;
        const at = { x: this.ballX, y: this.ballY + BALL_R };
        this.kill(false);
        // Not when Practice's Auto Burst saved it.
        if (this.state !== "play" || this.awayLeft > 0) this.host.effect?.({ type: "flames", ...at });
        return;
      }
    }
    this.steer(dt);
    if (!this.fall(dt) || this.state !== "play") return;

    this.magnetLeft = Math.max(0, this.magnetLeft - dt);
    this.slowdownLeft = Math.max(0, this.slowdownLeft - dt);
    this.slowdownWait = Math.max(0, this.slowdownWait - dt);
    this.shieldLeft = Math.max(0, this.shieldLeft - dt);
    this.updateDrop(dt);

    this.scoreBarsAbove();
    if (this.onBar) this.bankSkips();
    this.collectRings();
    this.collectGifts();
    this.pullRings();

    if (this.ballY + BALL_R >= this.sawTop) {
      if (this.shieldLeft <= 0) return this.kill(true);
      // The saw would have ended it: the ball is thrown up instead.
      this.breakShield();
      this.leaveBar();
      this.ballY = this.sawTop - BALL_R - 1;
      this.velY = -LIVES.shieldBounce;
    }
    if (this.ballY - BALL_R <= TOP_LINE) {
      if (this.shieldLeft <= 0) return this.kill(false);
      this.dropThroughTop();
    }
    this.ensureBars();
  }

  /** True when the run ended here. */
  private playMatch(mode: MatchMode, dt: number): boolean {
    const { timeLimit, target } = MODE[mode];
    if (timeLimit && this.elapsed >= timeLimit) {
      this.elapsed = timeLimit;
      this.endMatch();
      return true;
    }
    if (target && this.progress >= target) {
      this.endMatch(true);
      return true;
    }
    if (mode === "suddenDeath" && Math.floor(this.elapsed / 10) > this.speedUps) {
      this.speedUps++;
      this.popup("Faster!", 26, "danger", this.field.width / 2, this.field.height * 0.4);
    }
    if (mode === "lowGround") {
      this.highTime = this.ballY < this.field.height * LOW_GROUND_ZONE ? this.highTime + dt : 0;
      if (this.highTime >= LOW_GROUND_LIMIT) {
        this.highTime = 0;
        this.kill(false);
        return true;
      }
    }
    return false;
  }
  /** Low Ground: seconds left before staying high ends the run; null while low. */
  get highWarning(): number | null {
    return this.highTime > 0 ? LOW_GROUND_LIMIT - this.highTime : null;
  }

  private currentRise(): number {
    let base = Math.min(400, 70 + this.startSpeed + this.elapsed * 1.8);
    const l = this.mapLevel;
    if (l) base = Math.min(l.maxSpeed, l.startSpeed + this.elapsed * l.speedRamp);
    if (this.isGentle) base *= 0.8;
    // A little slower while a new kind of bar starts.
    if (!this.plan.isEmpty && !this.matchMode) base = Math.max(70, base - this.plan.easedSteps(this.level) * SPEED_PER_LEVEL);
    let speed = this.slowdownLeft > 0 ? Math.max(Math.min(70, base), base - 5 * SPEED_PER_LEVEL) : base;
    if (this.doubleSpeedActive) speed *= 2;
    if (this.matchMode) speed *= riseFactor(this.matchMode, this.elapsed);
    return this.spikeLeft > 0 ? speed * ATTACK.speedFactor : speed;
  }

  private rise(dt: number): void {
    for (const bar of this.bars) bar.y -= this.riseSpeed * dt;
    this.nextBarY -= this.riseSpeed * dt;
  }

  private updateHurdles(dt: number): void {
    // Off the hot bar the ball cools in a moment. Only its look: the bar's own time starts again at once.
    this.heat = Math.max(0, this.heat - dt / 0.35);
    const broken: Bar[] = [];
    for (const bar of this.bars) {
      const ridden = this.onBar === bar;
      if (bar.kind !== "plain" && !this.met.has(bar.kind) && bar.y < this.field.height) {
        this.met.add(bar.kind);
        this.host.metBar?.(bar.kind);
      }
      if (bar.kind === "hot") this.updateHot(bar, ridden, dt);
      if (bar.hurdle === "moving") {
        const x = bar.baseX + bar.amp * Math.sin(this.hurdleTime * 1.6 + bar.phase);
        if (ridden) {
          this.ballX += x - bar.x;
          this.slideX += x - bar.x;
        }
        bar.x = x;
      } else if (bar.hurdle === "blinking" && bar.isGhost) {
        if (bar.touchedAt === null && !this.onBar && this.ballX > bar.x - 2 && this.ballX < bar.x + bar.w + 2
          && this.ballY + BALL_R >= bar.y && this.ballY - BALL_R <= bar.y + BAR_H) this.passGhost(bar);
      } else if (bar.hurdle === "blinking") {
        // Solid for 1.6 s, then gone for 0.8 s.
        bar.solid = this.blinkBeat(bar) < 1.6;
        if (!bar.solid && ridden) this.rollOff();
      } else if (bar.hurdle === "crumbling" && bar.crumbleLeft !== null) {
        bar.crumbleLeft -= dt;
        if (Math.random() < 14 * dt) this.host.effect?.({ type: "rocks", bar, count: 1, breaking: false });
        if (bar.crumbleLeft <= 0) broken.push(bar);
      }
    }
    for (const bar of broken) {
      if (this.onBar === bar) this.rollOff();
      this.host.effect?.({ type: "rocks", bar, count: Math.max(8, Math.floor(bar.w / 9)), breaking: true });
      this.remove(bar);
    }
  }
  private blinkBeat(bar: Bar): number {
    return (this.hurdleTime + (bar.phase / (2 * Math.PI)) * 2.4) % 2.4;
  }
  /** How clearly a blinking bar shows, with a blink before it comes back. */
  blinkAlpha(bar: Bar): number {
    return bar.solid ? 1 : this.blinkBeat(bar) > 2.1 ? 0.45 : 0.18;
  }

  private updateHot(bar: Bar, ridden: boolean, dt: number): void {
    if (!ridden) {
      bar.hotLeft = null;
      return;
    }
    bar.hotLeft = (bar.hotLeft ?? this.hotTime) - dt;
    this.heat = this.wear(bar);
    if (bar.hotLeft > 0) return;
    if (this.shieldLeft > 0) {
      // The Shield takes the burn, and the bar starts heating again.
      this.breakShield();
      bar.hotLeft = null;
      this.heat = 0;
    } else this.burned = true;
  }

  /** Going through a ghost counts like a landing. */
  private passGhost(bar: Bar): void {
    bar.touchedAt = this.hurdleTime;
    if (bar.kind !== "plain") this.lastTouch = { kind: bar.kind, at: this.elapsed };
    if (this.mapLevel) this.feats.landings.blinking = (this.feats.landings.blinking ?? 0) + 1;
  }

  private steer(dt: number): void {
    const riding = this.onBar;
    if (riding && riding.kind !== "plain") this.lastTouch = { kind: riding.kind, at: this.elapsed };
    // In a match these end with the bar: everyone has the same handling, whichever app they play on.
    const lasting = (on: boolean, left: number, time: number): number => (on ? (this.matchMode ? 0 : time) : Math.max(0, left - dt));
    const onIce = riding?.hurdle === "icy";
    const onGoo = riding?.hurdle === "sticky";
    const onHot = riding?.kind === "hot";
    this.iceLeft = lasting(onIce, this.iceLeft, HANDLING.effectTime(this.ramp("ice")));
    this.stickyLeft = lasting(onGoo, this.stickyLeft, HANDLING.effectTime(this.ramp("sticky")));
    this.boostLeft = lasting(onHot, this.boostLeft, HANDLING.hotBoostTime(this.ramp("hot")));
    let speed = MOVE_SPEED;
    if (onGoo || this.stickyLeft > 0) speed *= 0.5;
    if (this.boostLeft > 0 && !onHot) speed *= HANDLING.hotBoost;

    let target = 0;
    if (this.move === "left") target = -speed;
    else if (this.move === "right") target = speed;
    else if (this.move === "slide") target = clamp((this.slideX - this.ballX) / dt, -speed, speed);

    if (onIce || this.iceLeft > 0) {
      if (this.move === "none") this.velX *= Math.max(0, 1 - HANDLING.iceFriction * dt);
      else this.velX += clamp(target - this.velX, -HANDLING.iceAnswer * dt, HANDLING.iceAnswer * dt);
    } else this.velX = target;
    this.ballX += this.velX * dt;
    if (riding?.hurdle === "conveyor") this.ballX += riding.direction * HANDLING.conveyorPush * dt;
    this.flyOffJelly(dt);

    const inside = clamp(this.ballX, this.minX, this.maxX);
    if (inside !== this.ballX) this.velX = 0;
    this.ballX = inside;
  }

  /** False when the ball hit a saw bar: nothing more happens in this step. */
  private fall(dt: number): boolean {
    const riding = this.onBar;
    if (riding) {
      this.ballY = riding.y - BALL_R;
      if (!this.bars.includes(riding)) this.leaveBar();
      else if (this.ballX < riding.x - 1 || this.ballX > riding.x + riding.w + 1) this.rollOff();
      return true;
    }
    const before = this.ballY + BALL_R;
    this.velY = Math.min(MAX_FALL, this.velY + GRAVITY * dt);
    this.ballY += this.velY * dt;
    const now = this.ballY + BALL_R;
    if (this.hitSaw(before)) return false;
    const landed = this.land(dt, before);
    // Bars fallen through count first, then the landing banks them.
    if (this.velY >= 0) {
      for (const bar of this.bars) if (!bar.scored && bar !== landed && before <= bar.y + 4 && now > bar.y) this.skip(bar);
    }
    if (landed) this.commitLanding(landed);
    return true;
  }

  private leaveBar(): void {
    this.startedLow = this.inLowerHalf;
    this.onBar = null;
  }
  private rollOff(): void {
    this.leaveBar();
    this.velY = 40;
  }

  private land(dt: number, before: number): Bar | null {
    // After a throw the ball can come down on a bar that rises faster than it does.
    if (this.velY < 0 && (!this.jellyFlight || this.velY + this.jellyFlight.rise < 0)) return null;
    const now = this.ballY + BALL_R;
    const bar = this.bars.find((b) => {
      if (!b.solid || b.passed || b.kind === "saw" || b.y >= this.sawTop) return false;
      if (this.ballX <= b.x - 2 || this.ballX >= b.x + b.w + 2) return false;
      // From where the bar was a step ago: a fast one could pass the ball between two steps.
      const over = this.ballX > b.x - 1 && this.ballX < b.x + b.w + 1;
      return before <= b.y + (over ? this.riseSpeed * dt + 4 : 4) && now >= b.y && now <= b.y + 24;
    });
    if (!bar) return null;
    this.ballY = bar.y - BALL_R;
    if (bar.hurdle === "bouncy") {
      bar.touchedAt = this.hurdleTime;
      if (this.matchMode) this.velY = -HANDLING.bounceSpeed;
      else this.throwOff(bar);
      if (bar.kind !== "plain") this.lastTouch = { kind: bar.kind, at: this.elapsed };
      this.startedLow = this.inLowerHalf;
      return bar;
    }
    this.velY = 0;
    if (bar.hurdle === "crumbling") bar.crumbleLeft ??= this.crumbleTime;
    this.onBar = bar;
    return bar;
  }

  /** Always as high above the bar, however fast the bars rise. */
  private throwOff(bar: Bar): void {
    let kind = bar.jelly;
    let up = HANDLING.bounceSpeed * (kind === "onto" ? JELLY_LIFT : 1);
    // The most that keeps the ball off the top line.
    const free = this.ballY - BALL_R - TOP_LINE - 12;
    const most = Math.max(100, Math.sqrt(2 * GRAVITY * Math.max(0, free)) - this.riseSpeed);
    if (up > most) {
      kind = "up";
      up = Math.min(HANDLING.bounceSpeed, most);
    }
    this.jellyFlight = { up, side: kind === "up" ? 0 : bar.jellySide * up * JELLY_SLOPE, rise: this.riseSpeed };
    this.velY = -up - this.riseSpeed;
  }
  /** A throw ends when the ball is back at the height it was thrown from, or on something. */
  private flyOffJelly(dt: number): void {
    const flight = this.jellyFlight;
    if (!flight) return;
    if (this.onBar || this.velY + flight.rise >= flight.up) {
      this.jellyFlight = null;
      return;
    }
    // The bars changed speed: the throw keeps its height above them.
    this.velY -= this.riseSpeed - flight.rise;
    flight.rise = this.riseSpeed;
    this.ballX += flight.side * dt;
    this.slideX = clamp(this.slideX + flight.side * dt, this.minX, this.maxX);
  }

  /** Falling onto a saw bar's blades ends the run. Its sides and underside are harmless. */
  private hitSaw(before: number): boolean {
    if (this.velY < 0) return false;
    const saw = this.bars.find((b) => b.kind === "saw" && b.y < this.sawTop && this.ballX > b.x && this.ballX < b.x + b.w
      && before <= b.y + BAR_H && this.ballY + BALL_R >= b.y - SAW_BARS.teeth);
    if (!saw) return false;
    this.ballY = saw.y - SAW_BARS.teeth - BALL_R;
    if (this.shieldLeft > 0) {
      this.breakShield();
      this.velY = -LIVES.shieldBounce;
      return true;
    }
    this.lastTouch = { kind: "saw", at: this.elapsed };
    this.kill(false);
    return true;
  }

  // Score

  private commitLanding(bar: Bar): void {
    if (this.mapLevel) {
      if (this.skipStreak > 1) {
        this.feats.combos.push(this.skipStreak);
        if (this.startedLow) this.feats.lowCombos.push(this.skipStreak);
      }
      if (bar.hurdle && !this.landedBars.has(bar.id)) {
        this.landedBars.add(bar.id);
        this.feats.landings[bar.hurdle] = (this.feats.landings[bar.hurdle] ?? 0) + 1;
      }
    }
    if (bar.isFinish) return this.completeLevel();
    this.bankSkips();
    if (this.skipStreak > 1) {
      // Green when it paid double.
      this.popup(`${this.skipStreak}x Combo`, 22 + Math.min(this.skipStreak, 6), this.startedLow ? "good" : "ink", this.ballX, bar.y - HOVER);
    }
    this.skipStreak = 0;
    if (!bar.scored) {
      this.markCleared(bar);
      this.score += this.points(this.inLowerHalf ? LAND_POINTS * 2 : LAND_POINTS);
    }
  }

  private bankSkips(): void {
    this.score += this.pendingSkip;
    this.pendingSkip = 0;
  }
  private dropPendingSkips(): void {
    this.pendingSkip = this.skipStreak = 0;
  }

  private scoreBarsAbove(): void {
    for (const bar of this.bars) if (!bar.scored && bar.y + BAR_H < this.ballY - BALL_R) this.skip(bar);
  }
  /** Paid only once the ball has landed safely. */
  private skip(bar: Bar): void {
    this.markCleared(bar);
    if (this.mapLevel && !this.skippedBars.has(bar.id)) {
      this.skippedBars.add(bar.id);
      this.ringsSkipped += bar.rings.length;
    }
    const base = SKIP_POINTS[Math.min(this.skipStreak, SKIP_POINTS.length - 1)];
    this.skipStreak++;
    this.pendingSkip += this.points(base * (this.startedLow ? 2 : 1));
  }

  private markCleared(bar: Bar): void {
    const before = this.level;
    bar.scored = true;
    this.barsCleared++;
    if (bar.index !== null && bar.index >= 0) this.barsPassed = Math.max(this.barsPassed, bar.index + 1);
    // A sure magnet at levels 3, 5, 7…
    if (!this.mapLevel && this.level > before && (this.level - 1) % 2 === 0) this.addLevelMagnet();
  }
  private addLevelMagnet(): void {
    // The apps can show two gifts on one bar; here the magnet only takes the place of a gem.
    const bar = this.lowest((b) => b.kind !== "saw" && (!b.gift || b.gift.kind === "gem" || b.gift.kind === "magnet"));
    if (!bar) return;
    for (const other of this.bars) if (other.gift?.kind === "magnet") other.gift = null;
    this.setGift(bar, "magnet");
    bar.sweepable = bar.rings.length >= SWEEP_MIN;
  }

  // Pickups

  private near(x: number, y: number, reach: number): boolean {
    return (this.ballX - x) ** 2 + (this.ballY - y) ** 2 <= reach ** 2;
  }

  private collectRings(): void {
    for (const bar of this.bars) {
      const y = bar.y - HOVER;
      for (const ring of bar.rings.filter((r) => this.near(bar.x + r, y, BALL_R + RING_R + 4))) {
        bar.rings.splice(bar.rings.indexOf(ring), 1);
        // A ring on a skipped bar picked up later counts in full, not half.
        if (this.skippedBars.has(bar.id)) this.ringsSkipped = Math.max(0, this.ringsSkipped - 1);
        this.score += this.points(RING_POINTS);
        this.addRing();
        this.host.effect?.({ type: "ring", x: bar.x + ring, y });
        if (bar.sweepable && !bar.rings.length) {
          bar.sweepable = false;
          this.score += this.points(SWEEP_POINTS);
          this.feats.fullBars++;
        }
      }
    }
  }
  private addRing(): void {
    this.rings++;
    this.burstCharge = Math.min(this.burstCost, this.burstCharge + 1);
    this.host.sound?.("pickup");
  }

  /** With a magnet, every bar above the ball gives up its rings. They pay no points. */
  private pullRings(): void {
    if (this.magnetLeft <= 0) return;
    for (const bar of this.bars) {
      if (bar.y <= 0 || bar.y + BAR_H >= this.ballY - BALL_R || !bar.rings.length) continue;
      if (this.skippedBars.has(bar.id)) this.ringsSkipped = Math.max(0, this.ringsSkipped - bar.rings.length);
      bar.rings.forEach((ring, i) => {
        this.addRing();
        this.host.effect?.({ type: "pull", x: bar.x + ring, y: bar.y - HOVER, delay: i * 0.045 });
      });
      bar.rings = [];
      bar.sweepable = false;
    }
  }

  /** Where a gift floats above its bar. */
  static giftHover(bar: Bar): number {
    return bar.gift?.kind === "slowdown" ? (bar.rings.length ? 48 : 18) : HOVER;
  }
  private collectGifts(): void {
    const reach: Record<GiftKind, number> = { gem: 15, magnet: 15, slowdown: 44, life: LIVES.lifeSize / 2 + 4, shield: LIVES.shieldSize / 2 + 4 };
    for (const bar of this.bars) {
      const gift = bar.gift;
      if (!gift) continue;
      const x = bar.x + gift.x;
      const y = bar.y - GameEngine.giftHover(bar);
      // Riding its bar is enough for a Slowdown.
      if (!this.near(x, y, BALL_R + reach[gift.kind]) && !(gift.kind === "slowdown" && this.onBar === bar)) continue;
      bar.gift = null;
      this.host.sound?.("pickup");
      this.host.effect?.({ type: "gift", kind: gift.kind, x, y });
      this.take(gift.kind, y);
    }
  }
  private take(kind: GiftKind, y: number): void {
    const say = (text: string): void => this.popup(text, 22, "good", this.ballX, y);
    switch (kind) {
      case "gem":
        if (this.practice) this.practiceGems++;
        else {
          this.gemsFound++;
          this.host.gems?.(1);
        }
        break;
      case "magnet":
        this.magnetLeft = MAGNET_TIME;
        this.host.assist?.("magnet", MAGNET_TIME / 2);
        break;
      case "slowdown":
        this.slowdownLeft = SLOWDOWN_TIME;
        this.host.assist?.("slowdown", SLOWDOWN_TIME / 2);
        break;
      case "life":
        if (this.lives < LIVES.most) {
          this.lives++;
          say("+1 life");
        } else {
          this.score += LIVES.fullPoints;
          say(`+${LIVES.fullPoints}`);
        }
        break;
      case "shield":
        this.shieldLeft = LIVES.shieldSeconds;
        say("Shield!");
    }
  }

  // Shield and lives

  private breakShield(): void {
    this.shieldLeft = 0;
    this.drop = null;
    this.host.effect?.({ type: "shieldBreak", x: this.ballX, y: this.ballY });
  }

  /** The top line would have ended it: the ball falls through its bar, and any right under it. */
  private dropThroughTop(): void {
    this.breakShield();
    this.leaveBar();
    this.ballY = TOP_LINE + BALL_R + 1;
    this.velY = 40;
    for (const bar of this.bars) {
      if (bar.y >= this.ballY + BALL_R + BAR_GAP * 0.75) continue;
      bar.passed = bar.scored = true; // no points for it
    }
    this.clearSaw(this.ballY, SAW_BARS.dropGaps);
  }

  private loseLife(): void {
    this.lives--;
    this.awayLeft = LIVES.awaySeconds;
    this.onBar = null;
    this.velX = this.velY = 0;
    this.endPickups();
    this.host.effect?.({ type: "crash", x: this.ballX, y: this.ballY, final: false });
    this.host.sound?.("lifeLost");
    this.popup(this.lives === 1 ? "Last life" : `${this.lives} lives left`, 28, "danger", this.field.width / 2, this.field.height * 0.42);
  }
  private comeBack(): void {
    this.shieldLeft = LIVES.returnShield;
    this.placeOnRescueBar();
    this.drop = { time: 0, height: this.ballY + LIVES.bubbleSize };
  }
  private updateDrop(dt: number): void {
    if (!this.drop) return;
    this.drop.time += dt;
    if (this.drop.time >= LIVES.dropFall + LIVES.dropHop) this.drop = null;
  }

  // Burst

  burst(auto = false): boolean {
    if (this.state !== "play" || this.awayLeft > 0 || !this.hasBurst || this.burstCharge < this.burstCost) return false;
    this.drop = null;
    this.burstCharge = 0;
    this.burstUses = Math.min(this.burstUses + 1, BURST_COSTS.length - 1);
    if (this.practice?.burstAlwaysFull) this.burstCharge = this.burstCost;
    this.dropPendingSkips();
    this.move = "none";
    const points = this.points(this.bars.length * LAND_POINTS * 2);
    this.score += points;
    this.host.effect?.({ type: "burst", x: this.ballX, y: this.ballY, bars: this.bars, points, auto });
    this.host.sound?.("burst");
    this.bars = [];

    const y = this.field.height - SEAT;
    const w = 160;
    const x = clamp(this.ballX - w / 2, MARGIN, this.field.width - MARGIN - w);
    const seat = this.addBar({ x, y, w, rolls: NO_ROLLS });
    this.onBar = seat;
    this.placeBall(clamp(this.ballX, x, x + w), y - BALL_R);
    this.nextBarY = y + BAR_GAP;
    this.commitLanding(seat);
    this.ensureBars();
    if (this.matchMode) this.host.burst?.();
    return true;
  }

  // The end of a run

  private kill(atBottom: boolean): void {
    if (this.state !== "play") return;
    if (this.practice?.autoBurst && this.burst(true)) return;
    if (this.lives > 1) return this.loseLife();
    if (this.hasLives) this.lives = 0;
    this.diedAtBottom = atBottom;
    this.deathBar = this.lastTouch && this.elapsed - this.lastTouch.at < 2.5 ? this.lastTouch.kind : null;
    this.deaths++;
    this.stop();
    this.host.effect?.({ type: "crash", x: this.ballX, y: this.ballY, final: true });
    this.host.sound?.(atBottom ? "deathBottom" : "death");
    this.host.died?.();
  }
  private stop(): void {
    this.state = "dead";
    this.onBar = null;
    this.move = "none";
    this.endPickups();
    this.clearAttacks();
    if (this.matchMode) this.downClock = this.elapsed;
  }

  private completeLevel(): void {
    this.state = "cleared";
    this.move = "none";
    this.bankSkips();
    this.endPickups();
    this.clearAttacks();
    this.host.effect?.({ type: "finish", x: this.ballX, y: this.ballY });
    this.host.cleared?.();
  }

  /** A match is over for this player without a crash: time is up, someone won the race, or nobody else is left. */
  endMatch(finished = false): void {
    if (this.state !== "play" && this.state !== "countdown") return;
    this.finished = finished;
    this.stop();
    this.velY = 0;
    this.host.died?.();
  }

  /** Tag Team: the partner's rings brought this player back. */
  revive(): void {
    if (this.state !== "dead" || this.downClock === null) return;
    this.elapsed = this.downClock;
    this.downClock = null;
    this.highTime = 0;
    this.comeBackOnRescueBar();
  }
  /** Out or down: the bars rise at the pace everyone shares. */
  private goOnWithoutBall(dt: number): void {
    this.downClock! += dt;
    this.riseSpeed = Math.min(400, 70 + this.downClock! * 1.8) * riseFactor(this.matchMode!, this.downClock!);
    this.rise(dt);
    this.ensureBars();
  }

  // Attacks, and the bosses' saw

  receiveAttack(attack: Attack): void {
    if (!this.matchMode || (this.state !== "play" && this.state !== "countdown")) return;
    this.incomingAttack = attack;
    this.attackWarning = ATTACK.warning;
  }
  noteAttackSent(attack: Attack, name: string): void {
    this.say(`${ATTACK_TITLE[attack]} → ${name}!`, "good");
  }
  /** Words in the middle of the screen. */
  say(text: string, tone: Tone): void {
    this.popup(text, 22, tone, this.field.width / 2, this.field.height * 0.38);
  }
  receiveAssist(kind: "magnet" | "slowdown", seconds: number, name: string): void {
    if (this.state !== "play" && this.state !== "countdown") return;
    if (kind === "magnet") this.magnetLeft = Math.max(this.magnetLeft, seconds);
    else this.slowdownLeft = Math.max(this.slowdownLeft, seconds);
    this.say(`${kind === "magnet" ? "Magnet" : "Slowdown"} from ${name}!`, "good");
  }

  private clearAttacks(): void {
    this.incomingAttack = null;
    this.attackWarning = this.spikeLeft = this.sawCreepLeft = this.sawRaise = 0;
  }
  private updateAttacks(dt: number): void {
    if (this.incomingAttack) {
      this.attackWarning -= dt;
      if (this.attackWarning <= 0) {
        this.applyAttack(this.incomingAttack);
        this.incomingAttack = null;
      }
    }
    this.spikeLeft = Math.max(0, this.spikeLeft - dt);
    this.sawCreepLeft = Math.max(0, this.sawCreepLeft - dt);
    // The saw eases up and back down.
    const target = this.sawCreepLeft > 0 ? ATTACK.sawRise : 0;
    const step = dt * ATTACK.sawRise * 2;
    this.sawRaise += clamp(target - this.sawRaise, -step, step);
  }
  private applyAttack(attack: Attack): void {
    if (attack === "speedSpike") this.spikeLeft = ATTACK.duration;
    else if (attack === "sawCreep") this.sawCreepLeft = ATTACK.duration;
    else {
      const below = this.bars.filter((b) => b.y > this.ballY && b.rings.length).sort((a, b) => a.y - b.y);
      for (const bar of below.slice(0, ATTACK.coldBars)) {
        bar.rings = [];
        bar.sweepable = false;
      }
    }
  }
  private updateSawWaves(dt: number): void {
    this.sawWaveWait -= dt;
    if (this.sawWaveWait > 0) return;
    this.sawWaveWait = SAW_WAVE;
    this.sawCreepLeft = ATTACK.duration;
    this.popup("Saw rising!", 20, "danger", this.field.width / 2, this.field.height * 0.3);
  }

  // The course

  private placeBall(x: number, y: number): void {
    this.ballX = this.prevBallX = this.slideX = x;
    this.ballY = this.prevBallY = y;
    this.velX = this.velY = 0;
  }

  /** A new bar in the lower part, in the place of the nearest one, so the spacing stays. */
  private placeOnRescueBar(): void {
    const target = this.field.height * 0.72;
    // A finish bar it would replace or sit under comes again after it.
    const finish = this.bars.find((b) => b.isFinish);
    if (finish && finish.y <= target + BAR_GAP) {
      this.remove(finish);
      this.finishSpawned = false;
    }
    let y = target;
    const away = (b: Bar): number => Math.abs(b.y - target);
    const nearest = this.bars.reduce<Bar | null>((best, b) => (!best || away(b) < away(best) ? b : best), null);
    if (nearest && away(nearest) <= BAR_GAP) {
      y = nearest.y;
      this.remove(nearest);
    }
    // The ball is moved below these, not dropped past them: no points.
    for (const bar of this.bars) if (bar.y < y) bar.scored = true;
    this.clearSaw(y, SAW_BARS.rescueGaps);
    this.onBar = this.addBar({ x: this.field.width / 2 - 100, y, w: 200, scored: true });
    this.iceLeft = this.stickyLeft = this.boostLeft = this.heat = 0;
    this.jellyFlight = null;
    this.placeBall(this.field.width / 2, y - BALL_R);
    // A finish bar taken out can leave the next place higher than the ball, and nothing comes after the finish.
    this.nextBarY = Math.max(this.nextBarY, this.lowest()!.y + BAR_GAP);
    this.ensureBars();
  }

  /** A saw bar this near under the ball can't be steered past in time: it comes back as a plain one. */
  private clearSaw(y: number, gaps: number): void {
    const saw = this.bars.find((b) => b.kind === "saw" && b.y > y && b.y < y + BAR_GAP * gaps);
    if (!saw) return;
    this.remove(saw);
    this.addBar({ x: saw.x, y: saw.y, w: saw.w, ringCount: 0, index: saw.index });
  }

  private remove(bar: Bar): void {
    this.bars = this.bars.filter((b) => b !== bar);
  }
  private lowest(only: (bar: Bar) => boolean = () => true): Bar | null {
    return this.bars.reduce<Bar | null>((low, b) => (only(b) && (!low || b.y > low.y) ? b : low), null);
  }

  private ensureBars(): void {
    while (this.nextBarY < this.field.height + 200) {
      if (this.mapLevel) {
        if (this.finishSpawned) break;
        if (this.nextIndex >= this.mapLevel.goalBars) {
          this.finishSpawned = true;
          this.addBar({ x: 0, y: this.nextBarY, w: this.field.width, ringCount: 0, isFinish: true });
          this.nextBarY += BAR_GAP;
          break;
        }
        this.makeBar(this.nextBarY);
      } else {
        // Matches go by the bar's place in the course, so everyone gets the same bar.
        const hard = this.matchMode ? matchDifficulty(this.nextIndex) : Math.min(1, this.elapsed / 60);
        this.makeBar(this.nextBarY, 110 - hard * 25, 200 - hard * 40);
      }
      this.nextBarY += BAR_GAP + lerp(-6, 10, this.lastGap);
    }
    this.bars = this.bars.filter((b) => b.y >= -80);
    const low = this.lowest();
    if (low) this.nextBarY = Math.max(this.nextBarY, low.y + BAR_GAP);
  }

  /** The course's next bar. Its place is a share of the free width, so every screen gets the same layout. */
  private makeBar(y: number, minW?: number, maxW?: number): Bar {
    const index = this.nextIndex++;
    const rolls = courseRolls(this.seed, index);
    this.lastGap = rolls.gap;
    const { width } = this.field;
    const l = this.mapLevel;
    const above = this.lowest();
    // Under a ghost bar comes a plain one that catches the ball.
    const ghost = above?.isGhost ? above : null;
    const sawHere = !!l && hasSaw(l, index);
    // Plain above and below a saw bar.
    const hurdle = l && !ghost && !sawHere && !hasSaw(l, index - 1) && !hasSaw(l, index + 1) ? pickHurdle(l.hurdles, rolls.hurdle) : null;
    if (hurdle === "side") {
      const w = lerp(width * 0.52, width * 0.66, rolls.width);
      return this.addBar({ x: rolls.side < 0.5 ? 0 : width - w, y, w, rolls, index, hurdle });
    }
    let kind: BarKind = sawHere ? "saw" : "plain";
    if (!this.plan.isEmpty && index % 2 === 1) {
      // Odd bars only, with the share doubled on them, so every special bar has a plain one right under it.
      kind = this.plan.kind(Math.floor(index / BARS_PER_LEVEL) + 1, rolls.hurdle / 2, rolls.pick);
    }
    if (kind === "saw") {
      // A bar with a Life on it is one to land on.
      const saw = this.hasLives && hasLife(this.seed, index) ? null : this.addSawBar(y, rolls, index);
      if (saw) return saw;
      kind = "plain";
    }
    const [narrow, wide] = narrowWidths(this.matchMode ? 0 : this.ramp("narrow"));
    let w = kind === "narrow" ? lerp(narrow, wide, rolls.width) : lerp(minW ?? l?.minBarWidth ?? 100, maxW ?? l?.maxBarWidth ?? 190, rolls.width);
    let x = lerp(MARGIN, Math.max(MARGIN + 1, width - w - MARGIN), rolls.x);
    if (kind === "plain" && above?.kind === "saw") [x, w] = this.underSaw(above, x, w);
    if (ghost) {
      // Under all of it, but for what a ball can steer on the way down.
      w = Math.max(w, ghost.w - 2 * SAW_BARS.steer);
      x = Math.min(Math.max(x, ghost.x + ghost.w - SAW_BARS.steer - w), ghost.x + SAW_BARS.steer);
    }
    return this.addBar({ x, y, w, rolls, index, hurdle: hurdle ?? (kind === "plain" ? null : KIND[kind].hurdle), kind });
  }

  /** From one wall to just inside the far end of the bar above, which is the only way down. Null when that bar isn't plain. */
  private addSawBar(y: number, rolls: BarRolls, index: number): Bar | null {
    const [above, second] = [...this.bars].sort((a, b) => b.y - a.y);
    if (!above || above.kind !== "plain" || above.hurdle || above.isFinish) return null;
    const { width } = this.field;
    const { steer, clearance, sideRoom } = SAW_BARS;
    const end = above.x + above.w;
    let opensRight = Math.min(above.x, width - end) >= sideRoom ? rolls.side >= 0.5 : width - end >= above.x;
    // From the bar before, the ball must reach the bar above or the open side.
    const before = second ? this.drops(second) : [];
    if (before.length) {
      if (opensRight && Math.max(...before) < above.x - steer) opensRight = false;
      if (!opensRight && Math.min(...before) > end + steer) opensRight = true;
    }
    const left = opensRight ? 0 : above.x + clearance;
    const right = opensRight ? end - clearance : width;
    const bar = this.addBar({ x: left, y, w: right - left, ringCount: 0, index, kind: "saw" });
    const edge = opensRight ? end : above.x;
    const reached = before.some((x) => x >= above.x - steer && x <= end + steer);
    const past = reached ? [] : before.filter((x) => (opensRight ? x > end : x < above.x));
    bar.opensRight = opensRight;
    bar.openEdge = edge;
    bar.fallsFrom = past.sort((a, b) => Math.abs(a - edge) - Math.abs(b - edge))[0] ?? edge;
    return bar;
  }
  /** Where a ball can leave a bar: past its ends, unless a wall or blades are there. */
  private drops(bar: Bar): number[] {
    if (bar.kind === "saw") return [bar.openEdge];
    const x = bar.hurdle === "moving" ? bar.baseX : bar.x;
    return [x - 1, x + bar.w + 1].filter((d) => d > this.minX && d < this.maxX);
  }
  /** The bar below a saw bar goes under its open side. */
  private underSaw(saw: Bar, x: number, w: number): [number, number] {
    const { landingInside: inside, landingReach: reach } = SAW_BARS;
    const placed = saw.opensRight
      ? Math.min(Math.max(x, saw.openEdge + reach - w), saw.openEdge - inside)
      : Math.max(Math.min(x, saw.openEdge - reach), saw.openEdge + inside - w);
    const left = Math.max(MARGIN, Math.min(placed, this.field.width - MARGIN - w));
    // A ball that could not reach the bar above falls past it: the bar below comes to meet it.
    if (saw.opensRight) return [left, Math.max(w, saw.fallsFrom - reach - left)];
    const start = Math.min(left, saw.fallsFrom + reach);
    return [start, left + w - start];
  }

  private addBar({ x, y, w, scored = false, ringCount, rolls = NO_ROLLS, index = null, hurdle = null, kind = "plain", isFinish = false }: BarSpec): Bar {
    const bar: Bar = {
      id: this.nextId++, x, y, w, prevX: x, prevY: y, kind, hurdle, index, rings: [], sweepable: false, gift: null, scored, isFinish,
      baseX: x, amp: 0, phase: rolls.side * 2 * Math.PI, direction: rolls.side < 0.5 ? -1 : 1, crumbleLeft: null, hotLeft: null,
      solid: true, isGhost: false, jelly: "up", jellySide: 0, openEdge: 0, fallsFrom: 0, opensRight: true, passed: false, touchedAt: null,
    };
    // Nothing to fetch from a saw bar's blades.
    const bare = scored || kind === "saw";
    const count = ringCount ?? (bare ? 0 : this.rollRings(w, rolls.rings));
    const first = w / 2 - ((count - 1) * RING_SPACING) / 2;
    for (let i = 0; i < count; i++) bar.rings.push(Math.min(w - 8, Math.max(8, first + i * RING_SPACING)));
    const gift = bare ? null : this.rollGift(rolls, index);
    if (gift) this.setGift(bar, gift);
    bar.sweepable = bar.rings.length >= SWEEP_MIN;
    if (hurdle === "moving") {
      bar.amp = clamp((this.field.width - w - 2 * MARGIN) / 2, 0, 64);
      bar.baseX = Math.min(Math.max(x, MARGIN + bar.amp), this.field.width - w - MARGIN - bar.amp);
      bar.x = bar.prevX = bar.baseX + bar.amp * Math.sin(this.hurdleTime * 1.6 + bar.phase);
    } else if (hurdle === "bouncy" && !this.matchMode) {
      this.aimJelly(bar, pickThrow(this.mapLevel ? jellyMapStage(this.mapLevel.number) : jellyStage(this.level), rolls.side));
    } else if (hurdle === "blinking" && !this.matchMode) {
      bar.isGhost = true;
      bar.solid = false;
    }
    this.ringsAppeared += bar.rings.length;
    this.bars.push(bar);
    return bar;
  }

  /** Which side a bouncy bar throws to, by the bar right above it. Straight up when there is no good side. */
  private aimJelly(bar: Bar, wanted: JellyThrow): void {
    const above = this.bars.reduce<Bar | null>((best, b) => (b.y < bar.y && (!best || b.y > best.y) ? b : best), null);
    if (wanted === "up" || !above || above.isFinish) return;
    // A moving bar by the middle of its swing.
    const aboveX = above.amp > 0 ? above.baseX : above.x;
    const middle = bar.x + bar.w / 2;
    const under = (x: number): boolean => x > aboveX && x < aboveX + above.w;
    if (wanted === "onto" && above.solid && above.kind !== "saw") {
      const up = HANDLING.bounceSpeed * JELLY_LIFT;
      // Where the ball is when it comes down to the bar above.
      const time = (up + Math.sqrt(Math.max(0, up * up - 2 * GRAVITY * (bar.y - above.y)))) / GRAVITY;
      const reach = up * JELLY_SLOPE * time;
      bar.jelly = "onto";
      bar.jellySide = [-1, 1].find((side) => under(middle + side * reach)) ?? (aboveX + above.w / 2 < middle ? -1 : 1);
      return;
    }
    // Room for the ball between the bar and the wall, and nothing over it.
    const room = 3 * BALL_R;
    const sides = [
      { side: -1, free: bar.x, x: bar.x - room },
      { side: 1, free: this.field.width - bar.x - bar.w, x: bar.x + bar.w + room },
    ].filter((s) => s.free >= room && !under(s.x)).sort((a, b) => b.free - a.free);
    if (!sides.length) return;
    bar.jelly = "aside";
    bar.jellySide = sides[0].side;
  }

  private rollRings(w: number, roll: number): number {
    const most = w >= 120 ? 4 : 3;
    if (this.practice?.manyRings) return most;
    return roll < 0.1 ? 0 : roll < 0.32 ? 1 : roll < 0.6 ? 2 : roll < 0.82 ? 3 : most;
  }

  /** At most one on a bar, checked in this order. */
  private rollGift(rolls: BarRolls, index: number | null): GiftKind | null {
    const p = this.practice;
    const l = this.mapLevel;
    const onScreen = (kind: GiftKind): boolean => this.bars.some((b) => b.gift?.kind === kind);
    const comes = (often: boolean | undefined, chance: number, roll: number): boolean => roll < (often ? OFTEN : chance);

    if (index !== null && (this.hasLives || p)) {
      if (this.hasLives && hasLife(this.seed, index)) return "life";
      if (p?.shieldOften ? index % 2 === 0 && this.shieldLeft <= 0 && !onScreen("shield") && rolls.pick < OFTEN : hasShield(this.seed, index)) return "shield";
    }
    if ((p?.magnetOften || (l ? l.magnets : this.level >= 5)) && this.magnetLeft <= 0 && !onScreen("magnet") && comes(p?.magnetOften, 0.1, rolls.magnet)) return "magnet";
    if ((p?.slowdownOften || (l ? l.slowdowns : this.level >= 10)) && this.slowdownLeft <= 0 && !onScreen("slowdown")
      && (p?.slowdownOften || this.slowdownWait <= 0) && comes(p?.slowdownOften, 0.1, rolls.slowdown)) {
      this.slowdownWait = SLOWDOWN_WAIT;
      return "slowdown";
    }
    if (!this.matchMode && (!l || l.gems) && !onScreen("gem") && comes(p?.gemsOften, 0.05, rolls.gem)) return "gem";
    return null;
  }

  private setGift(bar: Bar, kind: GiftKind): void {
    const x = giftSlot(bar.w, bar.rings);
    bar.gift = { kind, x };
    // A Slowdown floats above the rings.
    if (kind !== "slowdown") bar.rings = bar.rings.filter((ring) => Math.abs(ring - x) >= GIFT_COVERS);
  }

  private popup(text: string, size: number, tone: Tone, x: number, y: number): void {
    this.host.effect?.({ type: "popup", text, size, tone, x, y });
  }
}

/** The place on a bar farthest from its rings. */
export function giftSlot(w: number, rings: number[]): number {
  if (!rings.length) return w / 2;
  const min = Math.max(12, w * 0.14);
  const max = Math.max(min + 1, w - min);
  const gap = (x: number): number => Math.min(...rings.map((ring) => Math.abs(ring - x)));
  const sorted = [...rings].sort((a, b) => a - b);
  const slots = [
    min, max, w / 2,
    ...sorted.slice(1).map((ring, i) => (ring + sorted[i]) / 2),
    sorted[0] - GIFT_CLEARANCE, sorted[sorted.length - 1] + GIFT_CLEARANCE,
  ].map((x) => clamp(x, min, max));
  const best = slots.reduce((a, b) => (gap(b) > gap(a) ? b : a));
  if (gap(best) >= GIFT_CLEARANCE) return best;
  return gap(min) >= gap(max) ? min : max;
}
