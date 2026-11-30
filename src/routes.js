// Routen-Modus zum Testen: Kreatur, Rehe und Wölfe dauerhaft markiert, mit Spur und Ziel.
// Aktivieren: URL-Parameter ?routen oder Taste F9 (umschalten). Spuren auch auf der Karte [M].
import * as THREE from "three";
import { G } from "./state.js";
import { worldToMap } from "./world.js";

const COLORS = { creature: "#ff3030", deer: "#ffa030", wolf: "#40a0ff", boar: "#b070ff" };
const NAMES = { creature: "Der Hohle", deer: "Reh", wolf: "Wolf", boar: "Wildschwein" };
const STATE_DE = {
  rest: "ruht", roam: "streift", stalk: "schleicht an", freeze: "erstarrt", charge: "ANGRIFF", throw: "wirft",
  leave: "zieht ab", flee: "flieht", investigate: "untersucht", bait: "zum Köder", hunt: "jagt Reh", feed: "frisst",
  sabotage: "Wildkamera", raid: "Überfall Camp", trapped: "in Falle", dead: "tot", idle: "steht", walk: "geht", approach: "nähert sich",
  circle: "kreist", lunge: "springt an",
};

function labelTexture() {
  const c = document.createElement("canvas");
  c.width = 256; c.height = 64;
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return { c, t };
}

class Track {
  constructor(scene, kind, maxPts) {
    this.kind = kind;
    this.max = maxPts;
    this.n = 0;
    this.pts = [];
    const col = new THREE.Color(COLORS[kind]);
    this.geo = new THREE.BufferGeometry();
    this.arr = new Float32Array(maxPts * 3);
    this.geo.setAttribute("position", new THREE.BufferAttribute(this.arr, 3));
    this.geo.setDrawRange(0, 0);
    this.line = new THREE.Line(this.geo, new THREE.LineBasicMaterial({ color: col, transparent: true, opacity: 0.8, depthTest: false, fog: false }));
    this.line.frustumCulled = false;
    this.line.renderOrder = 20;
    // Leuchtpunkt + Beschriftung (konstante Bildschirmgröße, durch Wände sichtbar)
    this.dot = new THREE.Sprite(new THREE.SpriteMaterial({ color: col, depthTest: false, fog: false, sizeAttenuation: false }));
    this.dot.scale.setScalar(kind === "creature" ? 0.022 : 0.013);
    this.dot.renderOrder = 21;
    this.lab = labelTexture();
    this.label = new THREE.Sprite(new THREE.SpriteMaterial({ map: this.lab.t, depthTest: false, fog: false, sizeAttenuation: false, transparent: true }));
    this.label.scale.set(0.16, 0.04, 1);
    this.label.center.set(0.5, -0.4);
    this.label.renderOrder = 22;
    this.lastText = "";
    for (const o of [this.line, this.dot, this.label]) scene.add(o);
  }
  push(p) {
    this.pts.push([p.x, p.y + 0.6, p.z]);
    if (this.pts.length > this.max) this.pts.shift();
    this.pts.forEach((q, i) => this.arr.set(q, i * 3));
    this.geo.attributes.position.needsUpdate = true;
    this.geo.setDrawRange(0, this.pts.length);
  }
  setText(txt) {
    if (txt === this.lastText) return;
    this.lastText = txt;
    const g = this.lab.c.getContext("2d");
    g.clearRect(0, 0, 256, 64);
    g.font = "bold 22px monospace";
    g.textAlign = "center";
    g.lineWidth = 5;
    g.strokeStyle = "rgba(0,0,0,0.85)";
    g.fillStyle = COLORS[this.kind];
    g.strokeText(txt, 128, 40);
    g.fillText(txt, 128, 40);
    this.lab.t.needsUpdate = true;
  }
  setVisible(v) { for (const o of [this.line, this.dot, this.label]) o.visible = v; }
  dispose(scene) {
    for (const o of [this.line, this.dot, this.label]) scene.remove(o);
    this.geo.dispose();
    this.lab.t.dispose();
  }
}

