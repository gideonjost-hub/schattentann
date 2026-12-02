// Komplett synthetisierter Sound (WebAudio): Ambiente, Kreatur, Waffen, UI.
import { CFG, G, nightFactor } from "./state.js";
import { clamp, rand, chance } from "./util.js";

export class AudioSys {
  constructor() {
    this.ctx = null;
    this.hb = 0;
    this.hbNext = 0;
    this.vol = { master: 0.45, amb: 0.7, sfx: 0.7 };
    try {
      Object.assign(this.vol, JSON.parse(localStorage.getItem("schattentann.vol") || "{}"));
    } catch {}
  }

  /** key = 'master' | 'amb' | 'sfx', v = 0..1 */
  setVolume(key, v) {
    this.vol[key] = clamp(v, 0, 1);
    try { localStorage.setItem("schattentann.vol", JSON.stringify(this.vol)); } catch {}
    this.applyVolume();
  }

  applyVolume() {
    if (!this.ctx) return;
    const t = this.ctx.currentTime;
    this.master.gain.setTargetAtTime(this.vol.master, t, 0.05);
    for (const k of ["amb", "sfx"]) {
      this.buses[k].dry.gain.setTargetAtTime(this.vol[k], t, 0.05);
      this.buses[k].rev.gain.setTargetAtTime(this.vol[k], t, 0.05);
    }
  }

  start() {
    if (this.ctx) { this.ctx.resume(); return; }
    const ctx = (this.ctx = new (window.AudioContext || window.webkitAudioContext)());
    const comp = ctx.createDynamicsCompressor();
    comp.threshold.value = -14;
    comp.ratio.value = 4;
    comp.connect(ctx.destination);
    this.master = ctx.createGain();
    this.master.gain.value = 0.9;
    // Benommenheit nach schweren Treffern: alles kurz dumpf (hurt)
    this.daze = ctx.createBiquadFilter();
    this.daze.type = "lowpass";
    this.daze.frequency.value = 20000;
    this.master.connect(this.daze).connect(comp);
    this.comp = comp;

    // Hall
    this.reverb = ctx.createConvolver();
    const len = ctx.sampleRate * 3.6;
    const ir = ctx.createBuffer(2, len, ctx.sampleRate);
    for (let c = 0; c < 2; c++) {
      const d = ir.getChannelData(c);
      for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 2.6);
    }
    this.reverb.buffer = ir;
    const rg = ctx.createGain();
    rg.gain.value = 0.55;
    this.reverb.connect(rg);
    rg.connect(this.master);
    this.revG = rg;

    // Lautstärke-Busse: Ambiente & Effekte (jeweils trocken + Hall). "world" = Klänge aus der Welt
    // (räumlich, Wind, Grillen): laufen über einen Tiefpass, der im Bauwagen alles dumpf macht.
    const mkBus = () => {
      const dry = ctx.createGain(), rev = ctx.createGain();
      const world = ctx.createBiquadFilter();
      world.type = "lowpass";
      world.frequency.value = 20000;
      world.connect(dry);
      dry.connect(this.master);
      rev.connect(this.reverb);
      return { dry, rev, world };
    };
    this.buses = { amb: mkBus(), sfx: mkBus() };
    this.applyVolume();

