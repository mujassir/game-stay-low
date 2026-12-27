// The trailer, scene by scene. T is the time in seconds, b the time in bars of the music (140 beats a minute).
const VW = 1080, VH = 1920, FPS = 60, TOTAL = Math.round(19 * BAR * FPS);
const out = document.getElementById("o"), x = out.getContext("2d");
// The words on the last screen. Change these when the Android app is public on Google Play.
const ENDING = { button: "FREE ON THE APP STORE", site: "staylow.io", devices: "iPhone and iPad" };
const NAVY = "#14102e", WHITE = "#fff";
const clamp01 = (v) => Math.max(0, Math.min(1, v)), mix = (a, b, t) => a + (b - a) * t;
const outBack = (t) => { t = clamp01(t); const c = 2.2; return 1 + (c + 1) * (t - 1) ** 3 + c * (t - 1) ** 2; };
const outCubic = (t) => 1 - (1 - clamp01(t)) ** 3, inCubic = (t) => clamp01(t) ** 3;
const icon = {}; const loadIcon = (n, u) => new Promise((ok) => { const i = new Image(); i.onload = i.onerror = ok; i.src = u; icon[n] = i; });

/* ---- clips ---- */
const C = {
  hook: { game: "arcade", seed: 57417, pre: 14, hud: false, room: "factory-hall" },
  match: { game: "match", seed: 6218, pre: 24, fill: 0.8, room: "gear-works", events: [[LEAD + BAR, () => G.burst()]] },
  arcade: { game: "arcade", seed: 10920, pre: 26, fill: 0.7, room: "vault", events: [[LEAD + BAR, () => G.dbl(true)], [LEAD + BAR * 2, () => { G.dbl(false); G.burst(); }]] },
  z0: { game: "level", zone: 0, seed: 30, pre: 12 }, z2: { game: "level", zone: 2, seed: 3305, pre: 7 },
  z3: { game: "level", zone: 3, seed: 1, pre: 6 }, z7: { game: "level", zone: 8, seed: 698, pre: 9 },
  fin: { game: "level", zone: 4, seed: 1, pre: 26.97 - 0.95 },
};
let current = null; const heard = [];
// Draws clip c as it is at its own time t (starts it when needed).
const film = (name, t, start, view) => {
  const c = C[name];
  if (current !== c) { current = c; startClip(c); }
  while (c.n * DT <= t + 1e-6) { const n = __log.length; stepClip(c); for (const l of __log.slice(n)) heard.push([start + (c.n - 1) * DT, l[1]]); }
  if (!view) return;
  window.__hud = c.hud; drawing = true; drawState = Math.round(t * 1e4) + 7; G.draw(); drawing = false;
  x.save();
  if (view.zoom) { x.translate(VW / 2, VH / 2); x.scale(view.zoom, view.zoom); x.translate(-VW / 2 + (view.dx || 0), -VH / 2 + (view.dy || 0)); }
  x.drawImage(G.canvas, 0, 0); x.restore();
};

