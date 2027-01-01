/* The level map: a road through ten zones (LevelMapView). The picture is one canvas as tall as the screen that
   follows the scrolling; the levels are buttons over it. */
import { drawDecor, fillHills, ZONES } from "../draw/scene";
import { type Ctx, shade } from "../draw/shapes";
import { picture, reducedMotion } from "../draw/view";
import { HURDLE_TEXT } from "../rules/hurdles";
import { HURDLES, type Hurdle, level as mapLevel, LEVEL_COUNT, zoneNumber } from "../rules/levels";
import {
  costsHeart, HEART_REFILL_GEMS, fullHearts, isUnlocked, isZoneOpen, levelsPassed, lockReason, MAX_HEARTS,
  totalStars, zone, ZONE_COUNT, zoneLevels, zoneStars,
} from "../rules/progress";
import type { App } from "./app";
import { button, h, icon, type Icon } from "./dom";
import { bossGoals, everySecond, extraGoal, goalTiles, heartPrice, heartsText, menuIcon, setIcon, starGoals } from "./parts";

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
  /** A zone that opened with the pass. */
  zone?: number;
  /** What a last level or a last star made of the player. */
  title?: "Champion" | "Legend";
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
      !got && h("b", {}, n), l.boss && !got && h("small", {}, "BOSS"), l.boss && !got && h("span", { class: "node__crown" }, menuIcon("crown", 26)),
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
      h("span", { class: "pill pill--ring", role: "img", aria: { label: `${totalStars(map)} of ${LEVEL_COUNT * 3} stars` } }, menuIcon("star", 20), `${totalStars(map)} / ${LEVEL_COUNT * 3}`)),
    isZoneOpen(map, 2) && heartsBadge(app),
    h("button", { type: "button", class: "iconkey map__here", aria: { label: "Go to current level" }, onclick: () => show(current, true) }, icon("target")));

  const timers: number[] = [];
  /** After the walk: a new zone opens, then a title is earned or the next level's card comes up. */
  const arrive = async (to: MapArrival): Promise<void> => {
    if (to.zone) await zoneMoment(app, el, to.zone);
    if (!el.isConnected || app.hasPanel) return;
    if (to.title) {
      scroller.scrollTo({ top: ROAD_END, behavior: reducedMotion() ? "auto" : "smooth" });
      timers.push(window.setTimeout(() => titleCard(app, to.title!), reducedMotion() ? 0 : 1300));
    } else if (to.open) levelCard(app, current);
  };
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
      if (arrival) timers.push(window.setTimeout(() => void arrive(arrival), walks ? 1400 : 250));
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
  const text = !open ? `To open: Zone ${before}` : news ? `New at level ${news}: ${HURDLE_TEXT[hurdle].title}` : z === ZONE_COUNT ? "Every boss again, faster" : "Learn the ropes";
  // A tick takes the picture's place once it is enough.
  const count = (pic: "ball" | "star", have: number, of: number, tick = false): HTMLElement => {
    const done = tick && have >= of;
    return h("span", { class: `banner__count ${done ? "is-done" : ""}`, role: "img", aria: { label: `${pic === "ball" ? "Levels" : "Stars"} ${have} of ${of}` } }, menuIcon(done ? "check" : pic, 20), `${have} / ${of}`);
  };
  const counts = open ? [count("star", zoneStars(map, z), zoneLevels(z).length * 3)]
    : [count("ball", zoneLevels(before).filter((n) => map[n]).length, zoneLevels(before).length, true), count("star", zoneStars(map, before), info.starsToEnter, true)];
  return h("div", { class: `banner ${open ? "" : "is-locked"}`, style: { top: `${zoneTop(z) + header(z) - 130}px` } },
    h("h2", { style: open ? { background: ZONES[z - 1].ribbon ?? ZONES[z - 1].ground } : {} }, icon(open ? "flag" : "lock", 16), `Zone ${z} · ${ZONES[z - 1].name}`),
    h("div", { class: "banner__card" }, h("p", {}, text), h("div", {}, ...counts)));
}

/** The lock rattles and the zone opens over the whole map. Two seconds, or until a tap. */
function zoneMoment(app: App, map: HTMLElement, z: number): Promise<void> {
  const look = ZONES[z - 1];
  app.sound.play("win");
  return new Promise((done) => {
    const el = h("button", { type: "button", class: "zoneopen", aria: { label: `Zone ${z} unlocked: ${look.name}` }, style: { background: `linear-gradient(${look.top}, ${look.bottom})` } },
      h("span", { class: "zoneopen__pictures" }, menuIcon("lock", 110), menuIcon("map", 130)), h("span", { class: "zoneopen__name" }, `Zone ${z}: ${look.name}`));
    const end = (): void => {
      clearTimeout(timer);
      el.remove();
      done();
    };
    const timer = setTimeout(end, 2400);
    el.onclick = end;
    map.append(el);
    el.focus({ preventScroll: true });
  });
}

