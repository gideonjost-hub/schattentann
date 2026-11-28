// Ego-Spieler: Bewegung, Ausdauer, Leben, Taschenlampe
import * as THREE from "three";
import { CFG, G } from "./state.js";
import { Input } from "./input.js";
import { heightAt, waterDepth, roadDist } from "./terrain.js";
import { resolveCircle } from "./world.js";
import { clamp, lerp } from "./util.js";
import { ATMO } from "./render/atmo.js";

export class Player {
  constructor(camera, scene) {
    this.camera = camera;
    this.pos = new THREE.Vector3(CFG.CAMP.x - 2, 0, CFG.CAMP.z + 7);
    this.pos.y = heightAt(this.pos.x, this.pos.z);
    this.vel = new THREE.Vector3();
    this.yaw = Math.PI * 0.85; // Blick Richtung Feuer/Wald
    this.pitch = -0.05;
    this.eye = 1.7;
    this.health = 100;
    this.stamina = 100;
    this.battery = 100;
    this.flashOn = false;
    this.crouch = false;
    this.onGround = true;
    this.lastHurt = -99;
    this.bob = 0;
    this.stepAcc = 0;
    this.noise = 0; // wie laut man gerade ist (0..1)
    this.shake = 0;
    this.recoil = 0;
    this.sens = 0.0022;
    this.fovTarget = 72;
    this.dead = false;
    this.inCamp = true;

    camera.rotation.order = "YXZ";

    // Taschenlampe
    this.flash = new THREE.SpotLight(0xfff1d6, 0, 70, 0.42, 0.55, 1.4);
    this.flash.castShadow = true;
    this.flash.shadow.mapSize.set(1024, 1024);
    this.flash.shadow.camera.near = 0.3;
    this.flash.shadow.camera.far = 70;
    this.flash.shadow.bias = -0.0008;
    // Lichtquelle vor dem Viewmodel, damit Waffe/Kamera nicht überstrahlt werden
    this.flash.position.set(0.12, -0.12, -0.95);
    this.flash.target.position.set(0.05, -0.3, -11);
    camera.add(this.flash);
    camera.add(this.flash.target);
    // schwaches Umgebungslicht um den Spieler, damit Nacht nicht pechschwarz ist
    this.aura = new THREE.PointLight(0x9fb2d8, 0, 9, 2);
    camera.add(this.aura);
    scene.add(camera);

    this.forward = new THREE.Vector3();
  }

  get headPos() {
    return this.camera.position;
  }

  lookDir(out = new THREE.Vector3()) {
    return this.camera.getWorldDirection(out);
  }

  damage(amount, fromPos) {
    if (this.dead || G.over) return;
    this.health -= amount;
    this.lastHurt = G.clock;
    this.shake = Math.min(1.2, this.shake + amount / 25);
    G.hud.hurt(amount);
    G.audio.hurt();
    if (fromPos) {
      const dx = this.pos.x - fromPos.x, dz = this.pos.z - fromPos.z;
      const d = Math.hypot(dx, dz) || 1;
      this.vel.x += (dx / d) * amount * 0.35;
      this.vel.z += (dz / d) * amount * 0.35;
    }
    if (this.health <= 0) {
      this.health = 0;
      this.dead = true;
      G.end(false);
    }
  }

