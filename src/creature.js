// "Der Hohle" – KI der Kreatur (Zustände, Wahrnehmung, Reaktionen). Körper/Animation: creatureBody.js
import * as THREE from "three";
import { CFG, G, nightFactor } from "./state.js";
import { heightAt, waterDepth } from "./terrain.js";
import { resolveCircle, lineBlocked, queryColliders } from "./world.js";
import { clamp, lerp, rand, chance, angleDiff, pick } from "./util.js";
import { CreatureBody } from "./creatureBody.js";
import { startScare, sScare } from "./scares.js";
import { L } from "./i18n.js";

const DMG = { head: 70, chest: 30, legs: 18 };
// Balancing (per Zeitraffer-Simulation abgestimmt)
const BAL = {
  evidencePhase: [8, 18, 30], // Beweispunkte für Phase 1/2/3 (höchstens eine Phase pro erlebter Nacht)
  restRegen: 0.6, // Heilung pro Sekunde im Versteck
  chargeCooldown: [25, 22, 20, 18], // Sekunden nach einem Treffer bis zum nächsten Angriff (je Phase)
  rockDamage: 18,
  rockRadius: 0.85,
};

export class Creature extends CreatureBody {
  constructor(scene) {
    super();
    this.scene = scene;
    this.maxHp = 320;
    this.hp = this.maxHp;
    this.alive = true;
    this.pos = new THREE.Vector3(CFG.LAIR.x, heightAt(CFG.LAIR.x, CFG.LAIR.z), CFG.LAIR.z);
    this.heading = 0;
    this.curSpeed = 0;
    this.walkPhase = 0;
    this.stepAcc = 0;
    this.side = 1;
    this.trackId = 0;
    this.phase = 0;
    this.anger = 0;
    this.encounterDmg = 0;
    this.eventTimer = 50;
    this.seenCheck = 0;
    this.lastSeen = -99;
    this.lastAte = -999;
    this.lastHunt = 0;
    this.lastStrike = -99; // Zeitpunkt des letzten Treffers am Spieler
    this.stuckT = 0;
    this.via = null; // Umweg-Wegpunkt (z. B. um den See)
    this.pendingKnock = null;
    this.target = new THREE.Vector3();
    this.rocks = [];
    this.state = "rest";
    this.stateTime = 0;
    this.data = {};
    this.hunch = 0.1;
    this.armRaise = 0;
    this.eat = 0;
    this.deathT = 0;
    this.roarT = 0; // Brüllen (Haltung)
    this.windup = 0; // Ausholen beim Ansturm 0..1
    this.attackT = null; // Zeit seit dem Hieb
    this.sndTimer = 5;
    this.build();
  }


  // ---------------- Hilfsfunktionen ----------------
  distanceToPlayer() {
    return Math.hypot(this.pos.x - G.player.pos.x, this.pos.z - G.player.pos.z);
  }

  setState(s, data = {}) {
    this.state = s;
    this.stuckT = 0;
    this.progD = null;
    this.stateTime = 0;
    this.data = data;
    if (["roam", "stalk", "leave", "flee", "charge", "investigate"].includes(s)) this.trackId = G.clues.newTrack();
  }

  world(marker) {
    return marker.getWorldPosition(new THREE.Vector3());
  }

  hitSpheres() {
    if (!this.alive) return [];
    const chest = this.world(this.chestMarker), head = this.world(this.headMarker);
    const legs = this.pos.clone().setY(this.pos.y + 0.75);
    const hit = (part) => (dmg, p, point) => this.takeDamage(dmg, p, point);
    return [
      { center: head, r: 0.3, part: "head", dmg: DMG.head, onHit: hit() },
      { center: chest, r: 0.62, part: "chest", dmg: DMG.chest, onHit: hit() },
      { center: legs, r: 0.5, part: "legs", dmg: DMG.legs, onHit: hit() },
    ];
  }

  /** Ist die Kreatur von origin aus sichtbar? */
  visibilityFrom(origin, dir, coneDeg = 30, forPhoto = false) {
    const res = { visible: false, dist: 1e9, eyes: false };
    if (!this.alive && !forPhoto) return res;
    const pts = [this.world(this.headMarker), this.world(this.chestMarker)];
    const cos = Math.cos((coneDeg * Math.PI) / 180);
    const nf = nightFactor();
    for (const p of pts) {
      const dx = p.x - origin.x, dy = p.y - origin.y, dz = p.z - origin.z;
      const d = Math.hypot(dx, dy, dz);
      res.dist = Math.min(res.dist, d);
      const dot = (dx * dir.x + dy * dir.y + dz * dir.z) / d;
      const wk = G.weather?.sightK ?? 1; // Nebel/Regen verkürzen die Sicht
      const flash = (G.weather?.flash ?? 0) > 0.3; // Blitz: für einen Moment taghell
      if (dot < cos || d > 160 * wk) continue;
      const flashLit = G.player.flashOn && dot > 0.9 && d < 55;
      const flareLit = G.items.nearFlare(this.pos, 16);
      const photoLit = forPhoto && d < 26;
      const dayLit = (G.sky.day > 0.3 || flash) && d < 140 * wk;
      const lit = dayLit || flashLit || flareLit || photoLit || d < 8;
      const eyes = nf > 0.5 && this.eyeGlows[0].visible && d < 70;
      if (!lit && !eyes) continue;
      if (lineBlocked(origin.x, origin.y, origin.z, p.x, p.y, p.z, 0.6)) continue;
      if (lit) res.visible = true;
      if (eyes) res.eyes = true;
    }
    return res;
  }

  playerSees() {
    const cam = G.camera;
    const o = cam.getWorldPosition(new THREE.Vector3());
    const d = cam.getWorldDirection(new THREE.Vector3());
    const v = this.visibilityFrom(o, d, 30);
    return v.visible || v.eyes;
  }

