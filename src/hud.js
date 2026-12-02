// HUD, Karte, Tagebuch, Notizbuch, Effekte
import { CFG, G } from "./state.js";
import { SLOTS } from "./items.js";
import { worldToMap } from "./world.js";
import { fmtTime, compassName } from "./util.js";
import { L } from "./i18n.js";

const $ = (id) => document.getElementById(id);

const HINTS = {
  rifle: L("LMB schießen · RMB Zielfernrohr (6×) · Shift Atem anhalten · R nachladen", "LMB shoot · RMB scope (6×) · Shift hold breath · R reload"),
  camera: L("LMB Foto – sichert Beweise", "LMB photo – secures evidence"),
  trailcam: L("LMB aufstellen – blickt in deine Richtung", "LMB set up – faces the way you look"),
  trap: L("LMB Falle auslegen", "LMB set trap"),
  flare: L("LMB werfen – Licht hält es fern", "LMB throw – light keeps it away"),
  binoculars: L("LMB/RMB halten – zoomen", "hold LMB/RMB – zoom"),
  knocker: L("LMB klopfen – vielleicht antwortet etwas", "LMB knock – maybe something answers"),
  lure: L("LMB aufstellen – ruft nachts den Hohlen herbei", "LMB set up – calls the Hollow One at night"),
  bait: L("LMB auslegen – Fleisch (F) lockt viel stärker als Dosenköder", "LMB place – meat (F) lures far better than canned bait"),
};

/** Notizbuch aus der Hütte – Richtung der Höhle hängt von der Welt ab */
const NOTEBOOK = () => L(`<h2>Notizbuch – K. Albrecht, Revierförster</h2>
<p><b>3. Okt.</b> Wieder ein Reh. Zerrissen, nicht gefressen. Wölfe machen so etwas nicht.</p>
<p><b>7. Okt.</b> Abdrücke am Seeufer. Fünf Zehen. So lang wie mein Unterarm.</p>
<p><b>9. Okt.</b> Nachts habe ich gegen einen Stamm geklopft. Es hat geantwortet. Dreimal, aus ${CFG.LAIR.dir}.</p>
<p><b>11. Okt.</b> Es meidet Feuer und grelles Licht. Die roten Fackeln halten es fern, wenigstens eine Weile. Am Lagerfeuer wagt es sich nicht heran. Noch nicht.</p>
<p><b>13. Okt.</b> Ich habe Fleisch ausgelegt. Es kam. Es hat sich hingehockt und gefressen wie ein Mensch. Mit einer Falle daneben hätte ich es vielleicht halten können.</p>
<p><b>14. Okt.</b> Es wirft Steine. Es versteht, was ein Gewehr ist. Wenn es verletzt ist, flieht es zur Höhle unter den Felsen im ${CFG.LAIR.dir}, am Fuß der Berge. Dort heilt es. Man darf ihm keine Ruhe lassen.</p>
<p><b>16. Okt.</b> Jede Nacht kommt es näher. Es steht am Waldrand und sieht zur Hütte. Ich glaube, es lernt. Ich gehe morgen ins Tal und hole Hilfe. Ich</p>`, `<h2>Notebook – K. Albrecht, district forester</h2>
<p><b>Oct 3.</b> Another deer. Torn apart, not eaten. Wolves don't do that.</p>
<p><b>Oct 7.</b> Tracks on the lake shore. Five toes. As long as my forearm.</p>
<p><b>Oct 9.</b> At night I knocked against a trunk. It answered. Three times, from ${CFG.LAIR.dir}.</p>
<p><b>Oct 11.</b> It avoids fire and bright light. The red flares keep it away, at least for a while. It doesn't dare come near the campfire. Not yet.</p>
<p><b>Oct 13.</b> I put out meat. It came. It squatted down and ate like a person. With a trap next to it I might have been able to hold it.</p>
<p><b>Oct 14.</b> It throws stones. It understands what a rifle is. When it is wounded, it flees to the cave under the rocks in ${CFG.LAIR.dir}, at the foot of the mountains. There it heals. You must not let it rest.</p>
<p><b>Oct 16.</b> Every night it comes closer. It stands at the edge of the forest and watches the hut. I think it is learning. Tomorrow I'll go down to the valley and get help. I</p>`);

export class Hud {
  constructor() {
    this.notes = $("notes");
    this.dmg = 0;
    this.flashV = 0;
    this.hit = 0;
    this.compass = $("compass");
    this.cctx = this.compass.getContext("2d");
    this.mapCanvas = $("mapCanvas");
    this.buildHotbar();
    this.frame = 0;
  }

  buildHotbar() {
    const hb = $("hotbar");
    hb.innerHTML = "";
    this.slots = SLOTS.map((s, i) => {
      const d = document.createElement("div");
      d.className = "slot";
      d.innerHTML = `<span class="k">${i + 1}</span><span class="n">${s.name}</span><span class="c"></span>`;
      hb.appendChild(d);
      return d;
    });
  }

