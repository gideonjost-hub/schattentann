// Balancing-Simulation: Bots spielen im Zeitraffer gegen die echten Systeme (Kreatur, Wildtiere, Camp, Fortschritt).
// Aufruf in der Konsole: await G.sim({ strategy: "sammler" | "jaeger" | "zoegerlich", days: 4 })
// Ergebnis: Meilensteine (Spielzeit bis 5/12/20/30/35 gemeldete Punkte), Feuer, Schaden, Tod, Abholung, Kills.
// Ohne Rendern und ohne Ton. Danach die Seite neu laden.
import * as THREE from "three";
import { CFG, G, nightFactor } from "./state.js";
import { heightAt, waterDepth } from "./terrain.js";
import { fmtTime } from "./util.js";

const STRATS = {
  // erkundet tagsüber alles, nachts im Camp, schießt nur zur Verteidigung
  sammler: { speed: 3.2, radius: 1e9, hunt: false, traps: false, reportEvery: 0, aim: 0.35 },
  // wie Sammler + Fallen/Köder nachts, jagt Rehe für Fleisch, erledigt gefangene Kreatur
  jaeger: { speed: 3.2, radius: 1e9, hunt: true, traps: true, reportEvery: 0, aim: 0.3 },
  // vorsichtiger Gelegenheitsspieler: langsamer, nur bis 220 m ums Camp, meldet nur abends
  zoegerlich: { speed: 2.4, radius: 220, hunt: false, traps: false, reportEvery: 0, aim: 0.5, lateStart: 2, blind: true },
  // wie Sammler, kennt aber keine Spurenorte: erkundet und findet nur, was er aus der Nähe sieht
  entdecker: { speed: 3.2, radius: 1e9, hunt: false, traps: false, reportEvery: 0, aim: 0.4, blind: true },
};
const SEE_CLUE = 40, SEE_PRINT = 18, CELL = 50;

const dist2 = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);
const gauss = () => (Math.random() + Math.random() + Math.random() - 1.5) / 1.5;

