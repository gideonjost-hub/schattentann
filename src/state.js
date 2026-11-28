// Gemeinsamer Spielzustand + Konfiguration (keine Imports -> keine Zyklen)

export const CFG = {
  SIZE: 800,
  HALF: 400,
  SEG: 256,
  WATER: -1.5,
  CAMP: { x: -60, z: 170 },
  LAIR: { x: 238, z: -238 },
  LAKE: { x: 110, z: 30, r: 62 },
  HUT: { x: -225, z: -165 },
  SECONDS_PER_HOUR: 40, // 16 Minuten pro Spieltag
  CAMP_SAFE_R: 30,
  START_TIME: 17.25,
};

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
};

/** 0 = Tag, 1 = tiefe Nacht */
export function nightFactor() {
  const t = G.time % 24;
  if (t >= 21 || t < 4.5) return 1;
  if (t >= 18.5) return (t - 18.5) / 2.5;
  if (t < 7) return 1 - (t - 4.5) / 2.5;
  return 0;
}

export function isNight() {
  return nightFactor() > 0.55;
}
