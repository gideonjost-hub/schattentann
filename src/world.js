// Welt: Terrain, Wald, Felsen, Camp, Försterhütte, Höhle, Kollision, Karte.
import * as THREE from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { CFG, G, nightFactor } from "./state.js";
import { HEIGHTS, heightAt, roadDist, forestDensity, slopeAt, inLake, ROAD } from "./terrain.js";
import { makeNoise } from "./noise.js";
import { smoothstep, hash3, mulberry32, clamp } from "./util.js";
import { makeHalo } from "./render/halo.js";
import { buildTrees, buildBushes, Grass, FallingLeaves } from "./vegetation.js";
import { patchTerrain, patchTriplanar, plankDetail } from "./render/ground.js";
import { rockTex } from "./render/groundTex.js";
import { buildWater } from "./render/water.js";
import { barkTexture } from "./render/textures.js";
import { buildTent, buildPickup, buildCrate } from "./campProps.js";
import { buildCabin, CABIN } from "./cabin.js";

const HALF = CFG.HALF;

// ------------------------------------------------------------------
// Kollisions-Gitter
// ------------------------------------------------------------------
const CELL = 8;
const GN = Math.ceil(CFG.SIZE / CELL);
const grid = Array.from({ length: GN * GN }, () => []);
const cellOf = (v) => Math.floor((v + HALF) / CELL);

/** c = {x,z,r,h,canopy?,solid?} */
export function addCollider(c) {
  c.y ??= heightAt(c.x, c.z);
  c.solid ??= true;
  c.canopy ??= 0;
  const cx = cellOf(c.x), cz = cellOf(c.z);
  if (cx < 0 || cz < 0 || cx >= GN || cz >= GN) return c;
  grid[cz * GN + cx].push(c);
  return c;
}

/** Kollider wieder entfernen (z. B. wenn Albrechts Strecke neu verteilt wird) */
export function removeCollider(c) {
  const cx = cellOf(c.x), cz = cellOf(c.z);
  if (cx < 0 || cz < 0 || cx >= GN || cz >= GN) return;
  const cell = grid[cz * GN + cx];
  const i = cell.indexOf(c);
  if (i >= 0) cell.splice(i, 1);
}

export function queryColliders(x, z, rad, fn) {
  const r = Math.ceil(rad / CELL);
  const cx = cellOf(x), cz = cellOf(z);
  for (let j = cz - r; j <= cz + r; j++) {
    if (j < 0 || j >= GN) continue;
    for (let i = cx - r; i <= cx + r; i++) {
      if (i < 0 || i >= GN) continue;
      const arr = grid[j * GN + i];
      for (let k = 0; k < arr.length; k++) fn(arr[k]);
    }
  }
}

// ---------- Wände (Segmente) und begehbare Böden (Bauwagen) ----------
export const WALLS = [];
/** Freiflächen ohne Gras/Farn (z. B. Albrechts Lager, Markierungspfähle) */
export const CLEARINGS = [];
export const inClearing = (x, z) => CLEARINGS.some((c) => (x - c.x) ** 2 + (z - c.z) ** 2 < c.r * c.r);
export const FLOORS = [];
/** Wand von a nach b (Weltkoordinaten), Höhe y0..y1, halbe Dicke t */
export function addWall(ax, az, bx, bz, y0, y1, t = 0.05) {
  WALLS.push({ ax, az, bx, bz, y0, y1, t, minx: Math.min(ax, bx) - t, maxx: Math.max(ax, bx) + t, minz: Math.min(az, bz) - t, maxz: Math.max(az, bz) + t });
}
/** begehbare Fläche: Rechteck in lokalen Koordinaten einer Gruppe (Position + Drehung um y) */
export function addFloor(group, x0, x1, z0, z1, y) {
  const ry = group.rotation.y;
  FLOORS.push({ cx: group.position.x, cz: group.position.z, c: Math.cos(ry), s: Math.sin(ry), x0, x1, z0, z1, y: group.position.y + y });
}
/** Höhe der höchsten begehbaren Fläche an dieser Stelle (sonst -Infinity); maxY: nur Flächen bis zu dieser Höhe */
export function floorAt(x, z, maxY = Infinity) {
  let best = -Infinity;
  for (const f of FLOORS) {
    if (f.y > maxY) continue;
    const dx = x - f.cx, dz = z - f.cz;
    const lx = dx * f.c - dz * f.s, lz = dx * f.s + dz * f.c;
    if (lx >= f.x0 && lx <= f.x1 && lz >= f.z0 && lz <= f.z1 && f.y > best) best = f.y;
  }
  return best;
}
/** Boden unter den Füßen: Gelände oder begehbare Fläche. footY: aktuelle Fußhöhe (Flächen weit darüber
 *  zählen nicht – sonst würde man unter einem Hochsitz auf die Plattform "teleportiert") */
export function groundAt(x, z, footY = Infinity) {
  return Math.max(heightAt(x, z), floorAt(x, z, footY + 0.5));
}
function pushFromWalls(p, radius) {
  for (const w of WALLS) {
    if (p.x < w.minx - radius || p.x > w.maxx + radius || p.z < w.minz - radius || p.z > w.maxz + radius) continue;
    if (p.y !== undefined && (p.y > w.y1 || p.y + 1.8 < w.y0)) continue; // drunter durch / drüber weg
    const ex = w.bx - w.ax, ez = w.bz - w.az;
    const len2 = ex * ex + ez * ez;
    const t = Math.max(0, Math.min(1, ((p.x - w.ax) * ex + (p.z - w.az) * ez) / len2));
    const qx = w.ax + ex * t, qz = w.az + ez * t;
    const dx = p.x - qx, dz = p.z - qz;
    const d = Math.hypot(dx, dz);
    const min = radius + w.t;
    if (d >= min) continue;
    if (d < 1e-5) { p.x += (-ez / Math.sqrt(len2)) * min; p.z += (ex / Math.sqrt(len2)) * min; continue; }
    p.x += (dx / d) * (min - d);
    p.z += (dz / d) * (min - d);
  }
}
function wallsBlock(ax, ay, az, bx, by, bz) {
  for (const w of WALLS) {
    if (Math.max(ax, bx) < w.minx || Math.min(ax, bx) > w.maxx || Math.max(az, bz) < w.minz || Math.min(az, bz) > w.maxz) continue;
    // 2D-Schnitt Strecke AB mit Wand
    const rx = bx - ax, rz = bz - az, sx = w.bx - w.ax, sz = w.bz - w.az;
    const den = rx * sz - rz * sx;
    if (Math.abs(den) < 1e-9) continue;
    const qx = w.ax - ax, qz = w.az - az;
    const t = (qx * sz - qz * sx) / den, u = (qx * rz - qz * rx) / den;
    if (t <= 0 || t >= 1 || u < 0 || u > 1) continue;
    const y = ay + (by - ay) * t;
    if (y >= w.y0 && y <= w.y1) return true;
  }
  return false;
}

export function resolveCircle(p, radius) {
  if (WALLS.length) pushFromWalls(p, radius);
  queryColliders(p.x, p.z, radius + 3.5, (c) => {
    if (!c.solid) return;
    const dx = p.x - c.x, dz = p.z - c.z;
    const min = radius + c.r;
    const d2 = dx * dx + dz * dz;
    if (d2 >= min * min) return;
    const d = Math.sqrt(d2) || 0.0001;
    const push = min - d;
    p.x += (dx / d) * push;
    p.z += (dz / d) * push;
  });
}

