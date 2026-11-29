// Hochauflösende, kachelbare Boden-Texturen (512²), pixelweise erzeugt.
// RGB = Farb-/Helligkeits-Multiplikator um 0.5, A = Höhe (für das Relief im Shader).
import * as THREE from "three";
import { mulberry32 } from "../util.js";

const N = 512;

// ---------- kachelbares Rauschen ----------
function tileNoise(seed, period) {
  const rnd = mulberry32(seed);
  const v = new Float32Array(period * period);
  for (let i = 0; i < v.length; i++) v[i] = rnd();
  return (x, y) => {
    const xi = Math.floor(x), yi = Math.floor(y);
    const xf = x - xi, yf = y - yi;
    const u = xf * xf * (3 - 2 * xf), w = yf * yf * (3 - 2 * yf);
    const x0 = ((xi % period) + period) % period, x1 = (x0 + 1) % period;
    const y0 = ((yi % period) + period) % period, y1 = (y0 + 1) % period;
    const a = v[y0 * period + x0], b = v[y0 * period + x1], c = v[y1 * period + x0], d = v[y1 * period + x1];
    return a + (b - a) * u + (c - a) * w + (a - b - c + d) * u * w;
  };
}

function fbm(seed, base, oct) {
  const ns = [];
  for (let i = 0; i < oct; i++) ns.push([tileNoise(seed + i * 101, base << i), base << i]);
  return (px, py) => {
    let s = 0, amp = 1, m = 0;
    for (const [n, P] of ns) { s += n((px / N) * P, (py / N) * P) * amp; m += amp; amp *= 0.5; }
    return s / m;
  };
}

const sm = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
const rgba = (c, a = 1) => `rgba(${Math.round(c[0] * 255)},${Math.round(c[1] * 255)},${Math.round(c[2] * 255)},${a})`;
const grey = (v, a = 1) => rgba([v, v, v], a);

/** nahtlos: Objekte nahe am Rand zusätzlich versetzt zeichnen */
const M = 70;
function wrap(fn, o) {
  const xs = [0], ys = [0];
  if (o.x < M) xs.push(N); else if (o.x > N - M) xs.push(-N);
  if (o.y < M) ys.push(N); else if (o.y > N - M) ys.push(-N);
  for (const dx of xs) for (const dy of ys) fn(dx, dy);
}

/**
 * baseFn(x,y) -> [r,g,b,h] Grundschicht; objects = Liste {draw(ctx, dx, dy, isHeight)}
 * Objekte werden erst als weicher Schatten, dann farbig und in die Höhenkarte gezeichnet.
 */
function build(baseFn, objects, speckle = 0.06, seed = 1) {
  const cc = document.createElement("canvas"), hc = document.createElement("canvas");
  cc.width = cc.height = hc.width = hc.height = N;
  const cg = cc.getContext("2d", { willReadFrequently: true }), hg = hc.getContext("2d", { willReadFrequently: true });
  const ci = cg.createImageData(N, N), hi = hg.createImageData(N, N);
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
    const [r, g, b, h] = baseFn(x, y);
    const i = (y * N + x) * 4;
    ci.data[i] = r * 255; ci.data[i + 1] = g * 255; ci.data[i + 2] = b * 255; ci.data[i + 3] = 255;
    hi.data[i] = hi.data[i + 1] = hi.data[i + 2] = h * 255; hi.data[i + 3] = 255;
  }
  cg.putImageData(ci, 0, 0);
  hg.putImageData(hi, 0, 0);
  // Schatten (Kontakt-Verdunkelung): scharf auf eigene Ebene, dann EINMAL weichgezeichnet aufgetragen
  const sc = document.createElement("canvas");
  sc.width = sc.height = N;
  const sg = sc.getContext("2d");
  for (const o of objects) wrap((dx, dy) => o.draw(sg, dx + 1.6, dy + 1.8, "shadow"), o);
  cg.filter = "blur(1.5px)";
  for (const dx of [-N, 0, N]) for (const dy of [-N, 0, N]) cg.drawImage(sc, dx, dy);
  cg.filter = "none";
  for (const o of objects) wrap((dx, dy) => { o.draw(cg, dx, dy, "color"); o.draw(hg, dx, dy, "height"); }, o);
  // zusammenführen + feines Korn
  const c = cg.getImageData(0, 0, N, N).data, h = hg.getImageData(0, 0, N, N).data;
  const out = new Uint8Array(N * N * 4);
  const rnd = mulberry32(seed * 7 + 3);
  for (let i = 0; i < N * N; i++) {
    const k = 1 + (rnd() - 0.5) * speckle * 2;
    out[i * 4] = Math.min(255, c[i * 4] * k);
    out[i * 4 + 1] = Math.min(255, c[i * 4 + 1] * k);
    out[i * 4 + 2] = Math.min(255, c[i * 4 + 2] * k);
    out[i * 4 + 3] = h[i * 4];
  }
  const t = new THREE.DataTexture(out, N, N, THREE.RGBAFormat);
  t.colorSpace = THREE.NoColorSpace;
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.magFilter = THREE.LinearFilter;
  t.minFilter = THREE.LinearMipmapLinearFilter;
  t.generateMipmaps = true;
  t.anisotropy = 8;
  t.needsUpdate = true;
  return t;
}

