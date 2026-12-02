// Jagd: Hochsitze (Ansitz mit dem Zielfernrohr), Blutspur nach Treffern, Nest im Versteck (Finale).
import * as THREE from "three";
import { CFG, G } from "./state.js";
import { heightAt, normalAt, slopeAt, forestDensity, inLake, roadDist } from "./terrain.js";
import { addWall, addFloor, addCollider, floorAt } from "./world.js";
import { mulberry32, clamp } from "./util.js";
import { makeHalo } from "./render/halo.js";
import { plankTex } from "./cabin.js";
import { mergeStatic } from "./render/batch.js";
import { L } from "./i18n.js";

const lam = (c, e = {}) => new THREE.MeshLambertMaterial({ color: c, ...e });
const STAND_H = 3.4; // Plattformhöhe über Grund
const PLAT = 1.5; // Plattform-Kantenlänge
const MAX_BLOOD = 400;

/** Materialien einmal für alle Hochsitze (weniger Shader/Texturen) */
let STAND_MATS = null;
function standMats() {
  if (STAND_MATS) return STAND_MATS;
  const boards = plankTex(0x76624a, 31, true, 0.8); // verwitterte, senkrechte Bretter
  return (STAND_MATS = {
    boards: lam(0xffffff, { map: boards }),
    gable: lam(0xffffff, { map: boards, side: THREE.DoubleSide }),
    log: lam(0x5e4a36), // Rundholz (Pfosten, Streben, Leiter)
    dark: lam(0x3e3226),
    roof: lam(0x34322e), // Dachpappe
    inside: lam(0x2a2219),
  });
}

/** Hochsitz als geschlossene Kanzel: Rundholz-Pfosten mit Streben, Bretterkabine mit Sichtfenstern,
 *  Satteldach mit Dachpappe, Holzleiter hinten (lokal: Blick nach −z, Leiter auf +z) */
function standModel() {
  const g = new THREE.Group();
  const M = standMats();
  const H0 = STAND_H, hw = PLAT / 2 + 0.05;
  const mesh = (geo, mat, x, y, z) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); g.add(m); return m; };
  const box = (w, h, d, mat, x, y, z) => mesh(new THREE.BoxGeometry(w, h, d), mat, x, y, z);
  const log = (len, r, mat = M.log) => new THREE.CylinderGeometry(r * 0.9, r, len, 7);
  // Pfosten (leicht gespreizt) bis unters Dach
  const postH = H0 + 2.45;
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) {
    const p = mesh(log(postH, 0.085), M.log, sx * hw * 1.1, postH / 2, sz * hw * 1.1);
    p.rotation.set(-sz * 0.045, 0, sx * 0.045);
  }
  // Kreuzstreben unter der Kabine (Seiten und hinten)
  const brace = (x0, z0, x1, z1, y0, y1) => {
    const a = new THREE.Vector3(x0, y0, z0), b = new THREE.Vector3(x1, y1, z1);
    const m = mesh(log(a.distanceTo(b), 0.045), M.log, (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2);
    m.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), b.clone().sub(a).normalize());
  };
  const e = hw * 1.12;
  for (const s of [-1, 1]) { brace(s * e, -e, s * e, e, 0.5, H0 - 0.3); brace(s * e, e, s * e, -e, 0.5, H0 - 0.3); }
  brace(-e, -e, e, -e, 0.5, H0 - 0.3); brace(e, -e, -e, -e, 0.5, H0 - 0.3);
  // Querriegel unter dem Boden
  for (const z of [-hw, hw]) box(PLAT + 0.4, 0.1, 0.1, M.log, 0, H0 - 0.12, z);
  box(PLAT + 0.14, 0.07, PLAT + 0.14, M.dark, 0, H0 - 0.035, 0); // Boden
  // Kabinenwände: unten Brüstung, oben Sturz, dazwischen Sichtfenster (vorne + seitlich), hinten Tür
  const low = 0.85, top = 2.0, roofY = 2.22, t = 0.05; // großes Sichtfenster (Augenhöhe 1,65 m)
  const wall = (w, h, y, x, z, rotY) => { const m = box(w, h, t, M.boards, x, H0 + y + h / 2, z); m.rotation.y = rotY; return m; };
  wall(PLAT + 0.1, low, 0, 0, -hw, 0); wall(PLAT + 0.1, roofY - top, top, 0, -hw, 0); // vorne
  for (const s of [-1, 1]) { wall(PLAT + 0.1, low, 0, s * hw, 0, Math.PI / 2); wall(PLAT + 0.1, roofY - top, top, s * hw, 0, Math.PI / 2); } // Seiten
  for (const s of [-1, 1]) wall(0.5, roofY, 0, s * (hw - 0.25), hw, 0); // hinten links/rechts der Tür
  wall(PLAT + 0.1, roofY - 1.85, 1.85, 0, hw, 0); // Türsturz
  // Fensterbank vorne + aufgeklappter Laden
  box(PLAT + 0.12, 0.04, 0.18, M.dark, 0, H0 + low + 0.02, -hw - 0.04);
  const flap = box(PLAT, 0.03, 0.62, M.boards, 0, H0 + top + 0.02, -hw - 0.3);
  flap.rotation.x = -0.35;
  // Eckleisten
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) box(0.07, roofY, 0.07, M.dark, sx * hw, H0 + roofY / 2, sz * hw);
  // Satteldach (First vorne–hinten), Dachpappe, Giebelbretter
  const pitch = 0.42, rl = (hw + 0.3) / Math.cos(pitch);
  for (const s of [-1, 1]) {
    const r = box(rl, 0.05, PLAT + 0.6, M.roof, s * (hw + 0.3) / 2, H0 + roofY + Math.tan(pitch) * (hw + 0.3) / 2, 0);
    r.rotation.z = -s * pitch;
  }
  box(0.08, 0.08, PLAT + 0.64, M.dark, 0, H0 + roofY + Math.tan(pitch) * (hw + 0.3) + 0.02, 0); // First
  const gable = new THREE.Shape([new THREE.Vector2(-hw, 0), new THREE.Vector2(hw, 0), new THREE.Vector2(0, Math.tan(pitch) * hw)]);
  for (const z of [-hw, hw]) mesh(new THREE.ShapeGeometry(gable), M.gable, 0, H0 + roofY, z);
  // innen: Sitzbrett + Ablage
  box(PLAT - 0.2, 0.05, 0.32, M.dark, 0, H0 + 0.48, hw - 0.3);
  box(PLAT - 0.1, 0.04, 0.2, M.dark, 0, H0 + low - 0.04, -hw + 0.13);
  // Leiter aus Rundholz (lehnt hinten an)
  const lad = new THREE.Group();
  const len = H0 / Math.cos(0.28) + 0.35;
  for (const x of [-0.26, 0.26]) { const s = new THREE.Mesh(log(len, 0.045), M.log); s.position.set(x, len / 2, 0); lad.add(s); }
  for (let i = 1; i < 12; i++) {
    const rung = new THREE.Mesh(log(0.56, 0.025), M.dark);
    rung.rotation.z = Math.PI / 2;
    rung.position.set(0, (i / 12) * len, 0);
    lad.add(rung);
  }
  lad.rotation.x = -0.28;
  lad.position.set(0, 0, PLAT / 2 + 1.0);
  g.add(lad);
  g.traverse((m) => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; } });
  mergeStatic(g); // ~48 Teile → je Material ein Mesh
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

