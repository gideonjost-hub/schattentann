// Spuren & Hinweise: Fußabdrücke, Kadaver, Ast-Konstrukte, Kratzspuren, Höhle
import * as THREE from "three";
import { CFG, G } from "./state.js";
import { heightAt, normalAt, inLake } from "./terrain.js";
import { lineBlocked } from "./world.js";
import { rand, compassName, mulberry32 } from "./util.js";

const MAX_PRINTS = 500;

function footprintTexture() {
  const c = document.createElement("canvas");
  c.width = 64; c.height = 128;
  const g = c.getContext("2d");
  g.fillStyle = "rgba(0,0,0,0)";
  g.fillRect(0, 0, 64, 128);
  const blob = (x, y, rx, ry, a) => {
    const grd = g.createRadialGradient(x, y, 0, x, y, Math.max(rx, ry));
    grd.addColorStop(0, `rgba(22,15,9,${a})`);
    grd.addColorStop(0.75, `rgba(30,21,13,${a * 0.8})`);
    grd.addColorStop(1, "rgba(30,21,13,0)");
    g.fillStyle = grd;
    g.beginPath();
    g.ellipse(x, y, rx, ry, 0, 0, Math.PI * 2);
    g.fill();
  };
  blob(32, 78, 19, 40, 0.9); // Sohle
  blob(32, 108, 15, 14, 0.9); // Ferse
  const toes = [[14, 30, 7], [24, 22, 6], [34, 19, 6], [43, 22, 5.5], [51, 30, 5]];
  for (const [x, y, r] of toes) blob(x, y, r, r * 1.2, 0.95);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

function bloodTexture() {
  const c = document.createElement("canvas");
  c.width = c.height = 128;
  const g = c.getContext("2d");
  for (let i = 0; i < 26; i++) {
    const x = 64 + (Math.random() - 0.5) * 70, y = 64 + (Math.random() - 0.5) * 70;
    const r = 6 + Math.random() * 18;
    const grd = g.createRadialGradient(x, y, 0, x, y, r);
    grd.addColorStop(0, "rgba(60,6,4,0.9)");
    grd.addColorStop(1, "rgba(60,6,4,0)");
    g.fillStyle = grd;
    g.beginPath();
    g.arc(x, y, r, 0, Math.PI * 2);
    g.fill();
  }
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

const lam = (c, e = {}) => new THREE.MeshLambertMaterial({ color: c, ...e });

export class Clues {
  constructor(scene) {
    this.scene = scene;
    this.list = [];
    this.tracks = new Map();
    this.nextTrack = 1;

    // Fußabdrücke als InstancedMesh-Ringpuffer
    const mat = new THREE.MeshLambertMaterial({
      map: footprintTexture(), transparent: true, depthWrite: false,
      polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4, side: THREE.DoubleSide,
    });
    this.printMesh = new THREE.InstancedMesh(new THREE.PlaneGeometry(0.3, 0.55).rotateX(-Math.PI / 2), mat, MAX_PRINTS);
    this.printMesh.count = 0;
    this.printMesh.frustumCulled = false;
    this.printMesh.receiveShadow = true;
    scene.add(this.printMesh);
    this.prints = [];
    this.printHead = 0;
    this.bloodTex = bloodTexture();

    this.seed();
  }

  // ---------- Erzeugung ----------
  newTrack() {
    const id = this.nextTrack++;
    this.tracks.set(id, { documented: false });
    return id;
  }

  addFootprint(x, z, heading, side, trackId) {
    if (inLake(x, z, 0.2)) return;
    const ox = Math.cos(heading) * 0.22 * side, oz = -Math.sin(heading) * 0.22 * side;
    x += ox; z += oz;
    const y = heightAt(x, z) + 0.025;
    const n = normalAt(x, z, new THREE.Vector3());
    const qn = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), n);
    const qy = new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), heading);
    const m = new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), qn.multiply(qy), new THREE.Vector3(side, 1, 1));
    const i = this.printHead;
    this.printMesh.setMatrixAt(i, m);
    this.printMesh.instanceMatrix.needsUpdate = true;
    this.printMesh.count = Math.max(this.printMesh.count, i + 1);
    this.prints[i] = { x, y, z, heading, trackId, time: G.time - (G.running ? 0 : 30) };
    this.printHead = (i + 1) % MAX_PRINTS;
  }

  addStatic(type, pos, mesh, extra = {}) {
    const defs = {
      carcass: { name: "Gerissenes Reh", points: 2, desc: "Ein Reh, regelrecht zerrissen. Keine Bissspuren wie von Wölfen. Eher... als hätten Hände es auseinandergezogen." },
      sticks: { name: "Ast-Konstrukt", points: 2, desc: "Dicke Äste, sorgfältig gegeneinander gestellt. Das war kein Sturm. Etwas markiert hier sein Revier." },
      scratch: { name: "Kratzspuren", points: 1, desc: "Tiefe Kratzer in der Rinde, fast drei Meter über dem Boden. Kein Bär reicht so hoch." },
      lair: { name: "Unterschlupf", points: 5, desc: "Ein Unterschlupf zwischen den Felsen. Knochen, ein Nest aus Zweigen, der Gestank von Aas. Hier schläft es." },
    };
    const d = defs[type];
    const c = { type, pos, mesh, name: d.name, desc: d.desc, points: d.points, discovered: false, documented: false, ...extra };
    this.list.push(c);
    return c;
  }

  addCarcass(x, z, fresh = false) {
    const y = heightAt(x, z);
    const g = new THREE.Group();
    const blood = new THREE.Mesh(
      new THREE.PlaneGeometry(2.4, 2.4).rotateX(-Math.PI / 2),
      new THREE.MeshLambertMaterial({ map: this.bloodTex, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -3 })
    );
    blood.position.y = 0.03;
    blood.rotation.y = Math.random() * 6;
    g.add(blood);
    const fur = lam(0x6b4a30), flesh = lam(0x5a1612), bone = lam(0xd6cdb8);
    const body = new THREE.Mesh(new THREE.DodecahedronGeometry(0.4, 0), fur);
    body.scale.set(1.6, 0.45, 0.8);
    body.position.y = 0.15;
    g.add(body);
    const gut = new THREE.Mesh(new THREE.DodecahedronGeometry(0.25, 0), flesh);
    gut.position.set(0.4, 0.12, 0.3);
    gut.scale.set(1.2, 0.5, 1);
    g.add(gut);
    for (let i = 0; i < 5; i++) {
      const rib = new THREE.Mesh(new THREE.TorusGeometry(0.22, 0.018, 4, 10, Math.PI), bone);
      rib.position.set(-0.3 + i * 0.13, 0.12, 0);
      rib.rotation.y = Math.PI / 2;
      g.add(rib);
    }
    for (let i = 0; i < 3; i++) {
      const leg = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.025, 0.7, 5), fur);
      leg.position.set((Math.random() - 0.5) * 2.2, 0.05, (Math.random() - 0.5) * 2.2);
      leg.rotation.set(Math.PI / 2, 0, Math.random() * 6);
      g.add(leg);
    }
    const head = new THREE.Mesh(new THREE.ConeGeometry(0.12, 0.35, 6), fur);
    head.position.set(-1.0, 0.1, 0.5);
    head.rotation.z = Math.PI / 2;
    g.add(head);
    g.position.set(x, y, z);
    g.rotation.y = Math.random() * 6;
    g.traverse((o) => { if (o.isMesh) o.receiveShadow = true; });
    this.scene.add(g);
    const c = this.addStatic("carcass", new THREE.Vector3(x, y + 0.3, z), g, { fresh, born: G.clock });
    if (fresh) c.desc = "Ein frisch gerissenes Reh. Das Blut ist noch warm. Es war gerade eben hier.";
    return c;
  }

  addSticks(x, z) {
    const y = heightAt(x, z);
    const g = new THREE.Group();
    const wood = lam(0x4a3a2a);
    const kind = Math.random() < 0.5 ? "tipi" : "x";
    if (kind === "tipi") {
      const n = 7;
      for (let i = 0; i < n; i++) {
        const len = 3.2 + Math.random() * 1.2;
        const s = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.08, len, 5), wood);
        const a = (i / n) * Math.PI * 2;
        s.position.set(Math.cos(a) * 0.75, len / 2 - 0.15, Math.sin(a) * 0.75);
        s.lookAt(0, len + 0.5, 0);
        s.rotateX(Math.PI / 2);
        s.castShadow = true;
        g.add(s);
      }
    } else {
      for (const r of [0.6, -0.6]) {
        const s = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.1, 4.2, 5), wood);
        s.position.y = 1.7;
        s.rotation.z = r;
        s.castShadow = true;
        g.add(s);
      }
      const top = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.06, 2.6, 5), wood);
      top.position.y = 2.6;
      top.rotation.z = Math.PI / 2;
      g.add(top);
    }
    g.position.set(x, y, z);
    g.rotation.y = Math.random() * 6;
    this.scene.add(g);
    this.addStatic("sticks", new THREE.Vector3(x, y + 1.5, z), g);
  }

  addScratch(tree) {
    const g = new THREE.Group();
    const mat = new THREE.MeshBasicMaterial({ color: 0xc9b48e });
    const a = Math.random() * Math.PI * 2;
    for (let i = 0; i < 4; i++) {
      const s = new THREE.Mesh(new THREE.PlaneGeometry(0.035, 0.6), mat);
      const off = (i - 1.5) * 0.06;
      s.position.set(Math.sin(a + off * 3) * (tree.r + 0.02), 2.5 + i * 0.05, Math.cos(a + off * 3) * (tree.r + 0.02));
      s.rotation.y = a + off * 3;
      s.rotation.z = 0.15;
      g.add(s);
    }
    g.position.set(tree.x, tree.y, tree.z);
    this.scene.add(g);
    this.addStatic("scratch", new THREE.Vector3(tree.x, tree.y + 2.0, tree.z), g);
  }

  walkTrail(x, z, heading, steps) {
    const id = this.newTrack();
    let side = 1;
    for (let i = 0; i < steps; i++) {
      heading += (Math.random() - 0.5) * 0.35;
      x -= Math.sin(heading) * 0.85;
      z -= Math.cos(heading) * 0.85;
      if (Math.abs(x) > CFG.HALF - 20 || Math.abs(z) > CFG.HALF - 20) break;
      this.addFootprint(x, z, heading, side, id);
      side = -side;
    }
  }

  seed() {
    const rnd = mulberry32(777);
    const randomSpot = (minCamp = 80) => {
      for (let k = 0; k < 200; k++) {
        const x = (rnd() * 2 - 1) * 330, z = (rnd() * 2 - 1) * 330;
        if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < minCamp) continue;
        if (inLake(x, z, 2)) continue;
        if (heightAt(x, z) > 50) continue;
        return [x, z];
      }
      return [0, 0];
    };
    for (let i = 0; i < 4; i++) { const [x, z] = randomSpot(110); this.addCarcass(x, z); }
    for (let i = 0; i < 6; i++) { const [x, z] = randomSpot(90); this.addSticks(x, z); }
    const trees = G.world.treeColliders.filter((t) => t.kind !== "dead" && t.h > 5);
    for (let i = 0; i < 10; i++) {
      const t = trees[Math.floor(rnd() * trees.length)];
      if (Math.hypot(t.x - CFG.CAMP.x, t.z - CFG.CAMP.z) > 70) this.addScratch(t);
    }
    // alte Trampelpfade aus der Höhle
    const e = G.world.lair.entrance;
    for (let i = 0; i < 4; i++) {
      const h = Math.atan2(-(0 - e.x), -(0 - e.z)) + (rnd() - 0.5) * 1.6;
      this.walkTrail(e.x, e.z, h, 70 + Math.floor(rnd() * 60));
    }
    this.lair = this.addStatic("lair", new THREE.Vector3(CFG.LAIR.x, heightAt(CFG.LAIR.x, CFG.LAIR.z) + 1.5, CFG.LAIR.z), null);
  }

  // ---------- Abfragen ----------
  photoCheck(origin, dir) {
    const res = [];
    const lit = (d) => G.sky.day > 0.35 || d < 16 || (G.player.flashOn && d < 35);
    const seen = (p, maxD, cone = 0.88) => {
      const dx = p.x - origin.x, dy = p.y - origin.y, dz = p.z - origin.z;
      const d = Math.hypot(dx, dy, dz);
      if (d > maxD) return false;
      if ((dx * dir.x + dy * dir.y + dz * dir.z) / d < cone) return false;
      if (!lit(d)) return false;
      return !lineBlocked(origin.x, origin.y, origin.z, p.x, p.y, p.z, 0.5);
    };
    for (const c of this.list) {
      if (c.documented) continue;
      const maxD = c.type === "lair" ? 30 : 16;
      if (seen(c.pos, maxD)) {
        c.documented = true;
        c.discovered = true;
        res.push({ text: `Foto: ${c.name}`, points: c.points });
      }
    }
    const done = new Set();
    for (const p of this.prints) {
      if (!p) continue;
      const tr = this.tracks.get(p.trackId);
      if (!tr || tr.documented || done.has(p.trackId)) continue;
      if (seen({ x: p.x, y: p.y + 0.1, z: p.z }, 11, 0.85)) {
        tr.documented = true;
        tr.discovered = true;
        tr.x = p.x; tr.z = p.z;
        done.add(p.trackId);
        res.push({ text: "Foto: riesige Fußspuren", points: 1 });
      }
    }
    return res;
  }

  interactables() {
    const out = [];
    const pp = G.player.pos;
    for (const c of this.list) {
      if (Math.abs(c.pos.x - pp.x) > 5 || Math.abs(c.pos.z - pp.z) > 5) continue;
      out.push({ pos: c.pos, label: `${c.name} untersuchen`, use: () => this.inspect(c) });
    }
    let best = null, bd = 2.2;
    for (const p of this.prints) {
      if (!p) continue;
      const d = Math.hypot(p.x - pp.x, p.z - pp.z);
      if (d < bd) { bd = d; best = p; }
    }
    if (best) out.push({ pos: new THREE.Vector3(best.x, best.y, best.z), label: "Fußabdruck untersuchen", use: () => this.inspectPrint(best) });
    return out;
  }

  inspect(c) {
    c.discovered = true;
    const extra = c.documented ? "" : " (Mit der Kamera [2] fotografieren, um es als Beweis zu sichern.)";
    G.hud.note(c.desc + extra, 9);
  }

  inspectPrint(p) {
    const now = G.time;
    const age = now - p.time;
    const fresh = age < 1 ? "Ganz frisch." : age < 6 ? "Ein paar Stunden alt." : "Schon älter, die Ränder sind verwischt.";
    const deg = (-p.heading * 180) / Math.PI;
    const dir = compassName(deg);
    const tr = this.tracks.get(p.trackId);
    if (tr) { tr.discovered = true; tr.x = p.x; tr.z = p.z; }
    G.hud.note(`Ein Fußabdruck, fast 50 cm lang. Fünf Zehen, tief eingedrückt. ${fresh} Die Spur führt nach ${dir}.` + (tr && !tr.documented ? " [Foto = Beweis]" : ""), 9);
  }

  update() {
    // frische Kadaver werden mit der Zeit "alt"
    for (const c of this.list) {
      if (c.type === "carcass" && c.fresh && G.clock - c.born > 240) {
        c.fresh = false;
        c.desc = "Ein Reh, regelrecht zerrissen. Keine Bissspuren wie von Wölfen. Eher... als hätten Hände es auseinandergezogen.";
      }
    }
  }

  mapMarkers() {
    const m = [];
    for (const c of this.list) if (c.discovered) m.push({ x: c.pos.x, z: c.pos.z, type: c.type, documented: c.documented });
    for (const t of this.tracks.values()) if (t.discovered && t.x !== undefined) m.push({ x: t.x, z: t.z, type: "print", documented: t.documented });
    return m;
  }
}
