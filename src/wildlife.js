// Wildtiere: Rehe (Ricke mit Kitz, Bock), Wolfsrudel (nachts) und Wildschweine (Rotte / Keiler)
import * as THREE from "three";
import { CFG, G, nightFactor } from "./state.js";
import { heightAt, waterDepth, forestDensity } from "./terrain.js";
import { resolveCircle } from "./world.js";
import { clamp, rand, chance, angleDiff } from "./util.js";
import { AnimalRig } from "./fauna.js";
import { L } from "./i18n.js";

// Uferpunkte am See (zum Trinken), einmal berechnet
let SHORE = null;
function shorePoints() {
  if (SHORE) return SHORE;
  SHORE = [];
  const L = CFG.LAKE;
  for (let i = 0; i < 48; i++) {
    const a = (i / 48) * Math.PI * 2;
    for (let r = L.r * 0.4; r < L.r * 1.85; r += 0.5) {
      const x = L.x + Math.cos(a) * r, z = L.z + Math.sin(a) * r;
      if (heightAt(x, z) > CFG.WATER + 0.12) { SHORE.push({ x, z, wx: L.x + Math.cos(a) * (r - 1.2), wz: L.z + Math.sin(a) * (r - 1.2) }); break; }
    }
  }
  return SHORE;
}

const HP = { deer: 30, wolf: 40, boar: 50 };
const STRIDE = { deer: 0.62, wolf: 0.6, boar: 0.48 };

export class Wildlife {
  constructor(scene) {
    this.scene = scene;
    this.animals = [];
    this.packTimer = 90;
    for (let i = 0; i < 9; i++) this.spawnDeerGroup(true);
    for (let i = 0; i < 3; i++) this.spawnBoarGroup(true);
  }

