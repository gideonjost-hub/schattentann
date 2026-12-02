// Titelbildschirm-Szene: das Camp am Nachmittag – der Forst-Bauwagen rechts im Bild, langsame Kamerafahrt.
// Selten steht etwas mit Geweih hinten an der Waldkante, sieht herüber und geht zurück zwischen die Stämme.
// Fernes Klopfen. Läuft nur, solange das Spiel nicht gestartet ist (main.js ruft update() im Startbildschirm).
import * as THREE from "three";
import { G } from "./state.js";
import { heightAt } from "./terrain.js";
import { lineBlocked } from "./world.js";

const TIME = 15.5; // Nachmittag, warmes Licht
// Kamera und Blickpunkt in Bauwagen-Koordinaten (Tür vorn = +z): schräg vorn, Blick links am Wagen vorbei,
// damit der Wagen rechts vom Menü steht
const CAM_A = [5.5, 8.5], CAM_B = [8.5, 6.5], LOOK = [-5.5, -1], LOOK_H = 2.2;

export class TitleScene {
  constructor() {
    this.t = 0;
    const cab = G.world.cabin.group, w = ([x, z]) => cab.localToWorld(new THREE.Vector3(x, 0, z));
    this.A = w(CAM_A); this.B = w(CAM_B); this.look = w(LOOK); // Weltpunkte (zum Ausprobieren änderbar)
    this.on = true;
    this.next = 14; // erster Auftritt nach einer Weile
    this.shown = 0; // Restzeit des Auftritts
    this.knockT = 14;
    this.flick = document.getElementById("fade");
    this._v = new THREE.Vector3();
    G.time = TIME;
    if (G.weather) G.weather.k.fog = 0.05; // nur ein Hauch Dunst
    // Spieler/Kreatur leihen wir uns aus und geben sie beim Start zurück
    this.saved = { p: G.player.pos.clone(), yaw: G.player.yaw, c: G.creature.pos.clone(), heading: G.creature.heading };
    G.creature.root.visible = false;
    // Ton darf erst nach der ersten Eingabe starten (Browser-Regel)
    const wake = () => { if (this.on) G.audio.start(); };
    addEventListener("pointerdown", wake, { once: true });
    addEventListener("keydown", wake, { once: true });
  }

  /** Spiel beginnt: Szene aufräumen (Uhrzeit/Wetter setzt das Spiel selbst) */
  stop() {
    if (!this.on) return;
    this.on = false;
    if (G.weather) G.weather.k.fog = 0;
    this.flick.style.transition = ""; this.flick.style.opacity = "";
    const c = G.creature;
    G.player.pos.copy(this.saved.p); G.player.yaw = this.saved.yaw;
    c.pos.copy(this.saved.c); c.heading = this.saved.heading;
    c.root.visible = true;
    c.setState("rest");
    if (G.items?.vm) G.items.vm.visible = true;
    G.items?.updateModelVisibility?.();
  }

  /** kurzes Flackern (überdeckt das Verschwinden) */
  flicker() {
    const f = this.flick;
    f.style.transition = "none";
    f.style.background = "#000";
    f.style.opacity = "0.35";
    setTimeout(() => { f.style.transition = "opacity 0.35s"; f.style.opacity = "0"; }, 90);
  }

  /** Stelle an der Wiese/Waldkante 24–42 m entfernt, im Bild rechts vom Menü, frei sichtbar (kein Stamm, nicht hinter dem Wagen) */
  spot(camera) {
    const cam = camera.position;
    const dir = this._v.copy(this.look).sub(cam).setY(0).normalize();
    const side = new THREE.Vector3(-dir.z, 0, dir.x);
    const trees = G.world.treeColliders || [];
    const q = new THREE.Vector3();
    for (let k = 0; k < 80; k++) {
      const d = 24 + Math.random() * 18, s = -12 + Math.random() * 40;
      const x = cam.x + dir.x * d + side.x * s, z = cam.z + dir.z * d + side.z * s;
      if (trees.some((t) => Math.hypot(t.x - x, t.z - z) < t.r + 1.2)) continue;
      const y = heightAt(x, z);
      q.set(x, y + 1.6, z).project(camera);
      if (q.x < -0.2 || q.x > 0.85 || Math.abs(q.y) > 0.8) continue; // links liegt das Menü
      if (lineBlocked(cam.x, cam.y, cam.z, x, y + 2.2, z, 0.5) || lineBlocked(cam.x, cam.y, cam.z, x, y + 1.2, z, 0.5)) continue;
      return { x, z };
    }
    return null;
  }

  update(dt, camera) {
    if (!this.on) return;
    this.t += dt;
    const t = this.t;
    G.time = TIME;
    if (G.items?.vm) G.items.vm.visible = false; // keine Hände/Ausrüstung vor der Kamera
    // Kamerafahrt: langsam hin und her an der Wiese entlang, leichtes Atmen
    const k = 0.5 - 0.5 * Math.cos(t * 0.035);
    const p = camera.position.lerpVectors(this.A, this.B, k);
    p.y = heightAt(p.x, p.z) + 1.75 + Math.sin(t * 0.6) * 0.03;
    const L = this.look;
    camera.lookAt(L.x + Math.sin(t * 0.05) * 2, heightAt(L.x, L.z) + LOOK_H + Math.sin(t * 0.21) * 0.1, L.z);
    G.player.pos.set(p.x, heightAt(p.x, p.z), p.z); // Ton-System hört von hier

    // die Kreatur: steht still im Nebel, schaut her, verschwindet beim Flackern
    const c = G.creature;
    if (this.shown > 0) {
      this.shown -= dt;
      const dx = p.x - c.pos.x, dz = p.z - c.pos.z;
      if (this.shown > 4) c.heading = Math.atan2(-dx, -dz); // schaut her
      else { // geht zurück zwischen die Bäume
        c.state = "roam";
        c.heading = Math.atan2(dx, dz);
        c.curSpeed = 1.3;
        c.pos.x -= Math.sin(c.heading) * 1.3 * dt; c.pos.z -= Math.cos(c.heading) * 1.3 * dt;
        c.pos.y = heightAt(c.pos.x, c.pos.z);
      }
      c.animate(dt);
      if (this.shown <= 0) { this.flicker(); c.root.visible = false; this.next = 25 + Math.random() * 20; }
    } else {
      this.next -= dt;
      if (this.next <= 0) {
        const s = this.spot(camera);
        if (s) {
          c.pos.set(s.x, heightAt(s.x, s.z), s.z);
          c.state = Math.random() < 0.6 ? "freeze" : "stalk";
          c.curSpeed = 0;
          c.alive = true;
          c.root.visible = true;
          this.shown = 9 + Math.random() * 3;
          if (G.audio.ok && Math.random() < 0.5) G.audio.snap(c.pos, 0.6);
        } else this.next = 3;
      }
    }

    // Ton: Wind/Grillen laufen über das Ton-System, ab und zu fernes Klopfen
    if (G.audio.ok) {
      G.audio.update(dt, camera);
      this.knockT -= dt;
      if (this.knockT <= 0) {
        this.knockT = 25 + Math.random() * 25;
        const a = Math.random() * Math.PI * 2;
        G.audio.knock({ x: p.x + Math.cos(a) * 160, y: p.y, z: p.z + Math.sin(a) * 160 }, 2 + Math.floor(Math.random() * 2), 0.7, 0, true);
      }
    }
  }
}
