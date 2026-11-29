// Modelle + Animation für Rehe und Wölfe.
// Jedes Tier ist EIN SkinnedMesh (Körper) + EIN SkinnedMesh (Fellkarten) mit eigenem Skelett.
// Geometrien und Materialien werden pro Variante einmal gebaut und geteilt.
import * as THREE from "three";
import { G, nightFactor } from "./state.js";
import { patchFoliage } from "./render/atmo.js";
import { makeHalo } from "./render/halo.js";
import { clamp, lerp, smoothstep, mulberry32 } from "./util.js";
import { tube, ellipsoid } from "./render/shapes.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const C = (hex) => new THREE.Color(hex);
const TAU = Math.PI * 2;

/** Gewichtet Ecken entlang der Höhe auf eine Knochenkette (für Läufe). chain: [[bone, yAb], ...] von oben nach unten */
function ySkin(chain, bw = 0.035) {
  return (p) => {
    for (let i = chain.length - 1; i > 0; i--) {
      const yj = chain[i][1];
      if (p.y < yj + bw) {
        const w = smoothstep(yj + bw, yj - bw, p.y);
        return [[chain[i][0], w], [chain[i - 1][0], 1 - w]];
      }
    }
    return [[chain[0][0], 1]];
  };
}

/** Rumpf: vorne Brust-, hinten Beckenknochen, dazwischen der Körper */
function torsoSkin(B) {
  return (p) => {
    const wc = smoothstep(-0.02, -0.22, p.z), wp = smoothstep(0.02, 0.22, p.z);
    return [[B.chest, wc], [B.pelvis, wp], [B.body, Math.max(0, 1 - wc - wp)]];
  };
}

function furTexture() {
  const c = document.createElement("canvas");
  c.width = 64; c.height = 128;
  const g = c.getContext("2d");
  const rnd = mulberry32(17);
  // fast unsichtbarer heller Grund: verhindert dunkle Säume beim Filtern/Mipmapping
  g.fillStyle = "rgba(225,225,225,0.012)";
  g.fillRect(0, 0, 64, 128);
  g.lineCap = "round";
  // einzelne Strähnen mit Lücken; Wurzel etwas dunkler als die Spitze
  for (let i = 0; i < 60; i++) {
    const x0 = 3 + rnd() * 58;
    const v = 228 + Math.floor(rnd() * 27);
    const grd = g.createLinearGradient(0, 128, 0, 0);
    grd.addColorStop(0, `rgba(${v - 34},${v - 34},${v - 34},1)`);
    grd.addColorStop(1, `rgba(${v},${v},${v},1)`);
    g.strokeStyle = grd;
    g.lineWidth = 0.9 + rnd() * 1.7;
    g.beginPath();
    g.moveTo(x0, 128);
    const bend = (rnd() - 0.5) * 18;
    g.quadraticCurveTo(x0 + bend * 0.4, 70, x0 + bend, 4 + rnd() * 56);
    g.stroke();
  }
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

// ---------------------------------------------------------------- Bauen (Körper + Fell + Skin-Gewichte)

class Builder {
  constructor(seed) {
    this.rnd = mulberry32(seed);
    this.b = { pos: [], nor: [], col: [], si: [], sw: [], idx: [] };
    this.f = { pos: [], nor: [], col: [], si: [], sw: [], uv: [], idx: [] };
  }

  static push(t, p, n, c, skin) {
    t.pos.push(p.x, p.y, p.z);
    t.nor.push(n.x, n.y, n.z);
    t.col.push(c.r, c.g, c.b);
    let sum = 0;
    for (const s of skin) sum += s[1];
    for (let i = 0; i < 4; i++) {
      const s = skin[i];
      t.si.push(s ? s[0] : 0);
      t.sw.push(s ? s[1] / (sum || 1) : 0);
    }
  }

  /**
   * geo: indizierte Geometrie im Modellraum
   * color: Hex oder (p, n) => THREE.Color
   * skin: Knochenindex oder (p) => [[bone, w], ...]
   * fur: { n, len, w, lift, flow: Vector3, tip, jitter }
   */
  add(geo, color, skin, fur = null) {
    if (!geo.attributes.normal) geo.computeVertexNormals();
    const P = geo.attributes.position, N = geo.attributes.normal, I = geo.index;
    const colorAt = typeof color === "function" ? color : (() => { const c = C(color); return () => c; })();
    const skinAt = typeof skin === "function" ? skin : () => [[skin, 1]];
    const t = this.b, base = t.pos.length / 3;
    const p = V(0, 0, 0), n = V(0, 0, 0);
    for (let i = 0; i < P.count; i++) {
      p.fromBufferAttribute(P, i);
      n.fromBufferAttribute(N, i).normalize();
      Builder.push(t, p, n, colorAt(p, n), skinAt(p));
    }
    if (I) for (let i = 0; i < I.count; i++) t.idx.push(base + I.getX(i));
    else for (let i = 0; i < P.count; i++) t.idx.push(base + i);
    if (fur) this.addFur(geo, colorAt, skinAt, fur);
  }

  addFur(geo, colorAt, skinAt, o) {
    const P = geo.attributes.position, I = geo.index;
    const tris = [], areas = [];
    const a = V(0, 0, 0), b = V(0, 0, 0), c = V(0, 0, 0), e1 = V(0, 0, 0), e2 = V(0, 0, 0);
    let total = 0;
    const triCount = (I ? I.count : P.count) / 3;
    for (let i = 0; i < triCount; i++) {
      const ia = I ? I.getX(i * 3) : i * 3, ib = I ? I.getX(i * 3 + 1) : i * 3 + 1, ic = I ? I.getX(i * 3 + 2) : i * 3 + 2;
      a.fromBufferAttribute(P, ia); b.fromBufferAttribute(P, ib); c.fromBufferAttribute(P, ic);
      const ar = e1.subVectors(b, a).cross(e2.subVectors(c, a)).length() / 2;
      if (ar < 1e-7) continue;
      total += ar;
      tris.push([ia, ib, ic]);
      areas.push(total);
    }
    const rnd = this.rnd, t = this.f;
    const flow = (o.flow || V(0, -0.35, 1)).clone().normalize();
    const p = V(0, 0, 0), n = V(0, 0, 0), d = V(0, 0, 0), s = V(0, 0, 0), q = V(0, 0, 0);
    for (let k = 0; k < o.n; k++) {
      // Dreieck nach Fläche wählen
      const r = rnd() * total;
      let lo = 0, hi = areas.length - 1;
      while (lo < hi) { const m = (lo + hi) >> 1; if (areas[m] < r) lo = m + 1; else hi = m; }
      const [ia, ib, ic] = tris[lo];
      a.fromBufferAttribute(P, ia); b.fromBufferAttribute(P, ib); c.fromBufferAttribute(P, ic);
      let u = rnd(), v = rnd();
      if (u + v > 1) { u = 1 - u; v = 1 - v; }
      p.copy(a).addScaledVector(e1.subVectors(b, a), u).addScaledVector(e2.subVectors(c, a), v);
      n.crossVectors(e1, e2).normalize();
      if (o.where && !o.where(p, n)) continue;
      // Wuchsrichtung: entlang des Körpers (flow), etwas abstehend (lift)
      d.copy(flow).addScaledVector(n, -flow.dot(n));
      if (d.lengthSq() < 1e-4) d.set(0, -1, 0).addScaledVector(n, n.y);
      d.normalize().multiplyScalar(1).addScaledVector(n, o.lift ?? 0.35).normalize();
      s.crossVectors(d, n).normalize();
      const len = o.len * (0.7 + rnd() * 0.6), w = o.w * (0.7 + rnd() * 0.6);
      const col = colorAt(p, n).clone().multiplyScalar(0.85 + rnd() * 0.3 * (o.jitter ?? 1));
      const tip = col.clone().multiplyScalar(o.tip ?? 1);
      const skin = skinAt(p);
      const base = t.pos.length / 3;
      // Licht-Normale leicht nach oben: herabhängendes Fell wird sonst schwarz
      const ln = this._ln || (this._ln = V(0, 0, 0));
      // nur leicht anheben, damit Karten und Körper darunter gleich hell wirken (sonst fleckig)
      ln.copy(n).multiplyScalar(0.85).add(d.clone().multiplyScalar(0.05)).add(V(0, 0.22, 0)).normalize();
      q.copy(p).addScaledVector(n, -0.006);
      const corners = [
        [q.clone().addScaledVector(s, -w / 2), col, 0, 0],
        [q.clone().addScaledVector(s, w / 2), col, 1, 0],
        [q.clone().addScaledVector(s, w * 0.4).addScaledVector(d, len), tip, 1, 1],
        [q.clone().addScaledVector(s, -w * 0.4).addScaledVector(d, len), tip, 0, 1],
      ];
      for (const [cp, cc, uu, vv] of corners) {
        Builder.push(t, cp, ln, cc, skin);
        t.uv.push(uu, vv);
      }
      t.idx.push(base, base + 1, base + 2, base, base + 2, base + 3);
    }
  }

  static geo(t, uv = false) {
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(t.pos, 3));
    g.setAttribute("normal", new THREE.Float32BufferAttribute(t.nor, 3));
    g.setAttribute("color", new THREE.Float32BufferAttribute(t.col, 3));
    g.setAttribute("skinIndex", new THREE.Uint16BufferAttribute(t.si, 4));
    g.setAttribute("skinWeight", new THREE.Float32BufferAttribute(t.sw, 4));
    if (uv) g.setAttribute("uv", new THREE.Float32BufferAttribute(t.uv, 2));
    g.setIndex(t.idx);
    g.computeBoundingSphere();
    return g;
  }

  finish() {
    return { body: Builder.geo(this.b), fur: Builder.geo(this.f, true) };
  }
}

