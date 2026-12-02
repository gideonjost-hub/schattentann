// Mittelteil: Funk-Tagesaufträge der Försterei (ab Tag 2, morgens) und Zufallsereignisse in der Nacht.
// Aufträge: Kadaver ansehen · Sichtung prüfen (frische Spur) · Wildkamera an einem Wechsel aufstellen.
// Erledigt = +3 Beweise und 5 Patronen. Ein Auftrag gilt bis zum nächsten Morgen.
// Nachts (höchstens eins pro Nacht): Wölfe nahe, Nebelbank, Schrei in der Ferne (frischer Riss), umgeworfene Wildkamera.
// Konsole: G.events.newTask("kadaver" | "sichtung" | "kamera"), G.events.nightEvent("woelfe" | …)
import * as THREE from "three";
import { CFG, G } from "./state.js";
import { heightAt } from "./terrain.js";
import { rand, chance, pick, compassName } from "./util.js";

const TASKS = {
  kadaver: (dir, m) => `»Talbach an Bauwagen. Ein Jäger hat ${m} Meter ${dir} vom Camp ein gerissenes Reh gefunden. So was hat er noch nie gesehen. Schauen Sie es sich an und machen Sie Fotos. Ende.«`,
  sichtung: (dir, m) => `»Talbach hier. Zwei Wanderer haben letzte Nacht ${m} Meter ${dir} vom Camp etwas Großes gesehen. Aufrecht, sagen sie. Prüfen Sie, ob es Spuren gibt. Ende.«`,
  kamera: (dir, m) => `»Talbach. ${m} Meter ${dir} vom Camp gibt es einen alten Wildwechsel. Stellen Sie dort eine Wildkamera auf, dann sehen wir mehr. Ende.«`,
};
const DONE = { kadaver: "Riss fotografiert", sichtung: "Spur der Sichtung fotografiert", kamera: "Wildkamera am Wechsel aufgestellt" };

export class Events {
  constructor() {
    this.reset();
  }

  reset() {
    this.task = null; // { kind, x, z, day, trackId?, done }
    this.taskDay = 1; // Tag des letzten Auftrags
    this.nightDone = 0; // Nacht des letzten Ereignisses
    this.nightAt = null; // geplante Uhrzeit (Stunden, 21..26)
  }

  update() {
    if (G.over) return;
    const h = G.time % 24;
    // Morgens ab Tag 2: neuer Auftrag per Funk
    if (G.day >= 2 && this.taskDay < G.day && h >= 8 && h < 12) this.newTask();
    if (this.task && !this.task.done && this.isDone(this.task)) this.complete();
    // Nachts: einmal würfeln, wann (und ob) etwas passiert
    if (G.nights > this.nightDone && (h >= 21 || h < 3)) {
      const t = h < 3 ? h + 24 : h;
      if (this.nightAt == null) this.nightAt = chance(0.65) ? rand(Math.max(21.5, t), 26) : -1;
      if (this.nightAt < 0) { this.nightDone = G.nights; this.nightAt = null; }
      else if (t >= this.nightAt) { this.nightDone = G.nights; this.nightAt = null; this.nightEvent(); }
    }
  }

  /** Ort 150–380 m vom Camp, an Land, nicht an der Höhle */
  spot() {
    for (let i = 0; i < 30; i++) {
      const s = G.wildlife.randomSpot(CFG.CAMP.x, CFG.CAMP.z, 150, 380);
      if (s && Math.hypot(s[0] - CFG.LAIR.x, s[1] - CFG.LAIR.z) > 90) return s;
    }
    return null;
  }

  newTask(kind = pick(Object.keys(TASKS))) {
    const s = this.spot();
    if (!s) return;
    const [x, z] = s;
    const cl = G.clues;
    const T = { kind, x, z, day: G.day, done: false };
    if (kind === "kadaver") cl.addCarcass(x, z, false);
    if (kind === "sichtung") { T.trackId = cl.nextTrack; cl.walkTrail(x, z, rand(0, 6.28), 26); }
    this.task = T;
    this.taskDay = G.day;
    const dx = x - CFG.CAMP.x, dz = z - CFG.CAMP.z;
    const dir = compassName((Math.atan2(dx, -dz) * 180) / Math.PI);
    const m = Math.round(Math.hypot(dx, dz) / 50) * 50;
    const msg = TASKS[kind](dirWord(dir), m);
    G.audio.radioSquelch?.(0.3);
    G.audio.radioVoice?.(Math.min(4.5, 1.2 + msg.length / 45));
    G.hud.note(`Funk: ${msg} (Ort auf der Karte [M] als ! markiert)`, 14, true);
    G.runlog?.add("task", `Auftrag: ${{ kadaver: "Riss ansehen", sichtung: "Sichtung prüfen", kamera: "Wildkamera aufstellen" }[kind]}`);
  }

