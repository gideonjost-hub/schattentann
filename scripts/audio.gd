extends Node
## Ton (Autoload "Sfx"): alles synthetisch beim Start erzeugt (wie audio.js), abgespielt über Godot-Audio.
## Busse: Master / Amb (Wind, Grillen, Feuer) / Sfx (Welt + eigene Geräusche, mit Hall).

const RATE := 22050
var streams := {} # Name -> AudioStreamWAV (oder Array für Varianten)
var loops := {} # Name -> AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var _seed := 1

func _ready() -> void:
	rng.seed = 99
	_setup_buses()
	var t0 := Time.get_ticks_msec()
	_make_all()
	print("Ton erzeugt: %d ms" % (Time.get_ticks_msec() - t0))
	set_volumes()

func _setup_buses() -> void:
	for bn in ["Amb", "Sfx"]:
		if AudioServer.get_bus_index(bn) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bn)
			AudioServer.set_bus_send(i, "Master")
	var sfx := AudioServer.get_bus_index("Sfx")
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.75
	rv.damping = 0.6
	rv.wet = 0.18
	rv.dry = 1.0
	rv.spread = 0.8
	AudioServer.add_bus_effect(sfx, rv)
	var lim := AudioEffectHardLimiter.new()
	AudioServer.add_bus_effect(0, lim)

func set_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, G.settings["vol_master"])))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Amb"), linear_to_db(maxf(0.0001, G.settings["vol_amb"])))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Sfx"), linear_to_db(maxf(0.0001, G.settings["vol_sfx"])))

# ---------------- Synthese-Bausteine ----------------
func _wav(data: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	var peak := 0.0001
	for v in data:
		peak = maxf(peak, absf(v))
	var g := 0.9 / peak if peak > 0.9 else 1.0
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i] * g, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = data.size()
	return w

func _buf(sec: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(sec * RATE))
	return a

## Rauschen, tiefpassgefiltert (cut 0..1), optional hochpass
func _noise(sec: float, lp: float, hp := 0.0) -> PackedFloat32Array:
	var a := _buf(sec)
	var y := 0.0
	var yh := 0.0
	var prev := 0.0
	for i in a.size():
		var x := rng.randf_range(-1.0, 1.0)
		y += (x - y) * lp
		var o := y
		if hp > 0.0:
			yh = hp * (yh + y - prev)
			prev = y
			o = yh
		a[i] = o
	return a

## nahtlose Schleife: Ende in den Anfang überblenden
func _seam(a: PackedFloat32Array, fade_s := 0.4) -> PackedFloat32Array:
	var n := int(fade_s * RATE)
	var out := a.slice(0, a.size() - n)
	for i in n:
		var k := float(i) / n
		out[i] = out[i] * k + a[a.size() - n + i] * (1.0 - k)
	return out

func _env(a: PackedFloat32Array, att: float, dec: float) -> PackedFloat32Array:
	var n := a.size()
	for i in n:
		var t := float(i) / RATE
		var e := minf(1.0, t / maxf(att, 0.0001)) * exp(-maxf(0.0, t - att) / maxf(dec, 0.0001))
		a[i] *= e
	return a