  note(text, secs = 5, important = false) {
    // Verlauf fürs Tagebuch (gleiche Meldung direkt hintereinander nur einmal)
    this.noteLog ??= [];
    if (this.noteLog[0]?.text !== text) { this.noteLog.unshift({ text, day: G.day, time: G.time, important }); this.noteLog.length = Math.min(this.noteLog.length, 40); }
    const d = document.createElement("div");
    d.className = "note" + (important ? " important" : "");
    d.textContent = text;
    this.notes.prepend(d);
    while (this.notes.children.length > 6) this.notes.lastChild.remove();
    setTimeout(() => d.classList.add("fade"), secs * 1000);
    setTimeout(() => d.remove(), secs * 1000 + 1200);
  }

  /** Treffer: rote Ränder, Richtungsbogen zum Angreifer, ab 15 Schaden Blutspritzer am Bildrand */
  hurt(a, from) {
    this.dmg = Math.min(1, this.dmg + a / 40);
    let ang = null;
    if (from) {
      const p = G.player, dx = from.x - p.pos.x, dz = from.z - p.pos.z;
      const fx = -Math.sin(p.yaw) * dx - Math.cos(p.yaw) * dz, rx = Math.cos(p.yaw) * dx - Math.sin(p.yaw) * dz;
      ang = Math.atan2(rx, fx); // 0 = vorn, + = rechts
      $("hitDir").style.transform = `translate(-50%, -50%) rotate(${ang}rad)`;
      this.dirV = 1;
    }
    if (a >= 15) this.splatter(a, ang);
  }

  splatter(a, ang) {
    const cv = $("blood"), g = cv.getContext("2d"), W = cv.width, H = cv.height;
    const n = 2 + Math.min(5, Math.floor(a / 10));
    for (let i = 0; i < n; i++) {
      // zur Seite des Angreifers, sonst zufälliger Rand
      const side = ang == null ? Math.random() * Math.PI * 2 : ang - Math.PI / 2 + (Math.random() - 0.5) * 1.6;
      const r = 0.42 + Math.random() * 0.12;
      const x = W / 2 + Math.cos(side) * W * r, y = H / 2 + Math.sin(side) * H * r * 1.15;
      const s = 10 + Math.random() * a * 0.7;
      const grd = g.createRadialGradient(x, y, 0, x, y, s);
      grd.addColorStop(0, "rgba(70,0,0,0.95)"); grd.addColorStop(0.6, "rgba(95,6,4,0.8)"); grd.addColorStop(1, "rgba(90,0,0,0)");
      g.fillStyle = grd;
      g.beginPath(); g.arc(x, y, s, 0, Math.PI * 2); g.fill();
      for (let k = 0; k < 7; k++) { // Spritzer
        const d = s * (0.8 + Math.random() * 1.4), w = Math.random() * 6.28;
        g.fillStyle = "rgba(80,2,2,0.85)";
        g.beginPath(); g.arc(x + Math.cos(w) * d, y + Math.sin(w) * d, 1 + Math.random() * 3.5, 0, Math.PI * 2); g.fill();
      }
    }
    this.bloodV = Math.min(1, (this.bloodV || 0) + 0.6 + a / 60);
  }

  /** Wildkamera-Aufnahme für ein paar Sekunden unten links einblenden (wie ein Funkbild) */
  showCamShot(url, caption) {
    let box = this.camBox;
    if (!box) {
      box = this.camBox = document.createElement("div");
      box.style.cssText = "position:absolute;left:20px;bottom:110px;width:288px;background:rgba(0,0,0,.65);border:1px solid rgba(232,224,204,.35);padding:6px;opacity:0;transition:opacity .4s;pointer-events:none";
      box.innerHTML = '<div style="display:flex;justify-content:space-between;font-size:11px;letter-spacing:1px;margin-bottom:4px"><span class="cap"></span><span style="color:#e04030">● REC</span></div><img style="width:100%;display:block">';
      document.getElementById("hud").appendChild(box);
    }
    box.querySelector(".cap").textContent = caption;
    box.querySelector("img").src = url;
    box.style.opacity = 1;
    clearTimeout(this.camT);
    this.camT = setTimeout(() => (box.style.opacity = 0), 7000);
  }
  flash() { this.flashV = 0.85; }
  hitmarker(head) { this.hit = head ? 2 : 1; this.hitT = 0.25; }
  setBinocular(on) { $("binoMask").style.opacity = on ? 1 : 0; }