function titleCard(app: App, title: "Champion" | "Legend"): void {
  const legend = title === "Legend";
  app.sound.play("win");
  app.openPanel(`You are ${legend ? "a" : "the"} ${title}`, [
    h("div", { class: "trophy" }, icon("trophy", 84)),
    h("h2", { class: "is-gold" }, legend ? "You are a Legend!" : "You are the Champion!"),
    h("p", {}, legend ? `All ${LEVEL_COUNT} levels with all ${LEVEL_COUNT * 3} ★. Nobody plays it better.` : `You passed all ${LEVEL_COUNT} levels. Earn all ${LEVEL_COUNT * 3} ★ to become a Legend.`),
    button({ text: "Continue", kind: "go", run: () => app.closePanel() }),
  ], { confetti: true, close: () => app.closePanel() });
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

function heartsBadge(app: App): HTMLElement {
  const el = h("button", { type: "button", class: "hearts", onclick: () => heartsSheet(app) });
  const heart = menuIcon("heart", 22);
  const number = h("b");
  const time = h("small");
  el.append(heart, number, time);
  everySecond(el, () => {
    const { count, next } = heartsText(app);
    setIcon(heart, count ? "heart" : "heart-off");
    number.textContent = String(count);
    time.textContent = next ?? "";
    el.ariaLabel = `${count} of ${MAX_HEARTS} hearts${next ? `, next in ${next}` : ""}`;
  });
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
  const title = h("h2", { class: "is-red" });
  app.openPanel("Hearts", [
    h("div", { class: "bigheart" }, menuIcon("heart", 54)), title, line,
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

/** One symbol for each kind of special bar, as in the app. */
const symbol = (name: Icon, color: string, big = false): HTMLElement => h("span", { class: `symbol ${big ? "symbol--big" : ""}`, style: { background: color } }, icon(name, big ? 28 : 19));
const BLUE = "#2e8fd0";

/** What a level asks for, in pictures. A tap on one explains it (LevelCard). */
function levelCard(app: App, n: number): void {
  const { map } = app.save;
  const l = mapLevel(n);
  const got = map[n] ?? 0;
  const locked = lockReason(map, n);
  const costs = !locked && costsHeart(map, n);
  const percent = (v: number): string => `+${Math.round(v * 100)}%`;
  const news = (pic: HTMLElement, title: string, text: string): HTMLElement => h("div", { class: "news" }, pic, h("p", {}, h("b", {}, title), h("br"), text));
  const hurdles = HURDLES.filter((kind) => l.hurdles[kind]);
  const fresh = l.rematchOf !== null
    ? [news(symbol("again", "#ee4b52", true), `Boss ${l.rematchOf} again`, `${percent(l.extraSpeed)} speed, ${percent(l.extraBars)} bars`),
      l.sawShare > 0 && news(symbol("gear", "#8f0f1c", true), "Saw bars", "Never land on them. Drop past the open side.")]
    : l.newHurdle ? [news(symbol(l.newHurdle, BLUE, true), `New: ${HURDLE_TEXT[l.newHurdle].title}`, HURDLE_TEXT[l.newHurdle].hint)]
    : [hurdles.length > 0 && h("div", { class: "symbols" }, ...hurdles.map((kind) => h("span", { role: "img", title: HURDLE_TEXT[kind].title, aria: { label: HURDLE_TEXT[kind].title } },
      symbol(kind, BLUE), hurdles.length <= 2 && h("b", {}, HURDLE_TEXT[kind].title))))];
  app.openPanel(`Level ${n}`, [
    h("div", { class: "cardtop" }, h("h2", { class: l.boss ? "is-red" : "" }, `${l.boss ? "Boss" : "Level"} ${n}`), h("span", { class: "barpill" }, menuIcon("ball", 21), `${l.goalBars} bars`)),
    ...fresh,
    ...goalTiles([{ goals: starGoals(l, got) }, { goals: bossGoals(l, map), boss: true }], extraGoal(n, got === 3), costs ? "Pass and your heart comes back" : ""),
    locked ? h("p", { class: "lockline" }, menuIcon("lock", 28), locked)
      : button({ text: got ? "Play Again" : "Start", kind: "go", extra: costs ? heartPrice() : undefined, run: () => app.playLevel(n) }),
  ], { close: () => app.closePanel(), sheet: true });
}