// ---------------------------------------------------------------- Skelett

const BONE_NAMES = [
  "body", "chest", "pelvis", "neck", "head", "earL", "earR", "tail1", "tail2",
  "fLu", "fLl", "fLc", "fRu", "fRl", "fRc", "hLu", "hLl", "hLc", "hRu", "hRl", "hRc",
];
const BI = Object.fromEntries(BONE_NAMES.map((n, i) => [n, i]));
const PARENT = {
  chest: "body", pelvis: "body", neck: "chest", head: "neck", earL: "head", earR: "head",
  tail1: "pelvis", tail2: "tail1",
  fLu: "chest", fLl: "fLu", fLc: "fLl", fRu: "chest", fRl: "fRu", fRc: "fRl",
  hLu: "pelvis", hLl: "hLu", hLc: "hLl", hRu: "pelvis", hRl: "hRu", hRc: "hRl",
};

// ---------------------------------------------------------------- Reh

const DEER_J = {
  body: V(0, 0.62, 0), chest: V(0, 0.62, -0.25), pelvis: V(0, 0.67, 0.3),
  neck: V(0, 0.7, -0.42), head: V(0, 1.08, -0.73), earL: V(0.045, 1.16, -0.715), earR: V(-0.045, 1.16, -0.715),
  tail1: V(0, 0.72, 0.5), tail2: V(0, 0.68, 0.56),
  fLu: V(0.09, 0.7, -0.33), fLl: V(0.09, 0.47, -0.31), fLc: V(0.09, 0.27, -0.32),
  hLu: V(0.09, 0.7, 0.33), hLl: V(0.09, 0.46, 0.22), hLc: V(0.09, 0.3, 0.42),
};

// Kopf des Rehs wird in "Ruhekoordinaten" modelliert und dann hierhin verschoben
const DHY = -0.09, DHZ = -0.15;
const dh = (geo) => geo.translate(0, DHY, DHZ);

// Reh-Proportionen: Läufe ~10 % länger, alles darüber 6 cm höher (schlanker, hochbeiniger)
const DEER_LEG = 0.62, DEER_LIFT = 0.06;
const deerY = (y) => (y <= DEER_LEG ? y * ((DEER_LEG + DEER_LIFT) / DEER_LEG) : y + DEER_LIFT);
const DEER_J2 = Object.fromEntries(Object.entries(DEER_J).map(([k, v]) => [k, V(v.x, deerY(v.y), v.z)]));

function liftDeer(geo) {
  const P = geo.attributes.position;
  for (let i = 0; i < P.count; i++) P.setY(i, deerY(P.getY(i)));
  P.needsUpdate = true;
  geo.computeBoundingSphere();
  return geo;
}

