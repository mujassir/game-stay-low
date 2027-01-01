/* Small helpers to build the pages. Text always goes in as text, never as HTML. */
import { picture } from "../draw/view";

type Child = Node | string | number | null | undefined | false;
type Props<K extends keyof HTMLElementTagNameMap> = Partial<Omit<HTMLElementTagNameMap[K], "style" | "children">> & {
  class?: string;
  style?: Record<string, string>;
  aria?: Record<string, string>;
  data?: Record<string, string>;
  role?: string;
};

export function h<K extends keyof HTMLElementTagNameMap>(tag: K, props: Props<K> = {}, ...children: Child[]): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag);
  const { class: name, style, aria, data, role, ...rest } = props;
  Object.assign(el, rest);
  if (name) el.className = name;
  if (role) el.setAttribute("role", role);
  for (const [k, v] of Object.entries(style ?? {})) el.style.setProperty(k, v);
  for (const [k, v] of Object.entries(aria ?? {})) el.setAttribute(`aria-${k}`, v);
  for (const [k, v] of Object.entries(data ?? {})) el.dataset[k] = v;
  el.append(...children.filter((c): c is Node | string | number => c !== null && c !== undefined && c !== false).map((c) => (typeof c === "number" ? String(c) : c)));
  return el;
}

export const fmt = (n: number): string => Math.round(n).toLocaleString("en-US");
export const clock = (seconds: number): string => `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, "0")}`;
export const plural = (n: number, one: string, many = `${one}s`): string => `${fmt(n)} ${n === 1 ? one : many}`;

const ICONS = {
  back: "M15 5l-7 7 7 7",
  close: "M6 6l12 12M18 6L6 18",
  gear: "M12 8.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7zM12 3v2.5M12 18.5V21M3 12h2.5M18.5 12H21M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M18.4 5.6l-1.8 1.8M7.4 16.6l-1.8 1.8",
  help: "M9 9a3 3 0 1 1 4.5 2.6c-1 .6-1.5 1.2-1.5 2.4M12 17.5v.1",
  map: "M4 6l5-2 6 2 5-2v14l-5 2-6-2-5 2zM9 4v14M15 6v14",
  endless: "M12 4v15M6 13l6 6 6-6",
  versus: "M8 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM16.5 12a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5zM3 19c.5-3 2.5-4.5 5-4.5s4.5 1.5 5 4.5M15 15c3 0 5 1.3 5.5 4",
  practice: "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8z",
  heart: "M12 20C5 15 3 11.5 3 8.5A4.5 4.5 0 0 1 12 7a4.5 4.5 0 0 1 9 1.5c0 3-2 6.5-9 11.5z",
  lock: "M7 11V8a5 5 0 0 1 10 0v3M5.5 11h13v9h-13z",
  tick: "M5 12.5l4.5 4.5L19 7.5",
  target: "M12 5a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM12 2v4M12 18v4M2 12h4M18 12h4",
  flag: "M6 21V4M6 5h12l-3 4 3 4H6",
  again: "M4 12a8 8 0 0 1 14-5.3L20 9M20 4v5h-5M20 12a8 8 0 0 1-14 5.3L4 15M4 20v-5h5",
  side: "M4 4v16M21 12H9M14 7l-5 5 5 5",
  icy: "M12 2.5v19M3.8 7.2l16.4 9.6M20.200 7.2L3.800 16.8M9.500 4.500l2.500 2.500 2.500-2.500M9.500 19.500l2.500-2.500 2.500 2.500",
  bouncy: "M12 3v18M7.500 7.500L12 3l4.500 4.500M7.500 16.500L12 21l4.500-4.500",
  moving: "M3 12h18M7.500 7.500L3 12l4.500 4.500M16.500 7.500L21 12l-4.500 4.500",
  crumbling: "M4 4h16v16H4zM13 4l-3 6 4 3-3 7",
  sticky: "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z",
  blinking: "M3 12c2.500-4 5.500-6 9-6s6.500 2 9 6c-2.500 4-5.500 6-9 6s-6.500-2-9-6zM4 20L20 4",
  conveyor: "M5 5l7 7-7 7M12 5l7 7-7 7",
  sound: "M4 9.5v5h3.5L12 19V5L7.5 9.5zM15.5 9a4 4 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11",
  mute: "M4 9.5v5h3.5L12 19V5L7.5 9.5zM16 9.5l5 5M21 9.5l-5 5",
  trophy: "M7 4h10v6a5 5 0 0 1-10 0zM7 6H4c0 3 1 5 3.5 5M17 6h3c0 3-1 5-3.5 5M12 15v4M8 20h8",
} as const;
export type Icon = keyof typeof ICONS;
export function icon(name: Icon, size = 24): SVGSVGElement {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  for (const [k, v] of Object.entries({ viewBox: "0 0 24 24", width: size, height: size, "aria-hidden": "true", class: `icon icon--${name}` })) svg.setAttribute(k, String(v));
  const path = document.createElementNS(ns, "path");
  path.setAttribute("d", ICONS[name]);
  svg.append(path);
  return svg;
}

export interface Action {
  text: string;
  /** ring and gem: a key that is paid with them. */
  kind?: "go" | "small" | "ring" | "gem";
  /** More after the words: what a tap costs. */
  extra?: Node;
  /** A price shown after the words. */
  price?: { kind: "ring" | "gem"; cost: number };
  /** Shown instead of working. */
  off?: string | false;
  run(): void;
}
export function button(a: Action): HTMLButtonElement {
  return h("button", { type: "button", class: `key ${a.kind ?? ""}`, disabled: !!a.off, onclick: a.run },
    h("span", {}, a.text, a.price && h("span", { class: "price" }, " ", picture(a.price.kind, 18), ` ${fmt(a.price.cost)}`), a.extra),
    a.off && h("small", {}, a.off));
}

export const stars = (n: number, label = `${n} of 3 stars`): HTMLElement =>
  h("span", { class: "stars", role: "img", aria: { label } }, ...[1, 2, 3].map((i) => h("i", { class: i <= n ? "on" : "" }, "★")));

/** Rings and gems in the bank. */
export const bank = (rings: number, gems: number): HTMLElement =>
  h("div", { class: "bank" },
    h("span", { class: "pill pill--ring", role: "img", aria: { label: `Rings ${fmt(rings)}` } }, picture("ring", 15), h("b", {}, fmt(rings))),
    h("span", { class: "pill pill--gem", role: "img", aria: { label: `Gems ${fmt(gems)}` } }, picture("gem", 15), h("b", {}, fmt(gems))));

export const tiles = (...list: [string, string, ("sky" | "gold" | "flame")?][]): HTMLElement =>
  h("dl", { class: "tiles" }, ...list.map(([name, value, color]) => h("div", {}, h("dt", {}, name), h("dd", { class: color ? `is-${color}` : "" }, value))));
