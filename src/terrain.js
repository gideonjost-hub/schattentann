// Höhenfeld des Waldes. heightAt() ist exakt gleich dem Terrain-Mesh.
import { makeNoise, fbm } from "./noise.js";
import { CFG } from "./state.js";
import { smoothstep, lerp } from "./util.js";

const n1 = makeNoise(9001);
const n2 = makeNoise(77);
const n3 = makeNoise(4242);
export const forestNoise = makeNoise(31337);

export const ROAD = [
  [CFG.CAMP.x + 2, CFG.CAMP.z + 30],
  [CFG.CAMP.x, CFG.CAMP.z],
  [-85, 118],
  [-122, 55],
  [-142, -20],
  [-186, -96],
  [CFG.HUT.x + 9, CFG.HUT.z + 12],
];

export function roadDist(x, z) {
  let best = 1e9;
  for (let i = 0; i < ROAD.length - 1; i++) {
    const [ax, az] = ROAD[i];
    const [bx, bz] = ROAD[i + 1];
    const dx = bx - ax, dz = bz - az;
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)));
    const d = Math.hypot(x - (ax + dx * t), z - (az + dz * t));
    if (d < best) best = d;
  }
  return best;
}

function baseHeight(x, z) {
  let h = fbm(n1, x * 0.0032, z * 0.0032, 5) * 22;
  h += fbm(n2, x * 0.0011, z * 0.0011, 2) * 20;
  const d = Math.max(Math.abs(x), Math.abs(z)) / CFG.HALF;
  h += smoothstep(0.7, 1.0, d) * (75 + 30 * n3(x * 0.01, z * 0.01));
  return h;
}

const CAMP_H = baseHeight(CFG.CAMP.x, CFG.CAMP.z);
const HUT_H = baseHeight(CFG.HUT.x, CFG.HUT.z);
// alle möglichen Höhlenplätze werden eingeebnet (welcher genutzt wird, entscheidet die Welt)
const LAIR_HS = CFG.LAIR_SPOTS.map((s) => baseHeight(s.x, s.z));

function flatten(h, x, z, c, ch, r0, r1) {
  const d = Math.hypot(x - c.x, z - c.z);
  if (d >= r1) return h;
  return lerp(h, ch, 1 - smoothstep(r0, r1, d));
}

/** weiches Maximum (k = Übergangsbreite in m) */
function smax(a, b, k) {
  const t = Math.max(k - Math.abs(a - b), 0) / k;
  return Math.max(a, b) + t * t * k * 0.25;
}

export function heightRaw(x, z) {
  let h = baseHeight(x, z);
  const L = CFG.LAKE;
  const dl = Math.hypot(x - L.x, z - L.z);
  // Rund um den See liegt das Grundrelief teils tief unter dem Wasserspiegel – dort würde die
  // Wasserfläche in der Luft hängen. Senke zu einer flachen Uferwiese knapp über dem Wasser anheben.
  if (dl < L.r * 3.4) {
    const floor = CFG.WATER + 0.6 + Math.max(0, dl - L.r * 1.25) * 0.06;
    h = lerp(h, smax(h, floor, 2.5), 1 - smoothstep(L.r * 2.3, L.r * 3.4, dl));
  }
  // Seebecken mit leicht unregelmäßiger Uferlinie
  const dn = dl + fbm(n3, x * 0.008, z * 0.008, 3) * 20 + fbm(n2, x * 0.03, z * 0.03, 2) * 5;
  if (dn < L.r * 1.5) h = lerp(h, CFG.WATER - 4.5, smoothstep(L.r * 1.5, L.r * 0.75, dn));
  h = flatten(h, x, z, CFG.CAMP, CAMP_H, 16, 46);
  h = flatten(h, x, z, CFG.HUT, HUT_H, 8, 26);
  CFG.LAIR_SPOTS.forEach((s, i) => { h = flatten(h, x, z, s, LAIR_HS[i], 9, 22); });
  const dr = roadDist(x, z);
  if (dr < 7) h -= (1 - smoothstep(1.5, 7, dr)) * 0.3;
  return h;
}

// --- Gitter, identisch zur PlaneGeometry-Triangulierung ---
const N = CFG.SEG;
const S = CFG.SIZE / N;
export const HEIGHTS = new Float32Array((N + 1) * (N + 1));
for (let iz = 0; iz <= N; iz++) {
  for (let ix = 0; ix <= N; ix++) {
    HEIGHTS[iz * (N + 1) + ix] = heightRaw(ix * S - CFG.HALF, iz * S - CFG.HALF);
  }
}

export function heightAt(x, z) {
  let fx = (x + CFG.HALF) / S;
  let fz = (z + CFG.HALF) / S;
  fx = Math.max(0, Math.min(N - 0.0001, fx));
  fz = Math.max(0, Math.min(N - 0.0001, fz));
  const ix = Math.floor(fx), iz = Math.floor(fz);
  const u = fx - ix, v = fz - iz;
  const W = N + 1;
  const ha = HEIGHTS[iz * W + ix];
  const hb = HEIGHTS[(iz + 1) * W + ix];
  const hc = HEIGHTS[(iz + 1) * W + ix + 1];
  const hd = HEIGHTS[iz * W + ix + 1];
  if (u + v < 1) return ha + (hd - ha) * u + (hb - ha) * v;
  return hc + (hb - hc) * (1 - u) + (hd - hc) * (1 - v);
}

export function normalAt(x, z, out) {
  const e = 0.6;
  const hx = heightAt(x + e, z) - heightAt(x - e, z);
  const hz = heightAt(x, z + e) - heightAt(x, z - e);
  out.set(-hx, 2 * e, -hz).normalize();
  return out;
}

export function slopeAt(x, z) {
  const e = 1.5;
  const hx = heightAt(x + e, z) - heightAt(x - e, z);
  const hz = heightAt(x, z + e) - heightAt(x, z - e);
  return Math.hypot(hx, hz) / (2 * e);
}

/** Wie dicht ist der Wald hier (0..1) */
export function forestDensity(x, z) {
  return smoothstep(-0.3, 0.35, forestNoise(x * 0.007 + 100, z * 0.007 - 40));
}

export function inLake(x, z, margin = 0) {
  const L = CFG.LAKE;
  if (Math.hypot(x - L.x, z - L.z) > L.r * 1.8) return false;
  return heightAt(x, z) < CFG.WATER + margin;
}

/** Wassertiefe an dieser Stelle (0 = trocken) */
export function waterDepth(x, z) {
  if (!inLake(x, z)) return 0;
  return CFG.WATER - heightAt(x, z);
}
