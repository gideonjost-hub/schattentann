// Ego-Spieler: Bewegung, Ausdauer, Leben, Taschenlampe
import * as THREE from "three";
import { CFG, G, SETTINGS } from "./state.js";
import { Input } from "./input.js";
import { heightAt, waterDepth, roadDist, forestDensity } from "./terrain.js";
import { resolveCircle, lineBlocked, groundAt, floorAt } from "./world.js";
import { clamp, lerp } from "./util.js";
import { ATMO } from "./render/atmo.js";
import { L } from "./i18n.js";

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
    this.jumping = false;
    this.jumpBuf = 0;
    this.coyote = 0;
    this.landDip = 0; // Kamera-Versatz durch Absprung/Landung (Feder)
    this.landDipV = 0;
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
  }

  get headPos() {
    return this.camera.position;
  }

  lookDir(out = new THREE.Vector3()) {
    return this.camera.getWorldDirection(out);
  }

  damage(amount, fromPos) {
    if (this.dead || G.over) return;
    amount *= G.D?.dmg ?? 1; // Schwierigkeitsgrad
    this.health -= amount;
    this.lastHurt = G.clock;
    this.shake = Math.min(1.2, this.shake + amount / 25);
    G.hud.hurt(amount, fromPos);
    G.audio.hurt(amount);
    // Zusammenzucken: Kopf ruckt hoch und kippt weg vom Angreifer
    this.flinch = Math.min(1, (this.flinch || 0) + amount / 30);
    this.flinchSide = fromPos ? Math.sign(Math.cos(this.yaw) * (fromPos.x - this.pos.x) - Math.sin(this.yaw) * (fromPos.z - this.pos.z)) || 1 : Math.random() < 0.5 ? -1 : 1;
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
    // bei offener Karte darf man weiterlaufen und sich umsehen
    const look = G.overlay == null || G.overlay === "map";
    if (look) {
      // Empfindlichkeit aus den Einstellungen; beim Zoomen (Zielfernrohr) feiner
      const k = this.sens * SETTINGS.sens * (this.camera.fov / SETTINGS.fov);
      this.yaw -= Input.mdx * k;
      this.pitch -= Input.mdy * k * (SETTINGS.invertY ? -1 : 1);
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

    // Springen: Eingabe-Puffer (früh gedrückt zählt) + Kanten-Toleranz (kurz nach dem Abgang noch möglich)
    this.jumpBuf = Math.max(0, (this.jumpBuf || 0) - dt);
    this.coyote = this.onGround ? 0.12 : Math.max(0, (this.coyote || 0) - dt);
    if (look && Input.hit("Space")) this.jumpBuf = 0.15;
    if (this.jumpBuf > 0 && this.coyote > 0 && this.stamina > 6 && !this.dead && depth < 0.8) {
      this.vel.y = 5.4;
      this.onGround = false;
      this.jumping = true;
      this.coyote = 0;
      this.jumpBuf = 0;
      this.stamina -= 6;
      this.crouch = false;
      this.landDipV -= 0.6; // kurzes Abdrücken
      // Schwung mitnehmen: beim Absprung etwas Vorwärtsimpuls
      this.vel.x += wx * 0.6;
      this.vel.z += wz * 0.6;
      G.audio.footstep(this.surface(depth), 0.8);
      this.noise = 0.5;
    }
    // Leertaste früh loslassen -> niedrigerer Sprung
    // (nur einmal pro Sprung abbremsen)
    if (this.jumping && this.vel.y > 0 && !Input.down("Space")) { this.vel.y *= 0.6; this.jumping = false; }
    if (this.vel.y <= 0) this.jumping = false;

    const oldX = this.pos.x, oldZ = this.pos.z;
    const lim = CFG.HALF - 6;
    // 1) Wunschposition prüfen: zu steil oder zu tiefes Wasser -> diesen Schritt nicht machen
    let nx = clamp(this.pos.x + this.vel.x * dt, -lim, lim);
    let nz = clamp(this.pos.z + this.vel.z * dt, -lim, lim);
    const stepLen = Math.hypot(nx - oldX, nz - oldZ);
    const tooSteep = stepLen > 0.001 && (heightAt(nx, nz) - heightAt(oldX, oldZ)) / stepLen > 1.6;
    if (tooSteep || waterDepth(nx, nz) > 1.3) { nx = oldX; nz = oldZ; this.vel.x *= 0.3; this.vel.z *= 0.3; }
    this.pos.x = nx;
    this.pos.z = nz;
    // 2) Kollision mit Bäumen/Felsen: mehrfach auflösen (zwei Hindernisse dicht beieinander
    //    schieben sonst abwechselnd hin und her -> Ruckeln) und den Versatz pro Bild begrenzen
    const bx0 = this.pos.x, bz0 = this.pos.z;
    for (let k = 0; k < 3; k++) resolveCircle(this.pos, 0.38);
    const push = Math.hypot(this.pos.x - bx0, this.pos.z - bz0);
    const maxPush = 0.25;
    if (push > maxPush) {
      this.pos.x = bx0 + ((this.pos.x - bx0) / push) * maxPush;
      this.pos.z = bz0 + ((this.pos.z - bz0) / push) * maxPush;
    }

    // fallen fühlt sich mit etwas stärkerer Schwerkraft knackiger an
    this.vel.y -= (this.vel.y > 0 ? 17 : 24) * dt;
    this.pos.y += this.vel.y * dt;
    const ground = groundAt(this.pos.x, this.pos.z, this.pos.y);
    const wasGround = this.onGround;
    // Stufe hoch (Treppe, Wagenboden): Kamera federt weich nach statt zu springen
    const rise = ground - this.pos.y;
    if (wasGround && rise > 0.1 && rise < 0.45) this.landDip = (this.landDip || 0) - rise;
    if (this.pos.y <= ground) {
      const impact = -this.vel.y;
      // nur echte Sprünge/Stürze federn (nicht jedes kurze Abheben beim Bergabgehen)
      if (!wasGround && (this.airT || 0) > 0.15) this.land(impact, depth);
      if (!wasGround && impact > 10) this.damage(Math.round((impact - 10) * 6));
      this.pos.y = ground;
      this.vel.y = 0;
      this.onGround = true;
    } else if (wasGround && this.vel.y <= 0 && this.pos.y < ground + 0.35) {
      if (this.pos.y - ground > 0.1) this.landDip = (this.landDip || 0) + (this.pos.y - ground); // Stufe runter: weich
      this.pos.y = ground; // beim Gehen am Hang "kleben" (nur abwärts, nie nach einem Absprung)
      this.vel.y = 0;
    } else {
      this.onGround = false;
    }

    // Kamera-Federung (Absprung/Landung)
    this.airT = this.onGround ? 0 : (this.airT || 0) + dt;
    // (kritisch gedämpft: federt ein, ohne nachzuschwingen)
    this.landDipV = (this.landDipV || 0) + (-(this.landDip || 0) * 120 - (this.landDipV || 0) * 22) * dt;
    this.landDip = (this.landDip || 0) + this.landDipV * dt;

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
        G.audio.footstep(this.surface(depth), wantSprint ? 1 : this.crouch ? 0.35 : 0.65);
        G.creature?.mimicStep?.(); // es geht im Takt mit …
      }
    }
    this.noise = wantSprint && hspeed > 3 ? 1 : this.crouch ? 0.1 : hspeed > 0.5 ? 0.35 : 0.05;

    // Kamera
    this.shake = Math.max(0, this.shake - dt * 2.2);
    this.recoil = Math.max(0, this.recoil - dt * 4);
    const sh = this.shake * this.shake * 0.05;
    this.flinch = Math.max(0, (this.flinch || 0) - dt * 2.6);
    const fl = this.flinch * this.flinch;
    this.camera.position.set(this.pos.x + bx * rx, this.pos.y + this.eye + by + this.landDip, this.pos.z + bx * rz);
    this.camera.rotation.set(
      this.pitch + this.recoil * 0.08 + fl * 0.1 + (Math.random() - 0.5) * sh + (this.aimSwayY || 0),
      this.yaw + (Math.random() - 0.5) * sh + (this.aimSwayX || 0),
      (Math.random() - 0.5) * sh * 0.5 + fl * (this.flinchSide || 1) * 0.09
    );
    this.camera.fov = lerp(this.camera.fov, this.fovTarget, Math.min(1, dt * 12));
    this.camera.updateProjectionMatrix();

    // Leben regenerieren
    if (G.clock - this.lastHurt > 12 && this.health < 100) this.health = Math.min(100, this.health + dt * 1.5);

    // Lampe
    if (this.flashOn) {
      const before = this.battery;
      this.battery = Math.max(0, this.battery - dt * 0.2);
      if (before >= 20 && this.battery < 20) G.hud.note(L("Batterie bei 20 %. Neue gibt es an der Kiste im Camp.", "Battery at 20 %. New ones are in the crate at camp."), 5);
      if (before >= 5 && this.battery < 5) G.hud.note(L("Batterie fast leer – die Lampe flackert gleich.", "Battery almost empty – the lamp is about to flicker."), 5, true);
      if (this.battery <= 0) this.toggleFlash(false);
    }
    let fi = this.flashOn ? 95 * this.flashNearFactor() : 0;
    if (this.flashOn && this.battery < 15 && Math.random() < 0.08) fi *= Math.random() * 0.4;
    if (this.flicker > 0) { this.flicker -= dt; fi *= this.flicker > 0.25 || this.flicker < 0.08 ? 0.03 : 0.5; } // Aussetzer (scares.js)
    this.flash.intensity = fi;
    this.flash.shadow.autoUpdate = fi > 0; // Schattenkarte nur bei brennender Lampe (sonst ~160 Aufrufe umsonst)
    const nf = 1 - G.sky.day;
    // Streulicht der Lampe im Nebel (Shader in render/atmo.js)
    this.flash.getWorldPosition(ATMO.flashPos.value);
    this.flash.target.getWorldPosition(this._ft || (this._ft = new THREE.Vector3()));
    ATMO.flashDir.value.copy(this._ft).sub(ATMO.flashPos.value).normalize();
    // nur ein Hauch Streulicht – sonst wird der Nebel vor der Lampe zur weißen Wand
    ATMO.flashI.value = (fi / 95) * (0.012 + nf * 0.03);
    this.aura.intensity = 0.55 * nf;

    this.inCamp = Math.hypot(this.pos.x - CFG.CAMP.x, this.pos.z - CFG.CAMP.z) < CFG.CAMP_SAFE_R;
    this.inCabin = G.world.inCabin?.(this.pos.x, this.pos.z) ?? false;
    this.elevated = this.pos.y - heightAt(this.pos.x, this.pos.z) > 1.5; // Hochsitz: Wölfe/Keiler kommen nicht ran
  }

  /**
   * Wie weit ist die angeleuchtete Fläche weg? Nahe Flächen (Boden vor den Füßen, Baumstamm)
   * bekommen weniger Licht – wie das Auge, das sich an den hellen Fleck anpasst.
   */
  flashNearFactor() {
    const cam = this.camera;
    const o = cam.position, d = cam.getWorldDirection(this._fd || (this._fd = new THREE.Vector3()));
    let hit = 30;
    for (let t = 0.5; t < 30; t += t < 6 ? 0.25 : 0.75) {
      const x = o.x + d.x * t, y = o.y + d.y * t, z = o.z + d.z * t;
      if (heightAt(x, z) >= y) { hit = t; break; }
    }
    // Hindernisse (Stämme, Felsen) direkt vor der Lampe
    if (hit > 3 && lineBlocked(o.x, o.y, o.z, o.x + d.x * 3, o.y + d.y * 3, o.z + d.z * 3, 0)) hit = 2.5;
    const target = clamp(Math.pow(hit / 9, 1.5), 0.08, 1);
    // weich nachführen, damit es beim Umsehen nicht flackert
    this.flashAdapt = lerp(this.flashAdapt ?? target, target, 0.15);
    return this.flashAdapt;
  }

  /** Untergrund für Schrittgeräusche */
  surface(depth = 0) {
    const x = this.pos.x, z = this.pos.z;
    if (depth > 0.1) return "water";
    const fl = floorAt(x, z, this.pos.y + 0.5);
    // Bauwagen + Hochsitz = Holzbretter, die niedrige Gittertreppe = Metall
    if (fl > heightAt(x, z) + 0.05) return G.world.inCabin?.(x, z) || fl - heightAt(x, z) > 1 ? "wood" : "metal";
    if (roadDist(x, z) < 2.5) return "gravel";
    return forestDensity(x, z) > 0.55 ? "leaves" : "grass";
  }

  /** Landung: Kamera federt ein, Geräusch je nach Aufprall */
  land(impact, depth) {
    if (impact < 1.5) return;
    this.landDipV -= Math.min(impact, 12) * 0.14;
    const surface = this.surface(depth);
    const v = Math.min(1.2, 0.35 + impact * 0.09);
    G.audio.footstep(surface, v);
    if (impact > 5) setTimeout(() => G.audio.footstep(surface, v * 0.6), 70);
    this.noise = Math.max(this.noise, Math.min(1, impact / 8));
    this.stepAcc = 0;
  }

  toggleFlash(force) {
    const on = force ?? !this.flashOn;
    if (on && this.battery <= 0) {
      G.hud.note(L("Die Batterie ist leer.", "The battery is dead."));
      return;
    }
    this.flashOn = on;
    G.audio.click();
  }
}
