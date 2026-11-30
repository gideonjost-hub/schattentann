// Fortschritt: Beweise per Funk melden -> Belohnungsstufen -> Lieferung an die Kiste.
// Dazu Nachtsichtgerät, Aufgabenliste (HUD + Tagebuch).
import * as THREE from "three";
import { G, CFG } from "./state.js";
import { Input } from "./input.js";
import { fmtTime } from "./util.js";
import { heightAt } from "./terrain.js";
import { makeHalo } from "./render/halo.js";

/** Belohnungsstufen nach GEMELDETEN Beweispunkten */
export const TIERS = [
  {
    at: 5, name: "Wildkamera-Paket", desc: "2 zusätzliche Wildkameras, 15 Patronen",
    give: () => { G.items.counts.trailcam += 2; G.items.reserve += 15; },
  },
  {
    at: 12, name: "Nachtsicht & Lockruf", desc: "Nachtsichtgerät [N] und 2 Lockruf-Lautsprecher [9]",
    give: (p) => { p.nightVision = true; G.items.counts.lure += 2; },
  },
  {
    at: 20, name: "Großkaliber & Fangeisen", desc: "Großkaliber-Munition (+70 % Schaden), schwere Fangeisen (halten 2,5× länger), +1 Falle",
    give: (p) => { p.bigCaliber = true; p.heavyTrap = true; G.items.counts.trap += 1; },
  },
  {
    at: 35, name: "Abholung", desc: "Hubschrauber fliegt dich bei Morgengrauen mit allen Beweisen aus – im Funkgerät [H] anfordern",
    give: (p) => { p.extractReady = true; }, instant: true,
  },
];

const DELIVERY_HOURS = 1.5; // Spielstunden bis die Lieferung an der Kiste steht

/** Abholung: nächstes Morgengrauen (5:30), mindestens 2 Spielstunden ab jetzt – die letzte Nacht muss man überstehen */
export function extractionTime() {
  const base = Math.floor(G.time / 24) * 24 + 5.5;
  let at = base;
  while (at < G.time + 2) at += 24;
  return at;
}

/** Felle gegen Munition */
export function peltGoods(n) {
  return { pelts: n, name: `${n} Wolfsfell(e)`, desc: `${n * 6} Patronen`, give: () => { G.items.reserve += n * 6; } };
}
/** Lieferung <-> speicherbare Kennungen */
export const goodsToSave = (list) => list.map((g) => (g.pelts ? { pelts: g.pelts } : { at: g.at }));
export const goodsFromSave = (list = []) => list.map((s) => (s.pelts ? peltGoods(s.pelts) : TIERS.find((t) => t.at === s.at))).filter(Boolean);

export class Progress {
  constructor() {
    this.reported = 0;
    this.claimed = new Set();
    this.delivered = new Set();
    this.pending = null; // { at, goods }
    this.crate = []; // abholbereite Lieferung
    this.nightVision = false;
    this.bigCaliber = false;
    this.heavyTrap = false;
    this.nvOn = false;
    this.camsPlaced = 0;
    this.meatPlaced = false;
    this.camCreature = false;
    this.radioMsg = "";
    this.hudT = 0;
    this.buildDom();
  }

  buildDom() {
    const radio = document.createElement("div");
    radio.id = "radioOverlay";
    radio.className = "overlay hidden";
    radio.innerHTML = '<div class="paper radio" id="radioText"></div><div class="hint">[R] Beweise melden · [E] schließen</div>';
    document.body.appendChild(radio);
    const obj = document.createElement("div");
    obj.id = "objective";
    document.getElementById("hud").appendChild(obj);
    this.objEl = obj;
  }

  // ---------------- Funkgerät ----------------
  unreported() { return Math.max(0, G.evidence - this.reported); }

  radioLabel() {
    const u = this.unreported(), pelts = G.items.pelts || 0;
    if (u > 0 || pelts > 0) return `Funkgerät: ${u > 0 ? `${u} neue Beweispunkte` : ""}${u > 0 && pelts ? " + " : ""}${pelts ? `${pelts} Fell(e)` : ""} melden`;
    return "Funkgerät (Försterei)";
  }

