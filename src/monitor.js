// Kontrollraum im Bauwagen: Live-Bilder aller Wildkameras (IR-Nachtsicht), Bewegungsalarm.
// Pro Frame wird höchstens EINE Kamera neu gerendert (reihum), ohne Schatten-Neuberechnung.
import { G } from "./state.js";
import { fmtTime } from "./util.js";
import { L } from "./i18n.js";

export class Monitor {
  constructor() {
    const el = document.createElement("div");
    el.id = "monitorOverlay";
    el.className = "overlay hidden";
    el.innerHTML = `
      <div class="monitor">
        <div class="mon-head"><span>${L("ÜBERWACHUNG · BAUWAGEN", "SURVEILLANCE · TRAILER")}</span><span class="mon-time"></span></div>
        <div class="mon-grid"></div>
        <div class="mon-foot">${L("[E] schließen · Kameras laufen weiter, auch wenn du nicht hinsiehst", "[E] close · cameras keep running even when you are not watching")}</div>
      </div>`;
    document.body.appendChild(el);
    this.grid = el.querySelector(".mon-grid");
    this.timeEl = el.querySelector(".mon-time");
    this.tiles = new Map();
    this.order = [];
    this.next = 0;
    this.t = 0;
  }

  open() {
    G.hud.openOverlay("monitor");
    this.sync();
    G.audio.click();
  }

  cams() {
    return G.placed.filter((o) => o.type === "trailcam").sort((a, b) => a.num - b.num);
  }

  sync() {
    const cams = this.cams();
    const key = cams.map((c) => c.num).join(",");
    if (key === this.key) return;
    this.key = key;
    this.grid.innerHTML = "";
    this.tiles.clear();
    if (!cams.length) {
      this.grid.innerHTML = L('<p class="mon-empty">Keine Wildkameras aufgestellt.<br>Stelle tagsüber Kameras [3] an Spuren, Kadavern oder Ködern auf –<br>dann siehst du hier nachts, was dort vorbeikommt.</p>', '<p class="mon-empty">No trail cameras set up.<br>During the day, set up cameras [3] at tracks, carcasses or bait –<br>then at night you can see here what passes by.</p>');
      return;
    }
    for (const c of cams) {
      const wrap = document.createElement("div");
      wrap.className = "mon-tile";
      const cv = document.createElement("canvas");
      cv.width = 256; cv.height = 144;
      const lab = document.createElement("div");
      lab.className = "mon-label";
      lab.textContent = `CAM ${c.num}`;
      wrap.append(cv, lab);
      this.grid.appendChild(wrap);
      this.tiles.set(c, { wrap, cv, lab });
    }
    this.order = cams;
    this.next = 0;
  }

  noise(cv, text) {
    const ctx = cv.getContext("2d");
    const img = ctx.createImageData(cv.width, cv.height);
    for (let i = 0; i < img.data.length; i += 4) {
      const v = Math.random() * 120;
      img.data[i] = img.data[i + 1] = img.data[i + 2] = v;
      img.data[i + 3] = 255;
    }
    ctx.putImageData(img, 0, 0);
    ctx.fillStyle = "rgba(0,0,0,.6)";
    ctx.fillRect(60, 56, 136, 30);
    ctx.fillStyle = "#e04030";
    ctx.font = "bold 14px monospace";
    ctx.fillText(text, 74, 76);
  }

  /** Die vier Röhrenmonitore im Bauwagen: live, sobald man in der Nähe ist (eine Kamera pro 0,25 s) */
  updateCabinScreens(dt) {
    const cab = G.world.cabin;
    if (!cab) return;
    const g = cab.group.position, pp = G.player.pos;
    if (Math.hypot(g.x - pp.x, g.z - pp.z) > 18 || G.overlay === "monitor") return;
    this.st = (this.st || 0) - dt;
    if (this.st > 0) return;
    this.st = 0.25;
    const ctx = cab.actx, cams = this.cams().slice(0, 4);
    const power = !G.camp || G.camp.power();
    if (!this.tileCv) { this.tileCv = document.createElement("canvas"); this.tileCv.width = 256; this.tileCv.height = 144; }
    this.sNext = ((this.sNext ?? -1) + 1) % 4;
    for (let k = 0; k < 4; k++) {
      // pro Schritt eine Kamera neu rendern, leere Kacheln/Rauschen nur selten
      if (k !== this.sNext) continue;
      const x = (k % 2) * 256, y = Math.floor(k / 2) * 144;
      const c = cams[k];
      if (!power) { ctx.fillStyle = "#020302"; ctx.fillRect(x, y, 256, 144); continue; }
      if (!c || c.broken) {
        this.noise(this.tileCv, c ? L("KEIN SIGNAL", "NO SIGNAL") : L("KEINE KAMERA", "NO CAMERA"));
        ctx.drawImage(this.tileCv, x, y);
      } else {
        G.items.renderCamCanvas(c, this.tileCv, true);
        ctx.drawImage(this.tileCv, x, y);
        if (G.clock - (c.lastTrig ?? -99) < 6 && Math.sin(G.clock * 8) > 0) {
          ctx.strokeStyle = "#ff3020"; ctx.lineWidth = 6; ctx.strokeRect(x + 3, y + 3, 250, 138);
        }
      }
      // Röhrenlook: Zeilen
      ctx.fillStyle = "rgba(0,0,0,0.18)";
      for (let l = 0; l < 144; l += 3) ctx.fillRect(x, y + l, 256, 1);
      ctx.fillStyle = "#e8f0e0"; ctx.font = "bold 14px monospace";
      ctx.fillText(`CAM ${c ? c.num : k + 1}`, x + 8, y + 18);
      if (c && !c.broken && Math.sin(G.clock * 3) > 0) { ctx.fillStyle = "#ff3020"; ctx.beginPath(); ctx.arc(x + 244, y + 13, 5, 0, 7); ctx.fill(); }
    }
    cab.screenTex.needsUpdate = true;
  }

  update(dt) {
    this.updateCabinScreens(dt);
    if (G.overlay !== "monitor") return;
    this.sync();
    this.timeEl.textContent = `TAG ${G.day} · ${fmtTime(G.time)}`;
    // Alarm-Rahmen bei frischer Bewegung
    for (const [c, t] of this.tiles) {
      const alarm = !c.broken && G.clock - (c.lastTrig ?? -99) < 6;
      t.wrap.classList.toggle("alarm", alarm);
      t.lab.textContent = c.broken ? `CAM ${c.num} · KEIN SIGNAL` : alarm ? `CAM ${c.num} · BEWEGUNG!` : `CAM ${c.num}`;
    }
    this.t -= dt;
    if (this.t > 0 || !this.order.length) return;
    this.t = 0.1; // ~10 Kamerabilder pro Sekunde, reihum verteilt
    // ohne Strom vom Generator bleibt der Monitor dunkel
    if (G.camp && !G.camp.power()) {
      for (const [, tile] of this.tiles) this.noise(tile.cv, L("KEIN STROM", "NO POWER"));
      this.timeEl.textContent = L("GENERATOR PRÜFEN", "CHECK GENERATOR");
      return;
    }
    const c = this.order[this.next % this.order.length];
    this.next++;
    const tile = this.tiles.get(c);
    if (!tile) return;
    if (c.broken) this.noise(tile.cv, L("KEIN SIGNAL", "NO SIGNAL"));
    else G.items.renderCamCanvas(c, tile.cv, true);
  }
}
