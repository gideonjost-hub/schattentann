// Körper der Kreatur "Der Hohle": Modell, Fell, Animation.
import * as THREE from "three";
import { G, nightFactor } from "./state.js";
import { heightAt } from "./terrain.js";
import { clamp, lerp, smoothstep, angleDiff, hash3, mulberry32 } from "./util.js";
import { patchFoliage } from "./render/atmo.js";
import { tube, ellipsoid } from "./render/shapes.js";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";

const lam = (c, e = {}) => new THREE.MeshLambertMaterial({ color: c, ...e });

function lumpy(geo, amt, seed) {
  const p = geo.attributes.position;
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), y = p.getY(i), z = p.getZ(i);
    const k = 1 + (hash3(x * 4 + seed, y * 4, z * 4) - 0.5) * amt;
    p.setXYZ(i, x * k, y, z * k);
  }
  geo.computeVertexNormals();
  return geo;
}

function eyeGlowTexture() {
  const c = document.createElement("canvas");
  c.width = c.height = 32;
  const g = c.getContext("2d");
  const grd = g.createRadialGradient(16, 16, 0, 16, 16, 16);
  grd.addColorStop(0, "rgba(255,250,210,1)");
  grd.addColorStop(0.25, "rgba(220,235,150,0.6)");
  grd.addColorStop(1, "rgba(0,0,0,0)");
  g.fillStyle = grd;
  g.fillRect(0, 0, 32, 32);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

/** Körper der Kreatur: Modell, Fell und Animation. Die KI (creature.js) erbt davon. */
export class CreatureBody {
  // ---------------- Modell ----------------
  // Hager und zu lang: schmale Taille, Rippen unter der Haut, Buckel, Arme bis unter die Knie,
  // nacktes Gesicht mit schwerem Brauenwulst, tiefen Augenhöhlen und Zähnen, Geweih aus knorrigem Geäst.
  // Blickrichtung -z. Nackte Teile (Haut, Zähne, Krallen, Geweih) je Gelenk zu EINEM Mesh mit Eckfarben zusammengefasst.
  build() {
    const fur = lam(0x2a2219), fur2 = lam(0x33291f);
    const bareMat = lam(0xffffff, { vertexColors: true });
    const C = { skin: 0x4a4037, skinD: 0x30281f, bone: 0xb5aa90, tooth: 0xcbbf9f, gum: 0x3d1d18, hole: 0x070504, bark: 0x2e251c, moss: 0x2c3520, lichen: 0x585d4c };
    const V3 = (x, y, z) => new THREE.Vector3(x, y, z);
    const rnd = mulberry32(4711);
    /** Geometrie für das Zusammenfassen vorbereiten: ohne Index/UV, mit Eckfarbe (leicht verrauscht) */
    const paint = (geo, hex, jitter = 0.18) => {
      const g = geo.index ? geo.toNonIndexed() : geo;
      g.deleteAttribute("uv");
      if (!g.attributes.normal) g.computeVertexNormals();
      const col = new THREE.Color(hex), n = g.attributes.position.count, arr = new Float32Array(n * 3);
      const p = g.attributes.position;
      for (let i = 0; i < n; i++) {
        const k = 1 + (hash3(p.getX(i) * 9, p.getY(i) * 9, p.getZ(i) * 9) - 0.5) * jitter;
        arr[i * 3] = col.r * k; arr[i * 3 + 1] = col.g * k; arr[i * 3 + 2] = col.b * k;
      }
      g.setAttribute("color", new THREE.BufferAttribute(arr, 3));
      return g;
    };
    // Ellipsoid mit leicht unebener Oberfläche (Haut über Knochen statt glatter Kugel)
    const ell = (x, y, z, rx, ry, rz, hex, seg = 10) => paint(lumpy(ellipsoid(0, 0, 0, rx, ry, rz, seg), 0.14, x * 7 + y * 13 + z * 5).translate(x, y, z), hex);
    /** Zahn/Kralle: Kegel von base in Richtung dir */
    const spike = (base, dir, len, r, hex) => {
      const g = new THREE.ConeGeometry(r, len, 5).translate(0, len / 2, 0);
      g.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(V3(0, 1, 0), dir.clone().normalize()));
      g.translate(base.x, base.y, base.z);
      return paint(g, hex, 0.1);
    };
    const bare = (parent, parts) => {
      const m = new THREE.Mesh(mergeGeometries(parts), bareMat);
      m.userData.noFur = true;
      parent.add(m);
      return m;
    };
    const furMesh = (parent, geo, mat = fur, mask = null) => {
      const m = new THREE.Mesh(geo, mat);
      if (mask) m.userData.furMask = mask;
      parent.add(m);
      return m;
    };

    const root = new THREE.Group();
    const hips = new THREE.Group();
    hips.position.y = 1.3;
    root.add(hips);
    furMesh(hips, lumpy(ellipsoid(0, 0, 0.02, 0.4, 0.3, 0.32, 12), 0.22, 1));

    // Rumpf: schmale Taille, breiter Brustkorb, hohe Schultern, Buckel
    const spine = new THREE.Group();
    hips.add(spine);
    const torso = furMesh(spine, lumpy(tube([
      [0, 0.02, 0.02, 0.36, 0.27], [0, 0.36, 0, 0.3, 0.22], [0, 0.7, -0.02, 0.46, 0.32],
      [0, 1.0, 0, 0.55, 0.34], [0, 1.22, 0.05, 0.6, 0.3], [0, 1.42, 0.03, 0.26, 0.2],
    ], 16, 4), 0.16, 2), fur, (p, n) => !(n.z < -0.45 && p.y > 0.28 && p.y < 1.06 && Math.abs(p.x) < 0.3)); // Brust/Bauch nackt
    this.torso = torso;
    furMesh(spine, lumpy(ellipsoid(0, 1.28, 0.17, 0.42, 0.25, 0.26, 12), 0.3, 3), fur2); // Buckel
    // eingefallener Bauch, Rippen, Brustbein
    const chest = [ell(0, 0.55, -0.17, 0.21, 0.27, 0.1, C.skinD)];
    for (let i = 0; i < 4; i++) {
      const y = 0.64 + i * 0.1, rx = 0.4 + i * 0.03, rz = 0.3 + i * 0.008, pts = [];
      for (let k = 0; k <= 6; k++) {
        const a = -1.05 + (k / 6) * 2.1;
        pts.push([Math.sin(a) * rx, y - Math.abs(a) * 0.06, -Math.cos(a) * rz, 0.026, 0.026]);
      }
      chest.push(paint(tube(pts, 5, 2), C.skin));
    }
    chest.push(paint(tube([[0, 0.62, -0.32, 0.03, 0.02], [0, 0.95, -0.335, 0.035, 0.02]], 5, 2), C.skin));
    // Flechten hängen von den Schultern
    for (let i = 0; i < 5; i++) {
      const sx = i % 2 ? 1 : -1, x = sx * (0.18 + rnd() * 0.35), z = 0.05 + rnd() * 0.2;
      if (rnd() < 0.6) chest.push(paint(tube([[x, 1.25, z + 0.12, 0.012, 0.004], [x + 0.02, 1.0 - rnd() * 0.2, z + 0.16, 0.006, 0.002]], 3, 2), C.lichen, 0.3));
    }
    bare(spine, chest);

    // Hals + Kopf
    const neck = new THREE.Group();
    neck.position.set(0, 1.4, -0.1);
    spine.add(neck);
    furMesh(neck, lumpy(tube([[0, -0.1, 0.08, 0.17, 0.15], [0, 0.08, 0, 0.15, 0.13], [0, 0.22, -0.05, 0.14, 0.13]], 10, 3), 0.2, 4));
    furMesh(neck, lumpy(ellipsoid(0, 0.31, -0.06, 0.2, 0.21, 0.23, 12), 0.18, 5), fur, (p, n) => n.z > -0.35); // Schädel hinten, Gesicht frei
    const face = [
      ell(0, 0.25, -0.2, 0.15, 0.17, 0.15, C.skin, 12),
      ell(0, 0.17, -0.315, 0.095, 0.075, 0.11, C.skin), // kurze Schnauze
      ell(-0.1, 0.17, -0.24, 0.045, 0.05, 0.06, C.skinD), ell(0.1, 0.17, -0.24, 0.045, 0.05, 0.06, C.skinD), // eingefallene Wangen
      ell(0, 0.36, -0.23, 0.13, 0.08, 0.1, C.skin), // Stirn
      ell(-0.066, 0.315, -0.305, 0.07, 0.028, 0.045, C.skin), ell(0.066, 0.315, -0.305, 0.07, 0.028, 0.045, C.skin), // Brauenbögen
      ell(0, 0.29, -0.36, 0.035, 0.05, 0.03, C.skinD), // Nasenrücken
      ell(0, 0.13, -0.36, 0.08, 0.02, 0.09, C.gum),
    ];
    for (const sx of [-1, 1]) {
      face.push(ell(sx * 0.12, 0.22, -0.27, 0.05, 0.035, 0.06, C.skin)); // Wangenknochen
      face.push(ell(sx * 0.075, 0.27, -0.335, 0.047, 0.036, 0.022, C.hole)); // Augenhöhle
      face.push(ell(sx * 0.022, 0.2, -0.455, 0.014, 0.01, 0.012, C.hole, 6)); // Nasenloch
      face.push(spike(V3(sx * 0.17, 0.33, -0.02), V3(sx * 0.9, 0.35, 0.5), 0.15, 0.04, C.skinD)); // zerrissenes Ohr
    }
    for (let i = 0; i < 10; i++) { // obere Zähne, Eckzähne länger
      const a = (i / 9 - 0.5) * 2.3, long = i === 1 || i === 8;
      face.push(spike(V3(Math.sin(a) * 0.072, 0.13, -0.3 - Math.cos(a) * 0.14), V3(0, -1, -0.15), long ? 0.085 : 0.05, long ? 0.013 : 0.01, C.tooth));
    }
    bare(neck, face);
    // Unterkiefer: Scharnier hinten, rotation.x < 0 öffnet
    const jaw = new THREE.Group();
    jaw.position.set(0, 0.165, -0.17);
    neck.add(jaw);
    const jp = [ell(0, -0.035, -0.15, 0.085, 0.045, 0.145, C.skin), ell(0, -0.005, -0.18, 0.068, 0.017, 0.1, C.gum)];
    for (let i = 0; i < 8; i++) {
      const a = (i / 7 - 0.5) * 2.1, long = i === 1 || i === 6;
      jp.push(spike(V3(Math.sin(a) * 0.06, 0.0, -0.13 - Math.cos(a) * 0.12), V3(0, 1, -0.1), long ? 0.07 : 0.04, long ? 0.011 : 0.009, C.tooth));
    }
    bare(jaw, jp);
    this.jaw = jaw;
    // Augen: kleiner heller Punkt tief in der Höhle + Leuchten (nachts)
    const eyeMat = new THREE.MeshBasicMaterial({ color: 0xe8f0c8, fog: false });
    const glowMat = new THREE.SpriteMaterial({ map: eyeGlowTexture(), color: new THREE.Color(2.6, 2.6, 2.2), blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, fog: false });
    this.eyeGlows = [];
    for (const x of [-0.075, 0.075]) {
      const e = new THREE.Mesh(new THREE.SphereGeometry(0.016, 6, 5), eyeMat);
      e.position.set(x, 0.27, -0.345);
      e.userData.noFur = true;
      neck.add(e);
      const gl = new THREE.Sprite(glowMat);
      gl.scale.setScalar(0.24);
      gl.position.set(x, 0.27, -0.375);
      neck.add(gl);
      this.eyeGlows.push(gl);
    }
    // Geweih aus Ästen: knorrig, verzweigt, mit Flechten behangen
    const ant = [];
    const branch = (p, dir, len, r, depth) => {
      const pts = [];
      const q = p.clone(), d = dir.clone();
      const n = 4;
      for (let i = 0; i <= n; i++) {
        const rr = r * (1 - (i / n) * 0.72);
        pts.push([q.x, q.y, q.z, rr, rr * (0.85 + rnd() * 0.3)]);
        d.add(V3((rnd() - 0.5) * 0.55, (rnd() - 0.5) * 0.3, (rnd() - 0.5) * 0.55)).normalize();
        q.addScaledVector(d, len / n);
      }
      ant.push(paint(tube(pts, 5, 2), C.bark, 0.3));
      if (depth > 0) {
        for (let k = 0; k < (depth > 1 ? 3 : 2); k++) {
          const at = pts[1 + Math.min(2, k + Math.floor(rnd() * 2))];
          const sx = Math.sign(p.x) || 1;
          branch(V3(at[0], at[1], at[2]), V3(sx * (0.3 + rnd() * 0.7), 0.5 + rnd() * 0.6, (rnd() - 0.5) * 0.9).normalize(), len * (0.5 + rnd() * 0.15), r * 0.55, depth - 1);
        }
      } else if (rnd() < 0.55) { // Flechte hängt von der Spitze
        const t = pts[n - 1];
        ant.push(paint(tube([[t[0], t[1], t[2], 0.01, 0.004], [t[0] + 0.02, t[1] - 0.12 - rnd() * 0.2, t[2], 0.006, 0.002]], 3, 2), C.lichen, 0.3));
      }
    };
    for (const sx of [-1, 1]) {
      branch(V3(sx * 0.1, 0.43, -0.02), V3(sx * 0.55, 0.8, 0.2).normalize(), 0.78, 0.038, 2);
      ant.push(paint(new THREE.DodecahedronGeometry(0.055, 0).scale(1, 0.6, 1).translate(sx * 0.1, 0.44, -0.02), C.moss, 0.4));
    }
    bare(neck, ant);

    // Arme: lang und hager, Hände mit langen Krallenfingern (Handfläche zum Körper)
    const makeArm = (sx) => {
      const sh = new THREE.Group();
      sh.position.set(sx * 0.6, 1.2, 0.02);
      spine.add(sh);
      furMesh(sh, lumpy(tube([[0, 0.06, 0, 0.17, 0.16], [sx * 0.01, -0.3, 0, 0.14, 0.13], [0, -0.62, 0, 0.11, 0.1], [0, -0.8, 0, 0.1, 0.09]], 10, 3), 0.25, 5 + sx));
      const el = new THREE.Group();
      el.position.y = -0.8;
      sh.add(el);
      furMesh(el, lumpy(tube([[0, 0, 0, 0.105, 0.1], [0, -0.25, -0.01, 0.1, 0.09], [0, -0.55, 0, 0.07, 0.06], [0, -0.74, 0, 0.055, 0.05]], 10, 3), 0.25, 7 + sx));
      const hand = new THREE.Group();
      hand.position.y = -0.76;
      el.add(hand);
      const palm = [ell(0, -0.09, 0, 0.035, 0.1, 0.075, C.skin), ell(sx * 0.01, -0.17, 0, 0.03, 0.025, 0.07, C.skinD)];
      palm.push(paint(tube([[0, -0.04, -0.06, 0.022, 0.022], [-sx * 0.02, -0.12, -0.1, 0.018, 0.018], [-sx * 0.04, -0.2, -0.11, 0.013, 0.013]], 6, 2), C.skin));
      palm.push(spike(V3(-sx * 0.04, -0.2, -0.11), V3(-sx * 0.3, -1, -0.1), 0.07, 0.011, C.bone));
      bare(hand, palm);
      // Finger als eine Gruppe am Knöchel (krümmen = rotation.z zum Körper hin)
      const fingers = new THREE.Group();
      fingers.position.y = -0.18;
      hand.add(fingers);
      const fp = [];
      [[-0.048, 0.29], [-0.016, 0.33], [0.016, 0.31], [0.046, 0.26]].forEach(([z, len]) => {
        fp.push(paint(tube([[0, 0, z, 0.019, 0.019], [-sx * 0.015, -len * 0.45, z * 1.1, 0.017, 0.017], [-sx * 0.045, -len, z * 1.15, 0.012, 0.012]], 6, 3), C.skin));
        fp.push(ell(-sx * 0.012, -len * 0.48, z * 1.1, 0.022, 0.024, 0.021, C.skinD, 6)); // Knöchel
        fp.push(spike(V3(-sx * 0.045, -len, z * 1.15), V3(-sx * 0.45, -1, 0), 0.095, 0.012, C.bone));
      });
      bare(fingers, fp);
      return { sh, el, hand, fingers, sx };
    };
    this.armL = makeArm(-1);
    this.armR = makeArm(1);
    this.handRock = new THREE.Mesh(new THREE.DodecahedronGeometry(0.26, 0), lam(0x5a5650));
    this.handRock.position.set(-0.12, -0.3, -0.05);
    this.handRock.visible = false;
    this.handRock.userData.noFur = true;
    this.armR.hand.add(this.handRock);

    // Beine: Oberschenkel kräftig, Schienbein hager, lange Füße mit Krallenzehen
    const makeLeg = (sx) => {
      const hip = new THREE.Group();
      hip.position.set(sx * 0.24, -0.04, 0.02);
      hips.add(hip);
      furMesh(hip, lumpy(tube([[0, 0.06, 0, 0.2, 0.2], [0, -0.25, -0.02, 0.17, 0.17], [0, -0.55, 0, 0.11, 0.11], [0, -0.62, 0, 0.1, 0.1]], 10, 3), 0.28, 9 + sx));
      const kn = new THREE.Group();
      kn.position.y = -0.62;
      hip.add(kn);
      furMesh(kn, lumpy(tube([[0, 0, 0, 0.1, 0.1], [0, -0.2, 0.01, 0.085, 0.09], [0, -0.48, 0.02, 0.055, 0.055], [0, -0.55, 0.02, 0.05, 0.05]], 10, 3), 0.25, 11 + sx));
      bare(kn, [ell(0, 0, -0.075, 0.06, 0.07, 0.04, C.skinD)]); // Kniescheibe
      const ank = new THREE.Group();
      ank.position.y = -0.55;
      kn.add(ank);
      const fp = [paint(tube([[0, -0.02, 0.09, 0.055, 0.05], [0, -0.05, -0.06, 0.075, 0.04], [0, -0.065, -0.2, 0.08, 0.028]], 8, 3), C.skin)];
      for (let i = 0; i < 4; i++) {
        const x = (i - 1.5) * 0.04, z0 = -0.2, len = 0.09 - Math.abs(i - 1.5) * 0.015;
        fp.push(paint(tube([[x, -0.07, z0, 0.017, 0.014], [x * 1.15, -0.085, z0 - len, 0.013, 0.01]], 5, 2), C.skin));
        fp.push(spike(V3(x * 1.15, -0.085, z0 - len), V3(0, -0.5, -1), 0.06, 0.01, C.bone));
      }
      bare(ank, fp);
      return { hip, kn, ank };
    };
    this.legL = makeLeg(-1);
    this.legR = makeLeg(1);

    root.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
    this.addFur(root);
    this.root = root;
    this.hips = hips;
    this.spine = spine;
    this.neck = neck;
    this.chestMarker = new THREE.Object3D();
    this.chestMarker.position.set(0, 0.8, -0.05);
    spine.add(this.chestMarker);
    this.headMarker = new THREE.Object3D();
    this.headMarker.position.set(0, 0.25, -0.18);
    neck.add(this.headMarker);
    this.scene.add(root);

    this.rockGeo = new THREE.DodecahedronGeometry(0.3, 0);
    this.rockMat = lam(0x5a5650);
  }

  /** Zottiges Fell: kleine Haarbüschel-Karten auf allen Körperteilen */
  addFur(root) {
    const c = document.createElement("canvas");
    c.width = 64; c.height = 128;
    const g = c.getContext("2d");
    const rnd = mulberry32(66);
    g.lineCap = "round";
    for (let i = 0; i < 70; i++) {
      const x0 = 8 + rnd() * 48;
      const v = 30 + Math.floor(rnd() * 45);
      g.strokeStyle = `rgba(${v + 12},${v},${v - 8},${0.7 + rnd() * 0.3})`;
      g.lineWidth = 1 + rnd() * 2.2;
      g.beginPath();
      g.moveTo(x0, 128);
      const bend = (rnd() - 0.5) * 24;
      g.quadraticCurveTo(x0 + bend * 0.5, 64, x0 + bend, 8 + rnd() * 40);
      g.stroke();
    }
    const tex = new THREE.CanvasTexture(c);
    tex.colorSpace = THREE.SRGBColorSpace;
    const mat = patchFoliage(new THREE.MeshLambertMaterial({ map: tex, alphaTest: 0.35, side: THREE.DoubleSide, color: 0xb09c84 }),
      { wind: 0, windStart: 0, flutter: 0.0, translucency: 0.25 });
    const card = new THREE.PlaneGeometry(0.2, 0.36).translate(0, 0.16, 0);
    const counts = new Map();
    root.traverse((o) => {
      if (!o.isMesh || o.userData.noFur || o.material.type !== "MeshLambertMaterial" || !o.geometry.attributes.normal) return;
      const r = o.geometry.boundingSphere || (o.geometry.computeBoundingSphere(), o.geometry.boundingSphere);
      const t = o.geometry.type;
      if (r.radius < 0.1 || t === "ConeGeometry" || t === "CylinderGeometry" || t === "DodecahedronGeometry" || (t === "BoxGeometry" && r.radius < 0.2)) return;
      // hager: Gliedmaßen dünn befellt (Form bleibt lesbar), Rumpf und Buckel zottig
      counts.set(o, Math.round(Math.min(150, 20 + r.radius * 150)));
    });
    const up = new THREE.Vector3(), nrm = new THREE.Vector3(), side = new THREE.Vector3(), p = new THREE.Vector3();
    const m = new THREE.Matrix4(), s = new THREE.Vector3();
    for (const [mesh, n] of counts) {
      const pos = mesh.geometry.attributes.position, nor = mesh.geometry.attributes.normal;
      const im = new THREE.InstancedMesh(card, mat, n);
      for (let i = 0; i < n; i++) {
        // Stelle wählen; furMask hält z. B. Gesicht und Brust frei
        for (let tries = 0; tries < 8; tries++) {
          const k = Math.floor(rnd() * pos.count);
          p.fromBufferAttribute(pos, k);
          nrm.fromBufferAttribute(nor, k).normalize();
          if (!mesh.userData.furMask || mesh.userData.furMask(p, nrm)) break;
        }
        p.addScaledVector(nrm, -0.03);
        up.copy(nrm).multiplyScalar(0.55).add(new THREE.Vector3(0, -0.75, 0)).normalize();
        side.crossVectors(up, nrm);
        if (side.lengthSq() < 1e-4) side.set(1, 0, 0);
        side.normalize();
        const fwd = new THREE.Vector3().crossVectors(side, up).normalize();
        m.makeBasis(side, up, fwd);
        const r = mesh.geometry.boundingSphere.radius;
        const sc = (0.55 + rnd() * 0.6) * (r < 0.6 ? 0.75 : 1); // kürzere Strähnen an Armen und Beinen
        m.scale(s.set(sc, sc, sc));
        m.setPosition(p);
        im.setMatrixAt(i, m);
      }
      im.castShadow = true;
      im.frustumCulled = false;
      mesh.add(im);
    }
  }
  // ---------------- Animation ----------------
  // Vorwärts = -z. Gelenke: hip/sh.rotation.x > 0 schwingt nach vorn, kn.rotation.x < 0 beugt das Knie (Schienbein nach hinten),
  // el.rotation.x > 0 beugt den Ellbogen, jaw.rotation.x < 0 öffnet das Maul, fingers.rotation.z krümmt zur Handfläche.
  // Überlagerungen: roarT (Brüllen), windup (Ausholen beim Ansturm), attackT (Prankenhieb / Wurf-Nachschwung).

  /** Brüllen: Ton + Haltung (Kopf hoch, Arme auseinander, Maul weit auf) */
  roar() {
    G.audio.roar(this.pos);
    this.roarT = 1.4;
  }

  /** Beinhaltung → Hüfthöhe, damit die Füße am Boden bleiben (Oberschenkel 0,62 m, Schienbein 0,55 m) */
  legPose(leg, hip, knee) {
    leg.hip.rotation.x = hip;
    leg.kn.rotation.x = knee;
    leg.ank.rotation.x = -(hip + knee) * 0.85; // Fuß bleibt flach
    return 0.62 * Math.cos(hip) + 0.55 * Math.cos(hip + knee);
  }

  animate(dt) {
    const sp = this.curSpeed;
    this.walkPhase += sp * dt * 1.05; // lange Schritte
    const run = sp > 6;
    const amt = clamp(sp / 3, 0, 1) * (run ? 1 : 0.75);
    const s = Math.sin(this.walkPhase), c = Math.cos(this.walkPhase);
    const t = G.clock;
    if (this.alive) {
      const st = this.state;
      this.roarT = Math.max(0, (this.roarT || 0) - dt);
      if (this.attackT != null) { this.attackT += dt; if (this.attackT > 0.9) this.attackT = null; }
      const r = this.roarT > 0 ? Math.min(1, (1.4 - this.roarT) / 0.18, this.roarT / 0.35) : 0;
      const w = this.windup || 0;
      this.windup = Math.max(0, w - dt * 2.5);
      const a = this.attackT;
      const sw = a == null ? 0 : a < 0.32 ? 1 : 1 - (a - 0.32) / 0.58; // Gewicht des Hiebs
      const swK = a == null ? 0 : smoothstep(0, 0.26, a); // Verlauf des Hiebs
      const eating = this.eat > 0;
      const throwing = st === "throw" && !this.data.thrown;
      const pickup = throwing && this.armRaise < 0.35 ? Math.sin((this.armRaise / 0.35) * Math.PI) : 0;

      // Haltung: Buckel und Hocke je Zustand
      let hunchT = eating ? 0.95 : run ? 0.72 : st === "stalk" ? 0.55 : st === "freeze" ? 0.28 : st === "trapped" ? 0.45 : st === "scare" ? this.data.hunch ?? 0.3 : 0.24;
      hunchT += pickup * 0.6 - r * 0.35 - (throwing ? this.armRaise * 0.25 : 0) + w * 0.15;
      this.hunch = lerp(this.hunch, hunchT, Math.min(1, dt * 4));
      const crouch = eating ? 1.15 : st === "scare" ? this.data.crouch ?? 0.14 : st === "stalk" ? 0.55 : run ? 0.3 : pickup > 0 ? 0.6 * pickup : 0.14;

      // Beine
      const hL = crouch * 0.75 + s * amt * 0.7, hR = crouch * 0.75 - s * amt * 0.7;
      const kL = -(crouch * 1.45 + Math.max(0, c) * amt * 1.25), kR = -(crouch * 1.45 + Math.max(0, -c) * amt * 1.25);
      const lenL = this.legPose(this.legL, hL, kL), lenR = this.legPose(this.legR, hR, kR);
      const trapK = st === "trapped" ? Math.sin(t * 9) : 0;
      this.legL.hip.rotation.z = -0.05; this.legR.hip.rotation.z = 0.05 + trapK * 0.15;
      this.hips.position.y = 0.04 + Math.max(lenL, lenR) + 0.1 + Math.abs(s) * 0.05 * amt;
      this.hips.rotation.y = -s * amt * 0.1;
      this.hips.rotation.z = c * amt * 0.04;

      // Rumpf
      this.spine.rotation.x = -this.hunch;
      let twist = s * amt * 0.12 - w * 0.4 + (a != null ? lerp(-0.4, 0.45, swK) * sw : 0) - (throwing ? this.armRaise * 0.35 : 0);
      this.spine.rotation.y = twist;
      this.spine.rotation.z = c * amt * 0.04 + trapK * 0.18;
      const breath = run ? Math.sin(t * 6.5) * 0.04 : Math.sin(t * 1.7) * 0.025;
      this.torso.scale.set(1 + breath * 0.5, 1, 1 + breath);

      // Arme: hängen trotz Buckel senkrecht, schwingen gegengleich zu den Beinen
      const hang = this.hunch * 0.9 + 0.08 + (run ? 0.45 : st === "stalk" ? 0.3 : 0);
      const armX = { L: hang - s * amt * 0.8, R: hang + s * amt * 0.8 };
      const armZ = { L: -0.1, R: 0.1 };
      const elb = { L: 0.25 + amt * 0.35 + (st === "stalk" ? 0.35 : 0), R: 0.25 + amt * 0.35 + (st === "stalk" ? 0.35 : 0) };
      const twitch = st === "stalk" || st === "freeze" ? Math.sin(t * 7.3) * 0.08 + Math.sin(t * 3.1) * 0.06 : 0;
      const curl = { L: (run ? 0.6 : 0.3) + twitch, R: (run ? 0.6 : 0.3) - twitch };
      if (eating) { // kniet, eine Hand nach der anderen zum Maul
        const k = Math.sin(t * 2.2);
        armX.L = hang + 0.9 + Math.max(0, k) * 0.5; elb.L = 0.6 + Math.max(0, k) * 1.4;
        armX.R = hang + 0.9 + Math.max(0, -k) * 0.5; elb.R = 0.6 + Math.max(0, -k) * 1.4;
        curl.L = curl.R = 0.9;
      }
      if (st === "trapped") { armX.L += Math.sin(t * 6) * 0.9; armX.R += Math.sin(t * 6 + 2) * 0.9; armZ.L -= 0.4; armZ.R += 0.4; }
      if (throwing) { // bückt sich nach dem Stein, holt über den Kopf aus
        const k = clamp((this.armRaise - 0.25) / 0.75, 0, 1);
        armX.R = lerp(hang + 0.55 * pickup, -2.7, k); armZ.R = 0.1 + 0.2 * k; elb.R = 0.3 + k * 1.1; curl.R = 0.9;
        armX.L = lerp(armX.L, hang + 0.7, k); armZ.L = -0.25 * k;
      }
      if (w > 0) { // Ausholen: rechte Pranke hoch und zurück, linke vor, Finger gespreizt
        armX.R = lerp(armX.R, -2.0, w); armZ.R = lerp(armZ.R, 0.55, w); elb.R = lerp(elb.R, 0.9, w); curl.R = lerp(curl.R, -0.3, w);
        armX.L = lerp(armX.L, hang + 0.7, w); armZ.L = lerp(armZ.L, -0.3, w); curl.L = lerp(curl.L, -0.2, w);
      }
      if (a != null) { // Hieb von rechts oben quer nach links unten
        armX.R = lerp(armX.R, lerp(-2.0, 1.1, swK), sw); armZ.R = lerp(armZ.R, lerp(0.55, -0.4, swK), sw);
        elb.R = lerp(elb.R, lerp(0.9, 0.15, swK), sw); curl.R = lerp(curl.R, lerp(-0.3, 0.8, swK), sw);
      }
      if (r > 0) { // Brüllen: Arme auseinander, Finger gespreizt
        armX.L = lerp(armX.L, hang - 0.45, r); armX.R = lerp(armX.R, hang - 0.45, r);
        armZ.L = lerp(armZ.L, -1.0, r); armZ.R = lerp(armZ.R, 1.0, r);
        elb.L = lerp(elb.L, 0.7, r); elb.R = lerp(elb.R, 0.7, r); curl.L = lerp(curl.L, -0.35, r); curl.R = lerp(curl.R, -0.35, r);
      }
      for (const [k, arm] of [["L", this.armL], ["R", this.armR]]) {
        arm.sh.rotation.x = armX[k];
        arm.sh.rotation.z = armZ[k];
        arm.el.rotation.x = elb[k];
        arm.fingers.rotation.z = -arm.sx * curl[k];
      }
      this.handRock.visible = throwing && this.armRaise > 0.3;

      // Kopf: zum Spieler drehen, beim Lauern schief legen
      if (["stalk", "freeze", "throw", "trapped", "charge"].includes(st)) {
        const dx = G.player.pos.x - this.pos.x, dz = G.player.pos.z - this.pos.z;
        const want = clamp(angleDiff(this.heading, Math.atan2(-dx, -dz)) - twist, -1.1, 1.1);
        this.neck.rotation.y = lerp(this.neck.rotation.y, want, Math.min(1, dt * 4));
      } else this.neck.rotation.y = lerp(this.neck.rotation.y, Math.sin(t * 0.4) * 0.4, Math.min(1, dt * 2));
      const tilt = st === "freeze" ? 0.38 : st === "stalk" ? 0.14 + Math.sin(t * 0.5) * 0.1 : 0;
      this.neck.rotation.z = lerp(this.neck.rotation.z, tilt, Math.min(1, dt * 2.5));
      this.neck.rotation.x = this.hunch * 0.75 + r * 0.4 - (a != null ? 0.2 * sw : 0) + (eating ? -0.2 : 0);
      // Maul
      const chew = eating ? Math.abs(Math.sin(t * 8)) * 0.35 : 0;
      const pant = run ? 0.22 + Math.sin(t * 6.5) * 0.06 : st === "stalk" ? 0.05 + Math.max(0, Math.sin(t * 1.7)) * 0.06 : 0.02;
      const open = Math.max(chew, pant, r * 0.85, w * 0.45, sw * 0.6, st === "trapped" ? 0.4 + Math.abs(trapK) * 0.3 : 0);
      this.jaw.rotation.x = lerp(this.jaw.rotation.x, -open, Math.min(1, dt * 14));
      this.armRaise = Math.max(0, this.armRaise - (st === "throw" ? 0 : dt * 2));
    }
    this.pos.y = heightAt(this.pos.x, this.pos.z);
    this.root.position.copy(this.pos);
    this.root.rotation.y = this.heading;
    const eyesOn = this.alive && nightFactor() > 0.45 && !["rest", "flee"].includes(this.state);
    this.eyeGlows.forEach((e) => (e.visible = eyesOn));
    this.root.updateMatrixWorld(true);
  }

  /** Sterben in Stufen: zurückgeworfen (Todesschrei) → Knie knicken ein → kippt nach vorn aufs Gesicht → letzte Zuckungen */
  deathAnim(dt) {
    this.deathT += dt;
    const T = this.deathT;
    const ss = (a, b) => smoothstep(a, b, T);
    const recoil = ss(0, 0.22) * (1 - ss(0.45, 1.0));
    const kneel = ss(0.4, 1.2);
    const fall = ss(1.25, 2.1);
    const settle = T > 2.1 ? Math.sin(clamp((T - 2.1) / 0.3, 0, 1) * Math.PI) * 0.05 : 0; // kurzer Aufprall
    const twitch = (T > 3.0 && T < 3.5 ? Math.sin((T - 3) * 38) * (3.5 - T) : 0) + (T > 4.4 && T < 4.7 ? Math.sin((T - 4.4) * 30) * 0.3 : 0);
    const k = dt > 0 ? Math.min(1, dt * 14) : 1;
    const to = (obj, prop, v) => (obj[prop] = lerp(obj[prop], v, k));
    // Beine: knicken ein (Schienbeine flach nach hinten), beim Fallen strecken sie sich
    const knee = -(0.15 + 1.45 * kneel) * (1 - fall) - 0.2 * fall;
    for (const [leg, sx] of [[this.legL, -1], [this.legR, 1]]) {
      to(leg.hip.rotation, "x", 0.08 * kneel * (1 - fall) + 0.12 * fall * (sx > 0 ? 1 : 0.4));
      to(leg.hip.rotation, "z", sx * 0.08 * fall);
      to(leg.kn.rotation, "x", knee + (sx > 0 ? 0.1 : 0) * fall);
      to(leg.ank.rotation, "x", 0.9 * kneel * (1 - fall) + 0.7 * fall);
    }
    // Hüfte: erst tiefer (kniend), dann um die Knie nach vorn kippen
    const hy = lerp(1.3, 0.78, kneel);
    const th = -1.36 * fall;
    to(this.hips.rotation, "x", th);
    to(this.hips.rotation, "y", 0);
    to(this.hips.rotation, "z", 0.3 * fall);
    to(this.hips.position, "y", hy - 0.66 + 0.66 * Math.cos(th) + 0.16 * fall + settle);
    to(this.hips.position, "z", 0.66 * Math.sin(th));
    // Rumpf, Kopf, Maul
    to(this.spine.rotation, "x", 0.38 * recoil - 0.45 * kneel * (1 - fall) - 0.06 * fall);
    to(this.spine.rotation, "y", 0);
    to(this.spine.rotation, "z", 0.08 * fall);
    to(this.neck.rotation, "x", 0.55 * recoil - 0.45 * kneel * (1 - fall) - 0.1 * fall);
    to(this.neck.rotation, "y", 0.95 * fall);
    to(this.neck.rotation, "z", 0.3 * fall);
    to(this.jaw.rotation, "x", -0.8 * recoil - 0.3 * kneel);
    const breath = T > 2.5 && T < 3.6 ? Math.sin(((T - 2.5) / 1.1) * Math.PI) * 0.06 : 0; // letzter Atemzug
    this.torso.scale.set(1, 1, 1 + breath);
    // Arme: auseinandergerissen → hängen schlaff → links am Körper, rechts nach vorn ausgestreckt
    to(this.armL.sh.rotation, "x", -0.5 * recoil + 0.25 * kneel * (1 - fall) + 0.15 * fall);
    to(this.armL.sh.rotation, "z", -0.9 * recoil - 0.1 * (1 - recoil) - 0.1 * fall);
    to(this.armR.sh.rotation, "x", -0.5 * recoil + 0.25 * kneel * (1 - fall) + 2.95 * fall);
    to(this.armR.sh.rotation, "z", 0.9 * recoil + 0.1 * (1 - recoil) + 0.25 * fall);
    to(this.armL.el.rotation, "x", 0.2 + 0.15 * kneel);
    to(this.armR.el.rotation, "x", 0.2 + 0.25 * fall);
    to(this.armL.fingers.rotation, "z", 0.6 * (1 - recoil) - 0.3 * recoil);
    to(this.armR.fingers.rotation, "z", -(0.55 * (1 - recoil) - 0.3 * recoil + twitch * 0.5));
    this.handRock.visible = false;
    this.curSpeed = 0;
  }
}
