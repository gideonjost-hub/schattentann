// Spielprotokoll: zeichnet echte Runden auf (Begegnungen, Schaden, Beweise, Phasen, Feuer, Verlauf),
// wird mit dem Spielstand gespeichert und am Ende als Rückblick gezeigt.
// Konsole: G.runlog.events, G.runlog.summary(), G.runlog.runs() (die letzten 8 beendeten Runden).
import { G } from "./state.js";
import { fmtTime } from "./util.js";

const RUNS_KEY = "schattentann.runs";
const ENC = new Set(["stalk", "freeze", "charge", "raid", "sabotage"]);
const ENC_NAME = { stalk: "schleicht dir nach", freeze: "erstarrt im Licht", charge: "greift an", raid: "überfällt das Camp", sabotage: "macht sich am Camp zu schaffen" };
const MAX_EV = 400, MAX_SMP = 500, SAMPLE_EVERY = 15; // Sekunden Echtzeit

export class RunLog {
  constructor() {
    this.reset();
  }

  reset() {
    this.events = [];
    this.samples = [];
    this.st = { dmg: 0, hurtBy: {}, enc: 0, closest: 999, hits: 0, fireOut: 0, scares: 0 };
    this.sampleT = 0;
    this.lastPhase = 0;
    this.lastEnc = -99;
  }

  add(k, m, extra) {
    if (G.simulating) return;
    this.events.push({ d: G.day, t: +G.time.toFixed(3), k, m, ...extra });
    if (this.events.length > MAX_EV) this.events.splice(this.events.findIndex((e) => e.k === "note"), 1); // Hinweise zuerst opfern
  }

  /** Einmal nach dem Aufbau: hängt sich an die vorhandenen Funktionen (wie captions.js an den Ton) */
  install() {
    const wrap = (obj, name, after) => {
      const orig = obj[name].bind(obj);
      obj[name] = (...a) => { const before = after.pre?.(...a); const r = orig(...a); after.post?.(before, ...a); return r; };
    };
    wrap(G.hud, "note", { post: (_, t) => {
      if (typeof t !== "string" || t.startsWith("+")) return; // Beweise kommen getrennt
      if (/erloschen/.test(t)) { this.st.fireOut++; this.add("fire", t); } else this.add("note", t);
    } });
    wrap(G, "addEvidence", { post: (_, text, pts) => this.add("ev", text, { p: pts }) });
    wrap(G.player, "damage", {
      pre: () => G.player.health,
      post: (hp0, _a, from) => {
        const lost = Math.round(hp0 - G.player.health);
        if (lost <= 0) return;
        const cause = this.cause(from);
        this.st.dmg += lost;
        this.st.hurtBy[cause] = (this.st.hurtBy[cause] || 0) + lost;
        this.add("hurt", `−${lost} Gesundheit (${cause})`, { p: lost });
      },
    });
    const cr = G.creature;
    wrap(cr, "setState", { pre: () => cr.state, post: (prev, s) => {
      if (!ENC.has(s) || ENC.has(prev) || G.clock - this.lastEnc < 20) return;
      this.lastEnc = G.clock;
      const d = Math.round(cr.distanceToPlayer());
      this.st.enc++;
      this.st.closest = Math.min(this.st.closest, d);
      this.add("enc", `Es ${ENC_NAME[s]} (${d} m)`, { p: d });
    } });
    wrap(cr, "takeDamage", { pre: () => cr.hp, post: (hp0, _d, part) => {
      const lost = Math.round(hp0 - cr.hp);
      if (lost <= 0) return;
      this.st.hits++;
      this.add("hit", `Treffer: ${{ head: "Kopf", chest: "Brust", legs: "Beine" }[part] || part} (−${lost})`, { p: lost });
    } });
    wrap(G, "end", { pre: () => G.over, post: (over, win, kind = win ? "kill" : "death") => {
      if (over) return;
      this.add("end", { kill: "Der Hohle ist tot", escape: "Mit dem Hubschrauber entkommen", death: "Gestorben" }[kind] || kind);
      this.sample();
      this.archive(win, kind);
    } });
  }

  /** Wer hat zugeschlagen? (aus der Position des Angreifers) */
  cause(from) {
    const cr = G.creature;
    if (!from) return "Sturz/Falle";
    if (cr.alive && Math.hypot(from.x - cr.pos.x, from.z - cr.pos.z) < 5) return "Der Hohle";
    if (cr.state === "throw" || cr.rocks?.length) return "Steinwurf";
    return "Wildtier";
  }

  /** Jede Sekunde aus der Hauptschleife */
  update(dt) {
    if (G.simulating || G.over) return;
    const cr = G.creature;
    if (cr.phase !== this.lastPhase) {
      if (cr.phase > this.lastPhase) this.add("phase", `Die Kreatur erreicht Phase ${cr.phase}`);
      this.lastPhase = cr.phase;
    }
    if (cr.alive && ENC.has(cr.state)) this.st.closest = Math.min(this.st.closest, Math.round(cr.distanceToPlayer()));
    this.sampleT += dt;
    if (this.sampleT >= SAMPLE_EVERY) { this.sampleT = 0; this.sample(); }
  }

  sample() {
    const cr = G.creature;
    this.samples.push({ t: +G.time.toFixed(3), hp: Math.round(G.player.health), dist: cr.alive ? Math.min(400, Math.round(cr.distanceToPlayer())) : null, ev: G.evidence });
    if (this.samples.length > MAX_SMP) this.samples = this.samples.filter((_, i) => i % 2 === 0); // ausdünnen
  }