const DIRS = L(["Norden", "Nordosten", "Osten", "Südosten", "Süden", "Südwesten", "Westen", "Nordwesten"], ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]);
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
      if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < 70 || CFG.LAIR_SPOTS.some((s) => Math.hypot(x - s.x, z - s.z) < 80)) continue;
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
      const lp = (x, z) => new THREE.Vector3(x, 0, z).applyMatrix4(g.matrixWorld);
      const y0 = g.position.y + STAND_H;
      // Brüstung rundum (nur in Plattformhöhe – unten kann man durchlaufen)
      const h = PLAT / 2;
      const c = [lp(-h, -h), lp(h, -h), lp(h, h), lp(-h, h)];
      for (let i = 0; i < 4; i++) addWall(c[i].x, c[i].z, c[(i + 1) % 4].x, c[(i + 1) % 4].z, y0 - 0.2, y0 + 1.1, 0.04);
      addFloor(g, -h, h, -h, h, STAND_H);
      for (const [x, z] of [[-h, -h], [h, -h], [h, h], [-h, h]]) { const p = lp(x * 1.08, z * 1.08); addCollider({ x: p.x, z: p.z, r: 0.12, h: STAND_H + 1.3, kind: "pole" }); }
      const foot = lp(0, h + 1.6);
      foot.y = heightAt(foot.x, foot.z);
      const top = lp(0, 0.15);
      top.y = y0;
      const stand = { group: g, foot, top, y0, shakes: 0, lookYaw: best };
      this.stands.push(stand);
      G.world.interactables.push({
        id: "stand", pos: foot.clone().setY(foot.y + 1.2),
        label: () => (this.onStand ? null : L("Hochsitz hochklettern", "Climb up the hunting stand")),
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
    if (up) { p.pos.copy(stand.top); p.yaw = stand.lookYaw; G.hud.note(L("Auf dem Hochsitz. Wölfe kommen hier nicht hoch – und du siehst weit über die Lichtung. [E] wieder runter.", "On the hunting stand. Wolves can't get up here – and you can see far across the clearing. [E] to climb down."), 7); }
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
      G.hud.note(L("Der Hochsitz kippt – du stürzt in die Tiefe!", "The hunting stand tips over – you fall!"), 6, true);
      stand.shakes = 0;
    } else G.hud.note(stand.shakes === 1 ? L("Es rüttelt am Hochsitz! Schieß – oder halt dich fest.", "It's shaking the stand! Shoot – or hold on.") : L("Die Pfosten knacken! Noch einmal, und du fällst.", "The posts are cracking! Once more and you'll fall."), 5, true);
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
    this.nestHalo = makeHalo(0xff6a20, 6, 1.3);
    this.nestHalo.position.y = 1.2;
    g.add(this.nestHalo);
    g.visible = false;
    this.scene.add(g);
    this.nestGroup = g;
    this.nestPos = new THREE.Vector3(L.x, y + 0.6, L.z);
  }

  /** Höhle ist umgezogen (neue Welt): Nest-Feuer mitnehmen, Zustand zurücksetzen */
  moveNest() {
    const L = CFG.LAIR, y = heightAt(L.x, L.z);
    this.nestGroup.position.set(L.x, y, L.z);
    this.nestPos.set(L.x, y + 0.6, L.z);
    this.nestBurned = false;
    this.nestFireT = 0;
    this.sampled = new Set();
  }

  burnNest(silent = false) {
    this.nestBurned = true;
    this.nestFireT = silent ? 0 : 120; // Sekunden Flammen
    if (silent) return;
    // Licht aus dem Fackel-Pool leihen (keine eigene Lichtquelle – jede kostet in jedem Shader)
    const slot = G.items.flareLights.find((s) => !s.used);
    if (slot) {
      slot.used = true;
      slot.light.color.setHex(0xff7a30);
      slot.light.position.copy(this.nestPos).setY(this.nestPos.y + 1);
      this.nestSlot = slot;
    }
    G.items.counts.flare--;
    G.audio.flare?.(this.nestPos);
    G.addEvidence(L("Nest des Hohlen in Brand gesteckt", "Set the Hollow One's nest on fire"), 3);
    G.hud.note(L("Das Nest brennt. Hier wird es nie wieder heilen – und es weiß, wer das war.", "The nest is burning. It will never heal here again – and it knows who did it."), 9, true);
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
    if (st) out.push({ pos: st.top.clone().setY(st.y0 + 0.9), label: L("Runterklettern", "Climb down"), use: () => this.climb(st, false), range: 3 });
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
        label: this.sampled.has(best.wound) ? L("Blutspur untersuchen", "Examine blood trail") : L("Blutprobe nehmen", "Take a blood sample"),
        use: () => this.inspectBlood(best),
      });
    }
    // Nest anzünden
    if (!this.nestBurned && Math.hypot(pp.x - this.nestPos.x, pp.z - this.nestPos.z) < 3.5) {
      const n = G.items.counts.flare || 0;
      out.push({
        pos: this.nestPos,
        label: n > 0 ? L("Nest mit einer Leuchtfackel anzünden", "Set the nest on fire with a flare") : L("Nest (eine Leuchtfackel würde es in Brand setzen)", "Nest (a flare would set it on fire)"),
        use: () => { if ((G.items.counts.flare || 0) > 0) this.burnNest(); else G.hud.note(L("Du brauchst eine Leuchtfackel, um das Nest anzuzünden.", "You need a flare to set the nest on fire."), 5); },
      });
    }
    return out;
  }

  inspectBlood(b) {
    // Richtung: zum nächstjüngeren Tropfen derselben Wunde
    let next = null;
    for (const o of this.blood) if (o && o.wound === b.wound && o.time > b.time && (!next || o.time < next.time)) next = o;
    const age = G.time - b.time;
    const fresh = age < 0.5 ? L("Noch feucht und hellrot.", "Still wet and bright red.") : age < 3 ? L("Schon angetrocknet.", "Already drying.") : L("Alt und dunkel.", "Old and dark.");
    const dir = next ? L(` Die Tropfen führen nach ${dirName(next.x - b.x, next.z - b.z)}.`, ` The drops lead ${dirName(next.x - b.x, next.z - b.z)}.`) : L(" Hier endet die Spur.", " The trail ends here.");
    G.hud.note(L(`Blut. Viel davon – es ist verwundet. ${fresh}${dir}`, `Blood. A lot of it – it's wounded. ${fresh}${dir}`), 8);
    if (!this.sampled.has(b.wound)) {
      this.sampled.add(b.wound);
      G.audio.click?.();
      G.addEvidence(L("Blutprobe des Hohlen", "Blood sample from the Hollow One"), 2);
    }
  }

  // ---------------- pro Frame ----------------
  update(dt, t) {
    if (this.nestFireT > 0) {
      this.nestFireT -= dt;
      const k = clamp(this.nestFireT / 30, 0, 1);
      this.nestGroup.visible = k > 0;
      if (this.nestSlot) this.nestSlot.light.intensity = (30 + Math.sin(t * 13) * 6 + Math.random() * 4) * k;
      this.nestFlames.forEach((f, i) => { const s = (0.7 + Math.sin(t * (8 + i)) * 0.25 + Math.random() * 0.15) * (0.3 + 0.7 * k); f.scale.set(1, s, 1); f.position.y = 0.2 + s * 0.45; });
      this.nestHalo.material.opacity = k;
    } else if (this.nestGroup.visible) {
      this.nestGroup.visible = false;
      if (this.nestSlot) { this.nestSlot.light.intensity = 0; this.nestSlot.light.color.setHex(0xff3a22); this.nestSlot.used = false; this.nestSlot = null; }
    }
  }
}
