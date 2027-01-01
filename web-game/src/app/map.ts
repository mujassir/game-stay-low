/* The level map: a road through ten zones (LevelMapView). The picture is one canvas as tall as the screen that
   follows the scrolling; the levels are buttons over it. */
import { drawDecor, fillHills, ZONES } from "../draw/scene";
import { type Ctx, shade } from "../draw/shapes";
import { picture, reducedMotion } from "../draw/view";
import { swatch } from "../draw/swatch";
import { HURDLE_TEXT } from "../rules/hurdles";
import { HURDLES, type Hurdle, level as mapLevel, LEVEL_COUNT, zoneNumber } from "../rules/levels";
import {
  costsHeart, HEART_REFILL, HEART_REFILL_GEMS, fullHearts, isUnlocked, isZoneOpen, levelsPassed, lockReason, MAX_HEARTS, settleHearts,
  totalStars, zone, ZONE_COUNT, zoneLevels, zonePassed, zoneStars,
} from "../rules/progress";
import { bonusGems, starGoal, threeStarPercent } from "../rules/stars";
import type { App } from "./app";
import { button, clock, h, icon, stars } from "./dom";

const WIDTH = 390;
/** Above a zone's first level. Zone 1 also leaves room for the bar at the top of the page. */
const header = (z: number): number => (z === 1 ? 215 : 150);
const ROW = 96;
const FINALE = 420;

const TOPS = Array.from({ length: ZONE_COUNT }, () => 0);
for (let z = 1; z < ZONE_COUNT; z++) TOPS[z] = TOPS[z - 1] + header(z) + zoneLevels(z).length * ROW;
const zoneTop = (z: number): number => TOPS[z - 1];
const zoneHeight = (z: number): number => header(z) + zoneLevels(z).length * ROW;
const ROAD_END = zoneTop(ZONE_COUNT) + zoneHeight(ZONE_COUNT);
/** Where a level is on the map, in points. */
export function place(n: number): { x: number; y: number } {
  const z = zoneNumber(n);
  return { x: WIDTH * (0.5 + 0.3 * Math.sin(1.15 * n)), y: zoneTop(z) + header(z) + (n - zone(z).first + 0.5) * ROW };
}

function road(to: number): Path2D {
  const path = new Path2D();
  const first = place(1);
  path.moveTo(first.x, first.y);
  for (let n = 2; n <= to; n++) {
    const a = place(n - 1);
    const b = place(n);
    const middle = (a.y + b.y) / 2;
    path.bezierCurveTo(a.x, middle, b.x, middle, b.x, b.y);
  }
  return path;
}

export interface MapArrival {
  /** The level that was next before the pass. */
  from: number;
  /** Open the next level's card after the walk. */
  open: boolean;
}

