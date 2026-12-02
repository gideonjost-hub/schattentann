// Albrechts Spur: Der Revierförster ist nie ins Tal gegangen. Er hat Seiten aus seinem Notizbuch gerissen und an
// seiner Strecke Richtung Höhle hinterlassen (Pfähle mit rot-weißem Absperrband). Die Seiten erzählen, wie es ihn mit
// nachgeahmten Stimmen gelockt hat. Dazu sein verlassenes Lager und – im Unterschlupf – was von ihm übrig ist.
import * as THREE from "three";
import { CFG, G } from "./state.js";
import { heightAt, slopeAt, inLake, forestDensity } from "./terrain.js";
import { addCollider, removeCollider, CLEARINGS } from "./world.js";
import { mergeStatic } from "./render/batch.js";
import { mulberry32 } from "./util.js";
import { L } from "./i18n.js";

const lam = (c, e = {}) => new THREE.MeshLambertMaterial({ color: c, ...e });

/** Seiten 1–7 (17.–23. Oktober). Seite 4 liegt im Lager, Seite 7 im Unterschlupf. */
export const PAGES = [
  { date: L("17. Okt.", "Oct 17."), text: L("Ich bin nicht ins Tal gegangen. Heute Nacht hat jemand um Hilfe gerufen, draußen im Wald. Eine Frauenstimme, ganz deutlich. Ich bin mit der Lampe hin. Da war niemand – nur Abdrücke, größer als meine. Ich reiße die Seiten aus und lasse sie an meiner Strecke, falls mich jemand sucht. Die Stellen markiere ich mit Absperrband.", "I didn't go down to the valley. Tonight someone called for help, out in the forest. A woman's voice, very clear. I went over with the lamp. There was no one – only footprints, bigger than mine. I'm tearing out the pages and leaving them along my route, in case someone comes looking for me. I'm marking the spots with barrier tape.") },
  { date: L("18. Okt.", "Oct 18."), text: L("Die Rufe kommen jede Nacht, immer aus einer anderen Richtung. Einmal klang es wie das Klopfen, mit dem ich es gerufen habe – aber falsch. Zu schnell. Wie ein Kind, das etwas nachmacht, das es nicht versteht.", "The calls come every night, always from a different direction. Once it sounded like the knocking I used to call it – but wrong. Too fast. Like a child copying something it doesn't understand.") },
  { date: L("19. Okt.", "Oct 19."), text: L("Es hat meine Schritte nachgemacht. Ich bleibe stehen – es bleibt stehen. Ich gehe weiter – es geht weiter. Vierzig Meter hinter mir, im Dunkeln. Ich habe mich nicht umgedreht. Ich weiß nicht, ob das richtig war.", "It copied my footsteps. I stop – it stops. I walk on – it walks on. Forty metres behind me, in the dark. I didn't turn around. I don't know if that was right.") },
  { date: L("20. Okt.", "Oct 20."), text: L("Lager am Hang. Das Funkgerät rauscht nachts, obwohl ich es ausgeschaltet habe. Eine Stimme sagt „Hier Talbach“. Talbach meldet sich nie nach zehn Uhr. Ich habe nicht geantwortet.", "Camp on the slope. The radio hisses at night, even though I switched it off. A voice says 'Talbach here'. Talbach never calls after ten. I didn't answer.") },
  { date: L("21. Okt.", "Oct 21."), text: L("Es war im Lager, während ich geschlafen habe. Das Feuer ausgetreten, der Rucksack aufgerissen, die Laterne zerbrochen. Genommen hat es nur das Fleisch. Es will, dass ich weiß, dass es da war. Ich folge seinen Spuren weiter.", "It was in the camp while I slept. The fire stamped out, the backpack torn open, the lantern broken. All it took was the meat. It wants me to know it was there. I keep following its tracks.") },
  { date: L("22. Okt.", "Oct 22."), text: L("Ich habe das Nest gesehen. Unter den Felsen am Fuß der Berge. Dort schläft es, dort heilen seine Wunden. Wer das Nest anzündet, nimmt ihm den einzigen Ort, an dem es sicher ist. Ich habe noch zwei Fackeln.", "I have seen the nest. Under the rocks at the foot of the mountains. That's where it sleeps, where its wounds heal. Whoever sets the nest on fire takes away the only place where it is safe. I have two flares left.") },
  { date: L("23. Okt.", "Oct 23."), text: L("Es hat meinen Namen gerufen. Mit meiner Stimme. Ich stand am Eingang und habe mich selbst aus der Dunkelheit rufen hören.\n\nWenn du das liest: Antworte nicht, wenn dich jemand ruft. Und dreh dich nicht um, wenn hinter dir jemand geht.\n\n– K. A.", "It called my name. With my voice. I stood at the entrance and heard myself calling from the darkness.\n\nIf you are reading this: don't answer if someone calls you. And don't turn around if someone is walking behind you.\n\n– K. A.") },
];