  /** Zielfernrohr: k = Einblendung 0..1, sx/sy = Schwanken (rad) verschiebt die Austrittspupille, hold = Atem angehalten */
  setScope(k, sx = 0, sy = 0, hold = false) {
    let cv = this.scopeCv;
    if (!cv) {
      cv = this.scopeCv = document.createElement("canvas");
      cv.id = "scopeMask";
      cv.style.cssText = "position:fixed;inset:0;width:100%;height:100%;pointer-events:none;z-index:3;opacity:0";
      document.body.appendChild(cv);
    }
    if (k <= 0) { if (this.scopeOn) { cv.style.opacity = 0; this.scopeOn = false; $("crosshair").style.visibility = ""; } return; }
    this.scopeOn = true;
    $("crosshair").style.visibility = this.hitT > 0 ? "" : "hidden";
    const W = innerWidth, H = innerHeight;
    if (cv.width !== W || cv.height !== H) { cv.width = W; cv.height = H; }
    const g = cv.getContext("2d");
    const R = Math.min(W, H) * 0.47 * (0.55 + 0.45 * k); // beim Anlegen öffnet sich das Bild
    // Austrittspupille wandert gegen das Schwanken (Schatten am Rand wie bei echtem Glas)
    const ox = -sx * H * 9, oy = sy * H * 9;
    const cx = W / 2 + ox, cy = H / 2 + oy;
    g.clearRect(0, 0, W, H);
    g.fillStyle = "#000";
    g.fillRect(0, 0, W, H);
    g.globalCompositeOperation = "destination-out";
    const grd = g.createRadialGradient(cx, cy, R * 0.86, cx, cy, R);
    grd.addColorStop(0, "rgba(0,0,0,1)");
    grd.addColorStop(1, "rgba(0,0,0,0)");
    g.fillStyle = grd;
    g.beginPath(); g.arc(cx, cy, R, 0, Math.PI * 2); g.fill();
    g.globalCompositeOperation = "source-over";
    // leichte Vignette im Glas
    const v = g.createRadialGradient(cx, cy, R * 0.5, cx, cy, R);
    v.addColorStop(0, "rgba(0,0,0,0)");
    v.addColorStop(1, "rgba(0,0,0,0.45)");
    g.fillStyle = v;
    g.beginPath(); g.arc(cx, cy, R, 0, Math.PI * 2); g.fill();
    // Absehen (Strichplatte) sitzt in der Bildmitte = Treffpunkt
    const X = W / 2, Y = H / 2;
    g.save();
    g.beginPath(); g.arc(cx, cy, R * 0.985, 0, Math.PI * 2); g.clip();
    g.fillStyle = "rgba(8,8,8,0.92)";
    const thick = Math.max(4, R * 0.022), gap = R * 0.2;
    g.fillRect(X - R * 1.2, Y - thick / 2, R * 1.2 - gap, thick); // links
    g.fillRect(X + gap, Y - thick / 2, R * 1.2, thick); // rechts
    g.fillRect(X - thick / 2, Y + gap, thick, R * 1.2); // unten
    g.fillStyle = "rgba(8,8,8,0.85)";
    g.fillRect(X - gap, Y - 0.75, gap * 2, 1.5);
    g.fillRect(X - 0.75, Y - R * 1.2, 1.5, R * 1.2 + gap);
    // Leuchtpunkt: nachts rot, tagsüber nur dunkel
    const night = 1 - (G.sky?.day ?? 1);
    g.beginPath(); g.arc(X, Y, 2.2, 0, Math.PI * 2);
    g.fillStyle = night > 0.3 ? `rgba(255,40,20,${0.55 + night * 0.45})` : "rgba(10,10,10,0.9)";
    if (night > 0.3) { g.shadowColor = "rgba(255,40,20,0.9)"; g.shadowBlur = 8; }
    g.fill();
    g.restore();
    if (hold) { g.fillStyle = "rgba(232,224,204,0.5)"; g.font = "11px monospace"; g.textAlign = "center"; g.fillText(L("ATEM ANGEHALTEN", "HOLDING BREATH"), X, Y + R * 0.9); }
    cv.style.opacity = Math.min(1, k * 1.5);
  }

  setPrompt(label) {
    const p = $("prompt");
    if (label === this._prompt) return;
    this._prompt = label;
    p.textContent = label ? `[E] ${label}` : "";
    p.style.opacity = label ? 1 : 0;
  }

  fadeOut(cb) {
    const f = $("fade");
    f.style.opacity = 1;
    setTimeout(() => { cb(); setTimeout(() => (f.style.opacity = 0), 600); }, 1300);
  }

  /** beliebigen Text im Notizbuch-Fenster zeigen ([E] schließt) */
  showText(html) {
    $("paperText").innerHTML = html;
    this.openOverlay("read");
  }

  showNote() {
    G.readHut = true;
    $("paperText").innerHTML = NOTEBOOK();
    this.openOverlay("read");
  }

  openOverlay(name) {
    G.overlay = name;
    $("mapOverlay").classList.toggle("hidden", name !== "map");
    $("journal").classList.toggle("hidden", name !== "journal");
    $("readOverlay").classList.toggle("hidden", name !== "read");
    $("radioOverlay")?.classList.toggle("hidden", name !== "radio");
    $("monitorOverlay")?.classList.toggle("hidden", name !== "monitor");
    if (name === "map") this.drawMap();
    if (name === "journal") this.buildJournal();
  }

  closeOverlay() { this.openOverlay(null); }

  // ---------------- pro Frame ----------------
  /** nur ins DOM schreiben, wenn sich der Wert geändert hat (sonst Stil-/Layout-Arbeit in jedem Bild) */
  put(key, v, apply) {
    const c = (this._cache ??= {});
    if (c[key] === v) return;
    c[key] = v;
    apply(v);
  }

