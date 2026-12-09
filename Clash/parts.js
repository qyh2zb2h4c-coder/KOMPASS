// Realistischerer Rennwagen (moderne Formel-Silhouette, eigene Lackierung, keine Marken)
// und ein echter Fussball (abgestumpftes Ikosaeder, 12 Fuenfecke, 20 Sechsecke, 3D gedreht).

function drawCar(x, y, s, t) {
  cx.save(); cx.translate(x, y); cx.scale(s, s);
  const carbon = "#15161b", carbon2 = "#22242b";
  // Bodenschatten
  const sh = cx.createRadialGradient(0, 30, 10, 0, 30, 160); sh.addColorStop(0, "rgba(0,0,0,.75)"); sh.addColorStop(1, "rgba(0,0,0,0)");
  cx.fillStyle = sh; cx.beginPath(); cx.ellipse(0, 31, 160, 9, 0, 0, 7); cx.fill();
  // Unterboden mit Plankenglow
  cx.fillStyle = carbon; cx.fillRect(-112, 14, 236, 6);
  cx.fillStyle = "rgba(255,130,40,.5)"; cx.filter = "blur(5px)"; cx.fillRect(-100, 19, 210, 4); cx.filter = "none";
  // Diffusor
  cx.fillStyle = carbon; cx.beginPath(); cx.moveTo(-112, 14); cx.lineTo(-132, 6); cx.lineTo(-132, 20); cx.lineTo(-112, 20); cx.closePath(); cx.fill();

  // Heckfluegel: Endplatte, Hauptblatt, DRS-Klappe, Beam-Wing
  cx.fillStyle = carbon; cx.beginPath(); cx.moveTo(-146, -40); cx.lineTo(-118, -42); cx.lineTo(-116, 4); cx.lineTo(-140, 8); cx.closePath(); cx.fill();
  const ep = cx.createLinearGradient(-146, 0, -116, 0); ep.addColorStop(0, "#c40500"); ep.addColorStop(1, "#ff3b2f");
  cx.fillStyle = ep; cx.beginPath(); cx.moveTo(-146, -40); cx.lineTo(-118, -42); cx.lineTo(-118, -30); cx.lineTo(-146, -28); cx.closePath(); cx.fill();
  cx.fillStyle = carbon2; cx.beginPath(); cx.moveTo(-150, -34); cx.quadraticCurveTo(-132, -42, -112, -38); cx.lineTo(-112, -33); cx.quadraticCurveTo(-132, -36, -150, -30); cx.closePath(); cx.fill();
  cx.fillStyle = "#ff8000"; cx.beginPath(); cx.moveTo(-148, -44); cx.quadraticCurveTo(-132, -50, -114, -46); cx.lineTo(-114, -42); cx.quadraticCurveTo(-132, -45, -148, -40); cx.closePath(); cx.fill();
  cx.fillStyle = carbon2; cx.fillRect(-138, 0, 22, 4);
  // Pylon
  cx.fillStyle = carbon; cx.fillRect(-122, -34, 4, 26);

  // Motorabdeckung mit Haifischflosse und Airbox
  const body = cx.createLinearGradient(0, -48, 0, 16);
  body.addColorStop(0, "#ff5a4a"); body.addColorStop(.35, "#e10600"); body.addColorStop(.8, "#9a0300"); body.addColorStop(1, "#4a0100");
  cx.fillStyle = body;
  cx.beginPath();
  cx.moveTo(-118, 12); cx.lineTo(-118, -2);
  cx.quadraticCurveTo(-70, -14, -24, -36);       // Motorabdeckung steigt zur Airbox
  cx.lineTo(-10, -46); cx.lineTo(4, -46); cx.lineTo(8, -36); // Airbox
  cx.lineTo(10, -26);
  cx.quadraticCurveTo(40, -26, 60, -20);          // Cockpitrand zum Monocoque
  cx.quadraticCurveTo(110, -6, 150, 6);           // lange, flache Nase
  cx.lineTo(150, 10); cx.quadraticCurveTo(100, 8, 60, 10);
  cx.lineTo(44, 14); cx.lineTo(-118, 14); cx.closePath(); cx.fill();
  // Haifischflosse
  cx.fillStyle = "rgba(255,255,255,.9)"; cx.beginPath(); cx.moveTo(-104, -6); cx.quadraticCurveTo(-60, -22, -26, -40); cx.lineTo(-26, -34); cx.quadraticCurveTo(-62, -16, -104, -3); cx.closePath(); cx.fill();
  // Airbox-Oeffnung
  cx.fillStyle = "#050507"; cx.beginPath(); cx.moveTo(-6, -44); cx.lineTo(4, -44); cx.lineTo(6, -38); cx.lineTo(-4, -38); cx.closePath(); cx.fill();

  // Seitenkasten mit Undercut
  const pod = cx.createLinearGradient(0, -20, 0, 14); pod.addColorStop(0, "#ff2a1d"); pod.addColorStop(1, "#7a0200");
  cx.fillStyle = pod;
  cx.beginPath(); cx.moveTo(-86, -10); cx.quadraticCurveTo(-30, -22, 30, -18); cx.quadraticCurveTo(40, -16, 42, -8);
  cx.quadraticCurveTo(30, 2, 22, 10); cx.lineTo(-80, 12); cx.closePath(); cx.fill();
  cx.fillStyle = "#050507"; cx.beginPath(); cx.moveTo(30, -17); cx.quadraticCurveTo(40, -15, 41, -8); cx.lineTo(33, -8); cx.closePath(); cx.fill();
  // Papaya-Streifen ueber Seitenkasten bis in die Nase
  cx.fillStyle = "#ff8000"; cx.beginPath(); cx.moveTo(-80, 0); cx.quadraticCurveTo(-20, -8, 40, -8); cx.quadraticCurveTo(100, -4, 148, 6);
  cx.lineTo(148, 8); cx.quadraticCurveTo(100, 1, 40, -3); cx.quadraticCurveTo(-20, -2, -80, 5); cx.closePath(); cx.fill();
  // Startnummer auf der Motorabdeckung
  cx.fillStyle = "#fff"; cx.font = "900 italic 12px -apple-system,system-ui,sans-serif"; cx.fillText("7", 96, -4);
  // Glanzkanten
  cx.strokeStyle = "rgba(255,255,255,.6)"; cx.lineWidth = 1.2;
  cx.beginPath(); cx.moveTo(-112, -3); cx.quadraticCurveTo(-70, -15, -26, -36); cx.moveTo(60, -19); cx.quadraticCurveTo(110, -5, 148, 6); cx.stroke();

  // Fahrer, Halo, Spiegel
  const helm = cx.createRadialGradient(18, -34, 1, 20, -30, 10); helm.addColorStop(0, "#fff3e6"); helm.addColorStop(.5, "#ff8000"); helm.addColorStop(1, "#a84a00");
  cx.fillStyle = helm; cx.beginPath(); cx.arc(20, -30, 9, Math.PI, 0); cx.lineTo(29, -24); cx.lineTo(11, -24); cx.closePath(); cx.fill();
  cx.fillStyle = "#0a0a0c"; cx.fillRect(18, -33, 11, 3);
  cx.strokeStyle = carbon; cx.lineWidth = 4.5; cx.lineCap = "round";
  cx.beginPath(); cx.moveTo(4, -32); cx.quadraticCurveTo(26, -44, 48, -24); cx.stroke();
  cx.lineWidth = 3.5; cx.beginPath(); cx.moveTo(46, -26); cx.lineTo(50, -16); cx.stroke();
  cx.strokeStyle = carbon2; cx.lineWidth = 2; cx.beginPath(); cx.moveTo(36, -22); cx.lineTo(40, -30); cx.stroke();
  cx.fillStyle = carbon; cx.beginPath(); cx.ellipse(41, -31, 5, 2.5, -.2, 0, 7); cx.fill();
  cx.lineCap = "butt";

  // Radaufhaengung (Querlenker)
  cx.strokeStyle = carbon; cx.lineWidth = 2;
  cx.beginPath(); cx.moveTo(60, -6); cx.lineTo(102, 6); cx.moveTo(60, 6); cx.lineTo(102, 10); cx.moveTo(-60, -4); cx.lineTo(-92, 4); cx.moveTo(-60, 8); cx.lineTo(-92, 10); cx.stroke();

  // Frontfluegel: drei Elemente und Endplatte
  for (let i = 0; i < 3; i++) {
    cx.fillStyle = i === 2 ? "#ff8000" : carbon2;
    cx.beginPath(); cx.moveTo(112 + i * 4, 18 - i * 5); cx.quadraticCurveTo(134, 15 - i * 6, 156, 18 - i * 4); cx.lineTo(156, 21 - i * 4); cx.quadraticCurveTo(134, 19 - i * 6, 112 + i * 4, 21 - i * 5); cx.closePath(); cx.fill();
  }
  cx.fillStyle = "#e10600"; cx.beginPath(); cx.moveTo(150, 4); cx.lineTo(160, 6); cx.lineTo(160, 24); cx.lineTo(148, 24); cx.closePath(); cx.fill();

  // Reifen: breite Flanken, farbiger Ring, Felgenabdeckung, Bewegungsunschaerfe
  for (const [wx, wr] of [[-92, 25], [98, 23]]) {
    const tyre = cx.createRadialGradient(wx - 6, 6, 4, wx, 12, wr); tyre.addColorStop(0, "#2c2d33"); tyre.addColorStop(1, "#08080a");
    cx.fillStyle = tyre; cx.beginPath(); cx.arc(wx, 12, wr, 0, 7); cx.fill();
    cx.strokeStyle = "#ffd400"; cx.lineWidth = 1.6; cx.beginPath(); cx.arc(wx, 12, wr * .78, 0, 7); cx.stroke();
    const rim = cx.createRadialGradient(wx - 3, 9, 1, wx, 12, wr * .62); rim.addColorStop(0, "#4a4e57"); rim.addColorStop(1, "#16171b");
    cx.fillStyle = rim; cx.beginPath(); cx.arc(wx, 12, wr * .6, 0, 7); cx.fill();
    cx.strokeStyle = "rgba(255,255,255,.22)"; cx.lineWidth = 2;
    for (let k = 0; k < 4; k++) { const a = t * 48 + k * 1.57; cx.beginPath(); cx.arc(wx, 12, wr * .9, a, a + .7); cx.stroke(); }
    cx.fillStyle = "#e10600"; cx.beginPath(); cx.arc(wx, 12, 3, 0, 7); cx.fill();
  }
  // Regenlicht
  if (Math.floor(t * 8) % 2 === 0) { cx.fillStyle = "#ff2a2a"; cx.shadowColor = "#ff2a2a"; cx.shadowBlur = 20; cx.fillRect(-142, -6, 5, 6); cx.shadowBlur = 0; }
  cx.restore();
}

