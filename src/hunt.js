// Jagd: Hochsitze (Ansitz mit dem Zielfernrohr), Blutspur nach Treffern, Nest im Versteck (Finale).
import * as THREE from "three";
import { CFG, G } from "./state.js";
import { heightAt, normalAt, slopeAt, forestDensity, inLake, roadDist } from "./terrain.js";
import { addWall, addFloor, addCollider, floorAt } from "./world.js";
import { mulberry32, clamp } from "./util.js";
import { makeHalo } from "./render/halo.js";

const lam = (c, e = {}) => new THREE.MeshLambertMaterial({ color: c, ...e });
const STAND_H = 3.4; // Plattformhöhe über Grund
const PLAT = 1.5; // Plattform-Kantenlänge
const MAX_BLOOD = 400;

/** Hochsitz: 4 Pfosten, Plattform, Brüstung, Dach, Leiter (lokal: Leiter auf +z) */
function standModel() {
  const g = new THREE.Group();
  const wood = lam(0x6b5036), dark = lam(0x4a3826), roof = lam(0x3c3a33);
  const post = (x, z) => {
    const m = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.09, STAND_H + 2.35, 6), wood);
    m.position.set(x * 1.08, (STAND_H + 2.35) / 2, z * 1.08);
    m.rotation.set(-z * 0.05, 0, x * 0.05); // leicht gespreizt
    g.add(m);
  };
  for (const x of [-1, 1]) for (const z of [-1, 1]) post(x * PLAT / 2, z * PLAT / 2);
  const box = (w, h, d, mat, x, y, z) => { const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat); m.position.set(x, y, z); g.add(m); return m; };
  box(PLAT + 0.1, 0.08, PLAT + 0.1, dark, 0, STAND_H - 0.04, 0); // Plattform
  // Brüstung (Bretter), hinten Durchstieg
  for (const [w, d, x, z] of [[PLAT, 0.04, 0, -PLAT / 2], [0.04, PLAT, -PLAT / 2, 0], [0.04, PLAT, PLAT / 2, 0]]) {
    box(w, 0.5, d, wood, x, STAND_H + 0.55, z);
    box(w + 0.02, 0.06, d + 0.04, dark, x, STAND_H + 0.95, z);
  }
  box(0.45, 0.5, 0.04, wood, -PLAT / 2 + 0.22, STAND_H + 0.55, PLAT / 2);
  box(0.45, 0.5, 0.04, wood, PLAT / 2 - 0.22, STAND_H + 0.55, PLAT / 2);
  // Pultdach
  const r = box(PLAT + 0.5, 0.06, PLAT + 0.6, roof, 0, STAND_H + 2.42, 0);
  r.rotation.x = -0.18;
  // Sitzbrett
  box(PLAT - 0.2, 0.05, 0.3, dark, 0, STAND_H + 0.45, PLAT / 2 - 0.25);
  // Leiter (lehnt hinten an)
  const lad = new THREE.Group();
  const len = STAND_H / Math.cos(0.28) + 0.3;
  for (const x of [-0.24, 0.24]) {
    const s = new THREE.Mesh(new THREE.BoxGeometry(0.06, len, 0.06), wood);
    s.position.set(x, len / 2, 0);
    lad.add(s);
  }
  for (let i = 1; i < 11; i++) {
    const rung = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.04, 0.05), dark);
    rung.position.set(0, (i / 11) * len, 0);
    lad.add(rung);
  }
  lad.rotation.x = -0.28;
  lad.position.set(0, 0, PLAT / 2 + 0.95);
  g.add(lad);
  g.traverse((m) => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; } });
  return g;
}