function deerGeometry(buck, fawn = false) {
  const B = BI, J = DEER_J;
  const bl = new Builder(buck ? 11 : fawn ? 5 : 7);
  const coat = C(fawn ? 0x9c5a32 : 0x9a5630), coatDark = C(0x6e3d22), belly = C(0xc7976a), cream = C(0xe6dcc8);
  const muzzle = C(0x5d4b42), black = C(0x0d0a08), hoof = C(0x241d18), legLow = C(0x7d5236);
  // Kitz-Tupfen: Reihen heller Flecken auf Rücken und Flanken
  const spot = (p, n) => {
    if (!fawn || n.y < 0.05 || p.z < -0.45 || p.z > 0.46) return 0;
    const row = Math.round((Math.atan2(n.y, Math.abs(n.x)) - 0.25) / 0.32);
    const zz = p.z * 14 + row * 0.5;
    const d = Math.hypot(zz - Math.round(zz), (Math.atan2(n.y, Math.abs(n.x)) - 0.25) / 0.32 - row);
    return row >= 0 && row <= 3 ? smoothstep(0.32, 0.18, d) : 0;
  };
  const coatCol = (p, n) => {
    let c = coat.clone().lerp(coatDark, smoothstep(0.3, 0.9, n.y) * 0.35);
    c.lerp(belly, smoothstep(-0.2, -0.75, n.y));
    if (p.z > 0.42 && p.y < 0.74) c.lerp(cream, smoothstep(0.42, 0.5, p.z) * 0.85); // Spiegel
    c.lerp(cream, spot(p, n) * 0.85);
    return c;
  };
  const fur = (n, len, extra = {}) => ({ n, len, w: len * 0.9, lift: 0.12, tip: 0.95, jitter: 0.5, ...extra });

  // Rumpf (vorne -> hinten)
  bl.add(tube([
    [0, 0.66, -0.53, 0.055, 0.065], [0, 0.635, -0.44, 0.118, 0.155], [0, 0.62, -0.27, 0.138, 0.18],
    [0, 0.63, -0.05, 0.132, 0.16], [0, 0.645, 0.15, 0.125, 0.145], [0, 0.67, 0.33, 0.13, 0.14],
    [0, 0.68, 0.46, 0.1, 0.11], [0, 0.69, 0.54, 0.032, 0.042],
  ], 14, 4), coatCol, torsoSkin(B), fur(fawn ? 420 : 520, 0.05));
  // Hals
  bl.add(tube([
    [0, 0.66, -0.38, 0.092, 0.125], [0, 0.81, -0.52, 0.068, 0.088], [0, 0.95, -0.64, 0.056, 0.07], [0, 1.08, -0.73, 0.05, 0.062],
  ], 10, 4), (p, n) => coatCol(p, n).lerp(belly, smoothstep(0.2, -0.6, n.z) * 0.25),
  (p) => { const w = smoothstep(0.64, 0.8, p.y); return [[B.neck, w], [B.chest, 1 - w]]; },
  fur(170, 0.05, { flow: V(0, -1, 0.3) }));
  // Kopf (Hinterkopf -> Nase)
  const headCol = (q, n) => {
    const p = V(q.x, q.y - DHY, q.z - DHZ);
    let c = coat.clone();
    if (p.z < -0.7) c.lerp(muzzle, smoothstep(-0.7, -0.76, p.z));
    if (p.z < -0.78) c.lerp(black, 0.9);
    if (p.z < -0.66 && p.z > -0.8 && n.y < -0.25) c.lerp(cream, 0.9); // helles Kinn
    if (n.y < -0.5 && p.z > -0.66) c.lerp(belly, 0.5);
    return c;
  };
  bl.add(tube([
    [0, 1.22, -0.53, 0.035, 0.04], [0, 1.225, -0.57, 0.062, 0.068], [0, 1.21, -0.63, 0.06, 0.068],
    [0, 1.17, -0.7, 0.042, 0.05], [0, 1.135, -0.765, 0.03, 0.036], [0, 1.125, -0.8, 0.014, 0.016],
  ], 12, 4).translate(0, DHY, DHZ), headCol, B.head, fur(70, 0.03, { flow: V(0, 0.2, 1) }));
  // Augen, Nase
  for (const sx of [-1, 1]) {
    bl.add(dh(ellipsoid(sx * 0.055, 1.235, -0.645, 0.018, 0.02, 0.022, 8)), 0x0a0806, B.head);
    bl.add(dh(ellipsoid(sx * 0.061, 1.229, -0.64, 0.024, 0.016, 0.024, 8)), 0x3e2a1c, B.head); // Lid
  }
  bl.add(dh(ellipsoid(0, 1.13, -0.792, 0.026, 0.02, 0.016, 8)), black, B.head);
  // Ohren (flach, Öffnung nach vorne)
  for (const [sx, bone] of [[1, B.earL], [-1, B.earR]]) {
    bl.add(dh(tube([
      [sx * 0.04, 1.255, -0.565, 0.018, 0.014], [sx * 0.085, 1.33, -0.54, 0.042, 0.026],
      [sx * 0.115, 1.4, -0.53, 0.032, 0.02], [sx * 0.13, 1.445, -0.525, 0.004, 0.003],
    ], 8, 3)), (p, n) => {
      const c = coat.clone().lerp(coatDark, smoothstep(1.36, 1.44, p.y - DHY));
      return n.z < -0.4 ? c.lerp(cream, 0.45) : c;
    }, bone);
  }
  // Geweih (Bock: kleines Gehörn mit drei Enden)
  if (buck) {
    const ant = (p) => C(0x5e4c38).lerp(C(0xdcd0b4), smoothstep(1.4, 1.5, p.y - DHY));
    for (const sx of [-1, 1]) {
      bl.add(dh(ellipsoid(sx * 0.035, 1.272, -0.575, 0.017, 0.012, 0.017, 7)), 0x4b3d2e, B.head);
      bl.add(dh(tube([[sx * 0.035, 1.27, -0.575, 0.011, 0.011], [sx * 0.05, 1.36, -0.57, 0.009, 0.009], [sx * 0.045, 1.46, -0.55, 0.004, 0.004]], 6, 3)), ant, B.head);
      bl.add(dh(tube([[sx * 0.048, 1.35, -0.572, 0.006, 0.006], [sx * 0.052, 1.39, -0.605, 0.003, 0.003]], 5, 2)), ant, B.head);
      bl.add(dh(tube([[sx * 0.047, 1.42, -0.56, 0.005, 0.005], [sx * 0.05, 1.46, -0.525, 0.002, 0.002]], 5, 2)), ant, B.head);
    }
  }
  // Wedel
  bl.add(tube([[0, 0.72, 0.5, 0.03, 0.03], [0, 0.7, 0.56, 0.035, 0.03], [0, 0.66, 0.59, 0.01, 0.01]], 8, 3),
    (p, n) => (n.z > 0.2 ? cream.clone() : coat.clone()), (p) => (p.z > 0.54 ? [[B.tail2, 1]] : [[B.tail1, 1]]));

  const legCol = (p) => {
    const c = coat.clone().lerp(legLow, smoothstep(0.45, 0.25, p.y));
    if (p.y < 0.065) c.lerp(hoof, smoothstep(0.065, 0.045, p.y));
    return c;
  };
  for (const [sx, s] of [[1, "L"], [-1, "R"]]) {
    const x = sx * 0.09;
    // Vorderlauf: Schulter -> Ellbogen -> Vorderfußwurzel -> Fessel -> Schale
    bl.add(tube([
      [x * 0.9, 0.68, -0.34, 0.052, 0.08], [x, 0.58, -0.32, 0.048, 0.068], [x, 0.47, -0.31, 0.034, 0.045],
      [x, 0.28, -0.32, 0.022, 0.026], [x, 0.17, -0.32, 0.016, 0.019], [x, 0.07, -0.31, 0.017, 0.02],
      [x, 0.03, -0.325, 0.02, 0.026], [x, 0.004, -0.34, 0.018, 0.022],
    ], 8, 3), legCol, ySkin([[B["f" + s + "u"], 1], [B["f" + s + "l"], J.fLl.y], [B["f" + s + "c"], J.fLc.y]]),
    fur(60, 0.04, { flow: V(0, -1, 0.1), where: (p) => p.y > 0.3 }));
    // Hinterlauf: Keule -> Knie -> Sprunggelenk -> Fessel -> Schale
    bl.add(tube([
      [x * 0.9, 0.69, 0.33, 0.07, 0.11], [x, 0.6, 0.29, 0.066, 0.105], [x, 0.47, 0.23, 0.045, 0.06],
      [x, 0.38, 0.32, 0.028, 0.035], [x, 0.3, 0.42, 0.022, 0.03], [x, 0.18, 0.405, 0.016, 0.019],
      [x, 0.07, 0.39, 0.017, 0.02], [x, 0.03, 0.375, 0.02, 0.026], [x, 0.004, 0.36, 0.018, 0.022],
    ], 8, 3), legCol, ySkin([[B["h" + s + "u"], 1], [B["h" + s + "l"], J.hLl.y], [B["h" + s + "c"], J.hLc.y]]),
    fur(90, 0.045, { flow: V(0, -1, 0.2), where: (p) => p.y > 0.32 }));
  }
  const out = bl.finish();
  liftDeer(out.body);
  liftDeer(out.fur);
  return out;
}