/** Sichtlinie / Schusslinie blockiert? foliage = wie stark Blätter blockieren (0..1) */
export function lineBlocked(ax, ay, az, bx, by, bz, foliage = 0.7) {
  if (WALLS.length && wallsBlock(ax, ay, az, bx, by, bz)) return true;
  const dx = bx - ax, dy = by - ay, dz = bz - az;
  const len = Math.hypot(dx, dy, dz);
  const steps = Math.ceil(len / 0.9);
  let hit = false;
  for (let i = 1; i < steps && !hit; i++) {
    const t = i / steps;
    const x = ax + dx * t, y = ay + dy * t, z = az + dz * t;
    if (heightAt(x, z) > y + 0.05) return true;
    const fromA = len * t, toB = len * (1 - t);
    if (fromA < 0.7 || toB < 1.0) continue;
    queryColliders(x, z, 3.5, (c) => {
      if (hit) return;
      const rel = y - c.y;
      if (rel < 0 || rel > c.h) return;
      const d2 = (x - c.x) ** 2 + (z - c.z) ** 2;
      if (d2 < c.r * c.r) { hit = true; return; }
      if (c.canopy > 0 && foliage > 0 && rel > c.h * 0.32) {
        const k = 1 - (rel - c.h * 0.32) / (c.h * 0.68);
        const cr = c.canopy * k * foliage;
        if (d2 < cr * cr) hit = true;
      }
    });
  }
  return hit;
}

// ------------------------------------------------------------------
// Geometrie-Helfer
// ------------------------------------------------------------------
function paint(geo, hex, vary = 0.3) {
  const c = new THREE.Color(hex);
  const pos = geo.attributes.position;
  const cols = new Float32Array(pos.count * 3);
  geo.computeBoundingBox();
  const minY = geo.boundingBox.min.y, maxY = geo.boundingBox.max.y;
  for (let i = 0; i < pos.count; i++) {
    const t = (pos.getY(i) - minY) / (maxY - minY || 1);
    const k = 1 - vary + vary * t;
    cols[i * 3] = c.r * k;
    cols[i * 3 + 1] = c.g * k;
    cols[i * 3 + 2] = c.b * k;
  }
  geo.setAttribute("color", new THREE.BufferAttribute(cols, 3));
  return geo;
}

function jitter(geo, amt, seed = 0, keepTop = false) {
  const pos = geo.attributes.position;
  geo.computeBoundingBox();
  const maxY = geo.boundingBox.max.y;
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i), y = pos.getY(i), z = pos.getZ(i);
    if (keepTop && Math.abs(y - maxY) < 0.01) continue;
    const hx = hash3(x * 3.1 + seed, y * 2.7, z * 1.9) - 0.5;
    const hy = hash3(x * 1.3, y * 4.1 + seed, z * 2.3) - 0.5;
    const hz = hash3(x * 2.2, y * 1.7, z * 3.7 + seed) - 0.5;
    pos.setXYZ(i, x + hx * amt, y + hy * amt * 0.6, z + hz * amt);
  }
  geo.computeVertexNormals();
  return geo;
}

function pineGeometry() {
  const trunk = paint(new THREE.CylinderGeometry(0.12, 0.24, 2.6, 6).translate(0, 1.3, 0), 0x3a281b, 0.2);
  const c1 = paint(jitter(new THREE.ConeGeometry(1.75, 2.8, 8, 1), 0.35, 1, true).translate(0, 2.8, 0), 0x1d3522, 0.5);
  const c2 = paint(jitter(new THREE.ConeGeometry(1.35, 2.5, 8, 1), 0.3, 2, true).translate(0, 4.3, 0), 0x203b26, 0.5);
  const c3 = paint(jitter(new THREE.ConeGeometry(0.9, 2.1, 7, 1), 0.25, 3, true).translate(0, 5.7, 0), 0x25432b, 0.5);
  return mergeGeometries([trunk, c1, c2, c3]);
}

function deadTreeGeometry() {
  const parts = [paint(new THREE.CylinderGeometry(0.08, 0.22, 6.5, 6).translate(0, 3.25, 0), 0x4b4640, 0.3)];
  const b = [
    [2.6, 0.9, 0.3], [3.6, -1.0, 1.2], [4.6, 0.8, 2.4], [5.2, -0.7, 4.0],
  ];
  for (const [y, rz, ry] of b) {
    const g = new THREE.CylinderGeometry(0.03, 0.07, 1.6, 4).translate(0, 0.8, 0);
    g.rotateZ(rz);
    g.rotateY(ry);
    g.translate(0, y, 0);
    parts.push(paint(g, 0x4b4640, 0.1));
  }
  return mergeGeometries(parts);
}

function rockGeometry(seed) {
  const g = new THREE.IcosahedronGeometry(1, 1);
  jitter(g, 0.55, seed);
  g.scale(1, 0.7, 1);
  const pos = g.attributes.position;
  const nrm = g.attributes.normal;
  const cols = new Float32Array(pos.count * 3);
  const stone = new THREE.Color(0x5a5852), moss = new THREE.Color(0x3b4a26);
  const c = new THREE.Color();
  for (let i = 0; i < pos.count; i++) {
    c.copy(stone).lerp(moss, smoothstep(0.45, 0.9, nrm.getY(i)));
    const k = 0.85 + hash3(pos.getX(i), pos.getY(i), pos.getZ(i)) * 0.3;
    cols[i * 3] = c.r * k; cols[i * 3 + 1] = c.g * k; cols[i * 3 + 2] = c.b * k;
  }
  g.setAttribute("color", new THREE.BufferAttribute(cols, 3));
  return g;
}

function grassGeometry() {
  const pos = [], col = [], nrm = [];
  const base = new THREE.Color(0x2a3416), tip = new THREE.Color(0x8a8a48);
  const rnd = mulberry32(5);
  for (let b = 0; b < 6; b++) {
    const a = rnd() * Math.PI * 2;
    const r = rnd() * 0.18;
    const x = Math.cos(a) * r, z = Math.sin(a) * r;
    const w = 0.05 + rnd() * 0.04;
    const h = 0.3 + rnd() * 0.45;
    const la = rnd() * Math.PI * 2, lean = rnd() * 0.18;
    const px = Math.cos(a + 1.57) * w, pz = Math.sin(a + 1.57) * w;
    pos.push(x - px, 0, z - pz, x + px, 0, z + pz, x + Math.cos(la) * lean, h, z + Math.sin(la) * lean);
    for (let k = 0; k < 3; k++) nrm.push(0, 1, 0);
    col.push(base.r, base.g, base.b, base.r, base.g, base.b, tip.r, tip.g, tip.b);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute("normal", new THREE.Float32BufferAttribute(nrm, 3));
  g.setAttribute("color", new THREE.Float32BufferAttribute(col, 3));
  return g;
}

const _m4 = new THREE.Matrix4(), _q = new THREE.Quaternion(), _p = new THREE.Vector3(),
  _s = new THREE.Vector3(), _e = new THREE.Euler();

function buildChunked(scene, geo, mat, items, { cast = false, receive = true, chunk = 100 } = {}) {
  const buckets = new Map();
  for (const it of items) {
    const key = Math.floor((it.x + HALF) / chunk) + "," + Math.floor((it.z + HALF) / chunk);
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key).push(it);
  }
  for (const arr of buckets.values()) {
    const mesh = new THREE.InstancedMesh(geo, mat, arr.length);
    arr.forEach((it, i) => {
      _p.set(it.x, it.y, it.z);
      _e.set(it.rx || 0, it.ry || 0, it.rz || 0);
      _q.setFromEuler(_e);
      _s.set(it.sx ?? it.s, it.sy ?? it.s, it.sz ?? it.s);
      _m4.compose(_p, _q, _s);
      mesh.setMatrixAt(i, _m4);
      mesh.setColorAt(i, it.color || new THREE.Color(1, 1, 1));
    });
    mesh.instanceMatrix.needsUpdate = true;
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
    mesh.castShadow = cast;
    mesh.receiveShadow = receive;
    mesh.computeBoundingSphere();
    scene.add(mesh);
  }
}