func _make_all() -> void:
	# --- Schleifen ---
	var wind := _noise(8.0, 0.02)
	for i in wind.size():
		var t := float(i) / RATE
		wind[i] *= 0.6 + 0.4 * sin(t * 0.7) * sin(t * 0.23 + 1.0)
	streams["wind"] = _wav(_seam(wind, 1.0), true)
	var fire := _noise(5.0, 0.05)
	for i in fire.size():
		fire[i] *= 0.35
	for k in 120: # Knacken
		var p := rng.randi_range(0, fire.size() - 800)
		var amp := rng.randf_range(0.3, 1.0)
		for j in rng.randi_range(80, 600):
			fire[p + j] += rng.randf_range(-1, 1) * amp * exp(-j / 90.0)
	streams["fire"] = _wav(_seam(fire, 0.3), true)
	var crick := _buf(4.0)
	var c := 0.0
	while c < 3.6:
		var f := rng.randf_range(4200, 4700)
		for j in int(0.045 * RATE):
			var t := float(j) / RATE
			var idx := int(c * RATE) + j
			if idx < crick.size():
				crick[idx] += sin(t * f * TAU) * sin(t / 0.045 * PI) * (0.5 + 0.5 * sin(t * 200.0 * TAU))
		c += rng.randf_range(0.08, 0.35) if rng.randf() < 0.7 else rng.randf_range(0.5, 0.9)
	streams["crickets"] = _wav(crick, true)
	# --- Schritte (je 4 Varianten) ---
	for surf in ["grass", "leaves", "gravel", "wood", "water"]:
		var vs := []
		for v in 4:
			vs.append(_wav(_step(surf)))
		streams["step_" + surf] = vs
	# --- Einzelgeräusche ---
	streams["click"] = _wav(_env(_noise(0.04, 0.9), 0.001, 0.008))
	streams["hurt"] = _wav(_thud(0.5, 70.0, 0.25))
	var vs := []
	for v in 3:
		vs.append(_wav(_growl(1.6)))
	streams["growl"] = vs
	vs = []
	for v in 2:
		vs.append(_wav(_howl(3.4)))
	streams["howl"] = vs
	streams["knock"] = _wav(_knock())
	vs = []
	for v in 4:
		vs.append(_wav(_snap()))
	streams["snap"] = vs
	streams["breath"] = _wav(_breath())
	streams["thump"] = _wav(_thud(0.45, 48.0, 0.12))
	streams["roar"] = _wav(_roar(2.2))
	streams["sting"] = _wav(_sting(2.4))
	streams["swipe"] = _wav(_env(_noise(0.35, 0.3, 0.9), 0.08, 0.1))
	streams["crash"] = _wav(_env(_noise(0.9, 0.25), 0.005, 0.25))
	streams["gunshot"] = _wav(_gunshot())
	streams["clack"] = _wav(_env(_noise(0.12, 0.7), 0.001, 0.03))
	streams["shutter"] = _wav(_shutter())
	streams["beep"] = _wav(_tone(0.18, 1650.0, 0.35))
	streams["squelch"] = _wav(_env(_noise(0.35, 0.45), 0.005, 0.12))
	streams["voice"] = _wav(_voice(1.6))
	streams["trap"] = _wav(_trap())
	streams["place"] = _wav(_thud(0.25, 90.0, 0.06))
	streams["flare"] = _wav(_env(_noise(1.2, 0.8, 0.5), 0.02, 0.6))

func _step(surf: String) -> PackedFloat32Array:
	match surf:
		"grass":
			return _env(_noise(0.18, 0.25, 0.7), 0.01, 0.05)
		"leaves":
			var a := _noise(0.25, 0.6, 0.6)
			for i in a.size():
				if rng.randf() < 0.01:
					a[i] *= 3.0
			return _env(a, 0.01, 0.07)
		"gravel":
			var a := _buf(0.22)
			for i in a.size():
				a[i] = rng.randf_range(-1, 1) * (1.0 if rng.randf() < 0.08 else 0.15)
			return _env(a, 0.005, 0.06)
		"wood":
			return _thud(0.2, 110.0, 0.05)
		_:
			var a := _noise(0.4, 0.35, 0.5)
			return _env(a, 0.03, 0.12)

func _thud(sec: float, f: float, dec: float) -> PackedFloat32Array:
	var a := _buf(sec)
	var ph := 0.0
	for i in a.size():
		var t := float(i) / RATE
		ph += (f * (1.0 + 0.6 * exp(-t * 30.0))) / RATE
		a[i] = sin(ph * TAU) * exp(-t / dec) + rng.randf_range(-1, 1) * 0.15 * exp(-t / 0.02)
	return a

