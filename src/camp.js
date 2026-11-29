// Camp-Versorgung: Lagerfeuer (Holz nachlegen) und Generator (Benzin) für Licht + Überwachungsmonitor.
// Brennt das Feuer nicht, ist das Camp nicht mehr sicher (creature.campSafe, wildlife).
import * as THREE from "three";
import { CFG, G, nightFactor } from "./state.js";
import { heightAt } from "./terrain.js";
import { addCollider } from "./world.js";

const FIRE_BURN = 0.36;   // % pro Sekunde -> 100 % reichen ~4,6 Minuten (7 Spielstunden); eine Nacht braucht ~5 Scheite (Bot-Balancing)
const WOOD_FIRE = 30;     // % pro Holzscheit
const CARRY_MAX = 4;
const PILE_DAILY = 5;     // Scheite pro Tag am Holzstapel (+ 4 getragene von Stämmen reichen für eine Nacht)
const GEN_BURN = 0.3;     // % pro Sekunde, nur wenn Strom gebraucht wird (nachts / Monitor)
const CAN_FILL = 60;

const lam = (c) => new THREE.MeshLambertMaterial({ color: c });
function box(w, h, d, c, x, y, z) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), lam(c));
  m.position.set(x, y, z);
  m.castShadow = m.receiveShadow = true;
  return m;
}

export class Camp {
  constructor(scene) {
    this.fuel = 100;
    this.wood = 0;
    this.pile = PILE_DAILY;
    this.pileDay = G.day;
    this.gas = 70;
    this.cans = 1;
    this.genOn = true;
    this.warned = {};
    this.logDay = new Map();

    // Generator hinter dem Wohnwagen
    const C = CFG.CAMP;
    const g = new THREE.Group();
    g.add(box(0.9, 0.55, 0.6, 0xb03a22, 0, 0.42, 0));
    g.add(box(0.95, 0.08, 0.65, 0x2a2a2a, 0, 0.72, 0));
    for (const x of [-0.42, 0.42]) for (const z of [-0.27, 0.27]) g.add(box(0.05, 0.7, 0.05, 0x2a2a2a, x, 0.35, z));
    g.add(box(0.3, 0.2, 0.05, 0x1a1a1a, 0.15, 0.45, 0.31));
    this.genLed = new THREE.Mesh(new THREE.SphereGeometry(0.02, 6, 4), new THREE.MeshBasicMaterial({ color: 0x40ff60 }));
    this.genLed.position.set(-0.3, 0.6, 0.31);
    g.add(this.genLed);
    const gx = C.x + 14, gz = C.z + 1;
    g.position.set(gx, heightAt(gx, gz), gz);
    g.rotation.y = -0.35;
    scene.add(g);
    this.gen = g;
    addCollider({ x: gx, z: gz, r: 0.6, h: 0.8, kind: "generator" });

    const firePos = new THREE.Vector3(C.x, heightAt(C.x, C.z) + 0.6, C.z);
    const pilePos = new THREE.Vector3(C.x + 6.5, heightAt(C.x + 6.5, C.z + 1.5) + 0.5, C.z + 1.5);
    const genPos = g.position.clone().setY(g.position.y + 0.7);
    const W = G.world.interactables;
    W.push({ id: "fire", pos: firePos, label: () => this.fireLabel(), use: () => this.feedFire() });
    W.push({ id: "pile", pos: pilePos, label: () => this.pileLabel(), use: () => this.takePile() });
    W.push({ id: "gen", pos: genPos, label: () => this.genLabel(), use: () => this.useGen() });
  }

  power() { return this.genOn && this.gas > 0; }
  needsPower() { return nightFactor() > 0.3 || G.overlay === "monitor"; }

  // ---------- Feuer ----------
  fireLabel() {
    const f = Math.round(this.fuel);
    if (this.wood > 0) return this.fuel > 0 ? `Holz nachlegen (Feuer ${f} %, Holz: ${this.wood})` : `Feuer neu entfachen (Holz: ${this.wood})`;
    return this.fuel > 0 ? `Lagerfeuer ${f} % – Holz vom Stapel oder von umgestürzten Stämmen holen` : "Feuer aus – du brauchst Holz";
  }

  feedFire() {
    if (this.wood <= 0) { G.hud.note("Kein Holz. Am Holzstapel im Camp oder an umgestürzten Stämmen im Wald sammeln [E].", 6); return; }
    const was = this.fuel;
    this.wood--;
    this.fuel = Math.min(100, this.fuel + WOOD_FIRE);
    this.warned = {};
    G.audio.crackle?.(G.player.pos, 2);
    G.audio.place?.("bait");
    if (was <= 0) G.hud.note("Das Feuer brennt wieder. Solange es brennt, hält es Abstand.", 6);
  }