// ---------------------------------------------------------------- Wolf

const WOLF_J = {
  body: V(0, 0.58, 0), chest: V(0, 0.58, -0.25), pelvis: V(0, 0.63, 0.25),
  neck: V(0, 0.64, -0.42), head: V(0, 0.82, -0.63), earL: V(0.05, 0.9, -0.66), earR: V(-0.05, 0.9, -0.66),
  tail1: V(0, 0.65, 0.39), tail2: V(0, 0.52, 0.52),
  fLu: V(0.09, 0.66, -0.37), fLl: V(0.09, 0.4, -0.36), fLc: V(0.09, 0.17, -0.36),
  hLu: V(0.085, 0.66, 0.29), hLl: V(0.09, 0.44, 0.23), hLc: V(0.09, 0.22, 0.36),
};

function wolfGeometry(seed) {
  const B = BI, J = WOLF_J;
  const bl = new Builder(seed);
  const tint = seed % 2 ? 1 : 0.88;
  const base = C(0x9a8f7f).multiplyScalar(tint), saddle = C(0x5a5248).multiplyScalar(tint), cream = C(0xc4baa8);
  const dark = C(0x2a2622), black = C(0x0c0b0a), brownish = C(0x9a8366);
  const bodyCol = (p, n) => {
    const c = base.clone().lerp(brownish, smoothstep(0.1, -0.4, n.y) * 0.3);
    c.lerp(saddle, smoothstep(0.2, 0.95, n.y) * 0.32);
    c.lerp(cream, smoothstep(-0.3, -0.8, n.y));
    return c;
  };
  // feinere, flacher anliegende Fellkarten mit wenig Farbstreuung (wirkt sonst schuppig)
  const fur = (n, len, extra = {}) => ({ n, len, w: len * 0.8, lift: 0.18, tip: 0.94, jitter: 0.3, ...extra });

  // Rumpf: tiefe, schmale Brust, schlanke Taille
  bl.add(tube([
    [0, 0.62, -0.51, 0.08, 0.1], [0, 0.58, -0.42, 0.135, 0.19], [0, 0.58, -0.22, 0.145, 0.19],
    [0, 0.62, 0.0, 0.125, 0.14], [0, 0.64, 0.18, 0.115, 0.12], [0, 0.65, 0.32, 0.11, 0.11],
    [0, 0.65, 0.41, 0.04, 0.045],
  ], 14, 4), bodyCol, torsoSkin(B), fur(1700, 0.068, { flow: V(0, -0.25, 1), where: (p, n) => n.y > -0.85 }));
  // Hals mit Halskrause
  const neckCol = (p, n) => bodyCol(p, n).lerp(cream, smoothstep(0.1, -0.7, n.z * 0.6 + n.y * 0.6) * 0.7);
  bl.add(tube([
    [0, 0.6, -0.38, 0.12, 0.15], [0, 0.7, -0.52, 0.105, 0.12], [0, 0.79, -0.6, 0.085, 0.095], [0, 0.84, -0.64, 0.075, 0.08],
  ], 12, 4), neckCol,
  (p) => { const w = smoothstep(0.62, 0.74, p.y); return [[B.neck, w], [B.chest, 1 - w]]; },
  fur(650, 0.1, { flow: V(0, -0.6, 1), lift: 0.32, tip: 0.85 }));
  // Kopf (Hinterkopf -> Nase)
  const headCol = (p, n) => {
    let c = base.clone().lerp(saddle, smoothstep(0.3, 0.9, n.y) * 0.6);
    if (Math.abs(p.x) > 0.045 && p.z > -0.76 && n.y < 0.3) c.lerp(cream, 0.75); // helle Wangen
    if (n.y < -0.3) c.lerp(cream, 0.85);
    if (p.z < -0.79 && n.y > 0) c = C(0x7d7468);
    if (p.z < -0.915) c.lerp(black, 0.95);
    return c;
  };
  bl.add(tube([
    [0, 0.86, -0.6, 0.05, 0.05], [0, 0.86, -0.65, 0.088, 0.085], [0, 0.84, -0.73, 0.08, 0.075],
    [0, 0.815, -0.8, 0.048, 0.046], [0, 0.795, -0.87, 0.037, 0.035], [0, 0.785, -0.92, 0.027, 0.025], [0, 0.785, -0.94, 0.01, 0.01],
  ], 12, 4), headCol, B.head, fur(150, 0.05, { flow: V(0, 0.1, 1), lift: 0.25, tip: 0.8 }));
  // Unterkiefer
  bl.add(tube([[0, 0.79, -0.74, 0.04, 0.025], [0, 0.765, -0.85, 0.028, 0.017], [0, 0.765, -0.9, 0.014, 0.01]], 8, 3), cream.clone().multiplyScalar(0.9), B.head);
  bl.add(ellipsoid(0, 0.79, -0.935, 0.022, 0.017, 0.016, 8), black, B.head);
  for (const sx of [-1, 1]) {
    bl.add(ellipsoid(sx * 0.042, 0.855, -0.745, 0.013, 0.011, 0.012, 8), 0x2a1a08, B.head);
    bl.add(ellipsoid(sx * 0.048, 0.852, -0.738, 0.022, 0.012, 0.02, 8), dark, B.head);
  }
  // Ohren: aufrecht, dreieckig, dunkler Rand
  for (const [sx, bone] of [[1, B.earL], [-1, B.earR]]) {
    bl.add(tube([
      [sx * 0.05, 0.89, -0.665, 0.036, 0.014], [sx * 0.065, 0.96, -0.66, 0.026, 0.01], [sx * 0.074, 1.02, -0.655, 0.004, 0.003],
    ], 8, 3), (p, n) => (n.z < -0.4 ? cream.clone().multiplyScalar(0.8) : saddle.clone().lerp(dark, smoothstep(0.96, 1.01, p.y))), bone);
  }
  // Schwanz: buschig, dunkle Spitze
  bl.add(tube([
    [0, 0.65, 0.38, 0.035, 0.035], [0, 0.59, 0.47, 0.05, 0.05], [0, 0.48, 0.55, 0.055, 0.055],
    [0, 0.36, 0.6, 0.045, 0.045], [0, 0.29, 0.62, 0.012, 0.012],
  ], 8, 3), (p, n) => base.clone().lerp(saddle, smoothstep(0, 0.8, n.y + n.z * 0.5) * 0.7).lerp(black, smoothstep(0.4, 0.32, p.y)),
  (p) => { const w = smoothstep(0.6, 0.5, p.y); return [[B.tail2, w], [B.tail1, 1 - w]]; },
  fur(320, 0.11, { flow: V(0, -1, 0.3), lift: 0.55, tip: 0.7 }));

  const legCol = (p, n) => {
    const c = base.clone().lerp(cream, smoothstep(0.42, 0.22, p.y) * 0.85);
    if (n.z < -0.5 && p.y > 0.15 && p.z < 0) c.lerp(saddle, 0.35); // dunkler Streifen vorne
    return c;
  };
  for (const [sx, s] of [[1, "L"], [-1, "R"]]) {
    const x = sx * 0.09;
    bl.add(tube([
      [x, 0.68, -0.38, 0.06, 0.08], [x, 0.52, -0.37, 0.052, 0.07], [x, 0.4, -0.36, 0.036, 0.045],
      [x, 0.17, -0.36, 0.024, 0.028], [x, 0.07, -0.365, 0.024, 0.028], [x, 0.03, -0.38, 0.03, 0.04], [x, 0.012, -0.41, 0.026, 0.022],
    ], 8, 3), legCol, ySkin([[B["f" + s + "u"], 1], [B["f" + s + "l"], J.fLl.y], [B["f" + s + "c"], J.fLc.y]]),
    fur(60, 0.045, { flow: V(0, -1, 0.15), where: (p) => p.y > 0.24 }));
    bl.add(tube([
      [x * 0.95, 0.7, 0.3, 0.075, 0.11], [x, 0.56, 0.27, 0.07, 0.1], [x, 0.44, 0.24, 0.042, 0.055],
      [x, 0.3, 0.31, 0.028, 0.033], [x, 0.22, 0.36, 0.024, 0.028], [x, 0.07, 0.335, 0.024, 0.028],
      [x, 0.03, 0.32, 0.03, 0.04], [x, 0.012, 0.29, 0.026, 0.022],
    ], 8, 3), legCol, ySkin([[B["h" + s + "u"], 1], [B["h" + s + "l"], J.hLl.y], [B["h" + s + "c"], J.hLc.y]]),
    fur(100, 0.06, { flow: V(0, -1, 0.3), where: (p) => p.y > 0.3 }));
  }
  return bl.finish();
}