// ------------------------------------------------------------------
// Terrain
// ------------------------------------------------------------------
function buildTerrain(scene) {
  const geo = new THREE.PlaneGeometry(CFG.SIZE, CFG.SIZE, CFG.SEG, CFG.SEG);
  geo.rotateX(-Math.PI / 2);
  const pos = geo.attributes.position;
  const cols = new Float32Array(pos.count * 3);
  const splat = new Float32Array(pos.count * 4);
  const detail = makeNoise(555);
  const grassA = new THREE.Color(0x4c5a29), grassB = new THREE.Color(0x6c6434);
  const floor = new THREE.Color(0x3b3020), rock = new THREE.Color(0x6a665e);
  const mud = new THREE.Color(0x463a27), road = new THREE.Color(0x6f5b3e);
  const snow = new THREE.Color(0xc8cdd4);
  const golden = new THREE.Color(0x8f7a3c);
  const c = new THREE.Color();
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i), z = pos.getZ(i);
    const h = HEIGHTS[i];
    pos.setY(i, h);
    const n = detail(x * 0.04, z * 0.04) * 0.5 + 0.5;
    c.copy(grassA).lerp(grassB, n * 0.8);
    const fdT = forestDensity(x, z);
    c.lerp(golden, (1 - fdT) * 0.5);
    c.lerp(floor, fdT * 0.7);
    if (inLake(x, z, 0.7)) c.lerp(mud, 0.85);
    c.lerp(rock, smoothstep(0.5, 1.0, slopeAt(x, z)));
    c.lerp(snow, smoothstep(64, 82, h));
    c.lerp(road, (1 - smoothstep(1.6, 3.4, roadDist(x, z))) * 0.9);
    const dc = Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z);
    c.lerp(road, (1 - smoothstep(6, 16, dc)) * 0.6);
    const k = 0.88 + detail(x * 0.3, z * 0.3) * 0.12;
    cols[i * 3] = c.r * k; cols[i * 3 + 1] = c.g * k; cols[i * 3 + 2] = c.b * k;
    // Material-Gewichte für den Boden-Shader: Waldboden, Fels, Erde, Schnee (Rest = Gras)
    const wS = smoothstep(64, 82, h);
    const wR = smoothstep(0.45, 0.95, slopeAt(x, z)) * (1 - wS);
    const roadW = 1 - smoothstep(1.4, 3.6, roadDist(x, z));
    const campW = 1 - smoothstep(5, 15, dc);
    const mudW = inLake(x, z, 0.7) ? 0.9 : 0;
    const wD = Math.max(roadW, campW * 0.8, mudW) * (1 - wR) * (1 - wS);
    const wF = fdT * 0.9 * (1 - wR) * (1 - wD) * (1 - wS);
    splat[i * 4] = wF; splat[i * 4 + 1] = wR; splat[i * 4 + 2] = wD; splat[i * 4 + 3] = wS;
  }
  geo.setAttribute("color", new THREE.BufferAttribute(cols, 3));
  geo.setAttribute("splat", new THREE.BufferAttribute(splat, 4));
  geo.computeVertexNormals();
  const mesh = new THREE.Mesh(geo, patchTerrain(new THREE.MeshLambertMaterial({ vertexColors: true })));
  mesh.receiveShadow = true;
  scene.add(mesh);

  const water = buildWater(scene);
  return { mesh, water };
}

// ------------------------------------------------------------------
// Vegetation & Felsen
// ------------------------------------------------------------------
function excluded(x, z, extra = 0) {
  if (Math.abs(x) > HALF - 8 || Math.abs(z) > HALF - 8) return true;
  if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < 34 + extra) return true;
  if (Math.hypot(x - CFG.HUT.x, z - CFG.HUT.z) < 13 + extra) return true;
  if (CFG.LAIR_SPOTS.some((s) => Math.hypot(x - s.x, z - s.z) < 13 + extra)) return true;
  if (roadDist(x, z) < 4.2 + extra) return true;
  if (inLake(x, z, 0.8)) return true;
  return false;
}

function buildVegetation(scene) {
  const rnd = mulberry32(12345);
  const pines = [], decTrunks = [], decCrowns = [], deads = [];
  const treeColliders = [];
  const autumn = [0xb8621e, 0xc79a2a, 0x93361b, 0x6f7a2c, 0xa8742a].map((h) => new THREE.Color(h));

  for (let i = 0; i < 29000; i++) {
    let x = (rnd() * 2 - 1) * (HALF - 10);
    let z = (rnd() * 2 - 1) * (HALF - 10);
    // ab Versuch 15000: nur noch der Hügelring am Kartenrand (bewaldete Hänge statt kahler Kuppen)
    const ring = i >= 15000;
    if (ring) {
      const e = 0.62 + rnd() * 0.36, side = Math.floor(rnd() * 4), t = (rnd() * 2 - 1) * (HALF - 10);
      const v = (side % 2 ? 1 : -1) * e * (HALF - 10);
      if (side < 2) { x = v; z = t; } else { x = t; z = v; }
    }
    if (excluded(x, z)) continue;
    const fd = ring ? 0.75 + 0.25 * forestDensity(x, z) : forestDensity(x, z);
    if (rnd() > fd * 0.92 + 0.05) continue;
    const y = heightAt(x, z);
    if (slopeAt(x, z) > (ring ? 1.25 : 0.95) || y > 118) continue;
    let tooClose = false;
    queryColliders(x, z, 3, (c) => {
      if (Math.hypot(c.x - x, c.z - z) < 3.0) tooClose = true;
    });
    if (tooClose) continue;
    const alt = smoothstep(55, 118, y);
    const s = (0.75 + rnd() * 0.8) * (1 - alt * 0.4);
    const ry = rnd() * Math.PI * 2;
    const r = rnd();
    if (r < 0.72 || alt > 0.4) {
      const v = 0.8 + rnd() * 0.4;
      pines.push({ x, y: y - 0.1, z, s, ry, color: new THREE.Color(v * (0.92 + rnd() * 0.14), v, v * (0.88 + rnd() * 0.15)) });
      treeColliders.push(addCollider({ x, z, r: 0.3 * s, h: 9.2 * s, canopy: 2.5 * s, y, kind: "pine" }));
    } else if (r < 0.93) {
      const col = autumn[Math.floor(rnd() * autumn.length)].clone().multiplyScalar(1.0 + rnd() * 0.4);
      decTrunks.push({ x, y: y - 0.1, z, s, ry, color: col });
      treeColliders.push(addCollider({ x, z, r: 0.3 * s, h: 7 * s, canopy: 2.4 * s, y, kind: "oak" }));
    } else {
      deads.push({ x, y: y - 0.1, z, s, ry, rz: (rnd() - 0.5) * 0.12 });
      treeColliders.push(addCollider({ x, z, r: 0.2 * s, h: 6.5 * s, canopy: 0, y, kind: "dead" }));
    }
  }

  const vc = new THREE.MeshLambertMaterial({ vertexColors: true });
  // Ferne Bäume: einfache Formen, an die Maße der Nah-Bäume angepasst
  const decTrunkGeo = paint(new THREE.CylinderGeometry(0.14, 0.28, 5.0, 6).translate(0, 2.5, 0), 0x3a2b20, 0.2);
  const crownGeo = jitter(new THREE.IcosahedronGeometry(1.9, 1), 0.6, 7);
  paint(crownGeo, 0xffffff, 0.35);
  crownGeo.scale(1.25, 1.0, 1.25).translate(0, 5.0, 0);
  const trees = buildTrees(scene, pines, decTrunks, {
    pineGeo: pineGeometry().scale(1.45, 1.36, 1.45),
    oakTrunkGeo: decTrunkGeo,
    oakCrownGeo: crownGeo,
    mat: vc,
  });
  buildChunked(scene, deadTreeGeometry(), vc, deads, { cast: true });

  // Felsen
  const rocks = [];
  for (let i = 0; i < 1400; i++) {
    const x = (rnd() * 2 - 1) * (HALF - 6);
    const z = (rnd() * 2 - 1) * (HALF - 6);
    if (excluded(x, z, 1)) continue;
    const sl = slopeAt(x, z);
    if (rnd() > 0.25 + sl * 0.8) continue;
    const y = heightAt(x, z);
    const s = 0.4 + rnd() * rnd() * 2.6 + sl * 0.8;
    rocks.push({ x, y: y - s * 0.25, z, s, sy: s * (0.6 + rnd() * 0.5), ry: rnd() * 6.28, color: new THREE.Color(1, 1, 1).multiplyScalar(0.8 + rnd() * 0.35) });
    if (s > 0.6) addCollider({ x, z, r: s * 0.85, h: s * 0.8, y, kind: "rock" });
  }
  buildChunked(scene, rockGeometry(1), ROCK_MAT(), rocks, { cast: true });

  // Umgestürzte Stämme
  const logs = [];
  const logGeo = paint(new THREE.CylinderGeometry(0.3, 0.36, 1, 7).rotateZ(Math.PI / 2), 0x3d3024, 0.3);
  for (let i = 0; i < 220; i++) {
    const x = (rnd() * 2 - 1) * (HALF - 20);
    const z = (rnd() * 2 - 1) * (HALF - 20);
    if (excluded(x, z, 3) || forestDensity(x, z) < 0.3) continue;
    const len = 3 + rnd() * 5;
    const ry = rnd() * Math.PI;
    const y = heightAt(x, z);
    logs.push({ x, y: y + 0.18, z, s: 1, sx: len, sy: 1, sz: 1, ry });
    const dx = Math.cos(ry), dz = -Math.sin(ry);
    for (let k = -1; k <= 1; k++) {
      addCollider({ x: x + dx * k * len * 0.35, z: z + dz * k * len * 0.35, r: 0.4, h: 0.7, kind: "log" });
    }
  }
  const logBark = barkTexture();
  logBark.repeat.set(3, 2);
  buildChunked(scene, logGeo, new THREE.MeshLambertMaterial({ map: logBark, color: 0xa09080 }), logs, { cast: true });

  // Büsche
  const bushes = [];
  const bushCols = [0x5f7a34, 0x6e7f3a, 0x8a6a2e, 0x7a8a40, 0x9a5a28].map((h) => new THREE.Color(h));
  for (let i = 0; i < 4500; i++) {
    const x = (rnd() * 2 - 1) * (HALF - 6);
    const z = (rnd() * 2 - 1) * (HALF - 6);
    if (excluded(x, z, -1)) continue;
    const y = heightAt(x, z);
    if (y > 60) continue;
    const s = 0.7 + rnd() * 0.9;
    const col = bushCols[Math.floor(rnd() * bushCols.length)].clone().multiplyScalar(0.8 + rnd() * 0.4);
    bushes.push({ x, y: y - 0.05, z, s, ry: rnd() * 6, color: col });
  }
  buildBushes(scene, bushes);

  // Gras: wird dynamisch um den Spieler erzeugt (vegetation.js -> Grass)
  return { treeColliders, trees, logs };
}

