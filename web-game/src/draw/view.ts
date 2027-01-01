/* Draws a run on a canvas: the room, the bars, the balls and everything that flies about. */
import { GameEngine } from "../engine/engine";
import type { Match } from "../engine/match";
import { BALL_R, type Bar, BAR_H, type Effect, type Field, type GiftKind, HOVER, type Tone } from "../engine/types";
import { LIVES } from "../rules/lives";
import { drawBar } from "./bars";
import { drawFinish, drawZone, FONT } from "./scene";
import { type Ctx, disc, drawBall, drawBubble, drawGift, drawRing, drawSaw, GIFT_SIZE, roundRect } from "./shapes";

const TAU = Math.PI * 2;
const INK = "#1a1a1c";
const PAPER = "#f5f5f0";
const RING = 16;
const BALL = "#ff8c1f";
const TONE: Record<Tone, string> = { ink: INK, good: "#2e9e52", danger: "#c72e2e" };
const GOLD = ["#ffd62e", "#ff9f1a", "#fff3b0"];

export type Backdrop = { zone: number } | { room: "gear-works" | "factory-hall" | "pipe-room" | "steel-panels" | "vault" };
export const ROOMS = ["gear-works", "factory-hall", "pipe-room", "steel-panels", "vault"] as const;

/** Something that flies for a moment. `t` starts below zero to wait. */
interface Bit {
  t: number;
  life: number;
  /** `t` runs from 0 to 1 here. */
  draw(c: Ctx, t: number): void;
}
interface Popup {
  text: string;
  size: number;
  fill: string;
  stroke: string;
  x: number;
  y: number;
  t: number;
  big: boolean;
}

const easeOut = (t: number): number => 1 - (1 - t) ** 2;
const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const between = (a: number, b: number): number => a + Math.random() * (b - a);

export const reducedMotion = (): boolean => matchMedia("(prefers-reduced-motion: reduce)").matches;

export class RunView {
  private readonly c: Ctx;
  private bits: Bit[] = [];
  private popups: Popup[] = [];
  private shake = 0;
  private flash = 0;
  private flashColor = "";
  private time = 0;
  private ball = { x: 0, y: 0 };
  private still = reducedMotion();
  private backdropImage: HTMLCanvasElement | null = null;
  private room: HTMLImageElement | null = null;
  private scale = 0;

  constructor(private readonly canvas: HTMLCanvasElement, private readonly field: Field, private readonly backdrop: Backdrop) {
    this.c = canvas.getContext("2d")!;
    if ("room" in backdrop) {
      this.room = new Image();
      this.room.onload = () => (this.backdropImage = null);
      this.room.src = `/rooms/${backdrop.room}.svg`;
    }
    this.resize();
  }

  /** As sharp as the screen, up to three pixels a point. */
  resize(): void {
    const shown = this.canvas.getBoundingClientRect().width / this.field.width || 1;
    const scale = Math.min(3, Math.max(1, shown * devicePixelRatio));
    const [w, h] = [Math.round(this.field.width * scale), Math.round(this.field.height * scale)];
    if (this.scale === scale && this.canvas.width === w && this.canvas.height === h) return;
    this.scale = scale;
    this.canvas.width = w;
    this.canvas.height = h;
    this.backdropImage = null;
  }

