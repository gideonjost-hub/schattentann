// Nachbearbeitung: Lichtstrahlen, Bloom, Tonemapping, Farbkorrektur, Korn, Vignette
import * as THREE from "three";
import { EffectComposer } from "three/addons/postprocessing/EffectComposer.js";
import { RenderPass } from "three/addons/postprocessing/RenderPass.js";
import { ShaderPass } from "three/addons/postprocessing/ShaderPass.js";
import { UnrealBloomPass } from "three/addons/postprocessing/UnrealBloomPass.js";
import { OutputPass } from "three/addons/postprocessing/OutputPass.js";
import { clamp } from "../util.js";

const GodRaysShader = {
  uniforms: {
    tDiffuse: { value: null },
    sunPos: { value: new THREE.Vector2(0.5, 0.5) },
    intensity: { value: 0 },
    threshold: { value: 0.9 },
    rayColor: { value: new THREE.Color(1, 0.85, 0.6) },
  },
  vertexShader: /* glsl */ `
    varying vec2 vUv;
    void main() { vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }`,
  fragmentShader: /* glsl */ `
    uniform sampler2D tDiffuse; uniform vec2 sunPos; uniform float intensity; uniform float threshold; uniform vec3 rayColor;
    varying vec2 vUv;
    #define SAMPLES 40
    void main() {
      vec4 base = texture2D(tDiffuse, vUv);
      if (intensity <= 0.001) { gl_FragColor = base; return; }
      vec2 delta = (vUv - sunPos) / float(SAMPLES) * 0.85;
      vec2 uv = vUv;
      float decay = 1.0;
      vec3 acc = vec3(0.0);
      float jitter = fract(sin(dot(vUv, vec2(12.9898, 78.233))) * 43758.5453);
      uv -= delta * jitter;
      for (int i = 0; i < SAMPLES; i++) {
        uv -= delta;
        vec3 s = texture2D(tDiffuse, clamp(uv, 0.0, 1.0)).rgb;
        float l = dot(s, vec3(0.299, 0.587, 0.114));
        float w = smoothstep(threshold, threshold + 1.2, l);
        float near = exp(-length((uv - sunPos) * vec2(1.6, 1.0)) * 2.2);
        acc += min(s, vec3(4.0)) * w * near * decay;
        decay *= 0.965;
      }
      acc /= float(SAMPLES);
      gl_FragColor = vec4(base.rgb + acc * rayColor * intensity, base.a);
    }`,
};

const GradeShader = {
  uniforms: {
    tDiffuse: { value: null },
    time: { value: 0 },
    saturation: { value: 1 },
    contrast: { value: 1.05 },
    shadowTint: { value: new THREE.Vector3(-0.01, 0.005, 0.025) },
    highTint: { value: new THREE.Vector3(0.03, 0.015, -0.02) },
    lift: { value: 0 },
    vignette: { value: 0.3 },
    grain: { value: 0.025 },
    nv: { value: 0 },
    aberration: { value: 0.0012 },
  },
  vertexShader: GodRaysShader.vertexShader,
  fragmentShader: /* glsl */ `
    uniform sampler2D tDiffuse; uniform float time; uniform float saturation; uniform float contrast;
    uniform vec3 shadowTint; uniform vec3 highTint; uniform float lift; uniform float vignette; uniform float grain; uniform float aberration; uniform float nv;
    varying vec2 vUv;
    float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + time * 17.0) * 43758.5453); }
    void main() {
      vec2 dc = vUv - 0.5;
      float r2 = dot(dc, dc);
      vec2 off = dc * aberration * (0.5 + r2 * 4.0);
      vec3 col;
      col.r = texture2D(tDiffuse, vUv + off).r;
      col.g = texture2D(tDiffuse, vUv).g;
      col.b = texture2D(tDiffuse, vUv - off).b;
      float l = dot(col, vec3(0.299, 0.587, 0.114));
      col = mix(vec3(l), col, saturation);
      col = (col - 0.5) * contrast + 0.5;
      col += shadowTint * (1.0 - smoothstep(0.0, 0.5, l)) + highTint * smoothstep(0.4, 1.0, l);
      col = col * (1.0 - lift) + lift;
      col *= 1.0 - vignette * smoothstep(0.08, 0.55, r2 * 1.4);
      col += (hash(vUv * 1000.0) - 0.5) * grain;
      // Nachtsichtgerät: Restlichtverstärker (grün, verrauscht, Zeilen, Tunnelblick)
      if (nv > 0.5) {
        float nl = dot(col, vec3(0.3, 0.59, 0.11));
        nl = pow(clamp(nl, 0.0, 1.0), 0.6) * 1.35;
        col = vec3(0.32, 1.0, 0.42) * nl;
        col += (hash(vUv * 900.0 + 3.0) - 0.5) * 0.16;
        col *= 0.88 + 0.12 * sin(vUv.y * 900.0);
        col *= 1.0 - smoothstep(0.18, 0.32, r2);
      }
      gl_FragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
    }`,
};