/** Pfahl mit Absperrband und angenagelter Seite */
function markerModel() {
  const g = new THREE.Group();
  const post = new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.05, 1.9, 6), lam(0x6a5236));
  post.position.y = 0.95;
  g.add(post);
  // rot-weißes Band: abwechselnde Streifen, zwei lose Enden
  const red = lam(0xc42a1e), white = lam(0xe8e4d8);
  const ribbons = [];
  red.side = white.side = THREE.DoubleSide;
  red.emissive = new THREE.Color(0x3a0806); // Band leuchtet im Lampenlicht etwas nach
  for (let k = 0; k < 3; k++) {
    const r = new THREE.Group();
    for (let i = 0; i < 8; i++) {
      const s = new THREE.Mesh(new THREE.PlaneGeometry(0.1, 0.06), i % 2 ? white : red);
      s.position.set(0.06 + i * 0.1, -i * 0.025, 0);
      r.add(s);
    }
    r.position.set(0.03, 1.82 - k * 0.07, 0);
    r.rotation.set(0, k * 2.1, -0.5 - k * 0.25);
    g.add(r);
    ribbons.push(r);
  }
  const page = new THREE.Mesh(new THREE.PlaneGeometry(0.21, 0.28), lam(0xe8e0c8, { side: THREE.DoubleSide, emissive: 0x4a463c })); // Papier: auch von hinten/im Schatten hell
  page.position.set(0, 1.25, 0.05);
  page.rotation.z = 0.08;
  g.add(page);
  g.userData = { ribbons, page };
  g.traverse((m) => { if (m.isMesh) m.castShadow = true; });
  for (const r of ribbons) mergeStatic(r); // je Band 8 Streifen → 2 Meshes (Bänder flattern als Ganzes)
  return g;
}

/** Albrechts verlassenes Lager: eingefallenes Zelt, kalte Feuerstelle, Rucksack, Laterne */
function campModel() {
  const g = new THREE.Group();
  const tent = new THREE.Mesh(new THREE.ConeGeometry(1.1, 1.0, 4, 1, true), lam(0x4f5a38, { side: THREE.DoubleSide }));
  tent.position.set(0, 0.35, 0);
  tent.rotation.set(0.5, 0.4, 0.3); // umgeknickt
  tent.scale.set(1.2, 0.8, 1.6);
  g.add(tent);
  for (let i = 0; i < 7; i++) {
    const a = (i / 7) * Math.PI * 2;
    const st = new THREE.Mesh(new THREE.DodecahedronGeometry(0.13, 0), lam(0x55524c));
    st.position.set(2.2 + Math.cos(a) * 0.45, 0.06, 0.6 + Math.sin(a) * 0.45);
    g.add(st);
  }
  const ash = new THREE.Mesh(new THREE.CircleGeometry(0.4, 10).rotateX(-Math.PI / 2), lam(0x22201c));
  ash.position.set(2.2, 0.02, 0.6);
  g.add(ash);
  const pack = new THREE.Mesh(new THREE.BoxGeometry(0.4, 0.5, 0.25), lam(0x5a4a2a));
  pack.position.set(1.4, 0.2, -0.6);
  pack.rotation.set(0.9, 0.3, 0);
  g.add(pack);
  const flap = new THREE.Mesh(new THREE.BoxGeometry(0.38, 0.03, 0.3), lam(0x4a3c22));
  flap.position.set(1.55, 0.05, -0.35);
  g.add(flap);
  const lantern = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.08, 0.22, 8), lam(0x3a3a34));
  lantern.position.set(2.7, 0.08, -0.1);
  lantern.rotation.z = Math.PI / 2;
  g.add(lantern);
  const glass = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, 0.04, 8), lam(0xa8b0b0));
  glass.position.set(2.55, 0.03, 0.05);
  glass.rotation.set(1.2, 0, 0.4);
  g.add(glass);
  g.traverse((m) => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; } });
  mergeStatic(g);
  return g;
}