export function mapScreen(app: App, arrival?: MapArrival): { el: HTMLElement; ready(): void; stop(): void } {
  const { map } = app.save;
  const height = app.field.height;
  const current = app.currentLevel;
  const canvas = h("canvas", { class: "map__picture", aria: { hidden: "true" } });
  const scale = Math.min(3, Math.max(1, devicePixelRatio));
  canvas.width = WIDTH * scale;
  canvas.height = height * scale;
  canvas.style.height = `${height}px`;
  const c = canvas.getContext("2d")!;
  const all = road(LEVEL_COUNT);
  const walked = road(current);

  const scroller = h("div", { class: "map__scroll", tabIndex: 0, role: "region", aria: { label: "Level map" } });
  const world = h("div", { class: "map__world", style: { height: `${ROAD_END + FINALE}px` } }, canvas);

  const draw = (): void => {
    const top = scroller.scrollTop;
    c.setTransform(scale, 0, 0, scale, 0, 0);
    c.clearRect(0, 0, WIDTH, height);
    c.translate(0, -top);
    for (let z = 1; z <= ZONE_COUNT; z++) if (zoneTop(z) < top + height && zoneTop(z) + zoneHeight(z) > top) drawMapZone(c, z);
    if (ROAD_END < top + height) {
      c.fillStyle = shade(c, ROAD_END, FINALE, "#1b1440", "#3a2f7d");
      c.fillRect(0, ROAD_END, WIDTH, FINALE);
      for (let i = 0; i < 40; i++) {
        c.fillStyle = `rgba(255,255,255,${0.3 + 0.5 * ((Math.sin(i * 7) + 1) / 2)})`;
        c.fillRect((i * 97) % WIDTH, ROAD_END + ((i * 61) % FINALE), 2, 2);
      }
    }
    c.lineCap = "round";
    const stroke = (path: Path2D, width: number, color: string, dash: number[] = []): void => {
      c.setLineDash(dash);
      c.strokeStyle = color;
      c.lineWidth = width;
      c.stroke(path);
    };
    stroke(all, 30, "rgba(0,0,0,0.16)");
    stroke(all, 22, "#fff5db");
    stroke(all, 5, "#ccb88f", [3, 12]);
    stroke(walked, 14, "#ffc733");
    stroke(walked, 4, "rgba(255,255,255,0.45)", [10, 14]);
    c.setLineDash([]);
    for (let z = 2; z <= ZONE_COUNT; z++) {
      if (isZoneOpen(map, z) || zoneTop(z) > top + height || zoneTop(z) + zoneHeight(z) < top) continue;
      c.fillStyle = shade(c, zoneTop(z), zoneHeight(z), "rgba(255,255,255,0.7)", "rgba(255,255,255,0.45)");
      c.fillRect(0, zoneTop(z), WIDTH, zoneHeight(z));
    }
  };
  let asked = 0;
  scroller.addEventListener("scroll", () => {
    cancelAnimationFrame(asked);
    asked = requestAnimationFrame(draw);
  });

  for (let z = 1; z <= ZONE_COUNT; z++) world.append(banner(app, z));
  const nodes = new Map<number, HTMLElement>();
  for (let n = 1; n <= LEVEL_COUNT; n++) {
    const l = mapLevel(n);
    const { x, y } = place(n);
    const got = map[n] ?? 0;
    const open = isUnlocked(map, n);
    const state = got ? "passed" : n === current && open ? "current" : open ? "open" : "locked";
    const label = `${l.boss ? "Boss, level" : "Level"} ${n}${got ? `, passed, ${got} of 3 stars` : state === "current" ? ", next to play" : open ? "" : ", locked"}`;
    const node = h("button", { type: "button", class: `node node--${state} ${l.boss ? "node--boss" : ""}`, style: { left: `${x}px`, top: `${y}px` }, aria: { label }, onclick: () => levelCard(app, n) },
      got ? icon("tick", 24) : state === "locked" ? icon("lock", 13) : null,
      !got && h("b", {}, n), l.boss && !got && h("small", {}, "BOSS"),
      got > 0 && h("span", { class: "node__stars", aria: { hidden: "true" } }, ...[1, 2, 3].map((i) => h("i", { class: i <= got ? "on" : "" }, "★"))));
    nodes.set(n, node);
    world.append(node);
  }

  const marker = h("div", { class: "map__marker", aria: { hidden: "true" } }, picture("ball", 30));
  const stand = (n: number): void => {
    const { x, y } = place(n);
    marker.style.left = `${x}px`;
    marker.style.top = `${y - (mapLevel(n).boss ? 58 : 48)}px`;
  };
  world.append(marker, finale(app));
  scroller.append(world);

  const show = (n: number, smooth: boolean): void =>
    scroller.scrollTo({ top: place(n).y - height / 2, behavior: smooth && !reducedMotion() ? "smooth" : "auto" });
  const el = h("section", { class: "map" }, scroller,
    h("header", { class: "bar bar--map" },
      h("button", { type: "button", class: "iconkey", aria: { label: "Back" }, onclick: () => app.go("home") }, icon("back")),
      h("div", {}, h("h1", {}, "Map"), h("small", {}, `${levelsPassed(map)} / ${LEVEL_COUNT} passed`)),
      h("span", { class: "pill pill--ring", role: "img", aria: { label: `${totalStars(map)} of ${LEVEL_COUNT * 3} stars` } }, `★ ${totalStars(map)} / ${LEVEL_COUNT * 3}`)),
    isZoneOpen(map, 2) && heartsBadge(app),
    h("button", { type: "button", class: "iconkey map__here", aria: { label: "Go to current level" }, onclick: () => show(current, true) }, icon("target")));

  const timers: number[] = [];
  return {
    el,
    ready() {
      const walks = !!arrival && arrival.from !== current && !reducedMotion();
      stand(walks ? arrival.from : current);
      show(walks ? arrival.from : current, false);
      draw();
      if (walks) {
        timers.push(window.setTimeout(() => {
          marker.classList.add("is-walking");
          stand(current);
          show(current, true);
        }, 350));
      }
      if (arrival?.open) timers.push(window.setTimeout(() => levelCard(app, current), walks ? 1400 : 250));
    },
    stop() {
      timers.forEach((t) => clearTimeout(t));
      cancelAnimationFrame(asked);
    },
  };
}