  openRadio() {
    this.radioMsg = "";
    G.hud.openOverlay("radio");
    this.renderRadio();
    G.audio.radioSquelch();
  }

  renderRadio() {
    const el = document.getElementById("radioText");
    if (!el) return;
    const next = TIERS.find((t) => !this.claimed.has(t.at));
    const rows = TIERS.map((t) => {
      const got = this.delivered.has(t.at);
      const state = got ? "✓ erhalten" : this.claimed.has(t.at) ? "unterwegs" : t.soon ? (this.reported >= t.at ? "kommt im nächsten Update" : "noch gesperrt") : this.reported >= t.at ? "unterwegs" : `ab ${t.at} Punkten`;
      return `<tr class="${got ? "got" : ""}"><td>${t.at}</td><td><b>${t.name}</b><br><span>${t.desc}</span></td><td>${state}</td></tr>`;
    }).join("");
    const pend = this.pending ? `<p class="deliv">Lieferung unterwegs – an der Kiste gegen ${fmtTime(this.pending.at)}.</p>` : "";
    const ready = this.crate.length ? `<p class="deliv">Eine Lieferung steht an der Ausrüstungskiste bereit!</p>` : "";
    el.innerHTML = `
      <h2>Funkgerät – Försterei Talbach</h2>
      <p>Gemeldet: <b>${this.reported}</b> Punkte · Neu: <b>${this.unreported()}</b> · Wolfsfelle: <b>${G.items.pelts || 0}</b></p>
      ${next ? `<p>Nächste Stufe: ${next.name} (noch ${Math.max(0, next.at - this.reported)} Punkte)</p>` : ""}
      <table>${rows}</table>
      <p class="small">Felle: je 6 Patronen. Gemeldete Beweise bleiben dir – du verlierst nichts.</p>
      ${pend}${ready}
      ${this.extractReady && !this.heli ? '<p class="deliv"><b>[H] Abholung anfordern</b> – der Hubschrauber fliegt erst bei Morgengrauen (5:30). Bis dahin musst du durchhalten – und es wird wissen, dass du fliehen willst.</p>' : ""}
      ${this.heli ? `<p class="deliv">Abholung angefordert – Hubschrauber gegen ${fmtTime(this.heli.at)} am Landeplatz (Karte [M]).</p>` : ""}
      ${this.radioMsg ? `<p class="msg">${this.radioMsg}</p>` : ""}`;
  }

  report() {
    const u = this.unreported(), pelts = G.items.pelts || 0;
    if (u <= 0 && pelts <= 0) {
      this.radioMsg = "»Hier Talbach. Melden Sie sich, wenn Sie etwas Neues haben. Ende.«";
      this.renderRadio();
      G.audio.radioSquelch(0.15);
      G.audio.radioVoice(1.6);
      return;
    }
    this.reported += u;
    G.items.pelts = 0;
    const goods = [];
    for (const t of TIERS) {
      if (t.soon || this.reported < t.at || this.claimed.has(t.at)) continue;
      this.claimed.add(t.at);
      if (t.instant) { t.give(this); this.delivered.add(t.at); } // z. B. Abholung: sofort per Funk verfügbar
      else goods.push(t);
    }
    if (pelts) goods.push(peltGoods(pelts));
    if (goods.length) {
      this.pending = { at: G.time + DELIVERY_HOURS, goods: [...(this.pending?.goods || []), ...goods] };
      this.radioMsg = `»Verstanden, ${u} neue Hinweise${pelts ? ` und ${pelts} Fell(e)` : ""}. Wir schicken einen Wagen: ${goods.map((g) => g.name).join(", ")}. Ende.«`;
    } else {
      this.radioMsg = `»Verstanden, ${u} neue Hinweise. Sammeln Sie weiter – bei ${TIERS.find((t) => !this.claimed.has(t.at))?.at ?? "–"} Punkten schicken wir mehr. Ende.«`;
    }
    G.audio.radioSquelch(0.15);
    G.audio.radioVoice(Math.min(4, 1.2 + this.radioMsg.length / 45));
    this.renderRadio();
  }

