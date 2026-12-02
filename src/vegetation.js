// Bäume mit Zweig-Karten (nah) / einfachen Kegeln (fern) + dichtes Gras & Farne rund um den Spieler
import * as THREE from "three";
import { CFG } from "./state.js";
import { heightAt, forestDensity, roadDist, inLake, slopeAt, normalAt } from "./terrain.js";
import { patchFoliage, smoothAlpha } from "./render/atmo.js";
import { pineBranchTexture, leafClusterTexture, barkTexture, fernTexture, leafLitterTexture } from "./render/textures.js";
import { mulberry32, lerp, smoothstep } from "./util.js";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { floorAt, inClearing } from "./world.js"; // zirkulär, aber erst zur Laufzeit benutzt

const HALF = CFG.HALF;
const CH = 50; // Chunk-Größe für LOD
const SUPER = 3; // ferne Bäume: 3×3 Chunks (150 m) in einem Aufruf, solange keiner davon nah ist

// ------------------------------------------------------------------
// Geometrie-Bausteine
// ------------------------------------------------------------------
class GeoBuilder {
  constructor() { this.pos = []; this.nrm = []; this.uv = []; this.col = []; this.idx = []; }
  /** Karte: lokal X = Breite, Y = Länge (0..len); m = Matrix4; normalFn(worldVec)->Vector3; shade(along)->Zahl */
  card(w, len, m, normalFn, shade, segs = 2) {
    const base = this.pos.length / 3;
    const v = new THREE.Vector3();
    for (let j = 0; j <= segs; j++) {
      const a = j / segs;
      for (const sx of [-0.5, 0.5]) {
        v.set(sx * w, a * len, 0).applyMatrix4(m);
        this.pos.push(v.x, v.y, v.z);
        const n = normalFn(v);
        this.nrm.push(n.x, n.y, n.z);
        this.uv.push(sx + 0.5, a);
        const s = shade(a);
        this.col.push(s, s, s);
      }
    }
    for (let j = 0; j < segs; j++) {
      const i = base + j * 2;
      this.idx.push(i, i + 1, i + 2, i + 1, i + 3, i + 2);
    }
  }
  build() {
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(this.pos, 3));
    g.setAttribute("normal", new THREE.Float32BufferAttribute(this.nrm, 3));
    g.setAttribute("uv", new THREE.Float32BufferAttribute(this.uv, 2));
    g.setAttribute("color", new THREE.Float32BufferAttribute(this.col, 3));
    g.setIndex(this.idx);
    g.computeBoundingSphere();
    return g;
  }
}

const PINE_H = 9.5;

function pineFoliageGeometry() {
  const b = new GeoBuilder();
  const rnd = mulberry32(1234);
  const m = new THREE.Matrix4(), tmp = new THREE.Matrix4();
  const n = new THREE.Vector3();
  const L = 14;
  for (let i = 0; i < L; i++) {
    const t = i / (L - 1);
    const y = 1.7 + t * (PINE_H - 2.4);
    const len = lerp(3.0, 0.55, Math.pow(t, 0.85)) * (0.85 + rnd() * 0.3);
    const count = Math.round(lerp(7, 4, t));
    const droop = lerp(0.5, 0.12, t) + rnd() * 0.15;
    const layerShade = lerp(0.55, 1.05, t);
    for (let k = 0; k < count; k++) {
      const ang = (k / count) * Math.PI * 2 + rnd() * 0.6 + i * 0.75;
      for (const roll of [rnd() * 0.5 - 0.25, Math.PI / 2 + rnd() * 0.4 - 0.2]) {
        m.identity();
        m.multiply(tmp.makeTranslation(0, y + (rnd() - 0.5) * 0.25, 0));
        m.multiply(tmp.makeRotationY(ang));
        m.multiply(tmp.makeRotationX(-Math.PI / 2 - droop));
        m.multiply(tmp.makeRotationY(roll));
        m.multiply(tmp.makeTranslation(0, 0.05, 0));
        const cardShade = 0.88 + rnd() * 0.22;
        b.card(len * 0.85, len, m,
          (v) => n.set(v.x, (v.y - PINE_H * 0.5) * 0.3, v.z).normalize().add(new THREE.Vector3(0, 0.55, 0)).normalize(),
          (a) => layerShade * cardShade * lerp(0.5, 1.05, a), 2);
      }
    }
  }
  // Spitze
  for (const r of [0, Math.PI / 2]) {
    m.identity().multiply(tmp.makeTranslation(0, PINE_H - 1.1, 0)).multiply(tmp.makeRotationY(r));
    b.card(0.9, 1.6, m, (v) => n.set(0, 1, 0), (a) => 0.9 + a * 0.2, 1);
  }
  return b.build();
}

