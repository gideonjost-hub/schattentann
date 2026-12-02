// Begehbarer Forst-Bauwagen: Bretterwände, Bogendach, Tür mit Treppe, Innenraum mit Funkstation,
// Kamera-Monitoren (zeigen live die Wildkameras), Pritsche, Ofen, Pinnwand. Draußen ein Antennenmast.
// Lokale Koordinaten: x = Länge (-3..3), z = Breite (-1.25..1.25, Tür auf +z), y = 0 am Boden.
import * as THREE from "three";
import { mulberry32 } from "./util.js";
import { L as tr } from "./i18n.js"; // L ist hier schon die Wagenlänge

export const CABIN = {
  L: 6.0, W: 2.5, FY: 0.5, EAVE: 2.7, RISE: 0.32, T: 0.07,
  door: { x0: -2.05, x1: -1.2, h: 1.95 },
};
const { L, W, FY, EAVE, RISE, T } = CABIN;
const HL = L / 2, HW = W / 2;

const lam = (c, e = {}) => new THREE.MeshLambertMaterial({ color: c, ...e });
function mesh(geo, mat, x = 0, y = 0, z = 0, shadow = true) {
  const m = new THREE.Mesh(geo, mat);
  m.position.set(x, y, z);
  if (shadow) { m.castShadow = true; m.receiveShadow = true; }
  return m;
}
const box = (w, h, d, mat, x, y, z, shadow = true) => mesh(new THREE.BoxGeometry(w, h, d), mat, x, y, z, shadow);
const cyl = (r0, r1, h, mat, seg, x, y, z) => mesh(new THREE.CylinderGeometry(r0, r1, h, seg), mat, x, y, z);

// ---------------------------------------------------------------- Texturen (Canvas)
function canvasTex(w, h, draw, repeat = true) {
  const c = document.createElement("canvas");
  c.width = w; c.height = h;
  draw(c.getContext("2d"), w, h);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  if (repeat) t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = 4;
  return t;
}

/** Bretter: vertical = senkrechte Bretter (außen), sonst waagerecht (innen). 1 Textur = 1,6 m */
export function plankTex(base, seed, vertical, worn = 0) {
  const rnd = mulberry32(seed);
  return canvasTex(256, 256, (g, w, h) => {
    const n = 8, bw = w / n;
    const c = new THREE.Color(base);
    for (let i = 0; i < n; i++) {
      const k = 0.82 + rnd() * 0.3;
      g.fillStyle = `rgb(${(c.r * 255 * k) | 0},${(c.g * 255 * k) | 0},${(c.b * 255 * k) | 0})`;
      if (vertical) g.fillRect(i * bw, 0, bw, h); else g.fillRect(0, i * bw, w, bw);
      // Maserung
      for (let j = 0; j < 14; j++) {
        g.strokeStyle = `rgba(0,0,0,${0.04 + rnd() * 0.07})`;
        g.lineWidth = 0.6 + rnd();
        g.beginPath();
        const o = i * bw + rnd() * bw;
        if (vertical) { g.moveTo(o, 0); g.bezierCurveTo(o + rnd() * 4 - 2, h * 0.3, o + rnd() * 4 - 2, h * 0.7, o + rnd() * 3 - 1.5, h); }
        else { g.moveTo(0, o); g.bezierCurveTo(w * 0.3, o + rnd() * 4 - 2, w * 0.7, o + rnd() * 4 - 2, w, o + rnd() * 3 - 1.5); }
        g.stroke();
      }
      // Fuge
      g.fillStyle = "rgba(10,8,5,0.75)";
      if (vertical) g.fillRect(i * bw, 0, 2, h); else g.fillRect(0, i * bw, w, 2);
      // Astlöcher
      if (rnd() < 0.5) {
        const x = vertical ? i * bw + bw * (0.3 + rnd() * 0.4) : rnd() * w, y = vertical ? rnd() * h : i * bw + bw * (0.3 + rnd() * 0.4);
        g.fillStyle = "rgba(30,20,10,0.5)";
        g.beginPath(); g.ellipse(x, y, 2.5, 4, vertical ? 0 : Math.PI / 2, 0, 7); g.fill();
      }
    }
    // abgeblätterte Farbe / Verwitterung
    for (let i = 0; i < worn * 260; i++) {
      g.fillStyle = rnd() < 0.5 ? `rgba(120,105,80,${0.15 + rnd() * 0.3})` : `rgba(0,0,0,${0.05 + rnd() * 0.1})`;
      g.fillRect(rnd() * w, rnd() * h, 2 + rnd() * 9, 1 + rnd() * 4);
    }
  });
}

