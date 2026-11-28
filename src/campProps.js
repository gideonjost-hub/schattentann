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

// ---------------------------------------------------------------- Pickup

/** Alter Pickup: extrudierte Kabine + Motorhaube, offene Ladefläche, Räder mit Felgen, Lichter. Vorne = +x */
export function buildPickup() {
  const g = new THREE.Group();
  const red = C(0x5d241b), dirt = C(0x3a2a20);
  const paint = (p) => red.clone().lerp(dirt, smoothstep(0.95, 0.55, p.y) * 0.6);
  const paintMat = new THREE.MeshLambertMaterial({ vertexColors: true });

  // Kabine + Motorhaube (Seitenprofil)
  const s = new THREE.Shape();
  s.moveTo(-0.2, 0.6);
  s.lineTo(2.3, 0.6);
  s.quadraticCurveTo(2.45, 0.6, 2.45, 0.78);
  s.lineTo(2.45, 1.25);
  s.quadraticCurveTo(2.43, 1.43, 2.22, 1.46);
  s.lineTo(1.05, 1.5);
  s.lineTo(0.62, 2.2);
  s.quadraticCurveTo(0.55, 2.27, 0.42, 2.27);
  s.lineTo(-0.05, 2.27);
  s.quadraticCurveTo(-0.2, 2.27, -0.2, 2.1);
  s.lineTo(-0.2, 0.6);
  const cab = new THREE.ExtrudeGeometry(s, { depth: 1.72, bevelEnabled: true, bevelThickness: 0.06, bevelSize: 0.05, bevelSegments: 3, curveSegments: 8 });
  cab.translate(0, 0, -0.86);
  g.add(shadowed(new THREE.Mesh(paintFn(cab, paint), paintMat)));

  // Scheiben (dunkles Glas)
  const glass = new THREE.MeshLambertMaterial({ color: 0x10161a });
  const ws = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.03, 0.78, 1.5), glass));
  ws.position.set(0.85, 1.86, 0);
  ws.rotation.z = Math.atan2(0.43, 0.7);
  g.add(ws);
  for (const z of [-0.93, 0.93]) {
    const sw = new THREE.Mesh(new THREE.BoxGeometry(0.75, 0.52, 0.02), glass);
    sw.position.set(0.28, 1.88, z);
    g.add(sw);
  }
  const rw = new THREE.Mesh(new THREE.BoxGeometry(0.02, 0.4, 1.3), glass);
  rw.position.set(-0.27, 1.95, 0);
  g.add(rw);

  // Ladefläche (offen)
  const bedMat = new THREE.MeshLambertMaterial({ vertexColors: true });
  const bedBox = (w, h, d, x, y, z) => {
    const b = paintFn(new THREE.BoxGeometry(w, h, d), (p) => paint({ y: p.y + y }));
    const m = shadowed(new THREE.Mesh(b, bedMat));
    m.position.set(x, y, z);
    return m;
  };
  g.add(bedBox(2.25, 0.42, 1.78, -1.35, 0.8, 0)); // Unterbau
  g.add(bedBox(2.25, 0.5, 0.07, -1.35, 1.25, 0.87));
  g.add(bedBox(2.25, 0.5, 0.07, -1.35, 1.25, -0.87));
  g.add(bedBox(0.07, 0.5, 1.8, -2.45, 1.25, 0)); // Heckklappe
  const floor = shadowed(new THREE.Mesh(new THREE.BoxGeometry(2.2, 0.04, 1.68), new THREE.MeshLambertMaterial({ color: 0x2b2622 })));
  floor.position.set(-1.35, 1.03, 0);
  g.add(floor);
  // etwas Ladung: Plane über einem Bündel + Kanister
  const tarp = shadowed(new THREE.Mesh(new THREE.SphereGeometry(0.5, 10, 6, 0, Math.PI * 2, 0, Math.PI / 2), new THREE.MeshLambertMaterial({ color: 0x3d4a33 })));
  tarp.scale.set(1.2, 0.55, 0.9);
  tarp.position.set(-1.6, 1.05, -0.2);
  g.add(tarp);
  const can = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.2, 0.36, 0.32), new THREE.MeshLambertMaterial({ color: 0x6a5a22 })));
  can.position.set(-0.7, 1.23, 0.5);
  g.add(can);

  // Stoßstangen, Grill, Lichter, Spiegel
  const chrome = new THREE.MeshLambertMaterial({ color: 0x8a8a86 });
  const bump = (x) => { const b = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.16, 1.9), chrome)); b.position.set(x, 0.62, 0); g.add(b); };
  bump(2.53); bump(-2.52);
  const grille = new THREE.Mesh(new THREE.BoxGeometry(0.04, 0.34, 1.0), new THREE.MeshLambertMaterial({ color: 0x1a1a18 }));
  grille.position.set(2.5, 1.0, 0);
  g.add(grille);
  for (let i = 0; i < 5; i++) {
    const bar = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.025, 0.98), chrome);
    bar.position.set(2.52, 0.86 + i * 0.07, 0);
    g.add(bar);
  }
  const lamp = new THREE.MeshLambertMaterial({ color: 0xd8d2b0, emissive: 0x2a2614 });
  for (const z of [-0.66, 0.66]) {
    const hl = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.11, 0.06, 12), lamp);
    hl.rotation.z = Math.PI / 2;
    hl.position.set(2.5, 1.12, z);
    g.add(hl);
    const tl = new THREE.Mesh(new THREE.BoxGeometry(0.04, 0.16, 0.1), new THREE.MeshLambertMaterial({ color: 0x6a1410 }));
    tl.position.set(-2.5, 1.3, z * 1.25);
    g.add(tl);
    const mirror = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.16, 0.1), chrome));
    mirror.position.set(0.95, 1.65, Math.sign(z) * 1.02);
    g.add(mirror);
  }

  // Räder: Reifen + Felge + Radlauf
  const tire = new THREE.MeshLambertMaterial({ color: 0x161616 });
  const rim = new THREE.MeshLambertMaterial({ color: 0x777670 });
  const archMat = new THREE.MeshLambertMaterial({ color: 0x0e0d0c, side: THREE.DoubleSide });
  for (const x of [-1.5, 1.55]) for (const z of [-0.9, 0.9]) {
    const t = shadowed(new THREE.Mesh(new THREE.CylinderGeometry(0.42, 0.42, 0.28, 16), tire));
    t.rotation.x = Math.PI / 2;
    t.position.set(x, 0.42, z);
    g.add(t);
    const r = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.22, 0.3, 12), rim);
    r.rotation.x = Math.PI / 2;
    r.position.set(x, 0.42, z * 1.01);
    g.add(r);
    const arch = new THREE.Mesh(new THREE.CircleGeometry(0.52, 16, 0, Math.PI), archMat);
    arch.position.set(x, 0.45, Math.sign(z) * 0.925);
    g.add(arch);
  }
  return g;
}