  update(dt) {
    const p = G.player, it = G.items;
    const el = (this._el ??= {});
    for (const id of ["hpBar", "stBar", "batBar", "clock", "evidence", "itemInfo", "damage", "flash", "crosshair"]) el[id] ??= $(id);
    this.put("hp", Math.round(p.health), (v) => (el.hpBar.style.width = v + "%"));
    this.put("st", Math.round(p.stamina), (v) => (el.stBar.style.width = v + "%"));
    this.put("bat", Math.round(p.battery), (v) => (el.batBar.style.width = v + "%"));
    this.put("low", p.health < 30, (v) => el.hpBar.parentElement.classList.toggle("low", v));
    this.put("flashOff", !p.flashOn, (v) => el.batBar.parentElement.classList.toggle("off", v));
    const wx = G.weather && G.weather.kind !== "klar" ? `  ·  ${G.weather.name.toUpperCase()}` : "";
    this.put("clock", `${L("TAG", "DAY")} ${G.day}  ·  ${fmtTime(G.time)}${wx}`, (v) => (el.clock.textContent = v));
    this.put("ev", G.evidence, (v) => (el.evidence.textContent = `${L("Beweise", "Evidence")}: ${v}`));
    this.slots.forEach((d, i) => {
      this.put("act" + i, i === it.sel, (v) => d.classList.toggle("active", v));
      this.put("cnt" + i, it.countLabel(SLOTS[i].id), (v) => ((d._c ??= d.querySelector(".c")).textContent = v));
    });
    const s = SLOTS[it.sel];
    let info = `<b>${s.name}</b> ${it.countLabel(s.id) ? "· " + it.countLabel(s.id) : ""}<br><span>${HINTS[s.id]}</span>`;
    if (s.id === "rifle" && it.reloading > 0) info = `<b>${L("Gewehr", "Rifle")}</b> · ${L("lädt nach…", "reloading…")}<br><span>${HINTS.rifle}</span>`;
    this.put("info", info, (v) => (el.itemInfo.innerHTML = v));

    // Effekte
    this.dmg = Math.max(0, this.dmg - dt * 0.6);
    const low = p.health < 30 ? 0.35 + Math.sin(G.clock * 4) * 0.1 : 0;
    this.put("dmg", Math.round(Math.max(this.dmg, low) * 50) / 50, (v) => (el.damage.style.opacity = v));
    this.dirV = Math.max(0, (this.dirV || 0) - dt * 0.9);
    this.put("hitDir", Math.round(this.dirV * 50) / 50, (v) => ($("hitDir").style.opacity = v));
    if (this.bloodV > 0) {
      this.bloodV = Math.max(0, this.bloodV - dt * 0.28); // trocknet langsam weg
      this.put("blood", Math.round(Math.min(1, this.bloodV) * 50) / 50, (v) => {
        const cv = $("blood");
        cv.style.opacity = v;
        if (v === 0) cv.getContext("2d").clearRect(0, 0, cv.width, cv.height);
      });
    }
    this.flashV = Math.max(0, this.flashV - dt * 4);
    this.put("flash", Math.round(this.flashV * 50) / 50, (v) => (el.flash.style.opacity = v));
    let cls;
    if (this.hitT > 0) { this.hitT -= dt; cls = this.hit === 2 ? "hit head" : "hit"; } else cls = it.aiming ? "aim" : "";
    this.put("xcls", cls, (v) => (el.crosshair.className = v));
    this.put("xop", s.id === "binoculars" && p.fovTarget < 20 ? 0 : 1, (v) => (el.crosshair.style.opacity = v));

    this.drawCompass();
    this.frame++;
    if (G.overlay === "map" && this.frame % 10 === 0) this.drawMap();
  }