function pineTrunkGeometry() {
  const g = new THREE.CylinderGeometry(0.09, 0.3, PINE_H, 8, 4, true);
  g.translate(0, PINE_H / 2 - 0.2, 0);
  const uv = g.attributes.uv;
  for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * 2, uv.getY(i) * 4);
  return g;
}

const OAK_CROWN_Y = 5.0;

function oakCrownGeometry() {
  const b = new GeoBuilder();
  const rnd = mulberry32(555);
  const m = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler();
  const n = new THREE.Vector3(), c = new THREE.Vector3(0, OAK_CROWN_Y, 0);
  const p = new THREE.Vector3(), s = new THREE.Vector3(1, 1, 1);
  for (let i = 0; i < 44; i++) {
    const a = rnd() * Math.PI * 2, u = rnd() * 2 - 1, r = Math.cbrt(rnd());
    const rr = Math.sqrt(1 - u * u);
    p.set(Math.cos(a) * rr * r * 2.4, u * r * 1.8, Math.sin(a) * rr * r * 2.4).add(c);
    e.set(rnd() * Math.PI, rnd() * Math.PI * 2, rnd() * Math.PI);
    q.setFromEuler(e);
    const size = 1.5 + rnd() * 0.8;
    m.compose(p, q, s);
    m.multiply(new THREE.Matrix4().makeTranslation(0, -size / 2, 0));
    const shade = lerp(0.6, 1.08, (p.y - (OAK_CROWN_Y - 1.8)) / 3.6) * (0.9 + rnd() * 0.2);
    b.card(size, size, m, (v) => n.copy(v).sub(c).normalize().add(new THREE.Vector3(0, 0.4, 0)).normalize(), () => shade, 1);
  }
  return b.build();
}

function oakTrunkGeometry() {
  const parts = [];
  const t = new THREE.CylinderGeometry(0.14, 0.3, 5.2, 8, 3, true);
  t.translate(0, 2.4, 0);
  parts.push(t);
  for (const [rz, ry, y] of [[0.8, 0, 3.6], [-0.7, 1.8, 3.9], [0.6, 3.6, 4.4], [-0.5, 5.0, 4.1]]) {
    const br = new THREE.CylinderGeometry(0.05, 0.1, 2.0, 5, 1, true);
    br.translate(0, 1, 0);
    br.rotateZ(rz);
    br.rotateY(ry);
    br.translate(0, y, 0);
    parts.push(br);
  }
  const merged = new THREE.BufferGeometry();
  // einfache Zusammenführung (gleiche Attribute)
  let pos = [], nrm = [], uv = [], idx = [], off = 0;
  for (const g of parts) {
    const gi = g.index ? g.index.array : null;
    pos.push(...g.attributes.position.array);
    nrm.push(...g.attributes.normal.array);
    const u = g.attributes.uv.array;
    for (let i = 0; i < u.length; i += 2) uv.push(u[i] * 2, u[i + 1] * 3);
    if (gi) for (const i of gi) idx.push(i + off);
    off += g.attributes.position.count;
  }
  merged.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  merged.setAttribute("normal", new THREE.Float32BufferAttribute(nrm, 3));
  merged.setAttribute("uv", new THREE.Float32BufferAttribute(uv, 2));
  merged.setIndex(idx);
  return merged;
}

// ------------------------------------------------------------------
// LOD-Chunks
// ------------------------------------------------------------------
const _m = new THREE.Matrix4(), _q = new THREE.Quaternion(), _p = new THREE.Vector3(), _s = new THREE.Vector3(), _e = new THREE.Euler();

