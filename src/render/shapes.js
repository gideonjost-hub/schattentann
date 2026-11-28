// Organische Grundformen für prozedurale Modelle (Tiere, Hände)
import * as THREE from "three";
import { lerp } from "../util.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const TAU = Math.PI * 2;


/**
 * Organische Röhre entlang einer Catmull-Rom-Kurve mit elliptischem Querschnitt.
 * spec: [[x, y, z, rx, ry], ...]  (rx = seitliche Breite, ry = Tiefe senkrecht dazu)
 */
export function tube(spec, radial = 10, perSeg = 4) {
  const curve = new THREE.CatmullRomCurve3(spec.map((s) => V(s[0], s[1], s[2])), false, "centripetal");
  const n = (spec.length - 1) * perSeg;
  const pos = [];
  const idx = [];
  const T = V(0, 0, 0), S = V(0, 0, 0), U = V(0, 0, 0), X = V(1, 0, 0), p = V(0, 0, 0);
  for (let i = 0; i <= n; i++) {
    const t = i / n;
    curve.getPoint(t, p);
    curve.getTangent(t, T).normalize();
    const f = t * (spec.length - 1), k = Math.min(spec.length - 2, Math.floor(f)), u = f - k;
    const e = (1 - Math.cos(u * Math.PI)) / 2;
    const rx = lerp(spec[k][3], spec[k + 1][3], e), ry = lerp(spec[k][4], spec[k + 1][4], e);
    S.copy(X).addScaledVector(T, -X.dot(T));
    if (S.lengthSq() < 1e-6) S.set(0, 0, 1);
    S.normalize();
    U.crossVectors(T, S);
    for (let j = 0; j < radial; j++) {
      const a = (j / radial) * TAU;
      pos.push(
        p.x + S.x * Math.cos(a) * rx + U.x * Math.sin(a) * ry,
        p.y + S.y * Math.cos(a) * rx + U.y * Math.sin(a) * ry,
        p.z + S.z * Math.cos(a) * rx + U.z * Math.sin(a) * ry,
      );
    }
  }
  for (let i = 0; i < n; i++) {
    for (let j = 0; j < radial; j++) {
      const a = i * radial + j, b = i * radial + ((j + 1) % radial);
      const c = b + radial, d = a + radial;
      idx.push(a, b, d, b, c, d);
    }
  }
  // Deckel
  const c0 = pos.length / 3;
  const p0 = curve.getPoint(0), p1 = curve.getPoint(1);
  pos.push(p0.x, p0.y, p0.z, p1.x, p1.y, p1.z);
  const last = n * radial;
  for (let j = 0; j < radial; j++) {
    const j1 = (j + 1) % radial;
    idx.push(c0, j1, j);
    idx.push(c0 + 1, last + j, last + j1);
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  return geo;
}

export function ellipsoid(x, y, z, rx, ry, rz, seg = 10) {
  return new THREE.SphereGeometry(1, seg, Math.max(6, seg - 2)).scale(rx, ry, rz).translate(x, y, z);
}

