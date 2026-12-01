// Lichthöfe (leuchtende Sprites im Nebel) und Taschenlampen-Lichtkegel
import * as THREE from "three";

let glowTex = null;
function glow() {
  if (glowTex) return glowTex;
  const c = document.createElement("canvas");
  c.width = c.height = 128;
  const g = c.getContext("2d");
  const grd = g.createRadialGradient(64, 64, 0, 64, 64, 64);
  grd.addColorStop(0, "rgba(255,255,255,1)");
  grd.addColorStop(0.08, "rgba(255,255,255,0.75)");
  grd.addColorStop(0.3, "rgba(255,255,255,0.18)");
  grd.addColorStop(0.65, "rgba(255,255,255,0.04)");
  grd.addColorStop(1, "rgba(255,255,255,0)");
  g.fillStyle = grd;
  g.fillRect(0, 0, 128, 128);
  glowTex = new THREE.CanvasTexture(c);
  glowTex.colorSpace = THREE.SRGBColorSpace;
  return glowTex;
}

/** Leuchtender Hof um eine Lichtquelle. strength > 1 erzeugt Bloom. */
export function makeHalo(color, size = 2, strength = 1.5) {
  const mat = new THREE.SpriteMaterial({
    map: glow(),
    color: new THREE.Color(color).multiplyScalar(strength),
    blending: THREE.AdditiveBlending,
    depthWrite: false,
    transparent: true,
    fog: false,
  });
  const s = new THREE.Sprite(mat);
  s.scale.setScalar(size);
  s.renderOrder = 5;
  return s;
}