function instanced(scene, geo, mat, items, colorFn, opts) {
  if (!items.length) return null;
  const mesh = new THREE.InstancedMesh(geo, mat, items.length);
  items.forEach((it, i) => {
    _p.set(it.x, it.y, it.z);
    _e.set(it.rx || 0, it.ry || 0, it.rz || 0);
    _q.setFromEuler(_e);
    _s.set(it.s, it.sy ?? it.s, it.s);
    _m.compose(_p, _q, _s);
    mesh.setMatrixAt(i, _m);
    mesh.setColorAt(i, colorFn(it));
  });
  mesh.castShadow = opts.cast;
  mesh.receiveShadow = true;
  mesh.computeBoundingSphere();
  scene.add(mesh);
  return mesh;
}

/**
 * pines/oaks: [{x,y,z,s,ry,color}]
 * far: { pineGeo, oakTrunkGeo, oakCrownGeo (lokal auf Kronenhöhe verschoben), mat }
 */
export function buildTrees(scene, pines, oaks, far) {
  const bark = barkTexture();
  const barkMat = new THREE.MeshLambertMaterial({ map: bark, color: 0xb0a090 });
  const pineMat = patchFoliage(new THREE.MeshLambertMaterial({
    map: pineBranchTexture(), alphaTest: 0.42, side: THREE.DoubleSide, vertexColors: true,
  }), { wind: 0.016, windStart: 1.0, flutter: 0.05, translucency: 0.5 });
  const oakMat = patchFoliage(new THREE.MeshLambertMaterial({
    map: leafClusterTexture(), alphaTest: 0.45, side: THREE.DoubleSide, vertexColors: true,
  }), { wind: 0.02, windStart: 2.0, flutter: 0.12, translucency: 0.9 });
  const farPineMat = patchFoliage(far.mat.clone(), { wind: 0.01, windStart: 1.5, flutter: 0, translucency: 0.3 });
  // ferner Laubbaum: Stamm + Krone in EINER Geometrie (ein Aufruf statt zwei; Stamm nimmt die Laubfarbe leicht an)
  const farOakGeo = mergeGeometries([far.oakTrunkGeo, far.oakCrownGeo].map((g) => (g.index ? g.toNonIndexed() : g)));

  const geo = {
    pineFol: pineFoliageGeometry(),
    pineTrunk: pineTrunkGeometry(),
    oakCrown: oakCrownGeometry(),
    oakTrunk: oakTrunkGeometry(),
  };

  const buckets = new Map();
  const key = (x, z) => Math.floor((x + HALF) / CH) + "," + Math.floor((z + HALF) / CH);
  const bucket = (k) => {
    if (!buckets.has(k)) buckets.set(k, { pines: [], oaks: [] });
    return buckets.get(k);
  };
  for (const p of pines) bucket(key(p.x, p.z)).pines.push(p);
  for (const o of oaks) bucket(key(o.x, o.z)).oaks.push(o);

  const white = (it) => it.trunkColor || new THREE.Color(1, 1, 1);
  const tint = (it) => it.color;
  const farPineCol = (it) => it.color.clone().multiplyScalar(0.85);
  const chunks = [];
  for (const [k, b] of buckets) {
    const [i, j] = k.split(",").map(Number);
    const ch = { x: i * CH - HALF + CH / 2, z: j * CH - HALF + CH / 2, near: [], far: [], state: null };
    // nah
    ch.near.push(
      instanced(scene, geo.pineTrunk, barkMat, b.pines, white, { cast: true }),
      instanced(scene, geo.pineFol, pineMat, b.pines, tint, { cast: true }),
      instanced(scene, geo.oakTrunk, barkMat, b.oaks, white, { cast: true }),
      instanced(scene, geo.oakCrown, oakMat, b.oaks, tint, { cast: true }),
    );
    // fern
    ch.far.push(
      instanced(scene, far.pineGeo, farPineMat, b.pines, farPineCol, { cast: true }),
      instanced(scene, farOakGeo, far.mat, b.oaks, tint, { cast: true }),
    );
    ch.near = ch.near.filter(Boolean);
    ch.far = ch.far.filter(Boolean);
    ch.b = b;
    chunks.push(ch);
  }
  // Großblöcke für die Ferne (werfen keinen Schatten: liegen immer außerhalb der Schattenkarte)
  const supers = new Map();
  for (const ch of chunks) {
    const si = Math.floor((ch.x + HALF) / (CH * SUPER)), sj = Math.floor((ch.z + HALF) / (CH * SUPER));
    const k = si + "," + sj;
    if (!supers.has(k)) supers.set(k, { x: (si + 0.5) * CH * SUPER - HALF, z: (sj + 0.5) * CH * SUPER - HALF, subs: [], far: [], on: null });
    supers.get(k).subs.push(ch);
  }
  for (const S of supers.values()) {
    const P = S.subs.flatMap((c) => c.b.pines), O = S.subs.flatMap((c) => c.b.oaks);
    S.far = [instanced(scene, far.pineGeo, farPineMat, P, farPineCol, { cast: false }), instanced(scene, farOakGeo, far.mat, O, tint, { cast: false })].filter(Boolean);
    for (const m of S.far) m.visible = false;
    for (const c of S.subs) delete c.b;
  }

  const setVis = (ch, s) => {
    if (ch.state === s) return;
    ch.state = s;
    for (const m of ch.near) m.visible = s === "near";
    for (const m of ch.far) m.visible = s === "far";
  };

  return {
    chunks,
    /** pro Frame: Detailstufe je Chunk umschalten */
    update(cam, nearDist) {
      const half = (CH * SUPER) / 2;
      for (const S of supers.values()) {
        // nächster Punkt des Großblocks: ist er sicher außerhalb der Nah-Zone, zeichnet der Großblock alles
        const dx = Math.max(Math.abs(S.x - cam.x) - half, 0), dz = Math.max(Math.abs(S.z - cam.z) - half, 0);
        const big = Math.hypot(dx, dz) > nearDist + 15 + (S.on ? 0 : 10) && Math.hypot(S.x - cam.x, S.z - cam.z) < 560;
        if (big !== S.on) { S.on = big; for (const m of S.far) m.visible = big; }
        for (const ch of S.subs) {
          if (big) { setVis(ch, "off"); continue; }
          const d = Math.hypot(ch.x - cam.x, ch.z - cam.z);
          const cur = ch.state;
          let s;
          if (d < nearDist - (cur === "near" ? -10 : 10)) s = "near";
          else if (d < 520) s = "far";
          else s = "off";
          setVis(ch, s);
        }
      }
    },
  };
}

