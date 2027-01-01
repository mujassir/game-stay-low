/* How each bar looks (HurdleStyle.swift). Drawing only: the ball rides the top edge, and what is taller hangs below it. */
import type { GameEngine } from "../engine/engine";
import { type Bar, BAR_H } from "../engine/types";
import { CourseRandom } from "../rules/course";
import { type Ctx, disc, drawBlade, drawStripes, EDGE, roundRect, shade } from "./shapes";

const TAU = Math.PI * 2;

/** Pictures that don't change, kept with their bar: [the bar's own, a second layer]. */
const pictures = new WeakMap<Bar, Map<string, HTMLCanvasElement>>();
const PICTURE_SCALE = 3;
function picture(c: Ctx, bar: Bar, name: string, height: number, draw: (c: Ctx, w: number, roll: (a: number, b: number) => number) => void): void {
  let kept = pictures.get(bar);
  if (!kept) pictures.set(bar, (kept = new Map()));
  let canvas = kept.get(name);
  if (!canvas) {
    canvas = document.createElement("canvas");
    canvas.width = Math.ceil(bar.w * PICTURE_SCALE);
    canvas.height = Math.ceil(height * PICTURE_SCALE);
    const own = canvas.getContext("2d")!;
    own.scale(PICTURE_SCALE, PICTURE_SCALE);
    // The same pattern every time for a bar.
    const rng = new CourseRandom(BigInt(bar.id));
    draw(own, bar.w, (a, b) => a + rng.unit() * (b - a));
    kept.set(name, canvas);
  }
  c.drawImage(canvas, 0, 0, bar.w, height);
}

const outline = (c: Ctx, width: number, color = EDGE): void => {
  c.strokeStyle = color;
  c.lineWidth = width;
  c.stroke();
};
function pill(c: Ctx, w: number, h: number, fill: string | CanvasGradient): void {
  roundRect(c, 0.7, 0.7, w - 1.4, h - 1.4, h / 2);
  c.fillStyle = fill;
  c.fill();
  outline(c, 1.4);
}
function chevrons(c: Ctx, xs: number[], middle: number, size: number, right: boolean): void {
  c.beginPath();
  for (const x of xs) {
    const dx = right ? size : -size;
    c.moveTo(x - dx / 2, middle - size);
    c.lineTo(x + dx / 2, middle);
    c.lineTo(x - dx / 2, middle + size);
  }
  c.lineCap = c.lineJoin = "round";
}

function moving(c: Ctx, bar: Bar): void {
  const { w } = bar;
  const speed = Math.max(-1, Math.min(1, (bar.x - bar.prevX) / (bar.amp * 1.6 / 60 || 1)));
  c.fillStyle = "#ff9933";
  const alpha = c.globalAlpha;
  for (const [reach, strength] of [[18, 0.25], [9, 0.45]]) {
    c.globalAlpha = alpha * Math.abs(speed) * strength;
    roundRect(c, -speed * reach, 1, w, BAR_H - 2, 5);
    c.fill();
  }
  c.globalAlpha = alpha;
  pill(c, w, BAR_H, shade(c, 0, BAR_H, "#ffb857", "#f57a1a"));
  c.fillStyle = "rgba(255,255,255,0.45)";
  c.fillRect(6, 2, w - 12, 1.3);
  // The way it is going is bright.
  for (const right of [false, true]) {
    c.globalAlpha = alpha * (0.65 + (right ? 0.35 : -0.35) * speed);
    chevrons(c, right ? [w - 18, w - 12] : [12, 18], BAR_H / 2, 2.6, right);
    outline(c, 2, "#ffffff");
  }
  c.globalAlpha = alpha;
}

