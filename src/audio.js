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
    this.master.connect(comp);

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

    // Lautstärke-Busse: Ambiente & Effekte (jeweils trocken + Hall)
    const mkBus = () => {
      const dry = ctx.createGain(), rev = ctx.createGain();
      dry.connect(this.master);
      rev.connect(this.reverb);
      return { dry, rev };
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
    wind.connect(this.windF).connect(this.windG).connect(this.buses.amb.dry);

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
    cr.connect(bp).connect(am).connect(this.cricketG).connect(this.buses.amb.dry);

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
    p.connect(B.dry);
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
    this.windG.gain.setTargetAtTime(0.05 + gust * 0.12 + Math.max(0, cam.position.y - 40) * 0.003, t, 0.5);
    this.windF.frequency.setTargetAtTime(280 + gust * 700, t, 0.5);
    this.cricketG.gain.setTargetAtTime(nf * 0.03, t, 1);
    this.droneG.gain.setTargetAtTime(nf * 0.025 + this.hb * 0.05, t, 1);

    const pp = G.player.pos;
    const randPos = (r0, r1) => {
      const a = Math.random() * 6.28, r = rand(r0, r1);
      return { x: pp.x + Math.sin(a) * r, y: pp.y + rand(3, 12), z: pp.z + Math.cos(a) * r };
    };
    if (chance(dt * 0.35 * (1 - nf))) this.bird(randPos(15, 50));
    if (chance(dt * 0.02 * nf)) this.owl(randPos(40, 90));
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
  footstep(surface, vol) {
    if (!this.ok) return;
    const t = this.now;
    const out = this.flat(0.03);
    if (surface === "water") {
      this.noise(t, 0.25).connect(this.filt("lowpass", 900)).connect(this.env(t, 0.02, 0.18 * vol, 0.22)).connect(out);
      return;
    }
    const f = surface === "gravel" ? 2600 : 1500;
    for (let i = 0; i < (surface === "gravel" ? 3 : 2); i++) {
      const st = t + i * 0.025;
      this.noise(st, 0.07).connect(this.filt("bandpass", f * rand(0.8, 1.2), 0.9)).connect(this.env(st, 0.005, 0.22 * vol, 0.07)).connect(out);
    }
  }

  click(v = 1) {
    if (!this.ok) return;
    const t = this.now;
    this.osc("square", 1700, t, 0.02).connect(this.env(t, 0.001, 0.06 * v, 0.02)).connect(this.flat(0));
  }

  beep() {
    if (!this.ok) return;
    const t = this.now;
    for (const off of [0, 0.18]) this.osc("sine", 1450, t + off, 0.1).connect(this.env(t + off, 0.005, 0.07, 0.09)).connect(this.flat(0));
  }

  hurt() {
    if (!this.ok) return;
    const t = this.now;
    const o = this.osc("sine", 150, t, 0.3);
    o.frequency.exponentialRampToValueAtTime(70, t + 0.25);
    o.connect(this.env(t, 0.005, 0.5, 0.25)).connect(this.flat(0));
    this.noise(t, 0.15).connect(this.filt("lowpass", 600)).connect(this.env(t, 0.005, 0.4, 0.15)).connect(this.flat(0));
  }

  gunshot() {
    if (!this.ok) return;
    const t = this.now;
    const out = this.flat(0.9);
    const n = this.noise(t, 0.8);
    const lp = this.filt("lowpass", 9000);
    lp.frequency.setValueAtTime(9000, t);
    lp.frequency.exponentialRampToValueAtTime(500, t + 0.5);
    n.connect(lp).connect(this.env(t, 0.001, 0.7, 0.6)).connect(out);
    const o = this.osc("sine", 90, t, 0.5);
    o.frequency.exponentialRampToValueAtTime(35, t + 0.4);
    o.connect(this.env(t, 0.001, 0.6, 0.45)).connect(out);
    // Echo vom Waldrand
    for (const [d, v] of [[0.7, 0.18], [1.5, 0.08]]) {
      this.noise(t + d, 0.5).connect(this.filt("lowpass", 900)).connect(this.env(t + d, 0.02, v, 0.5)).connect(this.flat(0.6));
    }
  }

  reload() {
    if (!this.ok) return;
    const t = this.now;
    for (const off of [0.05, 0.45, 1.3, 1.75]) {
      this.noise(t + off, 0.04).connect(this.filt("bandpass", 3200, 2)).connect(this.env(t + off, 0.001, 0.25, 0.05)).connect(this.flat(0));
      this.osc("square", 900, t + off, 0.02).connect(this.env(t + off, 0.001, 0.05, 0.02)).connect(this.flat(0));
    }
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