/** Blutfleck-Textur */
function bloodTex() {
  const c = document.createElement("canvas");
  c.width = c.height = 64;
  const g = c.getContext("2d");
  const rnd = mulberry32(3);
  for (let i = 0; i < 9; i++) {
    const x = 32 + (rnd() - 0.5) * 30, y = 32 + (rnd() - 0.5) * 30, r = 3 + rnd() * (i ? 7 : 14);
    const grd = g.createRadialGradient(x, y, 0, x, y, r);
    grd.addColorStop(0, "rgba(120,8,6,0.95)");
    grd.addColorStop(0.7, "rgba(80,4,3,0.85)");
    grd.addColorStop(1, "rgba(60,0,0,0)");
    g.fillStyle = grd;
    g.beginPath(); g.arc(x, y, r, 0, 7); g.fill();
  }
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

const DIRS = ["Norden", "Nordosten", "Osten", "Südosten", "Süden", "Südwesten", "Westen", "Nordwesten"];
const dirName = (dx, dz) => DIRS[Math.round((((Math.atan2(dx, -dz) * 180) / Math.PI + 360) % 360) / 45) % 8];

export class Hunt {
  constructor(scene) {
    this.scene = scene;
    this.stands = [];
    this.buildStands();
    // Blut: Ringpuffer
    const mat = new THREE.MeshLambertMaterial({ map: bloodTex(), transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4 });
    this.bloodMesh = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), mat, MAX_BLOOD);
    this.bloodMesh.count = 0;
    this.bloodMesh.frustumCulled = false;
    this.bloodMesh.receiveShadow = true;
    scene.add(this.bloodMesh);
    this.blood = [];
    this.bloodHead = 0;
    this.sampled = new Set(); // Wunden, von denen schon eine Probe genommen wurde
    this.nestBurned = false;
    this.buildNestFire();
  }

  // ---------------- Hochsitze ----------------
  buildStands() {
    const rnd = mulberry32(4242);
    const trees = G.world.treeColliders || [];
    /** freier Sichtkorridor: Bäume, deren Stamm zwischen 3 und 55 m vor dem Sitz nah an der Blickachse steht */
    const blocked = (x, z, ang) => {
      const dx = -Math.sin(ang), dz = -Math.cos(ang);
      let n = 0;
      for (const t of trees) {
        const ox = t.x - x, oz = t.z - z;
        if (Math.abs(ox) > 60 || Math.abs(oz) > 60) continue;
        const along = ox * dx + oz * dz;
        if (along < 3 || along > 55) continue;
        const side = Math.abs(ox * dz - oz * dx);
        if (side < 1.2 + (t.canopy || t.r || 0.3) * 0.9 + along * 0.04) n++; // Krone zählt mit (Blick aus 5 m Höhe)
      }
      return n;
    };
    const spots = [];
    for (let k = 0; k < 6000 && spots.length < 5; k++) {
      const x = (rnd() * 2 - 1) * 320, z = (rnd() * 2 - 1) * 320;
      const fd = forestDensity(x, z);
      if (fd < 0.2 || fd > 0.65) continue; // Waldrand: Blick auf die Lichtung
      if (inLake(x, z, 3) || slopeAt(x, z) > 0.35 || heightAt(x, z) > 45 || roadDist(x, z) < 8) continue;
      if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < 70 || Math.hypot(x - CFG.LAIR.x, z - CFG.LAIR.z) < 80) continue;
      if (spots.some((s) => Math.hypot(s.x - x, s.z - z) < 150)) continue;
      if (trees.some((t) => Math.hypot(t.x - x, t.z - z) < 3)) continue; // Platz für den Sitz
      // beste Blickrichtung: frei von Stämmen, dahinter offene Fläche
      let best = -1, bs = 1e9;
      for (let a = 0; a < 24; a++) {
        const ang = (a / 24) * Math.PI * 2;
        const score = blocked(x, z, ang) * 10 + forestDensity(x - Math.sin(ang) * 35, z - Math.cos(ang) * 35) * 5;
        if (score < bs) { bs = score; best = ang; }
      }
      if (bs > 3) continue; // kein freier Blick
      spots.push({ x, z, look: best });
    }
    for (const s of spots) {
      const g = standModel();
      g.position.set(s.x, heightAt(s.x, s.z), s.z);
      const best = s.look;
      g.rotation.y = best;
      this.scene.add(g);
      g.updateMatrixWorld(true);
      const L = (x, z) => new THREE.Vector3(x, 0, z).applyMatrix4(g.matrixWorld);
      const y0 = g.position.y + STAND_H;
      // Brüstung rundum (nur in Plattformhöhe – unten kann man durchlaufen)
      const h = PLAT / 2;
      const c = [L(-h, -h), L(h, -h), L(h, h), L(-h, h)];
      for (let i = 0; i < 4; i++) addWall(c[i].x, c[i].z, c[(i + 1) % 4].x, c[(i + 1) % 4].z, y0 - 0.2, y0 + 1.1, 0.04);
      addFloor(g, -h, h, -h, h, STAND_H);
      for (const [x, z] of [[-h, -h], [h, -h], [h, h], [-h, h]]) { const p = L(x * 1.08, z * 1.08); addCollider({ x: p.x, z: p.z, r: 0.12, h: STAND_H + 1.3, kind: "pole" }); }
      const foot = L(0, h + 1.6);
      foot.y = heightAt(foot.x, foot.z);
      const top = L(0, 0.15);
      top.y = y0;
      const stand = { group: g, foot, top, y0, shakes: 0, lookYaw: best };
      this.stands.push(stand);
      G.world.interactables.push({
        id: "stand", pos: foot.clone().setY(foot.y + 1.2),
        label: () => (this.onStand ? null : "Hochsitz hochklettern"),
        use: () => this.climb(stand, true),
      });
    }
  }

  /** Steht der Spieler gerade auf einem Hochsitz? */
  get onStand() {
    const p = G.player.pos;
    return this.stands.find((s) => Math.hypot(p.x - s.top.x, p.z - s.top.z) < 1.2 && p.y > s.y0 - 0.3) || null;
  }

  climb(stand, up) {
    const p = G.player;
    if (up) { p.pos.copy(stand.top); p.yaw = stand.lookYaw; G.hud.note("Auf dem Hochsitz. Wölfe kommen hier nicht hoch – und du siehst weit über die Lichtung. [E] wieder runter.", 7); }
    else p.pos.copy(stand.foot);
    p.vel.set(0, 0, 0);
    stand.shakes = 0;
    G.audio.footstep?.("wood", 0.9);
  }

  /** Kreatur rüttelt am Hochsitz: beim dritten Mal fällt man runter */
  shake(stand) {
    stand.shakes++;
    G.player.shake = Math.max(G.player.shake, 1.2);
    G.audio.woodBang?.(stand.foot);
    if (stand.shakes >= 3) {
      const p = G.player;
      p.pos.copy(stand.foot);
      p.pos.x += (Math.random() - 0.5) * 2;
      p.vel.set(0, 0, 0);
      p.damage(22, stand.top);
      G.hud.note("Der Hochsitz kippt – du stürzt in die Tiefe!", 6, true);
      stand.shakes = 0;
    } else G.hud.note(stand.shakes === 1 ? "Es rüttelt am Hochsitz! Schieß – oder halt dich fest." : "Die Pfosten knacken! Noch einmal, und du fällst.", 5, true);
  }

  // ---------------- Blutspur ----------------
  addBlood(x, z, wound, size = 1) {
    if (inLake(x, z, 0.1)) return;
    const y = Math.max(heightAt(x, z), floorAt(x, z)) + 0.02;
    const n = normalAt(x, z, new THREE.Vector3());
    const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), n)
      .multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), Math.random() * 6.28));
    const s = (0.22 + Math.random() * 0.22) * size;
    const m = new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), q, new THREE.Vector3(s, 1, s));
    const i = this.bloodHead;
    this.bloodMesh.setMatrixAt(i, m);
    this.bloodMesh.instanceMatrix.needsUpdate = true;
    this.bloodMesh.count = Math.max(this.bloodMesh.count, i + 1);
    this.blood[i] = { x, y, z, wound, time: G.time };
    this.bloodHead = (i + 1) % MAX_BLOOD;
  }

  /** Regen wäscht alte Blutspuren weg */
  washBlood(maxAge) {
    const zero = new THREE.Matrix4().makeScale(0, 0, 0);
    let changed = false;
    this.blood.forEach((b, i) => {
      if (b && G.time - b.time > maxAge) { this.bloodMesh.setMatrixAt(i, zero); this.blood[i] = null; changed = true; }
    });
    if (changed) this.bloodMesh.instanceMatrix.needsUpdate = true;
  }

  // ---------------- Nest (Finale) ----------------
  buildNestFire() {
    const L = CFG.LAIR;
    const y = heightAt(L.x, L.z);
    const g = new THREE.Group();
    g.position.set(L.x, y, L.z);
    const fl = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff7a24).multiplyScalar(3), transparent: true, opacity: 0.85, blending: THREE.AdditiveBlending, depthWrite: false, fog: false });
    this.nestFlames = [];
    for (let i = 0; i < 9; i++) {
      const f = new THREE.Mesh(new THREE.ConeGeometry(0.3, 1.2, 6), fl);
      const a = (i / 9) * Math.PI * 2;
      f.position.set(Math.cos(a) * 1.5, 0.5, Math.sin(a) * 1.5);
      g.add(f);
      this.nestFlames.push(f);
    }
    this.nestLight = new THREE.PointLight(0xff7a30, 0, 26, 1.6);
    this.nestLight.position.y = 1.5;
    g.add(this.nestLight);
    this.nestHalo = makeHalo(0xff6a20, 6, 1.3);
    this.nestHalo.position.y = 1.2;
    g.add(this.nestHalo);
    g.visible = false;
    this.scene.add(g);
    this.nestGroup = g;
    this.nestPos = new THREE.Vector3(L.x, y + 0.6, L.z);
  }

  burnNest(silent = false) {
    this.nestBurned = true;
    this.nestFireT = silent ? 0 : 120; // Sekunden Flammen
    if (silent) return;
    G.items.counts.flare--;
    G.audio.flare?.(this.nestPos);
    G.addEvidence("Nest des Hohlen in Brand gesteckt", 3);
    G.hud.note("Das Nest brennt. Hier wird es nie wieder heilen – und es weiß, wer das war.", 9, true);
    const cr = G.creature;
    if (cr?.alive) {
      cr.anger = 3;
      setTimeout(() => G.audio.roar?.(cr.pos, 0.85), 2500);
      if (!["trapped", "dead"].includes(cr.state)) cr.setState("charge");
    }
  }

  // ---------------- Interaktion ----------------
  interactables() {
    const out = [];
    const pp = G.player.pos;
    // vom Hochsitz runter
    const st = this.onStand;
    if (st) out.push({ pos: st.top.clone().setY(st.y0 + 0.9), label: "Runterklettern", use: () => this.climb(st, false), range: 3 });
    // Blut untersuchen
    let best = null, bd = 1.8;
    for (const b of this.blood) {
      if (!b) continue;
      const d = Math.hypot(b.x - pp.x, b.z - pp.z);
      if (d < bd) { bd = d; best = b; }
    }
    if (best) {
      out.push({
        pos: new THREE.Vector3(best.x, best.y, best.z),
        label: this.sampled.has(best.wound) ? "Blutspur untersuchen" : "Blutprobe nehmen",
        use: () => this.inspectBlood(best),
      });
    }
    // Nest anzünden
    if (!this.nestBurned && Math.hypot(pp.x - this.nestPos.x, pp.z - this.nestPos.z) < 3.5) {
      const n = G.items.counts.flare || 0;
      out.push({
        pos: this.nestPos,
        label: n > 0 ? "Nest mit einer Leuchtfackel anzünden" : "Nest (eine Leuchtfackel würde es in Brand setzen)",
        use: () => { if ((G.items.counts.flare || 0) > 0) this.burnNest(); else G.hud.note("Du brauchst eine Leuchtfackel, um das Nest anzuzünden.", 5); },
      });
    }
    return out;
  }

  inspectBlood(b) {
    // Richtung: zum nächstjüngeren Tropfen derselben Wunde
    let next = null;
    for (const o of this.blood) if (o && o.wound === b.wound && o.time > b.time && (!next || o.time < next.time)) next = o;
    const age = G.time - b.time;
    const fresh = age < 0.5 ? "Noch feucht und hellrot." : age < 3 ? "Schon angetrocknet." : "Alt und dunkel.";
    const dir = next ? ` Die Tropfen führen nach ${dirName(next.x - b.x, next.z - b.z)}.` : " Hier endet die Spur.";
    G.hud.note(`Blut. Viel davon – es ist verwundet. ${fresh}${dir}`, 8);
    if (!this.sampled.has(b.wound)) {
      this.sampled.add(b.wound);
      G.audio.click?.();
      G.addEvidence("Blutprobe des Hohlen", 2);
    }
  }

  // ---------------- pro Frame ----------------
  update(dt, t) {
    if (this.nestFireT > 0) {
      this.nestFireT -= dt;
      const k = clamp(this.nestFireT / 30, 0, 1);
      this.nestGroup.visible = k > 0;
      this.nestLight.intensity = (30 + Math.sin(t * 13) * 6 + Math.random() * 4) * k;
      this.nestFlames.forEach((f, i) => { const s = (0.7 + Math.sin(t * (8 + i)) * 0.25 + Math.random() * 0.15) * (0.3 + 0.7 * k); f.scale.set(1, s, 1); f.position.y = 0.2 + s * 0.45; });
      this.nestHalo.material.opacity = k;
    } else if (this.nestGroup.visible) this.nestGroup.visible = false;
  }
}