export class RouteDebug {
  constructor(scene) {
    this.scene = scene;
    // an/aus: URL ?routen, Taste F9 oder Schalter im Pausemenü; wird gespeichert
    this.on = new URLSearchParams(location.search).has("routen") || localStorage.getItem("schattentann.dev") === "1";
    this.tracks = new Map(); // Objekt -> Track
    this.sample = 0;
    // Zielinie der Kreatur
    this.targetGeo = new THREE.BufferGeometry();
    this.targetGeo.setAttribute("position", new THREE.BufferAttribute(new Float32Array(6), 3));
    this.targetLine = new THREE.Line(this.targetGeo, new THREE.LineDashedMaterial({ color: 0xffffff, dashSize: 1.5, gapSize: 1, depthTest: false, fog: false }));
    this.targetLine.frustumCulled = false;
    this.targetLine.renderOrder = 20;
    scene.add(this.targetLine);
    // Infokasten
    this.box = document.createElement("div");
    this.box.style.cssText = "position:fixed;bottom:96px;left:12px;z-index:50;font:12px/1.45 monospace;color:#eee;background:rgba(0,0,0,.55);padding:6px 9px;border-left:3px solid #ff3030;white-space:pre;pointer-events:none";
    document.body.appendChild(this.box);
    addEventListener("keydown", (e) => { if (e.code === "F9") { e.preventDefault(); this.toggle(); } });
    // Karte erweitern
    const draw = G.hud.drawMap.bind(G.hud);
    G.hud.drawMap = () => { draw(); if (this.on) this.drawMap(); };
    this.apply();
  }

  toggle(force) {
    this.on = force ?? !this.on;
    localStorage.setItem("schattentann.dev", this.on ? "1" : "0");
    this.apply();
    if (G.running) G.hud.note(this.on ? "Entwicklermodus an (F9): Kreatur und Tiere sichtbar" : "Entwicklermodus aus (F9)", 3);
  }

  apply() {
    for (const t of this.tracks.values()) t.setVisible(this.on);
    this.targetLine.visible = this.on;
    this.box.style.display = this.on ? "block" : "none";
    document.querySelectorAll(".devToggle").forEach((c) => (c.checked = this.on));
    document.querySelectorAll(".devTools").forEach((d) => d.classList.toggle("hidden", !this.on));
    if (G.overlay === "map") G.hud.drawMap();
  }

  /** Test-Aktionen (Knöpfe im Pausemenü, nur im Entwicklermodus) */
  action(name) {
    const cr = G.creature, p = G.player, W = G.weather;
    const say = (t) => G.hud.note("[Entwickler] " + t, 3);
    if (name === "h1") { G.time += 1; say("+1 Stunde"); }
    if (name === "h6") { G.time += 6; say("+6 Stunden"); }
    if (name === "night") { G.time = Math.floor(G.time / 24) * 24 + 23; say("Nacht (23 Uhr)"); }
    if (name === "weather" && W) {
      const order = ["klar", "nebel", "regen", "gewitter"];
      W.kind = order[(order.indexOf(W.kind) + 1) % order.length];
      W.next = G.time + 6;
      say("Wetter: " + W.name);
    }
    if (name === "summon" && cr.alive) {
      const a = p.yaw + Math.PI + (Math.random() - 0.5);
      cr.pos.set(p.pos.x - Math.sin(a) * 40, 0, p.pos.z - Math.cos(a) * 40);
      cr.pos.y = G.heightAt(cr.pos.x, cr.pos.z);
      cr.setState("stalk", { timer: 30, offset: 0.4, dist: 35 });
      say("Kreatur 40 m hinter dir, schleicht an");
    }
    if (name === "phase") { cr.anger = Math.min(3, (cr.anger || 0) + 1); say("Wut/Phase +1 → " + Math.max(cr.phase, cr.anger)); }
    if (name === "heal") { p.health = 100; p.stamina = 100; p.battery = 100; say("Leben, Ausdauer, Batterie voll"); }
    if (name === "evidence") { G.addEvidence("Entwickler", 5); }
  }