  moveTo(tx, tz, speed, dt, avoidCamp = true) {
    if (!Number.isFinite(tx) || !Number.isFinite(tz)) { this.curSpeed = 0; return 0; }
    const dist = Math.hypot(tx - this.pos.x, tz - this.pos.z);
    if (dist < 0.3) { this.curSpeed = 0; return dist; }
    // Umweg-Wegpunkt (wird gesetzt, wenn es feststeckt)
    if (this.via) {
      if (Math.hypot(this.via.x - this.pos.x, this.via.z - this.pos.z) < 6 || this.via.t < G.clock) this.via = null;
      else { tx = this.via.x; tz = this.via.z; }
    }
    const dx = tx - this.pos.x, dz = tz - this.pos.z;
    const dl = Math.hypot(dx, dz) || 1;
    let vx = dx / dl, vz = dz / dl;
    // Bäumen ausweichen
    queryColliders(this.pos.x, this.pos.z, 4, (c) => {
      const ox = this.pos.x - c.x, oz = this.pos.z - c.z;
      const d = Math.hypot(ox, oz);
      const fwd = -(ox * vx + oz * vz);
      if (d < 3 + c.r && fwd > 0) {
        const w = (1 - d / (3 + c.r)) * 1.2;
        vx += (ox / d) * w;
        vz += (oz / d) * w;
      }
    });
    let desired = Math.atan2(-vx, -vz);
    // Wasser umgehen: Richtung schrittweise drehen, bis der Weg trocken ist
    const wet = (h) => waterDepth(this.pos.x - Math.sin(h) * 4, this.pos.z - Math.cos(h) * 4) > 0.4;
    if (wet(desired)) {
      this.detour ??= Math.random() < 0.5 ? 1 : -1;
      let found = false;
      for (let k = 1; k <= 8 && !found; k++) {
        for (const s of [this.detour, -this.detour]) {
          const h = desired + s * k * 0.35;
          if (!wet(h)) { desired = h; this.detour = s; found = true; break; }
        }
      }
    } else if (Math.random() < dt * 0.2) this.detour = null;
    const rate = speed > 5 ? 5 : 3;
    this.heading += clamp(angleDiff(this.heading, desired), -rate * dt, rate * dt);
    const step = Math.min(speed * dt, dist);
    const ox = this.pos.x, oz = this.pos.z;
    this.pos.x -= Math.sin(this.heading) * step;
    this.pos.z -= Math.cos(this.heading) * step;
    resolveCircle(this.pos, 0.5);
    if (waterDepth(this.pos.x, this.pos.z) > 0.9) { this.pos.x = ox; this.pos.z = oz; this.heading += (this.detour || 1) * 0.3; }
    if (avoidCamp && this.campSafe()) {
      const cx = this.pos.x - CFG.CAMP.x, cz = this.pos.z - CFG.CAMP.z;
      const cd = Math.hypot(cx, cz);
      const R = CFG.CAMP_SAFE_R + 6;
      if (cd < R) { this.pos.x = CFG.CAMP.x + (cx / cd) * R; this.pos.z = CFG.CAMP.z + (cz / cd) * R; }
    }
    const lim = CFG.HALF - 10;
    this.pos.x = clamp(this.pos.x, -lim, lim);
    this.pos.z = clamp(this.pos.z, -lim, lim);
    this.pos.y = heightAt(this.pos.x, this.pos.z);
    const moved = Math.hypot(this.pos.x - ox, this.pos.z - oz);
    this.curSpeed = moved / dt;
    // Feststecken erkennen (z. B. Bucht am See): kommt es dem Ziel in 3 s nicht näher -> Umweg
    if (!this.via && dist > 6 && speed > 1 && this.state !== "stalk" && this.state !== "charge") {
      this.stuckT += dt;
      if (this.progD == null) this.progD = dist;
      if (this.stuckT > 3) {
        if (this.progD - dist < speed * 0.6) this.via = this.detourPoint(tx, tz);
        this.stuckT = 0;
        this.progD = null;
      }
    } else { this.stuckT = 0; this.progD = null; }

    // Spuren & Schritte
    this.stepAcc += moved;
    const stride = speed > 6 ? 2.3 : 1.5;
    if (this.stepAcc > stride) {
      this.stepAcc = 0;
      this.side = -this.side;
      G.clues.addFootprint(this.pos.x, this.pos.z, this.heading, this.side, this.trackId);
      const pd = this.distanceToPlayer();
      if (pd < 55) G.audio.thump(this.pos, clamp(speed / 7, 0.25, 1.2));
    }
    return dist;
  }

  /** Wegpunkt um ein Hindernis: liegt der See dazwischen, entlang des Ufers, sonst seitlich */
  detourPoint(tx, tz) {
    const L = CFG.LAKE, R = L.r * 1.9 + 18;
    const a0 = Math.atan2(this.pos.x - L.x, this.pos.z - L.z);
    const nearLake = Math.hypot(this.pos.x - L.x, this.pos.z - L.z) < R + 25;
    if (nearLake) {
      const at = Math.atan2(tx - L.x, tz - L.z);
      const s = angleDiff(a0, at) >= 0 ? 1 : -1;
      const a = a0 + s * 0.9;
      return { x: L.x + Math.sin(a) * R, z: L.z + Math.cos(a) * R, t: G.clock + 25 };
    }
    const h = this.heading + (Math.random() < 0.5 ? 1 : -1) * Math.PI / 2;
    return { x: this.pos.x - Math.sin(h) * 18, z: this.pos.z - Math.cos(h) * 18, t: G.clock + 12 };
  }

  facePlayer(dt) {
    const dx = G.player.pos.x - this.pos.x, dz = G.player.pos.z - this.pos.z;
    const desired = Math.atan2(-dx, -dz);
    this.heading += clamp(angleDiff(this.heading, desired), -4 * dt, 4 * dt);
    this.curSpeed = 0;
  }