  add(effect: Effect): void {
    const { width, height } = this.field;
    switch (effect.type) {
      case "popup":
        this.popups.push({ text: effect.text, size: effect.size, fill: TONE[effect.tone], stroke: "#ffffff", x: effect.x, y: effect.y, t: 0, big: false });
        break;
      case "burst":
        for (const bar of effect.bars) if (bar.y < height + 20) {
          this.shatter(bar, effect.x, effect.y, GOLD);
          this.scatterRings(bar, effect.x, effect.y);
        }
        this.wave(effect.x, effect.y, "#ffd62e", 16);
        this.wave(effect.x, effect.y, "#ff8c1f", 8, 0.09);
        this.rays(effect.x, effect.y);
        this.big(effect.auto ? "AUTO BURST!" : "BURST!", effect.auto ? 40 : 50, height * 0.42, "#ffd62e", "#8c3d00");
        this.big(`+${effect.points.toLocaleString("en-US")}`, 26, height * 0.42 + 44, INK, "#ffffff");
        this.jolt(16, 1, "#ffd62e");
        break;
      case "crash":
        this.sparks(effect.x, effect.y, 22, [BALL, "#ffb05c", "#c72e2e"], 190);
        this.wave(effect.x, effect.y, "#c72e2e", 8);
        this.jolt(effect.final ? 14 : 9, effect.final ? 1 : 0.7, "#c72e2e");
        break;
      case "ring":
        this.bit(0.28, (c, t) => {
          c.globalAlpha = 1 - t;
          drawRing(c, effect.x, effect.y, RING * (1 + 0.55 * t));
        });
        break;
      case "pull":
        this.bit(0.42, (c, t) => {
          const e = t ** 3;
          c.globalAlpha = t < 0.55 ? 1 : 1 - (t - 0.55) / 0.45;
          drawRing(c, effect.x + (this.ball.x - effect.x) * e, effect.y + (this.ball.y - effect.y) * e, RING * (1 - 0.65 * e));
        }, effect.delay);
        break;
      case "gift":
        this.bit(0.32, (c, t) => {
          c.globalAlpha = 1 - t;
          drawGift(c, effect.kind, effect.x, effect.y, GIFT_SIZE[effect.kind] * (1 + 0.6 * t));
        });
        break;
      case "shieldBreak":
        this.sparks(effect.x, effect.y, 14, ["#45e07a", "#1fa84a", "#ffffff"], 150);
        this.bit(0.35, (c, t) => {
          c.globalAlpha = 1 - t;
          drawBubble(c, effect.x, effect.y, LIVES.bubbleSize * (1 + t));
        });
        break;
      case "rocks":
        this.rocks(effect.bar, effect.count, effect.breaking);
        break;
      case "flames":
        this.flames(effect.x, effect.y);
        break;
      case "finish":
        this.sparks(effect.x, effect.y, 40, [...GOLD, "#7be01e", "#0b78b8", "#ff4da8"], 260);
        this.wave(width / 2, effect.y, "#ffd62e", 12);
        this.jolt(0, 0.8, "#ffd62e");
    }
  }

  // Bits