  pileLabel() {
    this.refillPile();
    if (this.wood >= CARRY_MAX) return `Holzstapel (${this.pile}) – du trägst schon ${CARRY_MAX} Scheite`;
    return this.pile > 0 ? `Holz nehmen (Stapel: ${this.pile})` : "Holzstapel leer – im Wald an umgestürzten Stämmen sammeln";
  }

  refillPile() {
    if (G.day !== this.pileDay) { this.pileDay = G.day; this.pile = Math.max(this.pile, PILE_DAILY); }
  }

  takePile() {
    this.refillPile();
    if (this.pile <= 0 || this.wood >= CARRY_MAX) return;
    this.pile--;
    this.wood++;
    G.audio.place?.("bait");
    G.hud.note(`Holz: ${this.wood}/${CARRY_MAX}. [E] am Feuer nachlegen.`, 4);
  }

  /** umgestürzte Stämme in der Nähe: einmal pro Tag je 2 Scheite */
  interactables() {
    const out = [];
    const logs = G.world.logs;
    if (!logs || this.wood >= CARRY_MAX) return out;
    const pp = G.player.pos;
    for (let i = 0; i < logs.length; i++) {
      const l = logs[i];
      if (Math.abs(l.x - pp.x) > 4 || Math.abs(l.z - pp.z) > 4) continue;
      if (Math.hypot(l.x - pp.x, l.z - pp.z) > 3.2) continue;
      const taken = this.logDay.get(i);
      if (taken && taken.day === G.day && taken.n >= 2) continue;
      out.push({ pos: new THREE.Vector3(l.x, l.y + 0.3, l.z), label: `Feuerholz sammeln (${this.wood}/${CARRY_MAX})`, use: () => {
        const t = this.logDay.get(i);
        const n = t && t.day === G.day ? t.n + 1 : 1;
        this.logDay.set(i, { day: G.day, n });
        this.wood++;
        G.audio.snap?.(l, 0.8);
      } });
    }
    return out;
  }

  // ---------- Generator ----------
  genLabel() {
    const g = Math.round(this.gas);
    if (this.cans > 0 && this.gas < 75) return `Generator: Benzin nachfüllen (Tank ${g} %, Kanister: ${this.cans})`;
    return `Generator ${this.genOn ? "ausschalten" : "einschalten"} (Tank ${g} %)`;
  }

  useGen() {
    if (this.cans > 0 && this.gas < 75) {
      this.cans--;
      this.gas = Math.min(100, this.gas + CAN_FILL);
      G.audio.place?.("bait");
      G.hud.note("Generator betankt.", 4);
      return;
    }
    this.genOn = !this.genOn;
    G.audio.click();
    G.hud.note(this.genOn ? "Generator läuft. Licht und Monitor haben Strom." : "Generator aus – kein Licht, kein Monitor. Dafür ist es still.", 5);
  }

  // ---------- pro Frame ----------
  update(dt) {
    const wasLit = this.fuel > 0;
    this.fuel = Math.max(0, this.fuel - dt * FIRE_BURN);
    if (wasLit && this.fuel <= 0) G.hud.note("Das Lagerfeuer ist erloschen. Das Camp ist nicht mehr sicher.", 8, true);
    if (this.fuel > 0 && this.fuel < 25 && !this.warned.low && nightFactor() > 0.3) {
      this.warned.low = true;
      G.hud.note("Das Lagerfeuer brennt herunter. Leg Holz nach [E].", 6);
    }
    if (this.power() && this.needsPower()) {
      this.gas = Math.max(0, this.gas - dt * GEN_BURN);
      if (this.gas <= 0) G.hud.note("Der Generator stottert und geht aus. Kein Benzin.", 6, true);
    }
    this.genLed.material.color.setHex(this.power() ? 0x40ff60 : 0xff3020);
    this.genLed.visible = this.power() || Math.sin(G.clock * 4) > 0;
    // Generator brummt, wenn man in der Nähe ist
    this.humT = (this.humT || 0) - dt;
    if (this.power() && this.needsPower() && this.humT <= 0) {
      this.humT = 0.5;
      const d = this.gen.position.distanceTo(G.player.pos);
      if (d < 30) G.audio.thump?.(this.gen.position, 0.12);
    }
  }

  /** kurze Statuszeile fürs HUD (nur wenn relevant) */
  hudAlerts() {
    const a = [];
    if (this.fuel <= 0) a.push("Lagerfeuer aus – Camp nicht sicher!");
    else if (this.fuel < 25) a.push(`Lagerfeuer ${Math.round(this.fuel)} % – Holz nachlegen`);
    if (this.genOn && this.gas <= 0) a.push("Generator: kein Benzin");
    else if (this.genOn && this.gas < 20) a.push(`Generator: Benzin ${Math.round(this.gas)} %`);
    return a;
  }
}