  randomSpot(cx, cz, rMin, rMax, forest = null) {
    for (let i = 0; i < 40; i++) {
      const a = Math.random() * Math.PI * 2, r = rand(rMin, rMax);
      const x = cx + Math.sin(a) * r, z = cz + Math.cos(a) * r;
      if (Math.abs(x) > CFG.HALF - 20 || Math.abs(z) > CFG.HALF - 20) continue;
      if (waterDepth(x, z) > 0.1 || heightAt(x, z) > 55) continue;
      if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < 45) continue;
      if (forest != null && forestDensity(x, z) < forest) continue;
      return [x, z];
    }
    return null;
  }

  make(kind, x, z, variant = 0, scale = 1) {
    const rig = new AnimalRig(kind, variant);
    rig.root.scale.setScalar(scale);
    const a = {
      kind, variant, scale, rig, g: rig.root, pos: new THREE.Vector3(x, heightAt(x, z), z), heading: Math.random() * 6.28,
      alive: true, hp: HP[kind] * (scale < 0.7 ? 0.4 : 1), state: "idle", t: rand(2, 8), target: null,
      speed: 0, corpseT: 0, biteCool: 0, stepAcc: 0, side: 1, young: scale < 0.7,
    };
    this.scene.add(a.g);
    this.animals.push(a);
    return a;
  }

  // ---------------- Spawns ----------------
  spawnDeerGroup(initial = false) {
    const pp = G.player?.pos || { x: CFG.CAMP.x, z: CFG.CAMP.z };
    const s = initial ? this.randomSpot(0, 0, 0, 360) : this.randomSpot(pp.x, pp.z, 150, 260);
    if (!s) return;
    const r = Math.random();
    if (r < 0.25) { this.make("deer", s[0], s[1], 1); return; } // Bock allein
    const doe = this.make("deer", s[0], s[1], 0);
    if (r < 0.75) {
      const n = chance(0.5) ? 1 : 2; // Ricke mit Kitz(en)
      for (let i = 0; i < n; i++) {
        const k = this.make("deer", s[0] + rand(-2, 2), s[1] + rand(-2, 2), 2, rand(0.58, 0.66));
        k.mother = doe;
        k.state = "follow";
      }
    }
  }

  spawnBoarGroup(initial = false) {
    const pp = G.player?.pos || { x: CFG.CAMP.x, z: CFG.CAMP.z };
    const s = initial ? this.randomSpot(0, 0, 60, 360, 0.45) : this.randomSpot(pp.x, pp.z, 140, 240, 0.45);
    if (!s) return;
    if (chance(0.35)) { this.make("boar", s[0], s[1], 1); return; } // Keiler allein
    const sow = this.make("boar", s[0], s[1], 0);
    const n = 2 + Math.floor(Math.random() * 3);
    for (let i = 0; i < n; i++) {
      const k = this.make("boar", s[0] + rand(-2, 2), s[1] + rand(-2, 2), 2, rand(0.42, 0.5));
      k.mother = sow;
      k.state = "follow";
    }
  }

  spawnPack() {
    const pp = G.player.pos;
    const s = this.randomSpot(pp.x, pp.z, 70, 100);
    if (!s) return;
    const n = 2 + Math.floor(Math.random() * 2);
    for (let i = 0; i < n; i++) {
      const w = this.make("wolf", s[0] + rand(-4, 4), s[1] + rand(-4, 4), Math.floor(Math.random() * 2));
      w.state = "howl";
      w.t = rand(3.5, 5);
      w.orbit = rand(0, 6.28);
      w.dir = chance(0.5) ? 1 : -1;
    }
    G.audio.wolfHowl(new THREE.Vector3(s[0], heightAt(s[0], s[1]) + 1, s[1]));
    G.hud.note(L("Wolfsgeheul. Ganz in der Nähe.", "Wolves howling. Very close."), 4);
  }

  // ---------------- Bewegung ----------------
  move(a, tx, tz, speed, dt) {
    const dx = tx - a.pos.x, dz = tz - a.pos.z;
    const d = Math.hypot(dx, dz);
    if (d < 0.2) { a.speed = 0; return d; }
    const desired = Math.atan2(-dx, -dz);
    a.heading += clamp(angleDiff(a.heading, desired), -5 * dt, 5 * dt);
    const ox = a.pos.x, oz = a.pos.z;
    const st = Math.min(speed * dt, d);
    a.pos.x -= Math.sin(a.heading) * st;
    a.pos.z -= Math.cos(a.heading) * st;
    resolveCircle(a.pos, 0.4 * a.scale);
    if (waterDepth(a.pos.x, a.pos.z) > 0.35) { a.pos.x = ox; a.pos.z = oz; a.heading += 2; }
    if (a.kind !== "deer" && (G.camp?.fuel ?? 1) > 0) { // brennendes Feuer hält Raubtiere fern
      const cx = a.pos.x - CFG.CAMP.x, cz = a.pos.z - CFG.CAMP.z, cd = Math.hypot(cx, cz);
      const R = CFG.CAMP_SAFE_R;
      if (cd < R) { a.pos.x = CFG.CAMP.x + (cx / cd) * R; a.pos.z = CFG.CAMP.z + (cz / cd) * R; }
    }
    const lim = CFG.HALF - 8;
    a.pos.x = clamp(a.pos.x, -lim, lim);
    a.pos.z = clamp(a.pos.z, -lim, lim);
    a.pos.y = heightAt(a.pos.x, a.pos.z);
    const moved = Math.hypot(a.pos.x - ox, a.pos.z - oz);
    a.speed = moved / dt;
    this.tracks(a, moved);
    return d;
  }

  /** Fährten im Boden hinterlassen */
  tracks(a, moved) {
    a.stepAcc += moved;
    const stride = STRIDE[a.kind] * a.scale * (a.speed > 4 ? 1.8 : 1);
    if (a.stepAcc < stride) return;
    a.stepAcc = 0;
    a.side = -a.side;
    G.clues.addAnimalPrint?.(a.kind, a.pos.x, a.pos.z, a.heading, a.side, a.scale);
  }

  fleeFrom(a, from, speed, dt) {
    const dx = a.pos.x - from.x, dz = a.pos.z - from.z, d = Math.hypot(dx, dz) || 1;
    this.move(a, a.pos.x + (dx / d) * 20, a.pos.z + (dz / d) * 20, speed, dt);
  }

  /** Jungtier folgt der Mutter (bei Flucht in dieselbe Richtung) */
  follow(a, dt) {
    const m = a.mother;
    if (!m || !m.alive || !this.animals.includes(m)) { a.mother = null; a.state = "idle"; a.t = rand(2, 5); return; }
    if (m.state === "flee") { a.state = "flee"; a.t = m.t; a.from = m.from; return; }
    a.lie = m.state === "rest";
    const back = a.backOff ?? (a.backOff = rand(-1.2, 1.2));
    const tx = m.pos.x + Math.sin(m.heading) * 1.6 + Math.cos(m.heading) * back;
    const tz = m.pos.z + Math.cos(m.heading) * 1.6 - Math.sin(m.heading) * back;
    const d = Math.hypot(tx - a.pos.x, tz - a.pos.z);
    if (d > 0.6) this.move(a, tx, tz, Math.min(6, Math.max(1.2, m.speed * 1.1 + d * 0.4)), dt);
    else a.speed = 0;
    a.graze = m.graze && m.state === "idle";
  }

  // ---------------- Hauptschleife ----------------
  update(dt) {
    const p = G.player;
    const night = nightFactor();
    for (const a of [...this.animals]) {
      if (!a.alive) {
        a.corpseT += dt;
        if (a.corpseT > 150) this.remove(a);
        else if (!a.posed) { a.posed = true; a.rig.update(dt, { dead: true }, 0); }
        continue;
      }
      a.t -= dt;
      a.biteCool -= dt;
      const pd = Math.hypot(a.pos.x - p.pos.x, a.pos.z - p.pos.z);
      a.lie = false;
      if (a.kind === "deer") this.updateDeer(a, dt, pd);
      else if (a.kind === "boar") this.updateBoar(a, dt, pd);
      else this.updateWolf(a, dt, pd, night);
      if (!this.animals.includes(a)) continue;
      // Animation
      const camD = Math.hypot(a.pos.x - G.camera.position.x, a.pos.z - G.camera.position.z);
      const toP = angleDiff(a.heading, Math.atan2(-(p.pos.x - a.pos.x), -(p.pos.z - a.pos.z)));
      if (a.kind === "deer") {
        const alert = a.state !== "flee" && pd < 55 && !a.lie;
        a.rig.update(dt, {
          speed: a.speed, lie: a.lie,
          graze: (a.state === "idle" || a.state === "drink" || a.state === "follow") && a.graze && !alert,
          alert, look: alert && Math.abs(toP) < 2 ? toP : a.lie && pd < 40 ? toP : null,
        }, camD);
      } else if (a.kind === "boar") {
        a.rig.update(dt, { speed: a.speed, graze: a.graze && a.speed < 0.3, aggressive: a.state === "charge", look: a.state === "alert" ? toP : null }, camD);
      } else {
        const aggressive = a.state === "circle" || a.state === "lunge";
        a.rig.update(dt, { speed: a.speed, aggressive, howl: a.state === "howl", eat: a.state === "feed", look: a.state === "circle" ? toP : null }, camD);
      }
      a.g.position.copy(a.pos);
      a.g.rotation.y = a.heading;
    }
    // Nachschub
    const deer = this.animals.filter((a) => a.kind === "deer" && a.alive && !a.young).length;
    if (deer < 9 && chance(dt * 0.02)) this.spawnDeerGroup();
    const boars = this.animals.filter((a) => a.kind === "boar" && a.alive && !a.young).length;
    if (boars < 3 && chance(dt * 0.008)) this.spawnBoarGroup();
    // Wolfsrudel
    const wolves = this.animals.filter((a) => a.kind === "wolf" && a.alive);
    this.packTimer -= dt;
    if (this.packTimer <= 0) {
      this.packTimer = rand(140, 220);
      if (night > 0.7 && wolves.length === 0 && !p.inCamp && G.nights >= 1 && chance(0.55)) this.spawnPack();
    }
  }

  // ---------------- Rehe ----------------
  updateDeer(a, dt, pd) {
    const p = G.player;
    const hearR = (p.noise >= 1 ? 45 : p.crouch ? 9 : 22) * (a.state === "rest" ? 0.7 : 1);
    const cr = G.creature;
    const cd = cr.alive ? Math.hypot(a.pos.x - cr.pos.x, a.pos.z - cr.pos.z) : 999;
    if (a.state === "follow") { this.follow(a, dt); if (a.state !== "flee") { if (pd > 330) this.remove(a); return; } }
    if (pd < hearR && a.state !== "flee") { a.state = "flee"; a.t = rand(4, 7); a.from = p.pos.clone(); if (!a.young) G.audio.deerBark(a.pos); }
    if (cd < 35 && a.state !== "flee") { a.state = "flee"; a.t = rand(5, 8); a.from = cr.pos.clone(); }
    const hour = G.time % 24;
    if (a.state === "flee") {
      this.fleeFrom(a, a.from, a.young ? 7.5 : 8.5, dt);
      if (a.t <= 0) { a.state = a.mother ? "follow" : "idle"; a.t = rand(3, 8); }
    } else if (a.state === "idle") {
      a.speed = 0;
      if (a.t <= 0) {
        const r = Math.random();
        const midday = hour > 10.5 && hour < 16;
        if (r < (midday ? 0.35 : 0.12)) { a.state = "rest"; a.t = rand(25, 70); }
        else if (r < (midday ? 0.45 : 0.28)) this.goDrink(a);
        else {
          a.state = "walk";
          const s = this.randomSpot(a.pos.x, a.pos.z, 8, 30);
          a.target = s ? { x: s[0], z: s[1] } : null;
          a.t = 20;
        }
      }
    } else if (a.state === "rest") {
      a.speed = 0;
      a.lie = true;
      if (a.t <= 0) { a.state = "idle"; a.graze = true; a.t = rand(4, 10); }
    } else if (a.state === "walk") {
      if (!a.target || this.move(a, a.target.x, a.target.z, 1.3, dt) < 1 || a.t <= 0) {
        a.state = "idle";
        a.graze = chance(0.7);
        a.t = rand(4, 12);
      }
    } else if (a.state === "toWater") {
      const d = this.move(a, a.target.x, a.target.z, 1.4, dt);
      if (d < 0.8 || a.t <= 0) { a.state = "drink"; a.t = rand(8, 16); a.graze = true; }
    } else if (a.state === "drink") {
      // zum Wasser drehen, Kopf runter
      const want = Math.atan2(-(a.target.wx - a.pos.x), -(a.target.wz - a.pos.z));
      a.heading += clamp(angleDiff(a.heading, want), -2 * dt, 2 * dt);
      a.speed = 0;
      a.graze = true;
      if (a.t <= 0) { a.state = "idle"; a.t = rand(3, 8); }
    }
    if (pd > 330 && !a.young) this.remove(a);
  }

  goDrink(a) {
    const pts = shorePoints().filter((s) => Math.hypot(s.x - a.pos.x, s.z - a.pos.z) < 160);
    if (!pts.length) { a.state = "idle"; a.t = rand(3, 8); return; }
    a.target = pts[Math.floor(Math.random() * pts.length)];
    a.state = "toWater";
    a.t = 90;
  }

  // ---------------- Wildschweine ----------------
  updateBoar(a, dt, pd) {
    const p = G.player;
    const cr = G.creature;
    const cd = cr.alive ? Math.hypot(a.pos.x - cr.pos.x, a.pos.z - cr.pos.z) : 999;
    if (a.state === "follow") {
      this.follow(a, dt);
      if (a.state !== "flee") { if (Math.random() < dt * 0.15) G.audio.boarGrunt?.(a.pos, true); return; }
    }
    const hearR = p.noise >= 1 ? 35 : p.crouch ? 7 : 16;
    // Wehrhaft: Keiler oder Bache mit Frischlingen greift an, wenn man zu nah kommt
    const hasYoung = this.animals.some((o) => o.mother === a && o.alive);
    if (!a.young && pd < 7 && a.state !== "charge" && a.state !== "flee" && (a.variant === 1 || hasYoung) && a.biteCool <= 0 && chance(0.6)) {
      a.state = "charge"; a.t = 3; a.hit = false;
      G.audio.boarSqueal?.(a.pos, true);
    }
    if (a.state !== "charge" && a.state !== "flee" && (pd < hearR || cd < 40)) {
      a.state = "flee"; a.t = rand(5, 8); a.from = (cd < 40 ? cr.pos : p.pos).clone();
      G.audio.boarSqueal?.(a.pos, false);
    }
    if (a.state === "charge") {
      this.move(a, p.pos.x, p.pos.z, 8.5, dt);
      if (!a.hit && pd < 1.4 && !p.elevated) {
        a.hit = true;
        p.damage(a.variant === 1 ? 16 : 11, a.pos);
        G.audio.thump(a.pos, 1);
      }
      if (a.hit || a.t <= 0) { a.state = "flee"; a.t = rand(4, 6); a.from = p.pos.clone(); a.biteCool = 20; }
    } else if (a.state === "flee") {
      this.fleeFrom(a, a.from, a.young ? 6 : 7.2, dt);
      if (a.t <= 0) { a.state = "idle"; a.t = rand(3, 8); }
    } else if (a.state === "idle") {
      // wühlen: kleine Schritte, Kopf am Boden
      a.graze = true;
      if (!a.target || a.t <= 0) {
        const s = this.randomSpot(a.pos.x, a.pos.z, 1, 4);
        a.target = s ? { x: s[0], z: s[1] } : null;
        a.t = rand(2, 6);
        if (Math.random() < 0.08) { a.state = "walk"; const w = this.randomSpot(a.pos.x, a.pos.z, 15, 40, 0.3); a.target = w ? { x: w[0], z: w[1] } : null; a.t = 25; }
      }
      if (a.target && a.state === "idle") this.move(a, a.target.x, a.target.z, 0.35, dt);
      if (Math.random() < dt * 0.2) G.audio.boarGrunt?.(a.pos, false);
    } else if (a.state === "walk") {
      a.graze = false;
      if (!a.target || this.move(a, a.target.x, a.target.z, 1.2, dt) < 1 || a.t <= 0) { a.state = "idle"; a.t = rand(5, 12); a.target = null; }
    }
    if (pd > 340 && !a.young) this.remove(a);
  }

  // ---------------- Wölfe ----------------
  updateWolf(a, dt, pd, night) {
    const p = G.player;
    // Hochsitz: nach einer Weile vergeblichen Umkreisens ziehen sie ab
    a.treedT = p.elevated && pd < 25 ? (a.treedT || 0) + dt : 0;
    const scared = a.hp < 16 || night < 0.35 || G.items.nearFlare(a.pos, 11) || (p.inCamp && (G.camp?.fuel ?? 1) > 0) || a.treedT > 25;
    if (scared && a.state !== "flee") { a.state = "flee"; a.t = 10; G.audio.whine(a.pos); }
    if (a.state === "flee") {
      this.fleeFrom(a, p.pos, 8, dt);
      if (pd > 130 || a.t <= 0) this.remove(a);
      return;
    }
    if (a.state === "howl") {
      a.speed = 0;
      if (a.t <= 0) { a.state = "approach"; }
      return;
    }
    if (a.state === "approach") {
      // frischer Kadaver in der Nähe? Erst fressen
      const carcass = !a.fed && pd > 35 && G.clues.list?.find((c) => c.type === "carcass" && Math.hypot(c.pos.x - a.pos.x, c.pos.z - a.pos.z) < 80);
      if (carcass) { a.state = "toFeed"; a.target = carcass.pos; a.t = 40; return; }
      this.move(a, p.pos.x, p.pos.z, 6.5, dt);
      if (pd < 14) { a.state = "circle"; a.t = rand(3, 7); G.audio.wolfGrowl(a.pos); }
    } else if (a.state === "toFeed") {
      const d = this.move(a, a.target.x + Math.sin(a.orbit) * 1.2, a.target.z + Math.cos(a.orbit) * 1.2, 5, dt);
      if (d < 0.5 || a.t <= 0) { a.state = "feed"; a.t = rand(18, 30); }
      if (pd < 18) { a.state = "circle"; a.t = rand(2, 4); G.audio.wolfGrowl(a.pos); }
    } else if (a.state === "feed") {
      a.speed = 0;
      if (Math.random() < dt * 0.5) G.audio.eat(a.pos);
      if (pd < 18) { a.state = "circle"; a.t = rand(2, 4); G.audio.wolfGrowl(a.pos); a.fed = true; }
      if (a.t <= 0) { a.fed = true; a.state = "approach"; }
    } else if (a.state === "circle") {
      a.orbit += a.dir * dt * 0.55;
      this.move(a, p.pos.x + Math.sin(a.orbit) * 11, p.pos.z + Math.cos(a.orbit) * 11, 4.5, dt);
      if (Math.random() < dt * 0.3) G.audio.wolfGrowl(a.pos);
      if (a.t <= 0) { a.state = "lunge"; a.t = 4; }
    } else if (a.state === "lunge") {
      this.move(a, p.pos.x, p.pos.z, 9.5, dt);
      if (pd < 1.7 && a.biteCool <= 0 && !p.elevated) {
        a.biteCool = 1.5;
        p.damage(9, a.pos);
        G.audio.bite(a.pos);
        a.state = "circle";
        a.t = rand(2.5, 5);
      }
      if (a.t <= 0) { a.state = "circle"; a.t = rand(2, 4); }
    }
  }

  remove(a) {
    this.scene.remove(a.g);
    a.rig.dispose();
    const i = this.animals.indexOf(a);
    if (i >= 0) this.animals.splice(i, 1);
  }

  hitSpheres() {
    const out = [];
    for (const a of this.animals) {
      if (!a.alive) continue;
      const h = (a.kind === "deer" ? 0.72 : a.kind === "boar" ? 0.55 : 0.6) * a.scale;
      out.push({
        center: a.pos.clone().setY(a.pos.y + h), r: (a.kind === "deer" ? 0.5 : 0.45) * a.scale, part: "body", dmg: 30,
        onHit: (dmg) => this.hurt(a, dmg),
      });
    }
    return out;
  }

  hurt(a, dmg) {
    a.hp -= dmg;
    G.hud.hitmarker(false);
    if (a.kind === "wolf") G.audio.whine(a.pos);
    if (a.kind === "boar") G.audio.boarSqueal?.(a.pos, true);
    if (a.hp <= 0) {
      a.alive = false;
      a.speed = 0;
      a.g.rotation.z = Math.PI / 2;
      a.g.position.y += (a.kind === "deer" ? 0.15 : 0.14) * a.scale;
    } else if (a.kind === "wolf") {
      a.state = "lunge"; a.t = 3;
    } else if (a.kind === "boar" && !a.young && chance(0.5)) {
      a.state = "charge"; a.t = 3; a.hit = false;
    } else {
      a.state = "flee"; a.t = 8; a.from = G.player.pos.clone();
    }
  }

  /** Erlegte Tiere: Fleisch (Reh, Wildschwein) bzw. Fell (Wolf) mit [E] nehmen */
  interactables() {
    const out = [];
    const pp = G.player.pos;
    for (const a of this.animals) {
      if (a.alive || a.butchered) continue;
      if (Math.hypot(a.pos.x - pp.x, a.pos.z - pp.z) > 4) continue;
      const pos = a.pos.clone().setY(a.pos.y + 0.4 * a.scale);
      if (a.kind === "wolf") {
        out.push({ pos, label: L("Fell abziehen", "Skin the pelt"), use: () => { a.butchered = true; G.items.pelts = (G.items.pelts || 0) + 1; G.audio.eat(a.pos); G.hud.note(L("Wolfsfell genommen. Die Försterei zahlt dafür in Munition – melde es per Funk.", "Wolf pelt taken. The forestry office pays for it in ammo – report it by radio."), 6); } });
      } else {
        const n = a.young ? 1 : a.kind === "boar" ? 2 : 1 + (a.variant === 1 ? 1 : 0);
        out.push({ pos, label: L(`Fleisch nehmen (+${n})`, `Take meat (+${n})`), use: () => {
          a.butchered = true;
          G.items.counts.meat = (G.items.counts.meat || 0) + n;
          G.audio.eat(a.pos);
          G.hud.note(L(`+${n} Fleisch. Frisches Fleisch ist ein viel stärkerer Köder [5] als Dosenköder.`, `+${n} meat. Fresh meat is a much stronger bait [5] than canned bait.`), 6);
        } });
      }
    }
    return out;
  }

  scare(pos, r) {
    for (const a of this.animals) {
      if (!a.alive || a.kind === "wolf") continue;
      if (Math.hypot(a.pos.x - pos.x, a.pos.z - pos.z) < r) { a.state = "flee"; a.t = rand(5, 9); a.from = pos.clone(); }
    }
  }

  nearestDeer(pos, r) {
    let best = null, bd = r;
    for (const a of this.animals) {
      if (!a.alive || a.kind !== "deer") continue;
      const d = Math.hypot(a.pos.x - pos.x, a.pos.z - pos.z);
      if (d < bd) { bd = d; best = a; }
    }
    return best;
  }

  killDeer(a) {
    a.alive = false;
    G.audio.deerScream(a.pos);
    G.clues.addCarcass(a.pos.x, a.pos.z, true);
    this.remove(a);
  }
}
