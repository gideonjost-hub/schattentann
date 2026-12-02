// Himmel, Sonne/Mond, Sterne, Nebel und Tageszeit-Beleuchtung
import * as THREE from "three";
import { smoothstep, clamp, lerp } from "./util.js";
import { ATMO } from "./render/atmo.js";
import { CFG, G, nightFactor } from "./state.js";

const C = (h) => new THREE.Color(h);
const NIGHT_TOP = C(0x050c1e), NIGHT_HOR = C(0x2b3f68); // Nachthimmel heller als der Wald → Kronen als Silhouette
const DAY_TOP = C(0x4f6680), DAY_HOR = C(0x9ea7a6);
const DUSK_HOR = C(0xa8785e), DUSK_TOP = C(0x3a3c5a);
const MIST = C(0x8a9096);

export class Sky {
  constructor(scene) {
    this.scene = scene;
    this.sunDir = new THREE.Vector3(0, 1, 0);
    this.uniforms = {
      top: { value: new THREE.Color() },
      horizon: { value: new THREE.Color() },
      sunDir: { value: this.sunDir },
      sunCol: { value: new THREE.Color(0xffd9a8) },
      sunAmt: { value: 1 },
      uTime: ATMO.uTime,
      moonDir: { value: new THREE.Vector3(0, -1, 0) },
      moonAmt: { value: 0 },
      starAmt: { value: 0 },
      starRot: { value: 0 },
      cloudLit: { value: new THREE.Color(1, 1, 1) },
      cloudDark: { value: new THREE.Color(0.5, 0.5, 0.55) },
      cloudCover: { value: 0.5 },
    };
    const mat = new THREE.ShaderMaterial({
      uniforms: this.uniforms,
      side: THREE.BackSide,
      depthWrite: false,
      vertexShader: /* glsl */ `
        varying vec3 vDir;
        void main() {
          vDir = position;
          gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        }`,
      fragmentShader: /* glsl */ `
        uniform vec3 top; uniform vec3 horizon; uniform vec3 sunDir; uniform vec3 sunCol; uniform float sunAmt;
        uniform float uTime; uniform vec3 moonDir; uniform float moonAmt; uniform float starAmt; uniform float starRot;
        uniform vec3 cloudLit; uniform vec3 cloudDark; uniform float cloudCover;
        varying vec3 vDir;

        float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
        float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
        float vnoise(vec2 p) {
          vec2 i = floor(p), f = fract(p);
          vec2 u = f * f * (3.0 - 2.0 * f);
          return mix(mix(hash2(i), hash2(i + vec2(1, 0)), u.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), u.x), u.y);
        }
        float fbm(vec2 p) {
          float v = 0.0, a = 0.5;
          mat2 r = mat2(0.8, 0.6, -0.6, 0.8);
          for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = r * p * 2.03 + 11.3; a *= 0.5; }
          return v;
        }

        void main() {
          vec3 d = normalize(vDir);
          float h = d.y;
          vec3 col = mix(horizon, top, smoothstep(-0.02, 0.55, h));
          col = mix(col, horizon * 0.55, smoothstep(0.0, -0.25, h));
          vec3 sd = normalize(sunDir);
          float s = max(dot(d, sd), 0.0);
          col += sunCol * (pow(s, 900.0) * 6.0 + pow(s, 14.0) * 0.22) * sunAmt;

          // Sterne (prozedural, drehen langsam mit)
          if (starAmt > 0.01 && h > 0.0) {
            float cr = cos(starRot), sr = sin(starRot);
            vec3 q = vec3(cr * d.x - sr * d.z, d.y, sr * d.x + cr * d.z) * 260.0;
            vec3 ci = floor(q);
            float hs = hash3(ci);
            if (hs > 0.9935) {
              float r = length(fract(q) - 0.5);
              float b = (hs - 0.9935) / 0.0065;
              float tw = 0.65 + 0.35 * sin(uTime * (2.0 + b * 3.0) + hs * 80.0);
              col += vec3(0.82, 0.88, 1.0) * smoothstep(0.32, 0.0, r) * (0.35 + b * 1.4) * tw * starAmt * smoothstep(0.0, 0.15, h);
            }
          }
          // Mond: Scheibe mit leichten Flecken + Hof
          float m = dot(d, normalize(moonDir));
          if (moonAmt > 0.0) {
            float disc = smoothstep(0.99955, 0.99972, m);
            vec2 mp = (d - normalize(moonDir) * m).xz * 900.0;
            float spots = 0.82 + 0.18 * vnoise(mp * 0.6) ;
            col += vec3(0.9, 0.94, 1.0) * disc * 1.5 * spots * moonAmt;
            col += vec3(0.5, 0.58, 0.75) * (pow(max(m, 0.0), 600.0) * 0.5 + pow(max(m, 0.0), 30.0) * 0.06) * moonAmt;
          }

          // Wolken: Rauschen auf einer Wolkenebene, ziehen langsam, Selbstschatten Richtung Sonne/Mond
          if (h > -0.03) {
            float hh = max(h, 0.0);
            vec2 uv = d.xz / (hh + 0.12) * 2.2 + vec2(uTime * 0.012, uTime * 0.005);
            float n = fbm(uv);
            float cov = cloudCover;
            float dens = smoothstep(cov, cov + 0.22, n + 0.12 * fbm(uv * 3.1 + 7.0) - 0.06);
            vec3 ld = sunAmt > 0.01 ? sd : normalize(moonDir);
            float n2 = fbm(uv + ld.xz * 0.09);
            float lit = clamp(0.55 + (n - n2) * 4.5, 0.0, 1.0);
            vec3 cc = mix(cloudDark, cloudLit, lit);
            // helle Ränder in Richtung Sonne / Mond
            float toL = max(dot(d, ld), 0.0);
            cc += (sunAmt > 0.01 ? sunCol * 1.4 : vec3(0.16, 0.19, 0.26) * moonAmt) * pow(toL, 8.0) * (1.0 - dens);
            float fade = smoothstep(-0.03, 0.2, h);
            col = mix(col, cc, dens * fade * 0.94);
          }
          gl_FragColor = vec4(col, 1.0);
          #include <tonemapping_fragment>
          #include <colorspace_fragment>
        }`,
    });
    this.dome = new THREE.Mesh(new THREE.SphereGeometry(700, 32, 16), mat);
    this.dome.renderOrder = -2;
    this.dome.frustumCulled = false;
    scene.add(this.dome);

    // Sterne
    const n = 1800;
    const pos = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) {
      const u = Math.random() * 2 - 1, a = Math.random() * Math.PI * 2;
      const y = Math.abs(u) * 0.95 + 0.05;
      const r = Math.sqrt(1 - y * y);
      pos[i * 3] = Math.cos(a) * r * 650;
      pos[i * 3 + 1] = y * 650;
      pos[i * 3 + 2] = Math.sin(a) * r * 650;
    }
    const sg = new THREE.BufferGeometry();
    sg.setAttribute("position", new THREE.BufferAttribute(pos, 3));
    this.starMat = new THREE.PointsMaterial({ color: 0xcfd8ff, size: 1.6, sizeAttenuation: false, transparent: true, fog: false, depthWrite: false });
    this.stars = new THREE.Points(sg, this.starMat);
    this.stars.renderOrder = -1;
    this.stars.frustumCulled = false;
    this.stars.visible = false; // Sterne werden jetzt im Himmels-Shader gezeichnet (Wolken verdecken sie)
    scene.add(this.stars);

