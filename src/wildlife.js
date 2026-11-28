// Rehe (harmlos, scheu) und Wölfe (nachts gefährlich)
import * as THREE from "three";
import { CFG, G, nightFactor } from "./state.js";
import { heightAt, waterDepth } from "./terrain.js";
import { resolveCircle } from "./world.js";
import { clamp, rand, chance, angleDiff } from "./util.js";
import { AnimalRig } from "./fauna.js";

export class Wildlife {
  constructor(scene) {
    this.scene = scene;
    this.animals = [];
    this.packTimer = 90;
    for (let i = 0; i < 16; i++) this.spawnDeer(true);
  }

  randomSpot(cx, cz, rMin, rMax) {
    for (let i = 0; i < 40; i++) {
      const a = Math.random() * Math.PI * 2, r = rand(rMin, rMax);
      const x = cx + Math.sin(a) * r, z = cz + Math.cos(a) * r;
      if (Math.abs(x) > CFG.HALF - 20 || Math.abs(z) > CFG.HALF - 20) continue;
      if (waterDepth(x, z) > 0.1 || heightAt(x, z) > 55) continue;
      if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < 45) continue;
      return [x, z];
    }
    return null;
  }

  make(kind, x, z) {
    const rig = new AnimalRig(kind, kind === "deer" ? (chance(0.35) ? 1 : 0) : Math.floor(Math.random() * 2));
    const a = {
      kind, rig, g: rig.root, pos: new THREE.Vector3(x, heightAt(x, z), z), heading: Math.random() * 6.28,
      alive: true, hp: kind === "deer" ? 30 : 40, state: "idle", t: rand(2, 8), target: null,
      speed: 0, phase: Math.random() * 6, corpseT: 0, biteCool: 0,
    };
    this.scene.add(a.g);
    this.animals.push(a);
    return a;
  }

  spawnDeer(initial = false) {
    const pp = G.player?.pos || { x: CFG.CAMP.x, z: CFG.CAMP.z };
    const s = initial ? this.randomSpot(0, 0, 0, 360) : this.randomSpot(pp.x, pp.z, 150, 260);
    if (s) this.make("deer", s[0], s[1]);
  }

  spawnPack() {
    const pp = G.player.pos;
    const s = this.randomSpot(pp.x, pp.z, 70, 100);
    if (!s) return;
    const n = 2 + Math.floor(Math.random() * 2);
    for (let i = 0; i < n; i++) {
      const w = this.make("wolf", s[0] + rand(-4, 4), s[1] + rand(-4, 4));
      w.state = "approach";
      w.orbit = rand(0, 6.28);
      w.dir = chance(0.5) ? 1 : -1;
    }
    G.audio.wolfHowl(new THREE.Vector3(s[0], heightAt(s[0], s[1]) + 1, s[1]));
    G.hud.note("Wolfsgeheul. Ganz in der Nähe.", 4);
  }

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
    resolveCircle(a.pos, 0.4);
    if (waterDepth(a.pos.x, a.pos.z) > 0.5) { a.pos.x = ox; a.pos.z = oz; a.heading += 2; }
    if (a.kind === "wolf") {
      const cx = a.pos.x - CFG.CAMP.x, cz = a.pos.z - CFG.CAMP.z, cd = Math.hypot(cx, cz);
      const R = CFG.CAMP_SAFE_R;
      if (cd < R) { a.pos.x = CFG.CAMP.x + (cx / cd) * R; a.pos.z = CFG.CAMP.z + (cz / cd) * R; }
    }
    const lim = CFG.HALF - 8;
    a.pos.x = clamp(a.pos.x, -lim, lim);
    a.pos.z = clamp(a.pos.z, -lim, lim);
    a.pos.y = heightAt(a.pos.x, a.pos.z);
    a.speed = Math.hypot(a.pos.x - ox, a.pos.z - oz) / dt;
    return d;
  }

  fleeFrom(a, from, speed, dt) {
    const dx = a.pos.x - from.x, dz = a.pos.z - from.z, d = Math.hypot(dx, dz) || 1;
    this.move(a, a.pos.x + (dx / d) * 20, a.pos.z + (dz / d) * 20, speed, dt);
  }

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
      if (a.kind === "deer") this.updateDeer(a, dt, pd);
      else this.updateWolf(a, dt, pd, night);
      // Animation
      const camD = Math.hypot(a.pos.x - G.camera.position.x, a.pos.z - G.camera.position.z);
      const toP = angleDiff(a.heading, Math.atan2(-(p.pos.x - a.pos.x), -(p.pos.z - a.pos.z)));
      if (a.kind === "deer") {
        const alert = a.state !== "flee" && pd < 55;
        a.rig.update(dt, { speed: a.speed, graze: a.state === "idle" && a.graze && !alert, alert, look: alert && Math.abs(toP) < 2 ? toP : null }, camD);
      } else {
        const aggressive = a.state === "circle" || a.state === "lunge";
        a.rig.update(dt, { speed: a.speed, aggressive, look: a.state === "circle" ? toP : null }, camD);
      }
      a.g.position.copy(a.pos);
      a.g.rotation.y = a.heading;
    }
    // Nachschub an Rehen
    const deer = this.animals.filter((a) => a.kind === "deer" && a.alive).length;
    if (deer < 12 && chance(dt * 0.02)) this.spawnDeer();
    // Wolfsrudel
    const wolves = this.animals.filter((a) => a.kind === "wolf" && a.alive);
    this.packTimer -= dt;
    if (this.packTimer <= 0) {
      this.packTimer = rand(140, 220);
      if (night > 0.7 && wolves.length === 0 && !p.inCamp && G.nights >= 1 && chance(0.55)) this.spawnPack();
    }
  }

  updateDeer(a, dt, pd) {
    const p = G.player;
    const hearR = p.noise >= 1 ? 45 : p.crouch ? 9 : 22;
    const cr = G.creature;
    const cd = cr.alive ? Math.hypot(a.pos.x - cr.pos.x, a.pos.z - cr.pos.z) : 999;
    if (pd < hearR && a.state !== "flee") { a.state = "flee"; a.t = rand(4, 7); a.from = p.pos.clone(); G.audio.deerBark(a.pos); }
    if (cd < 35 && a.state !== "flee") { a.state = "flee"; a.t = rand(5, 8); a.from = cr.pos.clone(); }
    if (a.state === "flee") {
      this.fleeFrom(a, a.from, 8.5, dt);
      if (a.t <= 0) { a.state = "idle"; a.t = rand(3, 8); }
    } else if (a.state === "idle") {
      a.speed = 0;
      if (a.t <= 0) {
        a.state = "walk";
        const s = this.randomSpot(a.pos.x, a.pos.z, 8, 30);
        a.target = s ? { x: s[0], z: s[1] } : null;
        a.t = 20;
      }
    } else if (a.state === "walk") {
      if (!a.target || this.move(a, a.target.x, a.target.z, 1.3, dt) < 1 || a.t <= 0) {
        a.state = "idle";
        a.graze = chance(0.7);
        a.t = rand(4, 12);
      }
    }
    if (pd > 330) this.remove(a);
  }

  updateWolf(a, dt, pd, night) {
    const p = G.player;
    const scared = a.hp < 16 || night < 0.35 || G.items.nearFlare(a.pos, 11) || p.inCamp;
    if (scared && a.state !== "flee") { a.state = "flee"; a.t = 10; G.audio.whine(a.pos); }
    if (a.state === "flee") {
      this.fleeFrom(a, p.pos, 8, dt);
      if (pd > 130 || a.t <= 0) this.remove(a);
      return;
    }
    if (a.state === "approach") {
      this.move(a, p.pos.x, p.pos.z, 6.5, dt);
      if (pd < 14) { a.state = "circle"; a.t = rand(3, 7); G.audio.wolfGrowl(a.pos); }
    } else if (a.state === "circle") {
      a.orbit += a.dir * dt * 0.55;
      this.move(a, p.pos.x + Math.sin(a.orbit) * 11, p.pos.z + Math.cos(a.orbit) * 11, 4.5, dt);
      if (Math.random() < dt * 0.3) G.audio.wolfGrowl(a.pos);
      if (a.t <= 0) { a.state = "lunge"; a.t = 4; }
    } else if (a.state === "lunge") {
      this.move(a, p.pos.x, p.pos.z, 9.5, dt);
      if (pd < 1.7 && a.biteCool <= 0) {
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
      const h = a.kind === "deer" ? 0.66 : 0.6;
      out.push({
        center: a.pos.clone().setY(a.pos.y + h), r: a.kind === "deer" ? 0.5 : 0.42, part: "body", dmg: 30,
        onHit: (dmg) => this.hurt(a, dmg),
      });
    }
    return out;
  }

  hurt(a, dmg) {
    a.hp -= dmg;
    G.hud.hitmarker(false);
    if (a.kind === "wolf") G.audio.whine(a.pos);
    if (a.hp <= 0) {
      a.alive = false;
      a.speed = 0;
      a.g.rotation.z = Math.PI / 2;
      a.g.position.y += a.kind === "deer" ? 0.15 : 0.14;
    } else if (a.kind === "deer") {
      a.state = "flee"; a.t = 8; a.from = G.player.pos.clone();
    } else {
      a.state = "lunge"; a.t = 3;
    }
  }

  scare(pos, r) {
    for (const a of this.animals) {
      if (!a.alive || a.kind !== "deer") continue;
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
