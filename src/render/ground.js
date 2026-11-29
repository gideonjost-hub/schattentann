// Detail-Texturen (kachelbar, als Helligkeits-/Farb-Multiplikator um 0.5) und Shader-Patches
// für Boden (Mischung + Relief) sowie Weltraum-Triplanar-Texturen für Felsen, Holz usw.
import * as THREE from "three";
import { mulberry32 } from "../util.js";
import { addAtmoUniforms } from "./atmo.js";
import { forestFloorTex, grassGroundTex, dirtTex, rockTex } from "./groundTex.js";

const S = 256;

function canvas() {
  const c = document.createElement("canvas");
  c.width = c.height = S;
  return [c, c.getContext("2d")];
}

/** zeichnet fn(x,y) neunfach versetzt -> nahtlos kachelbar */
function wrap(fn, x, y) {
  for (const dx of [-S, 0, S]) for (const dy of [-S, 0, S]) fn(x + dx, y + dy);
}

function blotches(g, rnd, n, rMin, rMax, colorFn, blur = 0) {
  g.filter = blur ? `blur(${blur}px)` : "none";
  for (let i = 0; i < n; i++) {
    const x = rnd() * S, y = rnd() * S, r = rMin + rnd() * (rMax - rMin);
    g.fillStyle = colorFn(rnd);
    wrap((px, py) => { g.beginPath(); g.ellipse(px, py, r, r * (0.6 + rnd() * 0.8), rnd() * 3, 0, Math.PI * 2); g.fill(); }, x, y);
  }
  g.filter = "none";
}

function strokes(g, rnd, n, len0, len1, width, colorFn, angFn = (r) => r() * Math.PI) {
  g.lineCap = "round";
  for (let i = 0; i < n; i++) {
    const x = rnd() * S, y = rnd() * S, l = len0 + rnd() * (len1 - len0), a = angFn(rnd);
    g.strokeStyle = colorFn(rnd);
    g.lineWidth = width * (0.6 + rnd() * 0.8);
    wrap((px, py) => { g.beginPath(); g.moveTo(px, py); g.lineTo(px + Math.cos(a) * l, py + Math.sin(a) * l); g.stroke(); }, x, y);
  }
}

const rgb = (r, g, b, a = 1) => `rgba(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)},${a})`;

function finish(c) {
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.NoColorSpace; // Daten, keine Farbe
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = 8;
  return t;
}

export function grassDetail() {
  const [c, g] = canvas();
  const rnd = mulberry32(11);
  g.fillStyle = rgb(0.5, 0.5, 0.5);
  g.fillRect(0, 0, S, S);
  blotches(g, rnd, 60, 14, 40, (r) => rgb(0.42 + r() * 0.18, 0.44 + r() * 0.18, 0.38 + r() * 0.12, 0.5), 8);
  strokes(g, rnd, 1400, 4, 11, 1.4, (r) => (r() < 0.5 ? rgb(0.62, 0.64, 0.46, 0.7) : rgb(0.33, 0.36, 0.28, 0.7)), (r) => -Math.PI / 2 + (r() - 0.5) * 1.6);
  blotches(g, rnd, 120, 1, 2.5, (r) => rgb(0.3, 0.27, 0.22, 0.8));
  return finish(c);
}