func _growl(sec: float) -> PackedFloat32Array:
	var a := _buf(sec)
	var ph := 0.0
	var y := 0.0
	var f0 := rng.randf_range(55, 75)
	for i in a.size():
		var t := float(i) / RATE
		var f := f0 * (1.0 + 0.15 * sin(t * 3.0) + 0.05 * sin(t * 17.0))
		ph += f / RATE
		var saw := fmod(ph, 1.0) * 2.0 - 1.0
		var rasp := rng.randf_range(-1, 1) * (0.5 + 0.5 * sin(ph * TAU))
		y += (saw * 0.6 + rasp * 0.5 - y) * 0.12
		a[i] = y * sin(PI * minf(1.0, t / sec)) * (0.7 + 0.3 * sin(t * 9.0))
	return a

func _howl(sec: float) -> PackedFloat32Array:
	var a := _buf(sec)
	var ph := 0.0
	var base := rng.randf_range(260, 320)
	for i in a.size():
		var t := float(i) / RATE
		var k := t / sec
		var f := base * (1.0 + 0.7 * sin(minf(1.0, k * 1.6) * PI * 0.5) - 0.35 * smoothstep(0.6, 1.0, k)) * (1.0 + 0.012 * sin(t * 33.0))
		ph += f / RATE
		var v := sin(ph * TAU) + 0.35 * sin(ph * TAU * 2.0) + 0.15 * sin(ph * TAU * 3.01)
		var e := smoothstep(0.0, 0.15, k) * (1.0 - smoothstep(0.75, 1.0, k))
		a[i] = v * e * 0.5
	# Echo des Waldes
	var d := int(0.23 * RATE)
	for i in range(d, a.size()):
		a[i] += a[i - d] * 0.35
	return a

func _knock() -> PackedFloat32Array:
	var a := _buf(0.35)
	for i in a.size():
		var t := float(i) / RATE
		a[i] = sin(t * 190.0 * TAU) * exp(-t / 0.05) * 0.8 + sin(t * 520.0 * TAU) * exp(-t / 0.015) * 0.4 + rng.randf_range(-1, 1) * exp(-t / 0.006) * 0.5
	return a

func _snap() -> PackedFloat32Array:
	var a := _buf(0.3)
	var n := rng.randi_range(2, 5)
	for k in n:
		var p := int(rng.randf_range(0.0, 0.12) * RATE)
		var amp := rng.randf_range(0.4, 1.0)
		for j in int(0.03 * RATE):
			if p + j < a.size():
				a[p + j] += rng.randf_range(-1, 1) * amp * exp(-j / 60.0)
	return a

func _breath() -> PackedFloat32Array:
	var a := _noise(2.2, 0.08)
	for i in a.size():
		var t := float(i) / RATE
		a[i] *= pow(maxf(0.0, sin(t * PI / 1.1)), 2.0) * 1.4
	return a

func _roar(sec: float) -> PackedFloat32Array:
	var a := _buf(sec)
	var ph := 0.0
	var y := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var k := t / sec
		var f := 95.0 + 60.0 * sin(k * PI)
		ph += f / RATE
		var saw := fmod(ph, 1.0) * 2.0 - 1.0
		var v := saw * 0.7 + rng.randf_range(-1, 1) * 0.6
		y += (v - y) * 0.25
		a[i] = clampf(y * 2.2, -1.0, 1.0) * smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.7, 1.0, k))
	return a

func _sting(sec: float) -> PackedFloat32Array:
	var a := _buf(sec)
	var fs := [110.0, 116.5, 164.8, 233.1, 311.0]
	for i in a.size():
		var t := float(i) / RATE
		var v := 0.0
		for f in fs:
			v += sin(t * f * TAU + sin(t * 5.0) * 0.5)
		a[i] = v * 0.2 * smoothstep(0.0, 0.05, t) * exp(-t / 0.9)
	return a