// ------------------------------------------------------------------
// Bauten
// ------------------------------------------------------------------
const lam = (color, extra = {}) => new THREE.MeshLambertMaterial({ color, ...extra });

// Gemeinsame texturierte Materialien (einmal erzeugt)
let _rockMat = null, _plank = null;
const ROCK_MAT = () =>
  (_rockMat ??= patchTriplanar(new THREE.MeshLambertMaterial({ vertexColors: true }), rockTex(), 0.32, 2.6, "rock"));
const WOOD_MAT = (color) =>
  patchTriplanar(new THREE.MeshLambertMaterial({ color }), (_plank ??= plankDetail()), 0.45, 1.2, "wood");

function box(w, h, d, mat, x = 0, y = 0, z = 0) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat);
  m.position.set(x, y, z);
  m.castShadow = true;
  m.receiveShadow = true;
  return m;
}

function cyl(rt, rb, h, mat, seg = 10) {
  const m = new THREE.Mesh(new THREE.CylinderGeometry(rt, rb, h, seg), mat);
  m.castShadow = true;
  m.receiveShadow = true;
  return m;
}

function placeGroup(scene, group, x, z, ry = 0, yOff = 0) {
  group.position.set(x, heightAt(x, z) + yOff, z);
  group.rotation.y = ry;
  scene.add(group);
  group.updateMatrixWorld(true);
  return group;
}

/** Kreis-Kollider entlang eines lokalen Rechtecks */
function rectColliders(group, w, d, r = 0.5, h = 3) {
  const step = r * 1.3;
  const v = new THREE.Vector3();
  for (let x = -w / 2 + r; x <= w / 2 - r + 0.01; x += step) {
    for (let z = -d / 2 + r; z <= d / 2 - r + 0.01; z += step) {
      v.set(x, 0, z).applyMatrix4(group.matrixWorld);
      addCollider({ x: v.x, z: v.z, r, h, kind: "building" });
    }
  }
}

