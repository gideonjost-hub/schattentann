// SCHATTENTANN – Einstieg & Spielschleife
import { ATMO } from "./render/atmo.js"; // zuerst: ersetzt Nebel-Shader
import { Post, QUALITY } from "./render/post.js";
import { heightAt } from "./terrain.js";
import * as THREE from "three";
import { CFG, G, nightFactor, DIFFS } from "./state.js";
import { Input } from "./input.js";
import { buildWorld } from "./world.js";
import { Sky } from "./sky.js";
import { Player } from "./player.js";
import { Items } from "./items.js";
import { Clues } from "./clues.js";
import { Creature } from "./creature.js";
import { Wildlife } from "./wildlife.js";
import { Birds } from "./birds.js";
import { Progress } from "./progress.js";
import { Monitor } from "./monitor.js";
import { Camp } from "./camp.js";
import { Hunt } from "./hunt.js";
import { Weather } from "./weather.js";
import { Story } from "./story.js";
import { AudioSys } from "./audio.js";
import { Hud } from "./hud.js";
import { Captions } from "./captions.js";
import { RouteDebug } from "./routes.js";
import { TitleScene } from "./titlescreen.js";
import { deleteSave, saveGame, AutoSave } from "./save.js";
import { initMenus } from "./menu.js";
import { RunLog } from "./runlog.js";
import { Events } from "./events.js";
import { L, applyHtml } from "./i18n.js";

applyHtml(); // englische Texte aus data-en (index.html) einsetzen, bevor HUD/Menüs ihre Elemente suchen

const $ = (id) => document.getElementById(id);

// ---------- Renderer ----------
const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: "high-performance" });
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.5));
renderer.setSize(innerWidth, innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.05;
$("game").appendChild(renderer.domElement);

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(72, innerWidth / innerHeight, 0.05, 1000);
camera.layers.enable(1); // Ebene 1: Gras/Teppich (die Spiegelkamera des Sees sieht sie nicht)
G.scene = scene;
G.camera = camera;
G.renderer = renderer;
G.clock = 0;

// ---------- Systeme ----------
G.audio = new AudioSys();
G.hud = new Hud();
G.captions = new Captions(G.audio); // Untertitel für Geräusche (Einstellung)
G.world = buildWorld(scene);
G.sky = new Sky(scene);
G.player = new Player(camera, scene);
G.items = new Items(camera, scene);
G.clues = new Clues(scene);
G.creature = new Creature(scene);
G.wildlife = new Wildlife(scene);
G.birds = new Birds(scene);
G.progress = new Progress();
G.monitor = new Monitor();
G.camp = new Camp(scene);
G.hunt = new Hunt(scene);
G.weather = new Weather(scene);
G.story = new Story(scene);
G.events = new Events(); // Funk-Tagesaufträge + Nachtereignisse
Input.init(renderer.domElement);
const post = new Post(renderer, scene, camera);
G.routes = new RouteDebug(scene); // Routen-Modus: ?routen oder F9
G.post = post;
G.autosave = new AutoSave();
G.title = new TitleScene(); // Startbildschirm: Dämmerung, Nebel, etwas zwischen den Bäumen
G.save = saveGame;

// ---------- Grafikstufe ----------
let qualityName = localStorage.getItem("schattentann.quality") || "mittel";
if (!QUALITY[qualityName]) qualityName = "mittel";
function applyQuality(name) {
  qualityName = name;
  localStorage.setItem("schattentann.quality", name);
  const q = QUALITY[name];
  const pr = Math.min(devicePixelRatio, q.pixelRatio);
  const w = Math.max(2, innerWidth), h = Math.max(2, innerHeight);
  renderer.setPixelRatio(pr);
  renderer.setSize(w, h);
  post.setPixelRatio(pr);
  post.setSize(w, h);
  post.apply(q);
  const sh = G.sky.light.shadow;
  if (sh.mapSize.x !== q.shadow) {
    sh.mapSize.set(q.shadow, q.shadow);
    sh.map?.dispose();
    sh.map = null;
  }
  G.player.flash.castShadow = q.flashShadow;
  G.world.quality.treeNear = q.treeNear;
  G.world.grass.setRadius(q.grassRadius);
  G.world.lawn.setQuality(...q.lawn);
  G.world.terrain.water.setReflection(q.reflection);
  document.querySelectorAll(".qsel").forEach((s) => (s.value = name));
}
applyQuality(qualityName);

G.addEvidence = (text, points) => {
  G.evidence += points;
  G.evidenceLog.unshift({ text, points, time: G.time, day: G.day });
  G.hud.note(`+${points} ${L("Beweis", "evidence")} – ${text}`, 6, true);
};

const captures = [];
G.requestCapture = (cb) => captures.push(cb);

G.end = (win, kind = win ? "kill" : "death") => {
  if (G.over) return;
  G.over = true;
  G.win = win;
  G.hud.setScope(0); // Zielfernrohr-Blende weg
  deleteSave(); // Spiel vorbei: kein Fortsetzen
  setTimeout(() => {
    document.exitPointerLock?.();
    G.hud.showEnd(win, kind);
  }, win ? (kind === "escape" ? 2500 : 0) : 1800);
};

G.runlog = new RunLog(); // Spielprotokoll (runlog.js): hängt sich an note/damage/end usw.
G.runlog.install();

// ---------- Welt & Schwierigkeit (für Menü, Spielstand, Bots, Prüfungen) ----------
/** Welt aus dem Startwert: Höhlenplatz, Nest, Spuren, Albrechts Strecke. fresh = neues Spiel (Kreatur in die Höhle) */
G.applySeed = (seed, fresh = false) => {
  G.seed = seed;
  G.world.setLair(seed === 777 ? 0 : seed % CFG.LAIR_SPOTS.length); // 777 = alte Spielstände: Höhle im Nordosten
  G.hunt.moveNest();
  G.clues.reset(seed);
  G.story.reset(seed);
  if (fresh) {
    const L = CFG.LAIR;
    G.creature.pos.set(L.x, heightAt(L.x, L.z), L.z);
    G.creature.setState("rest");
  }
};

/** Schwierigkeitsgrad anwenden (neues Spiel: Kreatur mit vollem Leben) */
G.setDifficulty = (key, fresh = true) => {
  G.diff = DIFFS[key] ? key : "jaeger";
  G.D = DIFFS[G.diff];
  G.creature.maxHp = Math.round(320 * G.D.hp);
  if (fresh) G.creature.hp = G.creature.maxHp;
};

// ---------- Menüs (menu.js): Start, Speicherplätze, Pause, Einstellungen ----------
initMenus({ applyQuality, getQuality: () => qualityName });

addEventListener("resize", () => {
  if (innerWidth < 2 || innerHeight < 2) return; // ausgeblendetes Fenster
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight);
  post.setSize(innerWidth, innerHeight);
});