/** Pinnwand: Karte, Fotos, rote Fäden – angedeutete Ermittlungsarbeit */
function corkTex() {
  const rnd = mulberry32(5);
  return canvasTex(256, 160, (g, w, h) => {
    g.fillStyle = "#8a6a44"; g.fillRect(0, 0, w, h);
    for (let i = 0; i < 900; i++) { g.fillStyle = `rgba(${rnd() < 0.5 ? "60,40,20" : "170,140,100"},0.25)`; g.fillRect(rnd() * w, rnd() * h, 1.5, 1.5); }
    // Karte
    g.fillStyle = "#d8cfae"; g.fillRect(14, 14, 120, 90);
    g.strokeStyle = "rgba(60,90,50,0.6)"; g.lineWidth = 1;
    for (let i = 0; i < 9; i++) { g.beginPath(); g.ellipse(74, 59, 10 + i * 6, 6 + i * 4.5, 0.3, 0, 7); g.stroke(); }
    g.fillStyle = "rgba(60,100,140,0.7)"; g.beginPath(); g.ellipse(100, 50, 16, 11, 0, 0, 7); g.fill(); // See
    g.strokeStyle = "#7a5a30"; g.lineWidth = 2; g.beginPath(); g.moveTo(20, 96); g.lineTo(50, 70); g.lineTo(44, 30); g.stroke();
    g.fillStyle = "#b02020"; for (const [x, y] of [[40, 44], [92, 30], [118, 84], [70, 80]]) { g.beginPath(); g.arc(x, y, 3, 0, 7); g.fill(); }
    // Fotos
    const photos = [[150, 12], [200, 22], [156, 84], [206, 92]];
    for (const [x, y] of photos) {
      g.fillStyle = "#e8e4da"; g.fillRect(x, y, 40, 48);
      g.fillStyle = `rgb(${30 + rnd() * 30},${38 + rnd() * 30},${30 + rnd() * 20})`; g.fillRect(x + 4, y + 4, 32, 32);
      g.fillStyle = "#111"; g.fillRect(x + 14 + rnd() * 8, y + 10, 5, 18); // dunkle Gestalt
    }
    g.strokeStyle = "#c01818"; g.lineWidth = 1.2;
    g.beginPath(); g.moveTo(92, 30); g.lineTo(170, 20); g.moveTo(118, 84); g.lineTo(176, 92); g.moveTo(40, 44); g.lineTo(220, 26); g.stroke();
    // Notizzettel
    g.fillStyle = "#e8d870"; g.fillRect(20, 112, 44, 38); g.fillRect(84, 118, 40, 34);
    g.fillStyle = "rgba(30,30,60,0.7)"; for (let i = 0; i < 5; i++) { g.fillRect(24, 118 + i * 6, 34 - rnd() * 12, 1.5); g.fillRect(88, 124 + i * 5, 30 - rnd() * 10, 1.5); }
  }, false);
}

/** Schild neben der Tür */
function signTex() {
  return canvasTex(256, 96, (g, w, h) => {
    g.fillStyle = "#d9d2b8"; g.fillRect(0, 0, w, h);
    g.strokeStyle = "#2f4a2a"; g.lineWidth = 6; g.strokeRect(5, 5, w - 10, h - 10);
    g.fillStyle = "#2f4a2a";
    g.font = "bold 26px sans-serif"; g.textAlign = "center";
    g.fillText(tr("FORSTAMT TALBACH", "TALBACH FORESTRY"), w / 2, 40);
    g.font = "18px sans-serif";
    g.fillText(tr("Funk & Überwachung", "Radio & Surveillance"), w / 2, 70);
    for (let i = 0; i < 60; i++) { g.fillStyle = "rgba(90,70,40,0.15)"; g.fillRect(Math.random() * w, Math.random() * h, 6, 3); }
  }, false);
}

/** Frequenzliste über dem Funkgerät */
function paperTex() {
  return canvasTex(128, 160, (g, w, h) => {
    g.fillStyle = "#e6e0cc"; g.fillRect(0, 0, w, h);
    g.fillStyle = "#222"; g.font = "bold 13px monospace"; g.fillText(tr("FUNK", "RADIO"), 8, 18);
    g.font = "10px monospace";
    const rows = tr(["Kanal 7  Forstamt", "Kanal 9  Notruf", "Ruf: TALBACH", "Melden: Funde,", "  Spuren, Felle", "", "Antenne nicht", "  abbauen!"],
      ["Ch. 7  Forestry", "Ch. 9  Emergency", "Call: TALBACH", "Report: finds,", "  tracks, pelts", "", "Do not remove", "  the antenna!"]);
    rows.forEach((r, i) => g.fillText(r, 8, 38 + i * 14));
    g.strokeStyle = "#a02020"; g.lineWidth = 2; g.strokeRect(4, 24, 118, 18);
  }, false);
}

