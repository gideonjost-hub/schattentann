// Entwickler-Hilfe: rendert feste Kontrollansichten in ein einziges Rasterbild (spart viele Screenshots).
// Aufruf in der Konsole: await G.debugSheet()  -> zeigt ein Overlay; Klick schließt es.
import { G } from "./state.js";

/** Kontrollansichten: Name, Position (x, z), Augenhöhe, Blickziel (x, y-Versatz, z), Uhrzeit */
export const VIEWS = [
  { name: "Camp", x: -60, z: 182, h: 1.7, tx: -60, ty: 0.5, tz: 165, time: 15.5 },
  { name: "Wiese", x: -150, z: 60, h: 1.7, tx: -120, ty: 6, tz: 30, time: 13 },
  { name: "Wald", x: -135, z: 28, h: 1.6, tx: -150, ty: 1.0, tz: 10, time: 11 },
  { name: "See", x: -14, z: 32, h: 1.7, tx: 110, ty: 4.6, tz: 30, time: 16 },
  { name: "Dämmerung", x: -150, z: 60, h: 1.7, tx: -190, ty: 9, tz: 74, time: 18.4 },
  { name: "Nacht", x: -60, z: 182, h: 1.7, tx: -60, ty: 1.5, tz: 165, time: 23 },
];

export async function debugSheet(views = VIEWS, cols = 3, w = 400, h = 300) {
  const { renderer, camera, post, sky, world } = G;
  const rows = Math.ceil(views.length / cols);
  const sheet = document.createElement("canvas");
  sheet.width = cols * w; sheet.height = rows * h;
  const ctx = sheet.getContext("2d");
  const saved = { pos: camera.position.clone(), quat: camera.quaternion.clone(), time: G.time, paused: G.paused, running: G.running, vm: G.items.vm.visible };
  G.running = true; // sonst schwenkt der Startbildschirm die Kamera
  G.paused = true;
  G.items.vm.visible = false;
  for (let i = 0; i < views.length; i++) {
    const v = views[i];
    G.time = v.time;
    const y = G.heightAt(v.x, v.z) + v.h;
    camera.position.set(v.x, y, v.z);
    camera.lookAt(v.tx, G.heightAt(v.tx, v.tz) + v.ty, v.tz);
    camera.updateMatrixWorld(true);
    G.player.pos.set(v.x, y - 1.6, v.z);
    // Welt um die Kamera aktualisieren (Gras, LOD, Himmel) und zweimal rendern (LOD/Schatten einschwingen)
    const render = () => {
      camera.position.set(v.x, y, v.z);
      camera.lookAt(v.tx, G.heightAt(v.tx, v.tz) + v.ty, v.tz);
      camera.updateMatrixWorld(true);
      world.update(0.016, performance.now() / 1000, camera.position);
      sky.update(G.time, camera.position, G.heightAt(v.x, v.z));
      post.update(performance.now() / 1000, sky, 0);
      world.terrain.water.renderReflection?.(renderer, G.scene, camera, 0.5);
      G.sky.light.shadow.needsUpdate = true;
      post.render();
    };
    for (let k = 0; k < 3; k++) { render(); await new Promise((r) => requestAnimationFrame(r)); }
    render(); // direkt danach kopieren (Zeichenpuffer wird sonst geleert)
    ctx.drawImage(renderer.domElement, (i % cols) * w, Math.floor(i / cols) * h, w, h);
    ctx.fillStyle = "rgba(0,0,0,0.55)";
    ctx.fillRect((i % cols) * w, Math.floor(i / cols) * h, 110, 20);
    ctx.fillStyle = "#fff";
    ctx.font = "13px monospace";
    ctx.fillText(v.name, (i % cols) * w + 6, Math.floor(i / cols) * h + 14);
  }
  camera.position.copy(saved.pos);
  camera.quaternion.copy(saved.quat);
  G.time = saved.time;
  G.paused = saved.paused;
  G.running = saved.running;
  G.items.vm.visible = saved.vm;
  const img = document.createElement("img");
  img.src = sheet.toDataURL("image/jpeg", 0.85);
  img.style.cssText = "position:fixed;inset:0;width:100%;height:100%;object-fit:contain;background:#000;z-index:9999";
  img.onclick = () => img.remove();
  document.body.appendChild(img);
  return img;
}

/**
 * Kontrollbild der Wildtiere: Reh/Bock/Wolf in Haltungen und Gangarten, seitlich bzw. frontal.
 * Aufruf: await G.debugAnimals()   (optional eigene Liste übergeben)
 */