// ---------- Objekt-Bausteine ----------
function stroke(x, y, a, len, w, col, h, bend = 0) {
  const ex = x + Math.cos(a) * len, ey = y + Math.sin(a) * len;
  const mx = (x + ex) / 2 + Math.cos(a + 1.57) * bend, my = (y + ey) / 2 + Math.sin(a + 1.57) * bend;
  return {
    x, y,
    draw(g, dx, dy, mode) {
      g.lineCap = "round";
      g.lineWidth = w;
      g.strokeStyle = mode === "shadow" ? "rgba(0,0,0,0.28)" : mode === "height" ? grey(h) : rgba(col);
      g.beginPath();
      g.moveTo(x + dx, y + dy);
      g.quadraticCurveTo(mx + dx, my + dy, ex + dx, ey + dy);
      g.stroke();
    },
  };
}

function leaf(x, y, a, len, wid, col, h) {
  return {
    x, y,
    draw(g, dx, dy, mode) {
      g.save();
      g.translate(x + dx, y + dy);
      g.rotate(a);
      g.beginPath();
      g.moveTo(-len / 2, 0);
      g.quadraticCurveTo(0, -wid, len / 2, 0);
      g.quadraticCurveTo(0, wid, -len / 2, 0);
      g.fillStyle = mode === "shadow" ? "rgba(0,0,0,0.32)" : mode === "height" ? grey(h) : rgba(col);
      g.fill();
      if (mode === "color") {
        g.strokeStyle = rgba(col.map((v) => v * 0.6), 0.8);
        g.lineWidth = 0.8;
        g.beginPath(); g.moveTo(-len / 2 - 2, 0); g.lineTo(len / 2, 0); g.stroke();
        g.strokeStyle = rgba(col.map((v) => v * 0.7), 0.9);
        g.lineWidth = 1;
        g.stroke();
      }
      g.restore();
    },
  };
}

function pebble(x, y, r, v, h) {
  return {
    x, y,
    draw(g, dx, dy, mode) {
      const px = x + dx, py = y + dy;
      g.beginPath();
      g.ellipse(px, py, r, r * 0.8, 0.4, 0, Math.PI * 2);
      if (mode === "shadow") { g.fillStyle = "rgba(0,0,0,0.45)"; g.fill(); return; }
      if (mode === "height") {
        const gr = g.createRadialGradient(px - r * 0.2, py - r * 0.2, 0, px, py, r);
        gr.addColorStop(0, grey(h)); gr.addColorStop(1, grey(h * 0.6));
        g.fillStyle = gr; g.fill(); return;
      }
      const gr = g.createRadialGradient(px - r * 0.35, py - r * 0.4, r * 0.1, px, py, r);
      gr.addColorStop(0, grey(Math.min(1, v * 1.35)));
      gr.addColorStop(0.7, grey(v));
      gr.addColorStop(1, grey(v * 0.62));
      g.fillStyle = gr;
      g.fill();
    },
  };
}

