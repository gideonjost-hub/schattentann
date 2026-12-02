// Untertitel für Geräusche (Einstellung „Untertitel“): wichtige Geräusche der Welt als Text mit Richtung
// und Entfernung, z. B. „[Klopfen · vorne links · fern]“. Hängt sich zentral an das Ton-System (audio.js),
// damit nicht jede Auslöse-Stelle angefasst werden muss. Eigene Geräusche (Schüsse, Schritte) bleiben stumm.
import { G, SETTINGS } from "./state.js";
import { L } from "./i18n.js";

const MIMIC = { hallo: L("Stimme: »Hallo?«", "Voice: \u201CHello?\u201D"), hilfe: L("Stimme: »Hilfe!«", "Voice: \u201CHelp!\u201D"), name: L("Stimme ruft – fast wie deine", "Voice calling – almost like yours") };

/** Bezeichnung je Ton-Funktion; Funktion statt Text, wenn es von den Argumenten abhängt */
export const LABELS = {
  howl: L("Heulen", "Howling"),
  knock: L("Klopfen", "Knocking"),
  roar: L("Brüllen", "Roaring"),
  growl: L("Knurren", "Growling"),
  breath: L("Schweres Atmen", "Heavy breathing"),
  snap: L("Äste knacken", "Branches snapping"),
  thump: () => (G.progress?.heli && G.progress.heli.state !== "waiting" ? L("Rotorlärm", "Rotor noise") : L("Schwere Schritte", "Heavy footsteps")),
  mimicVoice: (pos, kind) => MIMIC[kind] || L("Stimme", "Voice"),
  footstepAt: L("Schritte im Takt mit deinen", "Footsteps in step with yours"),
  ghostRadio: L("Funkgerät: »Hier … Talbach …«", "Radio: \u201CTalbach … here …\u201D"),
  woodBang: L("Schläge gegen das Holz", "Blows against the wood"),
  crash: L("Krachen", "Crashing"),
  wolfHowl: L("Wolfsgeheul", "Wolves howling"),
  deerScream: L("Reh schreit", "Deer screaming"),
  trapSnap: L("Falle schnappt zu", "Trap snaps shut"),
  whoosh: L("Etwas fliegt auf dich zu!", "Something is flying at you!"),
  crowCaw: L("Krähen", "Crows"),
  thunder: L("Donner", "Thunder"),
};
/** gleiche Bezeichnung frühestens nach so vielen Sekunden erneut */
const REPEAT = { [L("Äste knacken", "Branches snapping")]: 4, [L("Schwere Schritte", "Heavy footsteps")]: 4, [L("Rotorlärm", "Rotor noise")]: 8, [L("Krähen", "Crows")]: 6, [L("Schritte im Takt mit deinen", "Footsteps in step with yours")]: 5, [L("Knurren", "Growling")]: 3 };

/** Richtung relativ zur Blickrichtung + Entfernungsstufe */
function where(pos) {
  if (!pos || pos.x === undefined) return "";
  const p = G.player.pos;
  const dx = pos.x - p.x, dz = pos.z - p.z, d = Math.hypot(dx, dz);
  if (d < 3) return null; // eigenes Geräusch (Klopfholz, Lockruf in der Hand …)
  // Winkel zur Blickrichtung (yaw: vorwärts = (-sin, -cos))
  let a = Math.atan2(-dx, -dz) - G.player.yaw;
  a = Math.atan2(Math.sin(a), Math.cos(a)); // -π..π, positiv = links
  const deg = (a * 180) / Math.PI;
  const dir = Math.abs(deg) < 30 ? L("vorne", "front") : Math.abs(deg) > 150 ? L("hinten", "behind") : (deg > 0 ? L("links", "left") : L("rechts", "right"));
  const side = Math.abs(deg) >= 30 && Math.abs(deg) <= 150 && Math.abs(deg) < 75 ? L("vorne ", "front ") : Math.abs(deg) > 105 && Math.abs(deg) <= 150 ? L("hinten ", "rear ") : "";
  const dist = d < 25 ? L("nah", "near") : d < 90 ? "" : L("fern", "far");
  return [side + dir, dist].filter(Boolean).join(" · ");
}

export class Captions {
  constructor(audio) {
    this.el = document.createElement("div");
    this.el.id = "captions";
    document.getElementById("hud").appendChild(this.el);
    this.last = {};
    for (const [fn, label] of Object.entries(LABELS)) {
      const orig = audio[fn];
      if (typeof orig !== "function") continue;
      audio[fn] = (...args) => {
        const r = orig.apply(audio, args);
        if (SETTINGS.captions && audio.ok && G.running && !G.simulating) {
          const text = typeof label === "function" ? label(...args) : label;
          const w = fn === "thunder" ? (args[0] < 1.2 ? L("nah", "near") : L("fern", "far")) : where(args[0]);
          if (w !== null) this.show(text, w);
        }
        return r;
      };
    }
  }

  show(text, w) {
    const now = performance.now() / 1000;
    if (now - (this.last[text] ?? -99) < (REPEAT[text] ?? 1.5)) return;
    this.last[text] = now;
    const d = document.createElement("div");
    d.className = "cap" + (/Stimme|Schritte im Takt|fliegt|Brüllen|Falle|Voice|in step|flying|Roaring|Trap/.test(text) ? " imp" : "");
    d.textContent = `[${text}${w ? " · " + w : ""}]`;
    this.el.appendChild(d);
    while (this.el.children.length > 3) this.el.firstChild.remove();
    setTimeout(() => d.classList.add("fade"), 3200);
    setTimeout(() => d.remove(), 4000);
  }
}