// ------------------------------------------------------------------
// Büsche aus Blattkarten
// ------------------------------------------------------------------
function bushGeometry() {
  const b = new GeoBuilder();
  const rnd = mulberry32(909);
  const m = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler();
  const n = new THREE.Vector3(), c = new THREE.Vector3(0, 0.35, 0), p = new THREE.Vector3(), s = new THREE.Vector3(1, 1, 1);
  for (let i = 0; i < 16; i++) {
    const a = rnd() * Math.PI * 2, r = Math.sqrt(rnd()) * 0.75;
    p.set(Math.cos(a) * r, 0.2 + rnd() * 0.6, Math.sin(a) * r);
    e.set(rnd() * Math.PI, rnd() * Math.PI * 2, rnd() * Math.PI);
    q.setFromEuler(e);
    const size = 0.8 + rnd() * 0.5;
    m.compose(p, q, s).multiply(new THREE.Matrix4().makeTranslation(0, -size / 2, 0));
    const shade = 0.6 + (p.y / 0.8) * 0.5;
    b.card(size, size, m, (v) => n.copy(v).sub(c).normalize().add(new THREE.Vector3(0, 0.5, 0)).normalize(), () => shade, 1);
  }
  return b.build();
}

export function buildBushes(scene, items) {
  const mat = patchFoliage(new THREE.MeshLambertMaterial({
    map: leafClusterTexture(), alphaTest: 0.45, side: THREE.DoubleSide, vertexColors: true,
  }), { wind: 0.05, windStart: 0.2, flutter: 0.1, translucency: 0.8 });
  const geo = bushGeometry();
  const buckets = new Map();
  for (const it of items) {
    const k = Math.floor((it.x + HALF) / 100) + "," + Math.floor((it.z + HALF) / 100);
    if (!buckets.has(k)) buckets.set(k, []);
    buckets.get(k).push(it);
  }
  for (const arr of buckets.values()) instanced(scene, geo, mat, arr, (it) => it.color, { cast: false });
}

