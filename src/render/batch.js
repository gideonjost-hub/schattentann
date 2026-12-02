// Feste Teile einer Gruppe je Material zu einem Mesh verschmelzen: aus hunderten Einzelteilen
// (Bretter, Pfosten, Kisten …) werden wenige Zeichenaufrufe – auch im Schattendurchgang.
import * as THREE from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";

const NOOP = THREE.Object3D.prototype.onBeforeRender;
const own = (o, k) => Object.prototype.hasOwnProperty.call(o, k);

/** Einfarbiges Lambert ohne Texturen/Leuchten/eigenen Shader: Farbe lässt sich in die Eckpunkte backen,
 *  dann teilen sich alle diese Teile EIN Material (sonst bliebe je Farbe ein Aufruf) */
const bakeable = (m) => m.isMeshLambertMaterial && !m.map && !m.alphaMap && !m.emissiveMap && !m.lightMap && !m.aoMap
  && m.emissive.getHex() === 0 && m.opacity === 1 && m.alphaTest === 0 && !own(m, "onBeforeCompile") && !own(m, "customProgramCacheKey");
const BAKED = new Map();
function bakedMat(m) {
  const k = `${m.side}|${m.flatShading}|${m.fog}|${m.wireframe}`;
  if (!BAKED.has(k)) BAKED.set(k, new THREE.MeshLambertMaterial({ vertexColors: true, side: m.side, flatShading: m.flatShading, fog: m.fog, wireframe: m.wireframe }));
  return BAKED.get(k);
}

/**
 * mergeStatic(root, keep): verschmilzt alle deckenden Meshes unter root, die nicht in keep stehen.
 *  keep = Objekte (samt Kindern), die einzeln bleiben müssen, weil Code sie später bewegt,
 *  ein-/ausblendet oder entfernt. Lichter, Punkte, Halos, Transparentes und Unsichtbares bleiben ohnehin.
 *  Danach darf sich innerhalb von root nichts Verschmolzenes mehr bewegen; root selbst schon.
 *  Gibt die Zahl der eingesparten Meshes zurück.
 */
export function mergeStatic(root, keep = []) {
  const skip = new Set(keep.filter(Boolean));
  root.updateMatrixWorld(true);
  const inv = root.matrixWorld.clone().invert();
  const buckets = new Map();
  const taken = new Set();

  // Nachordnung: ein Mesh mit Kindern geht nur mit, wenn alle Kinder mitgehen
  const visit = (o) => {
    if (skip.has(o) || o.userData.dynamic || !o.visible) return false;
    let all = true;
    for (const c of o.children) if (!visit(c)) all = false;
    if (o === root) return false;
    if (!o.isMesh) return all && (o.type === "Group" || o.type === "Object3D");
    const m = o.material;
    if (!all || o.isInstancedMesh || o.isSkinnedMesh || Array.isArray(m) || m.transparent || m.blending !== THREE.NormalBlending) return false;
    if (o.morphTargetInfluences || o.onBeforeRender !== NOOP || o.matrixWorld.determinant() < 0) return false;
    if (!o.geometry.attributes.position || !o.geometry.attributes.normal) return false;
    const key = `${bakeable(m) ? "bake|" + m.side + m.flatShading + m.fog + m.wireframe : m.uuid}|${o.castShadow}|${o.receiveShadow}|${o.renderOrder}|${o.frustumCulled}`;
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key).push(o);
    taken.add(o);
    return true;
  };
  visit(root);

  let saved = 0;
  const rel = new THREE.Matrix4();
  for (const list of buckets.values()) {
    if (list.length < 2) { taken.delete(list[0]); continue; }
    const bake = bakeable(list[0].material);
    const m = bake ? bakedMat(list[0].material) : list[0].material;
    const wantUv = !!(m.map || m.alphaMap || m.normalMap || m.bumpMap || m.emissiveMap) || list.every((o) => o.geometry.attributes.uv);
    const geos = list.map((o) => {
      const src = o.geometry;
      const g = new THREE.BufferGeometry();
      g.setAttribute("position", src.attributes.position.clone());
      g.setAttribute("normal", src.attributes.normal.clone());
      if (wantUv) g.setAttribute("uv", src.attributes.uv ? src.attributes.uv.clone() : new THREE.Float32BufferAttribute(new Float32Array(src.attributes.position.count * 2), 2));
      if (m.vertexColors) {
        const n = src.attributes.position.count, sc = src.attributes.color, om = o.material;
        const c = new Float32Array(n * 3);
        const useSrc = sc && (!bake || om.vertexColors);
        for (let i = 0; i < n; i++) {
          const r = useSrc ? sc.getX(i) : 1, gg = useSrc ? sc.getY(i) : 1, b = useSrc ? sc.getZ(i) : 1;
          c[i * 3] = r * (bake ? om.color.r : 1); c[i * 3 + 1] = gg * (bake ? om.color.g : 1); c[i * 3 + 2] = b * (bake ? om.color.b : 1);
        }
        g.setAttribute("color", new THREE.Float32BufferAttribute(c, 3));
      }
      if (src.index) g.setIndex(src.index.clone());
      else g.setIndex([...Array(src.attributes.position.count).keys()]);
      rel.multiplyMatrices(inv, o.matrixWorld);
      g.applyMatrix4(rel);
      return g;
    });
    const merged = mergeGeometries(geos, false);
    geos.forEach((g) => g.dispose());
    if (!merged) { list.forEach((o) => taken.delete(o)); continue; }
    const mesh = new THREE.Mesh(merged, m);
    const o0 = list[0];
    mesh.castShadow = o0.castShadow;
    mesh.receiveShadow = o0.receiveShadow;
    mesh.renderOrder = o0.renderOrder;
    mesh.frustumCulled = o0.frustumCulled;
    mesh.name = "merged";
    root.add(mesh);
    saved += list.length - 1;
  }
  // Verschmolzene Originale entfernen (leere Gruppen bleiben: Code hält evtl. Verweise darauf)
  for (const o of taken) o.parent?.remove(o);
  return saved;
}
