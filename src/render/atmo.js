// Atmosphäre: ersetzt den Three.js-Nebel durch Distanz- + Höhennebel mit Sonnenstreuung.
// Muss importiert werden, bevor irgendein Material kompiliert wird.
import * as THREE from "three";

/** Gemeinsame Uniforms für ALLE Materialien (gleiche Objekt-Referenzen) */
export const ATMO = {
  fogSunDir: { value: new THREE.Vector3(0, 1, 0) },
  fogSunColor: { value: new THREE.Color(0, 0, 0) },
  // x = Dichte, y = Basishöhe, z = Abfall pro Meter
  fogHeight: { value: new THREE.Vector3(0.02, 0, 0.22) },
  uTime: { value: 0 },
  uWind: { value: 1 },
  // 0 = Tag, 1 = Nacht: Pflanzen verlieren nachts ihre Farbe (Dämmerungssehen)
  uNight: { value: 0 },
  // Taschenlampe: Streulicht im Nebel
  flashPos: { value: new THREE.Vector3() },
  flashDir: { value: new THREE.Vector3(0, 0, -1) },
  flashI: { value: 0 },
  flashCos: { value: Math.cos(0.4) },
};

const SC = THREE.ShaderChunk;

SC.fog_pars_vertex = /* glsl */ `
#ifdef USE_FOG
  varying float vFogDepth;
  varying vec3 vFogWorldPos;
#endif`;

SC.fog_vertex = /* glsl */ `
#ifdef USE_FOG
  vFogDepth = - mvPosition.z;
  vFogWorldPos = cameraPosition + transpose( mat3( viewMatrix ) ) * mvPosition.xyz;
#endif`;

SC.fog_pars_fragment = /* glsl */ `
#ifdef USE_FOG
  uniform vec3 fogColor;
  varying float vFogDepth;
  varying vec3 vFogWorldPos;
  uniform vec3 fogSunDir;
  uniform vec3 fogSunColor;
  uniform vec3 fogHeight;
  uniform vec3 flashPos;
  uniform vec3 flashDir;
  uniform float flashI;
  uniform float flashCos;
  #ifdef FOG_EXP2
    uniform float fogDensity;
  #else
    uniform float fogNear;
    uniform float fogFar;
  #endif
#endif`;

SC.fog_fragment = /* glsl */ `
#ifdef USE_FOG
  vec3 fRay = vFogWorldPos - cameraPosition;
  float fDist = length( fRay );
  vec3 fDir = fRay / max( fDist, 0.0001 );
  #ifdef FOG_EXP2
    float fogFactor = 1.0 - exp( - fogDensity * fogDensity * fDist * fDist );
  #else
    float fogFactor = smoothstep( fogNear, fogFar, fDist );
  #endif
  // Höhennebel (analytisches Integral einer exponentiell abfallenden Dichte)
  float hk = fogHeight.z;
  float h0 = cameraPosition.y - fogHeight.y;
  float hdy = fRay.y;
  float hInt = abs( hdy ) > 0.01
    ? ( exp( - hk * h0 ) - exp( - hk * ( h0 + hdy ) ) ) / ( hk * hdy )
    : exp( - hk * h0 );
  float hFog = 1.0 - exp( - fogHeight.x * fDist * clamp( hInt, 0.0, 2.2 ) );
  fogFactor = 1.0 - ( 1.0 - fogFactor ) * ( 1.0 - hFog );
  // Streulicht in Richtung Sonne
  float fSun = pow( max( dot( fDir, fogSunDir ), 0.0 ), 7.0 );
  vec3 fCol = fogColor + fogSunColor * fSun;
  gl_FragColor.rgb = mix( gl_FragColor.rgb, fCol, fogFactor );
  // Streulicht der Taschenlampe entlang des Sichtstrahls (weich, wird von Objekten verdeckt)
  if ( flashI > 0.0 ) {
    float sL = min( fDist, 28.0 );
    float sAcc = 0.0;
    for ( int si = 0; si < 7; si ++ ) {
      float st = ( float( si ) + 0.5 ) / 7.0 * sL;
      vec3 sx = cameraPosition + fDir * st - flashPos;
      float sd = length( sx );
      float sc = dot( sx / max( sd, 0.001 ), flashDir );
      sAcc += smoothstep( flashCos, flashCos + 0.12, sc ) / ( 1.0 + sd * sd * 0.025 );
    }
    sAcc *= sL / 7.0;
    #ifdef FOG_EXP2
      float sDens = fogDensity * 9.0 + fogHeight.x * 0.6;
    #else
      float sDens = fogHeight.x * 0.6 + 0.05;
    #endif
    gl_FragColor.rgb += vec3( 1.0, 0.93, 0.8 ) * sAcc * sDens * flashI;
  }
#endif`;

