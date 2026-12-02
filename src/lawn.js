// Dichter Grasteppich um den Spieler: kurze Halme (Büschel aus 10 Halmen) in kleinen Zellen,
// die beim Laufen recycelt werden. Wind und Ausblenden laufen im Shader (patchFoliage).
// Ergänzt die hohen Büschel aus vegetation.js (Grass) – der Boden wirkt damit nicht mehr kahl.
// Dichte und Reichweite je Grafikstufe (QUALITY.lawn in render/post.js): [Zellradius, Büschel je Zelle].
import * as THREE from "three";
import { CFG } from "./state.js";
import { heightAt, forestDensity, roadDist, slopeAt } from "./terrain.js";
import { patchFoliage } from "./render/atmo.js";
import { mulberry32, smoothstep } from "./util.js";
import { floorAt, inClearing } from "./world.js"; // zirkulär, aber erst zur Laufzeit benutzt

const CELL = 8; // Meter
const FILLS_PER_FRAME = 3; // neue Zellen je Bild (verteilt die Arbeit beim Laufen)
const _m = new THREE.Matrix4(), _p = new THREE.Vector3(), _q = new THREE.Quaternion(), _s = new THREE.Vector3();
const UP = new THREE.Vector3(0, 1, 0);

/** Büschel aus 10 kurzen, leicht gebogenen Halmen (je 3 Dreiecke), unten dunkel, oben hell */
function clumpGeometry() {
  const pos = [], nrm = [], col = [], idx = [];
  const rnd = mulberry32(911);
  for (let b = 0; b < 10; b++) {
    const a = rnd() * Math.PI * 2, r = Math.sqrt(rnd()) * 0.32;
    const x = Math.cos(a) * r, z = Math.sin(a) * r;
    const w = 0.012 + rnd() * 0.01, h = 0.2 + rnd() * 0.24;
    const fa = rnd() * Math.PI * 2; // Blattfläche zeigt in zufällige Richtung
    const px = Math.cos(fa) * w, pz = Math.sin(fa) * w;
    const la = rnd() * Math.PI * 2, lean = 0.04 + rnd() * 0.14;
    const lx = Math.cos(la) * lean, lz = Math.sin(la) * lean;
    const i0 = pos.length / 3;
    pos.push(x - px, 0, z - pz, x + px, 0, z + pz);
    pos.push(x - px * 0.65 + lx * 0.3, h * 0.55, z - pz * 0.65 + lz * 0.3, x + px * 0.65 + lx * 0.3, h * 0.55, z + pz * 0.65 + lz * 0.3);
    pos.push(x + lx, h, z + lz);
    for (let k = 0; k < 5; k++) nrm.push(0, 1, 0);
    const t = 0.9 + rnd() * 0.2;
    col.push(0.32, 0.32, 0.32, 0.32, 0.32, 0.32, 0.72 * t, 0.72 * t, 0.72 * t, 0.72 * t, 0.72 * t, 0.72 * t, 1.05 * t, 1.05 * t, 1.05 * t);
    idx.push(i0, i0 + 1, i0 + 2, i0 + 1, i0 + 3, i0 + 2, i0 + 2, i0 + 3, i0 + 4);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute("normal", new THREE.Float32BufferAttribute(nrm, 3));
  g.setAttribute("color", new THREE.Float32BufferAttribute(col, 3));
  g.setIndex(idx);
  g.computeBoundingSphere();
  return g;
}

export class Lawn {
  constructor(scene) {
    this.scene = scene;
    this.geo = clumpGeometry();
    this.slots = [];
    this.map = new Map();
    this.radius = 0;
    this.per = 0;
    this.queue = [];
  }

  /** R = Zellradius (0 = aus), per = Büschel je Zelle (8×8 m) */
  setQuality(R, per) {
    if (R === this.radius && per === this.per) return;
    for (const s of this.slots) { this.scene.remove(s.mesh); s.mesh.dispose(); }
    this.slots = [];
    this.radius = R;
    this.per = per;
    this.center = null;
    if (!R) return;
    const fadeFar = (R + 0.5) * CELL - 1.5, fadeNear = fadeFar - 9;
    this.mat?.dispose();
    this.mat = patchFoliage(new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide }),
      { wind: 0.3, windStart: 0.0, flutter: 0.06, translucency: 0.7, fade: [fadeNear, fadeFar] });
    for (let i = 0; i < (2 * R + 1) ** 2; i++) {
      const mesh = new THREE.InstancedMesh(this.geo, this.mat, per);
      mesh.receiveShadow = true;
      mesh.castShadow = false;
      mesh.layers.set(1); // nicht im Seespiegel
      mesh.visible = false;
      mesh.count = 0;
      this.scene.add(mesh);
      this.slots.push({ mesh, key: null });
    }
  }

  refresh() {
    this.center = null;
    for (const s of this.slots) { s.key = null; s.mesh.visible = false; }
  }

  fill(slot, ci, cj) {
    const rnd = mulberry32(((ci * 92837111) ^ (cj * 689287499)) >>> 0);
    const col = new THREE.Color();
    // nah an der Bodenfarbe (world.js buildTerrain), damit das Ausblenden in der Ferne nicht auffällt
    const green = new THREE.Color(0x5f6c30), olive = new THREE.Color(0x7d7838), straw = new THREE.Color(0xa38f4c), moss = new THREE.Color(0x56632c);
    const mesh = slot.mesh;
    let n = 0;
    for (let k = 0; k < this.per; k++) {
      const x = (ci + rnd()) * CELL, z = (cj + rnd()) * CELL;
      const r1 = rnd(), r2 = rnd(), r3 = rnd();
      if (Math.abs(x) > CFG.SIZE / 2 - 4 || Math.abs(z) > CFG.SIZE / 2 - 4) continue;
      const y = heightAt(x, z);
      if (y < CFG.WATER + 0.15) continue;
      const fd = forestDensity(x, z);
      // im dichten Wald nur noch vereinzelt (dort liegt Laub), auf Wiesen fast überall
      if (r1 > 1.05 - fd * 0.6) continue;
      const rd = roadDist(x, z);
      if (rd < 1.6 + r2 * 1.2) continue; // Fahrspur kahl, Rand ausgefranst
      const dc = Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z);
      if (dc < 7 + r2 * 6) continue;
      if (dc < 20 && floorAt(x, z) > -1e9) continue;
      if (y > 60 || slopeAt(x, z) > 0.75) continue;
      if (inClearing(x, z)) continue;
      const open = 1 - fd;
      col.copy(moss).lerp(r2 < 0.55 ? green : olive, smoothstep(0.2, 0.7, open)).lerp(straw, open * r3 * 0.55);
      col.multiplyScalar(0.8 + rnd() * 0.35);
      _p.set(x, y - 0.02, z);
      _q.setFromAxisAngle(UP, r3 * 6.28);
      const s = 0.85 + r2 * 0.4, hs = (0.75 + r3 * 0.6) * (0.65 + open * 0.45);
      _s.set(s, hs, s);
      mesh.setMatrixAt(n, _m.compose(_p, _q, _s));
      mesh.setColorAt(n, col);
      n++;
    }
    mesh.count = n;
    mesh.instanceMatrix.needsUpdate = true;
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
    const cx = (ci + 0.5) * CELL, cz = (cj + 0.5) * CELL;
    mesh.boundingSphere = new THREE.Sphere(new THREE.Vector3(cx, heightAt(cx, cz), cz), CELL * 0.75 + 4);
    mesh.visible = n > 0;
    slot.key = ci + "," + cj;
  }

  update(cam) {
    if (!this.radius) return;
    const R = this.radius;
    const ci = Math.floor(cam.x / CELL), cj = Math.floor(cam.z / CELL);
    const ck = ci + "," + cj;
    if (ck !== this.center) {
      this.center = ck;
      const need = new Set();
      for (let j = cj - R; j <= cj + R; j++) for (let i = ci - R; i <= ci + R; i++) need.add(i + "," + j);
      this.free = [];
      for (const s of this.slots) {
        if (s.key && need.has(s.key)) need.delete(s.key);
        else this.free.push(s);
      }
      // nächste Zellen zuerst
      this.queue = [...need].map((k) => k.split(",").map(Number)).sort((a, b) => Math.hypot(b[0] - ci, b[1] - cj) - Math.hypot(a[0] - ci, a[1] - cj));
    }
    // beim Start / Teleport alles sofort, sonst ein paar Zellen je Bild
    const budget = this.queue.length > (2 * R + 1) * 3 ? Infinity : FILLS_PER_FRAME;
    for (let b = 0; b < budget && this.queue.length; b++) {
      const s = this.free.pop();
      if (!s) { this.queue.length = 0; break; }
      const [i, j] = this.queue.pop();
      this.fill(s, i, j);
    }
  }
}
