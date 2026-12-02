// Menüs: Startbildschirm (Speicherplätze, Schwierigkeit), Pause, Einstellungen (Lautstärke, Grafik, Steuerung)
import { CFG, G, DIFFS, SETTINGS, saveSettings } from "./state.js";
import { QUALITY } from "./render/post.js";
import { Input } from "./input.js";
import { saveInfo, loadGame, deleteSave, saveGame } from "./save.js";
import { fmtTime } from "./util.js";

const $ = (id) => document.getElementById(id);

/** Spiel starten (nach Neues Spiel / Fortsetzen) */
function beginPlay() {
  G.audio.start();
  Input.lock();
  $("start").classList.add("hidden");
  $("hud").classList.remove("hidden");
  G.running = true;
}

/** Neues Spiel auf Speicherplatz slot */
function newGame(slot, diff) {
  G.title?.stop(); // vor applySeed: gibt Spieler/Kreatur zurück
  G.time = CFG.START_TIME;
  G.saveSlot = slot;
  G.runlog.reset();
  G.events.reset();
  deleteSave(slot);
  // neue Welt: Höhle, Spuren, Kadaver, Kratzbäume jedes Mal anders verteilt
  G.applySeed(1 + Math.floor(Math.random() * 2 ** 30), true);
  G.setDifficulty(diff);
  beginPlay();
  setTimeout(() => saveGame(), 1500); // Platz sofort belegen
  setTimeout(() => G.hud.note("Tag 1, Mittag. Nutze das Tageslicht, um dich umzusehen – gegen halb acht wird es dunkel.", 8), 600);
  setTimeout(() => G.hud.note("An der Kiste im Camp [E] gibt es Nachschub. Die Straße führt zur Försterhütte.", 8), 3500);
  setTimeout(() => G.hud.note("Untersuche Spuren [E] und fotografiere sie [2] – das sind deine Beweise.", 8), 7000);
}

/** Fortsetzen von Speicherplatz slot; false = Spielstand unlesbar */
function continueGame(slot) {
  if (!loadGame(slot, () => G.title?.stop())) return false;
  G.autosave.day = G.day;
  beginPlay();
  setTimeout(() => G.hud.note(`Spielstand ${slot}: Tag ${G.day}, ${fmtTime(G.time)}. Weiter geht's.`, 6), 600);
  return true;
}

/** Startmenü: 4 Speicherplätze – Fortsetzen / Löschen bzw. Neues Spiel */
function buildSlots(diffSel) {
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
      btn("Fortsetzen", "slot-go", () => { if (!continueGame(slot)) buildSlots(diffSel); });
      const del = btn("Löschen", "slot-del", () => {
        if (!del.dataset.sure) { // Sicherheitsabfrage
          del.dataset.sure = "1";
          del.textContent = "Wirklich?";
          setTimeout(() => { if (del.isConnected) { delete del.dataset.sure; del.textContent = "Löschen"; } }, 3000);
          return;
        }
        deleteSave(slot);
        buildSlots(diffSel);
      });
    } else btn("Neues Spiel", "slot-go", () => newGame(slot, diffSel.value));
  }
}

// ---------- Einstellungen (Start- und Pausebildschirm, jeweils ein .volume-Kasten) ----------
const VOL = [["master", "Gesamt"], ["amb", "Ambiente"], ["sfx", "Effekte"]];

