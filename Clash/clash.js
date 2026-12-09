// Split-Clash v2: Rennwagen trifft Ball. Alles 2D auf Canvas, selbst gezeichnet, keine Logos.
// Wird von index.html eingebunden; nutzt cx, W, H, seg, ease, IMPACT, $ von dort.

const TEX = (() => { // Asphalt-Rauschen einmal vorberechnen
  const c = document.createElement("canvas"); c.width = 256; c.height = 256;
  const g = c.getContext("2d"), d = g.createImageData(256, 256);
  for (let i = 0; i < d.data.length; i += 4) { const v = 24 + Math.random() * 26; d.data[i] = v; d.data[i + 1] = v; d.data[i + 2] = v + 4; d.data[i + 3] = 255; }
  g.putImageData(d, 0, 0); return c;
})();
const CROWD = Array.from({ length: 260 }, (_, i) => ({ x: Math.random(), y: Math.random(), r: .8 + Math.random() * 2.2, c: ["#e10600", "#ffffff", "#b5121b", "#ff8000", "#111"][i % 5], ph: Math.random() * 6 }));
const BOKEH = Array.from({ length: 40 }, () => ({ x: Math.random(), y: Math.random() * .45, r: 4 + Math.random() * 14, c: Math.random() < .5 ? "255,170,80" : "255,255,255" }));
let sparks = [], confetti = [], smoke = [], shards = [], flecks = [], embers = [];

function rr(x, y, w, h, r) { cx.beginPath(); cx.roundRect ? cx.roundRect(x, y, w, h, r) : cx.rect(x, y, w, h); }

// Rennwagen und Ball: siehe parts.js

// ---------- Huelle links: Rennstrecke bei Nacht ----------
function drawTrack(t, mx, my, alpha) {
  cx.globalAlpha = alpha;
  const sky = cx.createLinearGradient(0, 0, 0, H); sky.addColorStop(0, "#05060b"); sky.addColorStop(.5, "#120a0c"); sky.addColorStop(1, "#050507");
  cx.fillStyle = sky; cx.fillRect(-40, -40, mx + 120, H + 80);
  // Tribuene mit Lichtern
  for (const b of BOKEH) { const bx = ((b.x * (mx + 200) + t * 60) % (mx + 200)) - 100; cx.fillStyle = `rgba(${b.c},.16)`; cx.beginPath(); cx.arc(bx, b.y * H, b.r, 0, 7); cx.fill(); }
  // Asphalt-Band
  const top = my - 100, bot = my + 100;
  cx.save(); cx.beginPath(); cx.rect(-40, top, mx + 120, bot - top); cx.clip();
  const off = (t * 1900) % 256;
  for (let x = -256 + off; x < mx + 120; x += 256) for (let y = top; y < bot; y += 256) cx.drawImage(TEX, x, y);
  const lit = cx.createLinearGradient(0, top, 0, bot); lit.addColorStop(0, "rgba(255,140,60,.12)"); lit.addColorStop(.5, "rgba(0,0,0,0)"); lit.addColorStop(1, "rgba(0,0,0,.5)");
  cx.fillStyle = lit; cx.fillRect(-40, top, mx + 120, bot - top);
  // Ideallinie (Gummiabrieb)
  cx.fillStyle = "rgba(0,0,0,.35)"; cx.fillRect(-40, my + 8, mx + 120, 26);
  cx.restore();
  // Kerbs mit Kante
  const ko = (t * 1900) % 64;
  for (const ky of [top - 14, bot]) {
    for (let x = -64 + ko; x < mx + 120; x += 64) {
      const red = Math.round((x - ko) / 64) % 2 === 0;
      cx.fillStyle = red ? "#d10a00" : "#f2f2f2"; cx.fillRect(x, ky, 64, 14);
      cx.fillStyle = red ? "rgba(255,255,255,.25)" : "rgba(255,255,255,.8)"; cx.fillRect(x, ky, 64, 2);
    }
  }
  // Geschwindigkeitslinien
  const rush = Math.pow(seg(t, 0, IMPACT), 2);
  for (let i = 0; i < 34 + rush * 50; i++) {
    const y = (i * 47.3) % H, len = (60 + (i * 31) % 160) * (1 + rush * 2.5), xx = ((i * 97 + t * (2600 + rush * 5000)) % (mx + 400)) - 220;
    const g = cx.createLinearGradient(xx, 0, xx + len, 0); g.addColorStop(0, "rgba(255,255,255,0)"); g.addColorStop(1, `rgba(255,255,255,${.22 + rush * .35})`);
    cx.fillStyle = g; cx.fillRect(xx, y, len, 1.5);
  }
  cx.globalAlpha = 1;
}