// [Name, Art, Variante, Optionen, Ansicht, Skalierung]
export const ANIMAL_VIEWS = [
  ["Ricke steht", "deer", 0, { speed: 0 }, "side"],
  ["Bock Flucht", "deer", 1, { speed: 8.5 }, "side"],
  ["Ricke liegt", "deer", 0, { speed: 0, lie: true }, "front3"],
  ["Kitz", "deer", 2, { speed: 0 }, "side", 0.62],
  ["Wolf steht", "wolf", 0, { speed: 0 }, "side"],
  ["Wolf heult", "wolf", 1, { speed: 0, howl: true }, "front3"],
  ["Keiler", "boar", 1, { speed: 0 }, "side"],
  ["Bache wühlt", "boar", 0, { speed: 0, graze: true }, "front3"],
  ["Frischling", "boar", 2, { speed: 1.2 }, "side", 0.45],
  ["Wolf frisst", "wolf", 0, { speed: 0, eat: true }, "front3"],
  ["Ricke äst", "deer", 0, { speed: 0, graze: true }, "front3"],
  ["Keiler Galopp", "boar", 1, { speed: 7 }, "side"],
];

export async function debugAnimals(list = ANIMAL_VIEWS, phase = 0.3, cols = 4, W = 400, H = 300) {
  const { AnimalRig } = await import("./fauna.js");
  const { camera: cam, renderer, post, sky, world, scene } = G;
  const sheet = document.createElement("canvas");
  sheet.width = W * cols; sheet.height = H * Math.ceil(list.length / cols);
  const ctx = sheet.getContext("2d");
  const saved = { running: G.running, paused: G.paused, time: G.time, vm: G.items.vm.visible, pos: cam.position.clone(), quat: cam.quaternion.clone() };
  G.running = true; G.paused = true; G.time = 13; G.items.vm.visible = false;
  const X = -132, Z = 18; // auf dem Weg (kaum Gras)
  const hidden = [];
  for (const s of world.grass?.slots || []) for (const m of Object.values(s)) if (m?.isObject3D && m.visible) { m.visible = false; hidden.push(m); }
  for (let i = 0; i < list.length; i++) {
    const [label, kind, v, o, view, scale = 1] = list[i];
    const rig = new AnimalRig(kind, v);
    const y = G.heightAt(X, Z);
    rig.root.position.set(X, y, Z);
    rig.root.scale.setScalar(scale);
    if (o.furNoShadow) rig.fur.receiveShadow = false;
    if (o.furA2C !== undefined && rig.fur.material.alphaToCoverage !== o.furA2C) {
      rig.fur.material.alphaToCoverage = o.furA2C;
      rig.fur.material.needsUpdate = true;
    }
    rig.root.rotation.y = 0; // Blick nach -z
    scene.add(rig.root);
    rig.phase = phase;
    const opts = { speed: 0, state: "idle", graze: false, look: null, alert: false, aggressive: false, ...o };
    for (let k = 0; k < 90; k++) { rig.sp = opts.speed; rig.update(1 / 60, opts, 3); }
    const sc = Math.max(0.55, scale);
    const cy = y + (kind === "deer" ? 0.8 : 0.6) * scale;
    const camAt = {
      side: [X + 2.9 * sc, cy + 0.15 * sc, Z - 0.05],
      front: [X - 0.6 * sc, cy + 0.05, Z - 2.4 * sc],
      front3: [X + 1.9 * sc, cy + 0.35 * sc, Z - 1.9 * sc],
      close: [X + 1.0 * sc, cy + 0.45 * sc, Z + 0.1],
    }[view];
    for (let k = 0; k < 3; k++) {
      cam.position.set(...camAt);
      cam.lookAt(X, cy - 0.05, Z - (kind === "deer" ? 0.1 : 0.15));
      cam.updateMatrixWorld(true);
      rig.update(0, opts, 3);
      if (o.noFur) rig.fur.visible = false;
      world.update(0.016, 1, cam.position);
      for (const m of hidden) m.visible = false;
      sky.update(G.time, cam.position, y);
      post.update(1, sky, 0);
      G.sky.light.shadow.needsUpdate = true;
      post.render();
      if (k < 2) await new Promise((r) => requestAnimationFrame(r));
    }
    ctx.drawImage(renderer.domElement, (i % cols) * W, Math.floor(i / cols) * H, W, H);
    ctx.fillStyle = "rgba(0,0,0,.6)"; ctx.fillRect((i % cols) * W, Math.floor(i / cols) * H, 150, 20);
    ctx.fillStyle = "#fff"; ctx.font = "13px monospace";
    ctx.fillText(label, (i % cols) * W + 5, Math.floor(i / cols) * H + 14);
    scene.remove(rig.root);
    rig.dispose();
  }
  for (const m of hidden) m.visible = true;
  cam.position.copy(saved.pos); cam.quaternion.copy(saved.quat);
  Object.assign(G, { running: saved.running, paused: saved.paused, time: saved.time });
  G.items.vm.visible = saved.vm;
  const img = document.createElement("img");
  img.src = sheet.toDataURL("image/jpeg", 0.88);
  img.style.cssText = "position:fixed;inset:0;width:100%;height:100%;object-fit:contain;background:#000;z-index:9999";
  img.onclick = () => img.remove();
  document.body.appendChild(img);
  return img;
}