/** Überreste im Unterschlupf: Hut, zerrissene Jacke, Stiefel, Gewehr */
function remainsModel() {
  const g = new THREE.Group();
  const green = lam(0x3e4a32), dark = lam(0x2a2620), leather = lam(0x3a2a1c);
  const hat = new THREE.Group();
  hat.add(new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.2, 0.015, 14), green));
  const crown = new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.12, 0.1, 12), green);
  crown.position.y = 0.055;
  hat.add(crown);
  hat.position.set(0, 0.03, 0);
  hat.rotation.set(0.25, 0, 0.15);
  g.add(hat);
  const jacket = new THREE.Mesh(new THREE.BoxGeometry(0.6, 0.06, 0.7), green);
  jacket.position.set(0.7, 0.03, 0.4);
  jacket.rotation.y = 0.6;
  g.add(jacket);
  for (const [x, z, r] of [[-0.5, 0.6, 0.3], [-0.7, 0.2, 1.4]]) {
    const boot = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.2, 0.3), leather);
    boot.position.set(x, 0.1, z);
    boot.rotation.set(r > 1 ? Math.PI / 2 : 0, r, 0);
    g.add(boot);
  }
  const rifle = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.05, 1.0), dark);
  rifle.position.set(0.2, 0.03, -0.6);
  rifle.rotation.y = 1.1;
  g.add(rifle);
  const page = new THREE.Mesh(new THREE.PlaneGeometry(0.15, 0.2).rotateX(-Math.PI / 2), lam(0xd8d0b8, { side: THREE.DoubleSide }));
  page.position.set(0.35, 0.065, 0.35);
  page.rotation.y = 0.4;
  g.add(page);
  g.traverse((m) => { if (m.isMesh) m.receiveShadow = true; });
  mergeStatic(g, [page]);
  return g;
}

export class Story {
  constructor(scene) {
    this.scene = scene;
    this.pages = PAGES;
    this.found = new Set(); // gefundene Seiten (Index)
    this.campFound = false;
    this.remainsFound = false;
    this.objects = [];
    this.reset(777);
  }

