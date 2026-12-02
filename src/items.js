// Inventar, Werkzeuge, platzierbare Objekte (Wildkamera, Falle, Köder), Fackeln
import * as THREE from "three";
import { G, nightFactor, SETTINGS } from "./state.js";
import { Input } from "./input.js";
import { heightAt } from "./terrain.js";
import { lineBlocked, groundAt } from "./world.js";
import { clamp, lerp, fmtTime, smoothstep } from "./util.js";
import { buildArm, GRIPS } from "./hands.js";
import { L } from "./i18n.js";

export const SLOTS = [
  { id: "rifle", name: L("Gewehr", "Rifle") },
  { id: "camera", name: L("Kamera", "Camera") },
  { id: "trailcam", name: L("Wildkamera", "Trail camera") },
  { id: "trap", name: L("Bärenfalle", "Bear trap") },
  { id: "bait", name: L("Köder", "Bait") },
  { id: "flare", name: L("Leuchtfackel", "Flare") },
  { id: "binoculars", name: L("Fernglas", "Binoculars") },
  { id: "knocker", name: L("Klopfholz", "Knocking stick") },
  { id: "lure", name: L("Lockruf", "Lure call") },
];

const MAX = { trailcam: 3, trap: 2, bait: 3, flare: 3, reserve: 20 };
const lam = (c, e = {}) => new THREE.MeshLambertMaterial({ color: c, ...e });

function bx(w, h, d, m, x = 0, y = 0, z = 0) {
  const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
  o.position.set(x, y, z);
  return o;
}
function cy(r1, r2, h, m, seg = 10) {
  return new THREE.Mesh(new THREE.CylinderGeometry(r1, r2, h, seg), m);
}