export const QUALITY = {
  // msaa = Kantenglättung (Mehrfachabtastung); zusammen mit Alpha-to-Coverage glättet sie auch Blätter & Gras
  niedrig: { pixelRatio: 0.85, msaa: 2, bloom: false, rays: false, shadow: 1024, grassRadius: 2, lawn: [2, 420], treeNear: 70, flashShadow: false, reflection: false },
  mittel: { pixelRatio: 1.0, msaa: 4, bloom: true, rays: true, shadow: 2048, grassRadius: 3, lawn: [3, 650], treeNear: 110, flashShadow: false, reflection: false },
  // "hoch" rendert nativ (früher 1,5-fach + 8× MSAA = auf 1440p intern über 4K mal 8 – zu viel für 60 FPS)
  hoch: { pixelRatio: 1.0, msaa: 4, bloom: true, rays: true, shadow: 4096, grassRadius: 4, lawn: [3, 950], treeNear: 150, flashShadow: true, reflection: true },
  ultra: { pixelRatio: 1.5, msaa: 8, bloom: true, rays: true, shadow: 4096, grassRadius: 4, lawn: [4, 1000], treeNear: 150, flashShadow: true, reflection: true },
};

export class Post {
  constructor(renderer, scene, camera) {
    this.renderer = renderer;
    this.camera = camera;
    // eigener HDR-Puffer mit Mehrfachabtastung (sonst hat das Bild hinter dem Composer KEINE Kantenglättung)
    const rt = new THREE.WebGLRenderTarget(Math.max(2, innerWidth), Math.max(2, innerHeight), {
      type: THREE.HalfFloatType,
      samples: 4,
    });
    this.composer = new EffectComposer(renderer, rt);
    this.composer.addPass(new RenderPass(scene, camera));
    this.rays = new ShaderPass(GodRaysShader);
    this.composer.addPass(this.rays);
    this.bloom = new UnrealBloomPass(new THREE.Vector2(innerWidth / 2, innerHeight / 2), 0.55, 0.6, 0.92);
    this.composer.addPass(this.bloom);
    this.composer.addPass(new OutputPass());
    this.grade = new ShaderPass(GradeShader);
    this.composer.addPass(this.grade);
    this._v = new THREE.Vector3();
    this._f = new THREE.Vector3();
  }

  setSize(w, h) {
    this.composer.setSize(w, h);
  }

  setPixelRatio(r) {
    this.composer.setPixelRatio(r);
  }

  apply(q) {
    this.bloom.enabled = q.bloom;
    this.rays.enabled = q.rays;
    const max = this.composer.renderer.capabilities.maxSamples || 4;
    const s = Math.min(q.msaa ?? 4, max);
    for (const t of [this.composer.renderTarget1, this.composer.renderTarget2]) {
      if (t.samples !== s) { t.samples = s; t.dispose(); }
    }
  }

  /** pro Frame: Sonnenposition & Stimmung */
  update(t, sky, night) {
    const u = this.rays.uniforms;
    const cam = this.camera;
    const sunW = this._v.copy(sky.sunDir).multiplyScalar(500).add(cam.position);
    const fwd = cam.getWorldDirection(this._f);
    const facing = fwd.dot(sky.sunDir);
    sunW.project(cam);
    u.sunPos.value.set(sunW.x * 0.5 + 0.5, sunW.y * 0.5 + 0.5);
    const elev = sky.sunDir.y;
    const low = 1 - clamp(elev * 1.4, 0, 1);
    let k = Math.max(0, (facing - 0.1) / 0.9);
    k *= clamp((elev + 0.02) / 0.08, 0, 1);
    // Sonne weit außerhalb des Bildes: sonst tasten die Strahlen nur Wolkenkanten ab -> Streifen wie Regen
    const off = Math.max(Math.abs(u.sunPos.value.x - 0.5), Math.abs(u.sunPos.value.y - 0.5)) - 0.5;
    k *= 1 - clamp(off / 0.45, 0, 1);
    u.intensity.value = Math.min(1.1, k * (0.5 + low * 0.6 + sky.mist * 0.4));
    u.rayColor.value.copy(sky.light.color);

    const g = this.grade.uniforms;
    g.time.value = t % 100;
    g.saturation.value = 1.08 - night * 0.42; // nachts wenig Farbe – das Mondblau bleibt
    g.contrast.value = 1.06 + night * 0.06;
    // Tag: kühle Schatten, warme Lichter · Nacht: wenig Farbe, Schatten blau (Mondlicht)
    g.shadowTint.value.set(-0.012 + night * 0.002, 0.004 + night * 0.002, 0.022 + night * 0.012); // nachts blaue Schatten
    g.highTint.value.set(0.035 + night * 0.02, 0.018, -0.02 - night * 0.01);
    this.bloom.strength = 0.45 + night * 0.35;
  }

  /** Nachtsicht an/aus: Shader-Effekt + stärkere Belichtung */
  setNightVision(on) {
    if (this.nvOn === on) return;
    this.nvOn = on;
    this.baseExposure ??= this.renderer.toneMappingExposure;
    this.renderer.toneMappingExposure = on ? this.baseExposure * 4.5 : this.baseExposure;
    this.grade.uniforms.nv.value = on ? 1 : 0;
  }

  render() {
    this.composer.render();
  }
}
