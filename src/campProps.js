// Detailliertere Camp-Objekte: Firstzelt mit Stoffbahnen und Retro-Wohnwagen-Aufbau
import * as THREE from "three";
import { hash3, smoothstep } from "./util.js";

const C = (h) => new THREE.Color(h);

/** Vertexfarben über eine Funktion (Position, Normale) -> Color */
function paintFn(geo, fn) {
  const P = geo.attributes.position, N = geo.attributes.normal;
  const col = new Float32Array(P.count * 3);
  const p = new THREE.Vector3(), n = new THREE.Vector3();
  for (let i = 0; i < P.count; i++) {
    p.fromBufferAttribute(P, i);
    n.fromBufferAttribute(N, i);
    const c = fn(p, n);
    const k = 0.95 + hash3(p.x * 7.1, p.y * 7.1, p.z * 7.1) * 0.1;
    col[i * 3] = c.r * k; col[i * 3 + 1] = c.g * k; col[i * 3 + 2] = c.b * k;
  }
  geo.setAttribute("color", new THREE.BufferAttribute(col, 3));
  return geo;
}

function shadowed(m) {
  m.castShadow = true;
  m.receiveShadow = true;
  return m;
}

// ---------------------------------------------------------------- Zelt

/** Stoffbahn zwischen Boden (u=0) und First (u=1), entlang z; durchhängend */
function roofPanel(side, W, H, L, seg = 10) {
  const pos = [], idx = [];
  for (let j = 0; j <= seg; j++) {
    const v = j / seg;
    for (let i = 0; i <= seg; i++) {
      const u = i / seg;
      let x = side * (W / 2) * (1 - u), y = H * u, z = (v - 0.5) * L;
      // Durchhängen nach innen (zwischen den Stangen und zwischen Boden und First)
      const sag = 0.09 * Math.sin(Math.PI * u) * (0.55 + 0.45 * Math.sin(Math.PI * v));
      const nx = side * H, ny = W / 2; // Flächennormale (unnormiert)
      const nl = Math.hypot(nx, ny);
      x -= (nx / nl) * sag; y -= (ny / nl) * sag;
      // Saum am Boden leicht ausgestellt
      if (u < 0.06) x += side * 0.04 * (1 - u / 0.06);
      pos.push(x, y, z);
    }
  }
  for (let j = 0; j < seg; j++) for (let i = 0; i < seg; i++) {
    const a = j * (seg + 1) + i, b = a + 1, c = a + seg + 1, d = c + 1;
    if (side > 0) idx.push(a, c, b, b, c, d); else idx.push(a, b, c, b, d, c);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}

function tri(a, b, c) {
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute([...a, ...b, ...c], 3));
  g.computeVertexNormals();
  return g;
}