// ---------- Haelfte rechts: Stadion bei Flutlicht ----------
function drawPitch(t, mx, my, alpha) {
  cx.globalAlpha = alpha;
  const sky = cx.createLinearGradient(0, 0, 0, H * .4); sky.addColorStop(0, "#030509"); sky.addColorStop(1, "#0a1410");
  cx.fillStyle = sky; cx.fillRect(mx - 80, -40, W, H + 80);
  // Zuschauer
  const cy0 = H * .2, cy1 = my - 104;
  cx.fillStyle = "#07080b"; cx.fillRect(mx - 80, cy0, W, cy1 - cy0);
  for (const p of CROWD) {
    const x = mx - 80 + p.x * (W - mx + 120), y = cy0 + p.y * (cy1 - cy0);
    cx.globalAlpha = alpha * (.35 + .35 * Math.sin(t * 9 + p.ph));
    cx.fillStyle = p.c; cx.beginPath(); cx.arc(x, y, p.r, 0, 7); cx.fill();
  }
  cx.globalAlpha = alpha;
  // Rasen mit Maehstreifen in Perspektive
  const top = my - 100;
  for (let i = 0; i < 12; i++) {
    const y0 = top + Math.pow(i / 12, 1.4) * (H - top + 40), y1 = top + Math.pow((i + 1) / 12, 1.4) * (H - top + 40);
    cx.fillStyle = i % 2 ? "#1c7a38" : "#23913f"; cx.fillRect(mx - 80, y0, W, y1 - y0 + 1);
  }
  const vg = cx.createLinearGradient(0, top, 0, H); vg.addColorStop(0, "rgba(0,0,0,.35)"); vg.addColorStop(1, "rgba(0,0,0,.55)");
  cx.fillStyle = vg; cx.fillRect(mx - 80, top, W, H);
  cx.strokeStyle = "rgba(255,255,255,.85)"; cx.lineWidth = 3;
  cx.beginPath(); cx.moveTo(mx - 80, top + 8); cx.lineTo(W + 40, top + 8); cx.stroke();
  cx.beginPath(); cx.ellipse(W + 10, my + 40, 110, 46, 0, 0, 7); cx.stroke();
  // Flutlicht-Kegel
  cx.globalCompositeOperation = "lighter";
  for (const fx of [mx + 40, (mx + W) / 2 + 30, W - 20]) {
    const g = cx.createLinearGradient(fx, 0, fx, H); g.addColorStop(0, "rgba(255,250,230,.22)"); g.addColorStop(1, "rgba(255,250,230,0)");
    cx.fillStyle = g; cx.beginPath(); cx.moveTo(fx - 6, 30); cx.lineTo(fx + 6, 30); cx.lineTo(fx + 120, H); cx.lineTo(fx - 120, H); cx.closePath(); cx.fill();
    cx.fillStyle = "rgba(255,255,240,.95)"; cx.shadowColor = "#fffbe6"; cx.shadowBlur = 30; rr(fx - 16, 18, 32, 14, 3); cx.fill(); cx.shadowBlur = 0;
  }
  cx.globalCompositeOperation = "source-over";
  cx.globalAlpha = 1;
}