  drawCompass() {
    const c = this.cctx, W = this.compass.width, H = this.compass.height;
    c.clearRect(0, 0, W, H);
    const bearing = ((-G.player.yaw * 180) / Math.PI % 360 + 360) % 360;
    const span = 120;
    c.font = "bold 13px 'Courier New', monospace";
    c.textAlign = "center";
    for (let d = Math.floor((bearing - span / 2) / 15) * 15; d <= bearing + span / 2; d += 15) {
      const x = W / 2 + ((d - bearing) / span) * W;
      const nd = ((d % 360) + 360) % 360;
      const fade = 1 - Math.abs(x - W / 2) / (W / 2);
      c.globalAlpha = Math.max(0, fade);
      c.fillStyle = "#e8e0cc";
      if (nd % 45 === 0) c.fillText(compassName(nd), x, 15);
      else c.fillRect(x - 0.5, 8, 1, 6);
    }
    // Kompass-Marken: nächster Hochsitz (H, braun), Gegend der nächsten Tagebuchseite (S, rot), Landeplatz (L)
    const marks = [];
    const pp = G.player.pos;
    let st = null, sd = 220;
    for (const s of G.hunt?.stands || []) { const d = Math.hypot(s.top.x - pp.x, s.top.z - pp.z); if (d < sd && d > 8) { sd = d; st = s; } }
    if (st) marks.push([st.top.x, st.top.z, "#8a6a40", "H"]);
    const nh = G.story?.nextHint();
    if (nh && Math.hypot(nh.x - pp.x, nh.z - pp.z) > 15) marks.push([nh.x, nh.z, "#c0392b", "S"]);
    if (G.progress?.heli) marks.push([G.progress.heli.lz.x, G.progress.heli.lz.z, "#ff5030", "L"]);
    for (const m of G.marks || []) if (Math.hypot(m.x - pp.x, m.z - pp.z) > 6) marks.push([m.x, m.z, "#7fc8e8", "★" + m.n]);
    const task = G.events?.mark();
    if (task && Math.hypot(task.x - pp.x, task.z - pp.z) > 15) marks.push([task.x, task.z, "#e0a040", "!"]);
    c.font = "bold 10px 'Courier New', monospace";
    for (const [mx, mz, col, txt] of marks) {
      let rel = ((Math.atan2(mx - pp.x, -(mz - pp.z)) * 180) / Math.PI + 360) % 360 - bearing;
      rel = ((rel + 540) % 360) - 180;
      if (Math.abs(rel) >= span / 2) continue;
      const x = W / 2 + (rel / span) * W;
      c.globalAlpha = 0.85;
      c.fillStyle = col;
      c.fillText(txt === "S" ? `S ${Math.round(Math.hypot(mx - pp.x, mz - pp.z))}m` : txt, x, 25);
    }
    c.globalAlpha = 1;
    // Richtung zum Camp
    const dx = CFG.CAMP.x - G.player.pos.x, dz = CFG.CAMP.z - G.player.pos.z;
    if (Math.hypot(dx, dz) > 25) {
      const cb = ((Math.atan2(dx, -dz) * 180) / Math.PI + 360) % 360;
      let rel = cb - bearing;
      rel = ((rel + 540) % 360) - 180;
      if (Math.abs(rel) < span / 2) {
        const x = W / 2 + (rel / span) * W;
        c.globalAlpha = 0.9;
        c.fillStyle = "#e2873a";
        c.beginPath();
        c.moveTo(x, 18); c.lineTo(x - 4, 24); c.lineTo(x + 4, 24);
        c.fill();
      }
    }
    c.globalAlpha = 1;
    c.fillStyle = "#e8e0cc";
    c.fillRect(W / 2 - 1, 0, 2, 5);
  }