// ---------------------------------------------------------------- Ausrüstungskiste

/** Holzkiste aus Brettern mit Metallecken, Scharnieren, Verschluss und Seilgriffen. Maße ca. 1,3 × 0,7 × 0,75 */
export function buildCrate() {
  const g = new THREE.Group();
  const W = 1.3, H = 0.7, D = 0.75;
  const rnd = (() => { let s = 7; return () => ((s = (s * 16807) % 2147483647) / 2147483647); })();
  const boardMat = () => new THREE.MeshLambertMaterial({ color: new THREE.Color(0x4a5232).multiplyScalar(0.85 + rnd() * 0.3) });
  const board = (w, h, d, x, y, z) => { const m = shadowed(new THREE.Mesh(new THREE.BoxGeometry(w, h, d), boardMat())); m.position.set(x, y, z); g.add(m); };
  // Seitenwände aus je 3 Brettern mit schmalen Fugen
  const n = 3, bh = (H - 0.08) / n;
  for (let i = 0; i < n; i++) {
    const y = 0.04 + bh * (i + 0.5);
    board(W, bh - 0.012, 0.03, 0, y, D / 2 - 0.015);
    board(W, bh - 0.012, 0.03, 0, y, -D / 2 + 0.015);
    board(0.03, bh - 0.012, D - 0.06, W / 2 - 0.015, y, 0);
    board(0.03, bh - 0.012, D - 0.06, -W / 2 + 0.015, y, 0);
  }
  board(W - 0.06, 0.03, D - 0.06, 0, 0.04, 0); // Boden (Innenseite)
  const dark = new THREE.MeshLambertMaterial({ color: 0x1c1d18 });
  const inner = new THREE.Mesh(new THREE.BoxGeometry(W - 0.07, H - 0.1, D - 0.07), dark);
  inner.position.y = H / 2;
  g.add(inner);
  // Deckel (leicht überstehend) mit Querleisten
  board(W + 0.04, 0.05, D + 0.04, 0, H + 0.02, 0);
  for (const x of [-0.42, 0.42]) board(0.08, 0.025, D + 0.04, x, H + 0.06, 0);
  // Kufen unten
  for (const x of [-0.45, 0.45]) board(0.1, 0.06, D, x, 0.01, 0);
  // Metallecken
  const metal = new THREE.MeshLambertMaterial({ color: 0x3c3c38 });
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) for (const y of [0.08, H - 0.04]) {
    const c = shadowed(new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.09, 0.09), metal));
    c.position.set(sx * (W / 2 - 0.035), y, sz * (D / 2 - 0.035));
    g.add(c);
  }
  // Scharniere hinten, Verschluss vorne
  for (const x of [-0.4, 0.4]) {
    const h = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.08, 0.02), metal);
    h.position.set(x, H - 0.02, -D / 2 - 0.012);
    g.add(h);
  }
  const latch = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.14, 0.025), metal);
  latch.position.set(0, H - 0.06, D / 2 + 0.014);
  g.add(latch);
  const lock = new THREE.Mesh(new THREE.TorusGeometry(0.03, 0.008, 5, 10), new THREE.MeshLambertMaterial({ color: 0x8a7a40 }));
  lock.position.set(0, H - 0.14, D / 2 + 0.03);
  g.add(lock);
  // Seilgriffe an den Stirnseiten
  const rope = new THREE.MeshLambertMaterial({ color: 0x8a7650 });
  for (const sx of [-1, 1]) {
    const r = new THREE.Mesh(new THREE.TorusGeometry(0.09, 0.015, 5, 12, Math.PI), rope);
    r.rotation.set(0, Math.PI / 2, Math.PI);
    r.position.set(sx * (W / 2 + 0.02), H * 0.62, 0);
    g.add(r);
  }
  // Schablonen-Markierung (helle Balken als angedeutete Schrift)
  const stencil = new THREE.MeshLambertMaterial({ color: 0xb8b090 });
  for (let i = 0; i < 4; i++) {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(0.07 + (i % 2) * 0.03, 0.09), stencil);
    m.position.set(-0.2 + i * 0.12, 0.3, D / 2 + 0.002);
    g.add(m);
  }
  return g;
}