// ---------- Zeit ----------
/** Spielzeit weiterzählen: neue Nacht um 21 Uhr, neuer Tag um 6 Uhr (auch von den Bots genutzt) */
G.advanceTime = function advanceTime(dt) {
  const prev = G.time;
  G.time += dt / CFG.SECONDS_PER_HOUR;
  const pt = prev % 24, nt = G.time % 24;
  if (pt < 21 && nt >= 21) {
    G.nights++;
    G.hud.note(G.nights === 1 ? L("Die erste Nacht bricht herein. Bleib in der Nähe des Feuers – oder geh auf die Jagd.", "The first night falls. Stay near the fire – or go hunting.") : L(`Nacht ${G.nights}. Der Wald wird still.`, `Night ${G.nights}. The forest goes quiet.`), 7, true);
  }
  if (pt < 6 && nt >= 6) {
    G.day++;
    G.hud.note(L(`Tag ${G.day}. Die Sonne geht auf. Die Kiste im Camp ist wieder gefüllt.`, `Day ${G.day}. The sun rises. The crate at camp has been refilled.`), 7);
  }
}

function overlayKeys(before) {
  // [P] eigene Markierung setzen (max. 6), [Shift+P] nächste löschen
  if (Input.hit("KeyP") && (G.overlay == null || G.overlay === "map")) {
    const p = G.player.pos;
    G.marks ??= [];
    if (Input.down("ShiftLeft")) {
      let bi = -1, bd = 40;
      G.marks.forEach((m, i) => { const d = Math.hypot(m.x - p.x, m.z - p.z); if (d < bd) { bd = d; bi = i; } });
      if (bi >= 0) { G.marks.splice(bi, 1); G.hud.note(L("Markierung gelöscht.", "Marker removed."), 3); }
      else G.hud.note(L("Keine Markierung in der Nähe (40 m).", "No marker nearby (40 m)."), 3);
    } else {
      G.marks.push({ x: p.x, z: p.z, n: (G.markN = (G.markN || 0) + 1) });
      if (G.marks.length > 6) G.marks.shift();
      G.hud.note(L(`Markierung ${G.markN} gesetzt (Karte + Kompass). [Shift+P] löscht die nächste.`, `Marker ${G.markN} set (map + compass). [Shift+P] removes the nearest.`), 4);
    }
    G.audio.click?.();
    if (G.overlay === "map") G.hud.drawMap();
  }
  if (Input.hit("KeyM")) G.hud.openOverlay(G.overlay === "map" ? null : "map");
  if (Input.hit("Tab") || Input.hit("KeyJ")) G.hud.openOverlay(G.overlay === "journal" ? null : "journal");
  // nur schließen, wenn das Notizbuch schon VOR diesem Tastendruck offen war
  // (sonst öffnet und schließt dasselbe [E] es im selben Bild)
  if (["read", "radio", "monitor"].includes(G.overlay) && before === G.overlay && Input.hit("KeyE")) G.hud.closeOverlay();
  if (G.overlay === "journal" && Input.wheel) $("journal").scrollTop += Input.wheel * 80;
}

