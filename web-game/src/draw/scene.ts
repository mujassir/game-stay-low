/* What is behind the bars: a map zone's sky and hills, and the finish (PlayBackdrop, FinishStyle). */
import { type Bar, BAR_H } from "../engine/types";
import { type Ctx, disc, EDGE, roundRect, shade } from "./shapes";

const TAU = Math.PI * 2;
export const FONT = '-apple-system, "SF Pro Rounded", system-ui, "Segoe UI", Roboto, sans-serif';

type Decor = "cloud" | "sun" | "bird" | "mountain" | "flag" | "snowflake" | "flower" | "leaf" | "ladybug" | "wind" | "tornado" | "columns"
  | "hammer" | "drop" | "tree" | "bubbles" | "sparkle" | "moon" | "bolt" | "crown" | "flame" | "fish" | "waves";

export interface ZoneLook {
  name: string;
  top: string;
  bottom: string;
  ground: string;
  decor: [Decor, string][];
  /** The banner on the map, where the ground is too pale for white words. */
  ribbon?: string;
}

const rgb = (r: number, g: number, b: number): string => `rgb(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)})`;
/** ZONES[0] is zone 1. */
export const ZONES: readonly ZoneLook[] = [
  { name: "Sky", top: rgb(0.45, 0.78, 1), bottom: rgb(0.68, 0.9, 1), ground: rgb(0.42, 0.8, 0.35), ribbon: "#3a8a2e",
    decor: [["cloud", "#ffffff"], ["cloud", "#ffffff"], ["sun", rgb(1, 0.85, 0.2)], ["bird", rgb(0.4, 0.58, 0.85)]] },
  { name: "Edges", top: rgb(0.55, 0.62, 0.86), bottom: rgb(0.72, 0.76, 0.92), ground: rgb(0.42, 0.45, 0.62),
    decor: [["mountain", rgb(0.4, 0.43, 0.6)], ["flag", rgb(1, 0.4, 0.35)], ["cloud", "#ffffff"]] },
  { name: "Frost", top: rgb(0.62, 0.88, 1), bottom: rgb(0.86, 0.96, 1), ground: rgb(0.92, 0.97, 1), ribbon: rgb(0.2, 0.48, 0.8),
    decor: [["snowflake", rgb(0.3, 0.62, 0.9)], ["mountain", rgb(0.45, 0.64, 0.84)], ["snowflake", rgb(0.2, 0.5, 0.85)]] },
  { name: "Spring", top: rgb(1, 0.72, 0.86), bottom: rgb(0.82, 0.95, 0.62), ground: rgb(0.45, 0.78, 0.3), ribbon: "#3f8628",
    decor: [["flower", rgb(1, 0.35, 0.6)], ["leaf", rgb(0.3, 0.7, 0.25)], ["flower", rgb(1, 0.8, 0.2)], ["ladybug", rgb(0.9, 0.2, 0.2)]] },
  { name: "Drift", top: rgb(1, 0.8, 0.5), bottom: rgb(1, 0.9, 0.68), ground: rgb(0.92, 0.66, 0.35), ribbon: "#a8640f",
    decor: [["wind", "#ffffff"], ["sun", rgb(1, 0.6, 0.15)], ["tornado", rgb(0.85, 0.6, 0.35)]] },
  { name: "Crumble", top: rgb(0.86, 0.68, 0.52), bottom: rgb(0.94, 0.82, 0.68), ground: rgb(0.6, 0.42, 0.28),
    decor: [["columns", rgb(0.6, 0.45, 0.32)], ["mountain", rgb(0.66, 0.48, 0.34)], ["hammer", rgb(0.5, 0.36, 0.26)]] },
  { name: "Mud", top: rgb(0.62, 0.72, 0.4), bottom: rgb(0.76, 0.82, 0.52), ground: rgb(0.42, 0.36, 0.2),
    decor: [["drop", rgb(0.45, 0.38, 0.22)], ["tree", rgb(0.3, 0.48, 0.2)], ["bubbles", rgb(0.85, 0.9, 0.6)]] },
  { name: "Flicker", top: rgb(0.28, 0.2, 0.52), bottom: rgb(0.48, 0.34, 0.72), ground: rgb(0.2, 0.14, 0.38),
    decor: [["sparkle", rgb(1, 0.95, 0.6)], ["moon", rgb(1, 0.9, 0.5)], ["bolt", rgb(0.75, 0.6, 1)]] },
  { name: "Current", top: rgb(0.18, 0.62, 0.72), bottom: rgb(0.1, 0.42, 0.58), ground: rgb(0.05, 0.3, 0.45),
    decor: [["fish", rgb(1, 0.65, 0.3)], ["waves", rgb(0.6, 0.9, 1)], ["bubbles", rgb(0.75, 0.95, 1)], ["fish", rgb(1, 0.9, 0.4)]] },
  { name: "Boss Rush", top: rgb(0.32, 0.08, 0.12), bottom: rgb(0.6, 0.16, 0.14), ground: rgb(0.2, 0.05, 0.08),
    decor: [["crown", rgb(1, 0.82, 0.2)], ["flame", rgb(1, 0.5, 0.15)], ["bolt", rgb(1, 0.9, 0.4)], ["flame", rgb(1, 0.35, 0.2)]] },
];