// ---------------------------------------------------------------- Wildschwein

const BOAR_J = {
  body: V(0, 0.55, 0), chest: V(0, 0.58, -0.3), pelvis: V(0, 0.55, 0.3),
  neck: V(0, 0.62, -0.5), head: V(0, 0.64, -0.66), earL: V(0.075, 0.8, -0.64), earR: V(-0.075, 0.8, -0.64),
  tail1: V(0, 0.62, 0.6), tail2: V(0, 0.5, 0.64),
  fLu: V(0.11, 0.5, -0.38), fLl: V(0.11, 0.3, -0.37), fLc: V(0.11, 0.12, -0.37),
  hLu: V(0.11, 0.52, 0.36), hLl: V(0.11, 0.3, 0.3), hLc: V(0.11, 0.13, 0.37),
};

function boarGeometry(v) {
  const B = BI, J = BOAR_J;
  const keiler = v === 1, piglet = v === 2;
  const bl = new Builder(21 + v);
  const base = C(piglet ? 0x8a6744 : 0x655648), dark = C(piglet ? 0x5a4028 : 0x3a3129), grizzle = C(0x8a7d6c);
  const cream = C(0xcdb48a), snout = C(0x3d302c), tuskC = C(0xe8e0cc);
  // Frischling: helle Längsstreifen
  const stripe = (p, n) => {
    if (!piglet || n.y < -0.3) return 0;
    const a = Math.atan2(n.y, Math.abs(n.x));
    return smoothstep(0.35, 0.15, Math.abs(((a + 0.5) / 0.42) % 1 - 0.5) * 2) * smoothstep(-0.55, -0.35, p.z) * smoothstep(0.5, 0.3, p.z);
  };
  const bodyCol = (p, n) => {
    const c = base.clone().lerp(dark, smoothstep(-0.1, -0.7, n.y) * 0.6);
    c.lerp(dark, smoothstep(0.75, 0.95, n.y) * 0.4); // dunkler Rückenkamm
    c.lerp(cream, stripe(p, n) * 0.8);
    return c;
  };
  const fur = (n, len, extra = {}) => ({ n, len, w: len * 0.4, lift: 0.4, tip: piglet ? 1.05 : 1.3, jitter: 0.6, ...extra });

  // Rumpf: vorne hoch und massig, hinten abfallend
  bl.add(tube([
    [0, 0.62, -0.62, 0.11, 0.13], [0, 0.6, -0.5, 0.2, 0.26], [0, 0.58, -0.3, 0.23, 0.3],
    [0, 0.56, -0.05, 0.21, 0.27], [0, 0.55, 0.2, 0.2, 0.25], [0, 0.56, 0.42, 0.18, 0.22],
    [0, 0.57, 0.56, 0.1, 0.12], [0, 0.58, 0.62, 0.03, 0.04],
  ], 14, 4), bodyCol, torsoSkin(B), fur(piglet ? 600 : 1200, 0.07, { flow: V(0, -0.4, 1), where: (p, n) => n.y > -0.7 }));
  // Borstenkamm auf dem Rücken
  if (!piglet) {
    bl.add(tube([[0, 0.86, -0.45, 0.03, 0.03], [0, 0.88, -0.25, 0.035, 0.035], [0, 0.82, 0.05, 0.03, 0.03], [0, 0.78, 0.3, 0.02, 0.02]], 6, 3),
      dark, torsoSkin(B), fur(260, 0.13, { flow: V(0, 0.4, 1), lift: 0.75, tip: 1.2 }));
  }
  // Hals
  bl.add(tube([[0, 0.6, -0.48, 0.18, 0.22], [0, 0.65, -0.6, 0.14, 0.17]], 12, 3), bodyCol,
    (p) => { const w = smoothstep(-0.5, -0.6, p.z); return [[B.neck, w], [B.chest, 1 - w]]; },
    fur(piglet ? 120 : 260, 0.08, { flow: V(0, -0.3, 1) }));
  // Kopf: keilförmig mit langer Schnauze
  const headCol = (p, n) => {
    let c = base.clone().lerp(dark, 0.35);
    if (p.z < -0.88) c.lerp(snout, smoothstep(-0.88, -0.95, p.z));
    return c;
  };
  bl.add(tube([
    [0, 0.74, -0.56, 0.11, 0.13], [0, 0.68, -0.69, 0.105, 0.115], [0, 0.6, -0.81, 0.075, 0.08],
    [0, 0.52, -0.92, 0.05, 0.052], [0, 0.475, -0.985, 0.044, 0.04], [0, 0.465, -1.0, 0.04, 0.035],
  ], 12, 4), headCol, B.head, fur(piglet ? 60 : 120, 0.05, { flow: V(0, 0.3, 1), lift: 0.3 }));
  bl.add(ellipsoid(0, 0.465, -1.008, 0.045, 0.04, 0.012, 10), 0x2a201e, B.head); // Rüsselscheibe
  for (const sx of [-1, 1]) {
    bl.add(ellipsoid(sx * 0.07, 0.69, -0.72, 0.011, 0.011, 0.011, 7), 0x0a0806, B.head);
    if (keiler) {
      bl.add(tube([[sx * 0.04, 0.47, -0.93, 0.008, 0.008], [sx * 0.065, 0.5, -0.925, 0.007, 0.007], [sx * 0.07, 0.535, -0.9, 0.003, 0.003]], 6, 3), tuskC, B.head);
    }
  }
  // Ohren: klein, spitz, aufrecht
  for (const [sx, bone] of [[1, B.earL], [-1, B.earR]]) {
    bl.add(tube([[sx * 0.07, 0.78, -0.645, 0.03, 0.014], [sx * 0.09, 0.84, -0.635, 0.022, 0.01], [sx * 0.1, 0.9, -0.625, 0.003, 0.003]], 8, 3), dark, bone,
      fur(20, 0.03, { flow: V(0, 1, 0) }));
  }
  // Pürzel (dünner Schwanz mit Quaste)
  bl.add(tube([[0, 0.62, 0.6, 0.015, 0.015], [0, 0.52, 0.63, 0.012, 0.012], [0, 0.43, 0.645, 0.02, 0.02]], 6, 3), dark,
    (p) => (p.y < 0.55 ? [[B.tail2, 1]] : [[B.tail1, 1]]), fur(18, 0.05, { flow: V(0, -1, 0), where: (p) => p.y < 0.48 }));
  // Läufe: kurz und kräftig, dunkel
  const legCol = (p) => base.clone().lerp(dark, smoothstep(0.42, 0.2, p.y));
  for (const [sx, s] of [[1, "L"], [-1, "R"]]) {
    const x = sx * 0.11;
    bl.add(tube([
      [x, 0.56, -0.38, 0.08, 0.11], [x, 0.4, -0.37, 0.06, 0.075], [x, 0.3, -0.37, 0.04, 0.045],
      [x, 0.12, -0.37, 0.028, 0.03], [x, 0.05, -0.375, 0.03, 0.033], [x, 0.012, -0.395, 0.028, 0.03],
    ], 8, 3), legCol, ySkin([[B["f" + s + "u"], 1], [B["f" + s + "l"], J.fLl.y], [B["f" + s + "c"], J.fLc.y]]),
    fur(70, 0.05, { flow: V(0, -1, 0.1), where: (p) => p.y > 0.2 }));
    bl.add(tube([
      [x, 0.58, 0.36, 0.1, 0.14], [x, 0.42, 0.31, 0.075, 0.1], [x, 0.3, 0.3, 0.045, 0.05],
      [x, 0.2, 0.36, 0.032, 0.035], [x, 0.12, 0.37, 0.028, 0.03], [x, 0.05, 0.37, 0.03, 0.033], [x, 0.012, 0.35, 0.028, 0.03],
    ], 8, 3), legCol, ySkin([[B["h" + s + "u"], 1], [B["h" + s + "l"], J.hLl.y], [B["h" + s + "c"], J.hLc.y]]),
    fur(90, 0.055, { flow: V(0, -1, 0.2), where: (p) => p.y > 0.22 }));
  }
  return bl.finish();
}