/* ---- type ---- */
const bands = (y, size, list) => { const g = x.createLinearGradient(0, y - size * 0.72, 0, y); list.forEach(([c, a, b]) => { g.addColorStop(a, c); g.addColorStop(b, c); }); return g; };
const LOW = [["#7be01e", 0, 0.38], ["#ffd21f", 0.38, 0.6], ["#ff5a36", 0.6, 1]];
const WARM = [["#fff27a", 0, 0.42], ["#ffd21f", 0.42, 0.68], ["#ff9d1c", 0.68, 1]];
const PLAIN = [["#ffffff", 0, 0.62], ["#dcd6ff", 0.62, 1]];
// One big word: thick navy edge, a drop below it, bands of color inside. (cx, y) is the middle of its baseline.
const word = (text, cx, y, size, fill, o = {}) => {
  x.save(); x.font = `${size}px Display`; x.textAlign = "center"; x.textBaseline = "alphabetic";
  const w = x.measureText(text).width, max = o.max || 980; if (w > max) { size *= max / w; x.font = `${size}px Display`; }
  const p = o.pop == null ? 1 : o.pop; if (p <= 0) { x.restore(); return; }
  x.translate(cx, y - size * 0.36); x.rotate(o.tilt || 0); const k = p >= 1 ? 1 : mix(1.9, 1, outCubic(p)); x.scale(k, k); x.globalAlpha *= clamp01(p * 3); x.translate(0, size * 0.36);
  x.lineJoin = "round"; const edge = o.edge || NAVY, d = size * 0.09;
  x.strokeStyle = edge; x.lineWidth = size * 0.17; x.strokeText(text, 0, d); x.strokeText(text, 0, d / 2); x.strokeText(text, 0, 0);
  x.fillStyle = typeof fill === "string" ? fill : bands(0, size, fill); x.fillText(text, 0, 0); x.restore();
};
const small = (text, cx, y, size, color) => { x.save(); x.font = `${size}px Heavy`; x.textAlign = "center"; x.fillStyle = color; x.fillText(text, cx, y); x.restore(); };
const rr = (a, b, w, h, r, f) => { x.beginPath(); x.roundRect(a, b, w, h, r); if (f) { x.fillStyle = f; x.fill(); } };
const ball = (cx, cy, r, c) => {
  x.save(); x.beginPath(); x.arc(cx, cy, r, 0, 7); x.fillStyle = NAVY; x.fill();
  x.beginPath(); x.arc(cx, cy, r * 0.88, 0, 7); const g = x.createRadialGradient(cx - r * 0.3, cy - r * 0.35, 0, cx, cy, r); g.addColorStop(0, "#fff"); g.addColorStop(0.25, c); g.addColorStop(0.75, c); g.addColorStop(1, "rgba(0,0,0,.55)"); x.fillStyle = c; x.fill(); x.globalAlpha = 0.6; x.fillStyle = g; x.fill();
  x.globalAlpha = 0.9; x.fillStyle = "#fff"; x.beginPath(); x.ellipse(cx - r * 0.3, cy - r * 0.42, r * 0.22, r * 0.15, -0.5, 0, 7); x.fill(); x.restore();
};
const saw = (y, t) => { x.save(); for (let i = -1; i < 14; i++) { const cx = i * 84 + 40; x.save(); x.translate(cx, y); x.rotate(-t * 1.6); x.beginPath(); for (let k = 0; k < 24; k++) { const a = (k / 24) * 6.2832, r = k % 2 ? 50 : 66; x.lineTo(Math.cos(a) * r, Math.sin(a) * r); } x.closePath(); x.fillStyle = "#cfd3e6"; x.fill(); x.lineWidth = 6; x.strokeStyle = NAVY; x.stroke(); x.restore(); }
  x.fillStyle = "#c4202b"; x.fillRect(0, y + 14, VW, 400); x.fillStyle = "#8f0f1c"; for (let i = -1; i < 20; i++) { x.beginPath(); x.moveTo(i * 70, y + 14); x.lineTo(i * 70 + 34, y + 14); x.lineTo(i * 70 + 4, y + 44); x.lineTo(i * 70 - 30, y + 44); x.fill(); } x.restore(); };

/* ---- the sky from the new home screen ---- */
const cloud = (cx, cy, k) => { x.save(); x.translate(cx, cy); x.scale(k, k); x.fillStyle = "#fff"; x.beginPath(); x.arc(-70, 0, 46, 0, 7); x.arc(0, -34, 66, 0, 7); x.arc(74, -4, 50, 0, 7); x.fill(); rr(-116, -4, 240, 50, 25, "#fff"); x.restore(); };
const sky = (t) => {
  const g = x.createRadialGradient(540, 800, 0, 540, 800, 1150); g.addColorStop(0, "#d9f6ff"); g.addColorStop(1, "#8fe0ff"); x.fillStyle = g; x.fillRect(0, 0, VW, VH);
  cloud(150 + t * 14, 330, 1.25); cloud(930 - t * 10, 560, 1.4); cloud(260 - t * 9, 1230, 0.9);
  x.fillStyle = "#7fd66b"; x.beginPath(); x.moveTo(0, 1600); x.bezierCurveTo(240, 1430, 420, 1500, 560, 1640); x.bezierCurveTo(720, 1440, 940, 1450, 1080, 1580); x.lineTo(1080, 1920); x.lineTo(0, 1920); x.fill();
  x.fillStyle = "#55b848"; x.beginPath(); x.moveTo(0, 1720); x.bezierCurveTo(300, 1590, 700, 1790, 1080, 1660); x.lineTo(1080, 1920); x.lineTo(0, 1920); x.fill(); saw(1840, t);
};
const logo = (y, t, k = 1) => { word("STAY", 540, y, 250 * k, NAVY, { edge: WHITE, pop: t / 0.14, max: 700 * k }); word("LOW", 540, y + 285 * k, 360 * k, LOW, { pop: (t - BEAT) / 0.14, max: 900 * k }); };

