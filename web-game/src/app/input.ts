/* Steering: hold a side, slide a finger, or the arrow keys (MovePadView). */
import type { GameEngine } from "../engine/engine";

const KEYS: Record<string, "left" | "right"> = { ArrowLeft: "left", KeyA: "left", ArrowRight: "right", KeyD: "right" };

export class Steering {
  private fingers: { id: number; x: number }[] = [];
  private keys: string[] = [];
  private readonly off = new AbortController();

  constructor(
    pad: HTMLElement,
    private readonly run: GameEngine,
    private readonly style: "sides" | "slide",
    /** From the page's pixels to the field's points. */
    toField: (clientX: number) => number,
  ) {
    const options = { signal: this.off.signal };
    pad.addEventListener("pointerdown", (e) => {
      if (e.button !== 0) return;
      e.preventDefault();
      pad.setPointerCapture(e.pointerId);
      this.fingers.push({ id: e.pointerId, x: toField(e.clientX) });
      if (style === "slide") run.beginSlide();
      else this.apply();
    }, options);
    pad.addEventListener("pointermove", (e) => {
      const finger = this.fingers.find((f) => f.id === e.pointerId);
      if (!finger) return;
      const x = toField(e.clientX);
      const dx = x - finger.x;
      finger.x = x;
      // The newest finger steers.
      if (finger !== this.fingers.at(-1)) return;
      if (style === "slide") run.slide(dx);
      else this.apply();
    }, options);
    for (const type of ["pointerup", "pointercancel"] as const) {
      pad.addEventListener(type, (e) => {
        this.fingers = this.fingers.filter((f) => f.id !== e.pointerId);
        // A lifted slide still finishes its move, so quick flicks work.
        if (style === "sides" || this.keys.length) this.apply();
      }, options);
    }
    addEventListener("keydown", (e) => {
      if (!KEYS[e.code] || e.ctrlKey || e.metaKey || e.altKey) return;
      e.preventDefault();
      if (!this.keys.includes(e.code)) this.keys.push(e.code);
      this.apply();
    }, options);
    addEventListener("keyup", (e) => {
      if (!this.keys.includes(e.code)) return;
      this.keys = this.keys.filter((k) => k !== e.code);
      this.apply();
    }, options);
    addEventListener("blur", () => this.release(), options);
  }

  /** What is held now: also called when a countdown ends, for a key held through it. */
  apply(): void {
    const key = this.keys.at(-1);
    const finger = this.style === "sides" ? this.fingers.at(-1) : undefined;
    if (key) this.run.setMove(KEYS[key]);
    else if (finger) this.run.setMove(finger.x < this.run.field.width / 2 ? "left" : "right");
    else this.run.setMove("none");
  }
  release(): void {
    this.fingers = [];
    this.keys = [];
    this.run.setMove("none");
  }
  stop(): void {
    this.off.abort();
  }
}