// ---------------------------------------------------------------- Varianten-Cache + Materialien

let MATS = null;
function mats() {
  if (MATS) return MATS;
  const body = new THREE.MeshLambertMaterial({ vertexColors: true });
  const fur = patchFoliage(
    new THREE.MeshLambertMaterial({ map: furTexture(), vertexColors: true, alphaTest: 0.45, side: THREE.DoubleSide }),
    { wind: 0, windStart: 0, flutter: 0, translucency: 0.35 },
  );
  MATS = { body, fur };
  return MATS;
}

const VARIANTS = {};
function variant(kind, v) {
  const key = kind + v;
  if (!VARIANTS[key]) {
    // Reh: 0 = Ricke, 1 = Bock, 2 = Kitz (gefleckt, wird klein skaliert) · Wolf: 0/1 · Wildschwein: 0 = Bache, 1 = Keiler, 2 = Frischling
    if (kind === "deer") VARIANTS[key] = deerGeometry(v === 1, v === 2);
    else if (kind === "boar") VARIANTS[key] = boarGeometry(v);
    else VARIANTS[key] = wolfGeometry(v + 3);
    VARIANTS[key].joints = kind === "deer" ? DEER_J2 : kind === "boar" ? BOAR_J : WOLF_J;
  }
  return VARIANTS[key];
}

function makeSkeleton(J) {
  const get = (n) => J[n] ?? (n[1] === "R" ? J[n[0] + "L" + n.slice(2)].clone().setX(-J[n[0] + "L" + n.slice(2)].x) : null);
  const bones = BONE_NAMES.map((n) => { const b = new THREE.Bone(); b.name = n; return b; });
  const abs = BONE_NAMES.map(get);
  BONE_NAMES.forEach((n, i) => {
    const par = PARENT[n];
    if (par) {
      bones[BI[par]].add(bones[i]);
      bones[i].position.copy(abs[i]).sub(abs[BI[par]]);
    } else bones[i].position.copy(abs[i]);
  });
  return { bones, rest: bones.map((b) => b.position.clone()) };
}

// ---------------------------------------------------------------- Rig + Animation

const GAITS = {
  // Phasenversatz [vorne L, vorne R, hinten L, hinten R], Bodenkontakt-Anteil, Schwungweite
  walk: { off: [0.25, 0.75, 0, 0.5], duty: 0.64, amp: 0.3 },
  trot: { off: [0.5, 0, 0, 0.5], duty: 0.5, amp: 0.45 },
  gallop: { off: [0.55, 0.65, 0, 0.1], duty: 0.36, amp: 0.78 },
  bound: { off: [0.48, 0.52, 0, 0.04], duty: 0.32, amp: 0.95 },
};

// Liegepose (siehe AnimalRig.update): Schulter, Ellbogen, Vorderfußwurzel, Hüfte, Knie, Sprunggelenk, Rumpfhöhe
export const LIE_ANGLES = [0.2, 1.4, -2.9, 1.3, -2.5, 1.6, 0.2];

