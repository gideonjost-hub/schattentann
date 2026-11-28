// Prozedurale Texturen (Canvas): Tannenzweig, Laubbüschel, Rinde, Farn
import * as THREE from "three";
import { mulberry32 } from "../util.js";

function canvas(w, h) {
  const c = document.createElement("canvas");
  c.width = w;
  c.height = h;
  return [c, c.getContext("2d")];
}

function tex(c, repeat = false) {
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  if (repeat) t.wrapS = t.wrapT = THREE.RepeatWrapping;
  return t;
}

/** Herabhängender Tannenzweig: Stiel unten -> Spitze oben, nach außen schmaler */
export function pineBranchTexture() {
  const W = 256, H = 512;
  const [c, g] = canvas(W, H);
  const rnd = mulberry32(42);
  const greens = ["#2a4a2c", "#305a38", "#3a6a40", "#244424", "#477a4c", "#3e6634"];
  const needle = (x, y, ang, len, col, w = 2) => {
    g.strokeStyle = col;
    g.lineWidth = w;
    g.beginPath();
    g.moveTo(x, y);
    g.lineTo(x + Math.cos(ang) * len, y + Math.sin(ang) * len);
    g.stroke();
  };
  g.lineCap = "round";
  // Hauptstiel
  const stem = (t) => [W / 2 + Math.sin(t * 3) * 6, H - 6 - t * (H - 20)];
  // Seitenzweige
  const twigs = [];
  for (let i = 0; i < 26; i++) {
    const t = 0.04 + (i / 26) * 0.9;
    const side = i % 2 ? 1 : -1;
    const [sx, sy] = stem(t);
    const width = (1 - t) * 0.85 + 0.15;
    const len = (W * 0.46) * width * (0.8 + rnd() * 0.3);
    const ang = -Math.PI / 2 + side * (0.95 + rnd() * 0.25);
    twigs.push({ sx, sy, ang, len, t });
  }
  // dunkle Unterschicht -> Tiefe
  for (const tw of twigs) {
    for (let k = 0; k < 1; k += 0.05) {
      const x = tw.sx + Math.cos(tw.ang) * tw.len * k, y = tw.sy + Math.sin(tw.ang) * tw.len * k;
      for (let n = 0; n < 3; n++) {
        const a = tw.ang + (rnd() - 0.5) * 2.6;
        needle(x, y, a, 9 + rnd() * 9, "#0f1d10", 3);
      }
    }
  }
  // Zweige + Nadeln
  g.strokeStyle = "#3b2a1b";
  g.lineWidth = 3;
  g.beginPath();
  for (let t = 0; t <= 1; t += 0.02) { const [x, y] = stem(t); t === 0 ? g.moveTo(x, y) : g.lineTo(x, y); }
  g.stroke();
  for (const tw of twigs) {
    g.strokeStyle = "#3a2a1c";
    g.lineWidth = 1.6;
    g.beginPath();
    g.moveTo(tw.sx, tw.sy);
    g.lineTo(tw.sx + Math.cos(tw.ang) * tw.len, tw.sy + Math.sin(tw.ang) * tw.len);
    g.stroke();
    for (let k = 0; k < 1; k += 0.035) {
      const x = tw.sx + Math.cos(tw.ang) * tw.len * k, y = tw.sy + Math.sin(tw.ang) * tw.len * k;
      for (const s of [-1, 1]) {
        const a = tw.ang + s * (0.7 + rnd() * 0.5) - 0.25;
        const col = k > 0.75 && rnd() < 0.5 ? "#6a9456" : greens[Math.floor(rnd() * greens.length)];
        needle(x, y, a, 8 + rnd() * 8 * (1 - k * 0.4), col, 2);
      }
    }
  }
  // Nadeln direkt am Stiel
  for (let t = 0; t < 1; t += 0.015) {
    const [x, y] = stem(t);
    for (const s of [-1, 1]) needle(x, y, -Math.PI / 2 + s * (0.6 + rnd() * 0.6), 10 + rnd() * 10, greens[Math.floor(rnd() * greens.length)], 2);
  }
  return tex(c);
}