function ice(c: Ctx, bar: Bar, time: number, still: boolean): void {
  picture(c, bar, "ice", BAR_H, (p, w) => {
    pill(p, w, BAR_H, shade(p, 0, BAR_H, "rgba(204,242,255,0.86)", "rgba(102,191,247,0.86)"));
    p.fillStyle = "rgba(255,255,255,0.8)";
    p.fillRect(6, 1.9, w - 12, 1.2);
    p.beginPath();
    for (let x = 20, side = 1; x < w - 14; x += side > 0 ? 41 : 29, side = -side) {
      p.moveTo(x, 3);
      p.lineTo(x + side * 5, 7);
      p.lineTo(x + side * 3, BAR_H - 1);
    }
    outline(p, 1, "rgba(255,255,255,0.75)");
  });
  const t = (time % 2) / 1.1;
  if (still || t > 1) return;
  // A shine runs across it.
  const x = 16 + (bar.w - 32) * (t * t * (3 - 2 * t));
  c.fillStyle = `rgba(255,255,255,${0.9 * Math.min(1, t * 5, (1 - t) * 5)})`;
  for (const [dx, width] of [[-8, 7], [3, 3]]) {
    c.beginPath();
    c.moveTo(x + dx, 10.5);
    c.lineTo(x + dx + 5, 1.5);
    c.lineTo(x + dx + 5 + width, 1.5);
    c.lineTo(x + dx + width, 10.5);
    c.fill();
  }
}

function conveyor(c: Ctx, bar: Bar, time: number, still: boolean): void {
  const { w, direction } = bar;
  const h = 16;
  pill(c, w, h, "#333647");
  roundRect(c, 4.6, 4.6, w - 9.2, h - 9.2, 4);
  c.fillStyle = shade(c, 4.6, 7, "#5cebd1", "#1fa894");
  c.fill();
  const shift = still ? 0 : (time * 45 * direction) % 16;
  c.save();
  c.beginPath();
  c.rect(h / 2, 0, w - h, h);
  c.clip();
  // The top runs the way it pushes, and the bottom comes back.
  c.fillStyle = "#ffd13d";
  for (let x = -16; x < w + 16; x += 8) {
    c.fillRect(x + shift, 1.3, 5, 2.6);
    c.fillRect(x - shift, h - 3.9, 5, 2.6);
  }
  chevrons(c, Array.from({ length: Math.ceil(w / 16) + 2 }, (_, i) => (i - 1) * 16 + shift), h / 2, 2, direction > 0);
  outline(c, 2, "#ffffff");
  c.restore();
  for (const x of [h / 2, w - h / 2]) {
    disc(c, x, h / 2, 3.8, "#dbe0ed");
    outline(c, 1.3);
    const a = still ? 0 : (time * TAU * direction) / 0.8;
    c.beginPath();
    for (const turn of [a, a + Math.PI / 2]) {
      c.moveTo(x + Math.cos(turn) * 2.3, h / 2 + Math.sin(turn) * 2.3);
      c.lineTo(x - Math.cos(turn) * 2.3, h / 2 - Math.sin(turn) * 2.3);
    }
    c.stroke();
  }
}

function ghost(c: Ctx, bar: Bar, time: number, still: boolean): void {
  const since = bar.touchedAt === null ? null : time - bar.touchedAt;
  // It lights up as the ball goes through, then all but disappears.
  const lit = since === null ? 0 : since < 0.19 ? 1 : Math.max(0, 1 - (since - 0.19) / 0.35);
  const wave = still ? 1 : 0.8 + 0.2 * Math.cos((time * TAU) / 1.8);
  const alpha = c.globalAlpha;
  const sheet = (isLit: boolean): void => {
    roundRect(c, 0.8, 0.8, bar.w - 1.6, BAR_H - 1.6, 6);
    c.fillStyle = isLit ? shade(c, 0, BAR_H, "#ffffff", "#ccb3ff") : shade(c, 0, BAR_H, "rgba(219,204,255,0.62)", "rgba(168,138,250,0.38)");
    c.fill();
    c.save();
    if (!isLit) c.setLineDash([5, 3.5]);
    c.lineCap = "round";
    outline(c, 1.5, isLit ? EDGE : "#7a54db");
    c.restore();
    c.fillStyle = isLit ? EDGE : "#7a54db";
    for (const side of [-1, 1]) {
      c.beginPath();
      c.ellipse(bar.w / 2 + side * 5.5, BAR_H / 2, isLit ? 2 : 1.6, isLit ? 2.8 : 2.2, 0, 0, TAU);
      c.fill();
    }
  };
  c.globalAlpha = alpha * (since === null ? wave : Math.max(0.22, 1 - since / 0.45));
  sheet(false);
  if (lit > 0) {
    c.globalAlpha = alpha * lit;
    sheet(true);
  }
  c.globalAlpha = alpha;
}