function wrapLerp(a, b, t) {
  let d = b - a;
  d -= Math.round(d);
  return a + d * t;
}

export class AnimalRig {
  constructor(kind, variantIdx = 0) {
    this.kind = kind;
    const vr = variant(kind, variantIdx);
    const M = mats();
    this.root = new THREE.Group();
    const { bones, rest } = makeSkeleton(vr.joints);
    this.bones = bones;
    this.rest = rest;
    this.B = Object.fromEntries(BONE_NAMES.map((n, i) => [n, bones[i]]));
    this.body = new THREE.SkinnedMesh(vr.body, M.body);
    this.fur = new THREE.SkinnedMesh(vr.fur, M.fur);
    this.body.add(bones[0]);
    this.root.add(this.body, this.fur);
    this.root.updateMatrixWorld(true);
    const skel = new THREE.Skeleton(bones);
    this.body.bind(skel);
    this.fur.bind(skel);
    this.body.castShadow = true;
    this.body.receiveShadow = true;
    this.fur.receiveShadow = true;
    // Bounding-Sphere großzügig (Animation geht etwas über die Ruhepose hinaus)
    for (const m of [this.body, this.fur]) {
      m.boundingSphere = vr.body.boundingSphere.clone();
      m.boundingSphere.radius *= 1.6;
    }
    // Augenleuchten (Tapetum) – nur nachts im Lampenlicht bzw. beim Wolf
    this.eyes = [];
    const head = this.B.head, hj = vr.joints.head;
    const eyeP = kind === "deer" ? [[0.057, 1.146 + DEER_LIFT, -0.805], [-0.057, 1.146 + DEER_LIFT, -0.805]]
      : kind === "boar" ? [[0.07, 0.69, -0.73], [-0.07, 0.69, -0.73]]
      : [[0.043, 0.856, -0.758], [-0.043, 0.856, -0.758]];
    for (const e of eyeP) {
      const h = makeHalo(kind === "deer" ? 0xb8ffd0 : kind === "boar" ? 0xd0ffd8 : 0xffc060, kind === "wolf" ? 0.065 : 0.05, 2.0);
      h.position.set(e[0], e[1] - hj.y, e[2] - hj.z);
      h.visible = false;
      head.add(h);
      this.eyes.push(h);
    }
    // Zustand der Animation
    this.phase = Math.random();
    this.sp = 0;
    this.s = { neckX: 0, headX: 0, neckY: 0, tailX: 0, earL: 0, earR: 0, run: 0, gaitW: 0, lie: 0 };
    this.earT = Math.random() * 3;
    this.tailT = Math.random() * 4;
    this.flick = { earL: 0, earR: 0, tail: 0 };
    this.time = Math.random() * 100;
  }