/** Laubbüschel in Graustufen (wird per Instanz herbstlich eingefärbt) */
export function leafClusterTexture() {
  const S = 256;
  const [c, g] = canvas(S, S);
  const rnd = mulberry32(7);
  g.strokeStyle = "#3a2c20";
  g.lineWidth = 2;
  for (let i = 0; i < 7; i++) {
    g.beginPath();
    g.moveTo(S / 2, S / 2);
    const a = rnd() * Math.PI * 2;
    g.lineTo(S / 2 + Math.cos(a) * 100, S / 2 + Math.sin(a) * 100);
    g.stroke();
  }
  for (let i = 0; i < 230; i++) {
    const a = rnd() * Math.PI * 2, r = Math.sqrt(rnd()) * 108;
    const x = S / 2 + Math.cos(a) * r, y = S / 2 + Math.sin(a) * r;
    const v = Math.floor(150 + rnd() * 105);
    const dark = r < 50 ? 0.75 : 1;
    g.fillStyle = `rgb(${Math.floor(v * dark)},${Math.floor(v * dark * (0.92 + rnd() * 0.08))},${Math.floor(v * dark * 0.85)})`;
    g.save();
    g.translate(x, y);
    g.rotate(rnd() * Math.PI * 2);
    g.beginPath();
    g.ellipse(0, 0, 9 + rnd() * 5, 4.5 + rnd() * 2.5, 0, 0, Math.PI * 2);
    g.fill();
    g.restore();
  }
  return tex(c);
}

/** Rinde (kachelbar) */
export function barkTexture() {
  const W = 128, H = 256;
  const [c, g] = canvas(W, H);
  const rnd = mulberry32(99);
  g.fillStyle = "#4a3828";
  g.fillRect(0, 0, W, H);
  for (let i = 0; i < 160; i++) {
    const x = rnd() * W, w = 1 + rnd() * 5;
    const v = rnd();
    g.fillStyle = v < 0.5 ? `rgba(25,17,11,${0.3 + rnd() * 0.5})` : `rgba(120,95,70,${0.15 + rnd() * 0.25})`;
    let y = rnd() * H;
    const len = 30 + rnd() * 140;
    g.fillRect(x, y, w, len);
    if (y + len > H) g.fillRect(x, y - H, w, len); // nahtlos
  }
  for (let i = 0; i < 40; i++) {
    g.fillStyle = `rgba(20,14,9,${0.4 + rnd() * 0.4})`;
    const x = rnd() * W, y = rnd() * H;
    g.fillRect(x, y, 6 + rnd() * 14, 1.5);
  }
  // Moos unten wird per Vertexfarbe gemacht
  return tex(c, true);
}

/** Farnwedel */
export function fernTexture() {
  const W = 128, H = 256;
  const [c, g] = canvas(W, H);
  const rnd = mulberry32(3);
  g.strokeStyle = "#2f4a22";
  g.lineWidth = 2;
  g.beginPath();
  g.moveTo(W / 2, H);
  g.quadraticCurveTo(W / 2 + 6, H / 2, W / 2 - 4, 6);
  g.stroke();
  for (let i = 0; i < 30; i++) {
    const t = i / 30;
    const y = H - 8 - t * (H - 20);
    const x = W / 2 + Math.sin(t * 2) * 4;
    const len = (1 - t) * 52 + 6;
    for (const s of [-1, 1]) {
      const v = 60 + Math.floor(rnd() * 50);
      g.fillStyle = `rgb(${Math.round(v * 0.68)},${v + 8},${Math.round(v * 0.42)})`;
      g.save();
      g.translate(x, y);
      g.rotate(s * (1.2 - t * 0.3));
      g.beginPath();
      g.ellipse(0, -len / 2, 4.5, len / 2, 0, 0, Math.PI * 2);
      g.fill();
      g.restore();
    }
  }
  return tex(c);
}

/** Einzelnes Falllaub-Blatt (hell, wird pro Instanz eingefärbt): gelappter Umriss mit Adern */
export function leafLitterTexture() {
  const S = 64;
  const [c, g] = canvas(S, S);
  const rnd = mulberry32(19);
  g.translate(S / 2, S / 2);
  g.fillStyle = "#e8e2d4";
  // Lappen entlang der Mittelrippe
  g.beginPath();
  g.ellipse(0, 2, 11, 25, 0, 0, Math.PI * 2);
  g.fill();
  for (let i = 0; i < 4; i++) {
    const y = -14 + i * 9, r = 9 - i * 0.8 + rnd() * 1.5;
    for (const sx of [-1, 1]) {
      g.beginPath();
      g.arc(sx * (9 + i * 0.5), y, r, 0, Math.PI * 2);
      g.fill();
    }
  }
  // Adern
  g.strokeStyle = "rgba(120,100,70,0.75)";
  g.lineWidth = 1.6;
  g.beginPath(); g.moveTo(0, 30); g.lineTo(0, -26); g.stroke();
  g.lineWidth = 1;
  for (let i = 0; i < 4; i++) {
    const y = -12 + i * 9;
    for (const sx of [-1, 1]) { g.beginPath(); g.moveTo(0, y + 5); g.lineTo(sx * 14, y - 2); g.stroke(); }
  }
  return tex(c);
}