// ---------- Teilchen ----------
function emitSparks(x, y, n, spread) {
  for (let i = 0; i < n; i++) {
    const a = Math.PI + (Math.random() - .5) * spread, v = 300 + Math.random() * 700;
    sparks.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 120, life: .3 + Math.random() * .5 });
  }
}
function boom(x, y) {
  emitSparks(x, y, 0, 0);
  for (let i = 0; i < 380; i++) { const a = Math.random() * 6.283, v = 600 + Math.random() * 1700; sparks.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, life: .4 + Math.random() * .9 }); }
  const cols = ["#e10600", "#ff8000", "#ffffff", "#b5121b", "#111111", "#ffd400"];
  for (let i = 0; i < 320; i++) { const a = Math.random() * 6.283, v = 200 + Math.random() * 900; confetti.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 200, w: 5 + Math.random() * 7, h: 3 + Math.random() * 4, c: cols[i % cols.length], rot: Math.random() * 6, vr: (Math.random() - .5) * 14, ph: Math.random() * 6, life: 3 + Math.random() * 2 }); }
  for (let i = 0; i < 26; i++) { const a = Math.random() * 6.283, v = 60 + Math.random() * 220; smoke.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, r: 30 + Math.random() * 40, life: 2.2 }); }
  for (let i = 0; i < 22; i++) { const a = Math.random() * 6.283, v = 300 + Math.random() * 800; shards.push({ x: x + (Math.random() - .5) * 40, y: y + (Math.random() - .5) * 200, vx: Math.cos(a) * v, vy: Math.sin(a) * v, s: 8 + Math.random() * 22, rot: Math.random() * 6, vr: (Math.random() - .5) * 18, life: 1.4 }); }
  for (let i = 0; i < 90; i++) embers.push({ x: Math.random() * W, y: H + Math.random() * 200, vy: -40 - Math.random() * 120, r: 1 + Math.random() * 2.5, ph: Math.random() * 6 });
}
let debris = [];
function breakApart(x, y) {
  debris = [];
  const carCols = ["#e10600", "#ff4a3d", "#8a0400", "#ff8000", "#121216"], ballCols = ["#ffffff", "#e9ecf2", "#15161a"];
  for (let i = 0; i < 46; i++) {
    const fromCar = i % 2 === 0;
    const a = fromCar ? Math.PI + (Math.random() - .5) * 2.2 : (Math.random() - .5) * 2.2, v = 600 + Math.random() * 1000;
    debris.push({ x: x + (fromCar ? -20 : 20), y: y + (Math.random() - .5) * 30, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 120,
      s: 6 + Math.random() * 16, rot: Math.random() * 6, vr: (Math.random() - .5) * 16, c: (fromCar ? carCols : ballCols)[i % (fromCar ? 5 : 3)], pent: !fromCar, age: 0 });
  }
}
function stepDebris(dt, mx, my) {
  for (const d of debris) {
    d.age += dt;
    if (d.age > .55) { // dann ziehen sich alle Teile kreisend zur Mitte: F1 und FCN vermischen sich
      const dx = mx - d.x, dy = my - d.y;
      d.vx = d.vx * .9 + (dx * 3 - dy * 4) * dt * 3; d.vy = d.vy * .9 + (dy * 3 + dx * 4) * dt * 3;
    } else { d.vy += 500 * dt; }
    d.x += d.vx * dt; d.y += d.vy * dt; d.rot += d.vr * dt;
    const a = Math.max(0, 1 - Math.max(0, d.age - 1.3) / .6); if (a <= 0) continue;
    cx.save(); cx.translate(d.x, d.y); cx.rotate(d.rot); cx.globalAlpha = a; cx.fillStyle = d.c;
    cx.beginPath();
    if (d.pent) { for (let k = 0; k < 5; k++) { const aa = k * 1.2566; cx.lineTo(Math.cos(aa) * d.s * .6, Math.sin(aa) * d.s * .6); } }
    else { cx.moveTo(-d.s, -d.s * .3); cx.lineTo(d.s, -d.s * .5); cx.lineTo(d.s * .6, d.s * .4); cx.lineTo(-d.s * .8, d.s * .3); }
    cx.closePath(); cx.fill();
    cx.strokeStyle = "rgba(255,255,255,.35)"; cx.lineWidth = 1; cx.stroke(); cx.restore();
  }
  cx.globalAlpha = 1;
}
function stepParticles(dt, mx, my) {
  cx.globalCompositeOperation = "lighter";
  for (const s of smoke) { if (s.life <= 0) continue; s.x += s.vx * dt; s.y += s.vy * dt; s.vx *= .96; s.vy *= .96; s.r += 40 * dt; s.life -= dt;
    const g = cx.createRadialGradient(s.x, s.y, 0, s.x, s.y, s.r); g.addColorStop(0, `rgba(255,150,90,${.10 * s.life / 2.2})`); g.addColorStop(1, "rgba(0,0,0,0)"); cx.fillStyle = g; cx.beginPath(); cx.arc(s.x, s.y, s.r, 0, 7); cx.fill(); }
  for (const p of sparks) { if (p.life <= 0) continue; p.vy += 900 * dt; p.vx *= .985; p.x += p.vx * dt; p.y += p.vy * dt; p.life -= dt;
    cx.strokeStyle = `rgba(255,${180 + Math.random() * 60},${90 + Math.random() * 60},${Math.min(1, p.life * 2)})`; cx.lineWidth = 2;
    cx.beginPath(); cx.moveTo(p.x, p.y); cx.lineTo(p.x - p.vx * .025, p.y - p.vy * .025); cx.stroke(); }
  for (const e of embers) { e.y += e.vy * dt; e.ph += dt * 3; cx.fillStyle = `rgba(255,140,40,${.5 + .5 * Math.sin(e.ph)})`; cx.beginPath(); cx.arc(e.x + Math.sin(e.ph) * 10, e.y, e.r, 0, 7); cx.fill(); }
  cx.globalCompositeOperation = "source-over";
  for (const s of shards) { if (s.life <= 0) continue; s.x += s.vx * dt; s.y += s.vy * dt; s.vy += 500 * dt; s.rot += s.vr * dt; s.life -= dt;
    cx.save(); cx.translate(s.x, s.y); cx.rotate(s.rot); cx.globalAlpha = Math.min(1, s.life);
    const g = cx.createLinearGradient(-s.s, 0, s.s, 0); g.addColorStop(0, "rgba(255,255,255,.95)"); g.addColorStop(1, "rgba(255,160,80,.35)");
    cx.fillStyle = g; cx.beginPath(); cx.moveTo(0, -s.s); cx.lineTo(s.s * .6, s.s * .5); cx.lineTo(-s.s * .5, s.s * .3); cx.closePath(); cx.fill(); cx.restore(); }
  cx.globalAlpha = 1;
  for (const c of confetti) { if (c.life <= 0) continue; c.vy += 260 * dt; c.vx *= .97; c.vy *= .97; c.x += c.vx * dt + Math.sin(c.ph) * .6; c.y += c.vy * dt; c.rot += c.vr * dt; c.ph += dt * 6; c.life -= dt;
    cx.save(); cx.translate(c.x, c.y); cx.rotate(c.rot); cx.scale(1, Math.cos(c.ph)); cx.globalAlpha = Math.min(1, c.life);
    cx.fillStyle = c.c; cx.fillRect(-c.w / 2, -c.h / 2, c.w, c.h); cx.restore(); }
  cx.globalAlpha = 1;
}