function drawMapZone(c: Ctx, z: number): void {
  const look = ZONES[z - 1];
  const top = zoneTop(z);
  const tall = zoneHeight(z);
  c.fillStyle = shade(c, top, tall, look.top, look.bottom);
  c.fillRect(0, top, WIDTH, tall);
  const count = zoneLevels(z).length + 2;
  c.globalAlpha = 0.85;
  for (let i = 0; i < count; i++) {
    const seed = 97 * i + 31 * z;
    const jitter = (Math.sin(seed) + 1) / 2;
    const [kind, color] = look.decor[(i + z) % look.decor.length];
    drawDecor(c, kind, WIDTH * ((i % 2 ? 0.86 : 0.04) + 0.1 * jitter), top + ((i + 0.5) * tall) / count, 22 + 20 * ((Math.cos(1.7 * seed) + 1) / 2), color);
  }
  c.globalAlpha = 0.55;
  c.save();
  c.translate(0, top + tall - 70);
  fillHills(c, WIDTH, 0, 70, 3, z, look.ground);
  c.globalAlpha = 1;
  fillHills(c, WIDTH, 20, 50, 2, z * 2.1, look.ground);
  c.restore();
  c.globalAlpha = 1;
}

/** What a zone brings, from Zone 2 to 9. */
const zoneHurdle = (z: number): Hurdle | null => (z >= 2 && z <= 9 ? HURDLES[z - 2] : null);

function banner(app: App, z: number): HTMLElement {
  const { map } = app.save;
  const open = isZoneOpen(map, z);
  const info = zone(z);
  const before = z - 1;
  const hurdle = zoneHurdle(z);
  const news = hurdle && zoneLevels(z).find((n) => mapLevel(n).newHurdle === hurdle);
  const need = info.starsToEnter;
  const text = !open
    ? zonePassed(map, before) ? `Needs ★ ${need} from Zone ${before}: ${need - zoneStars(map, before)} more to go`
      : `Pass every level of Zone ${before}, and earn ★ ${need} there (${zoneStars(map, before)} so far)`
    : z === 1 ? "Learn the ropes. No bosses here." : news ? `New at level ${news}: ${HURDLE_TEXT[hurdle].title}` : "Every boss again: faster, with more bars";
  return h("div", { class: `banner ${open ? "" : "is-locked"}`, style: { top: `${zoneTop(z) + header(z) - 130}px` } },
    h("h2", { style: open ? { background: ZONES[z - 1].ribbon ?? ZONES[z - 1].ground } : {} }, !open && icon("lock", 16), `Zone ${z} · ${ZONES[z - 1].name}`),
    h("p", {}, h("b", {}, `★ ${zoneStars(map, z)} / ${zoneLevels(z).length * 3}`), h("br"), text));
}

function finale(app: App): HTMLElement {
  const { map } = app.save;
  const champion = levelsPassed(map) === LEVEL_COUNT;
  const legend = totalStars(map) === LEVEL_COUNT * 3;
  const [title, text] = legend ? ["You are a Legend!", "Every level, every star. Nobody plays it better."]
    : champion ? ["You are the Champion!", `Every level passed. Earn all ${LEVEL_COUNT * 3} ★ to become a Legend.`]
    : ["The Champion's Trophy", `Pass all ${LEVEL_COUNT} levels to become the Champion.`];
  return h("div", { class: `finale ${champion ? "is-won" : ""}`, style: { top: `${ROAD_END}px`, height: `${FINALE}px` } }, icon("trophy", 92), h("div", {}, h("h2", {}, title), h("p", {}, text)));
}

/** Hearts and the time to the next one, kept up to date while shown. */
function heartsText(app: App): { count: number; next: string | null } {
  const now = Date.now();
  const hearts = settleHearts(app.save.hearts, now);
  return { count: hearts.count, next: hearts.since === null ? null : clock(Math.ceil((hearts.since + HEART_REFILL - now) / 1000)) };
}
function everySecond(el: HTMLElement, update: () => void): void {
  update();
  const timer = setInterval(() => (el.isConnected ? update() : clearInterval(timer)), 1000);
}
function heartsBadge(app: App): HTMLElement {
  const el = h("button", { type: "button", class: "hearts", onclick: () => heartsSheet(app) });
  // Not in the page yet on the first update, so the timer starts a moment later.
  const update = (): void => {
    const { count, next } = heartsText(app);
    el.replaceChildren(icon("heart", 20), h("b", {}, count), ...(next ? [h("small", {}, next)] : []));
    el.ariaLabel = `${count} of ${MAX_HEARTS} hearts${next ? `, next in ${next}` : ""}`;
  };
  update();
  setTimeout(() => everySecond(el, update), 0);
  return el;
}

