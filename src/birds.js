// Krähenschwärme: picken auf Lichtungen, fliegen krächzend auf, wenn der Hohle (oder der Spieler) kommt.
// Warnsignal für den Spieler. 3 Draw-Calls für alle Vögel (Körper + 2 Flügel als InstancedMesh).
import * as THREE from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { CFG, G } from "./state.js";
import { heightAt, forestDensity, waterDepth } from "./terrain.js";
import { rand, chance, clamp, lerp } from "./util.js";

const MAX = 30;

function bodyGeometry() {
  const body = new THREE.SphereGeometry(1, 10, 8).scale(0.055, 0.05, 0.13);
  const head = new THREE.SphereGeometry(0.042, 8, 6).translate(0, 0.035, -0.135);
  const beak = new THREE.ConeGeometry(0.016, 0.06, 6).rotateX(-Math.PI / 2).translate(0, 0.03, -0.195);
  const tail = new THREE.BoxGeometry(0.07, 0.008, 0.11).translate(0, 0.0, 0.16);
  return mergeGeometries([body, head, beak, tail]);
}

function wingGeometry(side) {
  // Flügel mit gefingerten Handschwingen: Trapez, Gelenk an der Schulter
  const g = new THREE.BufferGeometry();
  const s = side;
  const v = [
    0, 0, -0.05, s * 0.18, 0.0, -0.06, s * 0.4, 0, -0.02,
    0, 0, 0.06, s * 0.18, 0, 0.09, s * 0.4, 0, 0.05,
  ];
  g.setAttribute("position", new THREE.Float32BufferAttribute(v, 3));
  g.setIndex(s > 0 ? [0, 3, 1, 1, 3, 4, 1, 4, 2, 2, 4, 5] : [0, 1, 3, 1, 4, 3, 1, 2, 4, 2, 5, 4]);
  g.computeVertexNormals();
  return g;
}

export class Birds {
  constructor(scene) {
    const mat = new THREE.MeshLambertMaterial({ color: 0x151518, side: THREE.DoubleSide });
    this.body = new THREE.InstancedMesh(bodyGeometry(), mat, MAX);
    this.wingL = new THREE.InstancedMesh(wingGeometry(-1), mat, MAX);
    this.wingR = new THREE.InstancedMesh(wingGeometry(1), mat, MAX);
    for (const m of [this.body, this.wingL, this.wingR]) {
      m.count = 0;
      m.frustumCulled = false;
      m.castShadow = true;
      scene.add(m);
    }
    this.flocks = [];
    for (let i = 0; i < 3; i++) this.spawnFlock(true);
    this._m = new THREE.Matrix4(); this._w = new THREE.Matrix4(); this._q = new THREE.Quaternion();
    this._e = new THREE.Euler(0, 0, 0, "YXZ"); this._p = new THREE.Vector3(); this._s = new THREE.Vector3(1, 1, 1);
  }

  groundSpot(cx, cz, rMin, rMax) {
    for (let i = 0; i < 40; i++) {
      const a = Math.random() * Math.PI * 2, r = rand(rMin, rMax);
      const x = cx + Math.sin(a) * r, z = cz + Math.cos(a) * r;
      if (Math.abs(x) > CFG.HALF - 30 || Math.abs(z) > CFG.HALF - 30) continue;
      if (waterDepth(x, z) > 0 || heightAt(x, z) > 50 || forestDensity(x, z) > 0.45) continue;
      if (Math.hypot(x - CFG.CAMP.x, z - CFG.CAMP.z) < 50) continue;
      return { x, z };
    }
    return { x: cx, z: cz };
  }

  spawnFlock(initial = false) {
    const pp = G.player?.pos || { x: CFG.CAMP.x, z: CFG.CAMP.z };
    const c = initial ? this.groundSpot(0, 0, 40, 330) : this.groundSpot(pp.x, pp.z, 120, 220);
    const n = 5 + Math.floor(Math.random() * 4);
    const f = { c, state: "ground", t: 0, birds: [], orbitA: Math.random() * 6.28, dir: chance(0.5) ? 1 : -1 };
    for (let i = 0; i < n; i++) {
      const x = c.x + rand(-5, 5), z = c.z + rand(-5, 5);
      f.birds.push({
        pos: new THREE.Vector3(x, heightAt(x, z), z), vel: new THREE.Vector3(), yaw: Math.random() * 6.28,
        flap: Math.random() * 6, hop: 0, peck: Math.random() * 3, offA: Math.random() * 6.28, offR: rand(2, 7), offH: rand(-3, 3),
      });
    }
    this.flocks.push(f);
  }

  /** Schwärme im Umkreis aufscheuchen (z. B. Schuss) */
  scare(pos, r) {
    for (const f of this.flocks) {
      if (f.state === "ground" && Math.hypot(f.c.x - pos.x, f.c.z - pos.z) < r) this.takeOff(f, pos);
    }
  }