# ---------------- Abspielen ----------------
func _stream(sname: String) -> AudioStream:
	var s = streams.get(sname)
	if s is Array:
		return s[rng.randi() % s.size()]
	return s

func play2d(name: String, db := 0.0, pitch := 1.0, bus := "Sfx") -> void:
	var s := _stream(name)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = bus
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func play3d(name: String, pos: Vector3, db := 0.0, pitch := 1.0, max_d := 300.0, unit := 6.0) -> void:
	var s := _stream(name)
	if s == null or not G.main:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = "Sfx"
	p.max_distance = max_d
	p.unit_size = unit
	p.attenuation_filter_cutoff_hz = 6000.0
	p.attenuation_filter_db = -18.0
	G.main.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)
	if G.hud and G.settings["captions"]:
		G.hud.caption(name, pos)

func loop(name: String, db: float, bus := "Amb") -> AudioStreamPlayer:
	if loops.has(name):
		return loops[name]
	var p := AudioStreamPlayer.new()
	p.stream = streams[name]
	p.volume_db = db
	p.bus = bus
	add_child(p)
	p.play()
	loops[name] = p
	return p

func loop3d(name: String, parent: Node3D, db: float, unit := 4.0, max_d := 60.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[name]
	p.volume_db = db
	p.bus = "Amb"
	p.unit_size = unit
	p.max_distance = max_d
	parent.add_child(p)
	p.play()
	return p

func footstep(surf: String, pos: Vector3, crouch: bool, sprint: bool) -> void:
	var db := -14.0 + (-6.0 if crouch else 0.0) + (3.0 if sprint else 0.0)
	play2d("step_" + surf, db, rng.randf_range(0.9, 1.1))

# --- Kreatur / Welt (Namen wie in audio.js) ---
func growl(pos: Vector3) -> void: play3d("growl", pos + Vector3.UP * 2.0, 0.0, rng.randf_range(0.85, 1.05), 160.0, 8.0)
func howl(pos: Vector3, pitch := 1.0) -> void: play3d("howl", pos + Vector3.UP * 2.5, 2.0, pitch, 900.0, 40.0)
func snap(pos: Vector3, vol := 1.0) -> void: play3d("snap", pos, linear_to_db(vol) - 4.0, rng.randf_range(0.8, 1.2), 120.0, 6.0)
func breath(pos: Vector3) -> void: play3d("breath", pos + Vector3.UP * 2.4, -2.0, rng.randf_range(0.8, 0.95), 40.0, 3.0)
func thump(pos: Vector3, vol := 1.0) -> void: play3d("thump", pos, linear_to_db(vol) - 4.0, rng.randf_range(0.85, 1.1), 90.0, 5.0)
func roar(pos: Vector3) -> void: play3d("roar", pos + Vector3.UP * 2.5, 4.0, rng.randf_range(0.9, 1.05), 600.0, 25.0)
func sting() -> void: play2d("sting", -8.0)
func swipe(pos: Vector3) -> void: play3d("swipe", pos + Vector3.UP * 1.8, 0.0, 1.0, 40.0, 4.0)
func crash(pos: Vector3) -> void: play3d("crash", pos, 0.0, rng.randf_range(0.8, 1.1), 200.0, 10.0)

## Klopfen: n Schläge im Abstand
func knock(pos: Vector3, n := 3, vol := 1.0) -> void:
	for i in n:
		get_tree().create_timer(i * rng.randf_range(0.45, 0.7)).timeout.connect(func(): play3d("knock", pos, linear_to_db(vol), rng.randf_range(0.95, 1.05), 700.0, 30.0))

## Umgebung je Tageszeit: Wind immer, Grillen nachts
func update_ambience(night: float, in_cabin: bool) -> void:
	var w := loop("wind", -14.0)
	w.volume_db = lerpf(-12.0, -16.0, night) + (-8.0 if in_cabin else 0.0)
	var c := loop("crickets", -60.0)
	c.volume_db = lerpf(-60.0, -24.0, smoothstep(0.3, 0.8, night))

# ---------------- Ausrüstung (M2) ----------------
func _gunshot() -> PackedFloat32Array:
	var a := _buf(2.6)
	var ph := 0.0
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		ph += (55.0 + 90.0 * exp(-t * 18.0)) / RATE
		var crack := rng.randf_range(-1, 1) * exp(-t / 0.012)
		var boom := sin(ph * TAU) * exp(-t / 0.18)
		lp += (rng.randf_range(-1, 1) - lp) * 0.04
		var tail := lp * 2.5 * exp(-t / 0.9) * smoothstep(0.0, 0.05, t)
		a[i] = clampf(crack * 1.2 + boom * 0.9 + tail * 0.5, -1.0, 1.0)
	# Wald-Echos
	for e in [[0.32, 0.3], [0.61, 0.2], [1.05, 0.12]]:
		var d := int(e[0] * RATE)
		for i in range(a.size() - 1, d, -1):
			a[i] += a[i - d] * e[1]
	return a

func _shutter() -> PackedFloat32Array:
	var a := _buf(0.18)
	for k in [0.0, 0.09]:
		var p := int(k * RATE)
		for j in int(0.02 * RATE):
			if p + j < a.size():
				a[p + j] += rng.randf_range(-1, 1) * exp(-j / 40.0) * 0.8
	return a

func _tone(sec: float, f: float, vol: float) -> PackedFloat32Array:
	var a := _buf(sec)
	for i in a.size():
		var t := float(i) / RATE
		a[i] = sin(t * f * TAU) * vol * smoothstep(0.0, 0.01, t) * (1.0 - smoothstep(sec - 0.03, sec, t))
	return a

## Funkstimme: gefilterte Formant-Silben, keine echten Wörter
func _voice(sec: float) -> PackedFloat32Array:
	var a := _buf(sec)
	var ph := 0.0
	var y := 0.0
	var syl := 0.0
	var f0 := 120.0
	for i in a.size():
		var t := float(i) / RATE
		syl += 1.0 / RATE
		if syl > 0.16:
			syl = 0.0
			f0 = rng.randf_range(105, 150)
		ph += f0 / RATE
		var src := (fmod(ph, 1.0) * 2.0 - 1.0) + rng.randf_range(-1, 1) * 0.25
		y += (src - y) * 0.3
		var env := sin(PI * syl / 0.16)
		a[i] = clampf(y * env * 1.6, -0.8, 0.8) * 0.5 + rng.randf_range(-1, 1) * 0.04
	return a

func _trap() -> PackedFloat32Array:
	var a := _buf(0.6)
	for i in a.size():
		var t := float(i) / RATE
		a[i] = (sin(t * 1240.0 * TAU) * 0.4 + sin(t * 1870.0 * TAU) * 0.3) * exp(-t / 0.12) + rng.randf_range(-1, 1) * exp(-t / 0.01)
	return a

func gunshot(pos: Vector3) -> void: play3d("gunshot", pos, 2.0, rng.randf_range(0.95, 1.05), 1200.0, 40.0)
func clack() -> void: play2d("clack", -6.0, rng.randf_range(0.9, 1.1))
func shutter() -> void: play2d("shutter", -6.0)
func beep() -> void: play2d("beep", -14.0)
func squelch() -> void: play2d("squelch", -12.0)
func radio_voice(sec: float) -> void:
	for i in int(ceil(sec / 1.6)):
		get_tree().create_timer(0.3 + i * 1.6).timeout.connect(func(): play2d("voice", -10.0, rng.randf_range(0.95, 1.05)))
func trap_snap(pos: Vector3) -> void: play3d("trap", pos, 0.0, 1.0, 300.0, 12.0)
func place_snd() -> void: play2d("place", -8.0)
func flare(pos: Vector3) -> void: play3d("flare", pos, -6.0, 1.0, 60.0, 5.0)
