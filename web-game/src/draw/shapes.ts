/* The app's small drawings: the ball, rings, pickups and the saw (RingStyle, GemStyle, BallStyle, SawStyle and friends). */
import type { GiftKind } from "../engine/types";
import { LIVES } from "../rules/lives";

export type Ctx = CanvasRenderingContext2D;
export const EDGE = "#212130"; // the dark outline on coloured bars
const TAU = Math.PI * 2;

export function roundRect(c: Ctx, x: number, y: number, w: number, h: number, r: number): void {
  c.beginPath();
  c.roundRect(x, y, w, h, Math.max(0, Math.min(r, w / 2, h / 2)));
}
/** Colours from top to bottom. */
export function shade(c: Ctx, y: number, h: number, ...colors: string[]): CanvasGradient {
  const g = c.createLinearGradient(0, y, 0, y + h);
  colors.forEach((color, i) => g.addColorStop(colors.length > 1 ? i / (colors.length - 1) : 0, color));
  return g;
}
export function disc(c: Ctx, x: number, y: number, r: number, fill: string | CanvasGradient): void {
  c.beginPath();
  c.arc(x, y, r, 0, TAU);
  c.fillStyle = fill;
  c.fill();
}
export const mix = (hex: string, other: string, t: number): string => {
  const parts = (h: string): number[] => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
  const b = parts(other);
  return `rgb(${parts(hex).map((v, i) => Math.round(v + (b[i] - v) * t)).join(",")})`;
};

export function drawRing(c: Ctx, x: number, y: number, d: number): void {
  const r = d / 2;
  const band = d * 0.25;
  const rim = d * 0.045;
  const hoop = (outer: number, inner: number, fill: string | CanvasGradient): void => {
    c.beginPath();
    c.arc(x, y, outer, 0, TAU);
    c.arc(x, y, inner, 0, TAU, true);
    c.fillStyle = fill;
    c.fill();
  };
  hoop(r, r - band, "#a86605");
  const g = c.createLinearGradient(x - r * 0.6, y - r, x + r * 0.6, y + r);
  g.addColorStop(0, "#fff58f");
  g.addColorStop(0.5, "#ffd62e");
  g.addColorStop(1, "#f29e0a");
  hoop(r - rim, r - band + rim, g);
  c.beginPath();
  c.arc(x, y, r - band / 2, Math.PI * 1.05, Math.PI * 1.45);
  c.strokeStyle = "rgba(255,255,255,0.75)";
  c.lineWidth = band * 0.35;
  c.lineCap = "round";
  c.stroke();
}

function drawGem(c: Ctx, x: number, y: number, s: number): void {
  const h = s / 2;
  const shape = (points: [number, number][], fill: string | CanvasGradient): void => {
    c.beginPath();
    for (const [px, py] of points) c.lineTo(x + px * h, y + py * h);
    c.closePath();
    c.fillStyle = fill;
    c.fill();
  };
  shape([[-1, -0.35], [-0.5, -1], [0.5, -1], [1, -0.35], [0, 1]], shade(c, y - h, s, "#de94ff", "#b32eff", "#800ddb"));
  shape([[-0.5, -1], [0, -0.35], [-1, -0.35]], "rgba(255,255,255,0.35)");
}

/** Dark rim, light-to-deep body, gloss at the upper left. With a magnet it is half red, half blue. */
export function drawBall(c: Ctx, x: number, y: number, color: string, r: number, magnet = false): void {
  c.save();
  c.translate(x - r, y - r);
  const d = r * 2;
  if (magnet) {
    c.beginPath();
    c.arc(r, r, r, 0, TAU);
    c.clip();
    c.fillStyle = "#e62e33";
    c.fillRect(0, 0, r, d);
    c.fillStyle = "#2e6beb";
    c.fillRect(r, 0, r, d);
    c.fillStyle = "#dbdbdb";
    c.fillRect(r - d * 0.03, 0, d * 0.06, d);
  } else {
    disc(c, r, r, r, mix(color, "#000000", 0.45));
    const g = c.createRadialGradient(d * 0.36, d * 0.32, 0, d * 0.45, d * 0.45, d * 0.6);
    g.addColorStop(0, mix(color, "#ffffff", 0.5));
    g.addColorStop(0.5, color);
    g.addColorStop(1, mix(color, "#000000", 0.28));
    disc(c, r, r, r * 0.88, g);
  }
  const gloss = (cx: number, cy: number, rx: number, ry: number, alpha: number): void => {
    c.beginPath();
    c.ellipse(d * cx, d * cy, d * rx, d * ry, 0, 0, TAU);
    c.fillStyle = `rgba(255,255,255,${alpha})`;
    c.fill();
  };
  gloss(0.39, 0.265, 0.17, 0.115, 0.55);
  gloss(0.355, 0.25, 0.075, 0.06, 0.95);
  c.restore();
}