function buildCamp(scene, world) {
  const C = CFG.CAMP;
  // Lagerfeuer
  const fire = new THREE.Group();
  const stoneMat = lam(0x55524c);
  for (let i = 0; i < 9; i++) {
    const a = (i / 9) * Math.PI * 2;
    const s = new THREE.Mesh(new THREE.DodecahedronGeometry(0.22, 0), stoneMat);
    s.position.set(Math.cos(a) * 0.75, 0.1, Math.sin(a) * 0.75);
    s.castShadow = true;
    fire.add(s);
  }
  const logMat = lam(0x2e2117);
  for (let i = 0; i < 4; i++) {
    const l = cyl(0.08, 0.1, 1.2, logMat, 6);
    l.rotation.z = 1.2;
    l.rotation.y = (i / 4) * Math.PI * 2;
    l.position.y = 0.3;
    fire.add(l);
  }
  const flameMat = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff8a2a).multiplyScalar(3), transparent: true, opacity: 0.85, blending: THREE.AdditiveBlending, depthWrite: false, fog: false });
  const flameMat2 = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xffd36a).multiplyScalar(3.5), transparent: true, opacity: 0.8, blending: THREE.AdditiveBlending, depthWrite: false, fog: false });
  const flames = [];
  for (let i = 0; i < 5; i++) {
    const f = new THREE.Mesh(new THREE.ConeGeometry(0.22 - i * 0.02, 0.9 - i * 0.08, 6), i % 2 ? flameMat2 : flameMat);
    f.position.set((Math.random() - 0.5) * 0.3, 0.55, (Math.random() - 0.5) * 0.3);
    fire.add(f);
    flames.push(f);
  }
  const fireLight = new THREE.PointLight(0xff8a3a, 30, 32, 1.8);
  fireLight.position.set(0, 1.1, 0);
  fire.add(fireLight);
  const fireHalo = makeHalo(0xff7a2a, 7, 1.4);
  fireHalo.position.y = 0.9;
  fire.add(fireHalo);
  placeGroup(scene, fire, C.x, C.z);
  addCollider({ x: C.x, z: C.z, r: 0.8, h: 0.6, kind: "fire" });

  // Funken
  const emberCount = 40;
  const emberGeo = new THREE.BufferGeometry();
  const emberPos = new Float32Array(emberCount * 3);
  const emberLife = new Float32Array(emberCount);
  for (let i = 0; i < emberCount; i++) emberLife[i] = Math.random();
  emberGeo.setAttribute("position", new THREE.BufferAttribute(emberPos, 3));
  const embers = new THREE.Points(emberGeo, new THREE.PointsMaterial({ color: new THREE.Color(0xffa040).multiplyScalar(4), size: 0.06, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, fog: false }));
  embers.position.copy(fire.position);
  embers.frustumCulled = false;
  scene.add(embers);

  // Forst-Bauwagen (begehbar): Funkstation, Kamera-Monitore, Pritsche
  const cab = buildCabin();
  const trailer = cab.group;
  const lanternHalo = makeHalo(0xffb860, 2.2, 1.3);
  lanternHalo.position.copy(cab.spots.outLamp).add(new THREE.Vector3(0, -0.35, -0.45));
  trailer.add(lanternHalo);
  const beaconHalo = makeHalo(0xff3020, 1.6, 1.2);
  beaconHalo.position.copy(cab.beacon.position).add(cab.spots.mast);
  trailer.add(beaconHalo);
  placeGroup(scene, trailer, C.x + 10, C.z - 3, -0.35);
  world.cabin = cab;
  cab.floorY = trailer.position.y + CABIN.FY;
  /** Steht man im Bauwagen? */
  world.inCabin = (x, z) => floorAt(x, z) >= cab.floorY - 0.01;
  /** Weltposition knapp vor der Treppe (für die Kreatur) */
  cab.doorOutside = new THREE.Vector3((CABIN.door.x0 + CABIN.door.x1) / 2, 0, CABIN.W / 2 + 1.4).applyMatrix4(trailer.matrixWorld);
  {
    // Wände als Segmente (Tür bleibt offen), Böden für Wagen und Treppe
    const K = CABIN, hl = K.L / 2, hw = K.W / 2, wt = K.T / 2;
    const P = (x, z) => new THREE.Vector3(x, 0, z).applyMatrix4(trailer.matrixWorld);
    const y0 = trailer.position.y, y1 = y0 + K.EAVE + K.RISE;
    const seg = (ax, az, bx, bz, t = wt) => { const a = P(ax, az), b = P(bx, bz); addWall(a.x, a.z, b.x, b.z, y0, y1, t); };
    seg(-hl, hw - wt, K.door.x0, hw - wt);
    seg(K.door.x1, hw - wt, hl, hw - wt);
    seg(-hl, -hw + wt, hl, -hw + wt);
    seg(hl - wt, -hw, hl - wt, hw);
    seg(-hl + wt, -hw, -hl + wt, hw);
    // Einrichtung: Pritsche, Schreibtisch, Ofen, Holzkiste
    const b = cab.bed, d = cab.desk;
    seg(b.x0, b.z1, b.x1, b.z1, 0.04); seg(b.x1, b.z0, b.x1, b.z1, 0.04);
    seg(d.x0, d.z1, d.x1, d.z1, 0.04); seg(d.x0, d.z0, d.x0, d.z1, 0.04); seg(d.x1, d.z0, d.x1, d.z1, 0.04);
    seg(hl - 0.8, -0.5, hl, -0.5, 0.05); seg(hl - 0.8, -1.0, hl - 0.8, -0.5, 0.05);
    seg(hl - 0.8, 0.35, hl, 0.35, 0.05); seg(hl - 0.8, 0.35, hl - 0.8, 0.75, 0.05); seg(hl - 0.8, 0.75, hl, 0.75, 0.05);
    // Tür (aufgeklappt) und Unterboden außen: nicht unter den Wagen kriechen
    const dp = P(K.door.x0 - 0.35, hw + 0.25);
    addCollider({ x: dp.x, z: dp.z, r: 0.3, h: 2, kind: "building" });
    addFloor(trailer, -hl, hl, -hw, hw, K.FY);
    addFloor(trailer, K.door.x0 - 0.05, K.door.x1 + 0.05, hw, hw + 0.32, 0.34);
    addFloor(trailer, K.door.x0 - 0.05, K.door.x1 + 0.05, hw + 0.32, hw + 0.64, 0.17);
    // Mast
    const mp = P(cab.spots.mast.x, cab.spots.mast.z);
    addCollider({ x: mp.x, z: mp.z, r: 0.25, h: 9, kind: "pole" });
  }

  // Laternenmast mit Lampe (warmer Lichtkegel im Nebel)
  const post = new THREE.Group();
  const pole = cyl(0.09, 0.12, 5.2, lam(0x3a2c20), 8);
  pole.position.y = 2.6;
  post.add(pole);
  const arm = box(1.3, 0.08, 0.08, lam(0x2a2a2a), 0.6, 5.0, 0);
  post.add(arm);
  const shade = new THREE.Mesh(new THREE.ConeGeometry(0.38, 0.22, 14, 1, true), lam(0x2d2f2a, { side: THREE.DoubleSide }));
  shade.position.set(1.2, 4.88, 0);
  post.add(shade);
  const bulb = new THREE.Mesh(new THREE.SphereGeometry(0.08, 8, 6), new THREE.MeshBasicMaterial({ color: new THREE.Color(0xffc070).multiplyScalar(6) }));
  bulb.position.set(1.2, 4.76, 0);
  post.add(bulb);
  const postHalo = makeHalo(0xffa850, 3.2, 1.4);
  postHalo.position.set(1.2, 4.7, 0);
  post.add(postHalo);
  const postLight = new THREE.SpotLight(0xffb060, 0, 26, 1.0, 0.6, 1.5);
  postLight.position.set(1.2, 4.7, 0);
  postLight.target.position.set(1.2, 0, 0);
  post.add(postLight, postLight.target);
  placeGroup(scene, post, C.x - 1, C.z - 6, 0.6);
  addCollider({ x: post.position.x, z: post.position.z, r: 0.2, h: 5, kind: "pole" });

  // Ausrüstungskiste
  const crate = buildCrate();
  placeGroup(scene, crate, C.x + 4, C.z + 5, 0.4);
  addCollider({ x: crate.position.x, z: crate.position.z, r: 0.7, h: 0.8, kind: "crate" });

  // Zelt
  const tg = new THREE.Group();
  tg.add(buildTent());
  placeGroup(scene, tg, C.x - 8, C.z + 4, 0.3);
  addCollider({ x: tg.position.x, z: tg.position.z, r: 1.4, h: 2, kind: "tent" });

  // Pickup
  const truck = buildPickup();
  placeGroup(scene, truck, C.x - 5, C.z - 10, 1.9);
  rectColliders(truck, 4.8, 1.9, 0.6, 2);

  // Sitzstämme + Holzstapel
  for (const [dx, dz, ry] of [[2.3, 0.3, 1.5], [-2.2, -0.6, 1.4], [0.2, -2.4, 0.1]]) {
    const g = new THREE.Group();
    const l = cyl(0.25, 0.25, 1.8, logMat, 8);
    l.rotation.z = Math.PI / 2;
    l.position.y = 0.25;
    g.add(l);
    placeGroup(scene, g, C.x + dx, C.z + dz, ry);
  }
  const pile = new THREE.Group();
  for (let i = 0; i < 9; i++) {
    const l = cyl(0.13, 0.13, 1.4, logMat, 6);
    l.rotation.z = Math.PI / 2;
    l.position.set(0, 0.15 + Math.floor(i / 3) * 0.25, (i % 3) * 0.27 - 0.27);
    pile.add(l);
  }
  placeGroup(scene, pile, C.x + 6.5, C.z + 1.5, 0.7);

  world.interactables.push({
    id: "crate",
    pos: crate.position.clone().setY(crate.position.y + 0.6),
    label: () => G.progress?.crateLabel() ?? (G.crateReadyDay <= G.day ? "Ausrüstung auffüllen" : "Kiste leer (morgen wieder)"),
    use: () => G.items.restock(),
  });
  // Im Bauwagen: Pritsche (ausruhen), Funkstation (Beweise melden), Monitore (Wildkameras)
  const W = (v) => v.clone().applyMatrix4(trailer.matrixWorld);
  world.interactables.push({
    id: "trailer",
    pos: W(cab.spots.bed),
    label: () => {
      const t = G.time % 24;
      return t >= 6 && t < 18.5 ? "Auf der Pritsche ausruhen (bis 19:00)" : "Pritsche (nachts kein Schlaf)";
    },
    use: () => G.items.rest(),
  });
  world.interactables.push({ id: "radio", pos: W(cab.spots.radio), label: () => G.progress?.radioLabel() ?? "Funkgerät", use: () => G.progress?.openRadio() });
  world.interactables.push({ id: "monitor", pos: W(cab.spots.monitor), label: () => "Kamera-Monitore (Wildkameras groß ansehen)", use: () => G.monitor?.open() });

  return {
    update(dt, t) {
      // Feuer brennt herunter (G.camp.fuel 0..100) -> kleiner, dunkler, aus
      const fk = G.camp ? (G.camp.fuel > 0 ? 0.35 + 0.65 * Math.min(1, G.camp.fuel / 60) : 0) : 1;
      const fl = (26 + Math.sin(t * 11) * 4 + Math.sin(t * 23.7) * 3 + Math.random() * 3) * fk;
      fireLight.intensity = fl;
      flames.forEach((f, i) => {
        const s = (0.8 + Math.sin(t * (9 + i * 2.3) + i) * 0.2 + Math.random() * 0.1) * (0.4 + 0.6 * fk);
        f.visible = fk > 0;
        f.scale.set(1, s, 1);
        f.position.y = 0.3 + s * 0.35;
      });
      embers.visible = fk > 0;
      fireHalo.visible = fk > 0;
      for (let i = 0; i < emberCount; i++) {
        emberLife[i] += dt * (0.4 + (i % 5) * 0.1);
        if (emberLife[i] > 1) {
          emberLife[i] = 0;
          emberPos[i * 3] = (Math.random() - 0.5) * 0.4;
          emberPos[i * 3 + 2] = (Math.random() - 0.5) * 0.4;
        }
        emberPos[i * 3 + 1] = 0.4 + emberLife[i] * 3.5;
        emberPos[i * 3] += Math.sin(t * 2 + i) * dt * 0.3;
      }
      emberGeo.attributes.position.needsUpdate = true;
      // Lampen und Fenster brauchen Strom vom Generator
      const pw = G.camp ? (G.camp.power() ? 1 : 0) : 1;
      const nf = nightFactor() * pw;
      // Bauwagen: Raumlicht, warm leuchtende Fenster, Monitore, Funk-Leuchten, Mast-Blinklicht
      const dim = 0.35 + 0.65 * nightFactor(); // tagsüber reicht weniger Lampenlicht
      cab.roomLight.intensity = pw * 6 * dim;
      cab.glassMat.emissiveIntensity = nf * 0.5;
      cab.bulbMat.color.setRGB(3, 2.55, 1.9).multiplyScalar(pw);
      cab.lampBulbMat.color.setRGB(4, 3.3, 2.2).multiplyScalar(0.2 + 0.8 * nf);
      cab.screenMat.color.setScalar(pw ? 1.5 : 0.05);
      cab.dispMat.color.setRGB(2.2, 1.3, 0.25).multiplyScalar(pw);
      cab.ledGreen.visible = pw > 0;
      cab.ledRed.visible = pw > 0 && (G.progress?.unreported() > 0 || G.progress?.crate?.length > 0) && Math.sin(t * 6) > 0;
      const blink = Math.sin(t * 2.4) > 0.75;
      cab.beacon.visible = blink;
      beaconHalo.visible = blink && nightFactor() > 0.2;
      postLight.intensity = nf * 35;
      postHalo.visible = lanternHalo.visible = nf > 0.15;
      postHalo.material.opacity = lanternHalo.material.opacity = nf;
      fireHalo.scale.setScalar((6 + Math.sin(t * 9) * 0.4 + nightFactor() * 2) * (0.5 + 0.5 * fk));
    },
  };
}