  /** Strecke von der Hütte zur Höhle, je nach Welt-Startwert etwas anders */
  reset(seed) {
    for (const o of this.objects) this.scene.remove(o);
    this.objects = [];
    for (const c of this.colliders || []) removeCollider(c);
    this.colliders = [];
    // nur die eigenen Freiflächen entfernen (Hütte usw. bleiben)
    for (let k = CLEARINGS.length - 1; k >= 0; k--) if (CLEARINGS[k].owner === "story") CLEARINGS.splice(k, 1);
    G.world?.grass?.refresh?.();
    G.world?.lawn?.refresh?.();
    this.found = new Set();
    this.campFound = false;
    this.remainsFound = false;
    const rnd = mulberry32(seed * 7 + 13);
    const H = CFG.HUT, L = CFG.LAIR;
    const dx = L.x - H.x, dz = L.z - H.z, len = Math.hypot(dx, dz);
    const nx = -dz / len, nz = dx / len; // quer zur Strecke
    // Seiten nah an der Strecke und eher an lichten Stellen (im dichten Wald war das Band kaum zu sehen)
    const trees = G.world?.treeColliders || [];
    const LK = CFG.LAKE;
    const spot = (t, side) => {
      // Punkt auf der Strecke; führt sie über den See, geht Albrecht außen herum (Höhle im Südosten!)
      let bx = H.x + dx * t + nx * side, bz = H.z + dz * t + nz * side;
      const ld = Math.hypot(bx - LK.x, bz - LK.z), ring = LK.r * 1.9;
      if (ld < ring) { bx = LK.x + ((bx - LK.x) / (ld || 1)) * ring; bz = LK.z + ((bz - LK.z) / (ld || 1)) * ring; }
      let best = null, bs = 1e9;
      // erst nah an der Strecke suchen, dann immer weiter seitlich (nie ins Wasser zurückfallen)
      for (let k = 0; k < 120 && !(best && k >= 40); k++) {
        const spread = 24 + Math.floor(k / 40) * 40;
        const s = (rnd() - 0.5) * spread;
        const x = bx + nx * s, z = bz + nz * s;
        if (inLake(x, z, 3) || slopeAt(x, z) > 0.5 || heightAt(x, z) > 55) continue;
        const near = trees.reduce((n, tr) => n + (Math.abs(tr.x - x) < 6 && Math.abs(tr.z - z) < 6 ? 1 : 0), 0);
        const score = forestDensity(x, z) * 2 + near * 0.6 + Math.abs(s) * 0.01;
        if (score < bs) { bs = score; best = { x, z }; }
      }
      return best || { x: bx, z: bz };
    };
    // Seiten 0..5 entlang der Strecke (Seite 3 = Lager), Seite 6 im Unterschlupf
    const ts = [0.1, 0.25, 0.4, 0.55, 0.7, 0.84];
    this.spots = ts.map((t) => spot(t, (rnd() - 0.5) * 30));
    this.nearNoted = new Set();
    this.markers = [];
    this.spots.forEach((s, i) => {
      if (i === 3) return; // im Lager
      const m = markerModel();
      m.position.set(s.x, heightAt(s.x, s.z), s.z);
      m.rotation.y = rnd() * 6.28;
      this.scene.add(m);
      this.objects.push(m);
      this.markers.push({ i, m });
      this.colliders.push(addCollider({ x: s.x, z: s.z, r: 0.08, h: 1.9, kind: "pole" }));
      CLEARINGS.push({ x: s.x, z: s.z, r: 1.6, owner: "story" });
    });
    // Lager
    const c = this.spots[3];
    const camp = campModel();
    camp.position.set(c.x, heightAt(c.x, c.z), c.z);
    camp.rotation.y = rnd() * 6.28;
    this.scene.add(camp);
    this.objects.push(camp);
    this.campPos = new THREE.Vector3(c.x, heightAt(c.x, c.z) + 0.3, c.z);
    CLEARINGS.push({ x: c.x + 1, z: c.z, r: 5, owner: "story" });
    // auch das Lager ist mit Band markiert
    const cm = markerModel();
    cm.userData.page.visible = false;
    cm.position.set(c.x - 1.6, heightAt(c.x - 1.6, c.z + 1.4), c.z + 1.4);
    this.scene.add(cm);
    this.objects.push(cm);
    this.markers.push({ i: -1, m: cm });
    camp.updateMatrixWorld(true);
    this.campPagePos = new THREE.Vector3(1.4, 0.45, -0.6).applyMatrix4(camp.matrixWorld);
    // Überreste im Unterschlupf (neben dem Nest)
    const rx = L.x - 2.6, rz = L.z + 1.8;
    const rem = remainsModel();
    rem.position.set(rx, heightAt(rx, rz), rz);
    rem.rotation.y = 0.7;
    this.scene.add(rem);
    this.objects.push(rem);
    this.remainsPos = new THREE.Vector3(rx, heightAt(rx, rz) + 0.3, rz);
  }

  /** Weltposition der Seite i */
  pagePos(i) {
    if (i === 3) return this.campPagePos;
    if (i === 6) return this.remainsPos;
    const s = this.spots[i];
    return new THREE.Vector3(s.x, heightAt(s.x, s.z) + 1.25, s.z);
  }

  takePage(i) {
    if (this.found.has(i)) return this.read(i);
    this.found.add(i);
    G.audio.click?.();
    const m = this.markers.find((k) => k.i === i);
    if (m) m.m.userData.page.visible = false;
    this.read(i);
    const n = this.found.size;
    G.hud.note(n < PAGES.length ? L(`Albrechts Tagebuch: ${n}/${PAGES.length} Seiten. Die Seiten liegen an seiner Strecke Richtung ${CFG.LAIR.dir} – achte auf rot-weißes Band.`, `Albrecht's diary: ${n}/${PAGES.length} pages. The pages lie along his route towards ${CFG.LAIR.dir} – look out for red-and-white tape.`) : L("Du hast alle Seiten gefunden. Jetzt weißt du, was mit Albrecht geschehen ist.", "You have found all the pages. Now you know what happened to Albrecht."), 8);
  }