export function forestDetail() {
  const [c, g] = canvas();
  const rnd = mulberry32(22);
  g.fillStyle = rgb(0.5, 0.5, 0.5);
  g.fillRect(0, 0, S, S);
  blotches(g, rnd, 50, 16, 46, (r) => rgb(0.4 + r() * 0.2, 0.4 + r() * 0.18, 0.4 + r() * 0.15, 0.55), 10);
  // Nadeln
  strokes(g, rnd, 2200, 4, 9, 1.1, (r) => (r() < 0.5 ? rgb(0.66, 0.55, 0.42, 0.85) : rgb(0.3, 0.25, 0.2, 0.85)));
  // Laub
  for (let i = 0; i < 140; i++) {
    const x = rnd() * S, y = rnd() * S, a = rnd() * 3.14, w = 3 + rnd() * 4;
    const k = rnd();
    g.fillStyle = k < 0.4 ? rgb(0.78, 0.5, 0.3, 0.9) : k < 0.7 ? rgb(0.7, 0.6, 0.32, 0.9) : rgb(0.36, 0.26, 0.2, 0.9);
    wrap((px, py) => { g.beginPath(); g.ellipse(px, py, w, w * 0.5, a, 0, Math.PI * 2); g.fill(); }, x, y);
  }
  // Zweige
  strokes(g, rnd, 40, 12, 30, 2, () => rgb(0.3, 0.24, 0.18, 0.9));
  return finish(c);
}

export function dirtDetail() {
  const [c, g] = canvas();
  const rnd = mulberry32(33);
  g.fillStyle = rgb(0.5, 0.5, 0.5);
  g.fillRect(0, 0, S, S);
  blotches(g, rnd, 80, 10, 36, (r) => rgb(0.4 + r() * 0.2, 0.4 + r() * 0.18, 0.4 + r() * 0.16, 0.5), 9);
  // Steinchen mit Schatten
  for (let i = 0; i < 260; i++) {
    const x = rnd() * S, y = rnd() * S, r = 1 + rnd() * 3.2, v = 0.55 + rnd() * 0.25;
    wrap((px, py) => {
      g.fillStyle = rgb(0.28, 0.26, 0.24, 0.8);
      g.beginPath(); g.arc(px + 0.8, py + 1, r, 0, 7); g.fill();
      g.fillStyle = rgb(v, v * 0.97, v * 0.92);
      g.beginPath(); g.arc(px, py, r, 0, 7); g.fill();
    }, x, y);
  }
  strokes(g, rnd, 30, 20, 60, 1.5, () => rgb(0.32, 0.3, 0.28, 0.6));
  return finish(c);
}

export function rockDetail() {
  const [c, g] = canvas();
  const rnd = mulberry32(44);
  g.fillStyle = rgb(0.5, 0.5, 0.5);
  g.fillRect(0, 0, S, S);
  blotches(g, rnd, 70, 12, 50, (r) => rgb(0.38 + r() * 0.25, 0.38 + r() * 0.24, 0.38 + r() * 0.24, 0.55), 6);
  // Risse
  g.lineCap = "round";
  for (let i = 0; i < 26; i++) {
    let x = rnd() * S, y = rnd() * S, a = rnd() * 6.28;
    g.strokeStyle = rgb(0.18, 0.18, 0.18, 0.85);
    g.lineWidth = 0.8 + rnd() * 1.6;
    for (let k = 0; k < 10; k++) {
      const nx = x + Math.cos(a) * 8, ny = y + Math.sin(a) * 8;
      wrap((px, py) => { g.beginPath(); g.moveTo(px, py); g.lineTo(px + nx - x, py + ny - y); g.stroke(); }, x, y);
      x = nx; y = ny; a += (rnd() - 0.5) * 0.9;
    }
  }
  // Flechten / Moos
  blotches(g, rnd, 50, 2, 9, (r) => (r() < 0.6 ? rgb(0.42, 0.56, 0.34, 0.8) : rgb(0.7, 0.7, 0.55, 0.7)), 1);
  blotches(g, rnd, 600, 0.5, 1.4, (r) => (r() < 0.5 ? rgb(0.7, 0.7, 0.7) : rgb(0.3, 0.3, 0.3)));
  return finish(c);
}