  randomPointAround(cx, cz, rMin, rMax) {
    for (let i = 0; i < 30; i++) {
      const a = Math.random() * Math.PI * 2, r = rand(rMin, rMax);
      const x = cx + Math.sin(a) * r, z = cz + Math.cos(a) * r;
      if (Math.abs(x) > CFG.HALF - 25 || Math.abs(z) > CFG.HALF - 25) continue;
      if (waterDepth(x, z) > 0.2) continue;
      if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < CFG.CAMP_SAFE_R + 10) continue;
      return new THREE.Vector3(x, 0, z);
    }
    return new THREE.Vector3(CFG.LAIR.x, 0, CFG.LAIR.z);
  }

  computePhase() {
    const e = G.evidence;
    const [e1, e2, e3] = BAL.evidencePhase.map((v) => Math.max(3, v + (G.D?.phase ?? 0)));
    // Beweise beschleunigen die Eskalation, aber höchstens eine Phase pro erlebter Nacht
    const ePhase = Math.min(e >= e3 ? 3 : e >= e2 ? 2 : e >= e1 ? 1 : 0, G.nights);
    const nPhase = clamp(G.nights - 1, 0, 3);
    const p = Math.min(3, Math.max(ePhase, nPhase, this.anger));
    if (p > this.phase) {
      const msg = [
        "",
        L("Du spürst, dass du beobachtet wirst. Es weiß jetzt, dass du hier bist.", "You feel watched. It knows you're here now."),
        L("Es wird mutiger. Es kommt näher, als dir lieb ist.", "It's getting bolder. It comes closer than you'd like."),
        L("Es jagt dich. Nicht einmal das Lagerfeuer hält es noch fern.", "It is hunting you. Not even the campfire keeps it away anymore."),
      ][p];
      G.hud.note(msg, 8, true);
    }
    this.phase = p;
  }

  /** Schützt das Camp? Nur solange das Lagerfeuer brennt und es noch nicht in Phase 3 ist. */
  campSafe() {
    return this.phase < 3 && (G.camp?.fuel ?? 1) > 0;
  }

  // ---------------- Nachahmung (ab Phase 2) ----------------
  /** Rufe mit Menschenstimme, Klopfen aus der falschen Richtung */
  mimic(pd) {
    const p = G.player.pos;
    const r = Math.random();
    if (r < 0.55 && pd < 170) {
      const kind = this.phase >= 3 && chance(0.4) ? "name" : chance(0.5) ? "hallo" : "hilfe";
      G.audio.mimicVoice(this.pos.clone().setY(this.pos.y + 2.2), kind);
      this.mimicCount = (this.mimicCount || 0) + 1;
      if (this.mimicCount === 1) setTimeout(() => G.hud.note(L("Eine Stimme. Ein Mensch? Hier draußen, mitten in der Nacht …", "A voice. A person? Out here, in the middle of the night …"), 7, true), 1400);
      else if (kind === "name" && !this.nameNoted) { this.nameNoted = true; setTimeout(() => G.hud.note(L("Es ruft – mit einer Stimme, die fast wie deine klingt.", "It's calling – with a voice that sounds almost like yours."), 7, true), 1400); }
      if (chance(0.5)) this.setState("stalk", { timer: rand(20, 35), offset: rand(-0.9, 0.9), dist: 40 });
    } else {
      // Klopfen von einem Ort, an dem es NICHT ist – führt die Peilung in die Irre
      const a = Math.random() * Math.PI * 2, d = rand(70, 130);
      const fake = new THREE.Vector3(p.x + Math.sin(a) * d, heightAt(p.x, p.z) + 3, p.z + Math.cos(a) * d);
      G.audio.knock(fake, 2 + Math.floor(Math.random() * 3), 1.0, 0, true);
    }
  }

  /** Spieler macht einen Schritt: beim Anschleichen geht es im Takt mit (nur hören, nicht sehen) */
  mimicStep() {
    if (!this.alive || this.phase < 1 || this.state !== "stalk") return;
    const pd = this.distanceToPlayer();
    if (pd < 12 || pd > 48 || !chance(0.65)) return;
    const pos = this.pos.clone().setY(this.pos.y + 0.2);
    setTimeout(() => G.audio.footstepAt(pos, "leaves", 0.7), rand(160, 300));
    if (!this.stepNoted && pd < 40) { this.stepNoted = true; setTimeout(() => G.hud.note(L("Hinter dir … Schritte. Im selben Takt wie deine.", "Behind you … footsteps. In step with yours."), 6, true), 900); }
  }

  /** Geisterfunk: nachts rauscht das Funkgerät im Bauwagen – niemand hat gerufen */
  ghostRadio(dt) {
    if (this.phase < 2 || nightFactor() < 0.6 || !G.camp?.power()) return;
    const radio = G.world.interactables.find((i) => i.id === "radio");
    if (!radio || radio.pos.distanceTo(G.player.pos) > 25) return;
    this.ghostT = (this.ghostT ?? rand(40, 90)) - dt;
    if (this.ghostT > 0) return;
    this.ghostT = rand(150, 300);
    G.audio.ghostRadio(radio.pos);
    if (!this.ghostNoted) { this.ghostNoted = true; setTimeout(() => G.hud.note(L("Das Funkgerät rauscht. „Hier … Talbach …“ – aber Talbach hat nicht gerufen.", "The radio hisses. 'Talbach … here …' – but Talbach didn't call."), 8, true), 2200); }
  }

  // ---------------- Überfall aufs Camp ----------------
  /** Nachts, wenn du weit weg bist (oder das Camp nicht mehr schützt): Kabel, Holzstapel oder Feuer */
  maybeRaid(dt, night) {
    if (this.phase < 2 || night < 0.55 || G.clock - (this.lastRaid ?? -999) < 600) return false;
    const pd = Math.hypot(G.player.pos.x - CFG.CAMP.x, G.player.pos.z - CFG.CAMP.z);
    if (pd < 60) return false; // nur das leere Camp – bist du da, gilt der Angriff dir
    if (pd < 110 && this.campSafe()) return false;
    if (!chance(dt * 0.012)) return false;
    const camp = G.camp;
    const opts = [];
    if (!camp.cableCut && camp.genOn) opts.push(["cable", camp.gen.position]);
    if (camp.pile > 0) opts.push(["pile", camp.pilePos]);
    if (camp.fuel > 0 && (this.phase >= 3 || camp.fuel < 40)) opts.push(["fire", new THREE.Vector3(CFG.CAMP.x + 1.5, 0, CFG.CAMP.z + 1.5)]);
    if (!opts.length) return false;
    const [kind, at] = pick(opts);
    this.setState("raid", { kind, x: at.x, z: at.z });
    return true;
  }

  sRaid(dt) {
    const d = this.moveTo(this.data.x, this.data.z, 4.5, dt, false);
    if (d < 2.2) {
      this.lastRaid = G.clock;
      G.camp.sabotage(this.data.kind, this.pos);
      this.setState("leave");
    } else if (this.stateTime > 90) this.setState("roam");
  }

  // ---------------- Reaktionen ----------------
  hearNoise(pos, radius, kind) {
    if (!this.alive) return;
    const d = Math.hypot(pos.x - this.pos.x, pos.z - this.pos.z);
    if (d > radius) return;
    // Lockruf: lockt es (nachts) zuverlässig zur Quelle
    if (kind === "lure" && ["roam", "rest", "investigate"].includes(this.state) && nightFactor() > 0.35 && chance(0.8)) {
      this.setState("investigate", { x: pos.x + rand(-6, 6), z: pos.z + rand(-6, 6) });
      return;
    }
    if (kind === "shot" && ["roam", "investigate", "rest"].includes(this.state)) {
      if (nightFactor() < 0.4 && this.state === "rest") return;
      if (this.phase === 0) {
        if (d < 120) this.setState("leave");
      } else {
        this.setState("investigate", { x: pos.x + rand(-15, 15), z: pos.z + rand(-15, 15) });
      }
    }
  }

  hearKnock(pos) {
    if (!this.alive) return;
    const d = Math.hypot(pos.x - this.pos.x, pos.z - this.pos.z);
    if (d > 480) return;
    const active = nightFactor() > 0.3;
    if (!active && !chance(0.3)) return;
    this.pendingKnock = { t: rand(2.5, 5), n: 2 + Math.floor(Math.random() * 3), from: { x: pos.x, z: pos.z } };
    if (active && ["roam", "rest"].includes(this.state) && chance(0.4 + this.phase * 0.15)) {
      this.setState("investigate", { x: pos.x + rand(-25, 25), z: pos.z + rand(-25, 25) });
    }
  }

  /** Darf es (wieder) angreifen? Nach einem Treffer braucht es eine Pause. */
  canCharge() {
    return G.clock - this.lastStrike > BAL.chargeCooldown[this.phase] * (G.D?.cool ?? 1);
  }

  onSeen() {
    this.lastSeen = G.clock;
    G.audio.sting();
    const ph = this.phase;
    let next;
    if (ph === 0) next = "leave";
    else if (ph === 1) next = chance(0.6) ? "leave" : "throw";
    else if (ph === 2) next = chance(0.55) ? "charge" : chance(0.5) ? "throw" : "leave";
    else next = chance(0.8) ? "charge" : "throw";
    if (G.player.inCamp && this.campSafe() && next === "charge") next = "throw";
    if (next === "charge" && !this.canCharge()) next = chance(0.5) ? "throw" : "leave";
    this.setState("freeze", { t: ph >= 2 ? 0.7 : 1.3, next });
  }

  onPhotographed(dist) {
    if (!this.alive) return;
    if (["charge", "flee", "trapped", "dead"].includes(this.state)) return;
    if (this.phase >= 2 && dist < 35 && chance(0.5) && this.canCharge()) {
      this.setState("charge");
    } else if (this.phase === 0 && this.state !== "freeze") {
      this.setState("leave");
    }
  }

  takeDamage(dmg, part, point) {
    if (!this.alive) return;
    this.hp -= dmg;
    this.encounterDmg += dmg;
    this.anger = Math.max(this.anger, 1);
    G.audio.creaturePain(this.pos);
    G.hud.hitmarker(part === "head");
    // Wunde: es blutet eine Weile und hinterlässt eine Spur (führt meist zum Versteck)
    this.wound = (this.wound || 0) + 1;
    this.bleed = Math.min(1, (this.bleed || 0) + dmg / 60);
    G.hunt?.addBlood(this.pos.x + (Math.random() - 0.5), this.pos.z + (Math.random() - 0.5), this.wound, 2);
    this.bloodAt = this.pos.clone();
    if (this.hp <= 0) return this.die();
    // In der Nähe des Verstecks gibt es kein Weglaufen mehr: dort kämpft es bis zum Ende
    const atLair = Math.hypot(this.pos.x - CFG.LAIR.x, this.pos.z - CFG.LAIR.z) < 40;
    if (atLair) {
      if (this.state !== "charge" && G.clock - this.lastStrike > 8) { this.roar(); this.setState("charge"); }
      return;
    }
    if (this.encounterDmg >= 110 || this.hp < this.maxHp * 0.22) {
      this.setState("flee");
      G.hud.note(L("Es flieht! Es blutet... die Spur führt zurück zu seinem Versteck.", "It's fleeing! It's bleeding... the trail leads back to its hiding place."), 6);
      return;
    }
    if (["roam", "stalk", "freeze", "bait", "investigate", "rest", "hunt", "sabotage", "throw", "leave"].includes(this.state)) {
      if (this.phase === 0 && this.encounterDmg < 40) this.setState("leave");
      else if (!this.canCharge()) this.setState("leave"); // gerade erst zugeschlagen: erst Abstand
      else this.setState("charge");
    }
  }

  die() {
    this.alive = false;
    this.hp = 0;
    this.setState("dead");
    G.audio.deathHowl(this.pos);
    this.eyeGlows.forEach((e) => (e.visible = false));
    setTimeout(() => G.end(true), 6000);
  }

  trapped(trap) {
    G.items.snapTrap(trap);
    this.hp -= 25;
    this.encounterDmg += 25;
    this.anger = Math.max(this.anger, 1);
    this.setState("trapped", { trap });
    this.roar();
    G.hud.note(L("Ein metallisches Schnappen... dann ein Brüllen, das durch den ganzen Wald hallt.", "A metallic snap... then a roar that echoes through the whole forest."), 6);
    if (this.hp <= 0) this.die();
  }

  // ---------------- Hauptschleife ----------------
  update(dt) {
    this.computePhase();
    this.stateTime += dt;
    if (this.alive) this.think(dt);
    else this.deathAnim(dt);
    this.animate(dt);
    this.updateRocks(dt);
    this.ambience(dt);
    if (this.alive) this.ghostRadio(dt);
    // Blutspur: je stärker die Wunde, desto dichter die Tropfen; versiegt nach ~3 Minuten
    if (this.bleed > 0 && this.alive) {
      this.bleed = Math.max(0, this.bleed - dt / 180);
      if (!this.bloodAt || this.pos.distanceTo(this.bloodAt) > 1.4 + (1 - this.bleed) * 4) {
        this.bloodAt = this.pos.clone();
        G.hunt?.addBlood(this.pos.x + (Math.random() - 0.5) * 0.6, this.pos.z + (Math.random() - 0.5) * 0.6, this.wound, 0.6 + this.bleed * 0.6);
      }
    }
  }

  think(dt) {
    const pd = this.distanceToPlayer();
    const night = nightFactor();
    const pp = G.player.pos;

    // Antwort auf Klopfen
    if (this.pendingKnock) {
      this.pendingKnock.t -= dt;
      if (this.pendingKnock.t <= 0) {
        G.audio.knock(this.pos.clone().setY(this.pos.y + 2), this.pendingKnock.n, 1.0, 0.0, true);
        // Peilung: Richtung vom Klopf-Ort zur Antwort (mit etwas Ungenauigkeit) auf der Karte eintragen
        const f = this.pendingKnock.from;
        if (f) {
          const d = Math.hypot(this.pos.x - f.x, this.pos.z - f.z);
          const ang = Math.atan2(this.pos.x - f.x, this.pos.z - f.z) + rand(-0.12, 0.12) * Math.min(1, d / 150);
          G.bearings = (G.bearings || []).filter((b) => G.time - b.time < 3).slice(-3);
          G.bearings.push({ x: f.x, z: f.z, ang, time: G.time });
          const deg = ((Math.atan2(this.pos.x - f.x, -(this.pos.z - f.z)) * 180) / Math.PI + 360) % 360;
          const dirs = L(["Norden", "Nordosten", "Osten", "Südosten", "Süden", "Südwesten", "Westen", "Nordwesten"], ["the north", "the northeast", "the east", "the southeast", "the south", "the southwest", "the west", "the northwest"]);
          const dir = dirs[Math.round(deg / 45) % 8];
          const hint = G.bearings.length >= 2 ? L(" Wo sich die Linien kreuzen, ist es.", " Where the lines cross, that's where it is.") : L(" Klopf an einem zweiten Ort – wo sich die Linien kreuzen, ist es.", " Knock at a second spot – where the lines cross, that's where it is.");
          G.hud.note(L(`Antwort aus ${dir}. Peilung auf der Karte [M] eingetragen.${hint}`, `Answer from ${dir}. Bearing marked on the map [M].${hint}`), 8);
        }
        this.pendingKnock = null;
      }
    }

    // Fallen
    for (const o of G.placed) {
      if (o.type === "trap" && o.armed && this.state !== "trapped") {
        if (Math.hypot(o.pos.x - this.pos.x, o.pos.z - this.pos.z) < 1.1) { this.trapped(o); return; }
      }
    }

    // Licht der Fackeln meidet es
    if (!["flee", "trapped", "rest", "leave", "dead"].includes(this.state) && G.items.nearFlare(this.pos, this.phase >= 3 ? 7 : 13)) {
      this.setState("leave", { fromFlare: true });
      G.audio.growl(this.pos);
    }

    // gesehen werden?
    this.seenCheck -= dt;
    if (this.seenCheck <= 0 && ["stalk", "roam", "investigate", "bait", "hunt", "sabotage"].includes(this.state)) {
      this.seenCheck = 0.2;
      if (pd < 90 && G.clock - this.lastSeen > 6 && this.playerSees()) { this.onSeen(); return; }
    }

    const S = this.state;
    if (S === "rest") return this.sRest(dt, pd, night);
    if (S === "raid") return this.sRaid(dt);
    if (S === "roam") return this.sRoam(dt, pd, night);
    if (S === "stalk") return this.sStalk(dt, pd);
    if (S === "freeze") {
      this.facePlayer(dt);
      if (this.stateTime > this.data.t) {
        if (this.data.next === "charge") this.roar();
        this.setState(this.data.next);
      }
      return;
    }
    if (S === "charge") return this.sCharge(dt, pd);
    if (S === "scare") return sScare(this, dt);
    if (S === "throw") return this.sThrow(dt, pd);
    if (S === "leave") {
      if (!this.data.tx) {
        const dx = this.pos.x - pp.x, dz = this.pos.z - pp.z, d = Math.hypot(dx, dz) || 1;
        const p = this.randomPointAround(this.pos.x + (dx / d) * 120, this.pos.z + (dz / d) * 120, 0, 30);
        this.data.tx = p.x; this.data.tz = p.z;
        if (chance(0.5)) G.audio.snap(this.pos, 1);
      }
      this.moveTo(this.data.tx, this.data.tz, 7.5, dt);
      if (Math.random() < dt * 0.6 && pd < 60) G.audio.snap(this.pos, 0.8);
      if (pd > 110 || this.stateTime > 25) {
        this.encounterDmg = 0;
        this.eventTimer = rand(25, 45);
        if (chance(0.5) && night > 0.5) G.audio.howl(this.pos, rand(0.9, 1.1));
        this.setState("roam");
      }
      return;
    }
    if (S === "flee") {
      const L = G.world.lair.entrance;
      const tx = this.stateTime < 0.1 ? L.x : this.data.inside ? CFG.LAIR.x : L.x;
      const tz = this.data.inside ? CFG.LAIR.z : L.z;
      if (this.stateTime < 0.05) G.audio.howl(this.pos, 1.25);
      const d = this.moveTo(tx, tz, 10, dt, false);
      if (d < 2) {
        if (!this.data.inside) this.data.inside = true;
        else { this.encounterDmg = 0; this.setState("rest"); }
      }
      return;
    }
    if (S === "investigate") {
      const d = this.moveTo(this.data.x, this.data.z, 4.2, dt);
      if (night > 0.5 && pd < 50) return this.setState("stalk", { timer: rand(20, 40), offset: rand(-0.9, 0.9), dist: 40 });
      if (d < 3 || this.stateTime > 50) {
        this.curSpeed = 0;
        if (this.stateTime > 8 || d >= 3) this.setState("roam");
      }
      return;
    }
    if (S === "bait") {
      const b = this.data.bait;
      if (!b || b.eaten || !G.placed.includes(b)) return this.setState("roam");
      const d = this.moveTo(b.pos.x, b.pos.z, 3.6, dt);
      // unerreichbar (z. B. zu nah am Lagerfeuer)? Nach einer Weile aufgeben
      if (d > 3 && this.stateTime > 70) { this.lastAte = G.clock; return this.setState("roam"); }
      if (d < 1.6) {
        this.curSpeed = 0;
        this.eat += dt;
        if (Math.random() < dt * 0.6) G.audio.eat(this.pos);
        if (this.eat > (b.strong ? 24 : 14)) {
          b.eaten = true;
          b.group.children[0].visible = false;
          this.eat = 0;
          this.lastAte = G.clock;
          this.eventTimer = rand(10, 20);
          this.setState("roam");
        }
      }
      return;
    }
    if (S === "hunt") {
      const deer = this.data.deer;
      if (!deer || !deer.alive) return this.setState("roam");
      const dd = Math.hypot(deer.pos.x - this.pos.x, deer.pos.z - this.pos.z);
      this.moveTo(deer.pos.x, deer.pos.z, dd < 30 ? 9 : 3.5, dt);
      if (dd < 2.2) {
        G.wildlife.killDeer(deer);
        G.audio.growl(this.pos);
        this.lastHunt = G.clock;
        this.setState("feed");
      }
      if (this.stateTime > 40) this.setState("roam");
      return;
    }
    if (S === "feed") {
      this.curSpeed = 0;
      this.eat += dt;
      if (Math.random() < dt * 0.5) G.audio.eat(this.pos);
      if (this.eat > 10) { this.eat = 0; this.setState("roam"); }
      return;
    }
    if (S === "sabotage") {
      const cam = this.data.cam;
      if (!cam || cam.broken || !G.placed.includes(cam)) return this.setState("roam");
      const d = this.moveTo(cam.pos.x, cam.pos.z, 3.4, dt);
      if (d < 1.8) {
        cam.broken = true;
        cam.group.children[0].rotation.z = 1.3;
        cam.group.children[0].position.y = 0.1;
        G.audio.crash(cam.pos);
        setTimeout(() => G.hud.note(L(`Wildkamera ${cam.num}: Signal verloren.`, `Trail camera ${cam.num}: signal lost.`), 5), 1500);
        this.setState("roam");
      }
      return;
    }
    if (S === "trapped") {
      this.curSpeed = 0;
      this.facePlayer(dt * 0.5);
      if (Math.random() < dt * 0.5) G.audio.growl(this.pos);
      const hold = (this.phase >= 3 ? 6 : 10) * (G.progress?.heavyTrap ? 2.5 : 1);
      if (this.stateTime > hold) {
        const t = this.data.trap;
        if (t && G.placed.includes(t)) { G.scene.remove(t.group); G.placed.splice(G.placed.indexOf(t), 1); }
        G.audio.crash(this.pos);
        this.setState(this.phase >= 2 ? "charge" : "flee");
      }
    }
  }

  sRest(dt, pd, night) {
    this.curSpeed = 0;
    if (!G.hunt?.nestBurned) this.hp = Math.min(this.maxHp, this.hp + dt * BAL.restRegen); // verbranntes Nest: keine Heilung mehr
    if (pd < 28) {
      this.roar();
      this.setState(this.phase >= 1 ? "charge" : "leave");
      return;
    }
    if (night > 0.4 && this.hp > this.maxHp * 0.55 && this.stateTime > 15) this.setState("roam");
    else if (night < 0.4 && this.hp > this.maxHp * 0.8 && this.stateTime > 30 && Math.random() < dt * 0.01) this.setState("roam");
  }

  sRoam(dt, pd, night) {
    const pp = G.player.pos;
    if (!this.data.target || this.stateTime > 70) {
      this.data.target = night > 0.4
        ? this.randomPointAround(pp.x, pp.z, 60, 140)
        : this.randomPointAround(this.pos.x, this.pos.z, 60, 160);
      if (night <= 0.4 && Math.hypot(this.data.target.x - pp.x, this.data.target.z - pp.z) < 150) {
        this.data.target = this.randomPointAround(CFG.LAIR.x, CFG.LAIR.z, 20, 120);
      }
      this.stateTime = 0;
    }
    const d = this.moveTo(this.data.target.x, this.data.target.z, night > 0.4 ? 2.8 : 2.3, dt);
    if (d < 3) this.data.target = null;

    // Frisches Fleisch: schon in der Dämmerung, aus großer Entfernung, kurze Pause reicht
    if (night > 0.2 && G.clock - this.lastAte > 45) {
      const meat = G.placed.find((o) => o.type === "bait" && o.strong && !o.eaten && Math.hypot(o.pos.x - this.pos.x, o.pos.z - this.pos.z) < 520);
      if (meat) return this.setState("bait", { bait: meat });
    }

    if (night <= 0.4) {
      // tagsüber: Abstand halten, irgendwann schlafen gehen
      if (pd < 90) this.setState("leave");
      else if (G.time % 24 > 7 && G.time % 24 < 16 && this.stateTime > 50 && chance(dt * 0.05)) this.setState("flee");
      return;
    }

    // leeres Camp heimsuchen
    if (this.maybeRaid(dt, night)) return;
    // Köder?
    if (G.clock - this.lastAte > 120) {
      const bait = G.placed.find((o) => o.type === "bait" && !o.eaten && Math.hypot(o.pos.x - this.pos.x, o.pos.z - this.pos.z) < 280);
      if (bait) return this.setState("bait", { bait });
    }
    // Wildkameras zerstören
    if (this.phase >= 2 && chance(dt * 0.02)) {
      const cam = G.placed.find((o) => o.type === "trailcam" && !o.broken && Math.hypot(o.pos.x - this.pos.x, o.pos.z - this.pos.z) < 200);
      if (cam) return this.setState("sabotage", { cam });
    }
    // Rehe jagen
    if (G.clock - this.lastHunt > 150 && chance(dt * 0.03)) {
      const deer = G.wildlife.nearestDeer(this.pos, 60);
      if (deer) return this.setState("hunt", { deer });
    }
    // Ereignisse
    this.eventTimer -= dt;
    if (this.eventTimer <= 0) {
      this.eventTimer = [75, 55, 40, 30][this.phase] * rand(0.7, 1.3);
      if (pd > 300) return;
      if (this.phase >= 2 && chance(0.3)) return this.mimic(pd); // ab Phase 2: es ahmt nach
      if (pd < 200 && chance(0.45) && startScare(this)) return; // inszenierter Auftritt (scares.js)
      const r = Math.random(); // sonst wie bisher: heulen, klopfen, anschleichen
      if (r < 0.22) G.audio.howl(this.pos, rand(0.85, 1.1));
      else if (r < 0.36) G.audio.knock(this.pos.clone().setY(this.pos.y + 2), 2 + Math.floor(Math.random() * 3), 1.0, 0, true);
      else this.setState("stalk", { timer: rand(25, 50), offset: rand(-0.9, 0.9), dist: 45 });
    }
  }

  sStalk(dt, pd) {
    const p = G.player;
    // Absicherung: fehlende Werte würden die Position zu NaN machen
    this.data.timer ??= rand(20, 40);
    this.data.dist ??= 40;
    if (!Number.isFinite(this.data.offset)) this.data.offset = rand(-0.9, 0.9);
    const k = clamp(this.stateTime / this.data.timer, 0, 1);
    const want = lerp(this.data.dist, 18, k);
    if (Math.random() < dt * 0.3) this.data.offset += rand(-0.4, 0.4);
    const a = p.yaw + this.data.offset;
    let tx = p.pos.x + Math.sin(a) * want, tz = p.pos.z + Math.cos(a) * want;
    if (this.campSafe()) {
      const cx = tx - CFG.CAMP.x, cz = tz - CFG.CAMP.z, cd = Math.hypot(cx, cz);
      const R = CFG.CAMP_SAFE_R + 10;
      if (cd < R) { tx = CFG.CAMP.x + (cx / (cd || 1)) * R; tz = CFG.CAMP.z + (cz / (cd || 1)) * R; }
    }
    const dt2 = Math.hypot(tx - this.pos.x, tz - this.pos.z);
    this.moveTo(tx, tz, dt2 > 15 ? 5 : 2, dt);
    this.hunch = 0.45;
    this.sndTimer -= dt;
    if (this.sndTimer <= 0) {
      this.sndTimer = rand(5, 11);
      if (pd < 45) G.audio.snap(this.pos, 0.7);
      if (pd < 25 && chance(0.4)) G.audio.breath(this.pos);
    }
    if (pd > 260) return this.setState("roam");
    if (this.stateTime > this.data.timer && pd > 70) return this.setState("roam");
    if (this.stateTime > this.data.timer) {
      const ph = this.phase;
      const inCamp = p.inCamp && this.campSafe();
      let next;
      if (ph === 0) next = "leave";
      else if (ph === 1) next = chance(0.5) ? "throw" : "leave";
      else if (ph === 2) next = chance(0.4) ? "charge" : chance(0.6) ? "throw" : "leave";
      else next = chance(0.65) ? "charge" : chance(0.7) ? "throw" : "stalk";
      if (inCamp && next === "charge") next = "throw";
      if (next === "throw" && pd > 45) next = ph >= 2 ? "charge" : "leave";
      if (inCamp && next === "charge") next = "leave";
      if (next === "charge" && !this.canCharge()) next = pd < 45 ? "throw" : "leave";
      if (next === "charge") this.roar();
      if (next === "leave" && chance(0.6)) G.audio.howl(this.pos, rand(0.9, 1.05));
      if (next === "stalk") this.setState("stalk", { timer: rand(15, 30), offset: rand(-1, 1), dist: 30 });
      else this.setState(next);
    }
  }

  sCharge(dt, pd) {
    const p = G.player;
    if (p.inCamp && this.campSafe()) return this.setState("leave");
    const sp = Math.min(this.phase >= 3 ? 10.5 : 9.5, 4 + this.stateTime * 6);
    this.hunch = 0.55;
    // Spieler auf dem Hochsitz: es rüttelt an den Pfosten (dreimal = Absturz)
    const stand = G.hunt?.onStand;
    if (stand) {
      const dd = this.moveTo(stand.top.x, stand.top.z, sp, dt);
      if (dd < 2.2 && !this.data.hit) {
        this.data.hit = true;
        this.attackT = 0; // packt die Pfosten
        G.hunt.shake(stand);
        G.audio.growl(this.pos, 60, 1.0, 0.4, 12);
        // kurz Luft holen, dann gleich wieder – Zeit für einen Schuss
        this.setState("freeze", { t: 1.6, next: "charge" });
      }
      if (this.stateTime > 14) this.setState("leave");
      return;
    }
    // Spieler im Bauwagen: zu groß für die Tür – es greift hinein oder hämmert gegen den Wagen
    const cab = G.world.cabin;
    if (p.inCabin && cab?.doorOutside) {
      const door = cab.doorOutside;
      const dd = this.moveTo(door.x, door.z, sp, dt);
      if (dd < 1.6 && !this.data.hit) {
        this.data.hit = true;
        this.lastStrike = G.clock;
        this.attackT = 0; // Prankenhieb
        G.audio.swipe(this.pos);
        if (pd < 3.6) {
          p.damage([24, 30, 36, 44][this.phase], this.pos); // packt durch die Tür
        } else {
          G.audio.woodBang(this.pos);
          p.shake = Math.max(p.shake, 0.9);
          G.hud.note(L("Es hämmert gegen den Wagen! Bleib weg von der Tür.", "It's hammering against the trailer! Stay away from the door."), 5, true);
        }
        this.setState(chance(0.6) ? "leave" : "stalk", { timer: rand(14, 24), offset: rand(-1, 1), dist: 30 });
      }
      if (this.stateTime > 14) this.setState("leave");
      return;
    }
    this.moveTo(p.pos.x, p.pos.z, sp, dt);
    if (!this.data.hit) this.windup = Math.max(this.windup, clamp((7 - pd) / 4, 0, 1)); // holt aus, bevor es zuschlägt
    if (pd < 2.4 && !this.data.hit) {
      this.data.hit = true;
      const dmg = [24, 30, 36, 44][this.phase];
      p.damage(dmg, this.pos);
      G.audio.swipe(this.pos);
      this.attackT = 0; // Prankenhieb
      this.lastStrike = G.clock;
      // erst zurückziehen, dann (vielleicht) wieder anschleichen
      this.setState(chance(0.7) ? "leave" : "stalk", { timer: rand(18, 28), offset: rand(-1, 1), dist: 40 });
      return;
    }
    if (this.stateTime > 12) this.setState("leave");
  }

  sThrow(dt, pd) {
    this.facePlayer(dt);
    this.armRaise = clamp(this.stateTime / 1.1, 0, 1);
    if (this.stateTime > 1.1 && !this.data.thrown) {
      this.data.thrown = true;
      this.armRaise = 0;
      this.attackT = 0; // Nachschwung des Wurfs
      this.throwRock();
    }
    if (this.stateTime > 2.2) {
      const next = this.phase >= 2 && chance(0.5) ? "stalk" : "leave";
      if (next === "stalk") this.setState("stalk", { timer: rand(10, 20), offset: rand(-1, 1), dist: 30 });
      else this.setState("leave");
    }
  }

  throwRock() {
    const start = this.armR.hand.getWorldPosition(new THREE.Vector3());
    start.y += 0.3;
    const p = G.player;
    const target = new THREE.Vector3(p.pos.x + p.vel.x * 0.5, p.pos.y + 1.2, p.pos.z + p.vel.z * 0.5);
    const d = start.distanceTo(target);
    const T = clamp(d / 20, 0.5, 1.6);
    const g = 14;
    const vel = new THREE.Vector3(
      (target.x - start.x) / T,
      (target.y - start.y + 0.5 * g * T * T) / T,
      (target.z - start.z) / T
    );
    const mesh = new THREE.Mesh(this.rockGeo, this.rockMat);
    mesh.position.copy(start);
    mesh.castShadow = true;
    this.scene.add(mesh);
    this.rocks.push({ mesh, vel, life: 4, g });
    G.audio.whoosh(start);
  }

  updateRocks(dt) {
    for (const r of [...this.rocks]) {
      r.life -= dt;
      r.vel.y -= r.g * dt;
      const prev = r.mesh.position.clone();
      r.mesh.position.addScaledVector(r.vel, dt);
      // Wände (Bauwagen) halten Steine auf
      const q = r.mesh.position;
      if (r.life > 0 && lineBlocked(prev.x, prev.y, prev.z, q.x, q.y, q.z, 0)) {
        G.audio.impact(q);
        G.player.shake = Math.max(G.player.shake, G.player.inCabin ? 0.35 : 0);
        r.life = 0;
      }
      r.mesh.rotation.x += dt * 6;
      const p = r.mesh.position;
      const pp = G.player.pos;
      let done = r.life <= 0;
      if (!done && Math.hypot(p.x - pp.x, p.y - (pp.y + 1.0), p.z - pp.z) < BAL.rockRadius) {
        G.player.damage(BAL.rockDamage, p);
        G.audio.impact(p);
        done = true;
      }
      if (!done && p.y < heightAt(p.x, p.z)) { G.audio.impact(p); done = true; }
      if (!done) {
        queryColliders(p.x, p.z, 3, (c) => {
          if (done) return;
          if (Math.hypot(p.x - c.x, p.z - c.z) < c.r + 0.3 && p.y < c.y + c.h) done = true;
        });
        if (done) G.audio.impact(p);
      }
      if (done) {
        this.scene.remove(r.mesh);
        this.rocks.splice(this.rocks.indexOf(r), 1);
      }
    }
  }


  ambience(dt) {
    const pd = this.distanceToPlayer();
    const tense = this.alive && ["stalk", "freeze", "charge", "throw"].includes(this.state) && pd < 40;
    G.audio.setHeartbeat(tense ? clamp(1 - pd / 40, 0.2, 1) : 0);
  }
}