// ------------------------------------------------------------------
// Gras & Farne um den Spieler (Zellen werden beim Laufen recycelt)
// ------------------------------------------------------------------
function tuftGeometry() {
  const pos = [], nrm = [], col = [], idx = [];
  const rnd = mulberry32(77);
  for (let b = 0; b < 6; b++) {
    const a = rnd() * Math.PI * 2, r = rnd() * 0.18;
    const x = Math.cos(a) * r, z = Math.sin(a) * r;
    const w = 0.014 + rnd() * 0.012;
    const h = 0.55 + rnd() * 0.5;
    const la = rnd() * Math.PI * 2, lean = 0.1 + rnd() * 0.25;
    const px = Math.cos(a + 1.57) * w, pz = Math.sin(a + 1.57) * w;
    const lx = Math.cos(la) * lean, lz = Math.sin(la) * lean;
    const base = pos.length / 3;
    pos.push(x - px, 0, z - pz, x + px, 0, z + pz);
    pos.push(x - px * 0.6 + lx * 0.35, h * 0.55, z - pz * 0.6 + lz * 0.35, x + px * 0.6 + lx * 0.35, h * 0.55, z + pz * 0.6 + lz * 0.35);
    pos.push(x + lx, h, z + lz);
    for (let k = 0; k < 5; k++) nrm.push(0, 1, 0);
    col.push(0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.75, 0.75, 0.75, 0.75, 0.75, 0.75, 1.05, 1.05, 1.05);
    idx.push(base, base + 1, base + 2, base + 1, base + 3, base + 2, base + 2, base + 3, base + 4);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute("normal", new THREE.Float32BufferAttribute(nrm, 3));
  g.setAttribute("color", new THREE.Float32BufferAttribute(col, 3));
  g.setIndex(idx);
  g.computeBoundingSphere();
  return g;
}

/** Farn aus gebogenen Wedeln: steigen steil auf und hängen nach außen über */
function fernGeometry() {
  const b = new GeoBuilder();
  const rnd = mulberry32(77);
  const N = 8, SEG = 7;
  for (let i = 0; i < N; i++) {
    const yaw = (i / N) * Math.PI * 2 + rnd() * 0.5;
    const len = 0.85 + rnd() * 0.35, w = 0.36 + rnd() * 0.1;
    const th0 = 0.25 + rnd() * 0.25, th1 = 1.55 + rnd() * 0.45; // Neigung gegen die Senkrechte: Basis -> Spitze
    const side = new THREE.Vector3(Math.cos(yaw), 0, -Math.sin(yaw));
    const p = new THREE.Vector3(0, 0, 0);
    const base = b.pos.length / 3;
    for (let j = 0; j <= SEG; j++) {
      const t = j / SEG;
      const th = th0 + (th1 - th0) * Math.pow(t, 1.5);
      const dir = new THREE.Vector3(Math.sin(th) * Math.sin(yaw), Math.cos(th), Math.sin(th) * Math.cos(yaw));
      if (j > 0) p.addScaledVector(dir, len / SEG);
      // Wedel leicht verdreht, damit sie nicht wie flache Bänder wirken
      const tw = Math.sin(t * 2.2) * 0.25;
      for (const sx of [-0.5, 0.5]) {
        const q = p.clone().addScaledVector(side, sx * w).add(new THREE.Vector3(0, sx * tw * w, 0));
        b.pos.push(q.x, q.y, q.z);
        b.nrm.push(0, 1, 0);
        b.uv.push(sx + 0.5, t);
        const s = lerp(0.5, 1.05, t);
        b.col.push(s, s, s);
      }
    }
    for (let j = 0; j < SEG; j++) {
      const k = base + j * 2;
      b.idx.push(k, k + 1, k + 2, k + 1, k + 3, k + 2);
    }
  }
  return b.build();
}

export class Grass {
  constructor(scene) {
    this.scene = scene;
    this.cell = 12;
    this.perCell = 420;
    this.fernsPerCell = 22;
    this.leavesPerCell = 260;
    this.tuft = tuftGeometry();
    this.fern = fernGeometry();
    this.leaf = new THREE.PlaneGeometry(0.16, 0.16).rotateX(-Math.PI / 2);
    this.slots = [];
    this.map = new Map();
    this.radius = 0;
  }

  setRadius(R) {
    if (R === this.radius) return;
    for (const s of this.slots) { this.scene.remove(s.grass, s.ferns, s.leaves); s.grass.dispose(); s.ferns.dispose(); s.leaves.dispose(); }
    this.slots = [];
    this.map.clear();
    this.radius = R;
    const fadeFar = (R + 0.5) * this.cell - 2, fadeNear = fadeFar - 14;
    this.mat = patchFoliage(new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide }),
      { wind: 0.16, windStart: 0.0, flutter: 0.04, translucency: 0.7, fade: [fadeNear, fadeFar] });
    this.fernMat = patchFoliage(new THREE.MeshLambertMaterial({ map: fernTexture(), alphaTest: 0.4, side: THREE.DoubleSide, vertexColors: true }),
      { wind: 0.08, windStart: 0.0, flutter: 0.05, translucency: 0.6, fade: [fadeNear, fadeFar] });
    this.leafMat ??= smoothAlpha(new THREE.MeshLambertMaterial({ map: leafLitterTexture(), alphaTest: 0.5, side: THREE.DoubleSide }));
    const n = (2 * R + 1) ** 2;
    for (let i = 0; i < n; i++) {
      const grass = new THREE.InstancedMesh(this.tuft, this.mat, this.perCell);
      const ferns = new THREE.InstancedMesh(this.fern, this.fernMat, this.fernsPerCell);
      const leaves = new THREE.InstancedMesh(this.leaf, this.leafMat, this.leavesPerCell);
      for (const m of [grass, ferns, leaves]) {
        m.receiveShadow = true;
        m.castShadow = false;
        m.frustumCulled = true;
        m.layers.set(1); // Ebene 1 = nur Hauptbild/Fotokamera, nicht im Seespiegel (render/water.js)
        m.visible = false;
        this.scene.add(m);
      }
      this.slots.push({ grass, ferns, leaves, key: null });
    }
  }

  /** alle Zellen neu füllen (z. B. nach neuen Freiflächen) */
  refresh() {
    this.map.clear();
    this.center = null;
    for (const s of this.slots) { s.key = null; s.grass.visible = s.ferns.visible = s.leaves.visible = false; }
  }

  fill(slot, ci, cj) {
    const C = this.cell;
    const rnd = mulberry32(((ci * 73856093) ^ (cj * 19349663)) >>> 0);
    const col = new THREE.Color();
    const meadow = new THREE.Color(0xd8b25a), meadow2 = new THREE.Color(0xa89048), forest = new THREE.Color(0x6f7f45), dry = new THREE.Color(0x8c7a4a);
    let n = 0;
    for (let k = 0; k < this.perCell; k++) {
      const x = (ci + rnd()) * C, z = (cj + rnd()) * C;
      const r1 = rnd(), r2 = rnd(), r3 = rnd(), r4 = rnd();
      if (Math.abs(x) > HALF - 4 || Math.abs(z) > HALF - 4) continue;
      const y = heightAt(x, z);
      // Schilf am Seeufer und im flachen Wasser
      const nearLake = Math.hypot(x - CFG.LAKE.x, z - CFG.LAKE.z) < CFG.LAKE.r * 1.8;
      const depth = nearLake ? CFG.WATER - y : -99;
      if (depth > 0.55) continue;
      const reed = depth > -0.8;
      const rd = roadDist(x, z);
      if (rd < 1.3 && r1 < 0.9) continue;
      const dc = Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z);
      if (dc < 9 && r1 < 0.85) continue;
      if (dc < 20 && floorAt(x, z) > -1e9) continue; // nicht durch den Bauwagenboden wachsen
      if (inClearing(x, z)) continue;
      if (y > 58 || slopeAt(x, z) > 0.9) continue;
      const fd = forestDensity(x, z);
      const open = 1 - fd;
      if (!reed && r2 > 0.25 + open * 0.75) continue;
      if (reed && r2 > 0.85) continue;
      let tall = open * (0.9 + r3 * 0.7) + fd * (0.45 + r3 * 0.35);
      if (reed) tall = 1.8 + r3 * 1.4;
      col.copy(forest).lerp(r4 < 0.5 ? meadow : meadow2, smoothstep(0.25, 0.8, open)).lerp(dry, r4 * 0.25);
      if (reed) col.setRGB(0.32 + r4 * 0.15, 0.4 + r4 * 0.1, 0.18);
      col.multiplyScalar(0.85 + r1 * 0.3);
      _p.set(x, y - 0.03, z);
      _q.setFromAxisAngle(THREE.Object3D.DEFAULT_UP, r3 * 6.28);
      _s.set(0.9 + r4 * 0.5, tall, 0.9 + r4 * 0.5);
      _m.compose(_p, _q, _s);
      slot.grass.setMatrixAt(n, _m);
      slot.grass.setColorAt(n, col);
      n++;
    }
    slot.grass.count = n;
    let f = 0;
    for (let k = 0; k < this.fernsPerCell; k++) {
      const x = (ci + rnd()) * C, z = (cj + rnd()) * C;
      const fd = forestDensity(x, z);
      if (rnd() > fd * 1.1 - 0.2) continue;
      if (inLake(x, z, 0.3) || roadDist(x, z) < 2.5) continue;
      if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < 20 && floorAt(x, z) > -1e9) continue;
      if (inClearing(x, z)) continue;
      const y = heightAt(x, z);
      if (y > 55) continue;
      _p.set(x, y, z);
      _q.setFromAxisAngle(THREE.Object3D.DEFAULT_UP, rnd() * 6.28);
      const s = 0.7 + rnd() * 0.7;
      _s.set(s, s, s);
      _m.compose(_p, _q, _s);
      slot.ferns.setMatrixAt(f, _m);
      // Herbstfarne: gedämpftes Grün, vergilbend oder rostbraun
      const fr = rnd();
      if (fr < 0.5) col.setRGB(0.72 + rnd() * 0.2, 0.78 + rnd() * 0.15, 0.6 + rnd() * 0.15);
      else if (fr < 0.82) col.setRGB(1.15 + rnd() * 0.25, 1.0 + rnd() * 0.15, 0.5 + rnd() * 0.12);
      else col.setRGB(1.35 + rnd() * 0.25, 0.72 + rnd() * 0.12, 0.42 + rnd() * 0.1);
      slot.ferns.setColorAt(f, col);
      f++;
    }
    slot.ferns.count = f;
    // Falllaub: im Wald dicht, am Waldrand und im Camp verstreut
    const leafCols = [0xb8501c, 0xd2862a, 0xc9a23a, 0x8e3a1a, 0x7a5a2e, 0xa86a2a].map((h) => new THREE.Color(h));
    const nrm = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0), qa = new THREE.Quaternion(), qb = new THREE.Quaternion();
    let l = 0;
    for (let k = 0; k < this.leavesPerCell; k++) {
      const x = (ci + rnd()) * C, z = (cj + rnd()) * C;
      const fd = forestDensity(x, z);
      if (rnd() > fd * 0.95 + 0.12) continue;
      if (inLake(x, z, 0.1)) continue;
      const y = heightAt(x, z);
      if (y > 60) continue;
      normalAt(x, z, nrm);
      qa.setFromUnitVectors(up, nrm);
      qb.setFromEuler(_e.set((rnd() - 0.5) * 0.5, rnd() * 6.28, (rnd() - 0.5) * 0.5));
      _q.multiplyQuaternions(qa, qb);
      _p.set(x, y + 0.025, z);
      const s = 0.7 + rnd() * 0.8;
      _s.set(s, 1, s * (0.8 + rnd() * 0.4));
      _m.compose(_p, _q, _s);
      slot.leaves.setMatrixAt(l, _m);
      col.copy(leafCols[Math.floor(rnd() * leafCols.length)]).multiplyScalar(0.7 + rnd() * 0.45);
      slot.leaves.setColorAt(l, col);
      l++;
    }
    slot.leaves.count = l;
    for (const m of [slot.grass, slot.ferns, slot.leaves]) {
      m.instanceMatrix.needsUpdate = true;
      if (m.instanceColor) m.instanceColor.needsUpdate = true;
      m.boundingSphere = new THREE.Sphere(new THREE.Vector3((ci + 0.5) * C, heightAt((ci + 0.5) * C, (cj + 0.5) * C), (cj + 0.5) * C), C * 0.75 + 6);
      m.visible = true;
    }
    slot.key = ci + "," + cj;
  }

  update(cam) {
    if (!this.radius) return;
    const C = this.cell, R = this.radius;
    const ci = Math.floor(cam.x / C), cj = Math.floor(cam.z / C);
    const ck = ci + "," + cj;
    if (ck === this.center) return;
    this.center = ck;
    const need = new Set();
    for (let j = cj - R; j <= cj + R; j++) for (let i = ci - R; i <= ci + R; i++) need.add(i + "," + j);
    const free = [];
    for (const s of this.slots) {
      if (s.key && need.has(s.key)) need.delete(s.key);
      else free.push(s);
    }
    for (const k of need) {
      const s = free.pop();
      if (!s) break;
      const [i, j] = k.split(",").map(Number);
      this.fill(s, i, j);
    }
  }
}