  private bit(life: number, draw: Bit["draw"], delay = 0): void {
    if (!this.still) this.bits.push({ t: -delay, life, draw });
  }
  private jolt(shake: number, flash: number, color: string): void {
    this.shake = this.still ? 0 : shake;
    this.flash = flash;
    this.flashColor = color;
  }
  private big(text: string, size: number, y: number, fill: string, stroke: string): void {
    this.popups.push({ text, size, fill, stroke, x: this.field.width / 2, y, t: 0, big: true });
  }
  private wave(x: number, y: number, color: string, width: number, delay = 0): void {
    this.bit(0.6, (c, t) => {
      if (t <= 0) return;
      c.beginPath();
      c.arc(x, y, 10 + easeOut(t) * (this.field.height - 10), 0, TAU);
      c.globalAlpha = 0.9 * (1 - t);
      c.strokeStyle = color;
      c.lineWidth = width * (0.4 + easeOut(t) * 3);
      c.stroke();
    }, delay);
  }
  private rays(x: number, y: number): void {
    const colors = ["#ffd62e", "#ff8c1f", "#ffffff"];
    for (let i = 0; i < 18; i++) {
      const a = (i / 18) * TAU;
      const reach = between(130, 230);
      this.bit(0.45, (c, t) => {
        c.globalAlpha = 1 - t;
        c.translate(x + Math.cos(a) * reach * easeOut(t), y + Math.sin(a) * reach * easeOut(t));
        c.rotate(a);
        const k = 1 - 0.8 * t;
        roundRect(c, -15 * k, -2.5, 30 * k, 5, 2.5);
        c.fillStyle = colors[i % 3];
        c.fill();
      });
    }
  }
  private sparks(x: number, y: number, count: number, colors: string[], reach: number): void {
    for (let i = 0; i < count; i++) {
      const a = between(0, TAU);
      const far = between(0.3, 1) * reach;
      const r = between(2, 5);
      this.bit(between(0.4, 0.75), (c, t) => {
        c.globalAlpha = 1 - t;
        disc(c, x + Math.cos(a) * far * easeOut(t), y + Math.sin(a) * far * easeOut(t) + 120 * t * t, r * (1 - 0.6 * t), colors[i % colors.length]);
      });
    }
  }
  private shatter(bar: Bar, fromX: number, fromY: number, colors: string[]): void {
    const count = Math.max(3, Math.floor(bar.w / 24));
    const w = bar.w / count;
    for (let i = 0; i < count; i++) {
      const x = bar.x + w * (i + 0.5);
      const y = bar.y + BAR_H / 2;
      const away = Math.max(1, Math.hypot(x - fromX, y - fromY));
      const push = between(70, 160);
      const dx = ((x - fromX) / away) * push + between(-40, 40);
      const dy = ((y - fromY) / away) * push + between(-40, 40);
      const spin = between(-5, 5);
      this.bit(between(0.45, 0.7), (c, t) => {
        c.globalAlpha = 1 - t;
        c.translate(x + dx * easeOut(t), y + dy * easeOut(t));
        c.rotate(spin * t);
        c.scale(1 - 0.8 * t, 1 - 0.8 * t);
        c.fillStyle = colors[i % colors.length];
        c.fillRect(-w / 2, -BAR_H / 2, w, BAR_H);
      }, away / 1500);
    }
  }
  /** A burst bar's rings fly up and fade. */
  private scatterRings(bar: Bar, fromX: number, fromY: number): void {
    const delay = Math.hypot(bar.x + bar.w / 2 - fromX, bar.y + BAR_H / 2 - fromY) / 1500;
    for (const ring of bar.rings) {
      const dx = between(-60, 60);
      const dy = between(20, 90);
      this.bit(0.5, (c, t) => {
        c.globalAlpha = 1 - t;
        drawRing(c, bar.x + ring + dx * t, bar.y - HOVER - dy * t, 14 * (1 - 0.9 * t));
      }, delay);
    }
  }
  private rocks(bar: Bar, count: number, breaking: boolean): void {
    for (let i = 0; i < count; i++) {
      const x = bar.x + between(4, bar.w - 4);
      const y = bar.y + between(4, 12);
      const size = breaking ? between(5, 11) : between(2, 4);
      const dx = breaking ? between(-34, 34) : between(-6, 6);
      const spin = between(-6, 6);
      this.bit(between(0.5, 0.8), (c, t) => {
        c.globalAlpha = 1 - t * t;
        c.translate(x + dx * t, y + (breaking ? 260 : 110) * t * t);
        c.rotate(spin * t);
        c.fillStyle = i % 2 ? "#cca375" : "#855c3b";
        c.fillRect(-size / 2, -size / 2, size, size * 0.8);
      });
    }
  }
  private flames(x: number, y: number): void {
    for (let i = 0; i < 16; i++) {
      const dx = between(-15, 15);
      const r = between(6, 12);
      this.bit(between(0.5, 0.9), (c, t) => {
        c.globalAlpha = 1 - t;
        disc(c, x + dx * (1 - 0.6 * t), y - r - 50 * t, r * (1 - 0.7 * t), i % 2 ? "#ff591f" : "#ffc73b");
      }, i * 0.02);
    }
  }

  // The picture

  /** `blend` is how far between the last two steps to draw, 0 to 1; `dt` the real seconds since the last picture. */
  draw(run: GameEngine, blend: number, dt: number, match?: Match): void {
    const c = this.c;
    const { width, height } = this.field;
    this.time += dt;
    c.setTransform(this.scale, 0, 0, this.scale, 0, 0);
    this.drawBackdrop();
    c.fillStyle = "rgba(199,46,46,0.5)";
    c.fillRect(0, 0, width, 3);

    c.save();
    this.shake = Math.max(0, this.shake - dt * 40);
    if (this.shake > 0) c.translate(between(-1, 1) * this.shake, between(-1, 1) * this.shake);
    for (const bar of run.bars) if (bar.y < height + 40) this.drawBarAt(bar, run, blend);
    if (match) for (const p of match.players.slice(1)) {
      const at = match.ballOf(p, blend);
      if (!at) continue;
      c.globalAlpha = 0.85;
      drawBall(c, at.x, at.y, p.color, BALL_R);
      c.globalAlpha = 1;
    }
    this.drawPlayer(run, blend);
    this.drawBits(dt);
    drawSaw(c, width, height, this.still ? 0 : (this.time * TAU) / 3, run.sawRaise);
    c.restore();

    // Near the top: a warning.
    const near = clamp((110 - run.ballY) / 60, 0, 1);
    if (near > 0 && run.state === "play") {
      const g = c.createLinearGradient(0, 0, 0, 48);
      g.addColorStop(0, `rgba(179,41,41,${0.45 * near})`);
      g.addColorStop(1, "rgba(179,41,41,0)");
      c.fillStyle = g;
      c.fillRect(0, 0, width, 48);
    }
    this.flash = Math.max(0, this.flash - dt * 3.5);
    if (this.flash > 0) {
      c.globalAlpha = this.flash * 0.3;
      c.fillStyle = this.flashColor;
      c.fillRect(0, 0, width, height);
      c.globalAlpha = 1;
    }
    this.drawPopups(dt);
  }

