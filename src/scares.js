// Inszenierte Begegnungen ("scare"-Zustand der Kreatur, ab Phase 1, nachts, selten):
//   fenster – steht am Bauwagenfenster und sieht herein (nur wenn man im Wagen ist)
//   quer    – läuft in 20–30 m quer durch den Blick / Lampenkegel
//   rand    – steht reglos am Rand des Lichts; schaut man hin, flackert die Lampe – und es ist weg
// Ablauf: Stille (Wald verstummt) → Auftritt → gesehen: Schreck-Ton, kurz halten → verschwinden → "leave".
import * as THREE from "three";
import { G, nightFactor } from "./state.js";
import { heightAt, waterDepth } from "./terrain.js";
import { lineBlocked } from "./world.js";
import { rand, chance, pick } from "./util.js";
import { L } from "./i18n.js";

const COOLDOWN = 420; // Sekunden Echtzeit zwischen zwei Auftritten
const HUSH = [2.5, 4]; // Stille davor
const v3 = new THREE.Vector3();

/** Darf jetzt einer kommen? Dann Bühne wählen und Kreatur hinstellen. true = Zustand "scare" gesetzt.
 *  force = Art erzwingen, ohne Phase/Nacht/Abklingzeit (Konsole: G.scare("rand")) */
export function startScare(cr, force) {
  if (!force && (cr.phase < 1 || nightFactor() < 0.6 || G.clock - (cr.lastScare ?? -1e9) < COOLDOWN)) return false;
  const p = G.player;
  if (p.dead || G.overlay) return false;
  const kinds = p.inCabin ? ["fenster"] : p.flashOn ? ["quer", "rand", "rand"] : ["quer", "rand"];
  const kind = force || pick(kinds);
  const stage = { fenster: stageWindow, quer: stageCross, rand: stageEdge }[kind](cr);
  if (!stage) return false;
  cr.lastScare = G.clock;
  G.audio.hush(true);
  cr.setState("scare", { kind, step: "hush", t: rand(...HUSH), ...stage });
  return true;
}

/** Bodenpunkt in Blickrichtung des Spielers: Winkel a (rad, + = rechts) und Entfernung d */
function aheadPoint(a, d) {
  const p = G.player, y = p.yaw + -a;
  const x = p.pos.x - Math.sin(y) * d, z = p.pos.z - Math.cos(y) * d;
  return { x, z };
}
const dry = (q) => waterDepth(q.x, q.z) <= 0;
const visibleFromEye = (q, h = 1.6) => {
  const e = G.camera.position;
  return !lineBlocked(e.x, e.y, e.z, q.x, heightAt(q.x, q.z) + h, q.z, 0.4);
};
const put = (cr, q) => cr.pos.set(q.x, heightAt(q.x, q.z), q.z);

function stageWindow(cr) {
  const cab = G.world.cabin;
  if (!cab?.group) return null;
  // Fenster (lokal): Mitte vorn, hinten, Stirnseite – Standpunkt 1,6 m davor
  const W = [[1.2, 2.85], [-2.05, -2.85], [4.6, 0]].map(([x, z]) => cab.group.localToWorld(v3.set(x, 0, z)).clone());
  // nicht das Fenster, auf das man gerade schaut: man soll sich umdrehen
  const look = G.camera.getWorldDirection(new THREE.Vector3());
  const e = G.camera.position;
  const cand = W.filter((w) => {
    const dx = w.x - e.x, dz = w.z - e.z, d = Math.hypot(dx, dz) || 1;
    return (dx * look.x + dz * look.z) / d < 0.5;
  });
  if (!cand.length) return null;
  const w = pick(cand);
  put(cr, w);
  return { hold: rand(1.2, 1.8), wait: 14, hunch: 0.95, crouch: 1.15 }; // kauert, Oberkörper vorgebeugt: Kopf in Fensterhöhe, knapp vor der Scheibe
}

function stageCross(cr) {
  const d = rand(20, 30), side = chance(0.5) ? 1 : -1;
  const mid = aheadPoint(0, d);
  // Start/Ende quer zur Blickrichtung
  const p = G.player, rx = Math.cos(p.yaw), rz = -Math.sin(p.yaw);
  const a = { x: mid.x - rx * 16 * side, z: mid.z - rz * 16 * side }, b = { x: mid.x + rx * 26 * side, z: mid.z + rz * 26 * side };
  if (![a, mid, b].every(dry) || !visibleFromEye(mid)) return null;
  put(cr, a);
  return { to: b, hold: 0, wait: 7 };
}