const LAVA_H = 18;
function lavaShape(c: Ctx, w: number): void {
  c.beginPath();
  for (const [x, y] of [[5, 1], [w - 5, 1], [w - 1, 6.5], [w - 5, 13]]) c.lineTo(x, y);
  // Lumps hang under it here and there.
  const lumps = Math.max(1, Math.floor(w / 48));
  const step = (w - 16) / lumps;
  for (let i = lumps - 1; i >= 0; i--) {
    const middle = 8 + step * (i + 0.5);
    for (const [dx, y] of [[13, 13.5], [4, 17], [-5, 16.5], [-13, 13.5]]) c.lineTo(middle + dx, y);
  }
  c.lineTo(5, 13);
  c.lineTo(1, 6.5);
  c.closePath();
}
function lavaCracks(c: Ctx, w: number, roll: (a: number, b: number) => number): void {
  c.beginPath();
  c.moveTo(5, 5.5);
  for (let x = 5, down = true; x < w - 9; down = !down) {
    x = Math.min(w - 5, x + roll(8, 13));
    const y = down ? roll(9, 11.5) : roll(4, 6);
    c.lineTo(x, y);
    if (down && roll(0, 1) < 0.45) {
      c.lineTo(x + roll(-3, 3), 17);
      c.moveTo(x, y);
    }
  }
}
function hot(c: Ctx, bar: Bar, heat: number): void {
  const layer = (name: string, alpha: number, lines: [string, number][], rock = false): void => {
    if (alpha <= 0) return;
    const before = c.globalAlpha;
    c.globalAlpha = before * Math.min(1, alpha);
    picture(c, bar, name, LAVA_H, (p, w, roll) => {
      p.save();
      lavaShape(p, w);
      p.clip();
      if (rock) {
        p.fillStyle = shade(p, 0, LAVA_H, "#543d45", "#291c24");
        p.fillRect(0, 0, w, LAVA_H);
        p.fillStyle = "rgba(255,255,255,0.16)";
        p.fillRect(0, 1.8, w, 1.2);
      }
      lavaCracks(p, w, roll);
      for (const [color, width] of lines) outline(p, width, color);
      p.restore();
      if (!rock) return;
      lavaShape(p, w);
      p.lineJoin = "round";
      outline(p, 1.6);
    });
    c.globalAlpha = before;
  };
  // Orange by half the time, white-hot when it burns.
  layer("rock", 1, [["#cc3d1a", 2.4]], true);
  layer("warm", 0.35 + 1.3 * heat, [["#ff6b1f", 3], ["#ffb840", 1]]);
  layer("glow", (heat - 0.4) / 0.5, [["rgba(255,107,31,0.4)", 8], ["#ff6b1f", 4.6], ["#ffe685", 2.2]]);
}

