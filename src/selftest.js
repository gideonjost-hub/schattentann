// Automatische Prüfungen: `await G.selftest()` im Startmenü (Konsole). Prüft Dinge, die bisher nur von Hand
// getestet wurden: Welten aus vielen Startwerten (nichts im Wasser, nichts außerhalb der Karte), Spielstand
// speichern → laden → speichern ergibt denselben Stand, Menü-Abläufe, Schwierigkeitsgrade, Untertitel-Anbindung.
// Verändert den Zustand der Seite → danach neu laden (wie bei G.sim).
import { CFG, G, DIFFS } from "./state.js";
import { inLake, slopeAt } from "./terrain.js";
import { saveGame, loadGame, deleteSave, saveInfo } from "./save.js";
import { LABELS } from "./captions.js";

const TEST_SLOT = 99; // eigener Platz, taucht im Startmenü nicht auf

/** opts: { worlds = 120 } – Anzahl geprüfter Startwerte */
export async function runSelftest({ worlds = 120 } = {}) {
  if (G.running) return console.warn("Bitte im Startmenü aufrufen (vor dem Spielstart)."), null;
  const results = [];
  const fail = [];
  const check = (name, ok, detail = "") => {
    results.push({ Prüfung: name, Ergebnis: ok ? "ok" : "FEHLER", Detail: detail });
    if (!ok) fail.push(name + (detail ? ": " + detail : ""));
  };
  const t0 = performance.now();

  // ---------- 1. Welten ----------
  const onMap = (x, z) => Math.abs(x) < CFG.HALF - 15 && Math.abs(z) < CFG.HALF - 15;
  const dry = (x, z) => !inLake(x, z, 0.3); // Wasser gibt es nur im See (Täler liegen teils tiefer als der Wasserspiegel)
  const bad = { page: [], clue: [], lair: [], nan: [] };
  const lairsSeen = new Set();
  for (let k = 0; k < worlds; k++) {
    const seed = k === 0 ? 777 : 1 + ((k * 104729) % 2 ** 30);
    G.applySeed(seed);
    lairsSeen.add(CFG.LAIR.index);
    const L = CFG.LAIR;
    if (!dry(L.x, L.z) || slopeAt(L.x, L.z) > 0.6) bad.lair.push(seed);
    for (let i = 0; i < 7; i++) {
      const p = G.story.pagePos(i);
      if (!Number.isFinite(p.x + p.y + p.z)) bad.nan.push(`${seed}/Seite ${i + 1}`);
      else if (!dry(p.x, p.z) || !onMap(p.x, p.z)) bad.page.push(`${seed}/Seite ${i + 1}`);
    }
    for (const c of G.clues.list) {
      if (!c.pos) continue;
      if (!Number.isFinite(c.pos.x + c.pos.z)) bad.nan.push(`${seed}/${c.type}`);
      else if (!dry(c.pos.x, c.pos.z) || !onMap(c.pos.x, c.pos.z)) bad.clue.push(`${seed}/${c.type}`);
    }
    if (Math.hypot(G.hunt.nestPos.x - L.x, G.hunt.nestPos.z - L.z) > 0.01) bad.lair.push(seed + "/Nest");
    if (k % 20 === 19) await new Promise((r) => setTimeout(r)); // Seite bleibt bedienbar
  }
  const few = (a) => a.slice(0, 4).join(", ") + (a.length > 4 ? ` … (${a.length})` : "");
  check(`Welten: alle 4 Höhlenplätze vorgekommen`, lairsSeen.size === CFG.LAIR_SPOTS.length, `${lairsSeen.size}/${CFG.LAIR_SPOTS.length}`);
  check(`Welten (${worlds}): Höhle + Nest trocken, flach, Nest dort`, !bad.lair.length, few(bad.lair));
  check(`Welten (${worlds}): Albrechts Seiten an Land, auf der Karte`, !bad.page.length, few(bad.page));
  check(`Welten (${worlds}): Spuren an Land, auf der Karte`, !bad.clue.length, few(bad.clue));
  check(`Welten (${worlds}): keine ungültigen Koordinaten`, !bad.nan.length, few(bad.nan));
  // gleicher Startwert = gleiche Welt (Spielstände hängen daran)
  G.applySeed(4242);
  const sig = () => JSON.stringify([CFG.LAIR.index, ...G.clues.list.map((c) => c.pos && [Math.round(c.pos.x), Math.round(c.pos.z)]), ...[0, 1, 2, 4, 5].map((i) => Math.round(G.story.pagePos(i).x))]);
  const s1 = sig();
  G.applySeed(99);
  G.applySeed(4242);
  check("Welten: gleicher Startwert → gleiche Welt", sig() === s1);

  // ---------- 2. Schwierigkeitsgrade ----------
  for (const key of Object.keys(DIFFS)) {
    G.setDifficulty(key);
    check(`Schwierigkeit ${DIFFS[key].name}: Leben gesetzt`, G.D === DIFFS[key] && G.creature.hp === G.creature.maxHp && G.creature.maxHp > 0, `${G.creature.maxHp} LP`);
  }
  G.setDifficulty("quatsch");
  check("Schwierigkeit: unbekannter Wert → Jäger", G.diff === "jaeger");

  // ---------- 3. Spielstand: speichern → laden → speichern ----------
  const read = () => { const d = JSON.parse(localStorage.getItem(`schattentann.save.${TEST_SLOT}`) || "null"); if (d) delete d.savedAt; return d; };
  G.applySeed(31337, true);
  G.setDifficulty("albtraum");
  Object.assign(G, { time: 54.25, day: 3, nights: 2, evidence: 17, marks: [{ x: 10, z: -20, n: 1 }], markN: 1 });
  G.story.found.add(0); G.story.found.add(2);
  G.camp.fuel = 0.37; G.camp.wood = 3; G.camp.cableCut = true;
  G.items.counts.flare = 2; G.items.reserve = 11;
  G.clues.list[0].discovered = true; G.clues.list[1].documented = true;
  G.weather.kind = "nebel";
  G.creature.phase = 2; G.creature.hp = 150;
  G.runlog.reset(); G.runlog.add("enc", "Test-Begegnung", { p: 12 }); G.runlog.sample(); G.runlog.st.dmg = 33;
  G.events.reset(); G.events.task = { kind: "kamera", x: 40, z: -60, day: 3, done: false }; G.events.taskDay = 3; G.events.nightDone = 2;
  G.saveSlot = TEST_SLOT;
  G.running = true; // saveGame speichert nur laufende Spiele
  saveGame();
  const a = read();
  // Zustand verfälschen, dann laden: alles muss zurückkommen
  Object.assign(G, { time: 12, day: 1, evidence: 0, marks: [] });
  G.applySeed(5);
  G.camp.fuel = 1;
  const okLoad = loadGame(TEST_SLOT);
  saveGame();
  const b = read();
  G.running = false;
  check("Spielstand: laden klappt", okLoad && !!a);
  const diffs = [];
  const cmp = (x, y, path) => {
    if (diffs.length > 5) return;
    if (typeof x === "number" && typeof y === "number") { if (Math.abs(x - y) > 0.02) diffs.push(`${path}: ${x} ≠ ${y}`); return; }
    if (x && y && typeof x === "object") { for (const k of new Set([...Object.keys(x), ...Object.keys(y)])) cmp(x[k], y[k], path + "." + k); return; }
    if (x !== y) diffs.push(`${path}: ${JSON.stringify(x)} ≠ ${JSON.stringify(y)}`);
  };
  // Kreatur: Zustand wird beim Laden auf "roam" gesetzt, Position ist gerundet – Rest muss gleich sein
  if (a && b) cmp(a, b, "stand");
  check("Spielstand: speichern → laden → speichern identisch", !!a && !!b && !diffs.length, diffs.join(" | "));
  check("Spielstand: Welt (Startwert) bleibt", G.seed === 31337 && G.diff === "albtraum");
  check("Spielstand: Protokoll + Auftrag kommen zurück", G.runlog.events[0]?.m === "Test-Begegnung" && G.runlog.st.dmg === 33 && G.events.task?.kind === "kamera" && G.events.nightDone === 2);
  check("Spielstand: Infozeile fürs Startmenü", saveInfo(TEST_SLOT)?.day === 3);
  deleteSave(TEST_SLOT);
  check("Spielstand: löschen", saveInfo(TEST_SLOT) === null);
  G.saveSlot = null;

  // ---------- 4. Menüs ----------
  check("Menü: 4 Speicherplätze im Startmenü", document.querySelectorAll("#slots .slot-row").length === 4);
  check("Menü: Einstellungen in Start + Pause", document.querySelectorAll(".volume .qsel").length === 2 && document.querySelectorAll(".set-captions").length === 2);
  check("Menü: Abläufe erreichbar (G.menu)", typeof G.menu?.newGame === "function" && typeof G.menu?.continueGame === "function");

  // ---------- 5. Aufträge (events.js) ----------
  const badTask = [];
  G.applySeed(2024, true);
  for (let i = 0; i < 30; i++) {
    G.events.newTask(["kadaver", "sichtung", "kamera"][i % 3]);
    const T = G.events.task;
    if (!T || !dry(T.x, T.z) || !onMap(T.x, T.z) || Math.hypot(T.x - CFG.CAMP.x, T.z - CFG.CAMP.z) < 140) badTask.push(T ? `${Math.round(T.x)},${Math.round(T.z)}` : "keiner");
  }
  check("Aufträge: 30 Orte an Land, auf der Karte, weg vom Camp", !badTask.length, few(badTask));
  G.events.reset();

  // ---------- 6. Untertitel ----------
  const missing = Object.keys(LABELS).filter((fn) => typeof G.audio[fn] !== "function");
  check("Untertitel: alle Geräusche gibt es im Ton-System", !missing.length, missing.join(", "));

  const ms = Math.round(performance.now() - t0);
  console.table(results);
  console.log(fail.length ? `✗ ${fail.length} Fehler in ${ms} ms` : `✓ alle ${results.length} Prüfungen ok (${ms} ms) – Seite danach neu laden`);
  return { ok: !fail.length, fail, results, ms };
}

