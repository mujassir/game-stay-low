// A clock and dice of our own, so every render of a frame is the same.
let simT = 0, state = 1, drawState = 7, drawing = false, later = [];
const mul = (a) => { a |= 0; a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return [a, ((t ^ (t >>> 14)) >>> 0) / 4294967296]; };
window.__now = () => simT * 1000;
window.__rnd = () => { let v; if (drawing) [drawState, v] = mul(drawState); else [state, v] = mul(state); return v; };
window.__seed = (n) => { state = n; later = []; };
window.__later = (f, ms) => later.push([simT + ms / 1000, f]);
window.__log = []; window.__sfx = (n) => window.__log.push([simT, n]);
window.__auto = false;
const DT = 1 / 60, BEAT = 60 / 140, BAR = BEAT * 4;
const tick = () => { simT += DT; const due = later.filter((l) => l[0] <= simT); later = later.filter((l) => l[0] > simT); due.forEach((l) => l[1]()); G.tick(DT); };
const LEAD = 0.25; // game already moving when the title leaves
// Starts a clip: runs the game up to the moment, then keeps the staged events by clip time.
const startClip = (c) => { simT = 0; G.setup(c); __log = []; const n = Math.round(c.pre / DT); for (let i = 0; i < n && G.phase === "play"; i++) tick(); if (c.fill) G.fill(c.fill); if (c.room) G.room(c.room); c.n = 0; c.done = new Set(); __log = []; };
const stepClip = (c) => { const t = c.n * DT; (c.events || []).forEach(([at, f], i) => { if (t >= at && !c.done.has(i)) { c.done.add(i); f(); } }); tick(); c.n++; };
