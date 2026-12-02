// Spuren & Hinweise: Fußabdrücke, Kadaver, Ast-Konstrukte, Kratzspuren, Höhle
import * as THREE from "three";
import { CFG, G } from "./state.js";
import { heightAt, normalAt, inLake } from "./terrain.js";
import { lineBlocked } from "./world.js";
import { compassName, mulberry32 } from "./util.js";
import { L } from "./i18n.js";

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

// ---------- Tierfährten ----------
const ANIMAL_MAX = 400;
// w/l = Größe des Abdrucks (m), gap = seitlicher Versatz links/rechts
const ANIMAL_PRINTS = {
  deer: {
    w: 0.06, l: 0.085, gap: 0.07, name: L("Tierspur", "Animal tracks"),
    desc: (y) => y ? L("Eine winzige Rehfährte, zwei zierliche Schalen: ein Kitz, dicht bei der Mutter.", "Tiny deer tracks, two dainty hooves: a fawn, close to its mother.") : L("Rehfährte: zwei schmale, spitze Schalen, kaum 6 cm lang. Harmlos.", "Deer tracks: two narrow, pointed hooves, barely 6 cm long. Harmless."),
  },
  wolf: {
    w: 0.1, l: 0.12, gap: 0.06, name: L("Tierspur", "Animal tracks"),
    desc: () => L("Wolfsfährte: vier Zehenballen mit Krallen, ein dreieckiger Hauptballen. Mehrere Spuren nebeneinander – ein Rudel.", "Wolf tracks: four toe pads with claws, a triangular main pad. Several trails side by side – a pack."),
  },
  boar: {
    w: 0.085, l: 0.1, gap: 0.09, name: L("Tierspur", "Animal tracks"),
    desc: (y) => y ? L("Kleine, runde Schalenabdrücke – Frischlinge. Die Bache kann nicht weit sein.", "Small, round hoof prints – piglets. The sow can't be far.") : L("Wildschweinfährte: breite, runde Schalen mit zwei Afterklauen dahinter. Hier zieht eine Rotte durch.", "Wild boar tracks: broad, round hooves with two dewclaws behind. A sounder passes through here."),
  },
};

