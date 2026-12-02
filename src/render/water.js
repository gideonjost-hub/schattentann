// See: Wellen, Fresnel-Spiegelung von Himmel & Ufer, Sonnenglitzern, klares Flachwasser, Seerosen
import * as THREE from "three";
import { CFG, G } from "../state.js";
import { HEIGHTS, heightAt } from "../terrain.js";
import { mulberry32 } from "../util.js";

/** kachelbare Normal-Map aus überlagerten Sinuswellen */
function waveNormalMap() {
  const N = 256;
  const h = new Float32Array(N * N);
  const rnd = mulberry32(8);
  const waves = [];
  for (let i = 0; i < 18; i++) {
    const kx = Math.round((rnd() - 0.5) * 16), ky = Math.round((rnd() - 0.5) * 16);
    if (!kx && !ky) continue;
    waves.push({ kx, ky, a: 1 / Math.hypot(kx, ky), p: rnd() * 6.28 });
  }
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
    let s = 0;
    for (const w of waves) s += Math.sin(((w.kx * x + w.ky * y) / N) * Math.PI * 2 + w.p) * w.a;
    h[y * N + x] = s;
  }
  const data = new Uint8Array(N * N * 4);
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
    const hl = h[y * N + ((x + N - 1) % N)], hr = h[y * N + ((x + 1) % N)];
    const hd = h[((y + N - 1) % N) * N + x], hu = h[((y + 1) % N) * N + x];
    let nx = (hl - hr) * 1.5, ny = (hd - hu) * 1.5, nz = 1;
    const l = Math.hypot(nx, ny, nz);
    const i = (y * N + x) * 4;
    data[i] = ((nx / l) * 0.5 + 0.5) * 255;
    data[i + 1] = ((ny / l) * 0.5 + 0.5) * 255;
    data[i + 2] = ((nz / l) * 0.5 + 0.5) * 255;
    data[i + 3] = 255;
  }
  const t = new THREE.DataTexture(data, N, N, THREE.RGBAFormat);
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.magFilter = THREE.LinearFilter;
  t.minFilter = THREE.LinearMipmapLinearFilter;
  t.generateMipmaps = true;
  t.needsUpdate = true;
  return t;
}

function heightTexture() {
  const W = CFG.SEG + 1;
  const t = new THREE.DataTexture(HEIGHTS, W, W, THREE.RedFormat, THREE.FloatType);
  t.magFilter = t.minFilter = THREE.NearestFilter;
  t.needsUpdate = true;
  return t;
}

