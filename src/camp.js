// Camp-Versorgung: Lagerfeuer (Holz nachlegen) und Generator (Benzin) für Licht + Überwachungsmonitor.
// Brennt das Feuer nicht, ist das Camp nicht mehr sicher (creature.campSafe, wildlife).
import * as THREE from "three";
import { CFG, G, nightFactor } from "./state.js";
import { heightAt } from "./terrain.js";
import { addCollider } from "./world.js";
import { mergeStatic } from "./render/batch.js";
import { L } from "./i18n.js";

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
    this.cableCut = false; // Kreatur hat das Generatorkabel herausgerissen
    this.raidNews = []; // Schäden, die man bei der Rückkehr entdeckt

    // Generator neben dem Bauwagen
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
    mergeStatic(g, [this.genLed]);
    this.gen = g;
    addCollider({ x: gx, z: gz, r: 0.6, h: 0.8, kind: "generator" });

    const firePos = new THREE.Vector3(C.x, heightAt(C.x, C.z) + 0.6, C.z);
    const pilePos = new THREE.Vector3(C.x + 6.5, heightAt(C.x + 6.5, C.z + 1.5) + 0.5, C.z + 1.5);
    this.pilePos = pilePos;
    const genPos = g.position.clone().setY(g.position.y + 0.7);
    const W = G.world.interactables;
    W.push({ id: "fire", pos: firePos, label: () => this.fireLabel(), use: () => this.feedFire() });
    W.push({ id: "pile", pos: pilePos, label: () => this.pileLabel(), use: () => this.takePile() });
    W.push({ id: "gen", pos: genPos, label: () => this.genLabel(), use: () => this.useGen() });
  }

  power() { return this.genOn && this.gas > 0 && !this.cableCut; }
  needsPower() { return nightFactor() > 0.3 || G.overlay === "monitor"; }

  // ---------- Feuer ----------
  fireLabel() {
    const f = Math.round(this.fuel);
    if (this.wood > 0) return this.fuel > 0 ? L(`Holz nachlegen (Feuer ${f} %, Holz: ${this.wood})`, `Add wood (fire ${f} %, wood: ${this.wood})`) : L(`Feuer neu entfachen (Holz: ${this.wood})`, `Relight the fire (wood: ${this.wood})`);
    return this.fuel > 0 ? L(`Lagerfeuer ${f} % – Holz vom Stapel oder von umgestürzten Stämmen holen`, `Campfire ${f} % – get wood from the pile or from fallen trunks`) : L("Feuer aus – du brauchst Holz", "Fire out – you need wood");
  }

  feedFire() {
    if (this.wood <= 0) { G.hud.note(L("Kein Holz. Am Holzstapel im Camp oder an umgestürzten Stämmen im Wald sammeln [E].", "No wood. Collect some at the woodpile in camp or at fallen trunks in the forest [E]."), 6); return; }
    const was = this.fuel;
    this.wood--;
    this.fuel = Math.min(100, this.fuel + WOOD_FIRE);
    this.warned = {};
    G.audio.crackle?.(G.player.pos, 2);
    G.audio.place?.("bait");
    if (was <= 0) G.hud.note(L("Das Feuer brennt wieder. Solange es brennt, hält es Abstand.", "The fire is burning again. As long as it burns, it keeps its distance."), 6);
  }

  pileLabel() {
    this.refillPile();
    if (this.wood >= CARRY_MAX) return L(`Holzstapel (${this.pile}) – du trägst schon ${CARRY_MAX} Scheite`, `Woodpile (${this.pile}) – you're already carrying ${CARRY_MAX} logs`);
    return this.pile > 0 ? L(`Holz nehmen (Stapel: ${this.pile})`, `Take wood (pile: ${this.pile})`) : L("Holzstapel leer – im Wald an umgestürzten Stämmen sammeln", "Woodpile empty – collect at fallen trunks in the forest");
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
    G.hud.note(L(`Holz: ${this.wood}/${CARRY_MAX}. [E] am Feuer nachlegen.`, `Wood: ${this.wood}/${CARRY_MAX}. [E] at the fire to add it.`), 4);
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
      out.push({ pos: new THREE.Vector3(l.x, l.y + 0.3, l.z), label: L(`Feuerholz sammeln (${this.wood}/${CARRY_MAX})`, `Collect firewood (${this.wood}/${CARRY_MAX})`), use: () => {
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
    if (this.cableCut) return L("Generator: Kabel herausgerissen – flicken", "Generator: cable ripped out – patch it");
    const g = Math.round(this.gas);
    if (this.cans > 0 && this.gas < 75) return L(`Generator: Benzin nachfüllen (Tank ${g} %, Kanister: ${this.cans})`, `Generator: refuel (tank ${g} %, cans: ${this.cans})`);
    return L(`Generator ${this.genOn ? "ausschalten" : "einschalten"} (Tank ${g} %)`, `Generator: switch ${this.genOn ? "off" : "on"} (tank ${g} %)`);
  }

  useGen() {
    if (this.cableCut) {
      this.cableCut = false;
      G.audio.place?.("trap");
      G.hud.note(L("Kabel notdürftig geflickt. Der Generator läuft wieder.", "Cable patched up. The generator is running again."), 5);
      return;
    }
    if (this.cans > 0 && this.gas < 75) {
      this.cans--;
      this.gas = Math.min(100, this.gas + CAN_FILL);
      G.audio.place?.("bait");
      G.hud.note(L("Generator betankt.", "Generator refuelled."), 4);
      return;
    }
    this.genOn = !this.genOn;
    G.audio.click();
    G.hud.note(this.genOn ? L("Generator läuft. Licht und Monitor haben Strom.", "Generator running. Lights and monitors have power.") : L("Generator aus – kein Licht, kein Monitor. Dafür ist es still.", "Generator off – no light, no monitor. But it's quiet."), 5);
  }

  // ---------- pro Frame ----------
  /** Kreatur war im Camp (creature.sRaid) */
  sabotage(kind, pos) {
    const near = Math.hypot(G.player.pos.x - pos.x, G.player.pos.z - pos.z) < 90;
    if (kind === "cable") { this.cableCut = true; this.raidNews.push(L("das Generatorkabel ist herausgerissen", "the generator cable has been ripped out")); G.audio.crash?.(pos); }
    if (kind === "pile") { this.pile = 0; this.raidNews.push(L("der Holzstapel ist umgeworfen und verstreut", "the woodpile has been knocked over and scattered")); G.audio.snap?.(pos, 1); G.audio.thump?.(pos, 1); }
    if (kind === "fire") { this.fuel = 0; this.raidNews.push(L("das Lagerfeuer ist ausgetreten", "the campfire has been stamped out")); G.audio.crackle?.(pos, 2); }
    if (near) G.hud.note(L("Vom Camp her: Krachen, dann Stille. Es ist im Camp!", "From the camp: crashing, then silence. It's in the camp!"), 7, true);
  }

  update(dt) {
    // Rückkehr ins Camp: was hat es angerichtet?
    if (this.raidNews.length && Math.hypot(G.player.pos.x - CFG.CAMP.x, G.player.pos.z - CFG.CAMP.z) < 22) {
      G.hud.note(L("Es war im Camp, während du weg warst: ", "It was in the camp while you were away: ") + this.raidNews.join(", ") + L(". Riesige Abdrücke zwischen den Zelten.", ". Huge footprints between the tents."), 10, true);
      this.raidNews = [];
    }
    const wasLit = this.fuel > 0;
    // Regen lässt das Feuer schneller herunterbrennen (+35 %, mehr wäre per Bot-Test nicht mehr zu schaffen); Schwierigkeit skaliert den Verbrauch
    const burn = FIRE_BURN * (1 + (G.weather?.k.rain ?? 0) * 0.35) * (G.D?.fire ?? 1);
    this.fuel = Math.max(0, this.fuel - dt * burn);
    if (wasLit && this.fuel <= 0) G.hud.note(L("Das Lagerfeuer ist erloschen. Das Camp ist nicht mehr sicher.", "The campfire has gone out. The camp is no longer safe."), 8, true);
    if (this.fuel > 0 && this.fuel < 25 && !this.warned.low && nightFactor() > 0.3) {
      this.warned.low = true;
      G.hud.note(L("Das Lagerfeuer brennt herunter. Leg Holz nach [E].", "The campfire is burning low. Add wood [E]."), 6);
    }
    if (this.power() && this.needsPower()) {
      this.gas = Math.max(0, this.gas - dt * GEN_BURN);
      if (this.gas <= 0) G.hud.note(L("Der Generator stottert und geht aus. Kein Benzin.", "The generator sputters and dies. No fuel."), 6, true);
    }
    this.genLed.material.color.setHex(this.power() ? 0x40ff60 : 0xff3020);
    this.genLed.visible = this.power() || Math.sin(G.clock * 4) > 0;
    // Generator-Tuckern läuft als Dauergeräusch in audio.updateLoops()
  }

  /** kurze Statuszeile fürs HUD (nur wenn relevant) */
  hudAlerts() {
    const a = [];
    if (this.fuel <= 0) a.push(L("Lagerfeuer aus – Camp nicht sicher!", "Campfire out – camp not safe!"));
    else if (this.fuel < 25) a.push(L(`Lagerfeuer ${Math.round(this.fuel)} % – Holz nachlegen`, `Campfire ${Math.round(this.fuel)} % – add wood`));
    if (this.cableCut) a.push(L("Generator: Kabel herausgerissen", "Generator: cable ripped out"));
    if (this.genOn && this.gas <= 0) a.push("Generator: kein Benzin");
    else if (this.genOn && this.gas < 20) a.push(`Generator: ${L("Benzin", "fuel")} ${Math.round(this.gas)} %`);
    return a;
  }
}