export function plankDetail() {
  const [c, g] = canvas();
  const rnd = mulberry32(55);
  const boards = 8, bh = S / boards;
  for (let b = 0; b < boards; b++) {
    const v = 0.42 + rnd() * 0.16;
    g.fillStyle = rgb(v, v * 0.98, v * 0.95);
    g.fillRect(0, b * bh, S, bh);
    for (let k = 0; k < 14; k++) {
      g.strokeStyle = rgb(v - 0.12 + rnd() * 0.24, v - 0.1, v - 0.1, 0.6);
      g.lineWidth = 0.6 + rnd();
      const y = b * bh + rnd() * bh;
      g.beginPath();
      g.moveTo(0, y);
      for (let x = 0; x <= S; x += 16) g.lineTo(x, y + Math.sin(x * 0.05 + k) * 1.5);
      g.stroke();
    }
    g.fillStyle = rgb(0.15, 0.14, 0.13);
    g.fillRect(0, b * bh, S, 2);
    // Astlöcher
    if (rnd() < 0.5) {
      g.fillStyle = rgb(0.25, 0.22, 0.2, 0.9);
      g.beginPath(); g.ellipse(rnd() * S, b * bh + bh / 2, 5, 3, 0, 0, 7); g.fill();
    }
  }
  return finish(c);
}

// ------------------------------------------------------------------
const PERTURB = /* glsl */ `
vec3 gPerturb( vec3 surf_pos, vec3 surf_norm, vec2 dHdxy, float faceDir ) {
  vec3 vSigmaX = normalize( dFdx( surf_pos.xyz ) );
  vec3 vSigmaY = normalize( dFdy( surf_pos.xyz ) );
  vec3 R1 = cross( vSigmaY, surf_norm );
  vec3 R2 = cross( surf_norm, vSigmaX );
  float fDet = dot( vSigmaX, R1 ) * faceDir;
  vec3 vGrad = sign( fDet ) * ( dHdxy.x * R1 + dHdxy.y * R2 );
  return normalize( abs( fDet ) * surf_norm - vGrad );
}`;

const WORLD_VARYINGS_VERT = /* glsl */ `
  vec4 gwp = vec4( transformed, 1.0 );
  #ifdef USE_INSTANCING
    gwp = instanceMatrix * gwp;
  #endif
  gwp = modelMatrix * gwp;
  vGW = gwp.xyz;
  vec3 gn = objectNormal;
  #ifdef USE_INSTANCING
    gn = mat3( instanceMatrix ) * gn;
  #endif
  vGN = normalize( mat3( modelMatrix ) * gn );`;

