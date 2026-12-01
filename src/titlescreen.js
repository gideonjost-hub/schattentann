// Titelbildschirm-Szene: Dämmerung am Waldrand, Nebel, langsame Kamerafahrt. Ab und zu steht etwas zwischen
// den Bäumen – mit Geweih und leuchtenden Augen – und ist beim nächsten Flackern wieder weg. Fernes Klopfen.
// Läuft nur, solange das Spiel nicht gestartet ist (main.js ruft update() im Startbildschirm).
import * as THREE from "three";
import { G } from "./state.js";
import { heightAt } from "./terrain.js";

const TIME = 20.5; // Abenddämmerung: noch Restlicht am Himmel, Augen leuchten schon
// Kamera am Rand der Wiese, Blick auf die Waldkante
const CAM_A = new THREE.Vector3(-138, 0, 56), CAM_B = new THREE.Vector3(-124, 0, 50);
const LOOK = new THREE.Vector3(-152, 0, 8);

export class TitleScene {
  constructor() {
    this.t = 0;
    this.A = CAM_A; this.B = CAM_B; this.look = LOOK; // Blickpunkt (zum Ausprobieren änderbar)
    this.on = true;
    this.next = 9; // erster Auftritt nach ein paar Sekunden
    this.shown = 0; // Restzeit des Auftritts
    this.knockT = 14;
    this.flick = document.getElementById("fade");
    this._v = new THREE.Vector3();
    G.time = TIME;
    if (G.weather) G.weather.k.fog = 0.42; // Bodennebel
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
    f.style.opacity = "0.85";
    setTimeout(() => { f.style.transition = "opacity 0.35s"; f.style.opacity = "0"; }, 90);
  }

  /** Stelle an der Waldkante im Blickfeld, 32–48 m vor der Kamera, nicht in einem Stamm */
  spot(cam) {
    const dir = this._v.copy(this.look).sub(cam).setY(0).normalize();
    const side = new THREE.Vector3(-dir.z, 0, dir.x);
    const trees = G.world.treeColliders || [];
    for (let k = 0; k < 60; k++) {
      const d = 24 + Math.random() * 22, s = 3 + Math.random() * 13; // rechts der Mitte (links liegt das Menü)
      const x = cam.x + dir.x * d + side.x * s, z = cam.z + dir.z * d + side.z * s;
      if (trees.some((t) => Math.hypot(t.x - x, t.z - z) < t.r + 1.2)) continue;
      // von der Kamera aus ab der Brust sichtbar (nicht hinter der Kuppe der Wiese)
      const ey = cam.y, ty = heightAt(x, z) + 1.5;
      let seen = true;
      for (let i = 1; i < 14 && seen; i++) {
        const f = i / 14, sx = cam.x + (x - cam.x) * f, sz = cam.z + (z - cam.z) * f;
        if (heightAt(sx, sz) > ey + (ty - ey) * f - 0.15) seen = false;
      }
      if (seen) return { x, z };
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
    camera.lookAt(L.x + Math.sin(t * 0.05) * 6, heightAt(L.x, L.z) + 4.5 + Math.sin(t * 0.21) * 0.3, L.z);
    G.player.pos.set(p.x, heightAt(p.x, p.z), p.z); // Ton-System hört von hier

    // die Kreatur: steht still im Nebel, schaut her, verschwindet beim Flackern
    const c = G.creature;
    if (this.shown > 0) {
      this.shown -= dt;
      const dx = p.x - c.pos.x, dz = p.z - c.pos.z;
      c.heading = Math.atan2(-dx, -dz);
      c.animate(dt);
      if (this.shown <= 0) { this.flicker(); c.root.visible = false; this.next = 18 + Math.random() * 14; }
    } else {
      this.next -= dt;
      if (this.next <= 0) {
        const s = this.spot(p);
        if (s) {
          c.pos.set(s.x, heightAt(s.x, s.z), s.z);
          c.state = Math.random() < 0.6 ? "freeze" : "stalk";
          c.curSpeed = 0;
          c.alive = true;
          c.root.visible = true;
          this.shown = 6 + Math.random() * 4;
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