// ---------- Fussball als echtes abgestumpftes Ikosaeder ----------
const BALL = (() => {
  const p = (1 + Math.sqrt(5)) / 2;
  const ico = [[0, 1, p], [0, -1, p], [0, 1, -p], [0, -1, -p], [1, p, 0], [-1, p, 0], [1, -p, 0], [-1, -p, 0], [p, 0, 1], [-p, 0, 1], [p, 0, -1], [-p, 0, -1]];
  const norm = v => { const l = Math.hypot(...v); return v.map(c => c / l); };
  const d2 = (a, b) => (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2;
  const edges = [];
  for (let i = 0; i < 12; i++) for (let j = i + 1; j < 12; j++) if (Math.abs(d2(ico[i], ico[j]) - 4) < .01) edges.push([i, j]);
  const verts = [], pent = ico.map(() => []);
  for (const [i, j] of edges) {
    const a = ico[i], b = ico[j];
    const v1 = norm(a.map((c, k) => c + (b[k] - c) / 3)), v2 = norm(a.map((c, k) => c + 2 * (b[k] - c) / 3));
    pent[i].push(verts.length); verts.push(v1); pent[j].push(verts.length); verts.push(v2);
  }
  // Fuenfecke um ihre Mitte sortieren
  const faces = pent.map((idx, i) => {
    const c = norm(ico[i]); const ref = verts[idx[0]];
    const u = norm(ref.map((x, k) => x - c[k] * (ref[0] * c[0] + ref[1] * c[1] + ref[2] * c[2])));
    const w = [c[1] * u[2] - c[2] * u[1], c[2] * u[0] - c[0] * u[2], c[0] * u[1] - c[1] * u[0]];
    return idx.slice().sort((a, b) => {
      const ang = v => Math.atan2(v[0] * w[0] + v[1] * w[1] + v[2] * w[2], v[0] * u[0] + v[1] * u[1] + v[2] * u[2]);
      return ang(verts[a]) - ang(verts[b]);
    });
  });
  let m = 9; for (let i = 0; i < 60; i++) for (let j = i + 1; j < 60; j++) m = Math.min(m, d2(verts[i], verts[j]));
  const seams = [];
  for (let i = 0; i < 60; i++) for (let j = i + 1; j < 60; j++) if (d2(verts[i], verts[j]) < m * 1.05) seams.push([i, j]);
  return { verts, faces, seams };
})();

function slerp(a, b, u) { const v = a.map((c, k) => c + (b[k] - c) * u), l = Math.hypot(...v); return v.map(c => c / l); }

function drawBall(x, y, r, spin) {
  // Bewegungsspur und Schatten
  const tr = cx.createLinearGradient(x, 0, x + r * 5, 0); tr.addColorStop(0, "rgba(255,255,255,.3)"); tr.addColorStop(1, "rgba(255,255,255,0)");
  cx.fillStyle = tr; cx.beginPath(); cx.moveTo(x, y - r * .8); cx.lineTo(x + r * 5, y - r * .2); cx.lineTo(x + r * 5, y + r * .2); cx.lineTo(x, y + r * .8); cx.fill();
  cx.fillStyle = "rgba(0,0,0,.5)"; cx.beginPath(); cx.ellipse(x, y + r + 6, r * .95, r * .2, 0, 0, 7); cx.fill();
  // Drehung: rollt nach links (um die z-Achse) plus leichte Neigung
  const a = spin, b = .45;
  const rot = v => {
    let [X, Y, Z] = v;
    let x1 = X * Math.cos(a) - Y * Math.sin(a), y1 = X * Math.sin(a) + Y * Math.cos(a);
    let y2 = y1 * Math.cos(b) - Z * Math.sin(b), z2 = y1 * Math.sin(b) + Z * Math.cos(b);
    return [x1, y2, z2];
  };
  const P = BALL.verts.map(rot);
  cx.save(); cx.beginPath(); cx.arc(x, y, r, 0, 7); cx.clip();
  const base = cx.createRadialGradient(x - r * .35, y - r * .4, r * .1, x, y, r * 1.05);
  base.addColorStop(0, "#ffffff"); base.addColorStop(.55, "#eef0f4"); base.addColorStop(1, "#8e95a2");
  cx.fillStyle = base; cx.fillRect(x - r, y - r, r * 2, r * 2);
  // Naehte
  cx.strokeStyle = "rgba(60,64,75,.45)"; cx.lineWidth = Math.max(.6, r * .03);
  for (const [i, j] of BALL.seams) {
    if (P[i][2] < 0 && P[j][2] < 0) continue;
    cx.beginPath();
    for (let k = 0; k <= 4; k++) { const v = slerp(P[i], P[j], k / 4); if (v[2] < -.05) continue; k ? cx.lineTo(x + v[0] * r, y + v[1] * r) : cx.moveTo(x + v[0] * r, y + v[1] * r); }
    cx.stroke();
  }
  // Schwarze Fuenfecke, Rand gekruemmt, zum Rand hin dunkler
  for (const f of BALL.faces) {
    const c = f.reduce((s, i) => s.map((q, k) => q + P[i][k]), [0, 0, 0]).map(q => q / 5);
    if (c[2] < -.15) continue;
    cx.beginPath();
    for (let e = 0; e < 5; e++) {
      const A = P[f[e]], B = P[f[(e + 1) % 5]];
      for (let k = 0; k < 4; k++) { const v = slerp(A, B, k / 4); const px = x + v[0] * r, py = y + v[1] * r; (e || k) ? cx.lineTo(px, py) : cx.moveTo(px, py); }
    }
    cx.closePath();
    cx.fillStyle = `rgb(${16 + c[2] * 14},${17 + c[2] * 14},${22 + c[2] * 16})`; cx.fill();
  }
  // Licht und Kugelschatten
  const shade = cx.createRadialGradient(x - r * .3, y - r * .35, r * .2, x, y, r);
  shade.addColorStop(0, "rgba(0,0,0,0)"); shade.addColorStop(.75, "rgba(0,0,0,.08)"); shade.addColorStop(1, "rgba(0,0,0,.45)");
  cx.fillStyle = shade; cx.fillRect(x - r, y - r, r * 2, r * 2);
  const spec = cx.createRadialGradient(x - r * .42, y - r * .48, 0, x - r * .42, y - r * .48, r * .45);
  spec.addColorStop(0, "rgba(255,255,255,.85)"); spec.addColorStop(1, "rgba(255,255,255,0)");
  cx.fillStyle = spec; cx.fillRect(x - r, y - r, r * 2, r * 2);
  cx.restore();
}