function stageEdge(cr) {
  for (let i = 0; i < 6; i++) {
    const q = aheadPoint(rand(0.3, 0.42) * (chance(0.5) ? 1 : -1), rand(15, 24));
    if (!dry(q) || !visibleFromEye(q)) continue;
    put(cr, q);
    return { hold: rand(0.5, 0.9), wait: 12 };
  }
  return null;
}

/** Wie genau schaut der Spieler hin? cos des Winkels zwischen Blick und Kopf der Kreatur */
function lookCos(cr) {
  const e = G.camera.position, h = cr.world(cr.headMarker);
  const dir = G.camera.getWorldDirection(new THREE.Vector3());
  const dx = h.x - e.x, dy = h.y - e.y, dz = h.z - e.z;
  return (dx * dir.x + dy * dir.y + dz * dir.z) / (Math.hypot(dx, dy, dz) || 1);
}

/** Zustand "scare" (aus Creature.think) */
export function sScare(cr, dt) {
  const D = cr.data;
  const seen = () => lookCos(cr) > (D.kind === "rand" ? 0.985 : 0.9) && (cr.playerSees() || D.kind === "fenster");
  switch (D.step) {
    case "hush": // Stille: es steht schon da, aber der Wald verstummt erst
      cr.facePlayer(dt);
      if (cr.stateTime > D.t) {
        D.step = "show"; D.t0 = cr.stateTime;
        if (D.kind === "fenster") { G.audio.breath(cr.pos.clone().setY(cr.pos.y + 2)); setTimeout(() => G.audio.woodBang?.(cr.pos), 900); }
      }
      return;
    case "show":
      if (D.kind === "quer") cr.moveTo(D.to.x, D.to.z, 8.5, dt, false);
      else cr.facePlayer(dt);
      if (seen()) {
        G.audio.sting();
        cr.lastSeen = G.clock;
        G.runlog?.add("scare", { fenster: L("Es sah durchs Fenster herein", "It looked in through the window"), quer: L("Es lief durch den Lichtkegel", "It walked through the beam of light"), rand: L("Es stand am Rand des Lichts", "It stood at the edge of the light") }[D.kind]);
        G.runlog && G.runlog.st.scares++;
        D.step = "hold"; D.t0 = cr.stateTime;
      } else if (cr.stateTime - D.t0 > D.wait) return end(cr); // nicht bemerkt: leise weg
      return;
    case "hold":
      if (D.kind === "quer") { cr.moveTo(D.to.x, D.to.z, 8.5, dt, false); if (cr.stateTime - D.t0 > 1.2) end(cr); return; }
      cr.facePlayer(dt);
      if (cr.stateTime - D.t0 > D.hold) {
        if (D.kind === "rand") G.player.flicker = 0.35; // Lampe setzt aus – und es ist weg
        D.step = "gone";
        D.t0 = cr.stateTime;
      }
      return;
    case "gone": {
      // Fenster: weicht rückwärts ins Dunkel. Rand: im Moment, in dem die Lampe aussetzt, weg.
      const p = G.player.pos;
      if (D.kind === "fenster") {
        const dx = cr.pos.x - p.x, dz = cr.pos.z - p.z, d = Math.hypot(dx, dz) || 1;
        // rückwärts, den Blick nicht abwendend (moveTo würde es umdrehen)
        cr.facePlayer(dt);
        cr.pos.x += (dx / d) * 3 * dt;
        cr.pos.z += (dz / d) * 3 * dt;
        cr.pos.y = heightAt(cr.pos.x, cr.pos.z);
        cr.curSpeed = 1;
      }
      if (cr.stateTime - D.t0 > (D.kind === "rand" ? 0.12 : 0.9)) {
        put(cr, cr.randomPointAround(p.x, p.z, 80, 100));
        end(cr);
      }
    }
  }
}

function end(cr) {
  G.audio.hush(false);
  cr.eventTimer = rand(40, 70);
  cr.setState("leave");
}