  // ---------------- Zweites Ende: Abholung per Hubschrauber ----------------
  /** restoreAt: beim Laden eines Spielstands (ohne Funkspruch und Zorn) */
  requestExtraction(restoreAt = null) {
    const C = CFG.CAMP;
    const lz = new THREE.Vector3(C.x - 4, 0, C.z + 20);
    lz.y = heightAt(lz.x, lz.z);
    this.heli = { state: "waiting", at: restoreAt ?? extractionTime(), lz, t: 0 };
    if (restoreAt === null) {
      this.radioMsg = `»Talbach an Camp: Verstanden. Im Dunkeln fliegt hier keiner – der Hubschrauber startet im Morgengrauen, gegen ${fmtTime(this.heli.at)} am Landeplatz südlich vom Feuer. Rote Rauchfackel. Halten Sie durch. Ende.«`;
      this.renderRadio();
    }
    // Landeplatz markieren: rote Rauchfackel
    const marker = new THREE.Group();
    const stick = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.3, 6), new THREE.MeshLambertMaterial({ color: 0xb0281c }));
    stick.position.y = 0.15;
    marker.add(stick);
    const glow = makeHalo(0xff3020, 3.5, 2.2);
    glow.position.y = 0.6;
    marker.add(glow);
    marker.position.copy(lz);
    G.scene.add(marker);
    this.heli.marker = marker;
    this.heli.glow = glow;
    if (restoreAt !== null) return;
    // Der Hohle merkt, dass seine Beute fliehen will
    const cr = G.creature;
    if (cr?.alive) {
      cr.anger = 3;
      if (!["charge", "trapped", "dead"].includes(cr.state)) cr.setState("stalk", { timer: 25, offset: 0.5, dist: 60 });
    }
    G.hud.note(`Abholung angefordert. Hubschrauber gegen ${fmtTime(this.heli.at)} am Landeplatz südlich vom Feuer. Halte durch!`, 10, true);
    G.audio.radioSquelch(0.15);
    G.audio.radioVoice(3.2);
  }

  buildHeli() {
    const g = new THREE.Group();
    const body = new THREE.MeshLambertMaterial({ color: 0x3a4436 });
    const dark = new THREE.MeshLambertMaterial({ color: 0x1a1d1a });
    const glass = new THREE.MeshLambertMaterial({ color: 0x0e1418, emissive: 0x112233, emissiveIntensity: 0.6 });
    const hull = new THREE.Mesh(new THREE.SphereGeometry(1, 16, 12), body);
    hull.scale.set(1.1, 1.0, 2.0);
    hull.position.y = 1.5;
    const cockpit = new THREE.Mesh(new THREE.SphereGeometry(0.9, 14, 10, 0, Math.PI * 2, 0, Math.PI / 2), glass);
    cockpit.scale.set(1.05, 0.9, 1.1);
    cockpit.position.set(0, 1.6, -1.2);
    cockpit.rotation.x = -0.6;
    const boom = new THREE.Mesh(new THREE.CylinderGeometry(0.18, 0.32, 4.6, 8), body);
    boom.rotation.x = Math.PI / 2;
    boom.position.set(0, 1.8, 3.6);
    const fin = new THREE.Mesh(new THREE.BoxGeometry(0.08, 1.0, 0.6), body);
    fin.position.set(0, 2.3, 5.8);
    const mast = new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.12, 0.5, 8), dark);
    mast.position.y = 2.7;
    const rotor = new THREE.Group();
    for (const a of [0, Math.PI / 2]) {
      const blade = new THREE.Mesh(new THREE.BoxGeometry(10, 0.04, 0.32), dark);
      blade.rotation.y = a;
      rotor.add(blade);
    }
    rotor.position.y = 2.95;
    const tail = new THREE.Group();
    tail.add(new THREE.Mesh(new THREE.BoxGeometry(0.04, 1.2, 0.15), dark));
    tail.position.set(0.15, 2.3, 5.9);
    for (const sx of [-0.75, 0.75]) {
      const skid = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.05, 3.2, 6), dark);
      skid.rotation.x = Math.PI / 2;
      skid.position.set(sx, 0.05, 0);
      g.add(skid);
      for (const z of [-0.7, 0.8]) {
        const strut = new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, 0.7, 5), dark);
        strut.position.set(sx * 0.85, 0.4, z);
        g.add(strut);
      }
    }
    const red = makeHalo(0xff2010, 0.8, 3);
    red.position.set(0, 3.1, 5.9);
    const white = makeHalo(0xffffff, 1.4, 3);
    white.position.set(0, 0.7, -1.9);
    g.add(hull, cockpit, boom, fin, mast, rotor, tail, red, white);
    g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
    g.userData = { rotor, tail, red };
    return g;
  }

  updateHeli(dt) {
    const h = this.heli;
    if (!h) return;
    h.t += dt;
    if (h.glow) h.glow.scale.setScalar(3 + Math.sin(G.clock * 6) * 0.6 + Math.random() * 0.4);
    if (h.state === "waiting") {
      if (G.time >= h.at) {
        h.state = "approach";
        h.mesh = this.buildHeli();
        h.from = new THREE.Vector3(h.lz.x + 380, h.lz.y + 90, h.lz.z - 300);
        h.mesh.position.copy(h.from);
        h.mesh.lookAt(h.lz.x, h.from.y, h.lz.z);
        h.mesh.rotateY(Math.PI);
        G.scene.add(h.mesh);
        h.t = 0;
        G.hud.note("Rotorgeräusch über den Bäumen! Der Hubschrauber kommt – zum Landeplatz!", 8, true);
      }
      return;
    }
    const m = h.mesh;
    m.userData.rotor.rotation.y += dt * 28;
    m.userData.tail.rotation.x += dt * 40;
    m.userData.red.visible = Math.sin(G.clock * 5) > 0.3;
    // Rotor-Wummern
    h.thumpT = (h.thumpT || 0) - dt;
    if (h.thumpT <= 0) { h.thumpT = 0.09; G.audio.thump?.(m.position, 0.9); }
    if (h.state === "approach") {
      const k = Math.min(1, h.t / 26);
      const e = k * k * (3 - 2 * k);
      m.position.lerpVectors(h.from, new THREE.Vector3(h.lz.x, h.lz.y + (1 - e) * 25 + 0.1, h.lz.z), e);
      if (k >= 1) {
        h.state = "landed";
        G.hud.note("Der Hubschrauber ist gelandet! Steig ein [E] – schnell!", 8, true);
        G.world.interactables.push({ id: "heli", pos: m.position.clone().setY(m.position.y + 1.4), label: () => "Einsteigen und ausfliegen", use: () => this.escape() });
      }
    } else if (h.state === "landed") {
      // automatisch einsteigen, wenn man direkt daneben steht
      if (G.player.pos.distanceTo(m.position) < 4.5) this.escape();
    } else if (h.state === "leaving") {
      m.position.y += dt * (4 + h.t * 3);
      m.position.x -= dt * h.t * 6;
    }
  }

  escape() {
    const h = this.heli;
    if (!h || h.state !== "landed") return;
    h.state = "leaving";
    h.t = 0;
    G.audio.click();
    G.end(true, "escape");
  }

  crateLabel() { return this.crate.length ? "Lieferung der Försterei abholen!" : null; }

  collectDelivery() {
    if (!this.crate.length) return false;
    for (const g of this.crate) { g.give(this); if (g.at) this.delivered.add(g.at); }
    G.hud.note(`Lieferung ausgepackt: ${this.crate.map((g) => g.desc).join(" · ")}`, 9, true);
    if (this.nightVision && !this.nvHint) { this.nvHint = true; G.hud.note("Nachtsichtgerät: [N] ein/aus (verbraucht Batterie).", 8); }
    this.crate = [];
    G.audio.click();
    return true;
  }

  // ---------------- Ereignisse aus anderen Systemen ----------------
  onPlace(type, obj) {
    if (type === "trailcam") this.camsPlaced++;
    if (type === "bait" && obj.strong) this.meatPlaced = true;
  }

  onCamCreature() { this.camCreature = true; }

  // ---------------- Aufgaben ----------------
  objectives() {
    return [
      { text: "Folge der Straße zur Försterhütte und lies das Notizbuch.", done: !!G.readHut },
      { text: "Stelle 2 Wildkameras an Spuren oder Wildwechseln auf [3].", done: this.camsPlaced >= 2 },
      { text: "Fotografiere Spuren [2] und melde 5 Beweispunkte per Funkgerät im Bauwagen.", done: this.reported >= 5 },
      { text: "Erlege ein Reh oder Wildschwein, nimm das Fleisch [E] und lege es als Köder aus [5].", done: this.meatPlaced },
      { text: "Beobachte nachts die Monitore im Bauwagen, bis eine Wildkamera den Hohlen erwischt.", done: this.camCreature },
      { text: `Finde die Höhle des Hohlen im ${CFG.LAIR.dir}.`, done: !!G.clues?.lair?.discovered },
      {
        text: this.heli ? "Halte am Landeplatz südlich vom Feuer durch, bis der Hubschrauber landet!"
          : this.extractReady ? "Erlege den Hohlen – oder fordere per Funkgerät [H] die Abholung an."
          : "Stell ihm eine Falle mit Köder und erlege den Hohlen – oder melde 35 Beweispunkte für die Abholung. Tipp: Verbrennst du sein Nest (Fackel), heilt es nicht mehr.",
        done: !G.creature?.alive,
      },
    ];
  }

  current() { return this.objectives().find((o) => !o.done) || null; }

  journalHTML() {
    const list = this.objectives().map((o) => `<li class="${o.done ? "done" : ""}">${o.done ? "✓" : "○"} ${o.text}</li>`).join("");
    return `<h3>Aufgaben</h3><ul class="tasks">${list}</ul>`;
  }

  // ---------------- pro Frame ----------------
  update(dt) {
    // Lieferung kommt an
    if (this.pending && G.time >= this.pending.at) {
      this.crate.push(...this.pending.goods);
      this.pending = null;
      G.hud.note("Motorengeräusch auf der Straße... Die Försterei hat eine Lieferung an die Ausrüstungskiste gebracht.", 8, true);
      G.audio.beep();
    }
    if (G.overlay === "radio") {
      if (Input.hit("KeyR")) this.report();
      if (Input.hit("KeyH") && this.extractReady && !this.heli) this.requestExtraction();
    }
    this.updateHeli(dt);
    // Nachtsichtgerät
    if (Input.hit("KeyN") && G.overlay == null) {
      if (!this.nightVision) G.hud.note("Kein Nachtsichtgerät. Die Försterei schickt eins ab 12 gemeldeten Punkten.", 5);
      else if (G.player.battery <= 0) G.hud.note("Batterie leer.", 4);
      else { this.nvOn = !this.nvOn; G.audio.click(); }
    }
    if (this.nvOn) {
      G.player.battery = Math.max(0, G.player.battery - dt * 0.25);
      if (G.player.battery <= 0) this.nvOn = false;
    }
    G.post?.setNightVision?.(this.nvOn);
    // Aufgabe im HUD
    this.hudT -= dt;
    if (this.hudT <= 0) {
      this.hudT = 0.5;
      const c = this.current();
      const ready = this.crate.length ? '<div class="obj-alert">Lieferung an der Kiste!</div>' : "";
      const news = this.unreported() >= 3 ? `<div class="obj-alert">${this.unreported()} Beweispunkte noch nicht gemeldet</div>` : "";
      const camp = (G.camp?.hudAlerts() || []).map((a) => `<div class="obj-alert">${a}</div>`).join("");
      const heli = this.heli && this.heli.state === "waiting" ? `<div class="obj-alert">Hubschrauber gegen ${fmtTime(this.heli.at)}</div>` : "";
      const st = G.story;
      const story = G.readHut && st && st.found.size < 7 ? `<div class="obj-sub">Albrechts Spur: ${st.found.size}/7 Seiten · Kompass „S“</div>` : "";
      this.objEl.innerHTML = (c ? `<div class="obj-title">AUFGABE</div><div class="obj-text">${c.text}</div>` : "") + story + heli + ready + news + camp;
      if (G.overlay === "radio") this.renderRadio();
    }
  }
}