function drawMagnet(c: Ctx, x: number, y: number, size: number): void {
  c.save();
  c.translate(x, y);
  c.rotate(Math.PI / 2);
  c.scale(size / 24, size / 24);
  for (const [color, width] of [["#b8bdc7", 5.4], ["rgba(122,128,138,0.4)", 1.8]] as const) {
    c.beginPath();
    c.moveTo(-6.5, 8);
    c.lineTo(-6.5, -1);
    c.arc(0, -1, 6.5, Math.PI, 0);
    c.lineTo(6.5, 8);
    c.strokeStyle = color;
    c.lineWidth = width;
    c.lineCap = "butt";
    c.stroke();
  }
  c.fillStyle = "#e62e33";
  c.fillRect(-9.2, 4, 5.4, 5.5);
  c.fillStyle = "#2e6beb";
  c.fillRect(3.8, 4, 5.4, 5.5);
  c.restore();
}

function drawTortoise(c: Ctx, x: number, y: number, size: number): void {
  c.save();
  c.translate(x - size / 2, y - size / 2);
  c.scale(size, size);
  const part = (cx: number, cy: number, rx: number, ry: number, fill: string, line = "#0d2e38"): void => {
    c.beginPath();
    c.ellipse(cx, cy, rx, ry, 0, 0, TAU);
    c.fillStyle = fill;
    c.fill();
    c.strokeStyle = line;
    c.lineWidth = 0.035;
    c.stroke();
  };
  part(0.5, 0.5, 0.46, 0.46, "#1ad9eb", "#058c9e");
  for (const fx of [0.3, 0.58]) part(fx, 0.67, 0.07, 0.06, "#fffaf0");
  part(0.71, 0.42, 0.1, 0.09, "#fffaf0");
  part(0.45, 0.48, 0.25, 0.18, "#fffaf0");
  part(0.74, 0.4, 0.012, 0.012, "#0d2e38");
  c.strokeStyle = "rgba(13,46,56,0.55)";
  c.beginPath();
  c.moveTo(0.45, 0.35);
  c.lineTo(0.45, 0.61);
  c.moveTo(0.28, 0.48);
  c.lineTo(0.62, 0.48);
  c.stroke();
  c.restore();
}

/** The Shield's bubble, around the ball or its badge. */
export function drawBubble(c: Ctx, x: number, y: number, size: number): void {
  disc(c, x, y, size * 0.465, "rgba(69,224,122,0.25)");
  c.lineCap = "round";
  c.strokeStyle = "#1fa84a";
  c.lineWidth = size * 0.055;
  c.stroke();
  c.beginPath();
  c.arc(x, y, size * 0.37, (195 * Math.PI) / 180, (255 * Math.PI) / 180);
  c.strokeStyle = "rgba(255,255,255,0.9)";
  c.lineWidth = size * 0.05;
  c.stroke();
}

function drawShield(c: Ctx, x: number, y: number, size: number): void {
  drawBubble(c, x, y, size);
  c.save();
  c.translate(x - size / 2, y - size / 2);
  c.scale(size, size);
  c.beginPath();
  c.moveTo(0.5, 0.19);
  c.lineTo(0.75, 0.28);
  c.lineTo(0.75, 0.47);
  c.bezierCurveTo(0.75, 0.64, 0.64, 0.75, 0.5, 0.81);
  c.bezierCurveTo(0.36, 0.75, 0.25, 0.64, 0.25, 0.47);
  c.lineTo(0.25, 0.28);
  c.closePath();
  c.fillStyle = "#2ec459";
  c.fill();
  c.strokeStyle = "#12702e";
  c.lineWidth = 0.06;
  c.stroke();
  c.beginPath();
  c.moveTo(0.38, 0.49);
  c.lineTo(0.47, 0.58);
  c.lineTo(0.63, 0.4);
  c.strokeStyle = "#ffffff";
  c.lineWidth = 0.08;
  c.stroke();
  c.restore();
}