function buildHut(scene, world) {
  // Blockhütte des Försters: gestapelte Rundstämme mit überstehenden Ecken (zu EINEM Mesh zusammengefasst),
  // Fenster mit Läden, offene Tür, Veranda mit Bank, Satteldach, Schornstein, Holzstapel. Tür vorne (+z).
  const H = CFG.HUT;
  const hut = new THREE.Group();
  const W = 6, D = 5, Hh = 2.8;
  const logMat = WOOD_MAT(0x7a5c3e), dark = WOOD_MAT(0x3a2c20), plankM = WOOD_MAT(0x5e4a36);
  const roofMat = lam(0x3a3530), stone = lam(0x6a6660), glass = lam(0x141a1e, { emissive: 0x0a0d0e });
  const R = 0.15, STEP = 0.28, rows = Math.round(Hh / STEP);
  const logs = [];
  const addLog = (len, x, y, z, alongX) => {
    const g = new THREE.CylinderGeometry(R, R, len, 9, 1);
    g.rotateZ(Math.PI / 2); // entlang x
    if (!alongX) g.rotateY(Math.PI / 2);
    g.translate(x, y, z);
    logs.push(g);
  };
  /** eine Wand aus Stämmen; gaps = [[von, bis, yUnten, yOben], …] entlang der Wand */
  const logWall = (alongX, fixed, len, gaps, row0) => {
    for (let r = 0; r < rows; r++) {
      const y = R + r * STEP;
      // Ecken: jede zweite Reihe steht über (Blockbau-Verkämmung)
      const over = (r + row0) % 2 === 0 ? 0.32 : 0.12;
      let segs = [[-len / 2 - over, len / 2 + over]];
      for (const [a, b, y0, y1] of gaps) {
        if (y + R < y0 || y - R > y1) continue;
        segs = segs.flatMap(([s, e]) => (b <= s || a >= e ? [[s, e]] : [[s, a], [b, e]].filter(([p, q]) => q - p > 0.05)));
      }
      for (const [s, e] of segs) {
        const m = (s + e) / 2;
        if (alongX) addLog(e - s, m, y, fixed, true);
        else addLog(e - s, fixed, y, m, false);
      }
    }
  };
  const door = [-0.7, 0.7, 0, 2.05];
  const winSide = [-0.6, 0.6, 1.0, 1.75];
  logWall(true, D / 2, W, [door, [1.6, 2.5, 1.0, 1.75]], 0); // vorne: Tür + Fenster
  logWall(true, -D / 2, W, [[-1.8, -0.8, 1.0, 1.75]], 0); // hinten
  logWall(false, -W / 2, D, [winSide], 1); // links
  logWall(false, W / 2, D, [winSide], 1); // rechts
  const logMesh = new THREE.Mesh(mergeGeometries(logs), logMat);
  logMesh.castShadow = logMesh.receiveShadow = true;
  hut.add(logMesh);
  // Steinsockel
  hut.add(box(W + 0.5, 0.25, D + 0.5, stone, 0, -0.05, 0));
  // Giebel (Bretter) + Satteldach mit Firstbalken
  const pitch = 0.5, rise = Math.tan(pitch) * (D / 2 + 0.2);
  const gable = new THREE.Shape([new THREE.Vector2(-D / 2 - 0.15, 0), new THREE.Vector2(D / 2 + 0.15, 0), new THREE.Vector2(0, rise)]);
  const gGeo = new THREE.ExtrudeGeometry(gable, { depth: 0.12, bevelEnabled: false });
  for (const x of [-W / 2 - 0.06, W / 2 - 0.06]) {
    const gm = new THREE.Mesh(gGeo, plankM);
    gm.rotation.y = Math.PI / 2;
    gm.position.set(x, Hh, 0);
    gm.castShadow = gm.receiveShadow = true;
    hut.add(gm);
  }
  const roofLen = (D / 2 + 0.9) / Math.cos(pitch);
  for (const s of [-1, 1]) {
    const r = box(W + 1.2, 0.14, roofLen, roofMat, 0, Hh + rise / 2 + 0.12, s * (D / 4 + 0.35));
    r.rotation.x = s * pitch;
    hut.add(r);
    // Schindelkanten (Querlatten)
    for (let i = 0; i < 6; i++) {
      const k = (i + 0.5) / 6;
      const lat = box(W + 1.2, 0.04, 0.05, dark, 0, Hh + rise * (1 - k) + 0.21, s * k * (D / 2 + 0.85));
      lat.rotation.x = s * pitch;
      hut.add(lat);
    }
  }
  hut.add(box(W + 1.3, 0.14, 0.18, dark, 0, Hh + rise + 0.2, 0)); // First
  // Schornstein (Stein) hinten rechts
  hut.add(box(0.7, 2.6, 0.7, stone, W / 2 - 1.0, Hh + 0.8, -D / 2 + 1.0));
  hut.add(box(0.85, 0.12, 0.85, stone, W / 2 - 1.0, Hh + 2.15, -D / 2 + 1.0));
  // Fenster: Rahmen, dunkles Glas, Läden
  const win = (x, z, rotY, w = 0.9) => {
    const f = new THREE.Group();
    f.add(box(w + 0.16, 0.1, 0.22, dark, 0, 0.42, 0), box(w + 0.16, 0.1, 0.26, dark, 0, -0.42, 0.02));
    f.add(box(0.08, 0.8, 0.22, dark, -w / 2 - 0.04, 0, 0), box(0.08, 0.8, 0.22, dark, w / 2 + 0.04, 0, 0));
    f.add(box(w, 0.75, 0.03, glass, 0, 0, -0.05));
    f.add(box(0.04, 0.75, 0.05, dark, 0, 0, -0.03));
    const sh = (s) => { const b = box(w / 2, 0.8, 0.04, plankM, s * (w / 2 + w / 4 + 0.12), 0, 0.16); b.rotation.y = s * 0.25; f.add(b); };
    sh(-1); sh(1);
    f.position.set(x, 1.38, z);
    f.rotation.y = rotY;
    hut.add(f);
  };
  win(2.05, D / 2 + 0.05, 0);
  win(-1.3, -D / 2 - 0.05, Math.PI);
  win(-W / 2 - 0.05, 0, -Math.PI / 2, 1.1);
  win(W / 2 + 0.05, 0, Math.PI / 2, 1.1);
  // Tür (halb offen) + Rahmen
  hut.add(box(0.12, 2.1, 0.32, dark, -0.76, 1.05, D / 2), box(0.12, 2.1, 0.32, dark, 0.76, 1.05, D / 2), box(1.64, 0.14, 0.32, dark, 0, 2.12, D / 2));
  const doorPivot = new THREE.Group();
  doorPivot.position.set(-0.7, 0, D / 2 + 0.1);
  const dp = box(1.38, 2.0, 0.06, plankM, 0.69, 1.0, 0);
  doorPivot.add(dp, box(0.05, 0.12, 0.08, lam(0x2a2a2a), 1.2, 1.0, 0.05));
  doorPivot.rotation.y = -1.25;
  hut.add(doorPivot);
  // Veranda: Bretterboden, zwei Pfosten, Bank, Laterne (aus), Hackklotz mit Axt
  hut.add(box(W + 0.4, 0.1, 1.5, plankM, 0, 0.05, D / 2 + 0.95));
  for (const x of [-W / 2, W / 2]) { const p = cyl(0.08, 0.09, Hh + 0.2, logMat, 8); p.position.set(x, (Hh + 0.2) / 2, D / 2 + 1.55); hut.add(p); }
  hut.add(box(1.4, 0.08, 0.35, plankM, -1.9, 0.48, D / 2 + 0.55));
  for (const x of [-2.45, -1.35]) hut.add(box(0.08, 0.44, 0.3, dark, x, 0.24, D / 2 + 0.55));
  hut.add(box(0.14, 0.24, 0.14, lam(0x2e2e2a), 1.05, 2.0, D / 2 + 0.2));
  const stump = cyl(0.3, 0.34, 0.55, logMat, 10);
  stump.position.set(2.6, 0.28, D / 2 + 2.3);
  hut.add(stump);
  const axe = box(0.04, 0.7, 0.04, lam(0x6a4a2a), 2.6, 0.8, D / 2 + 2.3);
  axe.rotation.z = 0.5;
  hut.add(axe, box(0.18, 0.1, 0.03, lam(0x707070), 2.48, 0.62, D / 2 + 2.3));
  // Holzstapel an der linken Wand
  for (let i = 0; i < 12; i++) {
    const l = cyl(0.11, 0.11, 0.9, logMat, 7);
    l.rotation.x = Math.PI / 2;
    l.position.set(-W / 2 - 0.35 - (i % 2) * 0.05, 0.12 + Math.floor(i / 4) * 0.21, -1.4 + (i % 4) * 0.23);
    hut.add(l);
  }
  // Innen: Dielenboden, Tisch mit Notizbuch + Munition, umgekippter Stuhl, Bett, Regal
  hut.add(box(W - 0.3, 0.05, D - 0.3, dark, 0, 0.1, 0));
  hut.add(box(1.6, 0.08, 0.9, plankM, 1.4, 0.85, -1.5));
  for (const [x, z] of [[0.75, -1.1], [2.05, -1.1], [0.75, -1.9], [2.05, -1.9]]) hut.add(box(0.08, 0.8, 0.08, dark, x, 0.45, z));
  const note = box(0.32, 0.03, 0.24, lam(0xd8d0b8), 1.2, 0.9, -1.4);
  hut.add(note);
  const ammo = box(0.35, 0.2, 0.22, lam(0x5b6b3a), 1.8, 0.99, -1.6);
  hut.add(ammo);
  const chair = box(0.5, 0.08, 0.5, plankM, -0.4, 0.3, -0.6);
  chair.rotation.z = 1.3;
  hut.add(chair);
  hut.add(box(0.9, 0.35, 2.0, dark, -2.35, 0.3, -1.2), box(0.85, 0.12, 1.9, lam(0x5a5040), -2.35, 0.52, -1.2), box(0.8, 0.05, 1.0, lam(0x6a2a20), -2.35, 0.6, -0.9));
  for (const y of [1.2, 1.7]) hut.add(box(1.2, 0.04, 0.3, plankM, 0.3, y, -D / 2 + 0.35));
  for (let i = 0; i < 5; i++) { const j = cyl(0.05, 0.05, 0.16, lam([0x8a6a3a, 0x4a5a3a, 0x6a3a2a][i % 3]), 7); j.position.set(-0.1 + i * 0.2, 1.3, -D / 2 + 0.35); hut.add(j); }
  placeGroup(scene, hut, H.x, H.z, 0);
  CLEARINGS.push({ x: H.x, z: H.z, r: 3.6 }, { x: H.x, z: H.z + 3.2, r: 2.2 }); // kein Gras durch Dielen und Veranda

  // Wände als Segmente (Tür bleibt offen)
  const P = (x, z) => new THREE.Vector3(x, 0, z).applyMatrix4(hut.matrixWorld);
  const y0 = hut.position.y, y1 = y0 + Hh + rise;
  const seg = (ax, az, bx, bz) => { const a = P(ax, az), b = P(bx, bz); addWall(a.x, a.z, b.x, b.z, y0, y1, 0.17); };
  seg(-W / 2, -D / 2, W / 2, -D / 2);
  seg(-W / 2, -D / 2, -W / 2, D / 2);
  seg(W / 2, -D / 2, W / 2, D / 2);
  seg(-W / 2, D / 2, -0.75, D / 2);
  seg(0.75, D / 2, W / 2, D / 2);
  for (const x of [-W / 2, W / 2]) { const p = P(x, D / 2 + 1.55); addCollider({ x: p.x, z: p.z, r: 0.12, h: Hh, kind: "pole" }); }
  const sp = P(2.6, D / 2 + 2.3);
  addCollider({ x: sp.x, z: sp.z, r: 0.35, h: 0.6, kind: "stump" });

  const notePos = new THREE.Vector3(1.2, 0.9, -1.4).applyMatrix4(hut.matrixWorld);
  const ammoPos = new THREE.Vector3(1.8, 1.0, -1.6).applyMatrix4(hut.matrixWorld);
  world.interactables.push({
    id: "note",
    pos: notePos,
    label: () => "Notizbuch des Försters lesen",
    use: () => G.hud.showNote(),
  });
  // Zustand in G (wird gespeichert): sonst liegt die Munition nach dem Laden wieder da
  world.hutAmmo = ammo;
  world.interactables.push({
    id: "ammo",
    pos: ammoPos,
    label: () => (G.hutAmmoTaken ? "Leere Munitionsschachtel" : "Munition nehmen (+10)"),
    use: () => {
      if (G.hutAmmoTaken) return;
      G.hutAmmoTaken = true;
      ammo.visible = false;
      G.items.addAmmo(10);
    },
  });
}

