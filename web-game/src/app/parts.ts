/* The level and Arcade panels' picture pieces: icons, goals, the ring meter, hearts (LevelGoals.swift, MenuLook.swift). */
import { drawSaw } from "../draw/shapes";
import { paint, reducedMotion } from "../draw/view";
import type { MapLevel } from "../rules/levels";
import { HEART_REFILL, type MapStars, MAX_HEARTS, settleHearts } from "../rules/progress";
import { bonusGems, starGoal, type StarIcon, threeStarPercent, threeStarShare } from "../rules/stars";
import type { App } from "./app";
import { clock, fmt, h } from "./dom";

// The app's own drawings: MenuIcons and HomeIcons in its Assets.
const FILES = import.meta.glob<string>("../icons/*.svg", { eager: true, query: "?url", import: "default" });
export type MenuIcon = StarIcon | "ball" | "check" | "crown" | "gem" | "heart" | "heart-off" | "lock" | "map" | "replay" | "star" | "star-lost" | "star-off";
const address = (name: MenuIcon): string => FILES[`../icons/${name}.svg`];
/** Fetched once at the start, so a panel never comes up with empty places. */
export function loadIcons(): void {
  for (const file of Object.values(FILES)) new Image().src = file;
}
export const menuIcon = (name: MenuIcon, size: number): HTMLImageElement =>
  h("img", { class: "mi", src: address(name), alt: "", draggable: false, style: { height: `${size}px` } });
/** Changes the picture only when it is another one: the HUD asks for every frame. */
export function setIcon(img: HTMLImageElement, name: MenuIcon): void {
  if (img.dataset.icon === name) return;
  img.dataset.icon = name;
  img.src = address(name);
}

export const starRow = (count: number, size: number, of = count): HTMLElement =>
  h("span", { class: "starrow", aria: { hidden: "true" } }, ...Array.from({ length: of }, (_, i) => menuIcon(i < count ? "star" : "star-off", size)));

/** What a star asks for, or a boss gives: a picture and a word. A tap explains it. */
interface Goal {
  stars: number;
  pictures: MenuIcon[] | "saw";
  word: string;
  meaning: string;
  done?: boolean;
}
export function starGoals(level: MapLevel, earned: number): Goal[] {
  const percent = threeStarPercent(level.number);
  const more = starGoal(level.number);
  return [
    { stars: 1, pictures: ["check"], word: "Finish", meaning: "Reach the finish", done: earned >= 1 },
    { stars: 2, pictures: ["ring"], word: "50%", meaning: "Collect half of the rings", done: earned >= 2 },
    { stars: 3, pictures: ["ring", "no-resume"], word: `${percent}%`, meaning: `${percent}% of the rings without a resume${more ? `, and ${more.short}` : ""}`, done: earned >= 3 },
  ];
}
export function bossGoals(level: MapLevel, map: MapStars): Goal[] {
  if (!level.boss) return [];
  const gems = bonusGems(level.boss);
  return [
    { stars: 2, pictures: ["ring", "gem"], word: "Loot ×2", meaning: "Double the rings and gems you collect" },
    ...(map[level.number] ? [] : [{ stars: 3, pictures: ["gem"], word: `+${gems}`, meaning: `${gems} gems on your first pass` } satisfies Goal]),
    { stars: 0, pictures: "saw", word: "Saw waves", meaning: "The saw rises and falls in waves" },
  ];
}
/** Rows of goals over one line that explains the one tapped; `usual` is there while none is. */
export function goalTiles(rows: { goals: Goal[]; boss?: boolean }[], between: HTMLElement | null, usual: string): HTMLElement[] {
  const line = h("p", { class: "explain", role: "status" }, usual);
  line.hidden = !usual;
  const keys: HTMLElement[] = [];
  const explain = (key: HTMLElement, goal: Goal): void => {
    const on = key.ariaPressed !== "true";
    for (const k of keys) k.ariaPressed = String(k === key && on);
    line.textContent = on ? goal.meaning : usual;
    line.hidden = !line.textContent;
  };
  const made = rows.filter(({ goals }) => goals.length).map(({ goals, boss }) => h("div", { class: `goals ${boss ? "goals--boss" : ""}` }, ...goals.map((goal) => {
    const spoken = `${goal.stars ? `${goal.stars} ${goal.stars === 1 ? "star" : "stars"}: ` : ""}${goal.meaning}${goal.done ? ", done" : ""}`;
    const key = h("button", { type: "button", class: `goal ${goal.done ? "is-done" : ""}`, aria: { label: spoken, pressed: "false" } },
      goal.stars ? starRow(goal.stars, 19) : h("span", { class: "starrow" }),
      h("span", { class: "goal__picture" }, ...(goal.pictures === "saw" ? [risingSaw()] : goal.pictures.map((p, _, all) => menuIcon(p, all.length > 1 ? 31 : 37)))),
      h("b", {}, goal.word));
    key.onclick = () => explain(key, goal);
    keys.push(key);
    return key;
  })));
  return [made[0], ...(between ? [between] : []), ...made.slice(1), line];
}
const risingSaw = (): HTMLElement => h("span", { class: "minisaw" }, paint([66, 30], (c) => drawSaw(c, 66, 30, 0, 0)));