    this.moon = new THREE.Mesh(new THREE.SphereGeometry(13, 20, 14), new THREE.MeshBasicMaterial({ color: new THREE.Color(0xdfe6f2).multiplyScalar(2.2), fog: false }));
    this.moon.renderOrder = -1;
    scene.add(this.moon);

    // Licht
    this.light = new THREE.DirectionalLight(0xffffff, 2);
    this.light.castShadow = true;
    this.light.shadow.mapSize.set(2048, 2048);
    const sc = this.light.shadow.camera;
    sc.left = -70; sc.right = 70; sc.top = 70; sc.bottom = -70; sc.near = 1; sc.far = 500;
    this.light.shadow.bias = -0.0004;
    this.light.shadow.normalBias = 0.05;
    scene.add(this.light);
    scene.add(this.light.target);

    this.hemi = new THREE.HemisphereLight(0x8899aa, 0x2a2418, 0.8);
    scene.add(this.hemi);

    scene.fog = new THREE.FogExp2(0x000000, 0.01);
    this.fogColor = new THREE.Color();
    this.day = 1;
    this.mist = 0;
  }

  /** shadowTick: nur in Bildern mit neuer Schattenkarte die Schattenkamera nachführen (sonst zittern Schatten) */
  update(time, camPos, groundY = camPos.y - 1.7, shadowTick = true) {
    const t = ((time % 24) + 24) % 24;
    // Sonnenbogen: Aufgang 6:00, Untergang 19:30 (Tag länger als Nacht)
    const SR = CFG.SUNRISE, SS = CFG.SUNSET;
    let a;
    if (t >= SR && t <= SS) a = ((t - SR) / (SS - SR)) * Math.PI;
    else a = Math.PI + ((t > SS ? t - SS : t + 24 - SS) / (24 - (SS - SR))) * Math.PI;
    this.sunDir.set(Math.cos(a) * 0.85, Math.sin(a), 0.4).normalize();
    const elev = this.sunDir.y;
    // Helligkeit folgt der weichen Spielnacht-Kurve (19–22 Uhr), nicht nur dem Sonnenstand
    const nfT = nightFactor();
    const day = Math.min(smoothstep(-0.12, 0.3, elev) * 0.5 + 0.5, 1) * (1 - nfT);
    const dusk = (1 - smoothstep(0.02, 0.3, Math.abs(elev + 0.03))) * (elev > -0.2 ? 1 : 0);
    // Wetter (weather.js): Bedeckung dunkelt den Tag ab, Nebel/Regen verdichten den Dunst, Blitze erhellen kurz
    const W = G.weather?.k || { fog: 0, rain: 0, cloud: 0, dark: 0 };
    const flash = G.weather?.flash || 0;
    this.day = day * (1 - W.dark * 0.3);

    const top = this.uniforms.top.value, hor = this.uniforms.horizon.value;
    top.copy(NIGHT_TOP).lerp(DAY_TOP, day).lerp(DUSK_TOP, dusk * 0.5);
    hor.copy(NIGHT_HOR).lerp(DAY_HOR, day).lerp(DUSK_HOR, dusk * 0.4);
    // graue Wolkendecke
    const grey = C(0x6c7378).multiplyScalar(0.15 + 0.85 * day);
    top.lerp(grey, W.cloud * 0.7); hor.lerp(grey.multiplyScalar(1.15), W.cloud * 0.55);
    if (flash > 0) { top.lerp(C(0xc8d4ff), flash * 0.6); hor.lerp(C(0xd8e0ff), flash * 0.7); }

    // Morgennebel 5–9 Uhr
    const mist = smoothstep(4.5, 6.5, t) * (1 - smoothstep(7.5, 9.5, t));
    this.fogColor.copy(hor).multiplyScalar(0.92).lerp(MIST, mist * 0.5 * day);
    this.fogColor.lerp(C(0x7e868c).multiplyScalar(0.12 + 0.88 * day), W.fog * 0.55);
    if (flash > 0) this.fogColor.lerp(C(0x56617a), flash * 0.35);
    this.scene.fog.color.copy(this.fogColor);
    // Nebel nachts lichter als früher (Sichtweite statt Wand), dichter erst spät
    this.scene.fog.density = 0.0033 + Math.pow(nfT, 1.4) * 0.0075 + mist * 0.0025 + W.fog * 0.016 + W.rain * 0.005;
    this.mist = mist;
    this.uniforms.sunAmt.value = smoothstep(-0.08, 0.05, elev);

    // Licht: Sonne am Tag, Mond in der Nacht
    const L = this.light;
    if (elev > -0.04) {
      const k = smoothstep(-0.04, 0.35, elev);
      L.intensity = 2.5 * k * (1 - W.dark * 0.8);
      L.color.setRGB(1, 0.78 + 0.2 * k, 0.6 + 0.35 * k);
      L.position.copy(this.sunDir).multiplyScalar(200).add(camPos);
    } else {
      const k = smoothstep(-0.04, -0.3, elev);
      L.intensity = 0.8 * k * (1 - W.dark * 0.6);
      L.color.setRGB(0.5, 0.62, 1.0);
      L.position.copy(this.sunDir).multiplyScalar(-200).add(camPos);
    }
    // Schattenkamera auf Texel-Raster einrasten (weniger Flimmern)
    const snap = 140 / 2048;
    if (shadowTick || !this._lp) {
      L.target.position.set(
        Math.round(camPos.x / snap) * snap,
        camPos.y,
        Math.round(camPos.z / snap) * snap
      );
      L.position.add(L.target.position).sub(camPos);
      (this._lp ??= new THREE.Vector3()).copy(L.position);
      (this._lt ??= new THREE.Vector3()).copy(L.target.position);
    } else {
      L.position.copy(this._lp);
      L.target.position.copy(this._lt);
    }

    this.hemi.intensity = (0.36 + day * 0.66) * (1 - W.dark * 0.25) + flash * 1.5;
    this.hemi.color.copy(top).lerp(C(0xb0bccc), 0.5 * day).lerp(C(0x40568a), 1 - day);
    this.hemi.groundColor.setRGB(0.09 * day + 0.02, 0.08 * day + 0.025, 0.06 * day + 0.04);

    this.dome.position.copy(camPos);
    this.stars.position.copy(camPos);
    this.stars.rotation.y = time * 0.01;
    this.starMat.opacity = clamp(1 - day * 1.6, 0, 1) * 0.9;
    this.moon.position.copy(this.sunDir).multiplyScalar(-600).add(camPos);
    this.moon.visible = false; // Mond im Himmels-Shader
    const u = this.uniforms;
    u.moonDir.value.copy(this.sunDir).negate();
    u.moonAmt.value = smoothstep(0.1, -0.1, elev);
    u.starAmt.value = clamp(1 - day * 1.6, 0, 1) * 1.25;
    u.starRot.value = time * 0.01;
    // Wolken: Bedeckung schwankt über die Tage, Farbe nach Tageszeit
    u.cloudCover.value = Math.min(0.98, 0.44 + 0.2 * nfT + 0.08 * Math.sin(time * 0.11) + 0.04 * Math.sin(time * 0.37 + 1.3) + W.cloud * 0.5);
    const night = (1 - day) * (1 - dusk * 0.85); // in der Dämmerung bleiben die Wolken farbig
    u.cloudLit.value.setRGB(1.02, 0.99, 0.95).multiplyScalar(0.25 + 0.95 * day)
      .lerp(new THREE.Color(0.075, 0.088, 0.12), night * 0.95) // vom Mond angeleuchtet
      .lerp(new THREE.Color(1.2, 0.74, 0.56), dusk * 0.65);
    u.cloudDark.value.copy(hor).multiplyScalar(0.7).lerp(new THREE.Color(0.46, 0.48, 0.52), 0.4 * day)
      .lerp(new THREE.Color(0.045, 0.055, 0.08), night * 0.9)
      .lerp(new THREE.Color(0.28, 0.2, 0.26), dusk * 0.45);

    // Atmosphären-Uniforms: Streulicht der Sonne (tags) bzw. des Mondes (nachts)
    if (elev > -0.04) {
      ATMO.fogSunDir.value.copy(this.sunDir);
      ATMO.fogSunColor.value.copy(L.color).multiplyScalar(L.intensity * 0.2);
    } else {
      ATMO.fogSunDir.value.copy(this.sunDir).negate();
      ATMO.fogSunColor.value.setRGB(0.07, 0.09, 0.15).multiplyScalar(smoothstep(-0.04, -0.3, elev)); // Mondschein im Dunst
    }
    // Bodennebel: liegt in Senken rund um die Höhe des Spielers, nachts & morgens dichter
    ATMO.uNight.value = nfT;
    const h = ATMO.fogHeight.value;
    const dens = lerp(0.004, 0.02, nfT) + mist * 0.018;
    h.x = dens + W.fog * 0.025;
    h.y = lerp(h.y, groundY - 0.6, 0.05);
    h.z = 0.21;
  }
}