/** Fügt die gemeinsamen Uniforms in ein Shader-Objekt ein */
export function addAtmoUniforms(shader) {
  Object.assign(shader.uniforms, ATMO);
}

// Standard-Hook für alle Materialien
THREE.Material.prototype.onBeforeCompile = function (shader) {
  addAtmoUniforms(shader);
};

/** Normale bei doppelseitigen Flächen nicht umdrehen (weiche Blatt-Beleuchtung) */
const NO_FLIP_NORMAL = SC.normal_fragment_begin.replace("normal *= faceDirection;", "");

/**
 * Vegetations-Material: Wind im Vertex-Shader, Durchscheinen im Gegenlicht,
 * keine Normalen-Umkehr auf Rückseiten.
 * opts: { wind: Stärke, windStart: ab welcher lokalen Höhe, flutter, translucency, fade: [near, far] }
 */
/**
 * Weiche, geglättete Ränder für ausgestanzte Texturen (Blätter, Gras, Fell):
 * Alpha-to-Coverage nutzt die Mehrfachabtastung statt harter Pixelkanten.
 */
export function smoothAlpha(mat) {
  if (mat.alphaTest > 0 && !mat.alphaToCoverage) {
    mat.alphaToCoverage = true;
    mat.needsUpdate = true;
  }
  return mat;
}

export function patchFoliage(mat, opts = {}) {
  const o = { wind: 0.02, windStart: 1.5, flutter: 0.05, translucency: 0.6, fade: null, ...opts };
  smoothAlpha(mat);
  mat.onBeforeCompile = (shader) => {
    addAtmoUniforms(shader);
    shader.uniforms.uTranslucency = { value: o.translucency };
    shader.vertexShader = shader.vertexShader
      .replace("#include <common>", `#include <common>
        uniform float uTime; uniform float uWind;`)
      .replace("#include <begin_vertex>", `#include <begin_vertex>
        #ifdef USE_INSTANCING
          vec3 iPos = instanceMatrix[3].xyz;
        #else
          vec3 iPos = vec3( 0.0 );
        #endif
        float wPh = uTime * 1.25 + iPos.x * 0.13 + iPos.z * 0.09;
        float wH = max( position.y - ${o.windStart.toFixed(2)}, 0.0 );
        float wA = uWind * wH * ${o.wind.toFixed(4)};
        transformed.x += ( sin( wPh ) + 0.4 * sin( wPh * 2.7 ) ) * wA;
        transformed.z += cos( wPh * 0.8 ) * wA * 0.6;
        float fl = sin( uTime * 6.0 + position.x * 3.0 + position.z * 2.0 + iPos.x ) * ${o.flutter.toFixed(4)} * uWind;
        transformed.y += fl * wH * 0.2;
        ${o.fade ? `
        float camD = distance( ( modelMatrix * vec4( iPos, 1.0 ) ).xz, cameraPosition.xz );
        transformed *= smoothstep( ${o.fade[1].toFixed(1)}, ${o.fade[0].toFixed(1)}, camD );` : ""}`);
    shader.fragmentShader = shader.fragmentShader
      .replace("#include <common>", `#include <common>
        uniform float uTranslucency; uniform float uNight;`)
      .replace("#include <color_fragment>", `#include <color_fragment>
        diffuseColor.rgb = mix( diffuseColor.rgb, vec3( dot( diffuseColor.rgb, vec3( 0.3, 0.59, 0.11 ) ) ) * vec3( 0.86, 0.95, 1.08 ), uNight * 0.5 );`)
      .replace("#include <normal_fragment_begin>", NO_FLIP_NORMAL)
      .replace("#include <fog_fragment>", `
        #ifdef USE_FOG
          vec3 vdirT = normalize( vFogWorldPos - cameraPosition );
          float trT = pow( max( dot( vdirT, fogSunDir ), 0.0 ), 4.0 );
          gl_FragColor.rgb += diffuseColor.rgb * fogSunColor * trT * uTranslucency * 2.5;
        #endif
        #include <fog_fragment>`);
  };
  mat.customProgramCacheKey = () => "foliage" + JSON.stringify(o);
  return mat;
}