/** The extra goal of some levels' third star. */
export function extraGoal(number: number, done: boolean): HTMLElement | null {
  const goal = starGoal(number);
  return goal && h("div", { class: `extragoal ${done ? "is-done" : ""}`, role: "img", aria: { label: `3 stars also need ${goal.text}` } },
    starRow(3, 17), menuIcon(goal.icon, 27), h("b", {}, goal.short[0].toUpperCase() + goal.short.slice(1)));
}

/** How much of the rings came in, with a star at each share that earns one. */
export function ringMeter(level: number, share: number): HTMLElement {
  const percent = Math.floor(share * 100 + 1e-6);
  const mark = (at: number): HTMLElement => h("span", { class: "ringmeter__mark", style: { left: `${at * 100}%` } }, menuIcon(share >= at - 1e-9 ? "star" : "star-off", 20));
  return h("div", { class: "ringmeter", role: "img", aria: { label: `Rings ${percent} percent` } },
    h("span", { class: "ringmeter__road" }, h("i", { style: { width: `max(28px, ${Math.min(1, share) * 100}%)` } }), h("span", {}, menuIcon("ring", 20), h("b", {}, `${percent}%`))),
    mark(0.5), mark(threeStarShare(level)));
}

/** The ball as far along the road as the run got. */
export const ballTrack = (share: number): HTMLElement =>
  h("div", { class: "balltrack", aria: { hidden: "true" }, style: { "--share": String(Math.min(1, Math.max(0, share))) } }, h("i"), menuIcon("ball", 30));

/** Hearts and the time to the next one, kept up to date while shown. */
export function heartsText(app: App): { count: number; next: string | null } {
  const now = Date.now();
  const hearts = settleHearts(app.save.hearts, now);
  return { count: hearts.count, next: hearts.since === null ? null : clock(Math.ceil((hearts.since + HEART_REFILL - now) / 1000)) };
}
/** Starts a moment later, when `el` is in the page. */
export function everySecond(el: HTMLElement, update: () => void): void {
  update();
  setTimeout(() => {
    const timer = setInterval(() => (el.isConnected ? update() : clearInterval(timer)), 1000);
  }, 0);
}
/** Five hearts and the time to the next; the one just lost flies off. */
export function heartsRow(app: App): HTMLElement {
  const pictures = Array.from({ length: MAX_HEARTS }, () => menuIcon("heart", 30));
  const lost = menuIcon("heart", 30);
  lost.classList.add("is-lost");
  const time = h("small");
  const { count: left } = heartsText(app);
  const el = h("div", { class: "heartsrow", role: "img" },
    h("div", {}, ...pictures.map((p, i) => h("span", {}, p, i === left && !reducedMotion() && lost))), time);
  everySecond(el, () => {
    const { count, next } = heartsText(app);
    pictures.forEach((p, i) => setIcon(p, i < count ? "heart" : "heart-off"));
    time.textContent = next ? `◷ ${next}` : "";
    el.ariaLabel = `${count} of ${MAX_HEARTS} hearts left${next ? `, next in ${next}` : ""}`;
  });
  return el;
}

/** On a key that costs a heart. */
export const heartPrice = (): HTMLElement => h("span", { class: "heartprice", role: "img", aria: { label: "costs 1 heart, given back when you pass" } }, menuIcon("heart", 26), "1");

export const pictureKey = (name: MenuIcon, label: string, run: () => void): HTMLElement =>
  h("button", { type: "button", class: "key key--picture", aria: { label }, title: label, onclick: run }, menuIcon(name, 36));

export const gain = (kind: "ring" | "gem", amount: number): HTMLElement =>
  h("span", { class: `gain gain--${kind}` }, menuIcon(kind, 32), h("b", {}, `+${fmt(amount)}`));

/** Runs a number up, or sets it where motion is off. */
export function countUp(el: HTMLElement, from: number, to: number, delay: number, time = 550): void {
  if (reducedMotion() || from === to) {
    el.textContent = fmt(to);
    return;
  }
  el.textContent = fmt(from);
  const start = performance.now() + delay;
  const tick = (now: number): void => {
    const t = Math.min(1, Math.max(0, (now - start) / time));
    el.textContent = fmt(from + (to - from) * (1 - (1 - t) ** 2));
    if (t < 1 && el.isConnected) requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
}