// ---------- Ein Bild ----------
let lastT = 0, boomed = false;
function clashFrame(t) {
  const dt = Math.min(1 / 30, Math.max(0, t - lastT)); lastT = t;
  const mx = W / 2, my = H * .5;
  if (t < .02) { sparks = []; confetti = []; smoke = []; shards = []; flecks = []; embers = []; debris = []; boomed = false; }
  const pre = seg(t, 0, IMPACT), k = Math.pow(pre, 2.3);   // erst Anlauf, dann mit Karacho
  let sx = 0, sy = 0, zoom = 1;
  if (t > IMPACT && t < IMPACT + .9) { const f = Math.pow(1 - (t - IMPACT) / .9, 1.5); sx = (Math.random() - .5) * 70 * f; sy = (Math.random() - .5) * 70 * f; }
  if (t < IMPACT) zoom = 1 + Math.pow(pre, 3) * .14; else zoom = 1.22 - .22 * ease(seg(t, IMPACT, IMPACT + .9));
  cx.save(); cx.translate(mx + sx, my + sy); cx.scale(zoom, zoom); cx.translate(-mx, -my);
  cx.fillStyle = "#000"; cx.fillRect(-60, -60, W + 120, H + 120);
  const split = t < IMPACT ? 1 : Math.max(0, 1 - (t - IMPACT) / .3);
  const tilt = 46;
  if (split > 0) {
    cx.save(); cx.beginPath(); cx.moveTo(-60, -60); cx.lineTo(mx + tilt, -60); cx.lineTo(mx - tilt, H + 60); cx.lineTo(-60, H + 60); cx.closePath(); cx.clip();
    drawTrack(t, mx, my, split);
    cx.restore();
    cx.save(); cx.beginPath(); cx.moveTo(mx + tilt, -60); cx.lineTo(W + 60, -60); cx.lineTo(W + 60, H + 60); cx.lineTo(mx - tilt, H + 60); cx.closePath(); cx.clip();
    drawPitch(t, mx, my, split);
    cx.restore();
    // Wagen und Ball fahren ueber die Naht hinweg aufeinander zu und beruehren sich genau beim Aufprall
    const sq = seg(t, IMPACT - .07, IMPACT);           // Stauchung im letzten Moment
    const carX = -60 + (mx - 184 - 6 + 60) * k + sq * 10;
    const bx = W + 40 - (W + 40 - (mx + 32)) * k - sq * 8;
    if (Math.random() < .9) emitSparks(carX - 40, my + 26, 3, .5);
    const blur = Math.pow(pre, 2); for (let g = 4; g >= 1; g--) { cx.globalAlpha = split * (.08 + .2 * blur) / g; drawCar(carX - g * (30 + 70 * blur), my, 1.15, t); }
    cx.globalAlpha = split; drawCar(carX, my, 1.15, t);
    for (let g = 3; g >= 1; g--) { cx.globalAlpha = split * (.06 + .18 * blur) / g; drawBall(bx + g * (24 + 50 * blur), my - 4, 32, -t * 9 + g * .2); }
    cx.globalAlpha = split;
    cx.save(); cx.translate(bx, my - 4); cx.scale(1 - sq * .3, 1 + sq * .22); cx.translate(-bx, -(my - 4));
    drawBall(bx, my - 4, 32, -t * 9);
    cx.restore();
    cx.globalAlpha = 1;
    // Einschlag-Stern im Moment der Beruehrung
    const st = seg(t, IMPACT - .1, IMPACT);
    if (st > 0) {
      cx.save(); cx.globalCompositeOperation = "lighter"; cx.translate(mx, my);
      for (let i = 0; i < 14; i++) {
        const a = i * .4488 + (i % 2) * .2, len = (i % 2 ? 60 : 130) * st;
        const g = cx.createLinearGradient(0, 0, Math.cos(a) * len, Math.sin(a) * len); g.addColorStop(0, "rgba(255,255,255,.95)"); g.addColorStop(1, "rgba(255,140,40,0)");
        cx.strokeStyle = g; cx.lineWidth = 4; cx.beginPath(); cx.moveTo(0, 0); cx.lineTo(Math.cos(a) * len, Math.sin(a) * len); cx.stroke();
      }
      const gl = cx.createRadialGradient(0, 0, 0, 0, 0, 70 * st); gl.addColorStop(0, "rgba(255,255,255,.9)"); gl.addColorStop(1, "rgba(255,120,30,0)");
      cx.fillStyle = gl; cx.beginPath(); cx.arc(0, 0, 70 * st, 0, 7); cx.fill();
      cx.restore();
    }
    // Energienaht mit Knistern
    cx.save(); cx.globalAlpha = split * (1 - seg(t, IMPACT - .28, IMPACT - .1)); cx.globalCompositeOperation = "lighter";
    for (let pass = 0; pass < 2; pass++) {
      cx.strokeStyle = pass ? "#ffffff" : "rgba(255,128,0,.8)"; cx.lineWidth = pass ? 2 : 10; cx.shadowColor = "#ff8000"; cx.shadowBlur = pass ? 10 : 30;
      cx.beginPath();
      for (let i = 0; i <= 24; i++) { const u = i / 24, yy = -60 + u * (H + 120), xx = mx + tilt - u * tilt * 2 + (Math.random() - .5) * (6 + pre * 18); i ? cx.lineTo(xx, yy) : cx.moveTo(xx, yy); }
      cx.stroke();
    }
    cx.restore();
    // kurz vor dem Aufprall: Flutlicht-Aufblitzen

  }
  if (t >= IMPACT) {
    if (!boomed) { boom(mx, my); breakApart(mx, my); boomed = true; }
    const e = t - IMPACT;
    // vermischte Stadion-Nacht: links rot, rechts gruen, Mitte orange
    const bg = cx.createLinearGradient(0, 0, W, 0); bg.addColorStop(0, "#2a0303"); bg.addColorStop(.5, "#1a0a04"); bg.addColorStop(1, "#04200f");
    cx.fillStyle = bg; cx.globalAlpha = 1 - split; cx.fillRect(-60, -60, W + 120, H + 120); cx.globalAlpha = 1;
    const core = cx.createRadialGradient(mx, my, 0, mx, my, Math.max(W, H) * .8);
    core.addColorStop(0, `rgba(255,150,60,${.55 * Math.max(.25, 1 - e / 1.8)})`); core.addColorStop(.4, "rgba(225,6,0,.12)"); core.addColorStop(1, "rgba(0,0,0,0)");
    cx.globalCompositeOperation = "lighter"; cx.fillStyle = core; cx.fillRect(-60, -60, W + 120, H + 120);
    // kreisende Flutlicht-Strahlen
    for (let i = 0; i < 6; i++) {
      const a = i * 1.047 + e * .6;
      const g = cx.createRadialGradient(mx, my, 0, mx, my, Math.max(W, H));
      g.addColorStop(0, "rgba(255,230,200,.16)"); g.addColorStop(1, "rgba(255,230,200,0)");
      cx.fillStyle = g; cx.beginPath(); cx.moveTo(mx, my); cx.arc(mx, my, Math.max(W, H), a, a + .12); cx.closePath(); cx.fill();
    }
    cx.globalCompositeOperation = "source-over";
    // Schockwellen mit Farbversatz
    for (let i = 0; i < 3; i++) {
      const x = seg(e, i * .09, .85 + i * .09); if (x <= 0 || x >= 1) continue;
      const R = 20 + x * Math.max(W, H) * .95;
      for (const [col, off] of [["255,40,40", -3], ["60,200,255", 3], ["255,255,255", 0]]) {
        cx.strokeStyle = `rgba(${col},${(1 - x) * (off ? .55 : .9)})`; cx.lineWidth = (off ? 3 : 5) * (1 - x) + 1;
        cx.beginPath(); cx.arc(mx + off, my, R, 0, 7); cx.stroke();
      }
    }
    stepParticles(dt, mx, my);
    stepDebris(dt, mx, my);
    if (e < .07) { cx.globalCompositeOperation = "difference"; cx.fillStyle = "#fff"; cx.fillRect(-60, -60, W + 120, H + 120); cx.globalCompositeOperation = "source-over"; }
    const fl = Math.max(0, .7 - e / .25);
    if (fl > 0) { const g = cx.createRadialGradient(mx, my, 0, mx, my, Math.max(W, H)); g.addColorStop(0, `rgba(255,255,255,${fl})`); g.addColorStop(1, `rgba(255,200,150,${fl * .6})`); cx.fillStyle = g; cx.fillRect(-60, -60, W + 120, H + 120); }
  } else {
    stepParticles(dt, mx, my);
  }
  cx.restore();
  // Vignette
  const v = cx.createRadialGradient(mx, my, Math.min(W, H) * .35, mx, my, Math.max(W, H) * .75); v.addColorStop(0, "rgba(0,0,0,0)"); v.addColorStop(1, "rgba(0,0,0,.65)");
  cx.fillStyle = v; cx.fillRect(0, 0, W, H);
}