  isDone(T) {
    if (T.kind === "kadaver") return G.clues.list.some((c) => c.type === "carcass" && c.documented && Math.hypot(c.pos.x - T.x, c.pos.z - T.z) < 1);
    if (T.kind === "sichtung") {
      for (const [id, tr] of G.clues.tracks) if (id >= T.trackId && id <= T.trackId + 1 && tr.documented) return true;
      return false;
    }
    return G.placed.some((o) => o.type === "trailcam" && Math.hypot(o.pos.x - T.x, o.pos.z - T.z) < 35);
  }

  complete() {
    this.task.done = true;
    G.items.reserve += 5;
    G.audio.radioSquelch?.(0.2);
    G.hud.note("Funk: »Gute Arbeit, das hilft uns weiter. In der Kiste liegen fünf Patronen extra für Sie. Ende.« (+5 Patronen)", 8);
    G.addEvidence(`Auftrag der Försterei: ${DONE[this.task.kind]}`, 3);
  }

  /** Karten-/Kompassmarke des offenen Auftrags */
  mark() {
    const T = this.task;
    return T && !T.done && T.day === G.day ? T : null;
  }

  nightEvent(kind) {
    const camOk = G.placed.some((o) => o.type === "trailcam" && !o.broken);
    kind ??= pick(["woelfe", "nebel", "schrei", ...(camOk && G.creature.phase >= 1 ? ["kamera"] : [])]);
    const pp = G.player.pos;
    if (kind === "woelfe") G.wildlife.spawnPack();
    else if (kind === "nebel") {
      const W = G.weather;
      W.kind = "nebel";
      W.next = G.time + rand(2, 3.5);
      G.hud.note("Eine Nebelbank kriecht aus dem Tal herauf. In wenigen Minuten siehst du die Hand nicht mehr vor Augen.", 7, true);
    } else if (kind === "schrei") {
      const s = G.wildlife.randomSpot(pp.x, pp.z, 120, 220);
      if (!s) return;
      G.audio.deerScream(new THREE.Vector3(s[0], heightAt(s[0], s[1]) + 1, s[1]));
      const c = G.clues.addCarcass(s[0], s[1], true);
      c.born = G.clock;
      const dir = compassName((Math.atan2(s[0] - pp.x, -(s[1] - pp.z)) * 180) / Math.PI);
      setTimeout(() => G.hud.note(`Ein Schrei aus ${dirWord(dir, true)}, dann Stille. Irgendetwas ist dort gestorben.`, 7, true), 1500);
    } else if (kind === "kamera") {
      const cam = pick(G.placed.filter((o) => o.type === "trailcam" && !o.broken));
      if (!cam) return;
      cam.broken = true;
      cam.group.children[0].rotation.z = 1.3;
      cam.group.children[0].position.y = 0.1;
      G.hud.note(`Wildkamera ${cam.num}: Signal verloren. Das letzte Bild ist schwarz – bis auf zwei helle Punkte.`, 7, true);
    }
    G.runlog?.add("night", { woelfe: "Wölfe in der Nähe", nebel: "Nebelbank", schrei: "Schrei in der Nacht", kamera: "Wildkamera zerstört" }[kind]);
  }

  toJSON() {
    return { task: this.task, taskDay: this.taskDay, nightDone: this.nightDone };
  }

  fromJSON(d) {
    this.reset();
    if (d) Object.assign(this, d);
  }
}

/** "NO" → "nordöstlich" / "aus Nordosten" */
function dirWord(c, from = false) {
  const N = { N: ["nördlich", "Norden"], NO: ["nordöstlich", "Nordosten"], O: ["östlich", "Osten"], SO: ["südöstlich", "Südosten"], S: ["südlich", "Süden"], SW: ["südwestlich", "Südwesten"], W: ["westlich", "Westen"], NW: ["nordwestlich", "Nordwesten"] }[c];
  return N ? N[from ? 1 : 0] : c;
}