function rock(c: Ctx, bar: Bar, wear: number): void {
  const slab = (name: string, gap: number, line: number): void => picture(c, bar, name, 15, (p, w, roll) => {
    p.beginPath();
    p.moveTo(4, 1);
    p.lineTo(w - 4, 1);
    p.lineTo(w - 1, 5);
    p.lineTo(w - 3, 9.5);
    for (let x = w - 8; x > 8; x -= roll(7, 13)) p.lineTo(x, roll(10, 14));
    p.lineTo(4, 10.5);
    p.lineTo(1, 5.5);
    p.closePath();
    p.fillStyle = shade(p, 0, 15, "#cca375", "#855c3b");
    p.fill();
    p.lineJoin = "round";
    outline(p, 1.6);
    p.save();
    p.clip();
    for (let i = 0; i < w / 5; i++) disc(p, roll(3, w - 4), roll(3, 12), roll(0.5, 1.1), i % 2 ? "rgba(255,255,255,0.22)" : "rgba(0,0,0,0.16)");
    p.fillStyle = "rgba(255,255,255,0.35)";
    p.fillRect(0, 2, w, 1.3);
    p.beginPath();
    for (let at = gap * 0.6 + roll(0, 5); at < w - 7; at += gap + roll(-3, 4)) {
      let x = at;
      p.moveTo(x, 0);
      for (let y = 0; y < 15; ) {
        const side = roll(0, 1) < 0.5 ? -1 : 1;
        x += side * roll(1.5, 4);
        y += roll(2.6, 4.4);
        p.lineTo(x, y);
        if (y > 3 && y < 8) {
          p.lineTo(x - side * roll(4, 7), y + roll(0.5, 2.5));
          p.moveTo(x, y);
        }
      }
    }
    outline(p, line, "#331f14");
    p.restore();
  });
  slab("whole", 30, 1.3);
  if (wear <= 0) return;
  // Half cracked at the first touch, so it is seen at once.
  const alpha = c.globalAlpha;
  c.globalAlpha = alpha * (0.5 + 0.5 * wear);
  slab("cracked", 13, 1.8);
  c.globalAlpha = alpha;
}

/** Wider as it gets lower, until it is still again: [width, height, seconds]. */
const WOBBLE = [[1, 1, 0], [1.04, 0.6, 0.06], [0.97, 1.3, 0.11], [1.025, 0.8, 0.1], [0.985, 1.14, 0.1], [1.01, 0.93, 0.09], [1, 1, 0.09]];
function wobble(since: number): [number, number] {
  let left = since;
  for (let i = 1; i < WOBBLE.length; i++) {
    const [w, h, time] = WOBBLE[i];
    if (left < time) {
      const t = left / time;
      const [w0, h0] = WOBBLE[i - 1];
      return [w0 + (w - w0) * t, h0 + (h - h0) * t];
    }
    left -= time;
  }
  return [1, 1];
}
function jelly(c: Ctx, bar: Bar, time: number, still: boolean, showsThrow: boolean): void {
  const h = 16;
  c.save();
  c.translate(0, 15);
  const [sx, sy] = still || bar.touchedAt === null ? [1, 1] : wobble(time - bar.touchedAt);
  c.save();
  c.translate((bar.w * (1 - sx)) / 2, 0);
  c.scale(sx, sy);
  c.translate(0, -h);
  picture(c, bar, "jelly", h, (p, w, roll) => {
    p.beginPath();
    p.moveTo(3, h);
    p.lineTo(3, 7);
    p.quadraticCurveTo(3, 0.8, 11, 0.8);
    p.lineTo(w - 11, 0.8);
    p.quadraticCurveTo(w - 3, 0.8, w - 3, 7);
    p.lineTo(w - 3, h);
    p.closePath();
    p.fillStyle = shade(p, 0, h, "rgba(255,138,204,0.94)", "rgba(245,87,171,0.94)");
    p.fill();
    outline(p, 1.5);
    for (let x = roll(10, 16); x < w - 9; x += roll(13, 22)) disc(p, x, roll(8, 12), roll(1.2, 2.3), "rgba(255,204,232,0.9)");
    p.beginPath();
    p.moveTo(10, 3.9);
    p.lineTo(w * 0.42, 3.9);
    p.moveTo(w * 0.42 + 6, 3.9);
    p.lineTo(w * 0.42 + 11, 3.9);
    p.lineCap = "round";
    outline(p, 2, "rgba(255,255,255,0.85)");
  });
  if (showsThrow) {
    // Which way it throws; two marks for the harder throw.
    c.translate(bar.w / 2, h / 2 + 1);
    c.rotate(-Math.PI / 2 + (bar.jellySide * Math.PI) / 4);
    chevrons(c, bar.jelly === "onto" ? [-3, 3] : [0], 0, 3.4, true);
    outline(c, 4, "#a3296b");
    outline(c, 2.2, "#ffffff");
  }
  c.restore();
  roundRect(c, 0.7, 0.7, bar.w - 1.4, 3.6, 2);
  c.fillStyle = "#a3296b";
  c.fill();
  outline(c, 1.4);
  c.restore();
}