function blob(x, y, r, col, h, alpha = 1) {
  return {
    x, y,
    draw(g, dx, dy, mode) {
      if (mode === "shadow") return;
      g.beginPath();
      g.arc(x + dx, y + dy, r, 0, Math.PI * 2);
      g.fillStyle = mode === "height" ? grey(h, alpha) : rgba(col, alpha);
      g.fill();
    },
  };
}

// ---------- Texturen ----------
export function forestFloorTex() {
  const soil = fbm(201, 4, 5), moss = fbm(202, 3, 4), damp = fbm(203, 2, 3);
  const rnd = mulberry32(204);
  const base = (x, y) => {
    const s = soil(x, y), m = sm(0.58, 0.68, moss(x, y)), d = damp(x, y);
    let r = mix(0.36, 0.6, s), g = mix(0.32, 0.52, s), b = mix(0.27, 0.42, s);
    r = mix(r, r * 0.8, d); g = mix(g, g * 0.82, d); b = mix(b, b * 0.85, d);
    // Moos
    r = mix(r, 0.4, m); g = mix(g, 0.62, m); b = mix(b, 0.3, m);
    return [r, g, b, mix(0.25, 0.5, s) + m * 0.12];
  };
  const objs = [];
  const needleCols = [[0.72, 0.52, 0.34], [0.62, 0.44, 0.3], [0.35, 0.28, 0.22], [0.8, 0.62, 0.42], [0.5, 0.42, 0.34]];
  for (let i = 0; i < 5200; i++) {
    const c = needleCols[Math.floor(rnd() * needleCols.length)];
    objs.push(stroke(rnd() * N, rnd() * N, rnd() * 6.28, 7 + rnd() * 9, 1.1 + rnd() * 0.6, c, 0.55 + rnd() * 0.15, (rnd() - 0.5) * 3));
  }
  const leafCols = [[0.92, 0.55, 0.28], [0.8, 0.35, 0.22], [0.9, 0.76, 0.34], [0.55, 0.38, 0.26], [0.68, 0.5, 0.3]];
  for (let i = 0; i < 230; i++) {
    const c = leafCols[Math.floor(rnd() * leafCols.length)].map((v) => v * (0.8 + rnd() * 0.3));
    const L = 10 + rnd() * 12;
    objs.push(leaf(rnd() * N, rnd() * N, rnd() * 6.28, L, L * (0.3 + rnd() * 0.15), c, 0.72));
  }
  for (let i = 0; i < 55; i++) {
    const x = rnd() * N, y = rnd() * N, a = rnd() * 6.28, L = 25 + rnd() * 45;
    objs.push(stroke(x, y, a, L, 2.4 + rnd() * 1.6, [0.3, 0.24, 0.19], 0.85, (rnd() - 0.5) * 8));
    for (let k = 0; k < 2; k++) {
      const t = 0.3 + rnd() * 0.5;
      objs.push(stroke(x + Math.cos(a) * L * t, y + Math.sin(a) * L * t, a + (rnd() < 0.5 ? 0.7 : -0.7), 8 + rnd() * 10, 1.4, [0.32, 0.26, 0.2], 0.8));
    }
  }
  // Zapfen
  for (let i = 0; i < 14; i++) {
    const x = rnd() * N, y = rnd() * N, a = rnd() * 6.28;
    objs.push(leaf(x, y, a, 20, 8, [0.5, 0.36, 0.24], 0.95));
    for (let k = 0; k < 6; k++) objs.push(blob(x + Math.cos(a) * (k - 2.5) * 3, y + Math.sin(a) * (k - 2.5) * 3, 2.2, [0.36, 0.25, 0.17], 0.9));
  }
  return build(base, objs, 0.025, 1);
}