  creatureTarget(cr) {
    const d = cr.data || {};
    if (cr.via) return cr.via;
    if (cr.state === "bait" && d.bait) return d.bait.pos;
    if (cr.state === "hunt" && d.deer) return d.deer.pos;
    if (cr.state === "sabotage" && d.cam) return d.cam.pos;
    if (cr.state === "charge" || cr.state === "stalk" || cr.state === "throw") return G.player.pos;
    if (d.target) return d.target;
    if (d.tx != null) return { x: d.tx, z: d.tz };
    if (d.x != null) return { x: d.x, z: d.z };
    return null;
  }

  update(dt) {
    if (!this.on) return;
    const cr = G.creature;
    const list = [{ obj: cr, kind: "creature", pos: cr.pos, state: cr.state, alive: cr.alive }];
    for (const a of G.wildlife.animals) list.push({ obj: a, kind: a.kind, pos: a.pos, state: a.alive ? a.state : "dead", alive: a.alive });
    // neue Tiere anlegen, verschwundene entfernen
    const seen = new Set();
    for (const it of list) {
      seen.add(it.obj);
      if (!this.tracks.has(it.obj)) this.tracks.set(it.obj, new Track(this.scene, it.kind, it.kind === "creature" ? 1800 : 400));
    }
    for (const [obj, t] of this.tracks) if (!seen.has(obj)) { t.dispose(this.scene); this.tracks.delete(obj); }

    this.sample -= dt;
    const doSample = this.sample <= 0;
    if (doSample) this.sample = 0.5;
    const pp = G.player.pos;
    for (const it of list) {
      const t = this.tracks.get(it.obj);
      if (!Number.isFinite(it.pos.x)) continue;
      const h = it.kind === "creature" ? 3.6 : it.kind === "deer" ? 1.6 : 1.2;
      t.dot.position.set(it.pos.x, it.pos.y + h, it.pos.z);
      t.label.position.copy(t.dot.position);
      const dist = Math.round(Math.hypot(it.pos.x - pp.x, it.pos.z - pp.z));
      t.setText(`${NAMES[it.kind]}: ${STATE_DE[it.state] || it.state} · ${dist} m`);
      if (doSample) {
        const last = t.pts[t.pts.length - 1];
        if (!last || Math.hypot(last[0] - it.pos.x, last[2] - it.pos.z) > 0.3) t.push(it.pos);
      }
    }
    // Ziel der Kreatur
    const tg = cr.alive ? this.creatureTarget(cr) : null;
    this.targetLine.visible = !!tg;
    if (tg) {
      const a = this.targetGeo.attributes.position;
      a.setXYZ(0, cr.pos.x, cr.pos.y + 2, cr.pos.z);
      a.setXYZ(1, tg.x, G.heightAt(tg.x, tg.z) + 1, tg.z);
      a.needsUpdate = true;
      this.targetLine.computeLineDistances();
    }
    // Infokasten (ausblenden, solange Karte/Tagebuch offen sind)
    this.box.style.display = G.overlay ? "none" : "block";
    const deer = G.wildlife.animals.filter((a) => a.kind === "deer" && a.alive).length;
    const wolves = G.wildlife.animals.filter((a) => a.kind === "wolf" && a.alive).length;
    const boars = G.wildlife.animals.filter((a) => a.kind === "boar" && a.alive).length;
    const fmt = (v) => Math.round(v);
    const W = G.weather, camp = G.camp, pl = G.player;
    const raidIn = cr.lastRaid != null ? Math.max(0, fmt(600 - (G.clock - cr.lastRaid))) : 0;
    this.box.textContent =
      `ENTWICKLERMODUS (F9)\n` +
      `Leistung: ${this.perfLine()}\n` +
      `Der Hohle: ${STATE_DE[cr.state] || cr.state} (${fmt(cr.stateTime)} s)\n` +
      `  Phase ${cr.phase} · Wut ${cr.anger || 0} · HP ${fmt(cr.hp)}/${cr.maxHp} · ${fmt(cr.distanceToPlayer())} m\n` +
      `  Pos ${fmt(cr.pos.x)} / ${fmt(cr.pos.z)}${tg ? ` → Ziel ${fmt(tg.x)} / ${fmt(tg.z)}` : ""}\n` +
      `  Angriff ${cr.canCharge() ? "bereit" : "Pause"} · Camp ${cr.campSafe() ? "sicher" : "UNSICHER"} · Blut ${fmt((cr.bleed || 0) * 100)} %\n` +
      `  Nachahmungen ${cr.mimicCount || 0} · Überfall ${raidIn ? `in ${raidIn} s möglich` : "möglich"}${G.hunt?.nestBurned ? " · Nest verbrannt" : ""}\n` +
      `Rehe: ${deer} · Wölfe: ${wolves} · Wildschweine: ${boars}\n` +
      `Wetter: ${W?.name ?? "-"}${W ? ` (Wechsel ${fmt(Math.max(0, W.next - G.time) * 10) / 10} h)` : ""}\n` +
      `Feuer ${fmt(camp?.fuel ?? 0)} % · Strom ${camp?.power() ? "an" : "aus"}${camp?.cableCut ? " (Kabel!)" : ""}\n` +
      `Du: ${fmt(pl.pos.x)} / ${fmt(pl.pos.z)}${pl.elevated ? " · Hochsitz" : ""}${pl.inCabin ? " · Bauwagen" : ""}${pl.inCamp ? " · Camp" : ""}`;
  }