function goo(c: Ctx, bar: Bar, time: number, still: boolean): void {
  const count = Math.max(2, Math.floor(bar.w / 34));
  for (let i = 0; i < count; i++) {
    const swell = still ? 1 : 1.07 + 0.28 * Math.sin((time * TAU) / (1.6 + 0.2 * (i % 3)) + i);
    c.save();
    c.translate(14 + ((bar.w - 28) * i) / (count - 1) - 7, 10);
    c.scale(1, [1, 0.65, 0.85][i % 3] * swell);
    c.beginPath();
    c.moveTo(0.8, 1.3);
    c.bezierCurveTo(4, 1.4, 5.1, 3, 5.1, 5.6);
    c.bezierCurveTo(2.6, 8.6, 4, 11.2, 7, 11.2);
    c.bezierCurveTo(10, 11.2, 11.4, 8.6, 8.9, 5.6);
    c.bezierCurveTo(8.9, 3, 10, 1.4, 13.2, 1.3);
    c.fillStyle = "#788c24";
    c.fill();
    outline(c, 1.2);
    c.restore();
  }
  pill(c, bar.w, BAR_H, shade(c, 0, BAR_H, "#bdd142", "#70851f"));
  c.fillStyle = "rgba(255,255,255,0.6)";
  for (let x = 9; x < bar.w - 16; x += 30) {
    c.fillRect(x, 2.4, 14, 1.8);
    c.fillRect(x + 19, 5.2, 2.6, 2.6);
  }
}

function saw(c: Ctx, bar: Bar, time: number, still: boolean): void {
  const side = 20;
  const count = Math.max(1, Math.round((bar.w - 8) / 17));
  for (let i = 0; i < count; i++) {
    const facing = i % 2 ? -1 : 1;
    drawBlade(c, ((i + 0.5) * bar.w) / count, 2, side, still ? 0 : ((time * TAU) / 5) * facing, facing);
  }
  drawStripes(c, 0, 0, bar.w, BAR_H, BAR_H / 2);
  roundRect(c, 0, 0, bar.w, BAR_H, BAR_H / 2);
  outline(c, 1.6);
}

/** What a bar's look depends on besides the bar. */
export type BarScene = Pick<GameEngine, "clock" | "wear" | "matchMode" | "blinkAlpha">;

/** Draws a bar with its left top corner at 0, 0. */
export function drawBar(c: Ctx, bar: Bar, run: BarScene, still: boolean): void {
  const time = run.clock;
  if (!bar.isGhost && bar.solid) {
    c.fillStyle = "rgba(0,0,0,0.18)";
    roundRect(c, 0, 2.5, bar.w, BAR_H, BAR_H / 2);
    c.fill();
  }
  const wear = run.wear(bar);
  if (bar.kind === "saw") return saw(c, bar, time, still);
  if (bar.kind === "hot") return hot(c, bar, wear);
  switch (bar.hurdle) {
    case "moving": return moving(c, bar);
    case "icy": return ice(c, bar, time, still);
    case "conveyor": return conveyor(c, bar, time, still);
    case "crumbling": {
      c.save();
      if (wear > 0 && !still) c.translate(Math.random() * 3 - 1.5, 0);
      rock(c, bar, wear);
      return c.restore();
    }
    case "bouncy": return jelly(c, bar, time, still, run.matchMode === null);
    case "sticky": return goo(c, bar, time, still);
    case "side": return pill(c, bar.w, BAR_H, "#8c9ed1");
    case "blinking":
      if (bar.isGhost) return ghost(c, bar, time, still);
      c.globalAlpha = run.blinkAlpha(bar);
      pill(c, bar.w, BAR_H, "#b885ff");
      c.globalAlpha = 1;
      return;
    default:
      roundRect(c, 0, 0, bar.w, BAR_H, BAR_H / 2);
      c.fillStyle = "#1a1a1c";
      c.fill();
      if (bar.kind === "narrow") outline(c, 2, "#f24f52");
  }
}