  summary() {
    return { day: G.day, nights: G.nights, evidence: G.evidence, diff: G.D?.name, seed: G.seed, ...this.st, closest: this.st.closest > 900 ? null : this.st.closest };
  }

  toJSON() {
    return { events: this.events, samples: this.samples, st: this.st, lastPhase: this.lastPhase };
  }

  fromJSON(d) {
    this.reset();
    if (!d) return;
    Object.assign(this, { events: d.events || [], samples: d.samples || [], lastPhase: d.lastPhase || 0 });
    Object.assign(this.st, d.st);
  }

  /** Beendete Runde in die Liste der letzten Runden */
  archive(win, kind) {
    try {
      const runs = this.runs();
      runs.unshift({ at: Date.now(), win, kind, summary: this.summary(), ...this.toJSON() });
      localStorage.setItem(RUNS_KEY, JSON.stringify(runs.slice(0, 8)));
    } catch { /* Speicher voll: Protokoll ist nicht spielentscheidend */ }
  }

  runs() {
    try { return JSON.parse(localStorage.getItem(RUNS_KEY)) || []; } catch { return []; }
  }

  // ---------------- Rückblick (Endbildschirm) ----------------
  /** Kacheln, Verlaufsdiagramm und die wichtigsten Momente in das Element el */
  renderReview(el) {
    const s = this.summary();
    const tile = (v, l) => `<div class="rv-tile"><b>${v}</b><span>${l}</span></div>`;
    const key = this.events.filter((e) => ["enc", "hit", "phase", "fire", "end", "scare", "task", "night"].includes(e.k) || (e.k === "hurt" && e.p >= 15) || (e.k === "ev" && e.p >= 5));
    const shown = key.length > 14 ? [...key.slice(0, 4), ...key.slice(-10)] : key; // Anfang + Ende
    const ICON = { enc: "◆", hit: "✦", phase: "▲", fire: "✕", end: "■", hurt: "●", ev: "+", scare: "◆", task: "✉", night: "☾" };
    el.innerHTML = `
      <div class="rv-tiles">
        ${tile(s.day, "Tage")}${tile(s.evidence, "Beweise")}${tile(s.enc, "Begegnungen")}
        ${tile(s.closest == null ? "–" : s.closest + " m", "am nächsten")}${tile(s.dmg, "Schaden")}${tile(s.hits, "Treffer am Hohlen")}${tile(s.fireOut, "Feuer aus")}
      </div>
      <canvas class="rv-chart" width="1320" height="300"></canvas>
      <div class="rv-legend"><i class="l-hp"></i>Gesundheit <i class="l-ev"></i>Beweise <i class="l-enc"></i>Begegnung <i class="l-hurt"></i>Verletzung <i class="l-night"></i>Nacht</div>
      <ol class="rv-list">${shown.map((e) => `<li class="k-${e.k}"><span>T${e.d} ${fmtTime(e.t)}</span>${ICON[e.k] || "·"} ${e.m}</li>`).join("")}</ol>`;
    this.drawChart(el.querySelector("canvas"));
  }

  drawChart(cv) {
    const g = cv.getContext("2d"), W = cv.width, H = cv.height, P = 18;
    const S = this.samples;
    if (S.length < 2) { g.fillStyle = "rgba(232,224,204,0.5)"; g.font = "26px Georgia"; g.fillText("Zu kurz für einen Verlauf.", P, H / 2); return; }
    const t0 = S[0].t, t1 = S[S.length - 1].t, span = Math.max(0.01, t1 - t0);
    const X = (t) => P + ((t - t0) / span) * (W - 2 * P), Y = (v) => H - P - v * (H - 2 * P);
    // Nächte als dunkle Bänder (20:00–6:30)
    g.fillStyle = "rgba(60,80,120,0.22)";
    for (let d = Math.floor(t0 / 24) * 24 - 24; d < t1; d += 24) {
      const a = Math.max(t0, d + 20), b = Math.min(t1, d + 30.5);
      if (b > a) g.fillRect(X(a), P, X(b) - X(a), H - 2 * P);
    }
    const line = (key, max, color, w) => {
      g.strokeStyle = color; g.lineWidth = w; g.beginPath();
      S.forEach((p, i) => (i ? g.lineTo : g.moveTo).call(g, X(p.t), Y(p[key] / max)));
      g.stroke();
    };
    line("ev", Math.max(10, ...S.map((p) => p.ev)), "rgba(232,224,204,0.55)", 3);
    line("hp", 100, "#c8584a", 4);
    // Ereignisse als Striche oben (Begegnung) bzw. unten (Verletzung)
    for (const e of this.events) {
      if (e.t < t0 || e.t > t1) continue;
      if (e.k === "enc" || e.k === "scare") { g.fillStyle = "#e0a040"; g.fillRect(X(e.t) - 2, P, 4, 26); }
      if (e.k === "hurt") { g.fillStyle = "#c8584a"; g.fillRect(X(e.t) - 2, H - P - 22, 4, 22); }
    }
  }

  /** Text für die Zwischenablage */
  text() {
    const s = this.summary();
    const head = `Schattentann – Protokoll (${s.diff ?? "?"}, Welt ${s.seed})\nTage ${s.day}, Nächte ${s.nights}, Beweise ${s.evidence}, Schaden ${s.dmg}, Begegnungen ${s.enc}, Treffer ${s.hits}, Feuer aus ${s.fireOut}×\n`;
    return head + this.events.map((e) => `T${e.d} ${fmtTime(e.t)}  ${e.k.padEnd(5)} ${e.m}`).join("\n");
  }
}