export function buildWater(scene) {
  const L = CFG.LAKE;
  const sky = () => G.sky?.uniforms;
  const uniforms = THREE.UniformsUtils.merge([THREE.UniformsLib.fog, {
    time: { value: 0 },
    tNormal: { value: waveNormalMap() },
    tHeight: { value: heightTexture() },
    skyTop: { value: new THREE.Color(0x4f6680) },
    skyHor: { value: new THREE.Color(0x9ea7a6) },
    deepCol: { value: new THREE.Color(0x0d1c1f) },
    shallowCol: { value: new THREE.Color(0x2f6a62) },
    waterLevel: { value: CFG.WATER },
    hInfo: { value: new THREE.Vector2(CFG.HALF, CFG.SIZE) },
    dayK: { value: 1 },
    // echte Spiegelung (nur Grafikstufe "hoch")
    tReflect: { value: null },
    reflMatrix: { value: new THREE.Matrix4() },
    reflK: { value: 0 },
  }]);
  const mat = new THREE.ShaderMaterial({
    uniforms,
    fog: true,
    transparent: true,
    depthWrite: false,
    vertexShader: /* glsl */ `
      #include <common>
      #include <fog_pars_vertex>
      varying vec3 vW;
      void main() {
        vec4 wp = modelMatrix * vec4(position, 1.0);
        vW = wp.xyz;
        vec4 mvPosition = viewMatrix * wp;
        gl_Position = projectionMatrix * mvPosition;
        #include <fog_vertex>
      }`,
    fragmentShader: /* glsl */ `
      #include <common>
      #include <fog_pars_fragment>
      uniform float time; uniform sampler2D tNormal; uniform sampler2D tHeight;
      uniform vec3 skyTop; uniform vec3 skyHor; uniform vec3 deepCol; uniform vec3 shallowCol;
      uniform float waterLevel; uniform vec2 hInfo; uniform float dayK;
      uniform sampler2D tReflect; uniform mat4 reflMatrix; uniform float reflK;
      varying vec3 vW;
      void main() {
        vec2 p = vW.xz;
        vec3 n1 = texture2D(tNormal, p * 0.045 + vec2(time * 0.012, time * 0.007)).xyz * 2.0 - 1.0;
        vec3 n2 = texture2D(tNormal, p * 0.11 + vec2(-time * 0.009, time * 0.013)).xyz * 2.0 - 1.0;
        vec3 n3 = texture2D(tNormal, p * 0.31 + vec2(time * 0.02, -time * 0.017)).xyz * 2.0 - 1.0;
        vec3 n = normalize(vec3(n1.x + n2.x * 0.7 + n3.x * 0.4, 5.5, n1.y + n2.y * 0.7 + n3.y * 0.4));
        vec3 V = normalize(cameraPosition - vW);
        float dist = length(cameraPosition - vW);
        float fres = 0.03 + 0.97 * pow(1.0 - max(dot(n, V), 0.0), 5.0);
        vec3 R = reflect(-V, n);
        vec3 refl = mix(skyHor, skyTop, smoothstep(0.0, 0.6, R.y));
        // Waldrand spiegelt sich dunkel nahe am Horizont
        refl *= mix(0.22, 1.0, smoothstep(0.04, 0.3, R.y));
        if (reflK > 0.0) {
          // Spiegelbild der Szene, durch die Wellen verzerrt (Verzerrung nimmt mit der Entfernung ab)
          vec4 rc = reflMatrix * vec4(vW, 1.0);
          vec2 ruv = rc.xy / rc.w + n.xz * (0.32 / (1.0 + dist * 0.06));
          vec3 sceneRefl = texture2D(tReflect, clamp(ruv, 0.002, 0.998)).rgb;
          refl = mix(refl, sceneRefl, reflK);
        }
        // Tiefe über Höhenkarte
        vec2 huv = (vW.xz + hInfo.x) / hInfo.y;
        float ground = texture2D(tHeight, huv).r;
        float depth = max(waterLevel - ground, 0.0);
        vec3 body = mix(shallowCol, deepCol, smoothstep(0.1, 3.5, depth)) * (0.15 + 0.85 * dayK);
        vec3 col = mix(body, refl, fres);
        // Sonnen- bzw. Mondglitzern
        float spec = pow(max(dot(R, fogSunDir), 0.0), 220.0);
        col += fogSunColor * spec * 18.0;
        // Uferlinie
        float shore = 1.0 - smoothstep(0.0, 0.25, depth);
        col += vec3(0.18, 0.2, 0.18) * shore * 0.4 * dayK;
        float alpha = mix(0.25, 0.96, smoothstep(0.0, 2.2, depth));
        alpha = max(alpha, fres * 0.9);
        gl_FragColor = vec4(col, alpha);
        #include <fog_fragment>
      }`,
  });
  const geo = new THREE.CircleGeometry(L.r * 1.75, 96).rotateX(-Math.PI / 2);
  const water = new THREE.Mesh(geo, mat);
  water.position.set(L.x, CFG.WATER, L.z);
  water.renderOrder = 1;
  scene.add(water);

  // Seerosen
  const rnd = mulberry32(31);
  const pads = [];
  for (let i = 0; i < 900 && pads.length < 220; i++) {
    const a = rnd() * 6.28, r = rnd() * L.r * 1.5;
    const x = L.x + Math.cos(a) * r, z = L.z + Math.sin(a) * r;
    const d = CFG.WATER - heightAt(x, z);
    if (d < 0.25 || d > 1.6) continue;
    const n = 1 + Math.floor(rnd() * 4);
    for (let k = 0; k < n; k++) pads.push({ x: x + (rnd() - 0.5) * 1.6, z: z + (rnd() - 0.5) * 1.6, s: 0.25 + rnd() * 0.3, r: rnd() * 6.28 });
  }
  const padGeo = new THREE.CircleGeometry(1, 14, 0.35, Math.PI * 2 - 0.35).rotateX(-Math.PI / 2);
  const padMesh = new THREE.InstancedMesh(padGeo, new THREE.MeshLambertMaterial({ color: 0x3c5a2a, side: THREE.DoubleSide }), pads.length);
  const m = new THREE.Matrix4(), q = new THREE.Quaternion(), c = new THREE.Color();
  pads.forEach((p, i) => {
    q.setFromAxisAngle(THREE.Object3D.DEFAULT_UP, p.r);
    m.compose(new THREE.Vector3(p.x, CFG.WATER + 0.02, p.z), q, new THREE.Vector3(p.s, 1, p.s));
    padMesh.setMatrixAt(i, m);
    padMesh.setColorAt(i, c.setRGB(0.8 + rnd() * 0.4, 0.9 + rnd() * 0.3, 0.7 + rnd() * 0.3));
  });
  padMesh.receiveShadow = true;
  padMesh.renderOrder = 2;
  scene.add(padMesh);

  // ---------- Planare Spiegelung (gespiegelte Kamera + schiefe Near-Plane wie THREE.Reflector) ----------
  const rt = new THREE.WebGLRenderTarget(2, 2, { type: THREE.HalfFloatType, samples: 0 });
  rt.texture.generateMipmaps = false;
  uniforms.tReflect.value = rt.texture;
  const vcam = new THREE.PerspectiveCamera(); // nur Ebene 0: Gras und Teppich (Ebene 1) spiegeln sich nicht – spart viele Aufrufe
  const N = new THREE.Vector3(0, 1, 0), P0 = new THREE.Vector3(L.x, CFG.WATER, L.z);
  const camPos = new THREE.Vector3(), view = new THREE.Vector3(), target = new THREE.Vector3(), lookAt = new THREE.Vector3();
  const rot = new THREE.Matrix4(), plane = new THREE.Plane(), clip = new THREE.Vector4(), oq = new THREE.Vector4();
  const frustum = new THREE.Frustum(), pm = new THREE.Matrix4();
  geo.computeBoundingSphere();
  const bounds = geo.boundingSphere.clone();
  bounds.center.add(water.position);
  let enabled = false, fade = 0;

  function renderReflection(renderer, scene, camera, dt) {
    camera.updateMatrixWorld();
    const want = enabled && camera.position.y > CFG.WATER + 0.05 &&
      camera.position.distanceTo(P0) < 360 &&
      frustum.setFromProjectionMatrix(pm.multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse)).intersectsSphere(bounds);
    fade = want ? Math.min(1, fade + dt * 3) : 0;
    uniforms.reflK.value = fade * 0.92;
    if (!want) return;

    // Größe: halbe Bildschirmauflösung
    const size = renderer.getDrawingBufferSize(new THREE.Vector2());
    const w = Math.max(2, Math.floor(size.x * 0.5)), h = Math.max(2, Math.floor(size.y * 0.5));
    if (rt.width !== w || rt.height !== h) rt.setSize(w, h);

    camPos.setFromMatrixPosition(camera.matrixWorld);
    rot.extractRotation(camera.matrixWorld);
    view.subVectors(P0, camPos).reflect(N).negate().add(P0);
    lookAt.set(0, 0, -1).applyMatrix4(rot).add(camPos);
    target.subVectors(P0, lookAt).reflect(N).negate().add(P0);
    vcam.position.copy(view);
    vcam.up.set(0, 1, 0).applyMatrix4(rot).reflect(N);
    vcam.lookAt(target);
    vcam.far = camera.far;
    vcam.updateMatrixWorld();
    vcam.projectionMatrix.copy(camera.projectionMatrix);

    // Texturmatrix: Weltposition -> UV im Spiegelbild
    const tm = uniforms.reflMatrix.value;
    tm.set(0.5, 0, 0, 0.5, 0, 0.5, 0, 0.5, 0, 0, 0.5, 0.5, 0, 0, 0, 1);
    tm.multiply(vcam.projectionMatrix).multiply(vcam.matrixWorldInverse);

    // Schiefe Near-Plane: alles unter dem Wasser wird abgeschnitten
    plane.setFromNormalAndCoplanarPoint(N, P0).applyMatrix4(vcam.matrixWorldInverse);
    clip.set(plane.normal.x, plane.normal.y, plane.normal.z, plane.constant);
    const e = vcam.projectionMatrix.elements;
    oq.x = (Math.sign(clip.x) + e[8]) / e[0];
    oq.y = (Math.sign(clip.y) + e[9]) / e[5];
    oq.z = -1.0;
    oq.w = (1.0 + e[10]) / e[14];
    clip.multiplyScalar(2.0 / clip.dot(oq));
    e[2] = clip.x; e[6] = clip.y; e[10] = clip.z + 1.0 - 0.003; e[14] = clip.w;

    // Rendern: Wasser + Ego-Modell aus, Schattenkarten nicht neu berechnen
    const vm = G.items?.vm;
    const vmVis = vm?.visible;
    water.visible = false;
    if (vm) vm.visible = false;
    const autoShadow = renderer.shadowMap.autoUpdate;
    renderer.shadowMap.autoUpdate = false;
    const prevRT = renderer.getRenderTarget();
    renderer.setRenderTarget(rt);
    renderer.clear();
    renderer.render(scene, vcam);
    renderer.setRenderTarget(prevRT);
    renderer.shadowMap.autoUpdate = autoShadow;
    water.visible = true;
    if (vm) vm.visible = vmVis;
  }

  return {
    mesh: water,
    setReflection(on) { enabled = on; if (!on) { fade = 0; uniforms.reflK.value = 0; } },
    renderReflection,
    update(t) {
      uniforms.time.value = t;
      const s = sky();
      if (s) {
        uniforms.skyTop.value.copy(s.top.value);
        uniforms.skyHor.value.copy(s.horizon.value);
        uniforms.dayK.value = G.sky.day;
      }
    },
  };
}
