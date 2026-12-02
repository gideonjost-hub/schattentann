// Wetter: klar, Nebel, Regen, Gewitter – mit weichen Übergängen.
// Wirkung: Nebeldichte/Sicht (sky.js), Wolkendecke + dunklerer Tag, Regen-Schlieren um die Kamera,
// Blitze (kurz taghell, Donner verzögert), Regen wäscht alte Spuren weg und lässt das Feuer schneller herunterbrennen.
import * as THREE from "three";
import { G } from "./state.js";
import { floorAt } from "./world.js";
import { lerp } from "./util.js";
import { L } from "./i18n.js";

export const KINDS = {
  klar: { fog: 0, rain: 0, cloud: 0, dark: 0, name: L("klar", "clear") },
  nebel: { fog: 1, rain: 0, cloud: 0.35, dark: 0.15, name: L("Nebel", "fog") },
  regen: { fog: 0.3, rain: 1, cloud: 0.9, dark: 0.35, name: L("Regen", "rain") },
  gewitter: { fog: 0.4, rain: 1, cloud: 1, dark: 0.5, name: L("Gewitter", "thunderstorm") },
};
const N = 2600; // Regenschlieren
const BOX = 22, TOP = 14;

export class Weather {
  constructor(scene) {
    this.kind = "klar";
    this.next = 18; // bis zum ersten Abend bleibt es klar (Orientierung am ersten Tag)
    this.k = { fog: 0, rain: 0, cloud: 0, dark: 0 }; // geglättete Stärken 0..1
    this.flash = 0;
    this.boltT = 10;
    this.washT = 0;
    // Regen: LineSegments mit fester Fallrichtung
    const pos = new Float32Array(N * 6);
    this.drops = new Float32Array(N * 3);
    for (let i = 0; i < N; i++) this.respawn(i, new THREE.Vector3(), true);
    const geo = new THREE.BufferGeometry();
    geo.setAttribute("position", new THREE.BufferAttribute(pos, 3));
    this.rainGeo = geo;
    this.rainMat = new THREE.LineBasicMaterial({ color: 0x9aa6b0, transparent: true, opacity: 0, depthWrite: false, fog: true });
    this.rain = new THREE.LineSegments(geo, this.rainMat);
    this.rain.frustumCulled = false;
    this.rain.renderOrder = 4;
    scene.add(this.rain);
  }

  get name() { return KINDS[this.kind].name; }

  /** Tropfen i neu oben über der Kamera (nicht unter Dächern) */
  respawn(i, cam, anyHeight = false) {
    for (let k = 0; k < 4; k++) {
      const x = cam.x + (Math.random() * 2 - 1) * BOX, z = cam.z + (Math.random() * 2 - 1) * BOX;
      if (k < 3 && floorAt(x, z) > -1e9) continue; // Bauwagen/Hochsitz: kein Regen unterm Dach
      this.drops[i * 3] = x;
      this.drops[i * 3 + 1] = cam.y + (anyHeight ? Math.random() * TOP * 2 - TOP : TOP * (0.6 + Math.random() * 0.4));
      this.drops[i * 3 + 2] = z;
      return;
    }
  }

  /** neues Wetter auswürfeln (Gewitter nur aus Regen heraus) */
  roll() {
    const r = Math.random();
    let k;
    if (this.kind === "regen" && r < 0.3) k = "gewitter";
    else if (r < 0.45) k = "klar";
    else if (r < 0.65) k = "nebel";
    else k = "regen";
    if (k === this.kind) k = "klar";
    this.kind = k;
    this.next = G.time + (k === "gewitter" ? 1.5 + Math.random() * 2 : 3 + Math.random() * 5);
    if (G.running && k !== "klar") {
      const msg = { nebel: L("Nebel zieht auf. Die Sicht wird schlecht – für dich und für es.", "Fog is rolling in. Visibility is getting poor – for you and for it."), regen: L("Es beginnt zu regnen. Alte Spuren werden weggewaschen, neue drücken sich tief in den Schlamm.", "It starts to rain. Old tracks get washed away, new ones press deep into the mud."), gewitter: L("Ein Gewitter. Bei jedem Blitz siehst du für einen Moment, was zwischen den Bäumen steht.", "A thunderstorm. With every flash of lightning you see for a moment what is standing between the trees.") }[k];
      G.hud.note(msg, 7);
    }
  }

  /** Sichtweite-Faktor für die Kreatur (Nebel/Regen) */
  get sightK() { return 1 - this.k.fog * 0.55 - this.k.rain * 0.15; }

  /** Wetter-Logik ohne Darstellung (auch für die Balancing-Bots) */
  tick(dt) {
    if (G.time >= this.next) this.roll();
    const target = KINDS[this.kind];
    const r = Math.min(1, dt * 0.08); // Übergang über ~30 s Echtzeit
    for (const key of ["fog", "rain", "cloud", "dark"]) this.k[key] = lerp(this.k[key], target[key], r);
    // Blitze
    this.flash = Math.max(0, this.flash - dt * 5);
    if (this.kind === "gewitter" && this.k.rain > 0.6) {
      this.boltT -= dt;
      if (this.boltT <= 0) {
        this.boltT = 7 + Math.random() * 18;
        this.flash = 1;
        const dist = 0.3 + Math.random() * 3.5; // Sekunden bis zum Donner
        setTimeout(() => { this.flash = Math.max(this.flash, 0.55); }, 120);
        G.audio.thunder?.(dist);
      }
    }
    // Starker Regen wäscht alte Spuren weg (Fußabdrücke + Blut älter als 2 Spielstunden)
    this.washT -= dt;
    if (this.k.rain > 0.6 && this.washT <= 0) {
      this.washT = 8;
      G.clues?.washPrints?.(2);
      G.hunt?.washBlood(2);
    }
  }

  update(dt, cam) {
    this.tick(dt);
    // Regen-Schlieren
    const rk = this.k.rain;
    this.rain.visible = rk > 0.02;
    if (this.rain.visible) {
      const inside = G.player?.inCabin;
      this.rainMat.opacity = rk * (inside ? 0.18 : 0.32) * (0.6 + 0.4 * (G.sky?.day ?? 1)) + this.flash * 0.3;
      const pos = this.rainGeo.attributes.position.array;
      const fall = 17 * dt, wx = 1.6 * dt, len = 0.55;
      const activeN = Math.floor(N * rk);
      for (let i = 0; i < N; i++) {
        let y = this.drops[i * 3 + 1] - fall;
        const x = (this.drops[i * 3] += wx);
        const z = this.drops[i * 3 + 2];
        if (y < cam.y - 6 || Math.abs(x - cam.x) > BOX || Math.abs(z - cam.z) > BOX) { this.respawn(i, cam); y = this.drops[i * 3 + 1]; }
        this.drops[i * 3 + 1] = y;
        const o = i * 6;
        if (i >= activeN) { pos[o + 1] = pos[o + 4] = -9999; continue; }
        pos[o] = this.drops[i * 3]; pos[o + 1] = y; pos[o + 2] = this.drops[i * 3 + 2];
        pos[o + 3] = pos[o] - 0.05; pos[o + 4] = y + len; pos[o + 5] = pos[o + 2];
      }
      this.rainGeo.attributes.position.needsUpdate = true;
    }
    G.audio.setRain?.(rk, this.kind === "gewitter");
  }
}