/** One more of the player's ball. */
function drawLife(c: Ctx, x: number, y: number, size: number): void {
  drawBall(c, x, y, "#ff8c1f", size / 2);
  c.lineCap = "round";
  const reach = size * 0.22;
  for (const [color, width] of [["#733300", 0.27], ["#ffffff", 0.16]] as const) {
    c.beginPath();
    c.moveTo(x, y - reach);
    c.lineTo(x, y + reach);
    c.moveTo(x - reach, y);
    c.lineTo(x + reach, y);
    c.strokeStyle = color;
    c.lineWidth = size * width;
    c.stroke();
  }
}

export const GIFT_SIZE: Record<GiftKind, number> = { gem: 22, magnet: 24, slowdown: 30, life: LIVES.lifeSize, shield: LIVES.shieldSize };
const GIFT: Record<GiftKind, (c: Ctx, x: number, y: number, size: number) => void> = {
  gem: drawGem, magnet: drawMagnet, slowdown: drawTortoise, life: drawLife, shield: drawShield,
};
export const drawGift = (c: Ctx, kind: GiftKind, x: number, y: number, size = GIFT_SIZE[kind]): void => GIFT[kind](c, x, y, size);

/** A steel blade with hooked teeth. */
export function drawBlade(c: Ctx, cx: number, cy: number, size: number, angle: number, facing: number): void {
  const tip = size / 2 - 1;
  const root = tip * 0.74;
  const step = TAU / 12;
  const at = (a: number, r: number): [number, number] => [cx + Math.cos(a) * r * facing, cy + Math.sin(a) * r];
  c.beginPath();
  c.moveTo(...at(angle, root));
  for (let i = 0; i < 12; i++) {
    const a = angle + i * step;
    c.quadraticCurveTo(...at(a + step * 0.36, tip * 0.94), ...at(a + step * 0.86, tip));
    c.lineTo(...at(a + step, root));
  }
  c.closePath();
  const g = c.createRadialGradient(cx, cy, 0, cx, cy, tip);
  g.addColorStop(0.2, "#999999");
  g.addColorStop(0.7, "#ccd1de");
  g.addColorStop(1, "#f2f5fc");
  c.fillStyle = g;
  c.fill();
  c.strokeStyle = EDGE;
  c.lineWidth = size > 30 ? 1.6 : 1.1;
  c.lineJoin = "round";
  c.stroke();
  c.beginPath();
  c.arc(cx, cy, tip * 0.52, 0, TAU);
  c.strokeStyle = "#6b7085";
  c.lineWidth = 1.2;
  c.stroke();
}

/** Red with slanted warning stripes. */
export function drawStripes(c: Ctx, x: number, y: number, w: number, h: number, r: number): void {
  c.save();
  roundRect(c, x, y, w, h, r);
  c.clip();
  c.fillStyle = shade(c, y, h, "#ff5c5c", "#d6242e", "#8f0f1c");
  c.fillRect(x, y, w, h);
  c.fillStyle = "rgba(0,0,0,0.22)";
  for (let s = x - h; s < x + w; s += 20) {
    c.beginPath();
    c.moveTo(s, y + h);
    c.lineTo(s + h, y);
    c.lineTo(s + h + 10, y);
    c.lineTo(s + 10, y + h);
    c.fill();
  }
  c.fillStyle = "rgba(255,255,255,0.45)";
  c.fillRect(x, y + 1.6, w, 1.6);
  c.restore();
}

/** The saw along the bottom. `raised` is how far it has come up. */
export function drawSaw(c: Ctx, width: number, height: number, angle: number, raised: number): void {
  const blade = 40;
  const base = 12;
  const count = Math.max(1, Math.round(width / 34));
  const y = height - raised;
  for (let i = 0; i <= count; i++) {
    const facing = i % 2 ? -1 : 1;
    // Blade centres sit low; only their tops show.
    drawBlade(c, (i * width) / count, y - 8, blade, angle * facing, facing);
  }
  drawStripes(c, 0, y - base, width, base, 0);
  c.fillStyle = EDGE;
  c.fillRect(0, y - base, width, 1.6);
  if (raised > 0) {
    c.fillStyle = "#8f0f1c";
    c.fillRect(0, y - 0.5, width, raised + 1);
  }
}