function glowTexture(color) {
  const c = document.createElement("canvas");
  c.width = c.height = 64;
  const g = c.getContext("2d");
  const grd = g.createRadialGradient(32, 32, 0, 32, 32, 32);
  grd.addColorStop(0, color);
  grd.addColorStop(0.3, color.replace("1)", "0.5)"));
  grd.addColorStop(1, "rgba(0,0,0,0)");
  g.fillStyle = grd;
  g.fillRect(0, 0, 64, 64);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

// ------- Modelle -------
function rifleModel() {
  const g = new THREE.Group();
  const wood = lam(0x5a3a22), metal = lam(0x26282b);
  g.add(bx(0.055, 0.1, 0.34, wood, 0, -0.02, 0.12));
  g.add(bx(0.05, 0.065, 0.32, metal, 0, 0.01, -0.18));
  g.add(bx(0.045, 0.05, 0.3, wood, 0, -0.02, -0.38));
  const barrel = cy(0.011, 0.013, 0.62, metal, 8);
  barrel.rotation.x = Math.PI / 2;
  barrel.position.set(0, 0.03, -0.55);
  g.add(barrel);
  // Zielfernrohr (6×): Mittelrohr, Objektiv- und Okularglocke, Türme, Montageringe, Linsen
  const SY = 0.082, SZ = -0.16;
  const tubeZ = (geo, z) => { const m = new THREE.Mesh(geo, metal); m.rotation.x = Math.PI / 2; m.position.set(0, SY, z); g.add(m); return m; };
  tubeZ(new THREE.CylinderGeometry(0.0165, 0.0165, 0.2, 14), SZ);
  tubeZ(new THREE.CylinderGeometry(0.0165, 0.026, 0.05, 14), SZ - 0.125); // Objektivglocke (vorne = -z)
  tubeZ(new THREE.CylinderGeometry(0.026, 0.026, 0.05, 16), SZ - 0.175);
  tubeZ(new THREE.CylinderGeometry(0.021, 0.0165, 0.03, 14), SZ + 0.115); // Okular
  tubeZ(new THREE.CylinderGeometry(0.022, 0.022, 0.055, 14), SZ + 0.157);
  const ring = lam(0x1c1d1f);
  for (const dz of [-0.065, 0.06]) {
    tubeZ(new THREE.CylinderGeometry(0.0195, 0.0195, 0.016, 14), SZ + dz).material = ring;
    g.add(bx(0.03, 0.026, 0.016, ring, 0, SY - 0.026, SZ + dz)); // Montagefuß
  }
  const tur = new THREE.Mesh(new THREE.CylinderGeometry(0.011, 0.011, 0.024, 12), ring);
  tur.position.set(0, SY + 0.024, SZ);
  g.add(tur);
  const tur2 = tur.clone();
  tur2.rotation.z = Math.PI / 2;
  tur2.position.set(0.024, SY, SZ);
  g.add(tur2);
  const lensMat = new THREE.MeshBasicMaterial({ color: 0x1a2a3a });
  const lens = new THREE.Mesh(new THREE.CircleGeometry(0.023, 16), lensMat);
  lens.position.set(0, SY, SZ - 0.201);
  lens.rotation.y = Math.PI;
  g.add(lens);
  const eyeLens = new THREE.Mesh(new THREE.CircleGeometry(0.019, 14), lensMat);
  eyeLens.position.set(0, SY, SZ + 0.185);
  g.add(eyeLens);
  const bolt = bx(0.05, 0.015, 0.015, metal, 0.04, 0.03, -0.06);
  g.add(bolt);
  const knob = new THREE.Mesh(new THREE.SphereGeometry(0.012, 8, 6), metal);
  knob.position.set(0.025, 0, 0);
  bolt.add(knob);
  g.userData.bolt = bolt;
  const guard = new THREE.Mesh(new THREE.TorusGeometry(0.03, 0.0035, 5, 14, Math.PI), metal);
  guard.rotation.set(0, Math.PI / 2, Math.PI);
  guard.position.set(0, -0.06, -0.045);
  g.add(guard);
  const trigger = bx(0.006, 0.03, 0.008, metal, 0, -0.07, -0.04);
  trigger.rotation.x = 0.35;
  g.add(trigger);
  g.userData.muzzle = new THREE.Vector3(0, 0.03, -0.88);
  return g;
}
function cameraModel() {
  const g = new THREE.Group();
  g.add(bx(0.15, 0.095, 0.06, lam(0x3a3a3e)));
  const lens = cy(0.032, 0.035, 0.06, lam(0x0d0d0e), 14);
  lens.rotation.x = Math.PI / 2;
  lens.position.set(0.02, -0.005, -0.05);
  g.add(lens);
  g.add(bx(0.04, 0.02, 0.03, lam(0x77787a), -0.045, 0.055, 0));
  return g;
}
export function trailcamModel() {
  const g = new THREE.Group();
  g.add(bx(0.16, 0.24, 0.1, lam(0x4a4a30)));
  g.add(bx(0.165, 0.06, 0.105, lam(0x34361f), 0, 0.05, 0));
  const lens = cy(0.03, 0.03, 0.02, lam(0x050505), 12);
  lens.rotation.x = Math.PI / 2;
  lens.position.set(0, 0.02, -0.055);
  g.add(lens);
  const led = new THREE.Mesh(new THREE.SphereGeometry(0.008, 6, 4), new THREE.MeshBasicMaterial({ color: 0xff2020 }));
  led.position.set(0.05, -0.07, -0.052);
  g.add(led);
  g.userData.led = led;
  return g;
}
export function trapModel() {
  const g = new THREE.Group();
  const metal = lam(0x5a5650);
  g.add(bx(0.5, 0.03, 0.12, metal));
  const j1 = new THREE.Mesh(new THREE.TorusGeometry(0.22, 0.015, 5, 16, Math.PI), metal);
  const j2 = j1.clone();
  j1.rotation.set(-Math.PI / 2, 0, 0);
  j2.rotation.set(-Math.PI / 2, 0, Math.PI);
  g.add(j1, j2);
  g.add(cy(0.06, 0.06, 0.02, metal, 10));
  g.userData.jaws = [j1, j2];
  return g;
}
export function baitModel() {
  const g = new THREE.Group();
  const meat = new THREE.Mesh(new THREE.DodecahedronGeometry(0.17, 0), lam(0x6d1e18));
  meat.scale.set(1.4, 0.6, 1);
  meat.position.y = 0.08;
  g.add(meat);
  const bone = cy(0.025, 0.025, 0.45, lam(0xd8d0bd), 6);
  bone.rotation.z = Math.PI / 2;
  bone.position.y = 0.1;
  g.add(bone);
  return g;
}
/** Lockruf-Lautsprecher auf einem Pflock (Belohnung der Försterei) */
export function lureModel() {
  const g = new THREE.Group();
  const post = cy(0.03, 0.04, 0.7, lam(0x4a3825), 6);
  post.position.y = 0.35;
  const box = bx(0.2, 0.24, 0.14, lam(0x3a4430), 0, 0.82, 0);
  const cone = new THREE.Mesh(new THREE.ConeGeometry(0.075, 0.07, 14, 1, true), lam(0x15171a, { side: THREE.DoubleSide }));
  cone.rotation.x = -Math.PI / 2;
  cone.position.set(0, 0.84, -0.09);
  const led = new THREE.Mesh(new THREE.SphereGeometry(0.01, 6, 4), new THREE.MeshBasicMaterial({ color: 0x40ff60 }));
  led.position.set(0.07, 0.92, -0.072);
  g.add(post, box, cone, led);
  g.userData.led = led;
  return g;
}

function flareModel() {
  const g = new THREE.Group();
  const s = cy(0.022, 0.022, 0.24, lam(0xb0281c), 8);
  s.rotation.x = Math.PI / 2;
  g.add(s);
  const cap = cy(0.024, 0.024, 0.04, lam(0x222222), 8);
  cap.rotation.x = Math.PI / 2;
  cap.position.z = -0.13;
  g.add(cap);
  return g;
}
function binocularModel() {
  const g = new THREE.Group();
  const m = lam(0x1d2220);
  for (const x of [-0.04, 0.04]) {
    const t = cy(0.028, 0.032, 0.13, m, 10);
    t.rotation.x = Math.PI / 2;
    t.position.x = x;
    g.add(t);
  }
  g.add(bx(0.05, 0.02, 0.05, m));
  return g;
}
function knockerModel() {
  const g = new THREE.Group();
  const s = cy(0.025, 0.035, 0.55, lam(0x6b4a2c), 7);
  s.rotation.x = Math.PI / 2 - 0.4;
  g.add(s);
  return g;
}

// ------- Hände (Halbfinger-Handschuhe + Jackenärmel, siehe hands.js) -------
const V3 = (x, y, z) => new THREE.Vector3(x, y, z);

function attachHands(models) {
  const add = (id, arms) => {
    const m = models[id];
    const s = m.scale.x;
    m.userData.arms = [];
    for (const a of arms) {
      // in "sichtbaren" Einheiten gebaut; die Skalierung des Modells wird ausgeglichen
      const arm = buildArm(a);
      arm.scale.setScalar(1 / s);
      m.add(arm);
      m.userData.arms.push(arm);
    }
  };
  // at = Handflächenmitte, fwd = Fingerrichtung (gestreckt), up = Handrücken, elbow bleibt vor der Kamera
  add("rifle", [
    { at: V3(0.043, -0.02, 0.075), fwd: V3(0, -0.25, -1), up: V3(1, 0.22, 0), elbow: V3(0.2, -0.32, 0.33), side: 1, pose: GRIPS.trigger },
    { at: V3(0.002, -0.06, -0.33), fwd: V3(0.8, 0.05, -0.5), up: V3(-0.25, -1, 0), elbow: V3(-0.22, -0.34, -0.12), side: -1, pose: GRIPS.cradle },
  ]);
  add("camera", [
    { at: V3(0.094, -0.02, 0.012), fwd: V3(-0.1, 0.45, -0.9), up: V3(1, 0, 0.2), elbow: V3(0.22, -0.34, 0.1), side: 1, pose: GRIPS.shutter },
    { at: V3(-0.094, -0.022, 0.012), fwd: V3(0.1, 0.45, -0.9), up: V3(-1, 0, 0.2), elbow: V3(-0.22, -0.34, 0.1), side: -1, pose: GRIPS.wrap },
  ]);
  add("binoculars", [
    { at: V3(0.084, -0.004, 0.03), fwd: V3(-0.25, 0.9, -0.35), up: V3(1, 0.2, 0.1), elbow: V3(0.2, -0.34, 0.12), side: 1, pose: GRIPS.wrap },
    { at: V3(-0.084, -0.004, 0.03), fwd: V3(0.25, 0.9, -0.35), up: V3(-1, 0.2, 0.1), elbow: V3(-0.2, -0.34, 0.12), side: -1, pose: GRIPS.wrap },
  ]);
  add("flare", [{ at: V3(0.04, -0.03, 0.01), fwd: V3(-0.1, 1, -0.1), up: V3(1, 0.1, 0), elbow: V3(0.15, -0.34, 0.2), side: 1, pose: GRIPS.fist }]);
  add("knocker", [{ at: V3(0.042, 0.03, 0.14), fwd: V3(0, 0.92, -0.39), up: V3(1, 0, 0), elbow: V3(0.15, -0.3, 0.38), side: 1, pose: GRIPS.fist }]);
  add("bait", [{ at: V3(0.03, -0.05, -0.02), fwd: V3(-0.1, 0.3, -0.95), up: V3(0, -1, 0.3), elbow: V3(0.15, -0.36, 0.2), side: 1, pose: GRIPS.palmUp }]);
  add("trailcam", [{ at: V3(0.084, -0.04, 0.01), fwd: V3(-0.1, 0.45, -0.9), up: V3(1, 0, 0.2), elbow: V3(0.2, -0.38, 0.15), side: 1, pose: GRIPS.wrap }]);
}

// ------------------------------------------------------------------
export class Items {
  constructor(camera, scene) {
    this.camera = camera;
    this.scene = scene;
    this.sel = 0;
    this.counts = { trailcam: 3, trap: 2, bait: 3, flare: 3, meat: 0, lure: 0, plaster: 2 };
    this.pelts = 0;
    this.mag = 5;
    this.reserve = 20;
    this.cool = 0;
    this.reloading = 0;
    this.aiming = false;
    this.camNum = 0;
    this.creaturePhotos = 0;
    this.lastCreaturePhoto = -99;
    this.swap = 0;
    this.useAnim = 0;

    this.vm = new THREE.Group();
    camera.add(this.vm);
    this.models = {
      rifle: rifleModel(), camera: cameraModel(), trailcam: trailcamModel(), trap: trapModel(),
      bait: baitModel(), flare: flareModel(), binoculars: binocularModel(), knocker: knockerModel(),
      lure: lureModel(),
    };
    for (const [id, m] of Object.entries(this.models)) {
      m.visible = false;
      m.traverse((o) => { if (o.isMesh) { o.castShadow = false; o.receiveShadow = false; } });
      this.vm.add(m);
    }
    this.models.rifle.scale.setScalar(0.85);
    this.models.trap.scale.setScalar(0.5);
    this.models.trap.rotation.x = 0.9;
    this.models.trailcam.scale.setScalar(0.8);
    this.models.bait.scale.setScalar(0.7);
    this.models.lure.scale.setScalar(0.45);
    attachHands(this.models);

    // vorab angelegte Lichter (konstante Anzahl -> keine Shader-Neukompilierung)
    this.muzzleLight = new THREE.PointLight(0xffc27a, 0, 25, 2);
    camera.add(this.muzzleLight);
    this.muzzleLight.position.set(0.2, -0.1, -1);
    // Kamerablitz nutzt dasselbe Licht wie das Mündungsfeuer (jede Lichtquelle kostet in jedem Shader)
    this.photoLight = this.muzzleLight;
    this.irLight = new THREE.PointLight(0xffffff, 0, 45, 1.2);
    scene.add(this.irLight);
    this.flareLights = [0, 1, 2].map(() => {
      const l = new THREE.PointLight(0xff3a22, 0, 34, 1.5);
      scene.add(l);
      return { light: l, used: false };
    });
    this.flareGlowTex = glowTexture("rgba(255,70,40,1)");
    this.muzzleSprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowTexture("rgba(255,200,120,1)"), color: new THREE.Color(4, 3.4, 2.6), blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, fog: false }));
    this.muzzleSprite.scale.setScalar(0.35);
    this.muzzleSprite.visible = false;
    this.models.rifle.add(this.muzzleSprite);
    this.muzzleSprite.position.copy(this.models.rifle.userData.muzzle);

    this.thrown = [];
    this.rt = new THREE.WebGLRenderTarget(256, 144);
    this.pcam = new THREE.PerspectiveCamera(62, 16 / 9, 0.1, 260);
    this.pcam.layers.enable(1);
    this.updateModelVisibility();
  }

  get slot() { return SLOTS[this.sel]; }

  countLabel(id) {
    if (id === "rifle") return `${this.mag}/${this.reserve}`;
    if (id === "bait") return this.counts.meat > 0 ? `${this.counts.meat}F+${this.counts.bait}` : `${this.counts.bait}`;
    if (id in this.counts) return `${this.counts[id]}`;
    return "";
  }

  select(i) {
    if (i === this.sel || i < 0 || i >= SLOTS.length) return;
    this.lastSel = this.sel; // [Q] springt zurück
    this.sel = i;
    this.swap = 1;
    this.aiming = false;
    this.reloading = 0;
    this.updateModelVisibility();
    G.audio.click(0.5);
  }

  updateModelVisibility() {
    for (const [id, m] of Object.entries(this.models)) m.visible = id === this.slot.id;
  }

  addAmmo(n) {
    this.reserve = Math.min(MAX.reserve + 10, this.reserve + n);
    G.hud.note(`+${n} ${L("Patronen", "rounds")}.`);
    G.audio.click();
  }

  restock() {
    // Lieferung der Försterei (per Funk bestellt) hat Vorrang
    if (G.progress?.collectDelivery()) return;
    if (G.crateReadyDay > G.day) {
      G.hud.note(L("Die Kiste ist leer. Morgen früh kommt Nachschub.", "The crate is empty. More supplies arrive tomorrow morning."));
      return;
    }
    G.crateReadyDay = G.day + 1;
    this.reserve = Math.max(this.reserve, MAX.reserve);
    G.player.battery = 100;
    for (const k of ["trailcam", "trap"]) {
      const placed = G.placed.filter((p) => p.type === k && !p.broken).length;
      this.counts[k] = Math.max(this.counts[k], MAX[k] - placed);
    }
    this.counts.bait = Math.max(this.counts.bait, MAX.bait);
    this.counts.flare = Math.max(this.counts.flare, MAX.flare);
    this.counts.plaster = Math.max(this.counts.plaster || 0, 2);
    if (G.camp) G.camp.cans = Math.max(G.camp.cans, 1);
    G.hud.note(L("Ausrüstung aufgefüllt: Munition, Batterien, Köder, Fackeln, Gips, 1 Benzinkanister.", "Equipment restocked: ammo, batteries, bait, flares, plaster, 1 fuel can."));
    G.audio.click();
  }

  rest() {
    const t = G.time % 24;
    if (!(t >= 6 && t < 18.5)) {
      G.hud.note(L("Nachts schläft hier draußen niemand.", "Nobody sleeps out here at night."));
      return;
    }
    if (G.creature.distanceToPlayer() < 70) {
      G.hud.note(L("Du kannst nicht ruhen... irgendetwas ist ganz in der Nähe.", "You can't rest... something is very close."));
      return;
    }
    G.hud.fadeOut(() => {
      G.time = Math.floor(G.time / 24) * 24 + 19;
      G.player.health = 100;
      G.player.stamina = 100;
      G.hud.note(L("Du wachst auf. Die Sonne geht bald unter.", "You wake up. The sun will set soon."));
    });
  }

  // ---------- Hauptschleife ----------
  update(dt) {
    const canAct = G.overlay == null && !G.player.dead;
    if (canAct) {
      for (let i = 0; i < SLOTS.length; i++) if (Input.hit("Digit" + (i + 1))) this.select(i);
      if (Input.wheel) this.select((this.sel + Input.wheel + SLOTS.length) % SLOTS.length);
      if (Input.hit("KeyQ")) this.select(this.lastSel ?? (this.sel === 0 ? 1 : 0)); // schnell zur vorigen Ausrüstung
    }
    this.cool = Math.max(0, this.cool - dt);
    this.swap = Math.max(0, this.swap - dt * 4);
    this.useAnim = Math.max(0, this.useAnim - dt * 3);

    const id = this.slot.id;
    const rmb = canAct && Input.mouse.has(2);
    const lmbHit = canAct && Input.clicked.has(0);
    const lmbHeld = canAct && Input.mouse.has(0);

    this.aiming = false;
    G.player.fovTarget = SETTINGS.fov;
    G.hud.setBinocular(false);
    const wasScoped = this.scoped;

    if (id === "rifle") {
      this.aiming = rmb && this.reloading <= 0;
      this.updateScope(dt);
      if (this.aiming) G.player.fovTarget = this.scoped ? 12 : SETTINGS.fov * 0.7;
      if (this.reloading > 0) {
        this.reloading -= dt;
        if (this.reloading <= 0) {
          const n = Math.min(5 - this.mag, this.reserve);
          this.mag += n;
          this.reserve -= n;
          G.audio.click(0.8);
        }
      } else if (canAct && Input.hit("KeyR") && this.mag < 5 && this.reserve > 0) {
        this.reloading = 2.0;
        G.audio.reload(Math.min(5 - this.mag, this.reserve));
      } else if (lmbHit && this.cool <= 0) {
        if (this.mag > 0) this.fire();
        else if (this.reserve > 0) { this.reloading = 2.0; G.audio.reload(Math.min(5, this.reserve)); } // leer: automatisch nachladen
        else { G.audio.dryFire(); this.cool = 0.3; G.hud.note(L("Keine Munition mehr. Nachschub an der Kiste im Camp.", "Out of ammo. More at the crate in camp."), 4); }
      }
    } else if (id === "camera") {
      if (lmbHit && this.cool <= 0) this.takePhoto();
    } else if (id === "binoculars") {
      if (rmb || lmbHeld) { G.player.fovTarget = 13; G.hud.setBinocular(true); }
    } else if (id === "knocker") {
      if (lmbHit && this.cool <= 0) {
        this.cool = 7;
        this.useAnim = 1;
        G.audio.knock(G.player.pos.clone().setY(G.player.pos.y + 1.5), 3, 1.0, 0.05);
        G.creature.hearKnock(G.player.pos);
      }
    } else if (id === "flare") {
      if (lmbHit && this.cool <= 0 && this.counts.flare > 0) this.throwFlare();
    } else if (["trailcam", "trap", "bait", "lure"].includes(id)) {
      if (lmbHit && this.cool <= 0) this.place(id);
    }

    if (id !== "rifle") this.updateScope(dt);
    if (this.scoped !== wasScoped) G.audio.scope?.(this.scoped);

    // Lichtblitze abklingen lassen
    this.muzzleLight.intensity = Math.max(0, this.muzzleLight.intensity - dt * 850);
    this.muzzleSprite.visible = this.muzzleLight.intensity > 5;

    this.updateInteract(canAct);
    this.updatePlaced(dt);
    this.updateFlares(dt);
    this.updateViewmodel(dt);
  }

  // ---------- Zielfernrohr ----------
  /** Anlegen (aimK 0..1), Scope-Ansicht ab 85 %, Atem-Schwanken, Atem anhalten mit Shift */
  updateScope(dt) {
    const p = G.player;
    const want = this.aiming && this.slot.id === "rifle";
    this.aimK = clamp((this.aimK || 0) + (want ? dt * 4 : -dt * 7), 0, 1);
    this.scoped = this.aimK > 0.85;
    this.vm.visible = !this.scoped;
    // Atem anhalten: ruhiger, aber nur ~5 s, danach zittert es
    const holdKey = this.scoped && Input.down("ShiftLeft") && p.stamina > 4;
    this.breathHold = holdKey ? (this.breathHold || 0) + dt : Math.max(0, (this.breathHold || 0) - dt * 1.5);
    if (holdKey) p.stamina = Math.max(0, p.stamina - dt * 9);
    if (!holdKey && (this.breathHold || 0) > 4.5) this.breathHold = 4.5;
    this.swayT = (this.swayT || 0) + dt;
    const t = this.swayT;
    const move = Math.min(1, Math.hypot(p.vel.x, p.vel.z) / 3);
    let amp = 0.0011 + move * 0.004 + (1 - p.stamina / 100) * 0.0016 + (p.health < 40 ? 0.001 : 0);
    if (holdKey) amp *= this.breathHold < 4 ? 0.18 : 0.18 + (this.breathHold - 4) * 0.9;
    const k = this.aimK;
    const sx = (Math.sin(t * 0.83) + Math.sin(t * 2.17 + 1.3) * 0.35) * amp;
    const sy = (Math.sin(t * 1.21 + 0.7) * 0.7 + Math.sin(t * 1.65) * 0.55) * amp; // Atemzyklus
    const tremor = holdKey && this.breathHold > 4 ? (Math.random() - 0.5) * amp * 0.6 : 0;
    p.aimSwayX = (sx + tremor) * k;
    p.aimSwayY = (sy + tremor) * k;
    G.hud.setScope(this.scoped ? Math.min(1, (this.aimK - 0.85) / 0.15) : 0, p.aimSwayX, p.aimSwayY, holdKey);
  }

  // ---------- Gewehr ----------
  fire() {
    this.fireT = 0;
    this.mag--;
    this.cool = 1.15;
    G.stats.shots++;
    G.player.recoil = this.scoped ? 0.7 : 1;
    G.audio.boltCycle?.(0.3);
    G.player.shake = Math.max(G.player.shake, 0.35);
    this.muzzleLight.color.setHex(0xffc27a);
    this.muzzleLight.distance = 25;
    this.muzzleLight.intensity = 120;
    this.muzzleSprite.material.rotation = Math.random() * 6;
    G.audio.gunshot();
    G.creature.hearNoise(G.player.pos, 500, "shot");
    G.wildlife.scare(G.player.pos, 120);
    G.birds?.scare(G.player.pos, 160);

    const origin = this.camera.getWorldPosition(new THREE.Vector3());
    const dir = this.camera.getWorldDirection(new THREE.Vector3());
    const spread = this.scoped ? 0.0005 : this.aiming ? 0.003 : 0.018;
    dir.x += (Math.random() - 0.5) * spread;
    dir.y += (Math.random() - 0.5) * spread;
    dir.z += (Math.random() - 0.5) * spread;
    dir.normalize();

    const spheres = [...G.creature.hitSpheres(), ...G.wildlife.hitSpheres()];
    let best = null, bestT = 400;
    const oc = new THREE.Vector3();
    for (const s of spheres) {
      oc.subVectors(origin, s.center);
      const b = oc.dot(dir);
      const c = oc.lengthSq() - s.r * s.r;
      const disc = b * b - c;
      if (disc < 0) continue;
      const t = -b - Math.sqrt(disc);
      if (t > 0 && t < bestT) { bestT = t; best = s; }
    }
    if (best) {
      const hit = origin.clone().addScaledVector(dir, bestT);
      if (!lineBlocked(origin.x, origin.y, origin.z, hit.x, hit.y, hit.z, 0)) {
        G.stats.hits++;
        best.onHit(best.dmg * (G.progress?.bigCaliber ? 1.7 : 1), best.part, hit);
        return;
      }
    }
  }

  // ---------- Kamera ----------
  takePhoto() {
    this.photoT = 0;
    this.cool = 1.4;
    this.photoLight.color.setHex(0xe8f0ff);
    this.photoLight.distance = 40;
    this.photoLight.intensity = 260;
    G.audio.shutter();
    G.hud.flash();
    G.stats.photos++;
    const origin = this.camera.getWorldPosition(new THREE.Vector3());
    const dir = this.camera.getWorldDirection(new THREE.Vector3());
    const results = [];

    const cr = G.creature;
    if (cr.alive) {
      const info = cr.visibilityFrom(origin, dir, 24, true);
      if (info.visible && info.dist < 70) {
        cr.onPhotographed(info.dist);
        if (G.clock - this.lastCreaturePhoto > 25 && this.creaturePhotos < 3) {
          this.lastCreaturePhoto = G.clock;
          this.creaturePhotos++;
          results.push({ text: L(`Foto: Der Hohle (${Math.round(info.dist)} m)`, `Photo: the Hollow One (${Math.round(info.dist)} m)`), points: 6 });
          G.stats.sightings++;
        } else {
          results.push({ text: L("Noch ein Foto vom Hohlen", "Another photo of the Hollow One"), points: 0 });
        }
      }
    }
    results.push(...G.clues.photoCheck(origin, dir));

    const label = results.length ? results.map((r) => r.text).join(" · ") : L("Nichts Besonderes", "Nothing special");
    G.requestCapture((canvas) => {
      G.photos.unshift({ url: canvas.toDataURL("image/jpeg", 0.8), label, time: G.time, day: G.day });
      if (G.photos.length > 24) G.photos.pop();
    });
    let gained = 0;
    for (const r of results) if (r.points > 0) { G.addEvidence(r.text, r.points); gained += r.points; }
    if (!gained) G.hud.note(results.length ? label : L("Foto gespeichert. Nichts Ungewöhnliches darauf.", "Photo saved. Nothing unusual on it."));
  }

  // ---------- Platzieren ----------
  placePoint(dist = 2.2) {
    const p = G.player;
    const x = p.pos.x - Math.sin(p.yaw) * dist;
    const z = p.pos.z - Math.cos(p.yaw) * dist;
    return new THREE.Vector3(x, groundAt(x, z, p.pos.y), z);
  }

  place(type) {
    const useMeat = type === "bait" && this.counts.meat > 0; // Fleisch zuerst: viel stärkerer Köder
    if ((useMeat ? this.counts.meat : this.counts[type]) <= 0) {
      G.hud.note(type === "lure" ? L("Noch kein Lockruf. Die Försterei schickt einen ab 12 gemeldeten Beweispunkten (Funkgerät im Bauwagen).", "No lure call yet. The forestry office sends one from 12 reported evidence points (radio in the trailer).")
        : L(`Keine ${this.slot.name} mehr. Hol Nachschub im Camp.`, `No ${this.slot.name.toLowerCase()} left. Get more at camp.`));
      this.cool = 0.5;
      return;
    }
    const pos = this.placePoint(type === "trailcam" ? 1.4 : 2.0);
    this.camNum += type === "trailcam" ? 1 : 0;
    const obj = this.spawnPlaced(type, pos, G.player.yaw, { strong: useMeat, num: this.camNum });
    if (useMeat) this.counts.meat--;
    else this.counts[type]--;
    this.cool = 0.6;
    this.useAnim = 1;
    G.audio.place(type);
    const names = {
      trailcam: L(`Wildkamera ${obj.num} aufgestellt.`, `Trail camera ${obj.num} set up.`),
      trap: G.progress?.heavyTrap ? L("Schweres Fangeisen gespannt.", "Heavy leg-hold trap set.") : L("Bärenfalle gespannt.", "Bear trap set."),
      bait: (useMeat ? L("Frisches Fleisch ausgelegt. Der Geruch lockt es schon in der Dämmerung – und von weit her.", "Fresh meat put out. The smell draws it in already at dusk – and from far away.") : L("Dosenköder ausgelegt. Nachts lockt der Geruch.", "Canned bait put out. At night the smell draws it in."))
        + (G.player.inCamp ? L(" Aber so nah am Feuer traut es sich nicht heran.", " But this close to the fire it won't dare come near.") : ""),
      lure: L("Lockruf aufgestellt. Nachts ruft er alle paar Minuten in den Wald.", "Lure call set up. At night it calls into the forest every few minutes."),
    };
    G.hud.note(names[type]);
    G.progress?.onPlace(type, obj);
  }

  /** Platziertes Objekt erzeugen (auch beim Laden eines Spielstands) */
  spawnPlaced(type, pos, yaw, o = {}) {
    let mesh, obj;
    if (type === "trailcam") {
      mesh = new THREE.Group();
      const post = cy(0.04, 0.05, 1.0, lam(0x4a3825), 6);
      post.position.y = 0.5;
      const cam = trailcamModel();
      cam.position.y = 1.05;
      mesh.add(post, cam);
      obj = { type, num: o.num, cool: 0, led: cam.userData.led, lens: new THREE.Vector3(), nightHit: -1, broken: false, scan: 0 };
    } else if (type === "trap") {
      mesh = trapModel();
      mesh.position.y = 0.02;
      obj = { type, armed: true, jaws: mesh.userData.jaws };
    } else if (type === "lure") {
      mesh = lureModel();
      obj = { type, callT: 4, led: mesh.userData.led };
    } else {
      mesh = baitModel();
      if (o.strong) mesh.scale.set(1.6, 1.3, 1.6);
      obj = { type, eaten: false, placedAt: o.placedAt ?? G.clock, strong: !!o.strong };
    }
    const g = new THREE.Group();
    g.add(mesh);
    g.position.copy(pos);
    g.rotation.y = yaw;
    g.traverse((m) => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; } });
    this.scene.add(g);
    obj.group = g;
    obj.pos = pos;
    obj.yaw = yaw;
    G.placed.push(obj);
    // gespeicherter Zustand
    if (o.broken && type === "trailcam") {
      obj.broken = true;
      g.children[0].rotation.z = 1.3;
      g.children[0].position.y = 0.1;
    }
    if (o.armed === false && type === "trap") {
      obj.armed = false;
      obj.jaws[0].rotation.set(0, 0, 0);
      obj.jaws[1].rotation.set(0, 0, 0);
      obj.jaws[0].position.z = -0.012;
      obj.jaws[1].position.z = 0.012;
    }
    if (o.eaten && type === "bait") { obj.eaten = true; mesh.visible = false; }
    return obj;
  }

  pickUp(obj) {
    this.scene.remove(obj.group);
    G.placed.splice(G.placed.indexOf(obj), 1);
    if (obj.type === "trailcam" && obj.broken) { G.hud.note(L("Die Wildkamera ist zerstört.", "The trail camera is destroyed.")); return; }
    if (obj.type === "bait" && obj.eaten) return;
    if (obj.type === "bait" && obj.strong) this.counts.meat++;
    else this.counts[obj.type]++;
    G.audio.click();
    G.hud.note(`${SLOTS.find((s) => s.id === obj.type).name} eingesammelt.`);
  }

  updatePlaced(dt) {
    for (const o of G.placed) {
      if (o.type === "trailcam") {
        if (o.broken) { o.led.visible = false; continue; }
        o.led.visible = Math.sin(G.clock * 3 + o.num) > 0.85;
        o.cool -= dt;
        o.scan -= dt;
        if (o.cool > 0 || o.scan > 0) continue;
        o.scan = 0.3;
        o.lens.set(o.pos.x, o.pos.y + 1.05, o.pos.z);
        const fwd = { x: -Math.sin(o.yaw), z: -Math.cos(o.yaw) };
        const targets = [];
        if (G.creature.alive) targets.push({ p: G.creature.pos, h: 1.9, who: "creature" });
        for (const a of G.wildlife.animals) if (a.alive) targets.push({ p: a.pos, h: 0.8, who: a.kind });
        for (const t of targets) {
          const dx = t.p.x - o.pos.x, dz = t.p.z - o.pos.z;
          const d = Math.hypot(dx, dz);
          if (d > 22 || d < 1) continue;
          const dot = (dx * fwd.x + dz * fwd.z) / d;
          if (dot < 0.82) continue;
          if (lineBlocked(o.lens.x, o.lens.y, o.lens.z, t.p.x, t.p.y + t.h, t.p.z, 0.4)) continue;
          this.trailCapture(o, t);
          break;
        }
      } else if (o.type === "lure") {
        // nachts ruft der Lautsprecher in Abständen – der Hohle kommt nachsehen
        const active = nightFactor() > 0.35;
        o.led.visible = active && Math.sin(G.clock * 4) > 0;
        if (!active) continue;
        o.callT -= dt;
        if (o.callT <= 0) {
          o.callT = 45 + Math.random() * 35;
          const p = o.pos.clone().setY(o.pos.y + 0.9);
          G.audio.knock(p, 3, 0.9, 0, true);
          setTimeout(() => G.audio.howl(p, 0.72), 2200);
          G.creature.hearNoise(o.pos, 650, "lure");
        }
      } else if (o.type === "trap" && o.armed) {
        const p = G.player.pos;
        if (Math.hypot(p.x - o.pos.x, p.z - o.pos.z) < 0.45) {
          this.snapTrap(o);
          G.player.damage(25);
          G.hud.note(L("Au! Du bist in deine eigene Falle getreten.", "Ouch! You stepped into your own trap."));
        }
      }
    }
  }

  snapTrap(o) {
    o.armed = false;
    o.jaws[0].rotation.set(0, 0, 0);
    o.jaws[1].rotation.set(0, 0, 0);
    o.jaws[0].position.z = -0.012;
    o.jaws[1].position.z = 0.012;
    G.audio.trapSnap(o.pos);
  }

  /** Bild aus Sicht einer Wildkamera (IR-Nachtsicht) in eine Canvas rendern. Wird auch vom Monitor genutzt. */
  renderCamCanvas(o, cv, live = false) {
    const W = 256, H = 144;
    const r = G.renderer;
    const pc = this.pcam;
    o.lens.set(o.pos.x, o.pos.y + 1.05, o.pos.z);
    pc.position.copy(o.lens);
    pc.lookAt(o.lens.x - Math.sin(o.yaw) * 10, o.lens.y - 0.3, o.lens.z - Math.cos(o.yaw) * 10);
    pc.updateMatrixWorld();
    this.irLight.position.copy(o.lens);
    this.irLight.intensity = 260 * smoothstep(0.3, 0.8, nightFactor()); // IR-Strahler nur bei Dunkelheit
    const vmWas = this.vm.visible;
    this.vm.visible = false;
    const auto = r.shadowMap.autoUpdate;
    if (live) r.shadowMap.autoUpdate = false; // Live-Bild: Schatten nicht neu berechnen (spart viel Zeit)
    const old = r.getRenderTarget();
    r.setRenderTarget(this.rt);
    r.render(this.scene, pc);
    r.setRenderTarget(old);
    r.shadowMap.autoUpdate = auto;
    this.vm.visible = vmWas;
    this.irLight.intensity = 0;
    const buf = this._camBuf || (this._camBuf = new Uint8Array(W * H * 4));
    r.readRenderTargetPixels(this.rt, 0, 0, W, H, buf);
    cv.width = W; cv.height = H;
    const ctx = cv.getContext("2d");
    const img = ctx.createImageData(W, H);
    const night = nightFactor() > 0.5;
    for (let y = 0; y < H; y++) {
      for (let x = 0; x < W; x++) {
        const si = ((H - 1 - y) * W + x) * 4, di = (y * W + x) * 4;
        let l = (buf[si] * 0.3 + buf[si + 1] * 0.59 + buf[si + 2] * 0.11) / 255;
        l = Math.pow(l, 1 / 2.2) * (night ? 1.6 : 1.1);
        l += (Math.random() - 0.5) * 0.08;
        const v = clamp(l, 0, 1) * 255;
        if (night) { img.data[di] = v * 0.85; img.data[di + 1] = v; img.data[di + 2] = v * 0.82; }
        else {
          // Renderziel ist linear -> Gamma für die Anzeige, leicht entsättigt wie eine billige Wildkamera
          const g = (c) => Math.pow(c / 255, 1 / 2.2) * 255 * 1.15;
          const rr = g(buf[si]), gg = g(buf[si + 1]), bb = g(buf[si + 2]);
          const m = (rr + gg + bb) / 3;
          img.data[di] = clamp(m + (rr - m) * 0.7, 0, 255);
          img.data[di + 1] = clamp(m + (gg - m) * 0.7, 0, 255);
          img.data[di + 2] = clamp(m + (bb - m) * 0.7, 0, 255);
        }
        img.data[di + 3] = 255;
      }
    }
    ctx.putImageData(img, 0, 0);
    ctx.font = "10px monospace";
    ctx.fillStyle = "rgba(255,255,255,0.85)";
    ctx.fillText(L(`CAM${o.num}  TAG ${G.day}  ${fmtTime(G.time)}  ${night ? "IR" : ""}${live ? "  LIVE" : ""}`, `CAM${o.num}  DAY ${G.day}  ${fmtTime(G.time)}  ${night ? "IR" : ""}${live ? "  LIVE" : ""}`), 6, H - 6);
    return cv;
  }

  trailCapture(o, target) {
    o.cool = 18;
    const cv = this.renderCamCanvas(o, document.createElement("canvas"));
    const shotUrl = cv.toDataURL("image/jpeg", 0.85);
    G.camShots.unshift({ url: shotUrl, label: L(`Wildkamera ${o.num} – Tag ${G.day}, ${fmtTime(G.time)}`, `Trail camera ${o.num} – day ${G.day}, ${fmtTime(G.time)}`) });
    if (G.camShots.length > 20) G.camShots.pop();
    // Bild direkt als kleines Funkbild einblenden (alle Aufnahmen später im Tagebuch [Tab])
    G.hud.showCamShot?.(shotUrl, `WILDKAMERA ${o.num} · ${fmtTime(G.time)}`);
    G.hud.note(L(`Wildkamera ${o.num} hat etwas fotografiert. Alle Aufnahmen: Tagebuch [Tab].`, `Trail camera ${o.num} took a picture. All pictures: journal [Tab].`));
    G.audio.beep();
    o.lastTrig = G.clock;
    if (target.who === "creature") G.progress?.onCamCreature(o);
    if (target.who === "creature" && o.nightHit !== G.nights) {
      o.nightHit = G.nights;
      G.addEvidence(L(`Wildkamera ${o.num}: große, aufrechte Gestalt`, `Trail camera ${o.num}: large, upright figure`), 4);
    }
  }

  // ---------- Fackeln ----------
  throwFlare() {
    this.counts.flare--;
    this.cool = 1;
    this.useAnim = 1;
    const origin = this.camera.getWorldPosition(new THREE.Vector3());
    const dir = this.camera.getWorldDirection(new THREE.Vector3());
    const mesh = flareModel();
    mesh.scale.setScalar(1.6);
    mesh.position.copy(origin).addScaledVector(dir, 0.6);
    this.scene.add(mesh);
    const glow = new THREE.Sprite(new THREE.SpriteMaterial({ map: this.flareGlowTex, color: new THREE.Color(3.5, 3, 3), blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, fog: false }));
    glow.scale.setScalar(2.2);
    mesh.add(glow);
    let slot = this.flareLights.find((s) => !s.used);
    if (!slot) {
      const oldest = G.flares.find((f) => f.slot);
      if (oldest) this.extinguish(oldest);
      slot = this.flareLights.find((s) => !s.used);
    }
    slot.used = true;
    const f = {
      mesh, glow, slot, pos: mesh.position,
      vel: dir.clone().multiplyScalar(15).add(new THREE.Vector3(0, 3.5, 0)),
      life: 60, resting: false,
    };
    G.flares.push(f);
    G.audio.flare(f.pos);
    G.hud.note(L("Leuchtfackel geworfen. Licht hält es auf Abstand.", "Flare thrown. Light keeps it at a distance."));
  }

  extinguish(f) {
    if (f.slot) { f.slot.used = false; f.slot.light.intensity = 0; f.slot = null; }
    this.scene.remove(f.mesh);
    G.flares.splice(G.flares.indexOf(f), 1);
  }

  updateFlares(dt) {
    for (const f of [...G.flares]) {
      f.life -= dt;
      if (f.life <= 0) { this.extinguish(f); continue; }
      if (!f.resting) {
        f.vel.y -= 15 * dt;
        f.pos.addScaledVector(f.vel, dt);
        f.mesh.rotation.x += dt * 8;
        const g = heightAt(f.pos.x, f.pos.z) + 0.05;
        if (f.pos.y < g) {
          f.pos.y = g;
          f.vel.multiplyScalar(0.35);
          f.vel.y = Math.abs(f.vel.y) * 0.25;
          if (f.vel.length() < 0.6) { f.resting = true; f.mesh.rotation.set(0, Math.random() * 6, 0); }
        }
      }
      const fl = 0.75 + Math.random() * 0.25;
      const fade = Math.min(1, f.life / 6);
      f.slot.light.position.set(f.pos.x, f.pos.y + 0.5, f.pos.z);
      f.slot.light.intensity = 45 * fl * fade;
      f.glow.scale.setScalar((1.8 + Math.random() * 0.6) * fade);
    }
  }

  nearFlare(pos, r) {
    return G.flares.some((f) => Math.hypot(f.pos.x - pos.x, f.pos.z - pos.z) < r);
  }

  // ---------- Interaktion ----------
  updateInteract(canAct) {
    const cam = this.camera.getWorldPosition(new THREE.Vector3());
    const dir = this.camera.getWorldDirection(new THREE.Vector3());
    let best = null, bestScore = 1e9;
    const consider = (pos, label, use, range = 2.6) => {
      if (!label) return;
      const dx = pos.x - cam.x, dy = pos.y - cam.y, dz = pos.z - cam.z;
      const d = Math.hypot(dx, dy, dz);
      if (d > range) return;
      const dot = (dx * dir.x + dy * dir.y + dz * dir.z) / (d || 1);
      if (dot < 0.8 && d > 1.3) return;
      const score = d * (2 - dot);
      if (score < bestScore) { bestScore = score; best = { label, use }; }
    };
    for (const it of G.world.interactables) consider(it.pos, it.label(), it.use, 3);
    for (const o of G.placed) {
      const names = { trailcam: L(`Wildkamera ${o.num} abbauen`, `Take down trail camera ${o.num}`), trap: o.armed ? L("Falle aufheben", "Pick up trap") : L("Zugeschnappte Falle aufheben", "Pick up sprung trap"), bait: o.eaten ? L("Reste", "Leftovers") : o.strong ? L("Fleisch aufheben", "Pick up meat") : L("Köder aufheben", "Pick up bait"), lure: L("Lockruf abbauen", "Take down lure call") };
      const p = o.pos.clone();
      p.y += o.type === "trailcam" ? 1.0 : 0.1;
      consider(p, o.broken ? L("Zerstörte Wildkamera entfernen", "Remove destroyed trail camera") : names[o.type], () => this.pickUp(o));
    }
    for (const c of G.clues.interactables()) consider(c.pos, c.label, c.use, 3.2);
    for (const c of G.wildlife.interactables?.() || []) consider(c.pos, c.label, c.use, 3);
    for (const c of G.camp?.interactables() || []) consider(c.pos, c.label, c.use, 3.2);
    for (const c of G.hunt?.interactables() || []) consider(c.pos, c.label, c.use, c.range || 3);
    for (const c of G.story?.interactables() || []) consider(c.pos, c.label, c.use, 3);
    G.hud.setPrompt(best && canAct ? best.label : null);
    if (best && canAct && Input.hit("KeyE")) best.use();
  }

  // ---------- Viewmodel ----------
  updateViewmodel(dt) {
    const id = this.slot.id;
    const m = this.models[id];
    const p = G.player;
    const hs = Math.hypot(p.vel.x, p.vel.z);
    const bob = Math.sin(p.bob * 2) * 0.012 * Math.min(1, hs / 3);
    const bobX = Math.cos(p.bob) * 0.01 * Math.min(1, hs / 3);
    this.swayX = lerp(this.swayX || 0, -Input.mdx * 0.0006, Math.min(1, dt * 8));
    this.swayY = lerp(this.swayY || 0, Input.mdy * 0.0006, Math.min(1, dt * 8));
    const base = {
      rifle: [0.2, -0.22, -0.42], camera: [0.13, -0.2, -0.42], trailcam: [0.17, -0.2, -0.42],
      trap: [0.2, -0.26, -0.45], bait: [0.2, -0.22, -0.4], flare: [0.17, -0.19, -0.38],
      binoculars: [0.0, -0.17, -0.3], knocker: [0.2, -0.2, -0.5], lure: [0.18, -0.5, -0.45],
    }[id] || [0.2, -0.22, -0.42];
    let [x, y, z] = base;
    if (id === "rifle" && this.aiming) { x = 0; y = -0.0697; z = -0.25; } // Okular vors Auge
    if (id === "binoculars" && p.fovTarget < 20) { y = -0.05; z = -0.12; }
    if (id === "rifle" && this.reloading > 0) { y -= 0.02; x -= 0.08; z += 0.04; }
    y -= this.swap * 0.3;
    const target = this.vmTarget || (this.vmTarget = new THREE.Vector3());
    target.set(x + bobX + this.swayX, y + bob + this.swayY, z + p.recoil * 0.06);
    m.position.lerp(target, Math.min(1, dt * 14));
    if (id === "rifle") {
      // Nachladen: Gewehr seitlich gekantet, Verschluss zur Kamera gedreht
      const rl = this.reloading > 0 ? 1 : 0;
      this.reloadPose = (this.reloadPose ?? 0) + (rl - (this.reloadPose ?? 0)) * Math.min(1, dt * 10);
      m.rotation.x = p.recoil * 0.12 + this.reloadPose * 0.15;
      m.rotation.z = this.reloadPose * 0.7;
      m.rotation.y = this.reloadPose * 0.25;
    }
    if (id === "knocker") m.rotation.x = -this.useAnim * 1.2;
    if (id === "flare") m.rotation.x = -this.useAnim * 1.5;
    this.animateHands(id, m, dt);
  }

  /** Handanimationen: Abzug, Repetieren nach dem Schuss, Nachladen, Auslöser */
  animateHands(id, m, dt) {
    const arms = m.userData.arms;
    if (!arms) return;
    const s = m.scale.x;
    this.fireT = (this.fireT ?? 9) + dt;
    this.photoT = (this.photoT ?? 9) + dt;
    const pulse = (t, a, b) => (t <= a || t >= b ? 0 : Math.sin(((t - a) / (b - a)) * Math.PI)); // 0 -> 1 -> 0
    const ease = (x) => x * x * (3 - 2 * x);
    for (const arm of arms) { arm.position.set(0, 0, 0); arm.rotation.set(0, 0, 0); }

    if (id === "rifle") {
      const [right, left] = arms;
      const bolt = m.userData.bolt;
      // Abzug: Finger kurz durchziehen
      const tr = this.fireT < 0.1 ? this.fireT / 0.1 : Math.max(0, 1 - (this.fireT - 0.1) / 0.25);
      right.userData.finger.rotation.x = -0.55 * tr;
      // Repetieren: rechte Hand zum Kammerstängel, zurück-vor, wieder an den Griff
      const cyc = this.fireT > 0.22 && this.fireT < 1.05 ? (this.fireT - 0.22) / 0.83 : -1;
      let boltBack = 0;
      if (cyc >= 0) {
        const reach = ease(Math.min(1, cyc / 0.25)) * (1 - ease(Math.max(0, (cyc - 0.75) / 0.25)));
        right.position.set(-0.012, 0.055, -0.115).multiplyScalar(reach / s);
        boltBack = pulse(cyc, 0.25, 0.75);
        right.position.z += (boltBack * 0.07) / s;
      }
      // Nachladen: linke Hand vom Vorderschaft zum Verschluss, Patronen eindrücken, zurück
      let boltOpen = 0;
      if (this.reloading > 0) {
        const p = 1 - this.reloading / 2.0;
        const reach = ease(Math.min(1, p / 0.2)) * (1 - ease(Math.max(0, (p - 0.85) / 0.15)));
        const press = p > 0.3 && p < 0.8 ? Math.max(0, Math.sin((p - 0.3) * Math.PI * 8)) : 0;
        left.position.set(0.04, 0.085 - press * 0.03, 0.26).multiplyScalar(reach / s);
        left.userData.finger.rotation.x = -0.4 * press;
        // Verschluss am Anfang auf, am Ende zu (rechte Hand)
        boltOpen = p < 0.85 ? ease(Math.min(1, p / 0.15)) : 1 - ease((p - 0.85) / 0.15);
        const rReach = pulse(p, 0.0, 0.25) + pulse(p, 0.8, 1.0);
        right.position.set(-0.012, 0.05, -0.1).multiplyScalar(rReach / s);
      }
      if (bolt) bolt.position.z = -0.06 + (Math.max(boltBack, boltOpen) * 0.09) / s;
    } else if (id === "camera") {
      // Auslöser drücken
      arms[0].userData.finger.rotation.x = -0.5 * pulse(this.photoT, 0, 0.22);
    } else if (id === "knocker" || id === "flare") {
      // Faust fester zudrücken beim Schlag/Wurf
      arms[0].userData.finger.rotation.x = -0.25 * this.useAnim;
    }
  }
}
