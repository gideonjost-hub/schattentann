// Fortschritt: Beweise per Funk melden -> Belohnungsstufen -> Lieferung an die Kiste.
// Dazu Nachtsichtgerät, Aufgabenliste (HUD + Tagebuch).
import * as THREE from "three";
import { G, CFG } from "./state.js";
import { Input } from "./input.js";
import { fmtTime } from "./util.js";
import { L } from "./i18n.js";
import { heightAt } from "./terrain.js";
import { makeHalo } from "./render/halo.js";

/** Belohnungsstufen nach GEMELDETEN Beweispunkten */
export const TIERS = [
  {
    at: 5, name: L("Wildkamera-Paket", "Trail camera kit"), desc: L("2 zusätzliche Wildkameras, 15 Patronen", "2 extra trail cameras, 15 rounds"),
    give: () => { G.items.counts.trailcam += 2; G.items.reserve += 15; },
  },
  {
    at: 12, name: L("Nachtsicht & Lockruf", "Night vision & lure call"), desc: L("Nachtsichtgerät [N] und 2 Lockruf-Lautsprecher [9]", "Night vision goggles [N] and 2 lure-call speakers [9]"),
    give: (p) => { p.nightVision = true; G.items.counts.lure += 2; },
  },
  {
    at: 20, name: L("Großkaliber & Fangeisen", "Big calibre & leg-hold traps"), desc: L("Großkaliber-Munition (+70 % Schaden), schwere Fangeisen (halten 2,5× länger), +1 Falle", "Big-calibre ammo (+70 % damage), heavy leg-hold traps (hold 2.5× longer), +1 trap"),
    give: (p) => { p.bigCaliber = true; p.heavyTrap = true; G.items.counts.trap += 1; },
  },
  {
    at: 35, name: L("Abholung", "Extraction"), desc: L("Hubschrauber fliegt dich bei Morgengrauen mit allen Beweisen aus – im Funkgerät [H] anfordern", "A helicopter flies you out at dawn with all the evidence – request it on the radio [H]"),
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
  return { pelts: n, name: L(`${n} Wolfsfell(e)`, `${n} wolf pelt(s)`), desc: L(`${n * 6} Patronen`, `${n * 6} rounds`), give: () => { G.items.reserve += n * 6; } };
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
    radio.innerHTML = `<div class="paper radio" id="radioText"></div><div class="hint">${L("[R] Beweise melden · [E] schließen", "[R] report evidence · [E] close")}</div>`;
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
    if (u > 0 || pelts > 0) return L(`Funkgerät: ${u > 0 ? `${u} neue Beweispunkte` : ""}${u > 0 && pelts ? " + " : ""}${pelts ? `${pelts} Fell(e)` : ""} melden`, `Radio: report ${u > 0 ? `${u} new evidence points` : ""}${u > 0 && pelts ? " + " : ""}${pelts ? `${pelts} pelt(s)` : ""}`);
    return L("Funkgerät (Försterei)", "Radio (forestry office)");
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
      const state = got ? L("✓ erhalten", "✓ received") : this.claimed.has(t.at) ? L("unterwegs", "on the way") : t.soon ? (this.reported >= t.at ? L("kommt im nächsten Update", "coming in the next update") : L("noch gesperrt", "still locked")) : this.reported >= t.at ? L("unterwegs", "on the way") : L(`ab ${t.at} Punkten`, `from ${t.at} points`);
      return `<tr class="${got ? "got" : ""}"><td>${t.at}</td><td><b>${t.name}</b><br><span>${t.desc}</span></td><td>${state}</td></tr>`;
    }).join("");
    const pend = this.pending ? L(`<p class="deliv">Lieferung unterwegs – an der Kiste gegen ${fmtTime(this.pending.at)}.</p>`, `<p class="deliv">Delivery on the way – at the crate around ${fmtTime(this.pending.at)}.</p>`) : "";
    const ready = this.crate.length ? L(`<p class="deliv">Eine Lieferung steht an der Ausrüstungskiste bereit!</p>`, `<p class="deliv">A delivery is waiting at the supply crate!</p>`) : "";
    el.innerHTML = `
      <h2>${L("Funkgerät – Försterei Talbach", "Radio – Talbach forestry office")}</h2>
      <p>${L("Gemeldet", "Reported")}: <b>${this.reported}</b> ${L("Punkte", "points")} · ${L("Neu", "New")}: <b>${this.unreported()}</b> · ${L("Wolfsfelle", "Wolf pelts")}: <b>${G.items.pelts || 0}</b></p>
      ${next ? L(`<p>Nächste Stufe: ${next.name} (noch ${Math.max(0, next.at - this.reported)} Punkte)</p>`, `<p>Next tier: ${next.name} (${Math.max(0, next.at - this.reported)} points to go)</p>`) : ""}
      <table>${rows}</table>
      <p class="small">${L("Felle: je 6 Patronen. Gemeldete Beweise bleiben dir – du verlierst nichts.", "Pelts: 6 rounds each. Reported evidence stays yours – you lose nothing.")}</p>
      ${pend}${ready}
      ${this.extractReady && !this.heli ? L('<p class="deliv"><b>[H] Abholung anfordern</b> – der Hubschrauber fliegt erst bei Morgengrauen (5:30). Bis dahin musst du durchhalten – und es wird wissen, dass du fliehen willst.</p>', '<p class="deliv"><b>[H] Request extraction</b> – the helicopter only flies at dawn (5:30). Until then you have to hold out – and it will know that you want to flee.</p>') : ""}
      ${this.heli ? L(`<p class="deliv">Abholung angefordert – Hubschrauber gegen ${fmtTime(this.heli.at)} am Landeplatz (Karte [M]).</p>`, `<p class="deliv">Extraction requested – helicopter at the landing site around ${fmtTime(this.heli.at)} (map [M]).</p>`) : ""}
      ${this.radioMsg ? `<p class="msg">${this.radioMsg}</p>` : ""}`;
  }

  report() {
    const u = this.unreported(), pelts = G.items.pelts || 0;
    if (u <= 0 && pelts <= 0) {
      this.radioMsg = L("»Hier Talbach. Melden Sie sich, wenn Sie etwas Neues haben. Ende.«", "\u201CTalbach here. Call in when you have something new. Over.\u201D");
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
      this.radioMsg = L(`»Verstanden, ${u} neue Hinweise${pelts ? ` und ${pelts} Fell(e)` : ""}. Wir schicken einen Wagen: ${goods.map((g) => g.name).join(", ")}. Ende.«`, `\u201CCopy that, ${u} new leads${pelts ? ` and ${pelts} pelt(s)` : ""}. We're sending a truck: ${goods.map((g) => g.name).join(", ")}. Over.\u201D`);
    } else {
      this.radioMsg = L(`»Verstanden, ${u} neue Hinweise. Sammeln Sie weiter – bei ${TIERS.find((t) => !this.claimed.has(t.at))?.at ?? "–"} Punkten schicken wir mehr. Ende.«`, `\u201CCopy that, ${u} new leads. Keep collecting – at ${TIERS.find((t) => !this.claimed.has(t.at))?.at ?? "–"} points we'll send more. Over.\u201D`);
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
      this.radioMsg = L(`»Talbach an Camp: Verstanden. Im Dunkeln fliegt hier keiner – der Hubschrauber startet im Morgengrauen, gegen ${fmtTime(this.heli.at)} am Landeplatz südlich vom Feuer. Rote Rauchfackel. Halten Sie durch. Ende.«`, `\u201CTalbach to camp: copy. Nobody flies out here in the dark – the helicopter takes off at dawn, at the landing site south of the fire around ${fmtTime(this.heli.at)}. Red smoke flare. Hold on. Over.\u201D`);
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
    G.hud.note(L(`Abholung angefordert. Hubschrauber gegen ${fmtTime(this.heli.at)} am Landeplatz südlich vom Feuer. Halte durch!`, `Extraction requested. Helicopter at the landing site south of the fire around ${fmtTime(this.heli.at)}. Hold on!`), 10, true);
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
        G.hud.note(L("Rotorgeräusch über den Bäumen! Der Hubschrauber kommt – zum Landeplatz!", "Rotor noise above the trees! The helicopter is coming – get to the landing site!"), 8, true);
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
        G.hud.note(L("Der Hubschrauber ist gelandet! Steig ein [E] – schnell!", "The helicopter has landed! Get in [E] – quick!"), 8, true);
        G.world.interactables.push({ id: "heli", pos: m.position.clone().setY(m.position.y + 1.4), label: () => L("Einsteigen und ausfliegen", "Board and fly out"), use: () => this.escape() });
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

  crateLabel() { return this.crate.length ? L("Lieferung der Försterei abholen!", "Collect the forestry delivery!") : null; }

  collectDelivery() {
    if (!this.crate.length) return false;
    for (const g of this.crate) { g.give(this); if (g.at) this.delivered.add(g.at); }
    G.hud.note(L(`Lieferung ausgepackt: ${this.crate.map((g) => g.desc).join(" · ")}`, `Delivery unpacked: ${this.crate.map((g) => g.desc).join(" · ")}`), 9, true);
    if (this.nightVision && !this.nvHint) { this.nvHint = true; G.hud.note(L("Nachtsichtgerät: [N] ein/aus (verbraucht Batterie).", "Night vision: [N] on/off (uses battery)."), 8); }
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
      { text: L("Folge der Straße zur Försterhütte und lies das Notizbuch.", "Follow the road to the forester's hut and read the notebook."), done: !!G.readHut },
      { text: L("Stelle 2 Wildkameras an Spuren oder Wildwechseln auf [3].", "Set up 2 trail cameras at tracks or game trails [3]."), done: this.camsPlaced >= 2 },
      { text: L("Fotografiere Spuren [2] und melde 5 Beweispunkte per Funkgerät im Bauwagen.", "Photograph tracks [2] and report 5 evidence points on the radio in the trailer."), done: this.reported >= 5 },
      { text: L("Erlege ein Reh oder Wildschwein, nimm das Fleisch [E] und lege es als Köder aus [5].", "Hunt a deer or wild boar, take the meat [E] and put it out as bait [5]."), done: this.meatPlaced },
      { text: L("Beobachte nachts die Monitore im Bauwagen, bis eine Wildkamera den Hohlen erwischt.", "Watch the monitors in the trailer at night until a trail camera catches the Hollow One."), done: this.camCreature },
      { text: L(`Finde die Höhle des Hohlen im ${CFG.LAIR.dir}.`, `Find the Hollow One's cave in ${CFG.LAIR.dir}.`), done: !!G.clues?.lair?.discovered },
      {
        text: this.heli ? L("Halte am Landeplatz südlich vom Feuer durch, bis der Hubschrauber landet!", "Hold out at the landing site south of the fire until the helicopter lands!")
          : this.extractReady ? L("Erlege den Hohlen – oder fordere per Funkgerät [H] die Abholung an.", "Bring down the Hollow One – or request extraction on the radio [H].")
          : L("Stell ihm eine Falle mit Köder und erlege den Hohlen – oder melde 35 Beweispunkte für die Abholung. Tipp: Verbrennst du sein Nest (Fackel), heilt es nicht mehr.", "Set a baited trap and bring down the Hollow One – or report 35 evidence points for extraction. Tip: if you burn its nest (flare), it can't heal anymore."),
        done: !G.creature?.alive,
      },
    ];
  }

  current() { return this.objectives().find((o) => !o.done) || null; }

  journalHTML() {
    const list = this.objectives().map((o) => `<li class="${o.done ? "done" : ""}">${o.done ? "✓" : "○"} ${o.text}</li>`).join("");
    return `<h3>${L("Aufgaben", "Tasks")}</h3><ul class="tasks">${list}</ul>`;
  }

  // ---------------- pro Frame ----------------
  update(dt) {
    // Lieferung kommt an
    if (this.pending && G.time >= this.pending.at) {
      this.crate.push(...this.pending.goods);
      this.pending = null;
      G.hud.note(L("Motorengeräusch auf der Straße... Die Försterei hat eine Lieferung an die Ausrüstungskiste gebracht.", "Engine noise on the road... The forestry office has brought a delivery to the supply crate."), 8, true);
      G.audio.beep();
    }
    if (G.overlay === "radio") {
      if (Input.hit("KeyR")) this.report();
      if (Input.hit("KeyH") && this.extractReady && !this.heli) this.requestExtraction();
    }
    this.updateHeli(dt);
    // Nachtsichtgerät
    if (Input.hit("KeyN") && G.overlay == null) {
      if (!this.nightVision) G.hud.note(L("Kein Nachtsichtgerät. Die Försterei schickt eins ab 12 gemeldeten Punkten.", "No night vision goggles. The forestry office sends a pair from 12 reported points."), 5);
      else if (G.player.battery <= 0) G.hud.note(L("Batterie leer.", "Battery empty."), 4);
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
      const ready = this.crate.length ? `<div class="obj-alert">${L("Lieferung an der Kiste!", "Delivery at the crate!")}</div>` : "";
      const news = this.unreported() >= 3 ? `<div class="obj-alert">${this.unreported()} ${L("Beweispunkte noch nicht gemeldet", "evidence points not reported yet")}</div>` : "";
      const camp = (G.camp?.hudAlerts() || []).map((a) => `<div class="obj-alert">${a}</div>`).join("");
      const heli = this.heli && this.heli.state === "waiting" ? `<div class="obj-alert">${L("Hubschrauber gegen", "Helicopter around")} ${fmtTime(this.heli.at)}</div>` : "";
      const st = G.story;
      const story = G.readHut && st && st.found.size < 7 ? `<div class="obj-sub">${L(`Albrechts Spur: ${st.found.size}/7 Seiten · Kompass „S“`, `Albrecht's trail: ${st.found.size}/7 pages · compass "S"`)}</div>` : "";
      this.objEl.innerHTML = (c ? `<div class="obj-title">${L("AUFGABE", "TASK")}</div><div class="obj-text">${c.text}</div>` : "") + story + heli + ready + news + camp;
      if (G.overlay === "radio") this.renderRadio();
    }
  }
}