  takeOff(f, from) {
    f.state = "fly";
    f.t = rand(25, 45);
    const away = Math.atan2(f.c.x - from.x, f.c.z - from.z);
    // neuer Landeplatz weg von der Störung
    const tx = f.c.x + Math.sin(away) * rand(120, 200), tz = f.c.z + Math.cos(away) * rand(120, 200);
    f.dest = this.groundSpot(tx, tz, 0, 60);
    f.center = new THREE.Vector3(f.c.x, heightAt(f.c.x, f.c.z) + 28, f.c.z);
    for (const b of f.birds) {
      b.vel.set(Math.sin(away) * rand(3, 5) + rand(-1, 1), rand(4, 6), Math.cos(away) * rand(3, 5) + rand(-1, 1));
    }
    const p = new THREE.Vector3(f.c.x, heightAt(f.c.x, f.c.z) + 1, f.c.z);
    G.audio.wings?.(p, f.birds.length);
    G.audio.crowCaw?.(p);
    setTimeout(() => G.audio.crowCaw?.(p), 600 + Math.random() * 500);
    setTimeout(() => G.audio.crowCaw?.(p.clone().setY(p.y + 15)), 1600 + Math.random() * 800);
    f.cawT = rand(2, 4);
  }

  update(dt) {
    const pp = G.player.pos;
    const cr = G.creature;
    let n = 0;
    for (const f of [...this.flocks]) {
      const pd = Math.hypot(f.c.x - pp.x, f.c.z - pp.z);
      if (f.state === "ground") {
        const cd = cr?.alive ? Math.hypot(f.c.x - cr.pos.x, f.c.z - cr.pos.z) : 999;
        const pScare = pd < (G.player.noise >= 1 ? 30 : G.player.crouch ? 8 : 15);
        if (cd < 55) this.takeOff(f, cr.pos);
        else if (pScare) this.takeOff(f, pp);
        else if (pd > 360) { this.flocks.splice(this.flocks.indexOf(f), 1); this.spawnFlock(); continue; }
      } else {
        f.t -= dt;
        f.orbitA += f.dir * dt * 0.35;
        // Zentrum wandert zum Landeplatz
        const target = f.t > 0 ? f.center : new THREE.Vector3(f.dest.x, heightAt(f.dest.x, f.dest.z) + 1, f.dest.z);
        if (f.t > 0) f.center.lerp(new THREE.Vector3(f.dest.x, f.center.y, f.dest.z), dt * 0.04);
        f.cawT -= dt;
        if (f.cawT < 0) { f.cawT = rand(3, 7); G.audio.crowCaw?.(f.center); }
        let landed = 0;
        for (const b of f.birds) {
          let tx, ty, tz;
          if (f.t > 0) {
            const a = f.orbitA + b.offA;
            tx = target.x + Math.sin(a) * (10 + b.offR * 2); tz = target.z + Math.cos(a) * (10 + b.offR * 2); ty = target.y + b.offH;
          } else {
            tx = target.x + Math.sin(b.offA) * b.offR; tz = target.z + Math.cos(b.offA) * b.offR; ty = heightAt(tx, tz);
          }
          const dx = tx - b.pos.x, dy = ty - b.pos.y, dz = tz - b.pos.z;
          const d = Math.hypot(dx, dy, dz);
          const sp = f.t > 0 ? 9 : clamp(d * 0.8, 2, 9);
          b.vel.x = lerp(b.vel.x, (dx / (d || 1)) * sp, dt * 1.6);
          b.vel.y = lerp(b.vel.y, (dy / (d || 1)) * sp, dt * 1.6);
          b.vel.z = lerp(b.vel.z, (dz / (d || 1)) * sp, dt * 1.6);
          if (f.t <= 0 && d < 0.4) { b.vel.set(0, 0, 0); b.pos.set(tx, ty, tz); landed++; }
          else b.pos.addScaledVector(b.vel, dt);
          const gy = heightAt(b.pos.x, b.pos.z);
          if (b.pos.y < gy) b.pos.y = gy;
          if (b.vel.lengthSq() > 0.05) b.yaw = Math.atan2(-b.vel.x, -b.vel.z);
          b.flap += dt * (b.vel.y > -0.5 ? 14 : 4);
        }
        if (f.t <= 0 && landed === f.birds.length) { f.state = "ground"; f.c = f.dest; }
      }
      // Instanzen schreiben
      for (const b of f.birds) {
        if (n >= MAX) break;
        const flying = f.state === "fly" || b.pos.y > heightAt(b.pos.x, b.pos.z) + 0.05;
        let y = b.pos.y, pitch = 0, flapA;
        if (flying) {
          pitch = clamp(-b.vel.y * 0.05, -0.4, 0.4);
          flapA = b.vel.y < -1.2 ? 0.15 : Math.sin(b.flap) * 0.9;
        } else {
          // am Boden: hüpfen und picken
          b.peck -= dt;
          if (b.peck < 0) { b.peck = rand(0.5, 2.5); if (chance(0.3)) { b.hop = 0.25; b.yaw += rand(-1, 1); } }
          b.hop = Math.max(0, b.hop - dt);
          y += Math.sin((b.hop / 0.25) * Math.PI) * 0.08;
          pitch = b.peck < 0.3 ? 0.5 : 0;
          flapA = -1.35; // angelegt
        }
        this._e.set(pitch, b.yaw, 0);
        this._q.setFromEuler(this._e);
        this._p.set(b.pos.x, y + 0.08, b.pos.z);
        this._m.compose(this._p, this._q, this._s);
        this.body.setMatrixAt(n, this._m);
        this._w.makeRotationZ(flapA).premultiply(this._m);
        this.wingR.setMatrixAt(n, this._w);
        this._w.makeRotationZ(-flapA).premultiply(this._m);
        this.wingL.setMatrixAt(n, this._w);
        n++;
      }
    }
    for (const m of [this.body, this.wingL, this.wingR]) {
      m.count = n;
      m.instanceMatrix.needsUpdate = true;
    }
  }
}