/** Fallende Blätter rund um die Kamera (nur im Wald, solange es hell genug ist) */
export class FallingLeaves {
  constructor(scene, count = 70) {
    this.n = count;
    const mat = smoothAlpha(new THREE.MeshLambertMaterial({ map: leafLitterTexture(), alphaTest: 0.5, side: THREE.DoubleSide }));
    this.mesh = new THREE.InstancedMesh(new THREE.PlaneGeometry(0.15, 0.15), mat, count);
    this.mesh.frustumCulled = false;
    this.mesh.castShadow = false;
    scene.add(this.mesh);
    const cols = [0xb8501c, 0xd2862a, 0xc9a23a, 0x8e3a1a, 0xa86a2a].map((h) => new THREE.Color(h));
    this.p = [];
    for (let i = 0; i < count; i++) {
      this.p.push({ x: 0, y: -999, z: 0, vy: 0, ph: Math.random() * 6.28, spin: 1 + Math.random() * 3, sway: 0.4 + Math.random() * 0.6 });
      this.mesh.setColorAt(i, cols[i % cols.length].clone().multiplyScalar(0.8 + Math.random() * 0.4));
    }
    this.mesh.instanceColor.needsUpdate = true;
  }

  update(dt, cam, light) {
    const visible = light > 0.25;
    this.mesh.visible = visible;
    if (!visible) return;
    const wind = 0.6;
    for (let i = 0; i < this.n; i++) {
      const l = this.p[i];
      const ground = heightAt(l.x, l.z);
      if (l.y < ground + 0.03 || Math.hypot(l.x - cam.x, l.z - cam.z) > 26) {
        // neu über einer Waldstelle nahe der Kamera starten
        const a = Math.random() * 6.28, r = 3 + Math.random() * 22;
        l.x = cam.x + Math.sin(a) * r; l.z = cam.z + Math.cos(a) * r;
        if (forestDensity(l.x, l.z) < 0.35 || Math.random() < 0.3) { l.y = -999; continue; }
        l.y = heightAt(l.x, l.z) + 4 + Math.random() * 8;
        l.vy = 0.45 + Math.random() * 0.35;
      }
      l.ph += dt * l.spin;
      l.y -= l.vy * dt;
      l.x += (Math.sin(l.ph) * l.sway + wind * 0.4) * dt;
      l.z += Math.cos(l.ph * 0.7) * l.sway * 0.6 * dt;
      _p.set(l.x, l.y, l.z);
      _e.set(Math.sin(l.ph) * 1.2, l.ph * 0.5, Math.cos(l.ph * 1.3) * 0.9);
      _q.setFromEuler(_e);
      _s.set(1, 1, 1);
      _m.compose(_p, _q, _s);
      this.mesh.setMatrixAt(i, _m);
    }
    this.mesh.instanceMatrix.needsUpdate = true;
  }
}
