// Entwickler-Hilfe: rendert feste Kontrollansichten in ein einziges Rasterbild (spart viele Screenshots).
// Aufruf in der Konsole: await G.debugSheet()  -> zeigt ein Overlay; Klick schließt es.
import * as THREE from "three";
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