/** Boden: Mischung aus Gras / Waldboden / Fels / Erde / Schnee per Vertex-Attribut "splat" */
export function patchTerrain(mat) {
  const tex = { tGrass: grassGroundTex(), tForest: forestFloorTex(), tRock: rockTex(), tDirt: dirtTex() };
  mat.onBeforeCompile = (shader) => {
    addAtmoUniforms(shader);
    for (const [k, v] of Object.entries(tex)) shader.uniforms[k] = { value: v };
    shader.vertexShader = shader.vertexShader
      .replace("#include <common>", `#include <common>
        attribute vec4 splat; varying vec4 vSplat; varying vec3 vGW; varying vec3 vGN;`)
      .replace("#include <begin_vertex>", `#include <begin_vertex>
        vSplat = splat;
        ${WORLD_VARYINGS_VERT}`);
    shader.fragmentShader = shader.fragmentShader
      .replace("#include <common>", `#include <common>
        uniform sampler2D tGrass; uniform sampler2D tForest; uniform sampler2D tRock; uniform sampler2D tDirt;
        varying vec4 vSplat; varying vec3 vGW; varying vec3 vGN;
        float gDist;
        // nah: feine Kachel (2,5 m), fern: grobe Kachel gegen sichtbare Wiederholung
        vec4 gSamp( sampler2D t, vec2 p ) {
          // leicht unscharfere Mipmap-Stufe (+0.7) -> kein Flimmern bei feiner Auflösung
          vec4 nearT = texture2D( t, p * 0.4, 0.7 );
          vec4 farT = texture2D( t, p * 0.083 + 0.37, 0.4 );
          return mix( nearT, farT, 0.25 + 0.55 * smoothstep( 12.0, 60.0, gDist ) );
        }
        ${PERTURB}`)
      .replace("#include <color_fragment>", `#include <color_fragment>
        gDist = length( vViewPosition );
        vec2 gp = vGW.xz;
        vec3 an = pow( abs( normalize( vGN ) ), vec3( 4.0 ) );
        an /= ( an.x + an.y + an.z );
        vec4 dR = texture2D( tRock, vGW.zy * 0.22 ) * an.x + texture2D( tRock, vGW.xz * 0.22 ) * an.y + texture2D( tRock, vGW.xy * 0.22 ) * an.z;
        float wF = vSplat.x, wR = vSplat.y, wD = vSplat.z, wS = vSplat.w;
        float wG = max( 0.0, 1.0 - wF - wR - wD - wS );
        vec4 gDet = gSamp( tGrass, gp ) * wG + gSamp( tForest, gp ) * wF + dR * wR + gSamp( tDirt, gp ) * wD + vec4( 0.5 ) * wS;
        gDet /= max( wG + wF + wR + wD + wS, 0.001 );
        // großflächige Helligkeits-Variation gegen Eintönigkeit
        float gMacro = texture2D( tDirt, gp * 0.011 ).r;
        vec3 gCol = mix( vec3( 0.5 ), gDet.rgb, 1.3 ) * ( 0.8 + gMacro * 0.4 );
        diffuseColor.rgb *= max( gCol * 2.0, vec3( 0.0 ) );
        float gHeight = gDet.a;`)
      .replace("#include <normal_fragment_maps>", `#include <normal_fragment_maps>
        // Relief nur in der Nähe; Ableitungen begrenzen (sonst funkeln einzelne Pixel)
        float gFade = 1.0 - smoothstep( 8.0, 35.0, gDist );
        vec2 gD = clamp( vec2( dFdx( gHeight ), dFdy( gHeight ) ), -0.08, 0.08 );
        normal = gPerturb( - vViewPosition, normal, gD * 2.2 * gFade, faceDirection );`);
  };
  mat.customProgramCacheKey = () => "terrain";
  return mat;
}

/** Weltraum-Triplanar-Detail (Felsen, Holz ...). scale = Wiederholungen pro Meter */
export function patchTriplanar(mat, tex, scale = 0.5, bump = 1.5, key = "tri") {
  mat.onBeforeCompile = (shader) => {
    addAtmoUniforms(shader);
    shader.uniforms.tDetail = { value: tex };
    shader.vertexShader = shader.vertexShader
      .replace("#include <common>", `#include <common>
        varying vec3 vGW; varying vec3 vGN;`)
      .replace("#include <begin_vertex>", `#include <begin_vertex>
        ${WORLD_VARYINGS_VERT}`);
    shader.fragmentShader = shader.fragmentShader
      .replace("#include <common>", `#include <common>
        uniform sampler2D tDetail; varying vec3 vGW; varying vec3 vGN;
        ${PERTURB}`)
      .replace("#include <color_fragment>", `#include <color_fragment>
        vec3 tn = pow( abs( normalize( vGN ) ), vec3( 4.0 ) );
        tn /= ( tn.x + tn.y + tn.z );
        float sc = ${scale.toFixed(3)};
        vec3 tDet = texture2D( tDetail, vGW.zy * sc ).rgb * tn.x + texture2D( tDetail, vGW.xz * sc ).rgb * tn.y + texture2D( tDetail, vGW.xy * sc ).rgb * tn.z;
        diffuseColor.rgb *= tDet * 2.0;
        float gHeight = dot( tDet, vec3( 0.333 ) );`)
      .replace("#include <normal_fragment_maps>", `#include <normal_fragment_maps>
        float gFade = 1.0 - smoothstep( 15.0, 45.0, length( vViewPosition ) );
        normal = gPerturb( - vViewPosition, normal, vec2( dFdx( gHeight ), dFdy( gHeight ) ) * ${bump.toFixed(2)} * gFade, faceDirection );`);
  };
  mat.customProgramCacheKey = () => key;
  return mat;
}