// The four balls hop along a bar, on the beat.
const parade = (t, y) => { const k = outCubic(t / 0.4); const yy = y + (1 - k) * 500; rr(130, yy + 8, 820, 46, 23, "#5fb4dc"); rr(130, yy, 820, 46, 23, NAVY); [["#9442eb", 250], ["#ff8c1f", 443], ["#ff4da8", 637], ["#296bfa", 830]].forEach(([c, cx], i) => ball(cx, yy - 74 - Math.abs(Math.sin(Math.PI * (t / BEAT + i * 0.25))) * 130, 72, c)); };
const ways = (t) => { sky(t); parade(t, 1480); logo(620, t, 1); word("3 WAYS TO PLAY", 540, 1165, 130, PLAIN, { pop: (t - BAR) / 0.14, tilt: -0.03 }); };
/* ---- title card for a mode; it rises from below like a bar and leaves through the top ---- */
const card = (m, t) => {
  const inn = outCubic(t / 0.22), leave = inCubic((t - (BAR - 0.24)) / 0.24);
  const y = (1 - inn) * VH - leave * (VH + 90);
  x.save(); x.translate(0, y); x.beginPath(); x.rect(0, -60, VW, VH + 150); x.clip();
  x.fillStyle = m.bg; x.fillRect(0, -60, VW, VH + 150);
  x.save(); x.translate(540, 960); x.rotate(t * 0.12); x.fillStyle = m.ray; for (let i = 0; i < 12; i++) { x.rotate(Math.PI / 6); x.beginPath(); x.moveTo(0, 0); x.lineTo(-190, -1500); x.lineTo(190, -1500); x.fill(); } x.restore();
  for (const by of [-60, VH + 30]) rr(-40, by, VW + 80, 60, 30, NAVY);
  m.art(t);
  m.words.forEach(([text, yy, size, fill], i) => word(text, 540, yy, size, fill, { pop: (t - 0.12 - i * BEAT / 2) / 0.14, tilt: -0.045, max: 990 }));
  rr(540 - 260, m.sub[1] - 62, 520, 92, 46, NAVY); small(m.sub[0], 540, m.sub[1] + 2, 48, WHITE);
  x.restore();
};
const pic = (n, cx, cy, s, t) => { const k = outBack((t - 0.1) / 0.3); if (k <= 0) return; x.save(); x.translate(cx, cy + Math.sin(t * 7) * 10); x.rotate(Math.sin(t * 5) * 0.05); x.scale(k, k); x.drawImage(icon[n], -s / 2, -s / 2, s, s); x.restore(); };
const M = {
  friends: { bg: "#e0389a", ray: "#ea57ad", words: [["WITH", 1010, 270, PLAIN], ["FRIENDS", 1230, 270, WARM]], sub: ["MODE 3", 1390], art(t) { [["#9442eb", 200], ["#ff8c1f", 427], ["#ff4da8", 653], ["#296bfa", 880]].forEach(([c, cx], i) => { const h = Math.abs(Math.sin(Math.PI * (t / BEAT + i * 0.25))); ball(cx, 640 - h * 190, 88, c); }); rr(90, 730, 900, 44, 22, NAVY); } },
  arcade: { bg: "#7a3cf0", ray: "#8d57f5", words: [["ARCADE", 1200, 300, WARM]], sub: ["MODE 2", 1360], art(t) { pic("arcade", 540, 690, 470, t); } },
  levels: { bg: "#2fb84f", ray: "#48c866", words: [["LEVELS", 1200, 300, WARM]], sub: ["MODE 1", 1360], art(t) { pic("map", 540, 690, 470, t); } },
};
// A shout over the gameplay: one or two lines, in on the beat, out just before the next.
const shout = (lines, t, len, fill = WARM, y = 560) => { if (t < 0 || t > len) return; x.save(); x.globalAlpha = 1 - clamp01((t - len + 0.1) / 0.1); lines.forEach((l, i) => word(l, 540, y + i * 138, 132, i % 2 ? fill : PLAIN, { pop: (t - i * BEAT / 2) / 0.12, tilt: -0.045, max: 960 })); x.restore(); };
const tag = (text, t) => { const k = outBack(t / 0.2); x.save(); x.translate(540, 1560); x.scale(k, k); x.font = "50px Heavy"; const w = x.measureText(text).width + 90; rr(-w / 2, -52, w, 100, 50, NAVY); small(text, 0, 18, 50, WHITE); x.restore(); };