/** Kontrollbild der Ego-Ansicht: Hand-/Waffenzustände + Camp-Details (Pickup, Kiste). Aufruf: await G.debugHands() */
export async function debugHands() {
  const { camera: cam, items: IT, renderer, post, sky, world } = G;
  const W = 400, H = 300;
  const sheet = document.createElement("canvas");
  sheet.width = W * 4; sheet.height = H * 2;
  const ctx = sheet.getContext("2d");
  const saved = { running: G.running, paused: G.paused, time: G.time, sel: IT.sel };
  G.running = true; G.paused = true; G.time = 13;
  const label = (t, i) => {
    ctx.fillStyle = "rgba(0,0,0,.6)"; ctx.fillRect((i % 4) * W, Math.floor(i / 4) * H, 170, 20);
    ctx.fillStyle = "#fff"; ctx.font = "13px monospace"; ctx.fillText(t, (i % 4) * W + 5, Math.floor(i / 4) * H + 14);
  };
  const frame = async (prep, i, t) => {
    for (let k = 0; k < 3; k++) {
      prep();
      world.update(0.016, 1, cam.position);
      sky.update(G.time, cam.position, G.heightAt(cam.position.x, cam.position.z));
      post.update(1, sky, 0);
      G.sky.light.shadow.needsUpdate = true;
      post.render();
      if (k < 2) await new Promise((r) => requestAnimationFrame(r));
    }
    ctx.drawImage(renderer.domElement, (i % 4) * W, Math.floor(i / 4) * H, W, H);
    label(t, i);
  };
  const px = -60, pz = 186;
  const view = () => { cam.position.set(px, G.heightAt(px, pz) + 1.6, pz); cam.rotation.set(-0.05, 0, 0, "YXZ"); cam.updateMatrixWorld(true); };
  const states = [
    ["Ruhe", 0, () => { IT.fireT = 9; IT.reloading = 0; }],
    ["Abzug", 0, () => { IT.fireT = 0.1; IT.reloading = 0; }],
    ["Repetieren", 0, () => { IT.fireT = 0.6; IT.reloading = 0; }],
    ["Nachladen: Hand", 0, () => { IT.fireT = 9; IT.reloading = 1.5; }],
    ["Nachladen: Druecken", 0, () => { IT.fireT = 9; IT.reloading = 1.28; }],
    ["Kamera-Ausloeser", 1, () => { IT.photoT = 0.11; IT.reloading = 0; }],
  ];
  for (let i = 0; i < states.length; i++) {
    const [t, sel, set] = states[i];
    IT.select(sel); IT.swap = 0;
    await frame(() => {
      view(); set();
      IT.reloadPose = IT.reloading > 0 ? 1 : 0;
      IT.updateViewmodel(1); // echte Viewmodel-Logik (dt=1: Position sofort am Ziel)
      set(); // Animationszeiten zurücksetzen (updateViewmodel hat sie weitergezählt)
      IT.reloadPose = IT.reloading > 0 ? 1 : 0;
      IT.animateHands(IT.slot.id, IT.models[IT.slot.id], 0);
    }, i, t);
  }
  IT.reloading = 0; IT.fireT = 9;
  IT.vm.visible = false;
  const C = { x: -60, z: 170 };
  const look = (x, z, h, tx, tz, th) => () => { cam.position.set(x, G.heightAt(x, z) + h, z); cam.lookAt(tx, G.heightAt(tx, tz) + th, tz); cam.updateMatrixWorld(true); };
  await frame(look(C.x + 1, C.z - 2, 1.7, C.x - 5, C.z - 10, 0.8), 6, "Pickup");
  await frame(look(C.x + 5.5, C.z + 7.2, 1.5, C.x + 4, C.z + 5, 0.3), 7, "Kiste");
  IT.vm.visible = true;
  IT.select(saved.sel);
  Object.assign(G, { running: saved.running, paused: saved.paused, time: saved.time });
  const img = document.createElement("img");
  img.src = sheet.toDataURL("image/jpeg", 0.85);
  img.style.cssText = "position:fixed;inset:0;width:100%;height:100%;object-fit:contain;background:#000;z-index:9999";
  img.onclick = () => img.remove();
  document.body.appendChild(img);
  return img;
}