  private drawBackdrop(): void {
    const { width, height } = this.field;
    if (!this.backdropImage) {
      const canvas = document.createElement("canvas");
      canvas.width = this.canvas.width;
      canvas.height = this.canvas.height;
      const c = canvas.getContext("2d")!;
      c.scale(this.scale, this.scale);
      c.fillStyle = PAPER;
      c.fillRect(0, 0, width, height);
      if ("zone" in this.backdrop) drawZone(c, width, height, this.backdrop.zone);
      else if (this.room?.complete && this.room.naturalWidth) {
        const k = Math.max(width / 152, height / 330);
        c.drawImage(this.room, (width - 152 * k) / 2, (height - 330 * k) / 2, 152 * k, 330 * k);
      }
      this.backdropImage = canvas;
    }
    this.c.drawImage(this.backdropImage, 0, 0, width, height);
  }

  private drawBarAt(bar: Bar, run: GameEngine, blend: number): void {
    const c = this.c;
    c.save();
    c.translate(bar.prevX + (bar.x - bar.prevX) * blend, bar.prevY + (bar.y - bar.prevY) * blend);
    if (bar.passed) c.globalAlpha = 0.35;
    if (bar.isFinish) drawFinish(c, bar);
    else drawBar(c, bar, run, this.still);
    const bob = (speed: number, phase: number, size: number): number => (this.still ? 0 : Math.sin(this.time * speed + bar.id * 1.7 + phase) * size);
    bar.rings.forEach((x, i) => drawRing(c, x, -HOVER + bob(4.2, i * 0.7, 3), RING));
    if (bar.gift) drawGift(c, bar.gift.kind, bar.gift.x, -GameEngine.giftHover(bar) + bob(3.6, 1.3, 2.5));
    c.restore();
  }

  private drawPlayer(run: GameEngine, blend: number): void {
    if (run.awayLeft > 0 || (run.state === "dead" && (run.finished || run.ballY > this.field.height + 40))) return;
    const c = this.c;
    const x = run.prevBallX + (run.ballX - run.prevBallX) * blend;
    const y = run.prevBallY + (run.ballY - run.prevBallY) * blend - run.dropHeight;
    this.ball = { x, y };
    drawBall(c, x, y, BALL, BALL_R, run.magnetLeft > 0);
    if (run.heat > 0) this.drawHeat(x, y, run.heat);
    else if (run.boostLeft > 0) this.ring(x, y, "#ff6b1f", run.boostLeft);
    if (run.iceLeft > 0) this.ring(x, y, "#66bff7", run.iceLeft);
    if (run.stickyLeft > 0) this.ring(x, y, "#788c24", run.stickyLeft);
    // The bubble blinks for its last seconds.
    if (run.shieldLeft > 0 && (run.shieldLeft > LIVES.shieldWarning || this.still || run.shieldLeft % 0.4 < 0.25)) drawBubble(c, x, y, LIVES.bubbleSize);
  }
  /** Around the ball while a bar's effect lasts. */
  private ring(x: number, y: number, color: string, left: number): void {
    const c = this.c;
    c.beginPath();
    c.arc(x, y, BALL_R + 2.5, 0, TAU);
    c.globalAlpha = Math.min(0.8, left);
    c.strokeStyle = color;
    c.lineWidth = 2.5;
    c.stroke();
    c.globalAlpha = 1;
  }
  /** On a hot bar it reddens, then turns dark with glowing cracks. */
  private drawHeat(x: number, y: number, heat: number): void {
    const c = this.c;
    c.globalAlpha = Math.min(1, heat * 2);
    drawBall(c, x, y, "#f24529", BALL_R);
    c.globalAlpha = clamp((heat - 0.5) / 0.35, 0, 1);
    disc(c, x, y, BALL_R - 1, "#801a1a");
    c.beginPath();
    for (const line of [[[-8, 7], [-4, 2], [-6, -2], [-2, -6]], [[-4, 2], [2, 4], [5, 9]], [[2, 4], [6, -2], [4, -7]]]) {
      line.forEach(([dx, dy], i) => (i ? c.lineTo(x + dx, y + dy) : c.moveTo(x + dx, y + dy)));
    }
    c.lineCap = c.lineJoin = "round";
    for (const [color, w] of [["#ff6b1f", 3], ["#ffd152", 1.4]] as const) {
      c.strokeStyle = color;
      c.lineWidth = w;
      c.stroke();
    }
    c.globalAlpha = 1;
    if (heat > 0.5 && Math.random() < 0.2) {
      const dx = between(-5, 5);
      this.bit(0.8, (s, t) => {
        s.globalAlpha = 0.7 * (1 - t);
        disc(s, x + dx * (1 + t), y - BALL_R - 19 * t, 2.2 + 3 * t, "#6b6e80");
      });
    }
  }