export async function runSim(opts = {}) {
  const strategy = opts.strategy || "sammler";
  const S = STRATS[strategy];
  const days = opts.days ?? 4;
  const DT = opts.dt ?? 0.1;
  const p = G.player, it = G.items, cr = G.creature, camp = G.camp, pr = G.progress, cl = G.clues;
  const C = CFG.CAMP;
  const camPos = { x: C.x, z: C.z };

  // ---------- Ton, HUD, Ende abklemmen ----------
  await G.audio.ctx?.suspend();
  const proto = Object.getPrototypeOf(G.audio);
  for (const k of Object.getOwnPropertyNames(proto)) {
    const d = Object.getOwnPropertyDescriptor(proto, k);
    if (k !== "constructor" && typeof d.value === "function") G.audio[k] = () => {};
  }
  const log = [];
  G.hud.note = (t) => log.push(`[T${G.day} ${fmtTime(G.time)}] ${t}`);
  for (const k of ["hurt", "hitmarker", "flash", "setBinocular", "fadeOut", "showCamShot"]) if (G.hud[k]) G.hud[k] = (cb) => (typeof cb === "function" ? cb() : undefined);
  G.requestCapture = () => {};
  let ended = null;
  G.end = (win, kind = win ? "kill" : "death") => { if (!ended) ended = { win, kind, day: G.day, time: G.time }; G.over = true; };
  G.simulating = true;
  // jede Runde eine neue Welt (wie im echten Spiel) und der gewünschte Schwierigkeitsgrad
  G.seed = opts.seed ?? 1 + Math.floor(Math.random() * 2 ** 30);
  G.clues.reset(G.seed);
  G.story?.reset(G.seed);
  G.setDifficulty?.(opts.diff || "jaeger");
  G.running = true;
  G.paused = false;
  document.getElementById("start")?.classList.add("hidden");

  // ---------- Messwerte ----------
  const M = {
    strategy, diff: opts.diff || "jaeger", milestones: {}, evidenceAt: {}, fireOut: 0, fireOutNightH: 0, woodPile: 0, woodLogs: 0,
    hits: 0, dmg: 0, minHealth: 100, shots: 0, deliveries: 0, wolvesKilled: 0, deerKilled: 0, meat: 0,
    creatureHits: 0, trapped: 0, extraction: null, end: null, evidenceBySource: {},
  };
  const origAdd = G.addEvidence;
  G.addEvidence = (text, pts) => {
    origAdd(text, pts);
    const src = text.split(/[:(–-]/)[0].trim().slice(0, 28);
    M.evidenceBySource[src] = (M.evidenceBySource[src] || 0) + pts;
  };
  const origDamage = p.damage.bind(p);
  p.damage = (a, from) => { M.hits++; M.dmg += a; origDamage(a, from); M.minHealth = Math.min(M.minHealth, p.health); };
  const origTrapped = cr.trapped.bind(cr);
  cr.trapped = (t) => { M.trapped++; origTrapped(t); };
  const stamp = () => `T${G.day} ${fmtTime(G.time)} (${((G.time - CFG.START_TIME)).toFixed(1)} h)`;

  // ---------- Bot ----------
  const bot = { yaw: p.yaw, target: null, task: "idle", wait: 0, react: 0, lastReportDay: 0, trapsSet: -1, lookT: 0, notice: 0 };
  const eye = new THREE.Vector3(), dir = new THREE.Vector3();

  function syncCam(lookAt = null) {
    const cam = G.camera;
    cam.position.set(p.pos.x, p.pos.y + 1.65, p.pos.z);
    if (lookAt) cam.lookAt(lookAt);
    else cam.rotation.set(-0.05, bot.yaw, 0, "YXZ");
    cam.updateMatrixWorld(true);
    eye.copy(cam.position);
  }

  function walkTo(tx, tz, dt, speed = S.speed) {
    const dx = tx - p.pos.x, dz = tz - p.pos.z, d = Math.hypot(dx, dz);
    if (d < 0.5) return d;
    let h = Math.atan2(-dx, -dz);
    let step = Math.min(d, speed * dt);
    // See umgehen
    for (let k = 0; k < 8; k++) {
      const nx = p.pos.x - Math.sin(h) * step, nz = p.pos.z - Math.cos(h) * step;
      if (waterDepth(nx, nz) < 0.6) { p.pos.set(nx, heightAt(nx, nz), nz); break; }
      h += 0.5;
    }
    bot.yaw = h;
    return d - step;
  }

  /** Ziel anvisieren und Abzug (mit Zielfehler) */
  function shootAt(pt, dScale) {
    if (it.cool > 0 || it.reloading > 0) return;
    if (it.mag <= 0) { if (it.reserve > 0) it.reloading = 2.0; return; }
    const err = S.aim * Math.max(0.4, dScale / 20);
    const aimPt = pt.clone().add(new THREE.Vector3(gauss() * err, gauss() * err, gauss() * err));
    syncCam(aimPt);
    it.aiming = true;
    it.fire();
    M.shots++;
  }

  function reloadTick(dt) {
    if (it.reloading > 0) {
      it.reloading -= dt;
      if (it.reloading <= 0) { const n = Math.min(5 - it.mag, it.reserve); it.mag += n; it.reserve -= n; }
    }
    it.cool = Math.max(0, it.cool - dt);
  }

  function takePhotoAt(pt) {
    syncCam(pt);
    it.cool = 0;
    it.takePhoto();
  }

  // Wissen des "blinden" Bots: was er schon gesehen hat, wo er schon war
  const known = new Set(), visited = new Set();
  const cellKey = (x, z) => `${Math.floor(x / CELL)},${Math.floor(z / CELL)}`;
  function perceive() {
    visited.add(cellKey(p.pos.x, p.pos.z));
    for (const c of cl.list) if (!known.has(c) && dist2(c.pos, p.pos) < (c.type === "lair" ? 70 : SEE_CLUE)) known.add(c);
  }
  /** Erkundungsziel: nächste unbesuchte Zelle (Richtung leicht zufällig) */
  function exploreTarget() {
    let best = null, bs = 1e9;
    for (let k = 0; k < 40; k++) {
      const a = Math.random() * Math.PI * 2, r = 60 + Math.random() * 160;
      const x = p.pos.x + Math.sin(a) * r, z = p.pos.z + Math.cos(a) * r;
      if (Math.abs(x) > CFG.HALF - 30 || Math.abs(z) > CFG.HALF - 30) continue;
      if (dist2({ x, z }, camPos) > S.radius || heightAt(x, z) > 50 || waterDepth(x, z) > 0) continue;
      if (visited.has(cellKey(x, z))) continue;
      const hoursLeft = 18.8 - (G.time % 24);
      if ((r + dist2({ x, z }, camPos)) / S.speed / CFG.SECONDS_PER_HOUR > hoursLeft) continue;
      const s = r + dist2({ x, z }, camPos) * 0.3;
      if (s < bs) { bs = s; best = { pos: { x, y: heightAt(x, z), z }, kind: "explore" }; }
    }
    return best;
  }

  // nächstes Beweisziel: undokumentierte Spur / Kratzbaum ohne Haarprobe / Fußspur mit Gips
  function pickTarget() {
    let best = null, bd = 1e9;
    const consider = (pos, kind, ref, extraCost = 0) => {
      const dc = dist2(pos, camPos);
      if (dc > S.radius) return;
      if (heightAt(pos.x, pos.z) > 55) return;
      const d = dist2(pos, p.pos) + extraCost;
      // zum Abend hin nur Ziele, die man noch vor der Dunkelheit schafft
      const hoursLeft = 18.8 - (G.time % 24);
      const need = (dist2(pos, p.pos) + dc) / S.speed / CFG.SECONDS_PER_HOUR;
      if (need > hoursLeft) return;
      if (d < bd) { bd = d; best = { pos, kind, ref }; }
    };
    for (const c of cl.list) {
      if (S.blind && !known.has(c)) continue;
      if (!c.documented) consider(c.pos, "photo", c, c.type === "lair" ? 40 : 0);
      else if (c.type === "scratch" && !c.hair) consider(c.pos, "hair", c);
    }
    const seen = new Set();
    for (const pt of cl.prints) {
      if (!pt || seen.has(pt.trackId)) continue;
      const tr = cl.tracks.get(pt.trackId);
      if (!tr) continue;
      if (S.blind && dist2(pt, p.pos) > SEE_PRINT) continue;
      if (!tr.documented || (!tr.cast && (it.counts.plaster || 0) > 0)) { seen.add(pt.trackId); consider(pt, "print", pt, 25); }
    }
    return best;
  }

  function campChores() {
    // Bericht, Kiste, Holz, Generator
    if (pr.unreported() > 0 || (it.pelts || 0) > 0) pr.report();
    const beforeCrate = pr.crate.length;
    if (pr.crate.length || G.crateReadyDay <= G.day) { it.restock(); if (beforeCrate) M.deliveries++; }
    camp.refillPile();
    while (camp.wood < 4 && camp.pile > 0) { camp.takePile(); M.woodPile++; }
    if (camp.fuel < 70 && camp.wood > 0) camp.feedFire();
    if (camp.gas < 40 && camp.cans > 0) camp.useGen();
    if (!camp.genOn || camp.cableCut) camp.useGen();
  }

  function nearestLogWithWood() {
    let best = null, bd = 160;
    G.world.logs?.forEach((l, i) => {
      const t = camp.logDay.get(i);
      if (t && t.day === G.day && t.n >= 2) return;
      const d = dist2(l, camPos);
      if (d < bd) { bd = d; best = l; }
    });
    return best;
  }

  /** Holz von umgestürzten Stämmen holen, bis `want` Scheite getragen werden */
  function woodRun(dt, want) {
    if (camp.wood >= want) { bot.task = "idle"; bot.target = null; return; }
    if (!bot.target) {
      bot.target = nearestLogWithWood();
      if (!bot.target) { bot.task = "idle"; return; }
    }
    if (walkTo(bot.target.x, bot.target.z, dt) < 2.5) {
      const ia = camp.interactables();
      if (ia.length) { ia[0].use(); M.woodLogs++; } else bot.target = null; // Stamm leer: nächster
    }
  }

  // ---------- ein Bot-Schritt ----------
  function botUpdate(dt) {
    const t = G.time % 24;
    const night = nightFactor();
    const atCamp = dist2(p.pos, camPos) < 12;
    reloadTick(dt);
    if (S.blind) perceive();
    if (bot.wait > 0) { bot.wait -= dt; }

    // Bedrohungen: Kreatur sehen / Angriff
    const cd = cr.alive ? dist2(cr.pos, p.pos) : 1e9;
    if (cr.alive && cd < 80) {
      syncCam();
      const chest = cr.world(cr.chestMarker);
      dir.subVectors(chest, eye).normalize();
      const vis = cr.visibilityFrom(eye, dir, 60, false);
      const threatening = ["charge", "throw", "freeze", "trapped"].includes(cr.state) || cd < 25;
      if (vis.visible && (threatening || S.hunt)) {
        bot.react += dt;
        if (bot.react > 0.6) {
          // erst ein Foto (wenn noch Punkte drin sind und es nicht angreift), sonst schießen
          if (cr.state !== "charge" && it.creaturePhotos < 3 && G.clock - it.lastCreaturePhoto > 25 && cd < 60) takePhotoAt(chest);
          else if (cd < 45 && (threatening || cr.state === "trapped")) { const hp0 = cr.hp; shootAt(chest, cd); if (cr.hp < hp0) M.creatureHits++; }
        }
      } else bot.react = 0;
    }
    // Wölfe in der Nähe abwehren
    for (const a of G.wildlife.animals) {
      if (!a.alive || a.kind !== "wolf") continue;
      const d = dist2(a.pos, p.pos);
      if (d < 14 && ["lunge", "circle", "approach"].includes(a.state)) {
        shootAt(a.pos.clone().setY(a.pos.y + 0.7), d);
        if (!a.alive) M.wolvesKilled++;
        break;
      }
    }

    // ---------- Abholung ----------
    if (pr.extractReady && !pr.heli && atCamp) { pr.requestExtraction(); M.extraction = { requested: stamp() }; }
    if (pr.heli && pr.heli.state !== "waiting") {
      const lz = pr.heli.lz;
      walkTo(lz.x, lz.z, dt, 4);
      return;
    }

    // ---------- Nacht / Abend: im Camp ----------
    const evening = t >= 18.8 || t < 6.2;
    if (evening) {
      // Jäger: in der Dämmerung Falle + Köder vor dem Camp
      if (S.traps && bot.trapsSet !== G.day && t >= 18.8 && t < 20.5) {
        const spot = { x: C.x + 45, z: C.z - 20 };
        if (walkTo(spot.x, spot.z, dt) < 1) {
          bot.yaw = Math.atan2(-(C.x - spot.x), -(C.z - spot.z)) + Math.PI; // vom Camp weg legen
          for (const type of ["trap", "bait"]) {
            const have = type === "bait" ? it.counts.meat + it.counts.bait : it.counts.trap;
            if (have > 0 && !G.placed.some((o) => o.type === type && dist2(o.pos, spot) < 8 && (type === "trap" ? o.armed : !o.eaten))) {
              p.yaw = bot.yaw;
              if (type === "trap") p.yaw += 0.0; else p.yaw += 0.35; // Köder knapp neben der Falle
              it.cool = 0;
              it.place(type);
            }
          }
          bot.trapsSet = G.day;
        }
        return;
      }
      // gefangene Kreatur: hingehen und erledigen
      if (S.hunt && cr.alive && cr.state === "trapped" && cd < 150) {
        if (cd > 20) walkTo(cr.pos.x, cr.pos.z, dt, 4.5);
        return;
      }
      if (bot.task === "log") { woodRun(dt, 2); return; }
      if (!atCamp) { walkTo(camPos.x + 3, camPos.z + 3, dt, S.speed * 1.3); return; }
      campChores();
      // Holz alle? Dann zum nächsten Stamm (nachts, riskant)
      if (camp.wood === 0 && camp.pile === 0 && camp.fuel < 30 && nearestLogWithWood()) { bot.task = "log"; bot.target = null; M.nightWoodRuns = (M.nightWoodRuns || 0) + 1; }
      // umsehen
      bot.lookT -= dt;
      if (bot.lookT <= 0) { bot.lookT = 3 + Math.random() * 6; bot.yaw += (Math.random() - 0.5) * 2.5; }
      return;
    }

    // ---------- Tag ----------
    if (S.lateStart && G.day === 1 && t < 12 + S.lateStart) { if (!atCamp) walkTo(camPos.x, camPos.z, dt); return; }
    // vor der Dämmerung Feuerholz für die Nacht mitbringen
    if (t >= 17.2 && camp.wood < 4 && bot.task !== "evidence") { bot.task = "log"; }
    if (bot.task === "log") { woodRun(dt, 4); if (bot.task === "log") return; }
    if (atCamp && (G.crateReadyDay <= G.day || pr.crate.length || pr.unreported() >= 5)) campChores();
    // tagsüber Bericht, wenn viel ungemeldet und Camp in der Nähe
    if (!atCamp && pr.unreported() >= 8 && dist2(p.pos, camPos) < 120) { walkTo(camPos.x, camPos.z, dt); return; }
    // Jäger: Reh für Fleisch
    if (S.hunt && it.counts.meat === 0 && t < 17) {
      if (bot.corpse && !bot.corpse.butchered) {
        if (walkTo(bot.corpse.pos.x, bot.corpse.pos.z, dt) < 2) {
          const ia = G.wildlife.interactables();
          if (ia.length) { const m0 = it.counts.meat; ia[0].use(); M.meat += it.counts.meat - m0; }
          bot.corpse = null;
        }
        return;
      }
      const deer = G.wildlife.animals.find((a) => a.alive && a.kind === "deer" && dist2(a.pos, p.pos) < 60);
      if (deer) {
        syncCam();
        shootAt(deer.pos.clone().setY(deer.pos.y + 0.9), dist2(deer.pos, p.pos));
        if (!deer.alive) { M.deerKilled++; bot.corpse = deer; }
      }
    }
    // Wolfsfell mitnehmen
    if (G.wildlife.animals.some((a) => !a.alive && a.kind === "wolf" && !a.butchered && dist2(a.pos, p.pos) < 40)) {
      const w = G.wildlife.animals.find((a) => !a.alive && a.kind === "wolf" && !a.butchered && dist2(a.pos, p.pos) < 40);
      if (walkTo(w.pos.x, w.pos.z, dt) < 2) G.wildlife.interactables?.()[0]?.use();
      return;
    }

    // Erkunden: sobald etwas Neues in Sicht ist, umplanen
    if (bot.target?.kind === "explore" && known.size !== bot.knownN) bot.target = null;
    if (!bot.target || bot.task !== "evidence") {
      bot.knownN = known.size;
      const tg = pickTarget() || (S.blind ? exploreTarget() : null);
      if (!tg) { if (!atCamp) walkTo(camPos.x, camPos.z, dt); return; }
      bot.target = tg;
      bot.task = "evidence";
    }
    const tg = bot.target;
    const stopAt = tg.kind === "photo" ? (tg.ref.type === "lair" ? 14 : 7) : tg.kind === "explore" ? 4 : 1.6;
    const d = walkTo(tg.pos.x, tg.pos.z, dt);
    if (d < stopAt) {
      if (tg.kind === "explore") {
        // nichts zu tun – nächstes Ziel
      } else if (tg.kind === "photo") {
        takePhotoAt(new THREE.Vector3(tg.pos.x, tg.pos.y, tg.pos.z));
        if (!tg.ref.documented) { tg.ref.simTries = (tg.ref.simTries || 0) + 1; if (tg.ref.simTries > 2) { tg.ref.documented = true; M.photoFails = (M.photoFails || 0) + 1; } /* nicht fotografierbar: überspringen */ }
        if (tg.ref.type === "scratch" && !tg.ref.hair) { tg.kind = "hair"; return; }
      } else if (tg.kind === "hair") {
        cl.inspect(tg.ref);
      } else if (tg.kind === "print") {
        const tr = cl.tracks.get(tg.ref.trackId);
        if (tr && !tr.documented) {
          // aus 4 m Abstand fotografieren
          p.pos.x += 3; p.pos.y = heightAt(p.pos.x, p.pos.z);
          takePhotoAt(new THREE.Vector3(tg.ref.x, tg.ref.y, tg.ref.z));
          p.pos.x -= 3; p.pos.y = heightAt(p.pos.x, p.pos.z);
          if (!tr.documented) tr.documented = true; // nicht gelungen: Bot gibt diese Spur auf
        }
        if (tr && !tr.cast && (it.counts.plaster || 0) > 0) cl.inspectPrint(tg.ref, true);
      }
      bot.target = null;
      bot.task = "idle";
    }
  }

  // ---------- Simulationsschleife ----------
  let wasLit = camp.fuel > 0;
  let lastRep = 0, lastEv = 0;
  const tEnd = CFG.START_TIME + (days - 1) * 24 + (30 - CFG.START_TIME); // bis Tag {days}, 6 Uhr des Folgetags
  let skyT = 0;
  const t0 = performance.now();
  while (!ended && G.time < tEnd) {
    for (let i = 0; i < 400 && !ended && G.time < tEnd; i++) {
      const dt = DT;
      G.clock += dt;
      const prevT = G.time;
      G.time += dt / CFG.SECONDS_PER_HOUR;
      if (prevT % 24 < 21 && G.time % 24 >= 21) G.nights++;
      if (prevT % 24 < 6 && G.time % 24 >= 6) G.day++;
      skyT -= dt;
      if (skyT <= 0) { skyT = 2; G.sky.update(G.time, G.camera.position, heightAt(p.pos.x, p.pos.z)); }

      botUpdate(dt);
      p.inCamp = dist2(p.pos, camPos) < CFG.CAMP_SAFE_R;
      p.flashOn = nightFactor() > 0.5 && !p.inCamp;
      if (G.clock - p.lastHurt > 12 && p.health < 100) p.health = Math.min(100, p.health + dt * 1.5);
      syncCam();
      it.updatePlaced(dt);
      it.updateFlares(dt);
      cr.update(dt);
      G.wildlife.update(dt);
      pr.update(dt);
      camp.update(dt);
      cl.update(dt);
      G.weather?.tick(dt);
      G.hunt?.update(dt, G.clock);

      // Messung
      if (wasLit && camp.fuel <= 0) M.fireOut++;
      wasLit = camp.fuel > 0;
      if (camp.fuel <= 0 && nightFactor() > 0.5) M.fireOutNightH += dt / CFG.SECONDS_PER_HOUR;
      for (const m of [5, 12, 20, 30, 35]) {
        if (pr.reported >= m && lastRep < m) M.milestones[m] = stamp();
        if (G.evidence >= m && lastEv < m) M.evidenceAt[m] = stamp();
      }
      lastRep = pr.reported; lastEv = G.evidence;
      if (!cr.alive && !ended) ended = { win: true, kind: "kill", day: G.day, time: G.time };
      if (pr.heli?.state === "landed" && M.extraction && !M.extraction.landed) M.extraction.landed = stamp();
    }
    await new Promise((r) => setTimeout(r, 0));
  }
  if (ended) M.end = { ...ended, at: stamp() };
  if (!M.end) M.end = { win: false, kind: "zeit", at: stamp() };
  Object.assign(M, {
    finalDay: G.day, evidence: G.evidence, reported: pr.reported, health: Math.round(p.health), creatureHp: Math.round(cr.hp),
    creaturePhase: cr.phase, nights: G.nights, realSeconds: Math.round((performance.now() - t0) / 1000),
    ammo: it.mag + it.reserve, log: log.filter((l) => /Lagerfeuer|erloschen|Lieferung|Phase|jagt|mutiger|beobachtet|Abholung|Hubschrauber|flieht/.test(l)).slice(-30),
  });
  M.creatureHp = Math.max(0, M.creatureHp);
  localStorage.setItem(`schattentann.sim.${strategy}.${Date.now()}`, JSON.stringify(M));
  window.SIM_RESULT = M;
  return M;
}