  drawMap() {
    const cv = this.mapCanvas, c = cv.getContext("2d"), S = cv.width;
    c.drawImage(G.world.mapImage, 0, 0, S, S);
    c.fillStyle = "rgba(20,16,10,0.12)";
    c.fillRect(0, 0, S, S);
    const P = (x, z) => worldToMap(x, z, S);
    const label = (txt, x, y, col = "#2a2016") => {
      c.font = "bold 12px 'Courier New', monospace";
      c.fillStyle = col;
      c.textAlign = "center";
      c.fillText(txt, x, y);
    };
    // Camp
    let [x, y] = P(CFG.CAMP.x, CFG.CAMP.z);
    c.fillStyle = "#c0541f";
    c.fillRect(x - 5, y - 5, 10, 10);
    label("Camp", x, y - 9);
    [x, y] = P(CFG.HUT.x, CFG.HUT.z);
    c.fillStyle = "#5a3a20";
    c.fillRect(x - 4, y - 4, 8, 8);
    label(L("Försterhütte", "Forester's hut"), x, y - 8);
    // eigene Markierungen [P]
    for (const m of G.marks || []) {
      [x, y] = P(m.x, m.z);
      c.fillStyle = "#3a8ab0";
      c.beginPath();
      for (let k = 0; k < 10; k++) { const r = k % 2 ? 3 : 7, a = (k / 10) * Math.PI * 2 - Math.PI / 2; c.lineTo(x + Math.cos(a) * r, y + Math.sin(a) * r); }
      c.fill();
      label(String(m.n), x, y - 9, "#1f5a78");
    }
    // Auftrag der Försterei (events.js): Ring um den ungefähren Ort
    const task = G.events?.mark();
    if (task) {
      [x, y] = P(task.x, task.z);
      c.strokeStyle = "#c07010"; c.lineWidth = 3;
      c.beginPath(); c.arc(x, y, 12, 0, 7); c.stroke();
      label("!", x, y + 4, "#c07010");
      label(L("Auftrag", "Task"), x, y - 16, "#4a2a00");
    }
    // Hochsitze (Blickrichtung als kurzer Strich)
    for (const s of G.hunt?.stands || []) {
      [x, y] = P(s.top.x, s.top.z);
      c.strokeStyle = "#4a3a22";
      c.lineWidth = 2;
      c.strokeRect(x - 3, y - 3, 6, 6);
      c.beginPath(); c.moveTo(x, y); c.lineTo(x - Math.sin(s.lookYaw) * 11, y - Math.cos(s.lookYaw) * 11); c.stroke();
      c.lineWidth = 1;
    }
    // Höhle
    const lairKnown = G.clues.lair.discovered;
    if (lairKnown || G.readHut) {
      [x, y] = P(CFG.LAIR.x, CFG.LAIR.z);
      if (lairKnown) {
        c.fillStyle = "#3a0d0a";
        c.beginPath(); c.arc(x, y, 6, 0, 7); c.fill();
        label(L("Höhle", "Cave"), x, y - 10, "#3a0d0a");
      } else {
        c.strokeStyle = "rgba(80,20,10,0.8)";
        c.setLineDash([4, 4]);
        c.beginPath(); c.arc(x + 14, y + 10, 38, 0, 7); c.stroke();
        c.setLineDash([]);
        label(L("Höhle?", "Cave?"), x + 14, y + 14, "#5a1a10");
      }
    }
    // Albrechts Spur: gefundene Seiten, Lager, Bereich der nächsten Seite
    const st = G.story;
    if (st) {
      for (const i of st.found) {
        const p = st.pagePos(i);
        [x, y] = P(p.x, p.z);
        c.fillStyle = "#e8e0c8"; c.fillRect(x - 3, y - 4, 6, 8);
        c.strokeStyle = "#b02a1e"; c.strokeRect(x - 3, y - 4, 6, 8);
      }
      if (st.campFound) { [x, y] = P(st.campPos.x, st.campPos.z); label(L("Albrechts Lager", "Albrecht's camp"), x, y - 8, "#4a3a22"); }
      const nh = st.nextHint();
      if (nh) {
        [x, y] = P(nh.x, nh.z);
        // Kreis bewusst versetzt: nur ungefährer Bereich
        const ox = Math.sin(nh.i * 2.3) * 12, oy = Math.cos(nh.i * 1.7) * 12;
        c.strokeStyle = "rgba(176,42,30,0.6)"; c.setLineDash([3, 4]);
        c.beginPath(); c.arc(x + ox, y + oy, 28, 0, 7); c.stroke(); c.setLineDash([]);
        label(L("Seite?", "Page?"), x + ox, y + oy + 4, "#8a2a1a");
      }
    }
    // Hinweise
    for (const m of G.clues.mapMarkers()) {
      if (m.type === "lair") continue;
      [x, y] = P(m.x, m.z);
      c.fillStyle = m.documented ? "#7a1c14" : "#c79a3a";
      const sym = { carcass: "✚", sticks: "Ʌ", scratch: "≡", print: "•" }[m.type] || "?";
      c.font = "bold 13px monospace";
      c.textAlign = "center";
      c.fillText(sym, x, y + 4);
    }
    // Platzierte Ausrüstung
    for (const o of G.placed) {
      [x, y] = P(o.pos.x, o.pos.z);
      if (o.type === "trailcam") {
        c.fillStyle = o.broken ? "#8a1010" : "#1d4a7a";
        c.fillRect(x - 4, y - 4, 8, 8);
        label(`${o.num}`, x, y - 7, c.fillStyle);
      } else if (o.type === "trap") {
        c.strokeStyle = o.armed ? "#333" : "#8a1010";
        c.lineWidth = 2;
        c.beginPath(); c.arc(x, y, 4, 0, 7); c.stroke();
        c.lineWidth = 1;
      } else if (!o.eaten) {
        c.fillStyle = "#8a2a1a";
        c.beginPath(); c.arc(x, y, 3, 0, 7); c.fill();
      }
    }
    // Landeplatz für die Abholung
    const H = G.progress?.heli;
    if (H) {
      const [lx, ly] = P(H.lz.x, H.lz.z);
      c.strokeStyle = "#d02818"; c.lineWidth = 2;
      c.beginPath(); c.arc(lx, ly, 8, 0, 7); c.stroke();
      c.lineWidth = 1;
      label("H", lx, ly + 4, "#d02818");
      label(L("Landeplatz", "Landing site"), lx, ly - 12, "#d02818");
    }
    // Klopf-Peilungen: Linie vom Klopf-Ort in Richtung der Antwort (verblasst nach 3 Spielstunden)
    for (const b of G.bearings || []) {
      const age = G.time - b.time;
      if (age > 3) continue;
      const [x0, y0] = P(b.x, b.z);
      const [x1, y1] = P(b.x + Math.sin(b.ang) * 450, b.z + Math.cos(b.ang) * 450);
      c.save();
      c.globalAlpha = 1 - age / 3.2;
      c.strokeStyle = "#a01c10";
      c.lineWidth = 2;
      c.setLineDash([7, 5]);
      c.beginPath(); c.moveTo(x0, y0); c.lineTo(x1, y1); c.stroke();
      c.setLineDash([]);
      c.fillStyle = "#a01c10";
      c.beginPath(); c.arc(x0, y0, 3.5, 0, 7); c.fill();
      c.restore();
    }
    // Spieler
    [x, y] = P(G.player.pos.x, G.player.pos.z);
    c.save();
    c.translate(x, y);
    c.rotate(-G.player.yaw);
    c.fillStyle = "#f4efe2";
    c.strokeStyle = "#111";
    c.beginPath();
    c.moveTo(0, -9); c.lineTo(6, 7); c.lineTo(0, 3); c.lineTo(-6, 7); c.closePath();
    c.fill(); c.stroke();
    c.restore();
    label("N", S / 2, 16, "#1a140c");
  }