  /** FPS (geglättet), Bildzeit, Zeichenaufrufe und Dreiecke des letzten Bildes */
  perfLine() {
    const p = G.perf;
    if (!p) return "–";
    this.msAvg = this.msAvg ? this.msAvg * 0.92 + p.ms * 0.08 : p.ms;
    const q = localStorage.getItem("schattentann.quality") || "mittel";
    return `${Math.round(1000 / this.msAvg)} FPS (${this.msAvg.toFixed(1)} ms) · ${p.calls} Aufrufe · ${Math.round(p.tris / 1000)}k Dreiecke · ${q}`;
  }

  drawMap() {
    const cv = G.hud.mapCanvas, c = cv.getContext("2d"), S = cv.width;
    for (const t of this.tracks.values()) {
      if (t.pts.length < 1) continue;
      c.strokeStyle = COLORS[t.kind];
      c.globalAlpha = t.kind === "creature" ? 0.9 : 0.55;
      c.lineWidth = t.kind === "creature" ? 2 : 1;
      c.beginPath();
      t.pts.forEach(([x, , z], i) => { const [mx, my] = worldToMap(x, z, S); i ? c.lineTo(mx, my) : c.moveTo(mx, my); });
      c.stroke();
      const [mx, my] = worldToMap(t.dot.position.x, t.dot.position.z, S);
      c.globalAlpha = 1;
      c.fillStyle = COLORS[t.kind];
      c.beginPath(); c.arc(mx, my, t.kind === "creature" ? 5 : 3, 0, 7); c.fill();
      if (t.kind === "creature") {
        c.font = "bold 11px monospace";
        c.textAlign = "center";
        c.lineWidth = 3;
        c.strokeStyle = "rgba(0,0,0,0.8)";
        const txt = STATE_DE[G.creature.state] || G.creature.state;
        c.strokeText(txt, mx, my - 9);
        c.fillText(txt, mx, my - 9);
        c.lineWidth = 1;
      }
    }
    c.globalAlpha = 1;
    c.lineWidth = 1;
  }
}
