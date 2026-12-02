// Spielstand: automatisch speichern (Tageswechsel, alle 2 Minuten, beim Verlassen der Seite) und fortsetzen.
// Gespeichert wird alles, was den Fortschritt ausmacht – keine Fotos, keine Wildtiere (die leben einfach weiter).
import * as THREE from "three";
import { G } from "./state.js";
import { heightAt } from "./terrain.js";
import { goodsToSave, goodsFromSave } from "./progress.js";
import { groundAt } from "./world.js";
import { L } from "./i18n.js";

// 4 Speicherplätze; G.saveSlot = aktueller Platz (Autosave schreibt dorthin)
export const SAVE_SLOTS = 4;
const OLD_KEY = "schattentann.save";
const keyOf = (slot) => `schattentann.save.${slot}`;
const VERSION = 1;
// alter Einzel-Spielstand → Platz 1
try {
  const old = localStorage.getItem(OLD_KEY);
  if (old) { if (!localStorage.getItem(keyOf(1))) localStorage.setItem(keyOf(1), old); localStorage.removeItem(OLD_KEY); }
} catch {}
const read = (slot) => { try { return JSON.parse(localStorage.getItem(keyOf(slot)) || "null"); } catch { return null; } };
const AUTOSAVE_EVERY = 120; // Sekunden Spielzeit

const r2 = (v) => Math.round(v * 100) / 100;

/** Kurzinfo eines Speicherplatzes für das Startmenü oder null */
export function saveInfo(slot) {
  const d = read(slot);
  if (!d || d.v !== VERSION) return null;
  return { day: d.g.day, time: d.g.time, evidence: d.g.evidence, savedAt: d.savedAt, diff: d.g.diff || "jaeger", pages: d.story?.found?.length ?? 0 };
}

export function deleteSave(slot = G.saveSlot) {
  if (slot) localStorage.removeItem(keyOf(slot));
}

function snapshot() {
  const it = G.items, pl = G.player, cr = G.creature, cl = G.clues, pr = G.progress, cp = G.camp;
  // Fußabdrücke in zeitlicher Reihenfolge (Ringpuffer ab dem Schreibkopf)
  const prints = [];
  const n = cl.prints.length;
  for (let k = 0; k < n; k++) {
    const p = cl.prints[(cl.printHead + k) % n];
    if (p) prints.push({ x: r2(p.x), z: r2(p.z), heading: r2(p.heading), side: p.side || 1, trackId: p.trackId, time: r2(p.time) });
  }
  return {
    v: VERSION,
    savedAt: Date.now(),
    g: {
      time: G.time, day: G.day, nights: G.nights, clock: G.clock,
      evidence: G.evidence, evidenceLog: G.evidenceLog.slice(0, 60),
      crateReadyDay: G.crateReadyDay, readHut: G.readHut, stats: G.stats,
      bearings: G.bearings || [],
      seed: G.clues.seedValue ?? G.seed, diff: G.diff, hutAmmo: !!G.hutAmmoTaken,
      marks: G.marks || [], markN: G.markN || 0,
    },
    runlog: G.runlog?.toJSON(),
    events: G.events?.toJSON(),
    weather: G.weather ? { kind: G.weather.kind, next: G.weather.next } : null,
    hunt: G.hunt ? { nestBurned: G.hunt.nestBurned, sampled: [...G.hunt.sampled] } : null,
    story: G.story ? { found: [...G.story.found], camp: G.story.campFound, remains: G.story.remainsFound } : null,
    player: { x: pl.pos.x, z: pl.pos.z, yaw: pl.yaw, pitch: pl.pitch, health: pl.health, stamina: pl.stamina, battery: pl.battery },
    items: { counts: it.counts, pelts: it.pelts, mag: it.mag, reserve: it.reserve, camNum: it.camNum, creaturePhotos: it.creaturePhotos, sel: it.sel },
    placed: G.placed.map((o) => ({
      type: o.type, x: o.pos.x, z: o.pos.z, yaw: o.yaw, num: o.num,
      armed: o.armed, eaten: o.eaten, strong: o.strong, broken: o.broken, placedAt: o.placedAt,
    })),
    creature: cr.alive ? {
      x: cr.pos.x, z: cr.pos.z, heading: cr.heading, hp: cr.hp, phase: cr.phase, anger: cr.anger,
      lastAte: cr.lastAte, lastHunt: cr.lastHunt, wound: cr.wound || 0,
    } : null,
    clues: {
      fixed: cl.list.slice(0, cl.seedCount).map((c) => [c.discovered ? 1 : 0, c.documented ? 1 : 0, c.hair ? 1 : 0]),
      extra: cl.list.slice(cl.seedCount).filter((c) => c.type === "carcass").map((c) => ({
        x: c.pos.x, z: c.pos.z, fresh: !!c.fresh, discovered: c.discovered, documented: c.documented,
      })),
      tracks: [...cl.tracks.entries()],
      nextTrack: cl.nextTrack,
      prints,
    },
    progress: {
      reported: pr.reported, claimed: [...pr.claimed], delivered: [...pr.delivered],
      pending: pr.pending ? { at: pr.pending.at, goods: goodsToSave(pr.pending.goods) } : null,
      crate: goodsToSave(pr.crate),
      nightVision: pr.nightVision, bigCaliber: pr.bigCaliber, heavyTrap: pr.heavyTrap, extractReady: !!pr.extractReady,
      camsPlaced: pr.camsPlaced, meatPlaced: pr.meatPlaced, camCreature: pr.camCreature, nvHint: !!pr.nvHint,
      heliAt: pr.heli ? (pr.heli.state === "waiting" ? pr.heli.at : G.time) : null,
    },
    camp: {
      fuel: cp.fuel, wood: cp.wood, pile: cp.pile, pileDay: cp.pileDay, gas: cp.gas, cans: cp.cans, genOn: cp.genOn,
      cableCut: !!cp.cableCut, raidNews: cp.raidNews || [],
      logDay: [...cp.logDay.entries()],
    },
  };
}