// ---------- Schleife ----------
let last = performance.now();
const capCanvas = document.createElement("canvas");
capCanvas.width = 384;
capCanvas.height = 216;

function frame(now) {
  requestAnimationFrame(frame);
  if (G.simulating) return; // Balancing-Simulation läuft ohne Rendern
  // Entwicklermodus: Zeichenaufrufe über das ganze Bild zählen (alle Durchgänge, nicht nur den letzten)
  if (G.routes?.on) {
    renderer.info.autoReset = false;
    G.perf = { calls: renderer.info.render.calls, tris: renderer.info.render.triangles, ms: now - last };
    renderer.info.reset();
  } else renderer.info.autoReset = true;
  const dt = Math.min(0.05, (now - last) / 1000);
  last = now;

  if (G.running && !G.paused && !G.over) {
    G.clock += dt;
    G.advanceTime(dt);
    const overlayBefore = G.overlay;
    G.player.update(dt);
    G.items.update(dt);
    overlayKeys(overlayBefore);
    G.creature.update(dt);
    G.wildlife.update(dt);
    G.birds.update(dt);
    G.progress.update(dt);
    G.monitor.update(dt);
    G.camp.update(dt);
    G.hunt.update(dt, G.clock);
    G.weather.update(dt, camera.position);
    G.story.update(dt, G.clock);
    G.events.update();
    G.clues.update(dt);
    G.audio.update(dt, camera);
    G.hud.update(dt);
    G.routes.update(dt);
    G.autosave.update(dt);
    G.runlog.update(dt);
  } else if (G.over && G.running) {
    G.creature.update(dt);
    G.player.update(dt);
  } else if (!G.running) {
    G.title.update(dt, camera); // Startbildschirm-Szene (titlescreen.js)
  }
  const tSec = now / 1000;
  ATMO.uTime.value = tSec;
  ATMO.uWind.value = 0.65 + 0.45 * Math.max(0, Math.sin(tSec * 0.13) * Math.sin(tSec * 0.071 + 1)) + 0.15 * Math.sin(tSec * 0.5);
  G.world.update(dt, tSec, camera.position);
  // Schattenkarte nur jedes zweite Bild neu (halbiert die Schatten-Zeichenaufrufe; Sonne/Objekte bewegen sich langsam)
  const shadowTick = ((G.frameNo = (G.frameNo || 0) + 1) & 1) === 0;
  G.sky.update(G.time, camera.position, heightAt(camera.position.x, camera.position.z), shadowTick);
  // nur der Sonnen-/Mondschatten wird gedrosselt; die Taschenlampe bleibt jedes Bild aktuell
  G.sky.light.shadow.autoUpdate = false;
  G.sky.light.shadow.needsUpdate = shadowTick;
  post.update(tSec, G.sky, nightFactor());

  if (innerWidth < 2 || innerHeight < 2) { Input.endFrame(); return; }
  G.world.terrain.water.renderReflection(renderer, scene, camera, dt);
  post.render();
  if (captures.length) {
    const ctx = capCanvas.getContext("2d");
    ctx.drawImage(renderer.domElement, 0, 0, capCanvas.width, capCanvas.height);
    for (const cb of captures.splice(0)) cb(capCanvas);
  }
  Input.endFrame();
}
requestAnimationFrame(frame);
// Ladebildschirm weg, sobald das erste Bild steht (Shader sind dann übersetzt); erst dann läuft das Titel-Intro an
requestAnimationFrame(() => requestAnimationFrame(() => {
  document.body.classList.add("ready");
  const l = document.getElementById("loading");
  l.classList.add("done");
  setTimeout(() => l.remove(), 1300);
}));

window.G = G; // zum Debuggen in der Konsole
G.input = Input; // Tests: z. B. G.input.mouse.add(2) = rechte Maustaste gedrückt halten
G.debugSheet = (...a) => import("./debug.js").then((m) => m.debugSheet(...a)); // Kontrollansichten als Raster
G.debugHands = () => import("./debug.js").then((m) => m.debugHands()); // Ego-Ansicht: Hand-/Waffenzustände
G.debugAnimals = (...a) => import("./debug.js").then((m) => m.debugAnimals(...a)); // Wildtiere: Haltungen & Gangarten
G.debugCreature = (...a) => import("./debug.js").then((m) => m.debugCreature(...a)); // der Hohle: Haltungen, Angriff, Tod, Nahaufnahmen
G.heightAt = heightAt;
G.sim = (o) => import("./sim.js").then((m) => m.runSim(o)); // Balancing-Bots im Zeitraffer (danach neu laden)
G.scare = (kind) => import("./scares.js").then((m) => m.startScare(G.creature, kind)); // Auftritt testen: "fenster" | "quer" | "rand"
G.selftest = (o) => import("./selftest.js").then((m) => m.runSelftest(o)); // automatische Prüfungen im Startmenü (danach neu laden)