function buildLair(scene, world) {
  const Lr = CFG.LAIR;
  const colliders = [];
  const toCenter = Math.atan2(-Lr.x, -Lr.z); // Öffnung zeigt Richtung Kartenmitte
  const rockMat = ROCK_MAT();
  const geos = [rockGeometry(11), rockGeometry(12), rockGeometry(13)];
  const group = new THREE.Group();
  const y0 = heightAt(Lr.x, Lr.z);
  const n = 11;
  for (let i = 0; i < n; i++) {
    const a = toCenter + Math.PI * 0.28 + (i / (n - 1)) * Math.PI * 1.44;
    const r = 6.5;
    const x = Lr.x + Math.sin(a) * r, z = Lr.z + Math.cos(a) * r;
    const s = 2.4 + hash3(i, 1, 2) * 1.4;
    const m = new THREE.Mesh(geos[i % 3], rockMat);
    m.position.set(x, heightAt(x, z) + s * 0.35, z);
    m.scale.set(s, s * 1.3, s);
    m.rotation.y = i;
    m.castShadow = m.receiveShadow = true;
    group.add(m);
    colliders.push(addCollider({ x, z, r: s * 0.85, h: s * 1.4, kind: "rock" }));
  }
  const roof = new THREE.Mesh(geos[0], rockMat);
  roof.position.set(Lr.x, y0 + 5.2, Lr.z);
  roof.scale.set(7.5, 1.6, 7.5);
  roof.castShadow = roof.receiveShadow = true;
  group.add(roof);
  // dunkler Boden + Nest + Knochen
  const floorDisc = new THREE.Mesh(new THREE.CircleGeometry(5.5, 24).rotateX(-Math.PI / 2), lam(0x14110c));
  floorDisc.position.set(Lr.x, y0 + 0.04, Lr.z);
  floorDisc.receiveShadow = true;
  group.add(floorDisc);
  const twig = lam(0x3a2c1e);
  for (let i = 0; i < 40; i++) {
    const a = (i / 40) * Math.PI * 2;
    const st = cyl(0.03, 0.04, 1.6, twig, 4);
    st.position.set(Lr.x + Math.cos(a) * 1.6, y0 + 0.2, Lr.z + Math.sin(a) * 1.6);
    st.rotation.set(Math.PI / 2, 0, a + 0.4);
    group.add(st);
  }
  const bone = lam(0xd9d2bf);
  for (let i = 0; i < 14; i++) {
    const b = cyl(0.04, 0.05, 0.5 + Math.random() * 0.5, bone, 5);
    const a = Math.random() * Math.PI * 2, r = 2 + Math.random() * 3;
    b.position.set(Lr.x + Math.cos(a) * r, y0 + 0.05, Lr.z + Math.sin(a) * r);
    b.rotation.set(Math.PI / 2, 0, Math.random() * 6);
    group.add(b);
  }
  const skull = new THREE.Mesh(new THREE.SphereGeometry(0.16, 8, 6), bone);
  skull.scale.set(1, 0.8, 1.4);
  skull.position.set(Lr.x + 2.5, y0 + 0.12, Lr.z - 1);
  group.add(skull);
  scene.add(group);
  return { entrance: { x: Lr.x + Math.sin(toCenter) * 9, z: Lr.z + Math.cos(toCenter) * 9 }, group, colliders };
}

