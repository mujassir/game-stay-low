/* A bar on its own, to show on a page which kind is meant. */
import { type Bar, BAR_H } from "../engine/types";
import { type BarKind, KIND } from "../rules/hurdles";
import type { Hurdle } from "../rules/levels";
import { type BarScene, drawBar } from "./bars";
import { paint } from "./view";

const SCENE: BarScene = { clock: 0.4, matchMode: null, wear: (bar) => (bar.kind === "hot" ? 0.5 : 0), blinkAlpha: () => 1 };

export function swatch(what: { kind: BarKind } | { hurdle: Hurdle }, width = 54): HTMLCanvasElement {
  const kind = "kind" in what ? what.kind : "plain";
  const hurdle = "hurdle" in what ? what.hurdle : kind === "plain" ? null : KIND[kind].hurdle;
  const w = kind === "narrow" ? width * 0.6 : width;
  const bar: Bar = {
    id: 1, x: 0, y: 0, w, prevX: 0, prevY: 0, kind, hurdle, index: null, rings: [], sweepable: false, gift: null, scored: false, isFinish: false,
    baseX: 0, amp: 0, phase: 0, direction: 1, crumbleLeft: null, hotLeft: null, solid: true, isGhost: hurdle === "blinking", jelly: "aside", jellySide: 1,
    openEdge: 0, fallsFrom: 0, opensRight: true, passed: false, touchedAt: null,
  };
  return paint([width + 4, 30], (c) => {
    c.translate(2 + (width - w) / 2, 15 - BAR_H / 2);
    drawBar(c, bar, SCENE, true);
  });
}
