// Kontrollraum im Wohnwagen: Live-Bilder aller Wildkameras (IR-Nachtsicht), Bewegungsalarm.
// Pro Frame wird höchstens EINE Kamera neu gerendert (reihum), ohne Schatten-Neuberechnung.
import { G } from "./state.js";
import { fmtTime } from "./util.js";

export class Monitor {
  constructor() {
    const el = document.createElement("div");
    el.id = "monitorOverlay";
    el.className = "overlay hidden";
    el.innerHTML = `
      <div class="monitor">
        <div class="mon-head"><span>ÜBERWACHUNG · WOHNWAGEN</span><span class="mon-time"></span></div>
        <div class="mon-grid"></div>
        <div class="mon-foot">[E] schließen · Kameras laufen weiter, auch wenn du nicht hinsiehst</div>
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
      this.grid.innerHTML = '<p class="mon-empty">Keine Wildkameras aufgestellt.<br>Stelle tagsüber Kameras [3] an Spuren, Kadavern oder Ködern auf –<br>dann siehst du hier nachts, was dort vorbeikommt.</p>';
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

  update(dt) {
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
      for (const [, tile] of this.tiles) this.noise(tile.cv, "KEIN STROM");
      this.timeEl.textContent = "GENERATOR PRÜFEN";
      return;
    }
    const c = this.order[this.next % this.order.length];
    this.next++;
    const tile = this.tiles.get(c);
    if (!tile) return;
    if (c.broken) this.noise(tile.cv, "KEIN SIGNAL");
    else G.items.renderCamCanvas(c, tile.cv, true);
  }
}