type Point = [number, number];

/** One piece of scenery, drawn on a 24-point square around x, y. */
export function drawDecor(c: Ctx, kind: Decor, x: number, y: number, size: number, color: string): void {
  c.save();
  c.translate(x, y);
  c.scale(size / 24, size / 24);
  c.fillStyle = c.strokeStyle = color;
  c.lineWidth = 2.6;
  c.lineCap = c.lineJoin = "round";
  const circle = (cx: number, cy: number, r: number): void => disc(c, cx, cy, r, color);
  const poly = (...points: Point[]): void => {
    c.beginPath();
    for (const p of points) c.lineTo(...p);
    c.closePath();
    c.fill();
  };
  const line = (...points: Point[]): void => {
    c.beginPath();
    for (const p of points) c.lineTo(...p);
    c.stroke();
  };
  const around = (count: number, draw: (a: number) => void): void => {
    for (let i = 0; i < count; i++) draw((i * TAU) / count);
  };
  switch (kind) {
    case "cloud": circle(-6, 2, 6); circle(1, -3, 8); circle(8, 3, 5.5); c.fillRect(-6, 2, 14, 6); break;
    case "sun": circle(0, 0, 6.5); around(8, (a) => line([Math.cos(a) * 9, Math.sin(a) * 9], [Math.cos(a) * 12, Math.sin(a) * 12])); break;
    case "bird": poly([-11, -2], [-2, 2], [6, -6], [11, -5], [7, 1], [1, 7], [-5, 5]); break;
    case "mountain": poly([-12, 9], [-4, -4], [1, 3], [5, -8], [13, 9]); break;
    case "flag": line([-7, 11], [-7, -10]); poly([-7, -10], [9, -10], [5, -4], [9, 2], [-7, 2]); break;
    case "snowflake":
      around(6, (a) => {
        line([0, 0], [Math.cos(a) * 11, Math.sin(a) * 11]);
        const [px, py] = [Math.cos(a) * 7, Math.sin(a) * 7];
        line([px + Math.cos(a + 0.7) * 3.5, py + Math.sin(a + 0.7) * 3.5], [px, py], [px + Math.cos(a - 0.7) * 3.5, py + Math.sin(a - 0.7) * 3.5]);
      });
      break;
    case "flower": around(5, (a) => circle(Math.cos(a - Math.PI / 2) * 5.5, Math.sin(a - Math.PI / 2) * 5.5 - 3, 4.5)); line([0, 3], [0, 12]); break;
    case "leaf": c.beginPath(); c.moveTo(-10, 8); c.quadraticCurveTo(-10, -10, 10, -9); c.quadraticCurveTo(10, 8, -10, 8); c.fill(); break;
    case "ladybug": circle(0, 2, 9); circle(0, -8, 4); break;
    case "wind":
      line([-11, -5], [5, -5]);
      c.beginPath(); c.arc(5, -8, 3, Math.PI / 2, -Math.PI * 0.8, true); c.stroke();
      line([-11, 1], [9, 1]); line([-8, 7], [3, 7]);
      break;
    case "tornado": line([-11, -9], [11, -9]); line([-8, -4], [9, -4]); line([-5, 1], [6, 1]); line([-3, 6], [4, 6]); line([-1, 10], [2, 10]); break;
    case "columns": poly([-12, -5], [0, -12], [12, -5]); for (const cx of [-8, -2, 4]) c.fillRect(cx, -3, 3.5, 11); c.fillRect(-12, 9, 24, 3); break;
    case "hammer": c.fillRect(-2, -4, 4, 16); c.fillRect(-9, -10, 16, 7); break;
    case "drop": c.beginPath(); c.moveTo(0, -12); c.bezierCurveTo(4, -5, 9, 0, 9, 4); c.arc(0, 4, 9, 0, Math.PI); c.bezierCurveTo(-9, 0, -4, -5, 0, -12); c.fill(); break;
    case "tree": poly([0, -12], [10, 4], [-10, 4]); c.fillRect(-2, 4, 4, 8); break;
    case "bubbles": for (const [cx, cy, r] of [[-4, 3, 6], [6, -5, 4], [7, 6, 2.5]]) { c.beginPath(); c.arc(cx, cy, r, 0, TAU); c.stroke(); } break;
    case "sparkle": poly([0, -12], [3, -3], [12, 0], [3, 3], [0, 12], [-3, 3], [-12, 0], [-3, -3]); break;
    case "moon": c.beginPath(); c.arc(0, 0, 10, 0.5, TAU - 1.1); c.arc(5, -3, 8, TAU - 1.7, 1.2, true); c.fill(); break;
    case "bolt": poly([3, -12], [-8, 2], [-1, 2], [-3, 12], [8, -2], [1, -2]); break;
    case "crown": poly([-11, 8], [-11, -6], [-5, 0], [0, -9], [5, 0], [11, -6], [11, 8]); break;
    case "flame": c.beginPath(); c.moveTo(0, -12); c.bezierCurveTo(8, -4, 9, 2, 8, 5); c.arc(0, 4, 8, 0, Math.PI); c.bezierCurveTo(-9, -1, -4, -5, 0, -12); c.fill(); break;
    case "fish": c.beginPath(); c.ellipse(-2, 0, 9, 6, 0, 0, TAU); c.fill(); poly([6, 0], [12, -6], [12, 6]); break;
    case "waves": for (const y0 of [-5, 2, 9]) { c.beginPath(); c.moveTo(-12, y0); c.bezierCurveTo(-8, y0 - 4, -4, y0 - 4, 0, y0); c.bezierCurveTo(4, y0 + 4, 8, y0 + 4, 12, y0); c.stroke(); } break;
  }
  c.restore();
}