  private drawBits(dt: number): void {
    for (const bit of this.bits) {
      bit.t += dt;
      if (bit.t >= bit.life) continue;
      this.c.save();
      bit.draw(this.c, Math.max(0, bit.t / bit.life));
      this.c.restore();
    }
    this.bits = this.bits.filter((b) => b.t < b.life);
  }

  private drawPopups(dt: number): void {
    const c = this.c;
    const { width } = this.field;
    for (const p of this.popups) {
      p.t += dt;
      const { t } = p;
      const size = this.still ? 1 : t < 0.1 ? 0.45 + 8.3 * t : t < 0.2 ? 1.28 - 2.8 * (t - 0.1) : 1;
      const up = p.big || this.still ? 0 : 58 * easeOut(clamp((t - 0.2) / 0.75, 0, 1));
      c.save();
      c.globalAlpha = Math.min(1, t / 0.08) * (1 - clamp((t - (p.big ? 0.9 : 0.5)) / 0.35, 0, 1));
      c.font = `900 ${p.size}px ${FONT}`;
      const half = Math.min(width / 2 - 8, c.measureText(p.text).width * 0.55);
      // Clear of the Burst and 2× keys on the left.
      const least = Math.min(half + (p.big ? 8 : 64), width - half - 8);
      c.translate(clamp(p.x, least, width - half - 8), Math.max(70, p.y - 22 - up));
      c.scale(size, size);
      c.textAlign = "center";
      c.textBaseline = "middle";
      c.lineJoin = "round";
      c.lineWidth = p.size * 0.2;
      c.strokeStyle = p.stroke;
      c.strokeText(p.text, 0, 0, width - 20);
      c.fillStyle = p.fill;
      c.fillText(p.text, 0, 0, width - 20);
      c.restore();
    }
    this.popups = this.popups.filter((p) => p.t < (p.big ? 1.25 : 0.85));
  }
}

export type PictureKind = GiftKind | "ring" | "ball";
/** A small drawing for a page, such as a ring beside a number. */
export function paint(size: [number, number], draw: (c: Ctx) => void): HTMLCanvasElement {
  const canvas = document.createElement("canvas");
  const scale = 3;
  canvas.width = size[0] * scale;
  canvas.height = size[1] * scale;
  canvas.style.width = `${size[0]}px`;
  canvas.style.height = `${size[1]}px`;
  canvas.setAttribute("aria-hidden", "true");
  const c = canvas.getContext("2d")!;
  c.scale(scale, scale);
  draw(c);
  return canvas;
}
export const picture = (kind: PictureKind, size: number, color = BALL): HTMLCanvasElement =>
  paint([size, size], (c) => {
    const m = size / 2;
    if (kind === "ring") drawRing(c, m, m, size);
    else if (kind === "ball") drawBall(c, m, m, color, m);
    else drawGift(c, kind, m, m, size);
  });
