// SCHATTENTANN – Einstieg & Spielschleife
import { ATMO } from "./render/atmo.js"; // zuerst: ersetzt Nebel-Shader
import { Post, QUALITY } from "./render/post.js";
import { heightAt } from "./terrain.js";
import * as THREE from "three";
import { CFG, G, nightFactor } from "./state.js";
import { Input } from "./input.js";
import { buildWorld } from "./world.js";
import { Sky } from "./sky.js";
import { Player } from "./player.js";
import { Items } from "./items.js";
import { Clues } from "./clues.js";
import { Creature } from "./creature.js";
import { Wildlife } from "./wildlife.js";
import { AudioSys } from "./audio.js";
import { Hud } from "./hud.js";
import { RouteDebug } from "./routes.js";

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
Input.init(renderer.domElement);
const post = new Post(renderer, scene, camera);
G.routes = new RouteDebug(scene); // Routen-Modus: ?routen oder F9
G.post = post;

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

G.end = (win) => {
  if (G.over) return;
  G.over = true;
  G.win = win;
  setTimeout(() => {
    document.exitPointerLock?.();
    G.hud.showEnd(win);
  }, win ? 0 : 1800);
};

// ---------- Start / Pause ----------
$("startBtn").addEventListener("click", () => {
  G.audio.start();
  Input.lock();
  $("start").classList.add("hidden");
  $("hud").classList.remove("hidden");
  G.running = true;
  setTimeout(() => G.hud.note("Tag 1, kurz nach fünf. Die Sonne steht schon tief über dem Schattentann.", 7), 600);
  setTimeout(() => G.hud.note("An der Kiste im Camp [E] gibt es Nachschub. Die Straße führt zur Försterhütte.", 8), 3500);
  setTimeout(() => G.hud.note("Untersuche Spuren [E] und fotografiere sie [2] – das sind deine Beweise.", 8), 7000);
});
$("pause").addEventListener("click", (e) => {
  if (e.target.closest(".volume")) return; // Regler bedienen, ohne fortzusetzen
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
}
$("restart").addEventListener("click", () => location.reload());

Input.onLockChange = (locked) => {
  if (!G.running || G.over) return;
  G.paused = !locked;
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
  if (pt < 20 && nt >= 20) {
    G.nights++;
    G.hud.note(G.nights === 1 ? "Die erste Nacht bricht herein. Bleib in der Nähe des Feuers – oder geh auf die Jagd." : `Nacht ${G.nights}. Der Wald wird still.`, 7, true);
  }
  if (pt < 6 && nt >= 6) {
    G.day++;
    G.hud.note(`Tag ${G.day}. Die Sonne geht auf. Die Kiste im Camp ist wieder gefüllt.`, 7);
  }
}

function overlayKeys() {
  if (Input.hit("KeyM")) G.hud.openOverlay(G.overlay === "map" ? null : "map");
  if (Input.hit("Tab") || Input.hit("KeyJ")) G.hud.openOverlay(G.overlay === "journal" ? null : "journal");
  if (G.overlay === "read" && Input.hit("KeyE")) G.hud.closeOverlay();
  if (G.overlay === "journal" && Input.wheel) $("journal").scrollTop += Input.wheel * 80;
}

// ---------- Schleife ----------
let last = performance.now();
const capCanvas = document.createElement("canvas");
capCanvas.width = 384;
capCanvas.height = 216;

function frame(now) {
  requestAnimationFrame(frame);
  const dt = Math.min(0.05, (now - last) / 1000);
  last = now;

  if (G.running && !G.paused && !G.over) {
    G.clock += dt;
    advanceTime(dt);
    G.player.update(dt);
    G.items.update(dt);
    overlayKeys();
    G.creature.update(dt);
    G.wildlife.update(dt);
    G.clues.update(dt);
    G.audio.update(dt, camera);
    G.hud.update(dt);
    G.routes.update(dt);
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
  G.sky.update(G.time, camera.position, heightAt(camera.position.x, camera.position.z));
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
G.debugSheet = (...a) => import("./debug.js").then((m) => m.debugSheet(...a)); // Kontrollansichten als Raster
G.debugHands = () => import("./debug.js").then((m) => m.debugHands()); // Ego-Ansicht: Hand-/Waffenzustände
G.heightAt = heightAt;