export function fillHills(c: Ctx, width: number, top: number, height: number, bumps: number, phase: number, color: string): void {
  c.beginPath();
  c.moveTo(0, top + height);
  for (let i = 0; i <= 48; i++) {
    const wave = (Math.sin((i / 48) * Math.PI * bumps + phase) + 1) / 2;
    c.lineTo((width * i) / 48, top + height * (0.15 + 0.85 * (1 - wave) * 0.7));
  }
  c.lineTo(width, top + height);
  c.closePath();
  c.fillStyle = color;
  c.fill();
}

/** A zone's scene, kept faint behind the play. `strength` 1 is as in a level. */
export function drawZone(c: Ctx, width: number, height: number, zone: number, strength = 1): void {
  const z = ZONES[zone - 1];
  const alpha = (a: number): number => Math.min(1, a * strength);
  c.save();
  c.globalAlpha = alpha(0.5);
  c.fillStyle = shade(c, 0, height, z.top, z.bottom);
  c.fillRect(0, 0, width, height);
  // Down both edges, away from the middle where most of the play is.
  c.globalAlpha = alpha(0.3);
  for (let i = 0; i < 8; i++) {
    const [kind, color] = z.decor[(i + zone) % z.decor.length];
    const seed = i * 97 + zone * 31;
    const jitter = (Math.sin(seed) + 1) / 2;
    const x = width * ((i % 2 ? 0.89 : 0.05) + 0.06 * jitter);
    drawDecor(c, kind, x, height * (0.16 + (0.66 * (i + 0.5)) / 8), 22 + 14 * ((Math.cos(seed * 1.7) + 1) / 2), color);
  }
  c.globalAlpha = alpha(0.28);
  fillHills(c, width, height - 90, 90, 3, zone, z.ground);
  c.globalAlpha = alpha(0.4);
  fillHills(c, width, height - 62, 62, 2, zone * 2.1, z.ground);
  c.restore();
}

