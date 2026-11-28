// Detaillierte Ego-Hände: Halbfinger-Lederhandschuhe, Strickbund, Jackenärmel mit Falten.
// Jede Hand wird in einer festen Griffhaltung gebaut und zu EINEM Mesh (Vertexfarben) verschmolzen.
import * as THREE from "three";
import { tube, ellipsoid } from "./render/shapes.js";
import { hash3, smoothstep, lerp } from "./util.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const C = (hex) => new THREE.Color(hex);
const TAU = Math.PI * 2;

const COL = {
  leather: C(0x4a3727), leatherPalm: C(0x5f4a36), leatherPad: C(0x35271c),
  stitch: C(0x8a7458), strap: C(0x3a2b1f),
  skin: C(0xa97f68), skinTip: C(0xb07a66), nail: C(0xc8ad9f),
  cuff: C(0x3b3e33), sleeve: C(0x56613f), sleeveDark: C(0x3c452b), hem: C(0x434c32),
};

// ---------------------------------------------------------------- Mesh-Sammler

class Parts {
  constructor() { this.list = []; }
  /** color: Hex/Color oder (p, n) => Color (lokale Koordinaten der Geometrie) */
  add(geo, color) {
    if (!geo.attributes.normal) geo.computeVertexNormals();
    this.list.push([geo, color]);
  }
  merge() {
    const pos = [], nor = [], col = [], idx = [];
    const p = V(0, 0, 0), n = V(0, 0, 0);
    for (const [geo, color] of this.list) {
      const fn = typeof color === "function" ? color : (() => { const c = C(color); return () => c; })();
      const P = geo.attributes.position, N = geo.attributes.normal, base = pos.length / 3;
      for (let i = 0; i < P.count; i++) {
        p.fromBufferAttribute(P, i);
        n.fromBufferAttribute(N, i);
        const c = fn(p, n);
        const k = 0.94 + hash3(p.x * 91, p.y * 91, p.z * 91) * 0.12; // leichte Unruhe im Material
        pos.push(p.x, p.y, p.z);
        nor.push(n.x, n.y, n.z);
        col.push(c.r * k, c.g * k, c.b * k);
      }
      if (geo.index) for (let i = 0; i < geo.index.count; i++) idx.push(base + geo.index.getX(i));
      else for (let i = 0; i < P.count; i++) idx.push(base + i);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute("normal", new THREE.Float32BufferAttribute(nor, 3));
    g.setAttribute("color", new THREE.Float32BufferAttribute(col, 3));
    g.setIndex(idx);
    return g;
  }
}

// ---------------------------------------------------------------- Hand (lokal)
// Lokaler Raum: Handgelenk im Ursprung, Finger zeigen nach -z, Handrücken nach +y.
// side = 1 rechte Hand (Daumen bei -x), side = -1 linke Hand.

const FINGERS = [
  // x-Versatz (zur Daumenseite negativ), Knöchel-z, Länge, Radius, Spreizung
  { x: -0.027, z: -0.09, len: 0.083, r: 0.0096, spread: -0.06 },
  { x: -0.008, z: -0.094, len: 0.09, r: 0.01, spread: -0.01 },
  { x: 0.011, z: -0.091, len: 0.085, r: 0.0095, spread: 0.04 },
  { x: 0.027, z: -0.083, len: 0.068, r: 0.0086, spread: 0.1 },
];
const PHAL = [0.45, 0.31, 0.24];
const FINGER_AXIS = V(-1, 0, 0);
const MAXC = [1.45, 1.65, 1.1];

/** Weg entlang einer Gelenkkette: liefert Punkte und Richtungen in kleinen Schritten */
function chainPath(start, dir0, segs, bends, axisFn) {
  const pts = [start.clone()];
  const dir = dir0.clone().normalize();
  let p = start.clone();
  for (let i = 0; i < segs.length; i++) {
    if (bends[i]) dir.applyAxisAngle(axisFn(dir), bends[i]).normalize();
    // jedes Glied in 3 Schritte teilen -> Röhre folgt der Beugung sauber
    for (let k = 1; k <= 3; k++) pts.push(p.clone().addScaledVector(dir, (segs[i] * k) / 3));
    p = pts[pts.length - 1].clone();
  }
  return pts;
}

/** Röhre entlang einer Punktliste mit Radiusfunktion r(t) -> [rx, ry] */
function tubeAlong(pts, rFn, from = 0, to = 1, radial = 9) {
  const n = pts.length - 1;
  const spec = [];
  const steps = Math.max(3, Math.round((to - from) * n * 1.5));
  for (let i = 0; i <= steps; i++) {
    const t = from + ((to - from) * i) / steps;
    const f = t * n, k = Math.min(n - 1, Math.floor(f)), u = f - k;
    const q = pts[k].clone().lerp(pts[k + 1], u);
    const [rx, ry] = rFn(t);
    spec.push([q.x, q.y, q.z, rx, ry]);
  }
  return tube(spec, radial, 2);
}

function buildHand(parts, side, pose, indexParts = null) {
  const s = side;
  const leatherCol = (p, n) => {
    let c = COL.leather.clone().lerp(COL.leatherPalm, smoothstep(0.1, -0.6, n.y)); // Handfläche heller/abgegriffen
    if (n.y > 0.45 && p.z < -0.07 && p.z > -0.105) c.lerp(COL.leatherPad, 0.7); // Knöchelpolster
    return c;
  };

  // Handfläche (leicht gewölbt) + Daumenballen + Kleinfingerballen
  parts.add(tube([
    [0, 0.0, 0.004, 0.029, 0.019], [0, 0.002, -0.03, 0.037, 0.019], [0, 0.002, -0.062, 0.041, 0.018],
    [0, 0.0, -0.088, 0.041, 0.015], [0, -0.003, -0.099, 0.034, 0.011],
  ], 16, 3), leatherCol);
  parts.add(ellipsoid(-s * 0.026, -0.008, -0.036, 0.019, 0.015, 0.03, 10), leatherCol);
  parts.add(ellipsoid(s * 0.03, -0.006, -0.05, 0.014, 0.012, 0.03, 9), leatherCol);
  // Knöchel auf dem Handrücken
  for (const f of FINGERS) parts.add(ellipsoid(s * f.x, 0.011, f.z + 0.004, f.r * 0.95, 0.007, f.r * 1.05, 8), leatherCol);
  // Naht über den Handrücken
  parts.add(tube([[-0.03, 0.0195, -0.02, 0.0012, 0.0012], [0, 0.021, -0.012, 0.0012, 0.0012], [0.03, 0.0195, -0.02, 0.0012, 0.0012]], 4, 3), COL.stitch);

  // Finger: Leder bis zur Mitte, dann Haut mit Fingernagel
  const curls = pose.fingers;
  let indexKnuckle = null;
  FINGERS.forEach((f, i) => {
    // Zeigefinger separat (eigenes Gelenk für Abzug/Auslöser)
    const P = i === 0 && indexParts ? indexParts : parts;
    const c = Array.isArray(curls[i]) ? curls[i] : [curls[i], curls[i], curls[i] * 0.8];
    const start = V(s * f.x, 0, f.z + 0.008);
    if (i === 0) indexKnuckle = start.clone();
    const dir = V(s * Math.sin(f.spread + (pose.spread || 0) * f.spread * 3), 0, -1);
    const segs = PHAL.map((k) => k * f.len);
    const bends = [c[0] * MAXC[0], c[1] * MAXC[1], c[2] * MAXC[2]];
    // Beugung zur Handfläche (-y): feste Drehachse -x (Fingerebene)
    const pts = chainPath(start, dir, [0.004, ...segs], [0, ...bends], () => FINGER_AXIS);
    const R = (t) => {
      const r = f.r * lerp(0.98, 0.78, t);
      return [r * 1.08, r * 0.92];
    };
    const gloveEnd = 0.58;
    P.add(tubeAlong(pts, (t) => { const [a, b] = R(t); return [a + 0.0012, b + 0.0012]; }, 0, gloveEnd), leatherCol);
    // Bündchen-Rand am Ende des Halbfingers
    P.add(tubeAlong(pts, (t) => { const [a, b] = R(t); return [a + 0.0019, b + 0.0019]; }, gloveEnd - 0.035, gloveEnd), COL.leatherPad);
    // Haut bis zur Fingerkuppe (rund zulaufend)
    P.add(tubeAlong(pts, (t) => {
      const [a, b] = R(t);
      const tip = Math.sqrt(Math.max(0, 1 - Math.pow(Math.max(0, (t - 0.9) / 0.1), 2)));
      return [a * Math.max(0.15, tip), b * Math.max(0.15, tip)];
    }, gloveEnd - 0.04, 1), (p) => COL.skin.clone().lerp(COL.skinTip, 0.5));
    // Nagel auf der Rückseite des letzten Glieds
    const n = pts.length - 1;
    const tipP = pts[n - 1].clone().lerp(pts[n], 0.2);
    const d = pts[n].clone().sub(pts[n - 2]).normalize();
    const up = V(0, 1, 0).addScaledVector(d, -d.y).normalize();
    const nail = ellipsoid(0, 0, 0, f.r * 0.7, f.r * 0.22, f.r * 1.0, 8);
    nail.applyMatrix4(new THREE.Matrix4().lookAt(V(0, 0, 0), d.clone().negate(), up));
    nail.translate(tipP.x + up.x * f.r * 0.62, tipP.y + up.y * f.r * 0.62, tipP.z + up.z * f.r * 0.62);
    P.add(nail, COL.nail);
  });

  // Daumen
  const th = pose.thumb;
  const tStart = V(-s * 0.027, -0.009, -0.016);
  const d0 = V(-s * 0.62, 0.02, -0.78).lerp(V(-s * 0.18, -0.78, -0.6), th.opp).normalize();
  const m = V(s * 0.85, -0.45, -0.15).normalize();
  const tAxis = d0.clone().cross(m).normalize();
  const tPts = chainPath(tStart, d0, [0.044, 0.033, 0.027], [0, th.curl[0] * 1.0, th.curl[1] * 1.15], () => tAxis);
  const tR = (t) => { const r = lerp(0.0135, 0.0098, t); return [r, r * 0.9]; };
  parts.add(tubeAlong(tPts, (t) => { const [a, b] = tR(t); return [a + 0.0012, b + 0.0012]; }, 0, 0.66), leatherCol);
  parts.add(tubeAlong(tPts, (t) => { const [a, b] = tR(t); return [a + 0.002, b + 0.002]; }, 0.62, 0.66), COL.leatherPad);
  parts.add(tubeAlong(tPts, (t) => {
    const [a, b] = tR(t);
    const tip = Math.sqrt(Math.max(0, 1 - Math.pow(Math.max(0, (t - 0.88) / 0.12), 2)));
    return [a * Math.max(0.15, tip), b * Math.max(0.15, tip)];
  }, 0.62, 1), COL.skin);

  // Strickbund am Handgelenk (gerippt) + Klettriegel
  const cuff = tube([[0, 0.0, -0.004, 0.034, 0.025], [0, 0.0, 0.03, 0.036, 0.027], [0, 0.0, 0.062, 0.037, 0.029]], 28, 3);
  const P = cuff.attributes.position;
  for (let i = 0; i < P.count; i++) {
    const x = P.getX(i), y = P.getY(i);
    const a = Math.atan2(y, x);
    const k = 1 + 0.05 * Math.cos(a * 14);
    P.setXYZ(i, x * k, y * k, P.getZ(i));
  }
  cuff.computeVertexNormals();
  parts.add(cuff, (p) => COL.cuff.clone().multiplyScalar(0.85 + 0.3 * (0.5 + 0.5 * Math.cos(Math.atan2(p.y, p.x) * 14))));
  parts.add(new THREE.BoxGeometry(0.022, 0.004, 0.016).translate(s * 0.004, 0.026, 0.01), COL.strap);
  return indexKnuckle;
}

// ---------------------------------------------------------------- Ärmel (im Arm-Raum)

function buildSleeve(parts, wrist, elbow, seed) {
  const axis = elbow.clone().sub(wrist);
  const L = axis.length();
  axis.normalize();
  const S = V(1, 0, 0).addScaledVector(axis, -axis.x);
  if (S.lengthSq() < 1e-4) S.set(0, 1, 0);
  S.normalize();
  const U = axis.clone().cross(S).normalize();
  const rings = 26, radial = 22;
  const pos = [], idx = [], fold = [];
  for (let i = 0; i <= rings; i++) {
    const t = i / rings;
    const c = wrist.clone().addScaledVector(axis, t * L);
    let r = lerp(0.046, 0.062, t);
    const hem = t < 0.07;
    if (hem) r += 0.004;
    for (let j = 0; j < radial; j++) {
      const a = (j / radial) * TAU;
      // Stauchfalten: unregelmäßige Wellen um den Arm, stärker im mittleren Bereich
      const f = (Math.sin(a * 2 + t * 19 + seed) * 0.6 + Math.sin(a * 3 - t * 11 + seed * 2) * 0.4) * Math.sin(Math.min(1, t * 1.3) * Math.PI);
      const rr = r * (1 + 0.075 * f) * (hem ? 1 : 1 + 0.02 * Math.sin(a * 7 + t * 40));
      pos.push(...c.clone().addScaledVector(S, Math.cos(a) * rr).addScaledVector(U, Math.sin(a) * rr * 0.92).toArray());
      fold.push(hem ? -2 : f);
    }
  }
  for (let i = 0; i < rings; i++) for (let j = 0; j < radial; j++) {
    const a = i * radial + j, b = i * radial + ((j + 1) % radial), c = b + radial, d = a + radial;
    idx.push(a, b, d, b, c, d);
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  // Farbe pro Ecke über Index -> eigener Farbpuffer statt Funktion
  const cols = fold.map((f) => (f === -2 ? COL.hem : COL.sleeve.clone().lerp(COL.sleeveDark, smoothstep(0.2, -0.9, f) * 0.6)));
  let vi = 0;
  parts.add(geo, () => cols[vi++ % cols.length]);
  // Seitennaht
  const seamA = wrist.clone().addScaledVector(U, -0.05).addScaledVector(axis, 0.03);
  const seamB = elbow.clone().addScaledVector(U, -0.064);
  parts.add(tube([[...seamA.toArray(), 0.0016, 0.0016], [...seamB.toArray(), 0.0016, 0.0016]], 4, 4), COL.sleeveDark);
}

// ---------------------------------------------------------------- Öffentlich

let MAT = null;

/**
 * Baut einen Arm (Hand + Bund + Ärmel) in Arm-Koordinaten.
 * spec: { at: Handflächen-Mitte, fwd: Fingerrichtung (gestreckt), up: Handrücken-Normale, elbow, side, pose }
 */
export function buildArm(spec) {
  MAT ||= new THREE.MeshLambertMaterial({ vertexColors: true });
  const parts = new Parts(), indexParts = new Parts();
  const knuckle = buildHand(parts, spec.side, spec.pose, indexParts);
  const handGeo = parts.merge();
  const indexGeo = indexParts.merge().translate(-knuckle.x, -knuckle.y, -knuckle.z);
  // Hand ausrichten: lokales -z = fwd, +y = up
  const fwd = spec.fwd.clone().normalize();
  const up = spec.up.clone().addScaledVector(fwd, -spec.up.dot(fwd)).normalize();
  const x = up.clone().cross(fwd.clone().negate()).normalize();
  const m = new THREE.Matrix4().makeBasis(x, up, fwd.clone().negate());
  const wrist = spec.at.clone().addScaledVector(fwd, -0.05);
  m.setPosition(wrist);
  handGeo.applyMatrix4(m);

  const sleeveParts = new Parts();
  const toElbow = spec.elbow.clone().sub(wrist).normalize();
  buildSleeve(sleeveParts, wrist.clone().addScaledVector(toElbow, 0.04), spec.elbow, spec.side * 1.7 + spec.at.z * 9);
  const sleeveGeo = sleeveParts.merge();

  const g = mergeColored([handGeo, sleeveGeo]);
  const mesh = new THREE.Mesh(g, MAT);
  mesh.castShadow = mesh.receiveShadow = false;
  // Zeigefinger an einem Gelenk am Knöchel: finger.rotation.x < 0 beugt ihn zur Handfläche
  const pivot = new THREE.Object3D();
  new THREE.Matrix4().multiplyMatrices(m, new THREE.Matrix4().makeTranslation(knuckle.x, knuckle.y, knuckle.z))
    .decompose(pivot.position, pivot.quaternion, pivot.scale);
  const finger = new THREE.Mesh(indexGeo, MAT);
  pivot.add(finger);
  const arm = new THREE.Group();
  arm.add(mesh, pivot);
  arm.userData.finger = finger;
  return arm;
}

function mergeColored(geos) {
  const pos = [], nor = [], col = [], idx = [];
  for (const g of geos) {
    const base = pos.length / 3;
    pos.push(...g.attributes.position.array);
    nor.push(...g.attributes.normal.array);
    col.push(...g.attributes.color.array);
    for (let i = 0; i < g.index.count; i++) idx.push(base + g.index.getX(i));
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute("normal", new THREE.Float32BufferAttribute(nor, 3));
  g.setAttribute("color", new THREE.Float32BufferAttribute(col, 3));
  g.setIndex(idx);
  g.computeBoundingSphere();
  return g;
}

/** Griffhaltungen */
export const GRIPS = {
  fist: { fingers: [0.85, 0.9, 0.95, 1], thumb: { opp: 0.7, curl: [0.5, 0.6] } },
  trigger: { fingers: [[0.35, 0.75, 0.35], 0.9, 0.95, 1], thumb: { opp: 0.55, curl: [0.4, 0.5] } },
  cradle: { fingers: [0.45, 0.5, 0.55, 0.6], thumb: { opp: 0.25, curl: [0.2, 0.3] } },
  wrap: { fingers: [0.6, 0.65, 0.7, 0.75], thumb: { opp: 0.45, curl: [0.3, 0.4] } },
  shutter: { fingers: [[0.2, 0.45, 0.3], 0.65, 0.7, 0.75], thumb: { opp: 0.4, curl: [0.3, 0.4] } },
  palmUp: { fingers: [0.25, 0.3, 0.35, 0.4], thumb: { opp: 0.15, curl: [0.1, 0.2] } },
};