export function buildTent() {
  const W = 2.3, H = 1.55, L = 2.5;
  const g = new THREE.Group();
  const fabric = new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide });
  const base = C(0x58653a), dirty = C(0x3b3a28), light = C(0x6f7a48);
  const fabricCol = (p) => base.clone().lerp(light, smoothstep(0.6, 1.5, p.y) * 0.5).lerp(dirty, smoothstep(0.35, 0.0, p.y) * 0.7);
  for (const side of [-1, 1]) g.add(shadowed(new THREE.Mesh(paintFn(roofPanel(side, W, H, L), fabricCol), fabric)));

  // Giebel hinten geschlossen, vorne halb geöffnete Tür mit dunklem Innenraum
  const zb = -L / 2, zf = L / 2;
  g.add(shadowed(new THREE.Mesh(paintFn(tri([-W / 2, 0, zb], [0, H, zb], [W / 2, 0, zb]), fabricCol), fabric)));
  g.add(shadowed(new THREE.Mesh(paintFn(tri([-W / 2, 0, zf], [0, 0, zf], [0, H, zf]), fabricCol), fabric)));
  const inside = new THREE.Mesh(tri([0, 0, zf - 0.05], [W / 2, 0, zf - 0.05], [0, H, zf - 0.05]), new THREE.MeshLambertMaterial({ color: 0x0b0c08, side: THREE.DoubleSide }));
  g.add(inside);
  // aufgerollte Türbahn an der Seite
  const roll = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.08, 1.45, 8), new THREE.MeshLambertMaterial({ color: 0x4f5a33 })));
  roll.position.set(W * 0.27, H * 0.45, zf + 0.04);
  roll.rotation.z = Math.atan2(W / 2, H) * 0.98;
  g.add(roll);
  // Reißverschluss-Naht
  const zip = new THREE.Mesh(new THREE.BoxGeometry(0.025, H * 0.98, 0.02), new THREE.MeshLambertMaterial({ color: 0x2a2c20 }));
  zip.position.set(0, H / 2, zf + 0.012);
  g.add(zip);

  // Stangen und Firststange
  const poleMat = new THREE.MeshLambertMaterial({ color: 0x6b6a62 });
  for (const z of [zb - 0.04, zf + 0.04]) {
    const p = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.018, 0.018, H + 0.12, 6), poleMat));
    p.position.set(0, (H + 0.12) / 2, z);
    g.add(p);
  }
  const ridge = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.02, 0.02, L + 0.12, 6), poleMat));
  ridge.rotation.x = Math.PI / 2;
  ridge.position.set(0, H + 0.01, 0);
  g.add(ridge);

  // Bodenplane
  const sheet = new THREE.Mesh(new THREE.PlaneGeometry(W + 0.3, L + 0.5).rotateX(-Math.PI / 2), new THREE.MeshLambertMaterial({ color: 0x2c3326 }));
  sheet.position.y = 0.015;
  sheet.receiveShadow = true;
  g.add(sheet);

  // Spannleinen + Heringe
  const pts = [];
  const pegs = [];
  const top = [[0, H + 0.06, zb - 0.05, 0, 0, zb - 1.3], [0, H + 0.06, zf + 0.05, 0, 0, zf + 1.3]];
  for (const z of [-0.8, 0, 0.8]) for (const s of [-1, 1]) top.push([s * W * 0.3, H * 0.62, z, s * (W / 2 + 0.9), 0, z]);
  for (const [ax, ay, az, bx, by, bz] of top) {
    pts.push(ax, ay, az, bx, by + 0.08, bz);
    pegs.push([bx, bz]);
  }
  const lineGeo = new THREE.BufferGeometry();
  lineGeo.setAttribute("position", new THREE.Float32BufferAttribute(pts, 3));
  g.add(new THREE.LineSegments(lineGeo, new THREE.LineBasicMaterial({ color: 0x4a463a })));
  const pegMat = new THREE.MeshLambertMaterial({ color: 0x8c8c84 });
  for (const [x, z] of pegs) {
    const peg = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.006, 0.16, 5), pegMat);
    peg.position.set(x, 0.05, z);
    peg.rotation.z = Math.sign(x || 0.0001) * 0.3;
    g.add(peg);
  }
  return g;
}

// ---------------------------------------------------------------- Wohnwagen-Aufbau

