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

/** Sichtbarer Lichtkegel (nur im Nebel/Dunkeln wirksam) */
export function makeBeam(length = 16, angle = 0.42) {
  const r = Math.tan(angle) * length;
  const geo = new THREE.ConeGeometry(r, length, 32, 8, true);
  geo.rotateX(Math.PI / 2);
  geo.translate(0, 0, -length / 2);
  const mat = new THREE.ShaderMaterial({
    uniforms: { strength: { value: 0 }, color: { value: new THREE.Color(1, 0.94, 0.82) }, len: { value: length } },
    vertexShader: /* glsl */ `
      varying float vAlong; varying vec3 vN; varying vec3 vV;
      uniform float len;
      void main() {
        vAlong = clamp(-position.z / len, 0.0, 1.0);
        vec4 mv = modelViewMatrix * vec4(position, 1.0);
        vN = normalize(normalMatrix * normal);
        vV = normalize(-mv.xyz);
        gl_Position = projectionMatrix * mv;
      }`,
    fragmentShader: /* glsl */ `
      uniform float strength; uniform vec3 color;
      varying float vAlong; varying vec3 vN; varying vec3 vV;
      void main() {
        float edge = pow(1.0 - abs(dot(vN, vV)), 1.5);
        float a = strength * pow(1.0 - vAlong, 1.6) * smoothstep(0.0, 0.12, vAlong) * (0.35 + 0.65 * (1.0 - edge));
        gl_FragColor = vec4(color * a, 1.0);
      }`,
    transparent: true,
    depthWrite: false,
    blending: THREE.AdditiveBlending,
    side: THREE.DoubleSide,
  });
  const m = new THREE.Mesh(geo, mat);
  m.frustumCulled = false;
  m.renderOrder = 4;
  return m;
}