  update(dt) {
    const look = G.overlay == null;
    if (look) {
      this.yaw -= Input.mdx * this.sens * (this.camera.fov / 72);
      this.pitch -= Input.mdy * this.sens * (this.camera.fov / 72);
      this.pitch = clamp(this.pitch, -1.45, 1.45);
    }

    // Eingabe
    let f = 0, s = 0;
    if (look && !this.dead) {
      if (Input.down("KeyW")) f += 1;
      if (Input.down("KeyS")) f -= 1;
      if (Input.down("KeyD")) s += 1;
      if (Input.down("KeyA")) s -= 1;
      if (Input.hit("KeyC")) this.crouch = !this.crouch;
      if (Input.hit("KeyF")) this.toggleFlash();
    }
    const fx = -Math.sin(this.yaw), fz = -Math.cos(this.yaw);
    const rx = Math.cos(this.yaw), rz = -Math.sin(this.yaw);
    let wx = fx * f + rx * s, wz = fz * f + rz * s;
    const wl = Math.hypot(wx, wz);
    if (wl > 0) { wx /= wl; wz /= wl; }

    const depth = waterDepth(this.pos.x, this.pos.z);
    const wantSprint = Input.down("ShiftLeft") && f > 0 && !this.crouch && this.stamina > 1;
    let speed = this.crouch ? 1.7 : 3.4;
    if (wantSprint) speed = 6.4;
    if (depth > 0.2) speed *= 0.55;
    if (G.items?.aiming) speed *= 0.6;
    if (wantSprint && wl > 0) this.stamina = Math.max(0, this.stamina - dt * 16);
    else this.stamina = Math.min(100, this.stamina + dt * (this.crouch ? 14 : 10));

    const accel = this.onGround ? 10 : 2;
    this.vel.x = lerp(this.vel.x, wx * speed, Math.min(1, accel * dt));
    this.vel.z = lerp(this.vel.z, wz * speed, Math.min(1, accel * dt));

    // Springen
    if (look && Input.hit("Space") && this.onGround && this.stamina > 8 && !this.dead) {
      this.vel.y = 5.6;
      this.onGround = false;
      this.stamina -= 8;
      this.crouch = false;
    }

    const oldX = this.pos.x, oldZ = this.pos.z;
    this.pos.x += this.vel.x * dt;
    this.pos.z += this.vel.z * dt;
    resolveCircle(this.pos, 0.38);
    const lim = CFG.HALF - 6;
    this.pos.x = clamp(this.pos.x, -lim, lim);
    this.pos.z = clamp(this.pos.z, -lim, lim);
    if (waterDepth(this.pos.x, this.pos.z) > 1.3) { this.pos.x = oldX; this.pos.z = oldZ; }

    // zu steile Hänge: zurückschieben
    const gNew = heightAt(this.pos.x, this.pos.z);
    const gOld = heightAt(oldX, oldZ);
    const moved = Math.hypot(this.pos.x - oldX, this.pos.z - oldZ);
    if (moved > 0.001 && (gNew - gOld) / moved > 1.6) { this.pos.x = oldX; this.pos.z = oldZ; }

    this.vel.y -= 18 * dt;
    this.pos.y += this.vel.y * dt;
    const ground = heightAt(this.pos.x, this.pos.z);
    if (this.pos.y <= ground) {
      if (!this.onGround && this.vel.y < -9) this.damage(Math.round((-this.vel.y - 9) * 6));
      this.pos.y = ground;
      this.vel.y = 0;
      this.onGround = true;
    } else if (this.pos.y > ground + 0.3) {
      this.onGround = false;
    } else {
      this.pos.y = ground; // Hang runter "kleben"
      this.vel.y = Math.min(this.vel.y, 0);
      this.onGround = true;
    }

    // Kopf
    const hspeed = Math.hypot(this.vel.x, this.vel.z);
    this.eye = lerp(this.eye, this.crouch ? 1.05 : 1.7, Math.min(1, dt * 10));
    if (this.onGround) this.bob += hspeed * dt * 1.9;
    const bobAmt = Math.min(1, hspeed / 4) * (wantSprint ? 0.07 : 0.04);
    const by = Math.sin(this.bob * 2) * bobAmt;
    const bx = Math.cos(this.bob) * bobAmt * 0.6;

    // Schritte
    if (this.onGround && hspeed > 0.6) {
      this.stepAcc += hspeed * dt;
      const stride = wantSprint ? 1.9 : this.crouch ? 0.9 : 1.45;
      if (this.stepAcc > stride) {
        this.stepAcc = 0;
        const surface = depth > 0.1 ? "water" : roadDist(this.pos.x, this.pos.z) < 2.5 ? "gravel" : "grass";
        G.audio.footstep(surface, wantSprint ? 1 : this.crouch ? 0.35 : 0.65);
      }
    }
    this.noise = wantSprint && hspeed > 3 ? 1 : this.crouch ? 0.1 : hspeed > 0.5 ? 0.35 : 0.05;

    // Kamera
    this.shake = Math.max(0, this.shake - dt * 2.2);
    this.recoil = Math.max(0, this.recoil - dt * 4);
    const sh = this.shake * this.shake * 0.05;
    this.camera.position.set(this.pos.x + bx * rx, this.pos.y + this.eye + by, this.pos.z + bx * rz);
    this.camera.rotation.set(
      this.pitch + this.recoil * 0.08 + (Math.random() - 0.5) * sh,
      this.yaw + (Math.random() - 0.5) * sh,
      (Math.random() - 0.5) * sh * 0.5
    );
    this.camera.fov = lerp(this.camera.fov, this.fovTarget, Math.min(1, dt * 12));
    this.camera.updateProjectionMatrix();

    // Leben regenerieren
    if (G.clock - this.lastHurt > 12 && this.health < 100) this.health = Math.min(100, this.health + dt * 1.5);

    // Lampe
    if (this.flashOn) {
      this.battery = Math.max(0, this.battery - dt * 0.2);
      if (this.battery <= 0) this.toggleFlash(false);
    }
    let fi = this.flashOn ? 95 : 0;
    if (this.flashOn && this.battery < 15 && Math.random() < 0.08) fi *= Math.random() * 0.4;
    this.flash.intensity = fi;
    const nf = 1 - G.sky.day;
    // Streulicht der Lampe im Nebel (Shader in render/atmo.js)
    this.flash.getWorldPosition(ATMO.flashPos.value);
    this.flash.target.getWorldPosition(this._ft || (this._ft = new THREE.Vector3()));
    ATMO.flashDir.value.copy(this._ft).sub(ATMO.flashPos.value).normalize();
    ATMO.flashI.value = (fi / 95) * (0.04 + nf * 0.1);
    this.aura.intensity = 0.55 * nf;

    this.inCamp = Math.hypot(this.pos.x - CFG.CAMP.x, this.pos.z - CFG.CAMP.z) < CFG.CAMP_SAFE_R;
  }

  toggleFlash(force) {
    const on = force ?? !this.flashOn;
    if (on && this.battery <= 0) {
      G.hud.note("Die Batterie ist leer.");
      return;
    }
    this.flashOn = on;
    G.audio.click();
  }
}