/** Abgerundeter Wohnwagen-Körper (Seitenprofil extrudiert), mit Zierstreifen und Schürze */
export function trailerBody() {
  const len = 6.6, y0 = 1.05, y1 = 3.02, half = len / 2;
  const rf = 0.95, rb = 0.55, rbot = 0.14; // Radien vorne oben, hinten oben, unten
  const s = new THREE.Shape();
  s.moveTo(-half + rbot, y0);
  s.lineTo(half - rbot, y0);
  s.quadraticCurveTo(half, y0, half, y0 + rbot);
  s.lineTo(half, y1 - rb);
  s.quadraticCurveTo(half, y1, half - rb, y1);
  s.lineTo(-half + rf, y1);
  s.quadraticCurveTo(-half, y1, -half - 0.05, y1 - rf);
  s.lineTo(-half, y0 + rbot);
  s.quadraticCurveTo(-half, y0, -half + rbot, y0);
  const geo = new THREE.ExtrudeGeometry(s, { depth: 2.22, bevelEnabled: true, bevelThickness: 0.05, bevelSize: 0.05, bevelSegments: 3, curveSegments: 10 });
  geo.translate(0, 0, -1.11);
  const cream = C(0xdcd3bb), red = C(0x7b3a22), skirt = C(0x5a564e), roof = C(0xb9b39f);
  paintFn(geo, (p, n) => {
    if (p.y < y0 + 0.1) return skirt;
    if (p.y > 1.24 && p.y < 1.56) return red;
    if (p.y > 1.64 && p.y < 1.7) return red;
    if (n.y > 0.7) return roof;
    // leichte Schmutzfahnen unter den Fenstern
    return cream.clone().lerp(C(0x9d9580), smoothstep(1.9, 1.3, p.y) * 0.25 * (0.5 + 0.5 * Math.sin(p.x * 3.1)));
  });
  return shadowed(new THREE.Mesh(geo, new THREE.MeshLambertMaterial({ vertexColors: true })));
}

/** Kleinteile am Wohnwagen: Fensterrahmen, Dachluke, Deichsel, Stützen, Gasflasche */
export function trailerDetails(windowBoxes) {
  const g = new THREE.Group();
  const frame = new THREE.MeshLambertMaterial({ color: 0x8e8a80 });
  for (const [w, h, d, x, y, z] of windowBoxes) {
    const f = shadowed(new THREE.Mesh(new THREE.BoxGeometry(w + 0.12, h + 0.12, d + 0.02), frame));
    f.position.set(x, y, z - Math.sign(z) * 0.01);
    if (Math.abs(x) > 3) f.position.x = x - Math.sign(x) * 0.01;
    g.add(f);
  }
  const vent = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.6, 0.12, 0.6), new THREE.MeshLambertMaterial({ color: 0xa8a497 })));
  vent.position.set(0.8, 3.12, 0);
  g.add(vent);
  // Deichsel (A-Rahmen) + Stützrad
  const steel = new THREE.MeshLambertMaterial({ color: 0x2f2f2e });
  for (const s of [-1, 1]) {
    const bar = shadowed(new THREE.Mesh(new THREE.BoxGeometry(1.6, 0.09, 0.09), steel));
    bar.position.set(-4.0, 0.72, s * 0.45);
    bar.rotation.y = s * 0.5;
    g.add(bar);
  }
  const jack = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, 0.7, 6), steel));
  jack.position.set(-4.6, 0.38, 0);
  g.add(jack);
  const jw = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.1, 0.06, 10), steel));
  jw.rotation.x = Math.PI / 2;
  jw.position.set(-4.6, 0.1, 0);
  g.add(jw);
  // Gasflasche am Bug
  const gas = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.17, 0.17, 0.55, 10), new THREE.MeshLambertMaterial({ color: 0x9a3a22 })));
  gas.position.set(-3.85, 1.0, 0);
  g.add(gas);
  // Ecken-Stützen
  for (const x of [-3.0, 3.0]) for (const z of [-0.95, 0.95]) {
    const leg = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.95, 0.06), steel));
    leg.position.set(x, 0.55, z);
    leg.rotation.z = Math.sign(x) * 0.35;
    g.add(leg);
  }
  // Radkasten
  for (const z of [-1.12, 1.12]) {
    const arch = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.55, 0.55, 0.06, 16, 1, false, 0, Math.PI), new THREE.MeshLambertMaterial({ color: 0x1c1b19 })));
    arch.rotation.set(Math.PI / 2, 0, Math.PI / 2);
    arch.position.set(0, 0.95, z * 1.0);
    g.add(arch);
  }
  return g;
}