export function grassGroundTex() {
  const soil = fbm(301, 4, 5), dry = fbm(302, 3, 4);
  const rnd = mulberry32(303);
  const base = (x, y) => {
    const s = soil(x, y), d = sm(0.45, 0.75, dry(x, y));
    const r = mix(mix(0.38, 0.52, s), 0.6, d * 0.5), g = mix(mix(0.42, 0.56, s), 0.55, d * 0.5), b = mix(0.3, 0.4, s);
    return [r, g, b, mix(0.3, 0.45, s)];
  };
  const objs = [];
  const cols = [[0.55, 0.66, 0.36], [0.42, 0.55, 0.3], [0.72, 0.68, 0.4], [0.82, 0.74, 0.44], [0.36, 0.44, 0.26]];
  for (let i = 0; i < 7000; i++) {
    const c = cols[Math.floor(rnd() * cols.length)];
    objs.push(stroke(rnd() * N, rnd() * N, -1.57 + (rnd() - 0.5) * 2.2, 5 + rnd() * 9, 1 + rnd() * 0.7, c, 0.6 + rnd() * 0.2, (rnd() - 0.5) * 3));
  }
  for (let i = 0; i < 160; i++) {
    const x = rnd() * N, y = rnd() * N;
    for (let k = 0; k < 3; k++) objs.push(blob(x + Math.cos(k * 2.1) * 2.5, y + Math.sin(k * 2.1) * 2.5, 2.4, [0.45, 0.6, 0.32], 0.7));
  }
  for (let i = 0; i < 90; i++) objs.push(pebble(rnd() * N, rnd() * N, 1.5 + rnd() * 2.5, 0.55 + rnd() * 0.2, 0.8));
  return build(base, objs, 0.025, 2);
}

export function dirtTex() {
  const soil = fbm(401, 4, 6), wet = fbm(402, 2, 3);
  const rnd = mulberry32(403);
  const base = (x, y) => {
    const s = soil(x, y), w = sm(0.55, 0.8, wet(x, y));
    const v = mix(0.36, 0.62, s) * (1 - w * 0.25);
    return [v * 1.04, v, v * 0.92, mix(0.2, 0.55, s) - w * 0.1];
  };
  const objs = [];
  for (let i = 0; i < 1100; i++) {
    const r = rnd() < 0.85 ? 0.8 + rnd() * 2 : 2.5 + rnd() * 5;
    objs.push(pebble(rnd() * N, rnd() * N, r, 0.42 + rnd() * 0.35, 0.7 + r * 0.04));
  }
  for (let i = 0; i < 30; i++) {
    let x = rnd() * N, y = rnd() * N, a = rnd() * 6.28;
    for (let k = 0; k < 8; k++) {
      const L = 6 + rnd() * 8;
      objs.push(stroke(x, y, a, L, 1.2, [0.22, 0.2, 0.18], 0.05));
      x += Math.cos(a) * L; y += Math.sin(a) * L; a += (rnd() - 0.5) * 1.1;
    }
  }
  for (let i = 0; i < 400; i++) objs.push(stroke(rnd() * N, rnd() * N, rnd() * 6.28, 3 + rnd() * 6, 1, [0.62, 0.5, 0.36], 0.55));
  return build(base, objs, 0.025, 3);
}

export function rockTex() {
  const stone = fbm(501, 3, 6), lichen = fbm(502, 6, 3), grain = fbm(503, 32, 2);
  const rnd = mulberry32(504);
  const base = (x, y) => {
    const s = stone(x, y), l = sm(0.62, 0.7, lichen(x, y)), gr = grain(x, y);
    let v = mix(0.36, 0.64, s) + (gr - 0.5) * 0.12;
    let r = v, g = v, b = v * 1.02;
    r = mix(r, 0.62, l * 0.7); g = mix(g, 0.64, l * 0.7); b = mix(b, 0.48, l * 0.7);
    return [r, g, b, mix(0.3, 0.7, s)];
  };
  const objs = [];
  for (let i = 0; i < 34; i++) {
    let x = rnd() * N, y = rnd() * N, a = rnd() * 6.28;
    const w = 0.8 + rnd() * 1.8;
    for (let k = 0; k < 12; k++) {
      const L = 8 + rnd() * 10;
      objs.push(stroke(x, y, a, L, w, [0.16, 0.16, 0.17], 0.0));
      x += Math.cos(a) * L; y += Math.sin(a) * L; a += (rnd() - 0.5) * 0.9;
    }
  }
  for (let i = 0; i < 90; i++) objs.push(blob(rnd() * N, rnd() * N, 1.5 + rnd() * 4, rnd() < 0.6 ? [0.45, 0.6, 0.36] : [0.72, 0.72, 0.58], 0.72, 0.85));
  return build(base, objs, 0.025, 4);
}
