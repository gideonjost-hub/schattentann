// Untertitel für Geräusche (Einstellung „Untertitel“): wichtige Geräusche der Welt als Text mit Richtung
// und Entfernung, z. B. „[Klopfen · vorne links · fern]“. Hängt sich zentral an das Ton-System (audio.js),
// damit nicht jede Auslöse-Stelle angefasst werden muss. Eigene Geräusche (Schüsse, Schritte) bleiben stumm.
import { G, SETTINGS } from "./state.js";

const MIMIC = { hallo: "Stimme: »Hallo?«", hilfe: "Stimme: »Hilfe!«", name: "Stimme ruft – fast wie deine" };

/** Bezeichnung je Ton-Funktion; Funktion statt Text, wenn es von den Argumenten abhängt */
export const LABELS = {
  howl: "Heulen",
  knock: "Klopfen",
  roar: "Brüllen",
  growl: "Knurren",
  breath: "Schweres Atmen",
  snap: "Äste knacken",
  thump: () => (G.progress?.heli && G.progress.heli.state !== "waiting" ? "Rotorlärm" : "Schwere Schritte"),
  mimicVoice: (pos, kind) => MIMIC[kind] || "Stimme",
  footstepAt: "Schritte im Takt mit deinen",
  ghostRadio: "Funkgerät: »Hier … Talbach …«",
  woodBang: "Schläge gegen das Holz",
  crash: "Krachen",
  wolfHowl: "Wolfsgeheul",
  deerScream: "Reh schreit",
  trapSnap: "Falle schnappt zu",
  whoosh: "Etwas fliegt auf dich zu!",
  crowCaw: "Krähen",
  thunder: "Donner",
};
/** gleiche Bezeichnung frühestens nach so vielen Sekunden erneut */
const REPEAT = { "Äste knacken": 4, "Schwere Schritte": 4, "Rotorlärm": 8, "Krähen": 6, "Schritte im Takt mit deinen": 5, "Knurren": 3 };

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
  const dir = Math.abs(deg) < 30 ? "vorne" : Math.abs(deg) > 150 ? "hinten" : (deg > 0 ? "links" : "rechts");
  const side = Math.abs(deg) >= 30 && Math.abs(deg) <= 150 && Math.abs(deg) < 75 ? "vorne " : Math.abs(deg) > 105 && Math.abs(deg) <= 150 ? "hinten " : "";
  const dist = d < 25 ? "nah" : d < 90 ? "" : "fern";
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
          const w = fn === "thunder" ? (args[0] < 1.2 ? "nah" : "fern") : where(args[0]);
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
    d.className = "cap" + (/Stimme|Schritte im Takt|fliegt|Brüllen|Falle/.test(text) ? " imp" : "");
    d.textContent = `[${text}${w ? " · " + w : ""}]`;
    this.el.appendChild(d);
    while (this.el.children.length > 3) this.el.firstChild.remove();
    setTimeout(() => d.classList.add("fade"), 3200);
    setTimeout(() => d.remove(), 4000);
  }
}