    // Rausch-Puffer
    const nb = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate);
    const nd = nb.getChannelData(0);
    for (let i = 0; i < nd.length; i++) nd[i] = Math.random() * 2 - 1;
    this.noiseBuf = nb;
    const bb = ctx.createBuffer(1, ctx.sampleRate * 4, ctx.sampleRate);
    const bd = bb.getChannelData(0);
    let last = 0;
    for (let i = 0; i < bd.length; i++) {
      last = (last + 0.02 * (Math.random() * 2 - 1)) / 1.02;
      bd[i] = last * 3.5;
    }
    this.brownBuf = bb;

    // Wind
    const wind = this.loop(bb);
    this.windF = ctx.createBiquadFilter();
    this.windF.type = "lowpass";
    this.windF.frequency.value = 500;
    this.windG = ctx.createGain();
    this.windG.gain.value = 0.12;
    wind.connect(this.windF).connect(this.windG).connect(this.buses.amb.world);
    // Blätterrauschen in Böen (hell, breit)
    const leaves = this.loop(nb);
    this.leafF = ctx.createBiquadFilter();
    this.leafF.type = "bandpass";
    this.leafF.frequency.value = 2600;
    this.leafF.Q.value = 0.6;
    this.leafG = ctx.createGain();
    this.leafG.gain.value = 0;
    leaves.connect(this.leafF).connect(this.leafG).connect(this.buses.amb.world);

    // Grillen (nachts)
    const cr = this.loop(nb);
    const bp = ctx.createBiquadFilter();
    bp.type = "bandpass";
    bp.frequency.value = 4700;
    bp.Q.value = 9;
    const am = ctx.createGain();
    am.gain.value = 0.5;
    const osc = ctx.createOscillator();
    osc.type = "square";
    osc.frequency.value = 23;
    const og = ctx.createGain();
    og.gain.value = 0.5;
    osc.connect(og).connect(am.gain);
    osc.start();
    const slow = ctx.createOscillator();
    slow.frequency.value = 0.7;
    const sg = ctx.createGain();
    sg.gain.value = 0.3;
    slow.connect(sg).connect(am.gain);
    slow.start();
    this.cricketG = ctx.createGain();
    this.cricketG.gain.value = 0;
    cr.connect(bp).connect(am).connect(this.cricketG).connect(this.buses.amb.world);

    // tiefes Dröhnen (Unbehagen)
    this.droneG = ctx.createGain();
    this.droneG.gain.value = 0;
    for (const f of [43, 45.5, 64.5]) {
      const o = ctx.createOscillator();
      o.frequency.value = f;
      o.connect(this.droneG);
      o.start();
    }
    const dl = ctx.createBiquadFilter();
    dl.type = "lowpass";
    dl.frequency.value = 120;
    this.droneG.connect(dl).connect(this.buses.amb.dry);
  }

  get ok() { return !!this.ctx && this.ctx.state === "running"; }
  get now() { return this.ctx.currentTime; }

  loop(buf) {
    const s = this.ctx.createBufferSource();
    s.buffer = buf;
    s.loop = true;
    s.start(0, Math.random() * buf.duration);
    return s;
  }

  noise(t, dur) {
    const s = this.ctx.createBufferSource();
    s.buffer = this.noiseBuf;
    s.loop = true;
    s.start(t, Math.random() * 1.5, dur + 0.05);
    return s;
  }

  osc(type, f, t, dur) {
    const o = this.ctx.createOscillator();
    o.type = type;
    o.frequency.setValueAtTime(f, t);
    o.start(t);
    o.stop(t + dur + 0.05);
    return o;
  }

  filt(type, f, q = 1) {
    const b = this.ctx.createBiquadFilter();
    b.type = type;
    b.frequency.value = f;
    b.Q.value = q;
    return b;
  }

  env(t, a, peak, d, hold = 0) {
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(peak, t + a);
    if (hold) g.gain.setValueAtTime(peak, t + a + hold);
    g.gain.exponentialRampToValueAtTime(0.0001, t + a + hold + d);
    return g;
  }

  /** räumlicher Ausgang */
  at(pos, ref = 10, roll = 1, rev = null, bus = "sfx") {
    const B = this.buses[bus];
    const ctx = this.ctx;
    const p = ctx.createPanner();
    p.panningModel = "HRTF";
    p.distanceModel = "inverse";
    p.refDistance = ref;
    p.rolloffFactor = roll;
    p.maxDistance = 3000;
    if (p.positionX) { p.positionX.value = pos.x; p.positionY.value = pos.y; p.positionZ.value = pos.z; }
    else p.setPosition(pos.x, pos.y, pos.z);
    const g = ctx.createGain();
    g.connect(p);
    p.connect(B.world);
    const d = G.player ? Math.hypot(pos.x - G.player.pos.x, pos.z - G.player.pos.z) : 20;
    const s = ctx.createGain();
    s.gain.value = rev ?? clamp(d / 120, 0.12, 0.9);
    p.connect(s);
    s.connect(B.rev);
    return g;
  }

  flat(rev = 0.15, vol = 1, bus = "sfx") {
    const B = this.buses[bus];
    const g = this.ctx.createGain();
    g.gain.value = vol;
    g.connect(B.dry);
    if (rev > 0) {
      const s = this.ctx.createGain();
      s.gain.value = rev;
      g.connect(s);
      s.connect(B.rev);
    }
    return g;
  }

  // ---------------- Ambiente ----------------
  update(dt, cam) {
    if (!this.ok) return;
    const ctx = this.ctx, L = ctx.listener, t = this.now;
    const fwd = cam.getWorldDirection(this._v || (this._v = cam.position.clone()));
    if (L.positionX) {
      L.positionX.value = cam.position.x; L.positionY.value = cam.position.y; L.positionZ.value = cam.position.z;
      L.forwardX.value = fwd.x; L.forwardY.value = fwd.y; L.forwardZ.value = fwd.z;
      L.upX.value = 0; L.upY.value = 1; L.upZ.value = 0;
    } else {
      L.setPosition(cam.position.x, cam.position.y, cam.position.z);
      L.setOrientation(fwd.x, fwd.y, fwd.z, 0, 1, 0);
    }
    const nf = nightFactor();
    const gust = 0.5 + 0.5 * Math.sin(t * 0.13) * Math.sin(t * 0.071 + 1);
    const quiet = 1 - 0.92 * (this.hushV = clamp((this.hushV || 0) + (t < (this.hushUntil || 0) ? dt * 0.8 : -dt * 0.25), 0, 1));
    this.windG.gain.setTargetAtTime((0.05 + gust * 0.12 + Math.max(0, cam.position.y - 40) * 0.003) * quiet, t, 0.5);
    this.windF.frequency.setTargetAtTime(280 + gust * 700, t, 0.5);
    // Blätter rauschen erst bei kräftigeren Böen
    this.leafG.gain.setTargetAtTime(Math.max(0, gust - 0.45) * 0.05 * quiet, t, 0.6);
    this.cricketG.gain.setTargetAtTime(nf * 0.03 * quiet, t, 0.4);
    this.droneG.gain.setTargetAtTime(nf * 0.025 * quiet + this.hb * 0.05, t, 1);
    // Im Bauwagen: Außenwelt dumpf, kaum Wald-Hall
    const inside = !!G.player?.inCabin;
    if (inside !== this.inside) {
      this.inside = inside;
      for (const k of ["amb", "sfx"]) this.buses[k].world.frequency.setTargetAtTime(inside ? 900 : 20000, t, 0.15);
      this.revG.gain.setTargetAtTime(inside ? 0.15 : 0.55, t, 0.2);
    }
    this.loopT = (this.loopT || 0) - dt;
    if (this.loopT <= 0) { this.loopT = 0.12; this.updateLoops(t); }

    const pp = G.player.pos;
    const randPos = (r0, r1) => {
      const a = Math.random() * 6.28, r = rand(r0, r1);
      return { x: pp.x + Math.sin(a) * r, y: pp.y + rand(3, 12), z: pp.z + Math.cos(a) * r };
    };
    if (chance(dt * 0.35 * (1 - nf) * quiet)) this.bird(randPos(15, 50));
    if (chance(dt * 0.02 * nf * quiet)) this.owl(randPos(40, 90));
    const fd = Math.hypot(pp.x - CFG.CAMP.x, pp.z - CFG.CAMP.z);
    if (fd < 28 && chance(dt * 7)) this.crackle({ x: CFG.CAMP.x, y: pp.y + 0.5, z: CFG.CAMP.z });
    for (const f of G.flares) if (chance(dt * 8)) this.crackle(f.pos, 0.4, 3000);

    // Herzschlag
    if (this.hb > 0.05 && t > this.hbNext) {
      const period = 1.05 - this.hb * 0.6;
      this.hbNext = t + period;
      for (const [off, v] of [[0, 1], [0.16, 0.7]]) {
        const o = this.osc("sine", 58, t + off, 0.18);
        o.frequency.exponentialRampToValueAtTime(38, t + off + 0.15);
        o.connect(this.env(t + off, 0.01, 0.45 * this.hb * v, 0.16)).connect(this.flat(0));
      }
    }
  }

  setHeartbeat(k) { this.hb += (k - this.hb) * 0.05; }
  /** Stille vor einem Auftritt (scares.js): Wind, Grillen, Vögel verstummen; spätestens nach 30 s zurück */
  hush(on) { if (this.ctx) this.hushUntil = on ? this.now + 30 : 0; }

  // ---------------- Wetter ----------------
  /** Regenstärke 0..1: draußen Rauschen (gedämpft im Wagen), im Bauwagen Trommeln aufs Dach */
  setRain(k, storm = false) {
    if (!this.ok) return;
    const ctx = this.ctx, t = this.now;
    // nur nachführen, wenn sich etwas merklich ändert (spart Automations-Ereignisse)
    const inside = !!G.player?.inCabin;
    const key = Math.round(k * 50) + (storm ? 1000 : 0) + (inside ? 5000 : 0);
    if (key === this.rainKey && this.rainG) return;
    this.rainKey = key;
    if (!this.rainG) {
      this.rainG = ctx.createGain();
      this.rainG.gain.value = 0;
      const n = this.loop(this.noiseBuf);
      n.connect(this.filt("highpass", 900)).connect(this.filt("lowpass", 7500)).connect(this.rainG).connect(this.buses.amb.world);
      // Dach: dumpfes, dichtes Prasseln (umgeht den Innenraum-Tiefpass)
      this.roofG = ctx.createGain();
      this.roofG.gain.value = 0;
      const r = this.loop(this.noiseBuf);
      const am = ctx.createGain();
      am.gain.value = 0.6;
      const lfo = ctx.createOscillator();
      lfo.frequency.value = 7.3;
      const lg = ctx.createGain();
      lg.gain.value = 0.35;
      lfo.connect(lg).connect(am.gain);
      lfo.start();
      r.connect(this.filt("bandpass", 1400, 0.6)).connect(am).connect(this.roofG).connect(this.buses.amb.dry);
    }
    this.rainG.gain.setTargetAtTime(k * (storm ? 0.11 : 0.08), t, 0.8);
    this.roofG.gain.setTargetAtTime(inside ? k * 0.09 : 0, t, 0.3);
  }

  /** Donner nach `delay` Sekunden (nah = scharfer Knall, fern = langes Grollen) */
  thunder(delay = 2) {
    if (!this.ok) return;
    const t = this.now + delay;
    const near = delay < 1.2;
    const out = this.flat(0.6, 1, "amb");
    if (near) this.noise(t, 0.25).connect(this.filt("highpass", 800)).connect(this.env(t, 0.003, 0.35, 0.22)).connect(out);
    const dur = 3 + Math.random() * 2.5;
    const lp = this.filt("lowpass", near ? 420 : 220);
    const src = this.ctx.createBufferSource();
    src.buffer = this.brownBuf;
    src.start(t, Math.random() * 0.5, dur + 0.5);
    src.connect(lp);
    const g = this.env(t, near ? 0.02 : 0.25, near ? 0.6 : 0.4, dur * 0.7, dur * 0.25);
    lp.connect(g).connect(out);
    // Grollen in Wellen
    for (let i = 0; i < 3; i++) {
      const st = t + 0.4 + i * (0.6 + Math.random() * 0.8);
      this.noise(st, 1.2).connect(this.filt("lowpass", 160)).connect(this.env(st, 0.15, 0.25 / (i + 1), 1)).connect(out);
    }
  }

  // ---------------- Dauergeräusche an festen Orten ----------------
  /** Panner + Gain an einer Weltposition (für Schleifen) */
  spot(pos, ref, roll, bus = "amb") {
    const p = this.ctx.createPanner();
    p.panningModel = "HRTF";
    p.distanceModel = "inverse";
    p.refDistance = ref;
    p.rolloffFactor = roll;
    if (p.positionX) { p.positionX.value = pos.x; p.positionY.value = pos.y; p.positionZ.value = pos.z; }
    else p.setPosition(pos.x, pos.y, pos.z);
    const g = this.ctx.createGain();
    g.gain.value = 0;
    g.connect(p);
    p.connect(this.buses[bus].world);
    return g;
  }

  /** Generator (tuckernder Einzylinder), Lagerfeuer (Glutrauschen), Röhrenmonitore (Netzbrummen) */
  updateLoops(t) {
    const ctx = this.ctx;
    if (!this.loops && G.camp?.gen && G.world?.cabin) {
      const L = (this.loops = {});
      // Generator: Sägezahn mit 25-Hz-Takt, tiefpassgefiltert
      L.gen = this.spot(G.camp.gen.position.clone().setY(G.camp.gen.position.y + 0.5), 3, 1.3);
      const chug = ctx.createGain();
      chug.gain.value = 0.55;
      const lfo = ctx.createOscillator();
      lfo.type = "square";
      lfo.frequency.value = 12.5;
      const lg = ctx.createGain();
      lg.gain.value = 0.45;
      lfo.connect(lg).connect(chug.gain);
      lfo.start();
      const lp = this.filt("lowpass", 420, 1.2);
      for (const [f, ty] of [[50, "sawtooth"], [100, "triangle"], [25, "sine"]]) {
        const o = ctx.createOscillator();
        o.type = ty;
        o.frequency.value = f * (0.99 + Math.random() * 0.02);
        o.connect(lp);
        o.start();
      }
      const n = this.loop(this.noiseBuf);
      const ng = ctx.createGain();
      ng.gain.value = 0.12; // Auspuff-Zischen
      n.connect(this.filt("bandpass", 1800, 1.5)).connect(ng).connect(lp);
      lp.connect(chug).connect(L.gen);
      // Lagerfeuer: tiefes Glutrauschen
      const C = CFG.CAMP;
      L.fire = this.spot({ x: C.x, y: (G.camp.gen.position.y || 0) + 0.6, z: C.z }, 2.5, 1.2);
      this.loop(this.brownBuf).connect(this.filt("lowpass", 380)).connect(L.fire);
      // Röhrenmonitore im Bauwagen: leises Netzbrummen + feines Pfeifen
      const mp = G.world.interactables.find((i) => i.id === "monitor")?.pos;
      if (mp) {
        L.crt = this.spot(mp, 0.8, 2.2, "sfx");
        for (const [f, v] of [[50, 1], [100, 0.6], [7800, 0.08]]) {
          const o = ctx.createOscillator();
          o.frequency.value = f;
          const g = ctx.createGain();
          g.gain.value = v;
          o.connect(g).connect(L.crt);
          o.start();
        }
      }
    }
    const L = this.loops;
    if (!L) return;
    const camp = G.camp;
    const genOn = camp.power() && camp.needsPower();
    L.gen.gain.setTargetAtTime(genOn ? 0.16 : 0, t, genOn ? 0.4 : 0.15);
    const fk = camp.fuel > 0 ? 0.3 + 0.7 * Math.min(1, camp.fuel / 60) : 0;
    L.fire.gain.setTargetAtTime(0.22 * fk, t, 0.5);
    L.crt?.gain.setTargetAtTime(camp.power() ? 0.012 : 0, t, 0.2);
  }

  bird(pos) {
    const t = this.now, out = this.at(pos, 8, 1, 0.2, "amb");
    const n = 2 + Math.floor(Math.random() * 4);
    const base = rand(2600, 4200);
    for (let i = 0; i < n; i++) {
      const st = t + i * rand(0.08, 0.16);
      const o = this.osc("sine", base, st, 0.08);
      o.frequency.exponentialRampToValueAtTime(base * rand(1.1, 1.5), st + 0.06);
      o.connect(this.env(st, 0.01, 0.05, 0.06)).connect(out);
    }
  }

  owl(pos) {
    const t = this.now, out = this.at(pos, 25, 1, 0.5, "amb");
    for (const [off, d] of [[0, 0.35], [0.55, 0.18], [0.8, 0.6]]) {
      const o = this.osc("sine", 390, t + off, d + 0.1);
      o.frequency.linearRampToValueAtTime(350, t + off + d);
      o.connect(this.env(t + off, 0.08, 0.12, d)).connect(out);
    }
  }

  crackle(pos, vol = 1, f = 2000) {
    const t = this.now;
    const n = this.noise(t, 0.03);
    n.connect(this.filt("highpass", f)).connect(this.env(t, 0.001, 0.12 * vol * rand(0.3, 1), 0.03)).connect(this.at(pos, 3, 1.2, 0.05, "amb"));
  }

  // ---------------- Spieler ----------------
  /** surface: grass, leaves (Waldboden), gravel, water, wood (Bauwagenboden), metal (Gittertreppe) */
  footstep(surface, vol) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.flat(surface === "wood" || surface === "metal" ? 0.01 : 0.03);
    if (surface === "water") {
      this.noise(t, 0.25).connect(this.filt("lowpass", 900)).connect(this.env(t, 0.02, 0.18 * vol, 0.22)).connect(out);
      this.noise(t + 0.08, 0.15).connect(this.filt("bandpass", 2400, 2)).connect(this.env(t + 0.08, 0.01, 0.05 * vol, 0.12)).connect(out);
      return;
    }
    if (surface === "wood") {
      // hohler Dielenboden: tiefer Klopfer + kurzes Knarzen ab und zu
      const o = this.osc("sine", rand(150, 190), t, 0.12);
      o.frequency.exponentialRampToValueAtTime(95, t + 0.1);
      o.connect(this.env(t, 0.003, 0.16 * vol, 0.1)).connect(out);
      this.noise(t, 0.04).connect(this.filt("bandpass", 1100, 1.5)).connect(this.env(t, 0.002, 0.08 * vol, 0.04)).connect(out);
      if (chance(0.25)) {
        const c = this.osc("sawtooth", rand(260, 340), t + 0.05, 0.22);
        c.frequency.linearRampToValueAtTime(rand(200, 260), t + 0.25);
        c.connect(this.filt("bandpass", 900, 6)).connect(this.env(t + 0.05, 0.05, 0.025 * vol, 0.15)).connect(out);
      }
      return;
    }
    if (surface === "metal") {
      for (const f of [420, 1130, 2350]) this.osc("triangle", f * rand(0.97, 1.03), t, 0.2).connect(this.env(t, 0.001, 0.05 * vol, 0.18)).connect(out);
      this.noise(t, 0.04).connect(this.filt("highpass", 2000)).connect(this.env(t, 0.001, 0.12 * vol, 0.04)).connect(out);
      return;
    }
    if (surface === "leaves") {
      // trockenes Laub: viele kleine Knistergeräusche + gedämpfter Tritt
      this.noise(t, 0.06).connect(this.filt("lowpass", 700)).connect(this.env(t, 0.005, 0.14 * vol, 0.06)).connect(out);
      const n = 4 + Math.floor(Math.random() * 4);
      for (let i = 0; i < n; i++) {
        const st = t + rand(0, 0.11);
        this.noise(st, 0.015).connect(this.filt("bandpass", rand(2500, 5200), 1.2)).connect(this.env(st, 0.001, 0.09 * vol * rand(0.4, 1), 0.015)).connect(out);
      }
      return;
    }
    const f = surface === "gravel" ? 2600 : 1500;
    for (let i = 0; i < (surface === "gravel" ? 3 : 2); i++) {
      const st = t + i * 0.025;
      this.noise(st, 0.07).connect(this.filt("bandpass", f * rand(0.8, 1.2), 0.9)).connect(this.env(st, 0.005, 0.22 * vol, 0.07)).connect(out);
    }
    if (surface === "grass") this.noise(t + 0.03, 0.12).connect(this.filt("highpass", 3500)).connect(this.env(t + 0.03, 0.02, 0.03 * vol, 0.1)).connect(out); // Halme streifen
  }

  click(v = 1) {
    if (!this.ok) return;
    const t = this.now;
    // weicher, kurzer Schaltklick statt hartem Rechteck-Piepen
    this.noise(t, 0.012).connect(this.filt("bandpass", 3200, 2)).connect(this.env(t, 0.001, 0.1 * v, 0.012)).connect(this.flat(0));
    this.osc("sine", 900, t, 0.03).connect(this.env(t, 0.001, 0.025 * v, 0.025)).connect(this.flat(0));
  }

  /** metallischer Kurzklick (Waffenmechanik) */
  tick(t, f = 3200, v = 0.2, d = 0.03) {
    this.noise(t, d).connect(this.filt("bandpass", f, 2.5)).connect(this.env(t, 0.001, v, d)).connect(this.flat(0.02));
    this.osc("triangle", f * 0.42, t, d).connect(this.env(t, 0.001, v * 0.15, d)).connect(this.flat(0));
  }

  /** Repetieren nach dem Schuss: Kammer hoch, zurück (Hülse fliegt), vor, runter */
  boltCycle(delay = 0.3) {
    if (!this.ok) return;
    const t = this.now + delay;
    this.tick(t, 2600, 0.12, 0.025); // Kammerstängel hoch
    // zurückziehen: Gleiten + harter Anschlag
    this.noise(t + 0.12, 0.12).connect(this.filt("bandpass", 4200, 1.5)).connect(this.env(t + 0.12, 0.03, 0.05, 0.09)).connect(this.flat(0.02));
    this.tick(t + 0.24, 2100, 0.32, 0.04);
    this.clack(t + 0.24, 0.22, 190);
    // Hülse landet im Gras/Laub (oder klingelt auf Holz)
    const wood = G.player?.inCabin;
    for (const [off, f] of [[0.62, wood ? 5200 : 6400], [0.7, wood ? 4300 : 5600]]) {
      this.osc("sine", f, t + off, 0.08).connect(this.env(t + off, 0.001, wood ? 0.035 : 0.012, wood ? 0.08 : 0.04)).connect(this.flat(0.05));
    }
    // vorschieben + verriegeln
    this.noise(t + 0.38, 0.1).connect(this.filt("bandpass", 3800, 1.5)).connect(this.env(t + 0.38, 0.02, 0.045, 0.08)).connect(this.flat(0.02));
    this.tick(t + 0.48, 2400, 0.3, 0.035);
    this.clack(t + 0.48, 0.24, 200);
    this.tick(t + 0.58, 1800, 0.16, 0.03);
  }

  dryFire() {
    if (!this.ok) return;
    this.tick(this.now, 2900, 0.16, 0.02);
  }

  /** Zielfernrohr anlegen / absetzen: Stoff, Schaft an der Wange */
  scope(on) {
    if (!this.ok) return;
    const t = this.now;
    this.noise(t, 0.18).connect(this.filt("bandpass", on ? 1400 : 1100, 0.8)).connect(this.env(t, 0.04, 0.035, 0.12)).connect(this.flat(0));
    if (on) this.osc("sine", 140, t + 0.05, 0.08).connect(this.env(t + 0.05, 0.005, 0.05, 0.07)).connect(this.flat(0));
  }

  beep() {
    if (!this.ok) return;
    const t = this.now;
    for (const off of [0, 0.18]) this.osc("sine", 1450, t + off, 0.1).connect(this.env(t + off, 0.005, 0.07, 0.09)).connect(this.flat(0));
  }

  /** Funkgerät: Rauschsperre öffnet (Klick + Rauschstoß) */
  radioSquelch(len = 0.35) {
    if (!this.ok) return;
    const t = this.now;
    this.tick(t, 1900, 0.08, 0.02);
    this.noise(t + 0.02, len).connect(this.filt("bandpass", 2200, 0.7)).connect(this.env(t + 0.02, 0.01, 0.05, len * 0.8, len * 0.2)).connect(this.flat(0));
  }

  /** verzerrte Funkstimme (Formant-Silben, Bandpass wie ein kleiner Lautsprecher) */
  radioVoice(dur = 2.4) {
    if (!this.ok) return;
    const t = this.now + 0.25;
    const out = this.flat(0.05, 1);
    const bp = this.filt("bandpass", 1500, 0.9);
    const drive = this.ctx.createWaveShaper();
    const curve = new Float32Array(256);
    for (let i = 0; i < 256; i++) { const x = i / 128 - 1; curve[i] = Math.tanh(x * 3); }
    drive.curve = curve;
    bp.connect(drive).connect(out);
    // Silben: Grundton mit Formantfiltern, Tonhöhe wie bei Sprache leicht fallend
    let st = t;
    const F = [[700, 1200], [400, 2000], [550, 1700], [300, 2300], [650, 1000]];
    while (st < t + dur) {
      const len = rand(0.08, 0.2);
      const f0 = rand(105, 140) * (1 - (st - t) / dur * 0.15);
      const o = this.osc("sawtooth", f0, st, len);
      o.frequency.linearRampToValueAtTime(f0 * rand(0.85, 1.05), st + len);
      const [f1, f2] = F[Math.floor(Math.random() * F.length)];
      const g = this.env(st, 0.015, 0.09, len * 0.6, len * 0.3);
      const a = this.filt("bandpass", f1, 5), b = this.filt("bandpass", f2, 6);
      o.connect(a).connect(g); o.connect(b).connect(g);
      g.connect(bp);
      // Konsonanten-Zischen
      if (chance(0.35)) this.noise(st, 0.05).connect(this.filt("highpass", 3000)).connect(this.env(st, 0.005, 0.03, 0.04)).connect(bp);
      st += len + (chance(0.2) ? rand(0.12, 0.25) : rand(0.01, 0.04));
    }
    // Hintergrundrauschen während der Durchsage + Rauschsperre am Ende
    this.noise(t, dur).connect(this.filt("bandpass", 2400, 0.6)).connect(this.env(t, 0.02, 0.018, 0.05, dur)).connect(out);
    this.noise(t + dur + 0.05, 0.25).connect(this.filt("bandpass", 2200, 0.7)).connect(this.env(t + dur + 0.05, 0.005, 0.05, 0.2)).connect(this.flat(0));
  }

  /** Nachgeahmte Menschenstimme aus dem Wald: "hallo" (fragend, steigend) oder "hilfe" (fallend).
   *  Zwei Silben aus Formanten – fast richtig, aber zu tief und zu gleichmäßig: unheimlich. */
  mimicVoice(pos, kind = "hallo") {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 40, 0.7, 0.45); // trägt weit durch den Wald
    // Silben: [Dauer, Grundton-Start, -Ende, F1, F2, Behauchung]
    const syl = kind === "hilfe"
      ? [[0.22, 190, 175, 400, 2100, 0.6], [0.34, 170, 120, 500, 1700, 0.2]]
      : kind === "name"
        ? [[0.18, 140, 135, 650, 1100, 0.1], [0.38, 135, 165, 550, 1500, 0.05]]
        : [[0.16, 150, 160, 750, 1200, 0.7], [0.42, 150, 205, 500, 900, 0.05]];
    let st = t + rand(0, 0.2);
    for (const [d, f0, f1, F1, F2, br] of syl) {
      const o = this.osc("sawtooth", f0 * 0.82, st, d); // etwas zu tief
      o.frequency.linearRampToValueAtTime(f1 * 0.82, st + d);
      const vib = this.osc("sine", 4.5, st, d);
      const vg = this.ctx.createGain();
      vg.gain.value = 3;
      vib.connect(vg).connect(o.frequency);
      const g = this.env(st, 0.03, 0.26, d * 0.55, d * 0.35);
      o.connect(this.filt("bandpass", F1, 6)).connect(g);
      o.connect(this.filt("bandpass", F2, 8)).connect(g);
      g.connect(this.filt("lowpass", 2600)).connect(out);
      if (br > 0) this.noise(st, 0.08).connect(this.filt("bandpass", 1600, 1)).connect(this.env(st, 0.01, 0.05 * br, 0.07)).connect(out);
      st += d + 0.06;
    }
  }

  /** Schritt an einer Weltposition (die Kreatur macht deine Schritte nach) */
  footstepAt(pos, surface = "leaves", vol = 0.6) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 5, 1.1, 0.15);
    this.noise(t, 0.07).connect(this.filt("lowpass", 650)).connect(this.env(t, 0.005, 0.22 * vol, 0.07)).connect(out);
    const n = surface === "leaves" ? 5 : 2;
    for (let i = 0; i < n; i++) {
      const st = t + rand(0, 0.1);
      this.noise(st, 0.015).connect(this.filt("bandpass", rand(2200, 4800), 1.2)).connect(this.env(st, 0.001, 0.1 * vol, 0.015)).connect(out);
    }
  }

  /** Geister-Funkspruch: Rauschsperre, verzerrte Stimme – obwohl niemand ruft */
  ghostRadio(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 3, 1.4, 0.1);
    this.noise(t, 0.4).connect(this.filt("bandpass", 2200, 0.7)).connect(this.env(t, 0.01, 0.08, 0.3, 0.05)).connect(out);
    // "Hier ... Talbach" – drei Silben, abgehackt, zu langsam
    let st = t + 0.5;
    for (const [d, f, F1, F2] of [[0.2, 120, 400, 2200], [0.25, 112, 700, 1200], [0.35, 100, 650, 1050]]) {
      const o = this.osc("sawtooth", f, st, d);
      o.frequency.linearRampToValueAtTime(f * 0.9, st + d);
      const g = this.env(st, 0.02, 0.12, d * 0.6, d * 0.3);
      o.connect(this.filt("bandpass", F1, 5)).connect(g);
      o.connect(this.filt("bandpass", F2, 6)).connect(g);
      g.connect(this.filt("bandpass", 1500, 0.9)).connect(out);
      st += d + rand(0.15, 0.4);
    }
    this.noise(st, 0.3).connect(this.filt("bandpass", 2200, 0.7)).connect(this.env(st, 0.005, 0.07, 0.25)).connect(out);
  }

  /** Kreatur schlägt gegen den Bauwagen: dumpfer Holzschlag, klappernde Bretter */
  woodBang(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.flat(0.25, 1); // man ist drinnen – direkt und nah
    for (const [off, v] of [[0, 0.6], [0.38, 0.48]]) {
      const st = t + off;
      const o = this.osc("sine", 70, st, 0.5);
      o.frequency.exponentialRampToValueAtTime(38, st + 0.4);
      o.connect(this.env(st, 0.002, 0.75 * v, 0.45)).connect(out);
      this.noise(st, 0.3).connect(this.filt("bandpass", 260, 1.2)).connect(this.env(st, 0.002, 0.6 * v, 0.28)).connect(out);
      for (const f of [180, 310, 520]) this.osc("triangle", f * rand(0.95, 1.05), st, 0.35).connect(this.env(st, 0.002, 0.06 * v, 0.3)).connect(out);
      // Bretter und Geschirr klappern nach
      for (let i = 0; i < 6; i++) {
        const c = st + 0.05 + Math.random() * 0.3;
        this.noise(c, 0.02).connect(this.filt("bandpass", rand(1800, 4200), 3)).connect(this.env(c, 0.001, 0.06 * v, 0.02)).connect(out);
      }
    }
    this.growl(pos, 58, 1.2, 0.45, 14);
  }

  /** Treffer: dumpfer Schlag + Keuchen; ab 20 Schaden Welt kurz dumpf und Ohrenklingeln */
  hurt(amount = 10) {
    if (!this.ok) return;
    const t = this.now;
    const gasp = this.noise(t, 0.4), bp = this.filt("bandpass", 750 + Math.random() * 300, 2.5);
    bp.frequency.setValueAtTime(bp.frequency.value, t);
    bp.frequency.exponentialRampToValueAtTime(420, t + 0.35);
    gasp.connect(bp).connect(this.env(t + 0.04, 0.02, 0.5, 0.3)).connect(this.flat(0.05));
    if (amount >= 20) {
      const f = this.daze.frequency;
      f.cancelScheduledValues(t);
      f.setValueAtTime(650, t);
      f.setTargetAtTime(20000, t + 0.5, 0.7);
      const ring = this.osc("sine", 3700, t, 2.6), g = this.ctx.createGain();
      g.gain.setValueAtTime(0, t);
      g.gain.linearRampToValueAtTime(0.035 * this.vol.master, t + 0.08);
      g.gain.exponentialRampToValueAtTime(0.0005, t + 2.5);
      ring.connect(g).connect(this.comp); // am Tiefpass vorbei: das Klingeln ist im Kopf
    }
    const o = this.osc("sine", 150, t, 0.3);
    o.frequency.exponentialRampToValueAtTime(70, t + 0.25);
    o.connect(this.env(t, 0.005, 0.5, 0.25)).connect(this.flat(0));
    this.noise(t, 0.15).connect(this.filt("lowpass", 600)).connect(this.env(t, 0.005, 0.4, 0.15)).connect(this.flat(0));
  }

  gunshot() {
    if (!this.ok) return;
    const t = this.now;
    const inside = !!G.player?.inCabin;
    const out = this.flat(inside ? 0.25 : 0.9);
    // Überschallknall: sehr kurzer, heller Transient
    this.noise(t, 0.012).connect(this.filt("highpass", 2500)).connect(this.env(t, 0.0005, 0.9, 0.012)).connect(out);
    // Mündungsknall: breites Rauschen, schnell dunkler werdend
    const n = this.noise(t, 0.8);
    const lp = this.filt("lowpass", 9000);
    lp.frequency.setValueAtTime(9000, t);
    lp.frequency.exponentialRampToValueAtTime(450, t + 0.45);
    n.connect(lp).connect(this.env(t, 0.001, 0.68, inside ? 0.35 : 0.6)).connect(out);
    // Druckwelle
    const o = this.osc("sine", 95, t, 0.5);
    o.frequency.exponentialRampToValueAtTime(32, t + 0.4);
    o.connect(this.env(t, 0.001, 0.62, 0.42)).connect(out);
    if (inside) {
      // enger Raum: harte frühe Reflexionen, danach Ohrenklingeln
      for (const d of [0.011, 0.019, 0.031]) this.noise(t + d, 0.08).connect(this.filt("lowpass", 3000)).connect(this.env(t + d, 0.001, 0.3, 0.08)).connect(this.flat(0));
      const ring = this.osc("sine", 3700, t + 0.05, 2.6);
      ring.connect(this.env(t + 0.05, 0.08, 0.012, 2.4)).connect(this.flat(0));
      return;
    }
    // rollendes Echo durch den Wald: mehrere Reflexionen aus verschiedenen Richtungen, immer dumpfer
    const pp = G.player?.pos || { x: 0, y: 0, z: 0 };
    for (let i = 0; i < 5; i++) {
      const d = 0.35 + i * rand(0.22, 0.4);
      const a = Math.random() * Math.PI * 2, r = 80 + i * 60;
      const pos = { x: pp.x + Math.sin(a) * r, y: pp.y + 10, z: pp.z + Math.cos(a) * r };
      const e = this.ctx.createPanner();
      e.panningModel = "equalpower";
      if (e.positionX) { e.positionX.value = pos.x; e.positionY.value = pos.y; e.positionZ.value = pos.z; } else e.setPosition(pos.x, pos.y, pos.z);
      e.refDistance = 1e4; // nur Richtung, keine Abschwächung
      const g = this.flat(0.5, 1);
      e.connect(g);
      this.noise(t + d, 0.7).connect(this.filt("lowpass", 1100 - i * 160)).connect(this.env(t + d, 0.03, 0.16 * Math.pow(0.68, i), 0.65)).connect(e);
    }
    // langes Grollen im Tal
    this.noise(t + 0.2, 2.8).connect(this.filt("lowpass", 260)).connect(this.env(t + 0.2, 0.3, 0.1, 2.4)).connect(this.flat(0.4));
  }

  /** Nachladen: Kammer auf, n Patronen einschieben, Kammer zu (passt zur 2-s-Animation) */
  /** dumpfer Metall-Anschlag (Verschluss rastet ein) – gibt der Mechanik Gewicht */
  clack(t, v = 0.3, f = 210) {
    const o = this.osc("sine", f, t, 0.07);
    o.frequency.exponentialRampToValueAtTime(f * 0.6, t + 0.06);
    o.connect(this.env(t, 0.001, v, 0.06)).connect(this.flat(0.03));
    this.noise(t, 0.035).connect(this.filt("bandpass", 1700, 1.8)).connect(this.env(t, 0.001, v * 0.8, 0.035)).connect(this.flat(0.03));
  }

  /** Nachladen: Kammer auf, n Patronen einschieben, Kammer zu (passt zur 2-s-Animation).
   *  Deutlich hörbar (früher ging es neben dem Schuss unter). */
  reload(n = 4) {
    if (!this.ok) return;
    const t = this.now;
    // Kammerstängel hoch + zurück
    this.tick(t + 0.05, 2600, 0.3, 0.03);
    this.clack(t + 0.06, 0.18, 260);
    this.noise(t + 0.12, 0.1).connect(this.filt("bandpass", 4200, 1.5)).connect(this.env(t + 0.12, 0.03, 0.12, 0.08)).connect(this.flat(0));
    this.tick(t + 0.24, 2100, 0.45, 0.045);
    this.clack(t + 0.24, 0.32, 190);
    const k = Math.max(1, Math.min(5, n));
    for (let i = 0; i < k; i++) {
      const st = t + 0.62 + i * (0.95 / k);
      // Patrone in die Kammer drücken: Messing schabt, Feder schnappt, leises Klingeln
      this.noise(st - 0.04, 0.05).connect(this.filt("bandpass", 3000, 2)).connect(this.env(st - 0.04, 0.01, 0.08, 0.04)).connect(this.flat(0));
      this.tick(st, 3400, 0.38, 0.025);
      this.clack(st + 0.005, 0.12, 320);
      this.osc("sine", 5200 + i * 140, st + 0.01, 0.06).connect(this.env(st + 0.01, 0.001, 0.03, 0.06)).connect(this.flat(0));
    }
    // vorschieben + verriegeln
    this.noise(t + 1.68, 0.1).connect(this.filt("bandpass", 3800, 1.5)).connect(this.env(t + 1.68, 0.02, 0.12, 0.08)).connect(this.flat(0));
    this.tick(t + 1.78, 2400, 0.45, 0.04);
    this.clack(t + 1.78, 0.34, 200);
    this.tick(t + 1.86, 1800, 0.35, 0.035);
    this.clack(t + 1.86, 0.25, 170);
  }

  shutter() {
    if (!this.ok) return;
    const t = this.now;
    for (const off of [0, 0.07]) this.noise(t + off, 0.03).connect(this.filt("highpass", 2500)).connect(this.env(t + off, 0.001, 0.3, 0.03)).connect(this.flat(0));
    const o = this.osc("sine", 3500, t + 0.1, 0.5);
    o.frequency.linearRampToValueAtTime(6000, t + 0.5);
    o.connect(this.env(t + 0.1, 0.05, 0.015, 0.4)).connect(this.flat(0));
  }

  place(type) {
    if (!this.ok) return;
    const t = this.now;
    this.noise(t, 0.1).connect(this.filt("lowpass", 700)).connect(this.env(t, 0.005, 0.3, 0.1)).connect(this.flat(0));
    if (type === "trap") this.osc("triangle", 1200, t + 0.05, 0.15).connect(this.env(t + 0.05, 0.001, 0.08, 0.15)).connect(this.flat(0));
  }

  knock(pos, n = 3, vol = 1, delay = 0, far = false) {
    if (!this.ok) return;
    const t = this.now + delay;
    const out = far ? this.at(pos, 45, 0.7) : this.flat(0.7, 0.9);
    let st = t;
    for (let i = 0; i < n; i++) {
      const o = this.osc("sine", rand(240, 300), st, 0.15);
      o.frequency.exponentialRampToValueAtTime(150, st + 0.12);
      o.connect(this.env(st, 0.001, 0.8 * vol, 0.12)).connect(out);
      this.noise(st, 0.05).connect(this.filt("bandpass", 1000, 2)).connect(this.env(st, 0.001, 0.6 * vol, 0.05)).connect(out);
      st += rand(0.5, 0.8);
    }
  }

  // ---------------- Kreatur ----------------
  howl(pos, pitch = 1) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 70, 0.55);
    const dur = 3.8;
    const f0 = 150 * pitch;
    const make = (type, mul, vol) => {
      const o = this.osc(type, f0 * mul, t, dur);
      const f = o.frequency;
      f.setValueAtTime(f0 * mul, t);
      f.exponentialRampToValueAtTime(f0 * 2.2 * mul, t + 0.9);
      f.linearRampToValueAtTime(f0 * 1.9 * mul, t + 2.6);
      f.exponentialRampToValueAtTime(f0 * 0.9 * mul, t + dur);
      const vib = this.osc("sine", 5.2, t, dur);
      const vg = this.ctx.createGain();
      vg.gain.value = 7 * mul;
      vib.connect(vg).connect(f);
      return o;
    };
    const g = this.env(t, 0.5, 0.55, 1.6, 1.7);
    const bp1 = this.filt("peaking", 700, 2); bp1.gain.value = 9;
    const bp2 = this.filt("peaking", 1250, 3); bp2.gain.value = 6;
    const lp = this.filt("lowpass", 2200);
    const a = make("sawtooth", 1, 1), b = make("triangle", 1.005, 1), c = make("sine", 0.5, 1);
    a.connect(bp1); b.connect(bp1); c.connect(bp1);
    bp1.connect(bp2).connect(lp).connect(g).connect(out);
    this.noise(t, dur).connect(this.filt("bandpass", 900, 0.7)).connect(this.env(t, 0.6, 0.06, 1.5, 1.6)).connect(out);
  }

  growl(pos, f = 62, dur = 1.4, vol = 0.5, ref = 12) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, ref, 1);
    const lp = this.filt("lowpass", 700);
    const am = this.ctx.createGain();
    am.gain.value = 0.6;
    const mod = this.osc("sine", 24, t, dur);
    const mg = this.ctx.createGain();
    mg.gain.value = 0.4;
    mod.connect(mg).connect(am.gain);
    for (const m of [1, 1.51, 2.02]) {
      const o = this.osc("sawtooth", f * m * rand(0.98, 1.02), t, dur);
      o.frequency.linearRampToValueAtTime(f * m * 0.85, t + dur);
      o.connect(lp);
    }
    lp.connect(am).connect(this.env(t, 0.15, vol, dur * 0.6, dur * 0.3)).connect(out);
    this.noise(t, dur).connect(this.filt("lowpass", 400)).connect(this.env(t, 0.1, vol * 0.5, dur * 0.7)).connect(out);
  }

  breath(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 6, 1, 0.1);
    for (const off of [0, 1.6]) {
      this.noise(t + off, 1.4).connect(this.filt("bandpass", off ? 350 : 500, 1.2)).connect(this.env(t + off, 0.6, 0.35, 0.8)).connect(out);
    }
  }

  roar(pos, pitch = 1) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 30, 0.8);
    const dur = 1.9;
    const bp = this.filt("bandpass", 800, 0.8);
    const g = this.env(t, 0.08, 1.0, 1.1, 0.6);
    for (const m of [1, 1.33, 2.1]) {
      const o = this.osc("sawtooth", 105 * m * pitch, t, dur);
      o.frequency.linearRampToValueAtTime(170 * m * pitch, t + 0.35);
      o.frequency.exponentialRampToValueAtTime(80 * m * pitch, t + dur);
      o.connect(bp);
    }
    bp.connect(g).connect(out);
    this.noise(t, dur).connect(this.filt("bandpass", 1300, 0.6)).connect(this.env(t, 0.05, 0.5, 1.3, 0.4)).connect(out);
  }

  creaturePain(pos) { this.roar(pos, 1.5); }

  deathHowl(pos) {
    if (!this.ok) return;
    this.howl(pos, 0.8);
    setTimeout(() => this.growl(pos, 50, 3, 0.6, 20), 2500);
  }

  thump(pos, vol = 1) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 9, 1.2, 0.1);
    const o = this.osc("sine", 62, t, 0.2);
    o.frequency.exponentialRampToValueAtTime(35, t + 0.18);
    o.connect(this.env(t, 0.005, 0.9 * vol, 0.18)).connect(out);
    this.noise(t, 0.12).connect(this.filt("lowpass", 350)).connect(this.env(t, 0.005, 0.6 * vol, 0.12)).connect(out);
  }

  snap(pos, vol = 1) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 16, 1, 0.3);
    const n = 3 + Math.floor(Math.random() * 4);
    for (let i = 0; i < n; i++) {
      const st = t + i * rand(0.012, 0.04);
      this.noise(st, 0.02).connect(this.filt("highpass", 1400)).connect(this.env(st, 0.001, 0.7 * vol * rand(0.4, 1), 0.025)).connect(out);
    }
    this.noise(t, 0.06).connect(this.filt("bandpass", 600, 1)).connect(this.env(t, 0.001, 0.5 * vol, 0.06)).connect(out);
  }

  eat(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 7, 1, 0.15);
    for (let i = 0; i < 3; i++) {
      const st = t + i * rand(0.15, 0.3);
      this.noise(st, 0.08).connect(this.filt("lowpass", 1300)).connect(this.env(st, 0.005, 0.5, 0.08)).connect(out);
    }
    if (chance(0.3)) this.growl(pos, 55, 0.8, 0.25, 7);
  }

  crash(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 20, 1);
    this.noise(t, 0.6).connect(this.filt("lowpass", 2500)).connect(this.env(t, 0.002, 0.9, 0.5)).connect(out);
    for (const f of [430, 1170, 1890]) this.osc("triangle", f, t, 0.4).connect(this.env(t, 0.001, 0.15, 0.35)).connect(out);
    this.thump(pos, 1.2);
  }

  trapSnap(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 30, 0.8);
    for (const f of [620, 1385, 2240, 3310]) this.osc("sine", f, t, 0.6).connect(this.env(t, 0.001, 0.25, 0.55)).connect(out);
    this.noise(t, 0.08).connect(this.filt("highpass", 1800)).connect(this.env(t, 0.001, 0.9, 0.08)).connect(out);
  }

  flare(pos) {
    if (!this.ok) return;
    const t = this.now;
    this.noise(t, 1.8).connect(this.filt("highpass", 2200)).connect(this.env(t, 0.02, 0.35, 1.7)).connect(this.at(pos, 8, 1, 0.1));
  }

  sting() {
    if (!this.ok) return;
    const t = this.now;
    const out = this.flat(0.6, 1);
    const lp = this.filt("lowpass", 200, 2);
    lp.frequency.setValueAtTime(200, t);
    lp.frequency.exponentialRampToValueAtTime(2400, t + 0.5);
    lp.frequency.exponentialRampToValueAtTime(400, t + 2.5);
    for (const f of [98, 103.8, 146.8, 155.6]) this.osc("sawtooth", f, t, 2.6).connect(lp);
    lp.connect(this.env(t, 0.06, 0.18, 2.2, 0.2)).connect(out);
    for (const f of [1760, 1865]) this.osc("sine", f, t, 2).connect(this.env(t, 0.3, 0.025, 1.5)).connect(out);
  }

  swipe(pos) {
    if (!this.ok) return;
    this.whoosh(pos);
    setTimeout(() => this.thump(pos, 1.4), 120);
  }

  whoosh(pos) {
    if (!this.ok) return;
    const t = this.now;
    const bp = this.filt("bandpass", 400, 1.5);
    bp.frequency.setValueAtTime(400, t);
    bp.frequency.exponentialRampToValueAtTime(1600, t + 0.35);
    this.noise(t, 0.4).connect(bp).connect(this.env(t, 0.1, 0.5, 0.3)).connect(this.at(pos, 10, 1, 0.1));
  }

  impact(pos) {
    if (!this.ok) return;
    this.thump(pos, 1);
    this.snap(pos, 0.6);
  }

  // ---------------- Tiere ----------------
  wolfHowl(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 60, 0.6);
    for (const [off, m] of [[0, 1], [0.7, 1.18], [1.4, 0.92]]) {
      const st = t + off, dur = 2.6;
      const o = this.osc("sine", 420 * m, st, dur);
      o.frequency.exponentialRampToValueAtTime(680 * m, st + 0.6);
      o.frequency.linearRampToValueAtTime(640 * m, st + 1.8);
      o.frequency.exponentialRampToValueAtTime(420 * m, st + dur);
      const vib = this.osc("sine", 6, st, dur);
      const vg = this.ctx.createGain();
      vg.gain.value = 8;
      vib.connect(vg).connect(o.frequency);
      o.connect(this.env(st, 0.3, 0.16, 1.2, 1.0)).connect(out);
    }
  }

  wolfGrowl(pos) { this.growl(pos, 110, 0.9, 0.3, 8); }

  whine(pos) {
    if (!this.ok) return;
    const t = this.now;
    const o = this.osc("sine", 950, t, 0.45);
    o.frequency.exponentialRampToValueAtTime(560, t + 0.4);
    o.connect(this.env(t, 0.02, 0.2, 0.4)).connect(this.at(pos, 8));
  }

  bite(pos) {
    if (!this.ok) return;
    const t = this.now;
    this.noise(t, 0.06).connect(this.filt("bandpass", 1800, 1)).connect(this.env(t, 0.001, 0.6, 0.06)).connect(this.at(pos, 5));
    this.growl(pos, 120, 0.5, 0.35, 6);
  }

  deerBark(pos) {
    if (!this.ok) return;
    const t = this.now;
    const o = this.osc("sawtooth", 620, t, 0.18);
    o.frequency.exponentialRampToValueAtTime(260, t + 0.16);
    o.connect(this.filt("lowpass", 1400)).connect(this.env(t, 0.005, 0.18, 0.15)).connect(this.at(pos, 15));
  }

  deerScream(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 45, 0.8);
    const o = this.osc("sawtooth", 800, t, 0.9);
    o.frequency.linearRampToValueAtTime(1250, t + 0.25);
    o.frequency.exponentialRampToValueAtTime(500, t + 0.85);
    o.connect(this.filt("bandpass", 1300, 1.5)).connect(this.env(t, 0.02, 0.45, 0.8)).connect(out);
  }

  /** Wildschwein: tiefes Grunzen (small = Frischling, höher und leiser) */
  boarGrunt(pos, small = false) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, small ? 5 : 9, 1, 0.1);
    const n = 1 + Math.floor(Math.random() * 3);
    for (let i = 0; i < n; i++) {
      const st = t + i * (0.16 + Math.random() * 0.08);
      const f = (small ? 210 : 85) * (0.9 + Math.random() * 0.2);
      const o = this.osc("sawtooth", f, st, 0.16);
      o.frequency.exponentialRampToValueAtTime(f * 0.75, st + 0.14);
      o.connect(this.filt("lowpass", small ? 1400 : 600, 2)).connect(this.env(st, 0.01, small ? 0.08 : 0.22, 0.13)).connect(out);
      this.noise(st, 0.12).connect(this.filt("bandpass", small ? 900 : 400, 1.5)).connect(this.env(st, 0.01, small ? 0.04 : 0.12, 0.1)).connect(out);
    }
  }

  /** Wildschwein: schrilles Quieken (loud = Angriff/Treffer) */
  boarSqueal(pos, loud = false) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, loud ? 20 : 12, 0.9);
    const o = this.osc("sawtooth", 700, t, 0.7);
    o.frequency.linearRampToValueAtTime(1400, t + 0.12);
    o.frequency.exponentialRampToValueAtTime(820, t + 0.6);
    o.connect(this.filt("bandpass", 1600, 2)).connect(this.env(t, 0.02, loud ? 0.35 : 0.18, 0.55)).connect(out);
    if (loud) this.growl(pos, 90, 0.6, 0.3, 10);
  }

  /** Krähe: heiseres "Kraah" */
  crowCaw(pos) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 25, 0.8, 0.35);
    const n = 1 + Math.floor(Math.random() * 3);
    for (let i = 0; i < n; i++) {
      const st = t + i * (0.32 + Math.random() * 0.12);
      const f = 520 + Math.random() * 120;
      const o = this.osc("sawtooth", f, st, 0.3);
      o.frequency.linearRampToValueAtTime(f * 0.82, st + 0.26);
      const am = this.osc("square", 38 + Math.random() * 10, st, 0.3);
      const amg = this.ctx.createGain();
      amg.gain.value = 0.5;
      const g = this.ctx.createGain();
      g.gain.value = 0.5;
      am.connect(amg).connect(g.gain);
      o.connect(this.filt("bandpass", 1150, 3)).connect(g).connect(this.env(st, 0.02, 0.3, 0.24)).connect(out);
    }
  }

  /** Flügelschlag eines auffliegenden Schwarms */
  wings(pos, count = 6) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.at(pos, 12, 1, 0.15);
    for (let i = 0; i < count * 4; i++) {
      const st = t + Math.random() * 1.2;
      this.noise(st, 0.06).connect(this.filt("bandpass", 600 + Math.random() * 500, 1.2)).connect(this.env(st, 0.01, 0.08, 0.05)).connect(out);
    }
  }
}