  read(i) {
    const p = PAGES[i];
    G.hud.showText(L(`<h2>Albrechts Tagebuch – Seite ${i + 1}</h2>`, `<h2>Albrecht's diary – page ${i + 1}</h2>`) + `<p><b>${p.date}</b> ${p.text.replace(/\n\n/g, "</p><p>")}</p>`);
  }

  interactables() {
    const out = [];
    const pp = G.player.pos;
    for (let i = 0; i < PAGES.length; i++) {
      const pos = this.pagePos(i);
      if (Math.abs(pos.x - pp.x) > 4 || Math.abs(pos.z - pp.z) > 4) continue;
      out.push({ pos, label: this.found.has(i) ? L(`Albrechts Seite ${i + 1} nochmal lesen`, `Read Albrecht's page ${i + 1} again`) : L("Eine Tagebuchseite – lesen [E]", "A diary page – read [E]"), use: () => this.takePage(i) });
    }
    if (!this.campFound && this.campPos.distanceTo(pp) < 5) {
      out.push({ pos: this.campPos, label: L("Verlassenes Lager untersuchen", "Examine abandoned camp"), use: () => {
        this.campFound = true;
        G.addEvidence(L("Albrechts verlassenes Lager", "Albrecht's abandoned camp"), 2);
        G.hud.note(L("Ein eingefallenes Zelt, die Feuerstelle kalt, der Rucksack aufgerissen. Albrechts Lager. Etwas hat hier gewütet.", "A collapsed tent, the fireplace cold, the backpack torn open. Albrecht's camp. Something went on a rampage here."), 8);
      } });
    }
    if (!this.remainsFound && this.remainsPos.distanceTo(pp) < 3.5) {
      out.push({ pos: this.remainsPos, label: L("Ein grüner Hut …", "A green hat …"), use: () => {
        this.remainsFound = true;
        G.addEvidence(L("Albrechts Überreste im Unterschlupf", "Albrecht's remains in the shelter"), 3);
        G.hud.note(L("Sein Hut. Seine Jacke, zerrissen. Seine Stiefel. Albrecht ist nie ins Tal gekommen.", "His hat. His jacket, torn. His boots. Albrecht never made it to the valley."), 9, true);
      } });
    }
    return out;
  }

  /** Karten-Hinweis: grober Bereich der nächsten noch nicht gefundenen Seite */
  nextHint() {
    if (!G.readHut) return null;
    for (let i = 0; i < 6; i++) if (!this.found.has(i)) { const p = this.pagePos(i); return { x: p.x, z: p.z, i }; }
    return null;
  }

  update(dt, t) {
    // Kleinteile weit weg nicht zeichnen (im Dunst unsichtbar, kosten aber Aufrufe)
    const cp = G.player?.pos;
    if (cp) for (const o of this.objects) o.visible = Math.hypot(o.position.x - cp.x, o.position.z - cp.z) < 300;
    // in der Nähe einer noch nicht gefundenen Seite: einmal darauf aufmerksam machen
    const pp = G.player.pos;
    for (const { i, m } of this.markers) {
      if (i < 0 || this.found.has(i) || this.nearNoted.has(i)) continue;
      if (Math.hypot(m.position.x - pp.x, m.position.z - pp.z) < 35) {
        this.nearNoted.add(i);
        G.hud.note(L("Zwischen den Bäumen flattert etwas Rot-Weißes. Absperrband?", "Something red and white is fluttering between the trees. Barrier tape?"), 6);
      }
    }
    // Absperrband flattert im Wind
    for (const { m } of this.markers) {
      const r = m.userData.ribbons;
      r[0].rotation.y = Math.sin(t * 3.1 + m.position.x) * 0.5;
      r[1].rotation.y = 0.8 + Math.sin(t * 2.7 + m.position.z) * 0.6;
    }
  }
}
