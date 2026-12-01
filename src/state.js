// Gemeinsamer Spielzustand + Konfiguration (keine Imports -> keine Zyklen)

export const CFG = {
  SIZE: 800,
  HALF: 400,
  SEG: 256,
  WATER: -1.5,
  CAMP: { x: -60, z: 170 },
  // Höhle: einer von vier Plätzen am Fuß der Berge, je Welt (world.setLair); CFG.LAIR wird dabei umgesetzt
  LAIR_SPOTS: [
    { x: 238, z: -238, dir: "Nordosten" },
    { x: 0, z: -322, dir: "Norden" },
    { x: 326, z: 8, dir: "Osten" },
    { x: 292, z: 188, dir: "Südosten" },
  ],
  LAIR: { x: 238, z: -238, dir: "Nordosten", index: 0 },
  LAKE: { x: 110, z: 30, r: 62 },
  HUT: { x: -225, z: -165 },
  SECONDS_PER_HOUR: 40, // 16 Minuten pro Spieltag
  CAMP_SAFE_R: 30,
  START_TIME: 12.0, // Mittag: Zeit, sich bei Tageslicht zu orientieren
  SUNRISE: 6.0,
  SUNSET: 19.5,
};

/** Schwierigkeitsgrade: Schaden an dir, Leben der Kreatur, Feuerverbrauch, Beweis-Schwellen der Phasen, Angriffspause */
export const DIFFS = {
  wanderer: { name: "Wanderer", desc: "Mehr Luft zum Erkunden: weniger Schaden, Feuer hält länger, es wird später aggressiv.", dmg: 0.65, hp: 0.8, fire: 0.8, phase: 5, cool: 1.3 },
  jaeger: { name: "Jäger", desc: "So ist es gedacht.", dmg: 1, hp: 1, fire: 1, phase: 0, cool: 1 },
  albtraum: { name: "Albtraum", desc: "Es trifft härter, hält mehr aus und wird früher wütend. Das Feuer frisst Holz.", dmg: 1.35, hp: 1.25, fire: 1.2, phase: -3, cool: 0.75 },
};

/** Spieler-Einstellungen (Start-/Pausemenü), gespeichert in localStorage */
export const SETTINGS = { sens: 1, fov: 72, invertY: false, captions: false };
try { Object.assign(SETTINGS, JSON.parse(localStorage.getItem("schattentann.settings") || "{}")); } catch {}
export function saveSettings() {
  try { localStorage.setItem("schattentann.settings", JSON.stringify(SETTINGS)); } catch {}
}

export const G = {
  // Systeme (werden in main.js gesetzt)
  scene: null,
  camera: null,
  renderer: null,
  player: null,
  creature: null,
  items: null,
  clues: null,
  wildlife: null,
  audio: null,
  hud: null,
  sky: null,
  world: null,

  // Zustand
  time: CFG.START_TIME,
  day: 1,
  nights: 0,
  running: false,
  over: false,
  overlay: null, // 'map' | 'journal' | 'read' | null
  evidence: 0,
  evidenceLog: [], // {text, points, time}
  photos: [], // dataURLs
  camShots: [], // {url, label}
  placed: [], // platzierte Objekte (Wildkamera, Falle, Köder)
  flares: [],
  noiseEvents: [],
  crateReadyDay: 1,
  readHut: false,
  stats: { shots: 0, hits: 0, photos: 0, sightings: 0 },
  diff: "jaeger",
  D: DIFFS.jaeger,
  seed: 777, // Verteilung der Spuren (pro neuem Spiel zufällig)
};

/** 0 = Tag, 1 = tiefe Nacht. Abenddämmerung 19:00–22:00, Morgen 4:30–6:30 (weich, kein harter Sprung) */
export function nightFactor() {
  const t = G.time % 24;
  const ss = (a, b, x) => { const k = Math.min(1, Math.max(0, (x - a) / (b - a))); return k * k * (3 - 2 * k); };
  if (t >= 12) return ss(19.0, 22.0, t);
  return 1 - ss(4.5, 6.5, t);
}

export function isNight() {
  return nightFactor() > 0.55;
}