/** ShapeGeometry mit UVs in Metern -> Textur-Kachelung über repeat */
function wallShape(outline, holes = []) {
  const s = new THREE.Shape(outline.map(([x, y]) => new THREE.Vector2(x, y)));
  for (const [x0, y0, x1, y1] of holes) s.holes.push(new THREE.Path([new THREE.Vector2(x0, y0), new THREE.Vector2(x1, y0), new THREE.Vector2(x1, y1), new THREE.Vector2(x0, y1)]));
  return s;
}

// ---------------------------------------------------------------- Aufbau
export function buildCabin() {
  const g = new THREE.Group();
  const outTex = plankTex(0x7d8c66, 11, true, 1);
  outTex.repeat.set(1 / 1.6, 1 / 1.6);
  const inTex = plankTex(0xc4a77c, 12, false, 0.2);
  inTex.repeat.set(1 / 1.6, 1 / 1.6);
  const floorTex = plankTex(0x6a5236, 13, true, 0.6);
  floorTex.repeat.set(1 / 1.6, 1 / 1.6);
  const outMat = lam(0xffffff, { map: outTex });
  const inMat = lam(0xffffff, { map: inTex, side: THREE.BackSide });
  const trim = lam(0xcfc7ac);
  const steel = lam(0x2c2c2a);
  const darkMetal = lam(0x1d1e1d);

  const y0 = FY - 0.14; // Unterkante der Wände
  const wv = FY + 0.0; // Wand-Bezug: Boden
  const winH = [wv + 0.95, wv + 1.65];

  // Wand aus Außen- und Innenschale; outline in (u, y), Platzierung per Matrix
  const addWall = (outline, holes, place, inner = true) => {
    const s = wallShape(outline, holes);
    const geo = new THREE.ShapeGeometry(s);
    const o = mesh(geo, outMat);
    o.applyMatrix4(place);
    g.add(o);
    if (inner) {
      const i = mesh(geo, inMat, 0, 0, 0, false);
      i.receiveShadow = true;
      i.applyMatrix4(new THREE.Matrix4().multiplyMatrices(place, new THREE.Matrix4().makeTranslation(0, 0, -T)));
      g.add(i);
    }
  };
  const D = CABIN.door;
  // Vorderwand (+z): Tür + Fenster
  addWall(
    [[-HL, y0], [D.x0, y0], [D.x0, wv + D.h], [D.x1, wv + D.h], [D.x1, y0], [HL, y0], [HL, EAVE], [-HL, EAVE]],
    [[0.55, winH[0], 1.85, winH[1]]],
    new THREE.Matrix4().makeTranslation(0, 0, HW),
  );
  // Rückwand (−z): Fenster über der Pritsche (u = −x)
  addWall(
    [[-HL, y0], [HL, y0], [HL, EAVE], [-HL, EAVE]],
    [[1.55, winH[0], 2.55, winH[1]]],
    new THREE.Matrix4().makeRotationY(Math.PI).premultiply(new THREE.Matrix4().makeTranslation(0, 0, -HW)),
  );
  // Stirnwände mit Bogen (u = −z bzw. +z)
  const endOutline = [[-HW, y0], [HW, y0], [HW, EAVE]];
  for (let i = 1; i < 12; i++) { const u = HW - (i / 12) * W; endOutline.push([u, EAVE + RISE * (1 - (u / HW) ** 2)]); }
  endOutline.push([-HW, EAVE]);
  addWall(endOutline, [[-0.45, winH[0], 0.45, winH[1]]], new THREE.Matrix4().makeRotationY(Math.PI / 2).premultiply(new THREE.Matrix4().makeTranslation(HL, 0, 0)));
  addWall(endOutline, [], new THREE.Matrix4().makeRotationY(-Math.PI / 2).premultiply(new THREE.Matrix4().makeTranslation(-HL, 0, 0)));

  // Kanten/Eckleisten außen
  for (const x of [-HL, HL]) for (const z of [-HW, HW]) g.add(box(0.09, EAVE - y0, 0.09, trim, x, (EAVE + y0) / 2, z));
  g.add(box(L + 0.1, 0.1, 0.06, trim, 0, y0 + 0.05, HW + 0.02));
  g.add(box(L + 0.1, 0.1, 0.06, trim, 0, y0 + 0.05, -HW - 0.02));

  // Bogendach (außen Blech, innen Holz)
  const R = (HW * HW + RISE * RISE) / (2 * RISE), cy = EAVE + RISE - R;
  const roofR = R + 0.04, roofHalf = Math.asin((HW + 0.16) / roofR);
  const roofGeo = new THREE.CylinderGeometry(roofR, roofR, L + 0.36, 24, 1, true, Math.PI / 2 - roofHalf, roofHalf * 2).rotateZ(Math.PI / 2);
  const roof = mesh(roofGeo, lam(0x5c5a52, { side: THREE.DoubleSide }), 0, cy, 0);
  g.add(roof);
  const ceilHalf = Math.asin(HW / (R - 0.02));
  const ceilGeo = new THREE.CylinderGeometry(R - 0.02, R - 0.02, L - 0.02, 20, 1, true, Math.PI / 2 - ceilHalf, ceilHalf * 2).rotateZ(Math.PI / 2);
  const ceilTex = inTex.clone(); ceilTex.repeat.set(2, 3); ceilTex.needsUpdate = true;
  g.add(mesh(ceilGeo, lam(0xd8c8a8, { map: ceilTex, side: THREE.BackSide }), 0, cy, 0, false));
  // Dachrippen (Wellblech-Andeutung)
  const ribMat = lam(0x46443e, { side: THREE.DoubleSide });
  for (let i = 0; i < 7; i++) {
    const rg = new THREE.CylinderGeometry(roofR + 0.012, roofR + 0.012, 0.04, 24, 1, true, Math.PI / 2 - roofHalf, roofHalf * 2).rotateZ(Math.PI / 2);
    g.add(mesh(rg, ribMat, -HL + 0.3 + i * (L - 0.6) / 6, cy, 0));
  }

  // Boden innen
  const floorGeo = new THREE.PlaneGeometry(L - 2 * T, W - 2 * T).rotateX(-Math.PI / 2);
  const uv = floorGeo.attributes.uv;
  for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * (L - 2 * T), uv.getY(i) * (W - 2 * T));
  const floor = mesh(floorGeo, lam(0xffffff, { map: floorTex }), 0, FY, 0, false);
  floor.receiveShadow = true;
  g.add(floor);
  g.add(box(L, 0.12, W, darkMetal, 0, FY - 0.08, 0)); // Bodenplatte

  // Fahrgestell: Längsträger, Achse, Räder, Deichsel
  for (const z of [-0.75, 0.75]) g.add(box(L + 0.2, 0.14, 0.1, steel, 0, y0 - 0.05, z));
  const tire = lam(0x151515), rim = lam(0x6e6a60);
  for (const x of [-1.0, 1.0]) for (const z of [-1.0, 1.0]) {
    const t = cyl(0.3, 0.3, 0.22, tire, 14, x, 0.3, z);
    t.rotation.x = Math.PI / 2;
    g.add(t);
    const r = cyl(0.15, 0.15, 0.24, rim, 10, x, 0.3, z * 1.02);
    r.rotation.x = Math.PI / 2;
    g.add(r);
  }
  for (const s of [-1, 1]) {
    const bar = box(1.5, 0.08, 0.08, steel, -HL - 0.65, y0 - 0.06, s * 0.38);
    bar.rotation.y = s * 0.45;
    g.add(bar);
  }
  g.add(cyl(0.035, 0.035, 0.5, steel, 6, -HL - 1.3, 0.26, 0));
  // Aufbockstützen
  for (const x of [-HL + 0.3, HL - 0.3]) for (const z of [-0.95, 0.95]) g.add(box(0.08, y0 - 0.02, 0.08, steel, x, (y0 - 0.02) / 2, z));

  // Fensterrahmen + Glas
  const glassMat = new THREE.MeshLambertMaterial({ color: 0x8ea0a8, transparent: true, opacity: 0.18, depthWrite: false, emissive: 0xffb870, emissiveIntensity: 0 });
  const frame = (w, h, x, y, z, ry) => {
    const f = new THREE.Group();
    f.add(box(w + 0.1, 0.06, 0.1, trim, 0, h / 2 + 0.03, 0), box(w + 0.1, 0.06, 0.12, trim, 0, -h / 2 - 0.03, 0.01));
    f.add(box(0.06, h, 0.1, trim, -w / 2 - 0.03, 0, 0), box(0.06, h, 0.1, trim, w / 2 + 0.03, 0, 0));
    f.add(box(0.03, h, 0.05, trim, 0, 0, 0)); // Sprosse
    const gl = mesh(new THREE.PlaneGeometry(w, h), glassMat, 0, 0, 0, false);
    gl.renderOrder = 3;
    f.add(gl);
    f.position.set(x, y, z);
    f.rotation.y = ry;
    g.add(f);
  };
  const wy = (winH[0] + winH[1]) / 2, wh = winH[1] - winH[0];
  frame(1.3, wh, 1.2, wy, HW - T / 2, 0);
  frame(1.0, wh, -2.05, wy, -HW + T / 2, Math.PI);
  frame(0.9, wh, HL - T / 2, wy, 0, Math.PI / 2);
  // Fensterläden außen (aufgeklappt)
  const shutter = lam(0x2f3b2a);
  g.add(box(0.62, wh + 0.1, 0.04, shutter, 1.2 - 0.97, wy, HW + 0.05), box(0.62, wh + 0.1, 0.04, shutter, 1.2 + 0.97, wy, HW + 0.05));

  // Tür (nach außen aufgeklappt) + Rahmen
  g.add(box(0.07, D.h + 0.06, 0.12, trim, D.x0 - 0.035, wv + D.h / 2, HW), box(0.07, D.h + 0.06, 0.12, trim, D.x1 + 0.035, wv + D.h / 2, HW));
  g.add(box(D.x1 - D.x0 + 0.14, 0.07, 0.12, trim, (D.x0 + D.x1) / 2, wv + D.h + 0.035, HW));
  const doorPivot = new THREE.Group();
  doorPivot.position.set(D.x0, wv, HW + 0.04);
  const dw = D.x1 - D.x0;
  const doorPanel = box(dw, D.h - 0.02, 0.05, lam(0x2c3b2a), dw / 2, D.h / 2, 0);
  doorPivot.add(doorPanel);
  doorPivot.add(box(0.35, 0.4, 0.055, lam(0x101214), dw / 2, D.h * 0.72, 0)); // Türfenster
  doorPivot.add(box(0.04, 0.14, 0.08, lam(0x999488), dw - 0.1, D.h * 0.5, 0.03)); // Griff
  doorPivot.rotation.y = -2.45;
  g.add(doorPivot);
  // Schwelle innen
  g.add(box(dw, 0.03, T + 0.04, darkMetal, (D.x0 + D.x1) / 2, FY + 0.01, HW - T / 2));

  // Treppe (2 Gitterstufen)
  const sx = (D.x0 + D.x1) / 2;
  const grate = lam(0x3a3a36);
  g.add(box(dw + 0.15, 0.05, 0.32, grate, sx, 0.34, HW + 0.16));
  g.add(box(dw + 0.15, 0.05, 0.32, grate, sx, 0.17, HW + 0.48));
  for (const s of [-1, 1]) g.add(box(0.04, 0.36, 0.64, steel, sx + s * (dw / 2 + 0.08), 0.18, HW + 0.32));
  // Handlauf
  const rail = cyl(0.018, 0.018, 1.2, steel, 6, D.x1 + 0.18, 0.95, HW + 0.4);
  rail.rotation.x = 0.75;
  g.add(rail);

  // Schild neben der Tür
  const sign = mesh(new THREE.PlaneGeometry(0.9, 0.34), lam(0xffffff, { map: signTex() }), -0.35, wv + 1.55, HW + 0.012, false);
  g.add(sign);

  // Außenlampe über der Tür
  const lampBulbMat = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xffd38a).multiplyScalar(4) });
  g.add(box(0.2, 0.06, 0.16, darkMetal, sx, wv + D.h + 0.3, HW + 0.1));
  const outBulb = box(0.14, 0.1, 0.12, lampBulbMat, sx, wv + D.h + 0.22, HW + 0.1, false);
  g.add(outBulb);

  // Ofenrohr durchs Dach
  const pipe = cyl(0.07, 0.07, 1.0, darkMetal, 8, HL - 0.55, EAVE + 0.45, -0.75);
  g.add(pipe, cyl(0.14, 0.12, 0.08, darkMetal, 8, HL - 0.55, EAVE + 0.98, -0.75));

  // ---------------- Innenraum ----------------
  const furn = lam(0x6b5034), furnDark = lam(0x4a3624);
  // Pritsche an der Rückwand (Westseite)
  const bed = { x0: -HL + T, x1: -1.0, z0: -HW + T, z1: -0.45 };
  const bx = (bed.x0 + bed.x1) / 2, bz = (bed.z0 + bed.z1) / 2, bwid = bed.x1 - bed.x0, bdep = bed.z1 - bed.z0;
  g.add(box(bwid, 0.42, bdep, furnDark, bx, FY + 0.21, bz));
  g.add(box(bwid - 0.06, 0.14, bdep - 0.04, lam(0x55604a), bx, FY + 0.49, bz));
  g.add(box(bwid * 0.62, 0.05, bdep + 0.02, lam(0x7a2a1e), bx + 0.3, FY + 0.58, bz));
  g.add(box(0.42, 0.1, 0.32, lam(0xc8c2b0), bed.x0 + 0.3, FY + 0.6, bz));

  // Schreibtisch an der Rückwand
  const desk = { x0: -0.75, x1: 1.95, z0: -HW + T, z1: -0.6 };
  const dTop = FY + 0.76;
  const dx = (desk.x0 + desk.x1) / 2, dz = (desk.z0 + desk.z1) / 2, dwid = desk.x1 - desk.x0, ddep = desk.z1 - desk.z0;
  g.add(box(dwid, 0.05, ddep, furn, dx, dTop - 0.025, dz));
  for (const x of [desk.x0 + 0.05, desk.x1 - 0.05]) g.add(box(0.05, 0.74, ddep - 0.05, furnDark, x, FY + 0.37, dz));
  g.add(box(0.5, 0.55, ddep - 0.06, furnDark, desk.x0 + 0.3, FY + 0.47, dz)); // Schubladenblock
  // Stuhl
  const chair = new THREE.Group();
  chair.add(box(0.44, 0.05, 0.42, furn, 0, 0.46, 0));
  for (const x of [-0.19, 0.19]) for (const z of [-0.18, 0.18]) chair.add(box(0.04, 0.46, 0.04, furnDark, x, 0.23, z));
  chair.add(box(0.44, 0.42, 0.04, furn, 0, 0.7, 0.2));
  chair.position.set(0.1, FY, -0.2);
  chair.rotation.y = 0.25;
  g.add(chair);

  // --- Funkstation (links auf dem Tisch) ---
  const radioX = -0.05, radioZ = -0.98;
  const radio = new THREE.Group();
  const casing = lam(0x2a2d2a), panel = lam(0x3d403b), knob = lam(0x151515), chrome = lam(0xa8a8a0);
  radio.add(box(0.62, 0.22, 0.34, casing, 0, 0.11, 0));
  radio.add(box(0.6, 0.2, 0.01, panel, 0, 0.11, 0.17));
  const dispMat = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xffa030).multiplyScalar(2.2) });
  radio.add(box(0.2, 0.06, 0.012, dispMat, -0.14, 0.15, 0.176, false));
  for (const [x, r] of [[0.08, 0.045], [0.2, 0.035]]) {
    const k = cyl(r, r, 0.04, knob, 14, x, 0.12, 0.19);
    k.rotation.x = Math.PI / 2;
    radio.add(k);
  }
  for (let i = 0; i < 4; i++) radio.add(box(0.025, 0.02, 0.02, chrome, -0.22 + i * 0.05, 0.06, 0.18));
  // Leuchten: grün = Strom, rot = neue Beweise zu melden (blinkt)
  const ledG = new THREE.MeshBasicMaterial({ color: new THREE.Color(0x30ff60).multiplyScalar(2) });
  const ledR = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff2a20).multiplyScalar(3) });
  const ledGreen = mesh(new THREE.SphereGeometry(0.012, 6, 4), ledG, 0.26, 0.18, 0.18, false);
  const ledRed = mesh(new THREE.SphereGeometry(0.016, 6, 4), ledR, 0.26, 0.06, 0.18, false);
  radio.add(ledGreen, ledRed);
  // Lautsprecher + Netzteil daneben
  radio.add(box(0.2, 0.2, 0.18, casing, -0.48, 0.1, -0.04));
  const grill = mesh(new THREE.CircleGeometry(0.07, 14), lam(0x111111), -0.48, 0.1, 0.051, false);
  radio.add(grill);
  // Tischmikrofon mit Spiralkabel-Andeutung
  radio.add(cyl(0.06, 0.07, 0.025, casing, 12, 0.42, 0.0125, 0.12));
  radio.add(cyl(0.01, 0.01, 0.2, chrome, 6, 0.42, 0.11, 0.12));
  const mic = cyl(0.03, 0.025, 0.11, knob, 10, 0.42, 0.23, 0.14);
  mic.rotation.x = 0.5;
  radio.add(mic);
  // Kopfhörer
  const band = mesh(new THREE.TorusGeometry(0.09, 0.012, 5, 14, Math.PI), knob, -0.16, 0.3, 0.0);
  radio.add(band);
  for (const s of [-1, 1]) radio.add(cyl(0.045, 0.045, 0.035, knob, 12, -0.16 + s * 0.09, 0.29, 0.0));
  radio.position.set(radioX, dTop, radioZ);
  g.add(radio);
  // Frequenzliste an der Wand
  g.add(mesh(new THREE.PlaneGeometry(0.3, 0.38), lam(0xffffff, { map: paperTex() }), radioX - 0.1, dTop + 0.62, -HW + T + 0.005, false));
  // Antennenkabel vom Gerät zur Decke
  g.add(cyl(0.008, 0.008, EAVE - dTop - 0.1, knob, 4, radioX - 0.3, (dTop + EAVE) / 2, -HW + T + 0.03));

  // --- Monitorwand (rechts auf dem Tisch): 2×2 Röhrenmonitore, live ---
  const atlas = document.createElement("canvas");
  atlas.width = 512; atlas.height = 288;
  const actx = atlas.getContext("2d");
  actx.fillStyle = "#0a0f0a"; actx.fillRect(0, 0, 512, 288);
  const screenTex = new THREE.CanvasTexture(atlas);
  screenTex.colorSpace = THREE.SRGBColorSpace;
  const screenMat = new THREE.MeshBasicMaterial({ map: screenTex, color: new THREE.Color(1.5, 1.5, 1.5), toneMapped: true });
  const shelfY = dTop + 0.42;
  g.add(box(1.3, 0.04, 0.5, furn, 1.27, shelfY, -0.98));
  for (const x of [0.66, 1.88]) g.add(box(0.04, 0.42, 0.46, furnDark, x, dTop + 0.21, -0.98));
  const screens = [];
  const crt = lam(0x34352f);
  // Reihenfolge = Kachel im Atlas: oben links CAM 1, oben rechts CAM 2, unten links 3, unten rechts 4
  const monPos = [[0.96, shelfY + 0.22], [1.56, shelfY + 0.22], [0.96, dTop + 0.2], [1.56, dTop + 0.2]];
  monPos.forEach(([x, y], i) => {
    g.add(box(0.5, 0.38, 0.34, crt, x, y, -0.99));
    g.add(box(0.36, 0.3, 0.1, crt, x, y, -1.12)); // Röhren-Rückteil
    const sg = new THREE.PlaneGeometry(0.4, 0.28);
    const u0 = (i % 2) * 0.5, v0 = Math.floor(i / 2) * 0.5; // Atlas-Zeile (Canvas von oben)
    const suv = sg.attributes.uv;
    for (let k = 0; k < suv.count; k++) suv.setXY(k, u0 + suv.getX(k) * 0.5, 1 - (v0 + (1 - suv.getY(k)) * 0.5));
    const s = mesh(sg, screenMat, x, y + 0.01, -0.817, false);
    g.add(s);
    screens.push(s);
  });
  // Tastatur + Tasse
  g.add(box(0.42, 0.025, 0.15, lam(0x3a3a36), 1.25, dTop + 0.013, -0.7));
  g.add(cyl(0.04, 0.035, 0.09, lam(0xb8b0a0), 10, 0.62, dTop + 0.045, -0.72));

  // Ofen + Holzkiste (Ostecke)
  g.add(box(0.5, 0.6, 0.45, darkMetal, HL - 0.55, FY + 0.3, -0.75));
  g.add(cyl(0.07, 0.07, EAVE - FY - 0.6, darkMetal, 8, HL - 0.55, (FY + 0.6 + EAVE) / 2, -0.75));
  g.add(box(0.5, 0.3, 0.4, furnDark, HL - 0.55, FY + 0.15, 0.55));
  for (let i = 0; i < 4; i++) {
    const l = cyl(0.05, 0.05, 0.42, lam(0x5a4028), 6, HL - 0.68 + (i % 2) * 0.2, FY + 0.36 + Math.floor(i / 2) * 0.09, 0.55);
    l.rotation.x = Math.PI / 2;
    g.add(l);
  }
  // Pinnwand an der Stirnwand (Ost)
  const cork = mesh(new THREE.PlaneGeometry(1.0, 0.62), lam(0xffffff, { map: corkTex() }), HL - T - 0.01, FY + 1.75, 0.25, false);
  cork.rotation.y = -Math.PI / 2;
  g.add(cork);
  // Haken mit Jacke an der Tür-Innenseite (Westwand)
  g.add(box(0.36, 0.7, 0.14, lam(0x4a4f3a), -HL + T + 0.08, FY + 1.35, 0.6));
  // Teppich
  g.add(mesh(new THREE.PlaneGeometry(1.4, 0.9).rotateX(-Math.PI / 2), lam(0x5a2a22), -0.3, FY + 0.005, 0.25, false));

  // Deckenlampe
  const bulbMat = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xffd9a0).multiplyScalar(3) });
  g.add(cyl(0.005, 0.005, 0.25, darkMetal, 4, 0.3, EAVE + 0.15, 0));
  const shade = mesh(new THREE.ConeGeometry(0.16, 0.12, 12, 1, true), lam(0x30352c, { side: THREE.DoubleSide }), 0.3, EAVE - 0.02, 0, false);
  g.add(shade);
  const bulb = mesh(new THREE.SphereGeometry(0.05, 8, 6), bulbMat, 0.3, EAVE - 0.09, 0, false);
  g.add(bulb);
  // ein Licht für Raum und Türbereich (Licht geht ohne Schatten durch die Wände – reicht für die Treppe)
  const roomLight = new THREE.PointLight(0xffe0b8, 0, 7.5, 1.6);
  roomLight.position.set(0.3, EAVE - 0.2, 0);
  g.add(roomLight);

  // ---------------- Antennenmast ----------------
  const mast = new THREE.Group();
  const mastH = 8.5;
  mast.add(cyl(0.05, 0.07, mastH, steel, 8, 0, mastH / 2, 0));
  for (let i = 0; i < 3; i++) { // Gittermast-Andeutung
    const s = box(0.02, mastH * 0.9, 0.02, steel, Math.cos(i * 2.1) * 0.12, mastH * 0.45, Math.sin(i * 2.1) * 0.12);
    mast.add(s);
  }
  // Richtantenne (Yagi)
  mast.add(box(1.6, 0.03, 0.03, steel, 0, mastH - 0.6, 0));
  for (let i = 0; i < 6; i++) mast.add(box(0.02, 0.02, 0.9 - i * 0.08, steel, -0.7 + i * 0.28, mastH - 0.6, 0));
  mast.add(cyl(0.012, 0.012, 1.4, steel, 4, 0, mastH + 0.7, 0)); // Stabantenne
  const beaconMat = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff2a18).multiplyScalar(4) });
  const beacon = mesh(new THREE.SphereGeometry(0.07, 8, 6), beaconMat, 0, mastH + 1.42, 0, false);
  mast.add(beacon);
  // Abspannseile
  const pts = [];
  for (const a of [2.2, 3.9, 5.4]) pts.push(0, mastH * 0.75, 0, Math.cos(a) * 3.2, 0.02, Math.sin(a) * 3.2);
  const wireMat = new THREE.LineBasicMaterial({ color: 0x2a2a28 });
  const wires = new THREE.BufferGeometry();
  wires.setAttribute("position", new THREE.Float32BufferAttribute(pts, 3));
  mast.add(new THREE.LineSegments(wires, wireMat));
  mast.position.set(-HL - 0.6, 0, -HW - 1.0);
  g.add(mast);
  // Kabel Mast -> Dach (leicht durchhängend)
  const cpts = [];
  const ca = new THREE.Vector3(mast.position.x, 3.4, mast.position.z), cb = new THREE.Vector3(-HL + 0.4, EAVE + 0.1, -HW + 0.1);
  for (let i = 0; i <= 8; i++) {
    const t = i / 8;
    cpts.push(new THREE.Vector3().lerpVectors(ca, cb, t).add(new THREE.Vector3(0, -Math.sin(Math.PI * t) * 0.35, 0)));
  }
  g.add(new THREE.Line(new THREE.BufferGeometry().setFromPoints(cpts), wireMat));

  return {
    group: g,
    screenTex, atlas, actx, screenMat, glassMat, roomLight, bulbMat, lampBulbMat, beacon, ledRed, ledGreen, dispMat,
    // Positionen (lokal) für Interaktionen, Kollision und Böden
    spots: {
      radio: new THREE.Vector3(radioX, dTop + 0.18, radioZ + 0.25),
      monitor: new THREE.Vector3(1.26, dTop + 0.35, -0.78),
      bed: new THREE.Vector3(bx, FY + 0.6, bz + 0.2),
      outLamp: new THREE.Vector3(sx, wv + D.h + 0.6, HW + 0.6),
      mast: mast.position.clone(),
    },
    bed, desk,
  };
}