function checkFlag(c: Ctx, x: number, y: number, size: number, mirror: boolean): void {
  const cell = size / 4.2;
  c.save();
  c.translate(x, y);
  c.scale(mirror ? -1 : 1, 1);
  c.fillStyle = EDGE;
  c.fillRect(-1, -size, 2.2, size);
  for (let row = 0; row < 3; row++) {
    for (let column = 0; column < 4; column++) {
      c.fillStyle = (row + column) % 2 ? "#ffffff" : EDGE;
      c.fillRect(1 + column * cell, -size + row * cell + Math.sin(column * 0.9) * 1.2, cell, cell);
    }
  }
  c.strokeStyle = EDGE;
  c.lineWidth = 1;
  c.strokeRect(1, -size, 4 * cell, 3 * cell);
  c.restore();
}

/** The gold bar at the end of a level, with home below it. Drawn at 0, 0 like the other bars. */
export function drawFinish(c: Ctx, bar: Bar): void {
  const middle = bar.w / 2;
  const plate = (x: number, y: number, w: number, h: number, r: number, fill: string | CanvasGradient, line = 0): void => {
    roundRect(c, x, y, w, h, r);
    c.fillStyle = fill;
    c.fill();
    if (!line) return;
    c.strokeStyle = EDGE;
    c.lineWidth = line;
    c.stroke();
  };
  plate(0, 3, bar.w, BAR_H, 6, "rgba(0,0,0,0.3)");
  plate(0, 0, bar.w, BAR_H, 6, shade(c, 0, BAR_H, "#fff19a", "#ffd62e", "#e09a00"), 2.5);
  plate(8, 2, bar.w - 16, 2.5, 1.25, "rgba(255,255,255,0.7)");
  checkFlag(c, 22, 0, 22, false);
  checkFlag(c, bar.w - 22, 0, 22, true);
  plate(middle - 48, BAR_H / 2 - 13, 96, 26, 7, "#ffffff", 2);
  c.font = `900 14px ${FONT}`;
  c.textAlign = "center";
  c.textBaseline = "middle";
  c.fillStyle = EDGE;
  c.fillText("FINISH", middle, BAR_H / 2 + 1);
  const house = (y: number, s: number, fill: string): void => {
    c.beginPath();
    for (const [x, dy] of [[-s, 0], [0, -s], [s, 0], [s * 0.78, 0], [s * 0.78, s * 0.85], [-s * 0.78, s * 0.85], [-s * 0.78, 0]]) c.lineTo(middle + x, y + dy);
    c.closePath();
    c.fillStyle = fill;
    c.fill();
  };
  house(80, 25, "rgba(33,33,48,0.85)");
  house(78, 21, "#ffd62e");
  c.fillStyle = EDGE;
  c.fillRect(middle - 4.5, 84, 9, 11);
  for (const x of [-74, 74]) {
    for (const side of [-1, 1]) {
      c.save();
      c.translate(middle + x, 82);
      c.rotate(side * 0.45);
      checkFlag(c, 0, 10, 22, side < 0);
      c.restore();
    }
  }
}