/* ---- the whole film at time T ---- */
const zones = [["z0", "LEVEL 1 · SKY"], ["z2", "LEVEL 38 · FROST"], ["z3", "LEVEL 48 · SPRING"], ["z7", "LEVEL 98 · CURRENT"]];
const frame = (T, view) => {
  const b = T / BAR, at = (n) => T - n * BAR, v = view ? {} : null;
  const cardAt = (m, n) => view && at(n) >= 0 && at(n) < BAR && card(M[m], at(n));
  if (b < 2) {
    film("hook", T, 0, view && { zoom: mix(1.75, 1.3, clamp01(T / (2 * BAR))), dy: -260, dx: 0 });
    if (view) { const g = x.createLinearGradient(0, 300, 0, 1300); g.addColorStop(0, "rgba(20,16,46,.55)"); g.addColorStop(1, "rgba(20,16,46,0)"); x.fillStyle = g; x.fillRect(0, 0, VW, VH);
      if (b < 1) { word("THE BARS", 540, 620, 190, PLAIN, { tilt: -0.045 }); word("RISE", 540, 880, 300, WARM, { pop: (T - BEAT * 2) / 0.14, tilt: -0.045 }); }
      else { word("YOU", 540, 620, 230, PLAIN, { pop: at(1) / 0.14, tilt: -0.045 }); word("DROP", 540, 880, 300, LOW, { pop: (at(1) - BEAT * 2) / 0.14, tilt: -0.045 }); } }
  } else if (b < 4) {
    if (view) { const t = at(2); ways(t); const f = 1 - clamp01(t / 0.18); if (f) { x.fillStyle = `rgba(255,255,255,${f})`; x.fillRect(0, 0, VW, VH); } }
  } else if (b < 8) {
    if (at(5) + LEAD < 0) { if (view) ways(at(2)); }
    else if (b < 7) { const i = Math.max(0, Math.floor((b - 5) * 2)), t0 = 5 + i / 2; film(zones[i][0], at(t0) + LEAD, t0 * BAR - LEAD, v); if (view) { tag(zones[i][1], at(t0)); shout(["10 ZONES"], at(5) - 0.05, BAR - 0.1); shout(["NEW TRICKS", "EVERY ZONE"], at(6), BAR - 0.05); if (i && at(t0) < 0.1) { x.fillStyle = `rgba(255,255,255,${0.7 * (1 - at(t0) / 0.1)})`; x.fillRect(0, 0, VW, VH); } } }
    else { film("fin", at(7), 7 * BAR, v); if (view) shout(["REACH", "THE GOLD"], at(7), BAR, WARM, 520); }
    cardAt("levels", 4);
  } else if (b < 12) {
    if (at(9) + LEAD >= 0) { film("arcade", at(9) + LEAD, 9 * BAR - LEAD, v); if (view) { shout(["ENDLESS", "AND FASTER"], at(9) - 0.05, BAR - 0.1); shout(["2× SPEED", "2× POINTS"], at(10), BAR - 0.05); shout(["CLEAR", "EVERY BAR"], at(11) - 0.75, BAR - 0.75, WARM, 455); } } else film("fin", at(7), 7 * BAR, v);
    cardAt("arcade", 8);
  } else if (b < 16) {
    if (at(13) + LEAD >= 0) { film("match", at(13) + LEAD, 13 * BAR - LEAD, v); if (view) { shout(["SAME BARS", "LIVE VOICE"], at(13) - 0.05, BAR - 0.1); shout(["BURST", "YOUR RIVALS"], at(14) - 0.1, BAR - 0.05, WARM, 455); shout(["LAST ONE", "STANDING"], at(15), BAR); } } else film("arcade", at(9) + LEAD, 9 * BAR - LEAD, v);
    cardAt("friends", 12);
  } else if (view) {
    const t = at(16); sky(t + 3); const go = inCubic((t - BAR * 1.25 + 0.3) / 0.28); if (go < 1) parade(t, 1480 + go * 800); logo(500, t, 0.92);
    if (t > BAR / 2) { word("HOW LONG CAN YOU", 540, 965, 92, PLAIN, { pop: (t - BAR / 2) / 0.14, tilt: 0 }); word("STAY LOW?", 540, 1090, 135, WARM, { pop: (t - BAR / 2 - BEAT) / 0.14 }); }
    const u = t - BAR * 1.25; if (u > 0) { const k = outBack(u / 0.25) * (1 + 0.02 * Math.sin(u * 14.66)); x.save(); x.translate(540, 1310); x.scale(k, k); rr(-430, -78, 860, 172, 86, NAVY); rr(-420, -84, 840, 156, 78, "#458d08"); rr(-420, -84, 840, 140, 70, "#7be01e"); small(ENDING.button, 0, 6, 56, NAVY); x.restore(); small(ENDING.site, 540, 1482, 64, NAVY); small(ENDING.devices, 540, 1540, 40, NAVY); }
    const f = 1 - clamp01(t / 0.18); if (f) { x.fillStyle = `rgba(255,255,255,${f})`; x.fillRect(0, 0, VW, VH); }
    const e = clamp01((t - 3 * BAR + 0.35) / 0.3); if (e) { x.fillStyle = `rgba(20,16,46,${e})`; x.fillRect(0, 0, VW, VH); }
  }
};
(async () => {
  for (const [n, f] of [["Display", "archivo_display"], ["Heavy", "archivo_heavy"]]) { const ff = new FontFace(n, `url(/${f}.ttf)`); await ff.load(); document.fonts.add(ff); }
  await Promise.all([loadIcon("arcade", "/icons/arcade.svg"), loadIcon("map", "/icons/map.svg")]); G.setup({ game: "match", seed: 1 }); G.rooms(); await new Promise((r) => setTimeout(r, 900));
  const q = new URLSearchParams(location.search), from = +q.get("from"), to = Math.min(TOTAL, +q.get("to") || TOTAL), only = q.get("only")?.split(",").map((s) => Math.round(s * FPS));
  let jobs = [];
  const last = only ? Math.max(...only) + 1 : to;
  for (let i = 0; i < last; i++) {
    const show = only ? only.includes(i) : i >= from;
    frame(i / FPS, show && !q.get("audio"));
    if (!show || q.get("audio")) continue;
    const blob = await new Promise((r) => out.toBlob(r, "image/jpeg", 0.94));
    jobs.push(fetch(`/${only ? "s" : "f"}${String(i).padStart(5, "0")}.jpg`, { method: "POST", body: blob })); if (jobs.length > 6) await jobs.shift();
  }
  await Promise.all(jobs);
  if (q.get("audio")) await fetch("/sfx.json", { method: "POST", body: JSON.stringify(heard) });
  await fetch(`/done-${q.get("id")}`, { method: "POST", body: "1" });
})().catch((e) => console.error(e.stack));