export function heartsSheet(app: App): void {
  const line = h("p", { class: "near" });
  const refill = button({
    text: "Refill", kind: "go", price: { kind: "gem", cost: HEART_REFILL_GEMS }, off: app.save.gems < HEART_REFILL_GEMS && `You have ${app.save.gems} gems`,
    run: () => {
      app.change((s) => {
        s.gems -= HEART_REFILL_GEMS;
        s.hearts = fullHearts();
      });
      app.go("map");
    },
  });
  const title = h("h2");
  app.openPanel("Hearts", [
    h("div", { class: "bigheart" }, icon("heart", 44)), title, line,
    h("p", { class: "small" }, "New levels from Zone 2 cost a heart. Pass the level and you get it back. Replays are free."),
    refill,
    button({ text: "Play Arcade", run: () => app.playArcade() }),
    button({ text: "Back to the map", run: () => app.go("map") }),
  ], { close: () => app.go("map") });
  everySecond(line, () => {
    const { count, next } = heartsText(app);
    title.textContent = count ? "Hearts" : "Out of hearts";
    line.textContent = count ? `${count} of ${MAX_HEARTS} hearts${next ? ` · next in ${next}` : ""}` : `Next heart in ${next}`;
    refill.hidden = count === MAX_HEARTS;
  });
}

function levelCard(app: App, n: number): void {
  const { map } = app.save;
  const l = mapLevel(n);
  const got = map[n] ?? 0;
  const locked = lockReason(map, n);
  const goal = starGoal(n);
  const rule = (name: string, text: string): HTMLElement => h("li", {}, h("b", {}, name), h("span", {}, text));
  const note = (pic: HTMLElement, title: string, text: string): HTMLElement => h("div", { class: "card card--row" }, pic, h("p", {}, h("b", {}, title), h("br"), text));
  const hurdles = HURDLES.filter((kind) => l.hurdles[kind]);
  const percent = (v: number): string => `+${Math.round(v * 100)}%`;
  app.openPanel(`Level ${n}`, [
    h("h2", { class: l.boss ? "is-flame" : "" }, l.boss ? `Boss · Level ${n}` : `Level ${n}`),
    h("p", { class: "small" }, `Zone ${l.zone} · ${ZONES[l.zone - 1].name}`),
    h("p", { class: "near" }, stars(got), ` ${l.goalBars} bars`),
    l.rematchOf !== null && h("p", { class: "near is-flame" }, `Boss ${mapLevel(l.rematchOf).boss} again: ${percent(l.extraSpeed)} speed, ${percent(l.extraBars)} bars`),
    l.sawShare > 0 && note(swatch({ kind: "saw" }), "Saw bars", "Never land on them. Drop past the open side."),
    l.newHurdle ? note(swatch({ hurdle: l.newHurdle }), `New: ${HURDLE_TEXT[l.newHurdle].title}`, HURDLE_TEXT[l.newHurdle].hint)
      : hurdles.length > 0 && h("div", { class: "swatches", role: "img", aria: { label: hurdles.map((k) => HURDLE_TEXT[k].title).join(", ") } }, ...hurdles.map((hurdle) => swatch({ hurdle }, 40))),
    h("ul", { class: "card rules" },
      rule("★", "Pass the level"), rule("★★", "Collect 50% of the rings"),
      rule("★★★", `${threeStarPercent(n)}% of the rings, no resume${goal ? `, ${goal.text}` : ""}`),
      l.boss && rule("Boss", "★★ or more doubles the rings and gems you collect"),
      l.boss && !got && rule("Bonus", `★★★ first try: +${bonusGems(l.boss)} gems`),
      l.boss && rule("Saw", "The saw rises in waves")),
    locked ? h("p", { class: "near" }, icon("lock", 16), ` ${locked}`) : button({ text: got ? "Play Again" : "Start", kind: "go", run: () => app.playLevel(n) }),
    !locked && costsHeart(map, n) && h("p", { class: "small" }, "♥ Costs 1 heart · back when you pass"),
  ], { close: () => app.closePanel(), sheet: true });
}