function animalPrintTexture(kind) {
  const S = 64;
  const c = document.createElement("canvas");
  c.width = c.height = S;
  const g = c.getContext("2d");
  const blob = (x, y, rx, ry, rot = 0, a = 0.9) => {
    g.save();
    g.translate(x, y);
    g.rotate(rot);
    const grd = g.createRadialGradient(0, 0, 0, 0, 0, Math.max(rx, ry));
    grd.addColorStop(0, `rgba(24,16,10,${a})`);
    grd.addColorStop(0.7, `rgba(32,22,14,${a * 0.75})`);
    grd.addColorStop(1, "rgba(32,22,14,0)");
    g.fillStyle = grd;
    g.beginPath();
    g.ellipse(0, 0, rx, ry, 0, 0, Math.PI * 2);
    g.fill();
    g.restore();
  };
  if (kind === "deer") {
    // zwei spitz zulaufende Schalen (Spitze vorne = oben)
    for (const s of [-1, 1]) { blob(32 + s * 7, 34, 6.5, 22, s * 0.12); blob(32 + s * 6, 16, 3.5, 8, s * 0.2); }
  } else if (kind === "boar") {
    for (const s of [-1, 1]) { blob(32 + s * 9, 30, 9, 17, s * 0.15); blob(32 + s * 13, 56, 4, 5, 0, 0.75); }
  } else {
    blob(32, 44, 12, 11);
    for (const [x, y, r] of [[20, 25, 5.5], [44, 25, 5.5], [27, 13, 5.5], [37, 13, 5.5]]) blob(x, y, r, r * 1.2);
    for (const [x, y] of [[18, 16], [46, 16], [26, 4], [38, 4]]) blob(x, y, 1.8, 2.6, 0, 0.8);
  }
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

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
    this.initAnimalPrints();

    this.seedValue = 777;
    this.seed(this.seedValue);
    this.seedCount = this.list.length; // feste (gesetzte) Spuren; danach kommen frische Risse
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
    this.prints[i] = { x, y, z, heading, side, trackId, time: G.time - (G.running ? 0 : 30) };
    this.printHead = (i + 1) % MAX_PRINTS;
  }

  /** Regen: Fußabdrücke älter als maxAge Spielstunden verschwinden (Tierfährten ebenso) */
  washPrints(maxAge) {
    const zero = new THREE.Matrix4().makeScale(0, 0, 0);
    let changed = false;
    this.prints.forEach((p, i) => {
      if (p && G.time - p.time > maxAge) { this.printMesh.setMatrixAt(i, zero); this.prints[i] = null; changed = true; }
    });
    if (changed) this.printMesh.instanceMatrix.needsUpdate = true;
    for (const ap of Object.values(this.animalPrints || {})) {
      let ch = false;
      ap.data.forEach((p, i) => { if (p && G.time - p.time > maxAge) { ap.mesh.setMatrixAt(i, zero); ap.data[i] = null; ch = true; } });
      if (ch) ap.mesh.instanceMatrix.needsUpdate = true;
    }
  }

  /** Neue Welt: alle gesetzten Spuren entfernen und mit neuem Startwert neu verteilen */
  reset(seed) {
    for (const c of this.list) if (c.mesh) this.scene.remove(c.mesh);
    this.list = [];
    this.tracks = new Map();
    this.nextTrack = 1;
    this.prints = [];
    this.printHead = 0;
    this.printMesh.count = 0;
    this.seedValue = seed;
    this.seed(seed);
    this.seedCount = this.list.length;
    if (G.creature) G.creature.trackId = this.newTrack();
  }

  /** Spielstand: Fußabdrücke (bereits versetzt) direkt wieder einsetzen */
  restorePrints(list) {
    this.prints = [];
    this.printHead = 0;
    this.printMesh.count = 0;
    const m = new THREE.Matrix4(), n = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0);
    const qn = new THREE.Quaternion(), qy = new THREE.Quaternion(), pos = new THREE.Vector3(), sc = new THREE.Vector3();
    for (const p of list.slice(-MAX_PRINTS)) {
      const y = heightAt(p.x, p.z) + 0.025;
      normalAt(p.x, p.z, n);
      qn.setFromUnitVectors(up, n).multiply(qy.setFromAxisAngle(up, p.heading));
      m.compose(pos.set(p.x, y, p.z), qn, sc.set(p.side || 1, 1, 1));
      const i = this.printHead;
      this.printMesh.setMatrixAt(i, m);
      this.printMesh.count = Math.max(this.printMesh.count, i + 1);
      this.prints[i] = { x: p.x, y, z: p.z, heading: p.heading, side: p.side || 1, trackId: p.trackId, time: p.time };
      this.printHead = (i + 1) % MAX_PRINTS;
    }
    this.printMesh.instanceMatrix.needsUpdate = true;
  }

  // ---------- Tierfährten (Reh, Wolf, Wildschwein) ----------
  initAnimalPrints() {
    this.animalPrints = {};
    for (const [kind, def] of Object.entries(ANIMAL_PRINTS)) {
      const mat = new THREE.MeshLambertMaterial({
        map: animalPrintTexture(kind), transparent: true, depthWrite: false,
        polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4, side: THREE.DoubleSide,
      });
      const mesh = new THREE.InstancedMesh(new THREE.PlaneGeometry(def.w, def.l).rotateX(-Math.PI / 2), mat, ANIMAL_MAX);
      mesh.count = 0;
      mesh.frustumCulled = false;
      mesh.receiveShadow = true;
      this.scene.add(mesh);
      this.animalPrints[kind] = { mesh, data: [], head: 0 };
    }
  }

  addAnimalPrint(kind, x, z, heading, side, scale = 1) {
    const ap = this.animalPrints?.[kind];
    if (!ap || inLake(x, z, 0.1)) return;
    const def = ANIMAL_PRINTS[kind];
    x += Math.cos(heading) * def.gap * side * scale;
    z += -Math.sin(heading) * def.gap * side * scale;
    const y = heightAt(x, z) + 0.02;
    const n = normalAt(x, z, new THREE.Vector3());
    const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), n)
      .multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), heading + (Math.random() - 0.5) * 0.25));
    const s = scale * (0.9 + Math.random() * 0.2);
    const m = new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), q, new THREE.Vector3(s * side, 1, s));
    const i = ap.head;
    ap.mesh.setMatrixAt(i, m);
    ap.mesh.instanceMatrix.needsUpdate = true;
    ap.mesh.count = Math.max(ap.mesh.count, i + 1);
    ap.data[i] = { kind, x, y, z, heading, time: G.time, young: scale < 0.7 };
    ap.head = (i + 1) % ANIMAL_MAX;
  }

  nearestAnimalPrint(pp, maxD) {
    let best = null, bd = maxD;
    for (const ap of Object.values(this.animalPrints || {})) {
      for (const p of ap.data) {
        if (!p) continue;
        const d = Math.hypot(p.x - pp.x, p.z - pp.z);
        if (d < bd) { bd = d; best = p; }
      }
    }
    return best;
  }

  inspectAnimalPrint(p) {
    const age = G.time - p.time;
    const fresh = age < 1 ? L("Ganz frisch.", "Very fresh.") : age < 6 ? L("Ein paar Stunden alt.", "A few hours old.") : L("Schon älter.", "Older.");
    const dir = compassName((-p.heading * 180) / Math.PI);
    const txt = ANIMAL_PRINTS[p.kind].desc(p.young);
    G.hud.note(L(`${txt} ${fresh} Die Fährte führt nach ${dir}.`, `${txt} ${fresh} The trail leads ${dir}.`), 8);
  }

  addStatic(type, pos, mesh, extra = {}) {
    const defs = {
      carcass: { name: L("Gerissenes Reh", "Torn deer"), points: 2, desc: L("Ein Reh, regelrecht zerrissen. Keine Bissspuren wie von Wölfen. Eher... als hätten Hände es auseinandergezogen.", "A deer, literally torn apart. No bite marks like from wolves. More like... hands pulled it apart.") },
      sticks: { name: L("Ast-Konstrukt", "Branch structure"), points: 2, desc: L("Dicke Äste, sorgfältig gegeneinander gestellt. Das war kein Sturm. Etwas markiert hier sein Revier.", "Thick branches, carefully leaned against each other. That was no storm. Something is marking its territory here.") },
      scratch: { name: L("Kratzspuren", "Scratch marks"), points: 1, desc: L("Tiefe Kratzer in der Rinde, fast drei Meter über dem Boden. Kein Bär reicht so hoch.", "Deep scratches in the bark, almost three metres above the ground. No bear reaches that high.") },
      lair: { name: L("Unterschlupf", "Shelter"), points: 5, desc: L("Ein Unterschlupf zwischen den Felsen. Knochen, ein Nest aus Zweigen, der Gestank von Aas. Hier schläft es.", "A shelter between the rocks. Bones, a nest of twigs, the stench of carrion. This is where it sleeps.") },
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
    if (fresh) c.desc = L("Ein frisch gerissenes Reh. Das Blut ist noch warm. Es war gerade eben hier.", "A freshly killed deer. The blood is still warm. It was here just now.");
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

  seed(seedValue = 777) {
    const rnd = mulberry32(seedValue);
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
    // nur erreichbare Bäume (wie randomSpot): nicht im Randwald auf den steilen Grenzhügeln
    const trees = G.world.treeColliders.filter((t) => t.kind !== "dead" && t.h > 5 && Math.abs(t.x) < 340 && Math.abs(t.z) < 340 && heightAt(t.x, t.z) < 50);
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
        res.push({ text: L(`Foto: ${c.name}`, `Photo: ${c.name}`), points: c.points });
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
        res.push({ text: L("Foto: riesige Fußspuren", "Photo: huge footprints"), points: 1 });
      }
    }
    // Tierfährten: kein Beweis, aber Rückmeldung, was auf dem Foto ist
    const NAMES = { deer: L("Rehfährte", "Deer tracks"), wolf: L("Wolfsfährte", "Wolf tracks"), boar: L("Wildschweinfährte", "Wild boar tracks") };
    const kinds = new Set();
    for (const ap of Object.values(this.animalPrints || {})) {
      for (const p of ap.data) {
        if (!p || kinds.has(p.kind)) continue;
        if (seen({ x: p.x, y: p.y + 0.05, z: p.z }, 9, 0.85)) kinds.add(p.kind);
      }
    }
    for (const k of kinds) res.push({ text: L(`${NAMES[k]} (nur ein Tier, kein Beweis)`, `${NAMES[k]} (just an animal, no evidence)`), points: 0 });
    // Notizbuch des Försters
    const note = G.world.interactables?.find((i) => i.id === "note");
    if (note && seen(note.pos, 5, 0.8)) res.push({ text: L("Notizbuch des Försters – mit [E] lesen", "Forester's notebook – read with [E]"), points: 0 });
    return res;
  }

  interactables() {
    const out = [];
    const pp = G.player.pos;
    for (const c of this.list) {
      if (Math.abs(c.pos.x - pp.x) > 5 || Math.abs(c.pos.z - pp.z) > 5) continue;
      const label = c.type === "scratch" && !c.hair ? L("Kratzspuren untersuchen – Haarprobe nehmen", "Examine scratch marks – take a hair sample") : L(`${c.name} untersuchen`, `Examine ${c.name.toLowerCase()}`);
      out.push({ pos: c.pos, label, use: () => this.inspect(c) });
    }
    let best = null, bd = 2.2;
    for (const p of this.prints) {
      if (!p) continue;
      const d = Math.hypot(p.x - pp.x, p.z - pp.z);
      if (d < bd) { bd = d; best = p; }
    }
    if (best) {
      const tr = this.tracks.get(best.trackId);
      const gips = G.items.counts.plaster || 0;
      const canCast = tr && !tr.cast && gips > 0;
      out.push({
        pos: new THREE.Vector3(best.x, best.y, best.z),
        label: canCast ? L(`Gipsabdruck nehmen (Gips: ${gips})`, `Make a plaster cast (plaster: ${gips})`) : L("Fußabdruck untersuchen", "Examine footprint"),
        use: () => this.inspectPrint(best, canCast),
      });
    }
    else {
      const ap = this.nearestAnimalPrint(pp, 1.8);
      if (ap) out.push({ pos: new THREE.Vector3(ap.x, ap.y, ap.z), label: L(`${ANIMAL_PRINTS[ap.kind].name} untersuchen`, `Examine ${ANIMAL_PRINTS[ap.kind].name.toLowerCase()}`), use: () => this.inspectAnimalPrint(ap) });
    }
    return out;
  }

  inspect(c) {
    c.discovered = true;
    const extra = c.documented ? "" : L(" (Mit der Kamera [2] fotografieren, um es als Beweis zu sichern.)", " (Photograph it with the camera [2] to secure it as evidence.)");
    G.hud.note(c.desc + extra, 9);
    // Haarprobe: an jedem Kratzbaum einmal
    if (c.type === "scratch" && !c.hair) {
      c.hair = true;
      G.audio.click();
      G.addEvidence(L("Haarprobe von einem Kratzbaum – dunkel, grob, fast 20 cm lang", "Hair sample from a scratched tree – dark, coarse, almost 20 cm long"), 2);
    }
  }

  inspectPrint(p, cast = false) {
    if (cast) {
      const tr = this.tracks.get(p.trackId);
      if (tr && !tr.cast && (G.items.counts.plaster || 0) > 0) {
        tr.cast = true;
        tr.discovered = true; tr.x = p.x; tr.z = p.z;
        G.items.counts.plaster--;
        G.audio.place?.("bait");
        G.addEvidence(L("Gipsabdruck eines Fußabdrucks (48 cm, fünf Zehen)", "Plaster cast of a footprint (48 cm, five toes)"), 3);
        return;
      }
    }
    const now = G.time;
    const age = now - p.time;
    const fresh = age < 1 ? L("Ganz frisch.", "Very fresh.") : age < 6 ? L("Ein paar Stunden alt.", "A few hours old.") : L("Schon älter, die Ränder sind verwischt.", "Older, the edges are blurred.");
    const deg = (-p.heading * 180) / Math.PI;
    const dir = compassName(deg);
    const tr = this.tracks.get(p.trackId);
    if (tr) { tr.discovered = true; tr.x = p.x; tr.z = p.z; }
    G.hud.note(L(`Ein Fußabdruck, fast 50 cm lang. Fünf Zehen, tief eingedrückt. ${fresh}${(G.weather?.k.rain ?? 0) > 0.5 && age < 2 ? " Im nassen Schlamm gestochen scharf." : ""} Die Spur führt nach ${dir}.`, `A footprint, almost 50 cm long. Five toes, pressed in deep. ${fresh}${(G.weather?.k.rain ?? 0) > 0.5 && age < 2 ? " Razor-sharp in the wet mud." : ""} The trail leads ${dir}.`) + (tr && !tr.documented ? L(" [Foto = Beweis]", " [photo = evidence]") : ""), 9);
  }

  update() {
    // frische Kadaver werden mit der Zeit "alt"
    for (const c of this.list) {
      if (c.type === "carcass" && c.fresh && G.clock - c.born > 240) {
        c.fresh = false;
        c.desc = L("Ein Reh, regelrecht zerrissen. Keine Bissspuren wie von Wölfen. Eher... als hätten Hände es auseinandergezogen.", "A deer, literally torn apart. No bite marks like from wolves. More like... hands pulled it apart.");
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