  buildJournal() {
    const j = $("journal");
    const ev = G.evidenceLog.map((e) => `<li><span>+${e.points}</span> ${e.text} <i>${L("Tag", "Day")} ${e.day}, ${fmtTime(e.time)}</i></li>`).join("") || `<li class='none'>${L("Noch keine Beweise. Untersuche Spuren [E] und fotografiere sie [2].", "No evidence yet. Examine traces [E] and photograph them [2].")}</li>`;
    let goal;
    if (G.evidence < 6) goal = L("Finde Spuren der Kreatur. Untersuche sie und halte sie mit der Kamera fest.", "Find traces of the creature. Examine them and capture them with the camera.");
    else if (G.evidence < 14) goal = L("Es ist real. Sammle weiter Beweise: Wildkameras, Köder, Fotos. Halte dich nachts in Feuernähe auf.", "It is real. Keep collecting evidence: trail cameras, bait, photos. Stay close to the fire at night.");
    else goal = L("Du hast genug gesehen. Stell ihm eine Falle und erlege den Hohlen. Wenn er verletzt flieht, verfolge ihn zur Höhle.", "You have seen enough. Set a trap and bring down the Hollow One. If it flees wounded, follow it to the cave.");
    const tips = [
      L("Am Lagerfeuer bist du sicher (vorerst).", "You are safe at the campfire (for now)."),
      L("Köder + Falle in der Nähe einer Wildkamera ist eine gute Kombination.", "Bait + trap near a trail camera is a good combination."),
      L("Leuchtfackeln [6] vertreiben es für eine Weile.", "Flares [6] drive it away for a while."),
      L("Das Klopfholz [8] verrät dir, aus welcher Richtung es antwortet.", "The knocking stick [8] tells you which direction it answers from."),
      L("Die Ausrüstungskiste im Camp füllt sich jeden Morgen wieder auf.", "The supply crate at camp refills every morning."),
    ];
    if (G.readHut) tips.push(L(`Der Förster schrieb: Verletzt flieht es zur Höhle im ${CFG.LAIR.dir}.`, `The forester wrote: wounded, it flees to the cave in ${CFG.LAIR.dir}.`));
    tips.push(
      L("Das Lagerfeuer schützt das Camp nur, solange es brennt: Holz vom Stapel oder von umgestürzten Stämmen nachlegen.", "The campfire only protects the camp while it burns: add wood from the pile or from fallen trunks."),
      L("Der Generator neben dem Bauwagen versorgt Licht und Monitore – Benzin aus der Kiste nachfüllen.", "The generator next to the trailer powers the lights and monitors – refill it with fuel from the crate."),
      L("Klopfe [8] an zwei verschiedenen Orten: Die Antworten erscheinen als Linien auf der Karte. Wo sie sich kreuzen, ist es.", "Knock [8] in two different places: the answers show up as lines on the map. Where they cross, that's where it is."),
      L("Kratzbäume liefern Haarproben, Fußabdrücke mit Gips (aus der Kiste) einen Abdruck – beides zählt als Beweis.", "Scratched trees give hair samples, footprints give a cast with plaster (from the crate) – both count as evidence."),
      L("Hochsitze (Karte: □) stehen an Lichtungen. Oben kommen Wölfe nicht an dich heran – mit dem Zielfernrohr [RMB] siehst du weit. Rüttelt es am Sitz: schießen!", "Hunting stands (map: □) stand at clearings. Up there wolves can't reach you – and with the scope [RMB] you see far. If it shakes the stand: shoot!"),
      L("Getroffen blutet es eine Weile. Die Blutspur [E] verrät die Richtung – und eine Probe zählt als Beweis.", "Once hit, it bleeds for a while. The blood trail [E] shows the direction – and a sample counts as evidence."),
      L("Regen wäscht alte Spuren weg, frische stehen scharf im Schlamm. Im Nebel sieht es dich schlechter – und du es.", "Rain washes old tracks away, fresh ones stand out sharply in the mud. In fog it sees you worse – and you see it worse."),
      L("Gehst du nachts weit weg, kann es ins leere Camp kommen. Ein herausgerissenes Kabel flickst du am Generator [E].", "If you go far at night, it may come into the empty camp. You can fix a ripped-out cable at the generator [E]."),
    );
    if (G.story?.found.size) tips.push(L("Albrecht schrieb: Antworte nicht, wenn dich jemand ruft. Und dreh dich nicht um, wenn hinter dir jemand geht.", "Albrecht wrote: don't answer if someone calls you. And don't turn around if someone is walking behind you."));
    const imgs = (arr) => arr.map((p) => `<figure><img src="${p.url}"><figcaption>${p.label}</figcaption></figure>`).join("") || `<p class='none'>${L("Keine Aufnahmen.", "No pictures.")}</p>`;
    j.innerHTML = `
      <div class="jcol">
        <h2>${L("Tagebuch", "Journal")}</h2>
        <div class="goal"><b>${L("Ziel:", "Goal:")}</b> ${G.progress?.current()?.text ?? goal}</div>
        ${G.progress?.journalHTML() ?? ""}
        ${this.storyHTML()}
        <h3>${L("Beweise", "Evidence")} – ${G.evidence} ${L("Punkte", "points")}</h3>
        <ul class="ev">${ev}</ul>
        <h3>${L("Letzte Meldungen", "Recent messages")}</h3>
        <ul class="log">${(this.noteLog || []).slice(0, 14).map((n) => `<li class="${n.important ? "imp" : ""}"><i>T${n.day} ${fmtTime(n.time)}</i> ${n.text}</li>`).join("") || `<li class='none'>${L("Noch nichts.", "Nothing yet.")}</li>`}</ul>
        <h3>${L("Notizen", "Notes")}</h3>
        <ul class="tips">${tips.map((t) => `<li>${t}</li>`).join("")}</ul>
        <p class="hint">${L("[Tab] schließen · Mausrad scrollen", "[Tab] close · scroll with mouse wheel")}</p>
      </div>
      <div class="jcol pics">
        <h3>${L("Wildkameras", "Trail cameras")}</h3><div class="grid">${imgs(G.camShots)}</div>
        <h3>${L("Fotos", "Photos")}</h3><div class="grid">${imgs(G.photos)}</div>
      </div>`;
  }