export function saveGame() {
  if (!G.running || G.over || G.simulating) return false;
  try {
    localStorage.setItem(keyOf(G.saveSlot || 1), JSON.stringify(snapshot()));
    return true;
  } catch (e) {
    console.warn("Speichern fehlgeschlagen", e);
    return false;
  }
}

/** Spielstand auf die frisch aufgebaute Welt anwenden (vor dem Start) */
export function loadGame(slot, before) {
  const d = read(slot);
  if (!d || d.v !== VERSION) return false;
  before?.(); // z. B. Titel-Szene beenden, bevor der Stand angewendet wird
  G.saveSlot = slot;

  Object.assign(G, {
    time: d.g.time, day: d.g.day, nights: d.g.nights, clock: d.g.clock,
    evidence: d.g.evidence, evidenceLog: d.g.evidenceLog, crateReadyDay: d.g.crateReadyDay,
    readHut: d.g.readHut, stats: { ...G.stats, ...d.g.stats }, bearings: d.g.bearings,
    hutAmmoTaken: !!d.g.hutAmmo, marks: d.g.marks || [], markN: d.g.markN || 0,
  });
  if (G.hutAmmoTaken && G.world.hutAmmo) G.world.hutAmmo.visible = false;

  const pl = G.player, P = d.player;
  pl.pos.set(P.x, heightAt(P.x, P.z), P.z);
  Object.assign(pl, { yaw: P.yaw, pitch: P.pitch, health: P.health, stamina: P.stamina, battery: P.battery });

  const it = G.items, I = d.items;
  Object.assign(it.counts, I.counts);
  Object.assign(it, { pelts: I.pelts, mag: I.mag, reserve: I.reserve, camNum: I.camNum, creaturePhotos: I.creaturePhotos });
  it.sel = I.sel ?? 0;
  it.updateModelVisibility();

  for (const o of d.placed) it.spawnPlaced(o.type, new THREE.Vector3(o.x, groundAt(o.x, o.z), o.z), o.yaw, o);

  const cr = G.creature;
  if (d.creature) {
    const C = d.creature;
    cr.pos.set(C.x, heightAt(C.x, C.z), C.z);
    Object.assign(cr, { heading: C.heading, hp: C.hp, phase: C.phase, anger: C.anger, lastAte: C.lastAte, lastHunt: C.lastHunt, wound: C.wound || 0 });
    cr.setState("roam");
  }

  // gleiche Welt wie beim Speichern (Spuren-Verteilung), Schwierigkeit
  G.applySeed(d.g.seed ?? 777); // gleiche Welt: Höhle, Spuren, Albrechts Strecke
  if (G.story) {
    if (d.story) {
      for (const i of d.story.found) { G.story.found.add(i); const m = G.story.markers.find((k) => k.i === i); if (m) m.m.userData.page.visible = false; }
      G.story.campFound = !!d.story.camp; G.story.remainsFound = !!d.story.remains;
    }
  }
  G.setDifficulty?.(d.g.diff ?? "jaeger", false);
  if (d.weather && G.weather) { G.weather.kind = d.weather.kind; G.weather.next = d.weather.next; }
  if (d.hunt && G.hunt) { G.hunt.sampled = new Set(d.hunt.sampled || []); if (d.hunt.nestBurned) G.hunt.burnNest(true); }
  const cl = G.clues, CL = d.clues;
  CL.fixed.forEach(([disc, doc, hair], i) => {
    const c = cl.list[i];
    if (!c) return;
    c.discovered = !!disc; c.documented = !!doc; if (hair) c.hair = true;
  });
  for (const e of CL.extra) {
    const c = cl.addCarcass(e.x, e.z, e.fresh);
    c.discovered = e.discovered; c.documented = e.documented;
  }
  cl.tracks = new Map(CL.tracks);
  cl.nextTrack = CL.nextTrack;
  cl.restorePrints(CL.prints);

  const pr = G.progress, PR = d.progress;
  Object.assign(pr, {
    reported: PR.reported, claimed: new Set(PR.claimed), delivered: new Set(PR.delivered),
    pending: PR.pending ? { at: PR.pending.at, goods: goodsFromSave(PR.pending.goods) } : null,
    crate: goodsFromSave(PR.crate),
    nightVision: PR.nightVision, bigCaliber: PR.bigCaliber, heavyTrap: PR.heavyTrap, extractReady: PR.extractReady,
    camsPlaced: PR.camsPlaced, meatPlaced: PR.meatPlaced, camCreature: PR.camCreature, nvHint: PR.nvHint,
  });
  if (PR.heliAt !== null && PR.heliAt !== undefined) pr.requestExtraction(Math.max(PR.heliAt, G.time + 0.1));

  const cp = G.camp, CP = d.camp;
  Object.assign(cp, { fuel: CP.fuel, wood: CP.wood, pile: CP.pile, pileDay: CP.pileDay, gas: CP.gas, cans: CP.cans, genOn: CP.genOn, cableCut: !!CP.cableCut, raidNews: CP.raidNews || [] });
  cp.logDay = new Map(CP.logDay);
  G.runlog?.fromJSON(d.runlog);
  G.events?.fromJSON(d.events);
  return true;
}

/** Autosave: alle 2 Minuten, bei jedem neuen Tag und beim Verlassen der Seite */
export class AutoSave {
  constructor() {
    this.t = AUTOSAVE_EVERY;
    this.day = G.day;
    this.el = document.createElement("div");
    this.el.id = "saveIcon";
    this.el.textContent = L("Gespeichert", "Saved");
    document.getElementById("hud").appendChild(this.el);
    addEventListener("pagehide", () => saveGame());
    addEventListener("visibilitychange", () => { if (document.hidden) saveGame(); });
  }
  update(dt) {
    this.t -= dt;
    if (this.t <= 0 || G.day !== this.day) {
      this.t = AUTOSAVE_EVERY;
      this.day = G.day;
      if (saveGame()) {
        this.el.classList.add("show");
        clearTimeout(this.hideT);
        this.hideT = setTimeout(() => this.el.classList.remove("show"), 1800);
      }
    }
  }
}