// ------------------------------------------------------------------
// Karte (2D)
// ------------------------------------------------------------------
function buildMapImage() {
  const S = 512;
  const c = document.createElement("canvas");
  c.width = c.height = S;
  const ctx = c.getContext("2d");
  const img = ctx.createImageData(S, S);
  for (let py = 0; py < S; py++) {
    for (let px = 0; px < S; px++) {
      const x = (px / S) * CFG.SIZE - HALF, z = (py / S) * CFG.SIZE - HALF;
      const h = heightAt(x, z);
      const shade = clamp(1 + (heightAt(x - 2, z - 2) - h) * 0.25, 0.6, 1.35);
      let r, g, b;
      if (inLake(x, z)) { r = 40; g = 62; b = 74; }
      else {
        const fd = forestDensity(x, z);
        r = 150 - fd * 55; g = 150 - fd * 35; b = 110 - fd * 40;
        if (h > 55) { r = g = b = 150 + (h - 55); }
        const dr = roadDist(x, z);
        if (dr < 2.5) { r = 170; g = 140; b = 100; }
      }
      const contour = Math.abs(((h / 8) % 1 + 1) % 1) < 0.07 ? 0.82 : 1;
      const i = (py * S + px) * 4;
      img.data[i] = clamp(r * shade * contour, 0, 255);
      img.data[i + 1] = clamp(g * shade * contour, 0, 255);
      img.data[i + 2] = clamp(b * shade * contour, 0, 255);
      img.data[i + 3] = 255;
    }
  }
  ctx.putImageData(img, 0, 0);
  return c;
}

export function worldToMap(x, z, size) {
  return [((x + HALF) / CFG.SIZE) * size, ((z + HALF) / CFG.SIZE) * size];
}

// ------------------------------------------------------------------
export function buildWorld(scene) {
  const world = { interactables: [] };
  world.terrain = buildTerrain(scene);
  const veg = buildVegetation(scene);
  world.treeColliders = veg.treeColliders;
  world.trees = veg.trees;
  world.logs = veg.logs; // umgestürzte Stämme: dort gibt es Feuerholz (camp.js)
  world.grass = new Grass(scene);
  world.camp = buildCamp(scene, world);
  buildHut(scene, world);
  world.lair = buildLair(scene, world);
  /** Höhle an Platz i (CFG.LAIR_SPOTS) aufbauen – je Welt verschieden. world.lair bleibt dasselbe Objekt. */
  world.setLair = (i) => {
    i = ((i % CFG.LAIR_SPOTS.length) + CFG.LAIR_SPOTS.length) % CFG.LAIR_SPOTS.length;
    if (CFG.LAIR.index === i && world.lair.group) return;
    scene.remove(world.lair.group);
    for (const c of world.lair.colliders) removeCollider(c);
    Object.assign(CFG.LAIR, CFG.LAIR_SPOTS[i], { index: i });
    const nl = buildLair(scene, world);
    world.lair.entrance = nl.entrance;
    world.lair.group = nl.group;
    world.lair.colliders = nl.colliders;
  };
  world.mapImage = buildMapImage();
  world.road = ROAD;
  world.quality = { treeNear: 110 };
  world.leaves = new FallingLeaves(scene);
  world.update = (dt, t, camPos) => {
    world.leaves.update(dt, camPos, G.sky ? G.sky.day : 1);
    world.camp.update(dt, t);
    world.terrain.water.update(t);
    world.trees.update(camPos, world.quality.treeNear);
    world.grass.update(camPos);
  };
  return world;
}