  /** Albrechts Tagebuch: Notizbuch aus der Hütte + gefundene Seiten */
  storyHTML() {
    const st = G.story;
    if (!G.readHut && !st?.found.size) return "";
    let h = `<h3>${L("Albrechts Tagebuch", "Albrecht's diary")} – ${st?.found.size ?? 0}/7 ${L("Seiten", "pages")}</h3><div class="story">`;
    if (G.readHut) h += L("<p><i>Das Notizbuch aus der Hütte endet am 16. Okt. mitten im Satz. Die letzten Seiten fehlen – herausgerissen.</i></p>", "<p><i>The notebook from the hut ends on Oct 16 in the middle of a sentence. The last pages are missing – torn out.</i></p>");
    for (const i of [...(st?.found ?? [])].sort((a, b) => a - b)) {
      const p = st.pages[i];
      h += `<p><b>${p.date}</b> ${p.text.split("\n").filter(Boolean).join(" ")}</p>`;
    }
    if (st && st.found.size < 7) h += L(`<p class='hint'>Weitere Seiten liegen an seiner Strecke Richtung Höhle (${CFG.LAIR.dir}) – Pfähle mit rot-weißem Absperrband.</p>`, `<p class='hint'>More pages lie along his route towards the cave (${CFG.LAIR.dir}) – posts with red-and-white barrier tape.</p>`);
    return h + "</div>";
  }

  showEnd(win, kind = win ? "kill" : "death") {
    const s = G.stats;
    $("hud").classList.add("hidden");
    $("end").classList.remove("hidden");
    const T = {
      kill: L(["Der Hohle ist tot.", "Im Morgengrauen liegt es zwischen den Tannen, größer als jedes Tier, das du je gesehen hast. Niemand im Tal wird dir glauben. Aber du hast die Beweise."],
        ["The Hollow One is dead.", "At dawn it lies between the firs, bigger than any animal you have ever seen. No one in the valley will believe you. But you have the evidence."]),
      escape: L(["Entkommen – mit den Beweisen.", `Der Hubschrauber hebt ab. Unter dir versinkt der Schattentann im Nebel, und für einen Moment glaubst du, zwischen den Stämmen zwei helle Augen zu sehen. In deinem Rucksack: ${G.evidence} Beweispunkte, Fotos, Abdrücke, Haare. Es lebt noch. Aber jetzt weiß die Welt davon.`],
        ["Escaped – with the evidence.", `The helicopter lifts off. Below you the Schattentann sinks into the fog, and for a moment you think you see two pale eyes between the trunks. In your backpack: ${G.evidence} evidence points, photos, casts, hair. It is still alive. But now the world knows.`]),
      death: L(["Der Wald hat dich geholt.", "Man findet später nur dein Camp. Das Feuer ist aus, die Wildkameras zerschlagen. Im Schlamm daneben: Abdrücke, fast fünfzig Zentimeter lang."],
        ["The forest took you.", "Later they only find your camp. The fire is out, the trail cameras smashed. In the mud next to it: footprints, almost fifty centimetres long."]),
    }[kind] || ["", ""];
    $("endTitle").textContent = T[0];
    // Albrechts Schicksal: je nachdem, wie viel man herausgefunden hat
    const st = G.story;
    const pages = st?.found.size ?? 0;
    if (st?.remainsFound) T[1] += L(" Albrechts Hut hast du mitgenommen. Seine Familie wird endlich wissen, was geschah.", " You took Albrecht's hat with you. His family will finally know what happened.");
    else if (pages >= 4) T[1] += L(" Was mit Albrecht geschehen ist, ahnst du aus seinen Seiten. Gefunden hast du ihn nicht.", " From his pages you can guess what happened to Albrecht. You never found him.");
    const diff = G.D?.name ? ` · ${L("Schwierigkeit", "Difficulty")}: ${G.D.name}` : "";
    $("endText").innerHTML = T[1]
      + L(`<br><br><span class="stats">Fotos: ${s.photos} · Schüsse: ${s.shots} (Treffer ${s.hits}) · Sichtungen: ${s.sightings}`, `<br><br><span class="stats">Photos: ${s.photos} · Shots: ${s.shots} (hits ${s.hits}) · Sightings: ${s.sightings}`)
      + `<br>${L("Albrechts Seiten", "Albrecht's pages")}: ${pages}/7${G.hunt?.nestBurned ? L(" · Nest verbrannt", " · nest burned") : ""}${diff}</span>`;
    G.runlog?.renderReview($("endReview")); // Rückblick: Kacheln, Verlauf, wichtige Momente
  }
}
