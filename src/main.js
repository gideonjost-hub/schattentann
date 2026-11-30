// SCHATTENTANN – Einstieg & Spielschleife
import { ATMO } from "./render/atmo.js"; // zuerst: ersetzt Nebel-Shader
import { Post, QUALITY } from "./render/post.js";
import { heightAt } from "./terrain.js";
import * as THREE from "three";
import { CFG, G, nightFactor, DIFFS, SETTINGS, saveSettings } from "./state.js";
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
import { RouteDebug } from "./routes.js";
import { saveInfo, loadGame, deleteSave, saveGame, AutoSave } from "./save.js";
import { fmtTime } from "./util.js";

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
G.scene = scene;
G.camera = camera;
G.renderer = renderer;
G.clock = 0;

// ---------- Systeme ----------
G.audio = new AudioSys();
G.hud = new Hud();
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
Input.init(renderer.domElement);
const post = new Post(renderer, scene, camera);
G.routes = new RouteDebug(scene); // Routen-Modus: ?routen oder F9
G.post = post;
G.autosave = new AutoSave();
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
  G.world.terrain.water.setReflection(q.reflection);
  document.querySelectorAll(".qsel").forEach((s) => (s.value = name));
}
applyQuality(qualityName);

G.addEvidence = (text, points) => {
  G.evidence += points;
  G.evidenceLog.unshift({ text, points, time: G.time, day: G.day });
  G.hud.note(`+${points} Beweis – ${text}`, 6, true);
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

// ---------- Start / Pause ----------
function beginPlay() {
  G.audio.start();
  Input.lock();
  $("start").classList.add("hidden");
  $("hud").classList.remove("hidden");
  G.running = true;
}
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
const diffSel = $("diffSel");
diffSel.value = localStorage.getItem("schattentann.diff") || "jaeger";
const showDiff = () => ($("diffDesc").textContent = DIFFS[diffSel.value]?.desc || "");
diffSel.addEventListener("change", () => { localStorage.setItem("schattentann.diff", diffSel.value); showDiff(); });
showDiff();

/** Neues Spiel auf Speicherplatz slot */
function newGame(slot) {
  G.saveSlot = slot;
  deleteSave(slot);
  // neue Welt: Höhle, Spuren, Kadaver, Kratzbäume jedes Mal anders verteilt
  G.applySeed(1 + Math.floor(Math.random() * 2 ** 30), true);
  G.setDifficulty(diffSel.value);
  beginPlay();
  setTimeout(() => saveGame(), 1500); // Platz sofort belegen
  setTimeout(() => G.hud.note("Tag 1, Mittag. Nutze das Tageslicht, um dich umzusehen – gegen halb acht wird es dunkel.", 8), 600);
  setTimeout(() => G.hud.note("An der Kiste im Camp [E] gibt es Nachschub. Die Straße führt zur Försterhütte.", 8), 3500);
  setTimeout(() => G.hud.note("Untersuche Spuren [E] und fotografiere sie [2] – das sind deine Beweise.", 8), 7000);
}

/** Startmenü: 4 Speicherplätze – Fortsetzen / Löschen bzw. Neues Spiel */
function buildSlots() {
  const box = $("slots");
  box.innerHTML = "";
  for (let slot = 1; slot <= 4; slot++) { // 4 Speicherplätze (wie SAVE_SLOTS in save.js)
    const info = saveInfo(slot);
    const row = document.createElement("div");
    row.className = "slot-row" + (info ? "" : " empty");
    const txt = document.createElement("div");
    txt.className = "slot-txt";
    if (info) {
      const when = new Date(info.savedAt).toLocaleString("de-DE", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
      txt.innerHTML = `<b>Spielstand ${slot}</b> · Tag ${info.day}, ${fmtTime(info.time)} · ${info.evidence} Beweise · ${DIFFS[info.diff]?.name ?? "Jäger"} · Albrecht ${info.pages}/7<small>gespeichert ${when}</small>`;
    } else txt.innerHTML = `<b>Spielstand ${slot}</b> · leer`;
    row.append(txt);
    box.append(row);
    const btn = (label, cls, fn) => { const b = document.createElement("button"); b.textContent = label; b.className = cls; b.addEventListener("click", fn); row.append(b); return b; };
    if (info) {
      btn("Fortsetzen", "slot-go", () => {
        if (!loadGame(slot)) { buildSlots(); return; }
        G.autosave.day = G.day;
        beginPlay();
        setTimeout(() => G.hud.note(`Spielstand ${slot}: Tag ${G.day}, ${fmtTime(G.time)}. Weiter geht's.`, 6), 600);
      });
      const del = btn("Löschen", "slot-del", () => {
        if (!del.dataset.sure) { // Sicherheitsabfrage
          del.dataset.sure = "1";
          del.textContent = "Wirklich?";
          setTimeout(() => { if (del.isConnected) { delete del.dataset.sure; del.textContent = "Löschen"; } }, 3000);
          return;
        }
        deleteSave(slot);
        buildSlots();
      });
    } else btn("Neues Spiel", "slot-go", () => newGame(slot));
  }
}
buildSlots();

$("pause").addEventListener("click", (e) => {
  if (e.target.closest(".volume") || e.target.closest(".pause-btns")) return; // Regler/Knöpfe bedienen, ohne fortzusetzen
  Input.lock();
});

// ---------- Lautstärkeregler (Start- und Pausebildschirm) ----------
const VOL = [["master", "Gesamt"], ["amb", "Ambiente"], ["sfx", "Effekte"]];
const volInputs = { master: [], amb: [], sfx: [] };
for (const box of document.querySelectorAll(".volume")) {
  for (const [key, name] of VOL) {
    const label = document.createElement("label");
    label.textContent = name;
    const input = document.createElement("input");
    input.type = "range";
    input.min = 0;
    input.max = 100;
    input.value = Math.round(G.audio.vol[key] * 100);
    const out = document.createElement("output");
    out.textContent = input.value + "%";
    input.addEventListener("input", () => {
      G.audio.setVolume(key, input.value / 100);
      for (const [i, o] of volInputs[key]) { i.value = input.value; o.textContent = input.value + "%"; }
    });
    volInputs[key].push([input, out]);
    box.append(label, input, out);
  }
  const ql = document.createElement("label");
  ql.textContent = "Grafik";
  const qs = document.createElement("select");
  qs.className = "qsel";
  for (const n of Object.keys(QUALITY)) {
    const o = document.createElement("option");
    o.value = n;
    o.textContent = n[0].toUpperCase() + n.slice(1);
    qs.append(o);
  }
  qs.value = qualityName;
  qs.addEventListener("change", () => applyQuality(qs.value));
  box.append(ql, qs, document.createElement("span"));

  // Steuerung: Mausempfindlichkeit, Sichtfeld, Y umkehren
  const slider = (name, min, max, step, get, set, fmt) => {
    const l = document.createElement("label");
    l.textContent = name;
    const i = document.createElement("input");
    Object.assign(i, { type: "range", min, max, step, value: get() });
    i.className = "set-" + name;
    const o = document.createElement("output");
    o.textContent = fmt(get());
    i.addEventListener("input", () => {
      set(+i.value);
      saveSettings();
      document.querySelectorAll(".set-" + name).forEach((x) => { x.value = i.value; x.nextSibling.textContent = fmt(+i.value); });
    });
    box.append(l, i, o);
  };
  slider("Maus", 0.2, 2.5, 0.05, () => SETTINGS.sens, (v) => (SETTINGS.sens = v), (v) => Math.round(v * 100) + "%");
  slider("Sichtfeld", 60, 95, 1, () => SETTINGS.fov, (v) => (SETTINGS.fov = v), (v) => v + "°");
  const check = (name, cls, get, set) => {
    const l = document.createElement("label");
    l.textContent = name;
    const c = document.createElement("input");
    c.type = "checkbox";
    c.className = cls;
    c.checked = get();
    c.addEventListener("change", () => { set(c.checked); document.querySelectorAll("." + cls).forEach((x) => (x.checked = c.checked)); });
    box.append(l, c, document.createElement("span"));
  };
  check("Maus Y umkehren", "set-invert", () => SETTINGS.invertY, (v) => { SETTINGS.invertY = v; saveSettings(); });
  // Entwicklermodus: Kreatur + Tiere durch Wände und auf der Karte, KI-Infokasten, Test-Knöpfe
  check("Entwicklermodus (F9)", "devToggle", () => G.routes.on, (v) => G.routes.toggle(v));
  if (box.closest("#pause")) {
    const dev = document.createElement("div");
    dev.className = "devTools" + (G.routes.on ? "" : " hidden");
    const acts = [["h1", "+1 h"], ["h6", "+6 h"], ["night", "Nacht"], ["weather", "Wetter ›"], ["summon", "Kreatur herholen"], ["phase", "Wut +1"], ["heal", "Heilen"], ["evidence", "+5 Beweise"]];
    for (const [a, t] of acts) {
      const b = document.createElement("button");
      b.textContent = t;
      b.addEventListener("click", () => G.routes.action(a));
      dev.append(b);
    }
    box.append(dev);
  }
}
$("restart").addEventListener("click", () => location.reload());
// Pause: speichern und zurück ins Startmenü (Seite neu laden = frische Welt für den nächsten Spielstand)
$("toMenu").addEventListener("click", () => { saveGame(); location.reload(); });

Input.onLockChange = (locked) => {
  if (!G.running || G.over) return;
  G.paused = !locked;
  if (!locked) saveGame(); // Pause = Spielstand sichern
  // Esc hebt die Maussperre auf: offene Fenster (Monitor, Funk, Notizbuch, Tagebuch) schließen,
  // sonst liegen sie über dem Pause-Bildschirm und schlucken den Klick zum Fortsetzen
  if (!locked && G.overlay && G.overlay !== "map") G.hud.closeOverlay();
  $("pause").classList.toggle("hidden", locked);
  if (locked) G.audio.ctx?.resume();
};

addEventListener("resize", () => {
  if (innerWidth < 2 || innerHeight < 2) return; // ausgeblendetes Fenster
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight);
  post.setSize(innerWidth, innerHeight);
});

// ---------- Zeit ----------
function advanceTime(dt) {
  const prev = G.time;
  G.time += dt / CFG.SECONDS_PER_HOUR;
  const pt = prev % 24, nt = G.time % 24;
  if (pt < 21 && nt >= 21) {
    G.nights++;
    G.hud.note(G.nights === 1 ? "Die erste Nacht bricht herein. Bleib in der Nähe des Feuers – oder geh auf die Jagd." : `Nacht ${G.nights}. Der Wald wird still.`, 7, true);
  }
  if (pt < 6 && nt >= 6) {
    G.day++;
    G.hud.note(`Tag ${G.day}. Die Sonne geht auf. Die Kiste im Camp ist wieder gefüllt.`, 7);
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
      if (bi >= 0) { G.marks.splice(bi, 1); G.hud.note("Markierung gelöscht.", 3); }
      else G.hud.note("Keine Markierung in der Nähe (40 m).", 3);
    } else {
      G.marks.push({ x: p.x, z: p.z, n: (G.markN = (G.markN || 0) + 1) });
      if (G.marks.length > 6) G.marks.shift();
      G.hud.note(`Markierung ${G.markN} gesetzt (Karte + Kompass). [Shift+P] löscht die nächste.`, 4);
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
    advanceTime(dt);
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
    G.clues.update(dt);
    G.audio.update(dt, camera);
    G.hud.update(dt);
    G.routes.update(dt);
    G.autosave.update(dt);
  } else if (G.over && G.running) {
    G.creature.update(dt);
    G.player.update(dt);
  } else if (!G.running) {
    // Startbildschirm: langsamer Kameraschwenk über das Camp
    const t = now * 0.00005;
    camera.position.set(CFG.CAMP.x + Math.sin(t) * 24, G.player.pos.y + 9, CFG.CAMP.z + Math.cos(t) * 24);
    camera.lookAt(CFG.CAMP.x, G.player.pos.y + 2, CFG.CAMP.z);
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

window.G = G; // zum Debuggen in der Konsole
G.input = Input; // Tests: z. B. G.input.mouse.add(2) = rechte Maustaste gedrückt halten
G.debugSheet = (...a) => import("./debug.js").then((m) => m.debugSheet(...a)); // Kontrollansichten als Raster
G.debugHands = () => import("./debug.js").then((m) => m.debugHands()); // Ego-Ansicht: Hand-/Waffenzustände
G.debugAnimals = (...a) => import("./debug.js").then((m) => m.debugAnimals(...a)); // Wildtiere: Haltungen & Gangarten
G.heightAt = heightAt;
G.sim = (o) => import("./sim.js").then((m) => m.runSim(o)); // Balancing-Bots im Zeitraffer (danach neu laden)