  /** o: { speed, state, graze, look (Winkel relativ zur Blickrichtung | null), alert, aggressive } */
  update(dt, o, camDist) {
    this.fur.visible = camDist < 75;
    this.time += dt;
    const deer = this.kind === "deer";
    const s = this.s, B = this.B;
    const k = (r) => Math.min(1, dt * r);
    this.sp = lerp(this.sp, o.speed, k(6));
    const sp = this.sp;
    const move = smoothstep(0.05, 0.6, sp);
    const run = smoothstep(deer ? 3 : 5.2, deer ? 6.5 : 8, sp);
    const trot = deer ? 0 : smoothstep(1.8, 3.5, sp) * (1 - run);
    s.run = lerp(s.run, run, k(4));

    // Schrittfrequenz
    const freq = Math.min(sp / 1.05, (deer ? 1.4 : 1.6) + (deer ? 1.0 : 1.1) * s.run + trot * 0.6);
    this.phase = (this.phase + dt * freq) % 1;

    // Gangart mischen
    const g0 = GAITS.walk, g1 = deer ? GAITS.bound : GAITS.gallop;
    const offs = [0, 1, 2, 3].map((i) => {
      let v = wrapLerp(g0.off[i], GAITS.trot.off[i], trot);
      return wrapLerp(v, g1.off[i], s.run);
    });
    const duty = lerp(lerp(g0.duty, GAITS.trot.duty, trot), g1.duty, s.run);
    const amp = lerp(lerp(g0.amp, GAITS.trot.amp, trot), g1.amp, s.run) * move;

    // Ruhepose zurücksetzen
    for (let i = 0; i < this.bones.length; i++) {
      this.bones[i].position.copy(this.rest[i]);
      this.bones[i].rotation.set(0, 0, 0);
    }

    if (o.dead) {
      // schlaff daliegend (Körper wird außen auf die Seite gedreht)
      B.neck.rotation.x = -0.5; B.head.rotation.x = 0.5;
      B.fLu.rotation.x = 0.35; B.fRu.rotation.x = 0.15; B.fLc.rotation.x = -0.6;
      B.hLu.rotation.x = -0.25; B.hRu.rotation.x = -0.05; B.hLc.rotation.x = 0.4;
      B.tail1.rotation.x = 0.3;
      for (const e of this.eyes) e.visible = false;
      return;
    }

    // Läufe
    const legs = [["fL", 0], ["fR", 1], ["hL", 2], ["hR", 3]];
    for (const [n, i] of legs) {
      const c = (this.phase + offs[i]) % 1;
      let up, lift;
      if (c < duty) {
        const t = c / duty;
        up = lerp(1, -1, t);
        lift = 0;
      } else {
        const t = (c - duty) / (1 - duty);
        const e = t * t * (3 - 2 * t);
        up = lerp(-1, 1, e);
        lift = Math.sin(t * Math.PI);
      }
      const front = n[0] === "f";
      const flex = lift * move * (0.9 + s.run * 0.9);
      // gestreckt in der Flugphase (Sprung), angezogen im Schwung
      B[n + "u"].rotation.x = up * amp * (front ? 1 : 0.85) + (front ? 0.08 : -0.05) * s.run;
      if (front) {
        B[n + "l"].rotation.x = flex * 0.45;
        B[n + "c"].rotation.x = -flex * 1.5;
      } else {
        B[n + "l"].rotation.x = -flex * 0.55;
        B[n + "c"].rotation.x = flex * 1.15;
      }
    }

    // Rumpf: Wippen und Nicken
    const ph = this.phase * TAU;
    const bob = (1 - s.run) * Math.abs(Math.sin(ph * 2)) * 0.018 * move + s.run * Math.sin(ph + 0.6) * (deer ? 0.09 : 0.05);
    B.body.position.y = this.rest[0].y + bob - (1 - move) * 0.0 + Math.sin(this.time * 1.7) * 0.003;
    B.body.rotation.x = s.run * Math.sin(ph + 2.2) * (deer ? 0.13 : 0.08);
    B.body.rotation.z = (1 - s.run) * move * Math.sin(ph) * 0.025;
    B.chest.rotation.x = -s.run * Math.sin(ph + 2.2) * 0.04;

    // Liegen: Rumpf absenken, Läufe unterschlagen
    s.lie = lerp(s.lie, o.lie && sp < 0.3 ? 1 : 0, k(2.5));
    const L = s.lie;
    if (L > 0.005) {
      // Winkel: [Schulter, Ellbogen, Vorderfußwurzel, Hüfte, Knie, Sprunggelenk, Bauchhöhe]
      const A = o.lieA || LIE_ANGLES;
      B.body.position.y -= L * (this.rest[0].y - A[6]);
      B.body.rotation.x += L * 0.04;
      for (const sd of ["L", "R"]) {
        B["f" + sd + "u"].rotation.x = lerp(B["f" + sd + "u"].rotation.x, A[0], L);
        B["f" + sd + "l"].rotation.x = lerp(B["f" + sd + "l"].rotation.x, A[1], L);
        B["f" + sd + "c"].rotation.x = lerp(B["f" + sd + "c"].rotation.x, A[2], L);
        B["h" + sd + "u"].rotation.x = lerp(B["h" + sd + "u"].rotation.x, A[3], L);
        B["h" + sd + "l"].rotation.x = lerp(B["h" + sd + "l"].rotation.x, A[4], L);
        B["h" + sd + "c"].rotation.x = lerp(B["h" + sd + "c"].rotation.x, A[5], L);
        B["h" + sd + "u"].rotation.z = L * (sd === "L" ? 0.3 : -0.3);
        B["f" + sd + "u"].rotation.z = L * (sd === "L" ? 0.12 : -0.12);
      }
    }

    // Hals/Kopf
    let neckX = 0, headX = 0, neckY = 0;
    if (deer) {
      if (o.graze && sp < 0.2) { neckX = -1.7; headX = 0.9; neckY = Math.sin(this.time * 0.35) * 0.15; }
      else if (s.run > 0.3) { neckX = -0.55 * s.run; headX = 0.35 * s.run; }
      else if (o.look != null) { neckX = 0.08; neckY = clamp(o.look, -1.2, 1.2); headX = -0.1; }
      else { neckX = -0.25 * move; headX = 0.1 * move; neckY = Math.sin(this.time * 0.27) * 0.35 * (1 - move); }
    } else {
      if (o.howl) { neckX = 0.8; headX = -0.6; } // Schnauze zum Himmel
      else if ((o.eat || o.graze) && sp < 0.2) {
        neckX = -0.8; headX = 0.45; neckY = Math.sin(this.time * 0.6) * 0.2;
        if (this.kind === "boar") headX += Math.sin(this.time * 7) * 0.12; // wühlen
        else headX += Math.max(0, Math.sin(this.time * 4)) * 0.15; // zerren
      }
      else if (o.aggressive) { neckX = -0.35; headX = 0.2; }
      else if (s.run > 0.3) { neckX = -0.3; headX = 0.25; }
      else { neckX = -0.12 * move; neckY = Math.sin(this.time * 0.3) * 0.25 * (1 - move); }
      if (o.look != null && !o.howl) neckY = clamp(o.look, -1, 1);
    }
    if (deer && o.lie) { neckX = 0.15; headX = -0.05; if (o.look == null) neckY = Math.sin(this.time * 0.2) * 0.5; }
    s.neckX = lerp(s.neckX, neckX, k(3));
    s.headX = lerp(s.headX, headX, k(3));
    s.neckY = lerp(s.neckY, neckY, k(3));
    B.neck.rotation.x = s.neckX + Math.sin(ph * 2) * 0.04 * move * (1 - s.run);
    B.neck.rotation.y = s.neckY * 0.6;
    B.head.rotation.x = s.headX;
    B.head.rotation.y = s.neckY * 0.4;
    if (deer && o.graze && sp < 0.2) {
      // Vorderläufe leicht gespreizt beim Äsen
      B.fLu.rotation.x += 0.12; B.fRu.rotation.x += 0.12;
      B.fLu.rotation.z = 0.06; B.fRu.rotation.z = -0.06;
    }

    // Ohren zucken
    this.earT -= dt;
    if (this.earT < 0) {
      this.earT = 1.5 + Math.random() * 5;
      this.flick[Math.random() < 0.5 ? "earL" : "earR"] = 1;
    }
    const fl = this.flick;
    fl.earL = Math.max(0, fl.earL - dt * 4); fl.earR = Math.max(0, fl.earR - dt * 4);
    const earBack = deer ? s.run * 0.5 : (o.aggressive ? 0.7 : 0);
    B.earL.rotation.z = Math.sin(fl.earL * Math.PI) * -0.45;
    B.earR.rotation.z = Math.sin(fl.earR * Math.PI) * 0.45;
    B.earL.rotation.x = B.earR.rotation.x = earBack;
    if (o.alert) { B.earL.rotation.y = 0.25; B.earR.rotation.y = -0.25; }

    // Schwanz / Wedel
    this.tailT -= dt;
    if (this.tailT < 0) { this.tailT = 2 + Math.random() * 6; fl.tail = 1; }
    fl.tail = Math.max(0, fl.tail - dt * 3);
    let tailX;
    if (deer) tailX = -0.9 * Math.max(s.run, o.alert ? 0.6 : 0);
    else tailX = o.aggressive ? -0.9 : -0.25 * s.run;
    s.tailX = lerp(s.tailX, tailX, k(4));
    B.tail1.rotation.x = s.tailX;
    B.tail1.rotation.y = Math.sin(fl.tail * Math.PI * 3) * 0.35 + Math.sin(ph) * 0.15 * move;
    B.tail2.rotation.x = deer ? 0 : s.tailX * 0.3 + Math.sin(ph + 1) * 0.12 * move;

    // Augenleuchten: nur wenn das Tier zur Kamera schaut (Reh nur im Lampenlicht)
    let glow = 0;
    if (nightFactor() > 0.5 && camDist < 70) {
      const [facing, lit] = this.eyeCheck();
      const lamp = G.player?.flashOn && lit;
      glow = smoothstep(0.25, 0.75, facing) * (lamp ? 1 : deer ? 0 : 0.55);
    }
    for (const e of this.eyes) {
      e.visible = glow > 0.01;
      e.material.opacity = glow;
    }
  }

  /** [wie direkt der Kopf zur Kamera zeigt (-1..1), ob die Lampe auf das Tier zeigt] */
  eyeCheck() {
    const cam = G.camera;
    const d = this._d || (this._d = V(0, 0, 0));
    const f = this._f || (this._f = V(0, 0, 0));
    this.B.head.getWorldPosition(d).sub(cam.position);
    const dist = Math.max(0.1, d.length());
    cam.getWorldDirection(f);
    const lit = d.dot(f) / dist > 0.93;
    this.B.head.getWorldDirection(f); // +z des Kopfes = nach hinten
    return [f.dot(d) / dist, lit];
  }

  dispose() {
    this.body.skeleton.dispose();
  }
}