function buildSettings(box, volInputs, { applyQuality, getQuality }) {
  const el = (tag, props) => Object.assign(document.createElement(tag), props);
  for (const [key, name] of VOL) {
    const input = el("input", { type: "range", min: 0, max: 100, value: Math.round(G.audio.vol[key] * 100) });
    const out = el("output", { textContent: input.value + "%" });
    input.addEventListener("input", () => {
      G.audio.setVolume(key, input.value / 100);
      for (const [i, o] of volInputs[key]) { i.value = input.value; o.textContent = input.value + "%"; }
    });
    volInputs[key].push([input, out]);
    box.append(el("label", { textContent: name }), input, out);
  }
  const qs = el("select", { className: "qsel" });
  for (const n of Object.keys(QUALITY)) qs.append(el("option", { value: n, textContent: n[0].toUpperCase() + n.slice(1) }));
  qs.value = getQuality();
  qs.addEventListener("change", () => applyQuality(qs.value));
  box.append(el("label", { textContent: "Grafik" }), qs, el("span"));

  // Steuerung: Mausempfindlichkeit, Sichtfeld, Y umkehren; Regler beider Menüs bleiben gleich
  const slider = (name, min, max, step, get, set, fmt) => {
    const i = el("input", { type: "range", min, max, step, value: get(), className: "set-" + name });
    const o = el("output", { textContent: fmt(get()) });
    i.addEventListener("input", () => {
      set(+i.value);
      saveSettings();
      document.querySelectorAll(".set-" + name).forEach((x) => { x.value = i.value; x.nextSibling.textContent = fmt(+i.value); });
    });
    box.append(el("label", { textContent: name }), i, o);
  };
  slider("Maus", 0.2, 2.5, 0.05, () => SETTINGS.sens, (v) => (SETTINGS.sens = v), (v) => Math.round(v * 100) + "%");
  slider("Sichtfeld", 60, 95, 1, () => SETTINGS.fov, (v) => (SETTINGS.fov = v), (v) => v + "°");
  const check = (name, cls, get, set) => {
    const c = el("input", { type: "checkbox", className: cls, checked: get() });
    c.addEventListener("change", () => { set(c.checked); document.querySelectorAll("." + cls).forEach((x) => (x.checked = c.checked)); });
    box.append(el("label", { textContent: name }), c, el("span"));
  };
  const setting = (key) => (v) => { SETTINGS[key] = v; saveSettings(); };
  check("Maus Y umkehren", "set-invert", () => SETTINGS.invertY, setting("invertY"));
  check("Untertitel (Geräusche)", "set-captions", () => SETTINGS.captions, setting("captions"));
  // Entwicklermodus: Kreatur + Tiere durch Wände und auf der Karte, KI-Infokasten, Test-Knöpfe
  check("Entwicklermodus (F9)", "devToggle", () => G.routes.on, (v) => G.routes.toggle(v));
  if (box.closest("#pause")) {
    const dev = el("div", { className: "devTools" + (G.routes.on ? "" : " hidden") });
    const acts = [["h1", "+1 h"], ["h6", "+6 h"], ["night", "Nacht"], ["weather", "Wetter ›"], ["summon", "Kreatur herholen"], ["phase", "Wut +1"], ["heal", "Heilen"], ["evidence", "+5 Beweise"]];
    for (const [a, t] of acts) {
      const b = el("button", { textContent: t });
      b.addEventListener("click", () => G.routes.action(a));
      dev.append(b);
    }
    box.append(dev);
  }
}

/** Alle Menüs verdrahten. opts: { applyQuality(name), getQuality() } */
export function initMenus(opts) {
  // Titel Buchstabe für Buchstabe einblenden (CSS-Verzögerung je Buchstabe)
  const logo = document.querySelector("#start .logo");
  if (logo) logo.innerHTML = [...logo.textContent].map((ch, i) => `<span style="--i:${i}">${ch}</span>`).join("");
  const diffSel = $("diffSel");
  diffSel.value = localStorage.getItem("schattentann.diff") || "jaeger";
  const showDiff = () => ($("diffDesc").textContent = DIFFS[diffSel.value]?.desc || "");
  diffSel.addEventListener("change", () => { localStorage.setItem("schattentann.diff", diffSel.value); showDiff(); });
  showDiff();
  buildSlots(diffSel);

  const volInputs = { master: [], amb: [], sfx: [] };
  for (const box of document.querySelectorAll(".volume")) buildSettings(box, volInputs, opts);

  $("pause").addEventListener("click", (e) => {
    if (e.target.closest(".volume") || e.target.closest(".pause-btns")) return; // Regler/Knöpfe bedienen, ohne fortzusetzen
    Input.lock();
  });
  $("restart").addEventListener("click", () => location.reload());
  $("copyLog").addEventListener("click", (e) => {
    navigator.clipboard?.writeText(G.runlog.text()).then(() => (e.target.textContent = "Kopiert"), () => (e.target.textContent = "Nicht möglich"));
  });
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

  // für Tests (selftest.js / Konsole): dieselben Abläufe wie die Knöpfe
  G.menu = { newGame: (slot, diff = diffSel.value) => newGame(slot, diff), continueGame, rebuild: () => buildSlots(diffSel) };
}
