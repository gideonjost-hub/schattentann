extends Node
## Ton (Autoload "Sfx"): Aufnahmen (siehe unten) oder synthetisch beim Start erzeugt (wie audio.js), abgespielt über Godot-Audio.
## Busse: Master / Amb (Wind, Grillen, Feuer) / Sfx (Welt + eigene Geräusche, mit Hall) / Steps (eigene Schritte, fast trocken;
## Lautstärke wie Sfx).

const RATE := 22050
## Aufnahmen (CC0, Quellen in assets/QUELLEN.md) ersetzen die synthetischen Töne gleichen Namens:
## assets/sounds/<name>.wav (Schleifen) bzw. <name>_<n>.wav (Varianten), Schritte in assets/sounds/steps/.
## Fehlt eine Datei, bleibt der synthetische Ton.
const SND := "res://assets/sounds/"
const REC_LOOPS := ["wind", "wind_storm", "rain", "crickets", "birds_amb", "fire", "lake", "engine", "generator", "rain_roof", "pant"]
const REC_SHOTS := ["caw", "snap", "knock", "gunshot", "owl", "wings", "thunder", "wolf_howl", "wolves", "crash", "bolt", "squelch",
	"scream", "deer_bark", "grunt", "squeal", "wood_bang", "whoosh", "impact", "reload", "clack", "dry", "shutter", "flare", "trap",
	"place", "heart", "hurt", "click", "gen_start", "gen_stop", "door_open", "door_close", "door_bolt", "tire", "hooves",
	"bullet_hit", "bodyfall", "whine", "bite", "wolf_growl", "growl", "howl", "roar", "breath", "pain", "eat", "death"]
var streams := {} # Name -> AudioStreamWAV (oder Array für Varianten)
var rec := {} # Name -> true, wenn eine Aufnahme den Ton liefert
## Pegel je Ton in dB (Ton-Mischpult, scripts/mixer.gd): wirkt zusätzlich zu den Lautstärken im Code auf jedes Abspielen.
## Gespeichert in LEVELS_FILE (Abschnitt "pegel", Name = dB); fehlende Namen = 0 dB.
const LEVELS_FILE := "res://assets/sounds/pegel.cfg"
var levels := {}
var _loops3d := {} # Name -> [[AudioStreamPlayer3D, Grund-dB], ...] (damit Regler sofort wirken)
var _preview: AudioStreamPlayer

func trim(sname: String) -> float:
	return float(levels.get(sname, 0.0))

func load_levels() -> void:
	levels.clear()
	var cf := ConfigFile.new()
	if cf.load(LEVELS_FILE) == OK and cf.has_section("pegel"):
		for k in cf.get_section_keys("pegel"):
			levels[k] = float(cf.get_value("pegel", k, 0.0))

## Pegel ändern (wirkt sofort; Schleifen der Umgebung setzt update_ambience jedes Bild neu)
func set_level(sname: String, db: float) -> void:
	var old := trim(sname)
	if absf(db) < 0.01:
		levels.erase(sname)
	else:
		levels[sname] = db
	for e in _loops3d.get(sname, []):
		if is_instance_valid(e[0]):
			e[0].volume_db = float(e[1]) + db
	if loops.has(sname) and is_instance_valid(loops[sname]):
		loops[sname].volume_db += db - old
	if is_instance_valid(_preview) and _preview.has_meta("sname") and _preview.get_meta("sname") == sname:
		_preview.volume_db = float(_preview.get_meta("base")) + db

## Pegel in die Projektdatei schreiben (nur beim Spielen aus dem Projekt, nicht im exportierten Spiel)
func save_levels() -> Error:
	var cf := ConfigFile.new()
	var keys := levels.keys()
	keys.sort()
	for k in keys:
		cf.set_value("pegel", k, snappedf(float(levels[k]), 0.5))
	return cf.save(LEVELS_FILE)

## Probehören im Mischpult: ungefähr mit der Lautstärke aus dem Spiel (aus der Nähe), Schleifen höchstens 8 s
func preview(sname: String, base_db: float) -> void:
	stop_preview()
	var s := _stream(sname)
	if s == null:
		return
	_preview = AudioStreamPlayer.new()
	_preview.stream = s
	_preview.set_meta("sname", sname)
	_preview.set_meta("base", base_db)
	_preview.volume_db = base_db + trim(sname)
	_preview.bus = "Steps" if sname.begins_with("step_") else ("Amb" if sname in REC_LOOPS else "Sfx")
	add_child(_preview)
	_preview.play()
	var p := _preview
	p.finished.connect(p.queue_free)
	get_tree().create_timer(8.0).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free())

func stop_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null
var loops := {} # Name -> AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var _seed := 1

func _ready() -> void:
	rng.seed = 99
	_setup_buses()
	load_levels()
	var t0 := Time.get_ticks_msec()
	_make_all()
	print("Ton erzeugt: %d ms" % (Time.get_ticks_msec() - t0))
	set_volumes()

func _setup_buses() -> void:
	# Amb: Umgebung · Sfx: eigene Geräusche (Hall) · World: Geräusche draußen in der Welt (Hall, im Bauwagen gedämpft)
	# Steps: eigene Schritte (trocken) · Ui: Menüklicks (trocken)
	for bn in ["Amb", "Sfx", "World", "Steps", "Ui"]:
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
	var world := AudioServer.get_bus_index("World")
	AudioServer.add_bus_effect(world, rv.duplicate())
	_muffle = AudioEffectLowPassFilter.new()
	_muffle.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(world, _muffle)
	AudioServer.set_bus_effect_enabled(world, 1, false)
	# eigene Schritte: fast trocken (im Freien hallt nichts; der große Hall oben ist für ferne Geräusche)
	var st := AudioEffectReverb.new()
	st.room_size = 0.2
	st.damping = 0.85
	st.wet = 0.04
	st.dry = 1.0
	st.spread = 0.5
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Steps"), st)
	var lim := AudioEffectHardLimiter.new()
	AudioServer.add_bus_effect(0, lim)

func set_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, G.settings["vol_master"])))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Amb"), linear_to_db(maxf(0.0001, G.settings["vol_amb"])))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Sfx"), linear_to_db(maxf(0.0001, G.settings["vol_sfx"])))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Steps"), linear_to_db(maxf(0.0001, G.settings["vol_sfx"])))
	for bn in ["World", "Ui"]:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bn), linear_to_db(maxf(0.0001, G.settings["vol_sfx"])))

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

## Gibt es eine Aufnahme? Dann den synthetischen Ton gar nicht erst bauen (_load_recordings ersetzt ihn ohnehin; spart Startzeit).
func _recorded(n: String) -> bool:
	return ResourceLoader.exists(SND + n + ".wav") or ResourceLoader.exists(SND + n + "_1.wav")

func _make_all() -> void:
	# --- Schleifen ---
	if not _recorded("wind"):
		var wind := _noise(8.0, 0.02)
		for i in wind.size():
			var t := float(i) / RATE
			wind[i] *= 0.6 + 0.4 * sin(t * 0.7) * sin(t * 0.23 + 1.0)
		streams["wind"] = _wav(_seam(wind, 1.0), true)
	if not _recorded("fire"):
		var fire := _noise(5.0, 0.05)
		for i in fire.size():
			fire[i] *= 0.35
		for k in 120: # Knacken
			var p := rng.randi_range(0, fire.size() - 800)
			var amp := rng.randf_range(0.3, 1.0)
			for j in rng.randi_range(80, 600):
				fire[p + j] += rng.randf_range(-1, 1) * amp * exp(-j / 90.0)
		streams["fire"] = _wav(_seam(fire, 0.3), true)
	if not _recorded("crickets"):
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
	# --- Schritte: Aufnahmen (CC0, assets/sounds/steps/<boden>_<n>.wav, siehe QUELLEN.md), sonst 4 synthetische Varianten ---
	for surf in ["grass", "leaves", "gravel", "wood", "water"]:
		var vs := []
		for n in range(1, 13):
			var path := "res://assets/sounds/steps/%s_%d.wav" % [surf, n]
			if ResourceLoader.exists(path):
				vs.append(load(path))
		if vs.is_empty():
			for v in 4:
				vs.append(_wav(_step(surf)))
		else:
			rec["step_" + surf] = true
		streams["step_" + surf] = vs
	# --- Einzelgeräusche ---
	if not _recorded("click"): streams["click"] = _wav(_env(_noise(0.04, 0.9), 0.001, 0.008))
	if not _recorded("hurt"): streams["hurt"] = _wav(_thud(0.5, 70.0, 0.25))
	var vs := []
	if not _recorded("growl"):
		for v in 3:
			vs.append(_wav(_growl(1.6)))
		streams["growl"] = vs
	if not _recorded("howl"):
		vs = []
		for v in 2:
			vs.append(_wav(_howl(3.4)))
		streams["howl"] = vs
	if not _recorded("knock"): streams["knock"] = _wav(_knock())
	if not _recorded("snap"):
		vs = []
		for v in 4:
			vs.append(_wav(_snap()))
		streams["snap"] = vs
	if not _recorded("breath"): streams["breath"] = _wav(_breath())
	streams["thump"] = _wav(_thud(0.45, 48.0, 0.12))
	if not _recorded("roar"): streams["roar"] = _wav(_roar(2.2))
	streams["sting"] = _wav(_sting(2.4))
	if not _recorded("whoosh"): streams["swipe"] = _wav(_env(_noise(0.35, 0.3, 0.9), 0.08, 0.1)) # sonst die Wurf-Aufnahme (_load_recordings)
	if not _recorded("crash"): streams["crash"] = _wav(_env(_noise(0.9, 0.25), 0.005, 0.25))
	if not _recorded("gunshot"): streams["gunshot"] = _wav(_gunshot())
	if not _recorded("clack"): streams["clack"] = _wav(_env(_noise(0.12, 0.7), 0.001, 0.03))
	if not _recorded("shutter"): streams["shutter"] = _wav(_shutter())
	streams["beep"] = _wav(_tone(0.18, 1650.0, 0.35))
	if not _recorded("squelch"): streams["squelch"] = _wav(_env(_noise(0.35, 0.45), 0.005, 0.12))
	streams["voice"] = _wav(_voice(1.6))
	if not _recorded("trap"): streams["trap"] = _wav(_trap())
	if not _recorded("tins"): streams["tins"] = _wav(_tins())
	if not _recorded("place"): streams["place"] = _wav(_thud(0.25, 90.0, 0.06))
	if not _recorded("flare"): streams["flare"] = _wav(_env(_noise(1.2, 0.8, 0.5), 0.02, 0.6))
	_make_more()
	_load_recordings()

func _load_recordings() -> void:
	for n in REC_LOOPS:
		var path: String = SND + n + ".wav"
		if ResourceLoader.exists(path):
			var s := load(path) as AudioStreamWAV
			if not s:
				push_warning("Ton nicht importiert: " + path + " (Godot --headless --import)")
				continue
			if s.loop_mode == AudioStreamWAV.LOOP_DISABLED: # Import setzt die Schleife (edit/loop_mode), sonst hier
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_begin = 0
				s.loop_end = int(round(s.get_length() * s.mix_rate))
			streams[n] = s
			rec[n] = true
	for n in REC_SHOTS:
		var vs := []
		var paths: Array[String] = [SND + n + ".wav"]
		for i in range(1, 13):
			paths.append(SND + "%s_%d.wav" % [n, i])
		for path in paths:
			if ResourceLoader.exists(path):
				var s := load(path) as AudioStream
				if s: # nicht importiert (neuer Ton, Editor noch nicht geöffnet): auslassen statt stumm abspielen
					vs.append(s)
				else:
					push_warning("Ton nicht importiert: " + path + " (Godot --headless --import)")
		if not vs.is_empty():
			streams[n] = vs[0] if vs.size() == 1 else vs
			rec[n] = true
	if rec.has("whoosh"): # Wurf des Biests: dieselben Luftzüge, tiefer abgespielt (swipe), eigener Pegel und Untertitel
		streams["swipe"] = streams["whoosh"]
		rec["swipe"] = true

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
	p.volume_db = db + trim(name)
	p.pitch_scale = pitch
	p.bus = bus
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	if name == "thunder" and G.hud and G.player and G.settings["captions"]: # ohne Richtung
		G.hud.caption(name, G.player.global_position, true)

func play3d(name: String, pos: Vector3, db := 0.0, pitch := 1.0, max_d := 300.0, unit := 6.0) -> void:
	var s := _stream(name)
	if s == null or not G.main:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = db + trim(name)
	p.pitch_scale = pitch
	# Welt-Geräusche hallen und klingen im Bauwagen gedämpft; was im Wagen selbst passiert, bleibt klar
	p.bus = "Sfx" if (G.camp and G.camp.cabin and G.camp.cabin.in_cabin(pos)) else "World"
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
	p.volume_db = db + trim(name)
	p.bus = bus
	add_child(p)
	p.play()
	loops[name] = p
	return p

func loop3d(name: String, parent: Node3D, db: float, unit := 4.0, max_d := 60.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[name]
	p.volume_db = db + trim(name)
	p.bus = "Amb"
	p.unit_size = unit
	p.max_distance = max_d
	parent.add_child(p)
	p.play()
	if not _loops3d.has(name):
		_loops3d[name] = []
	_loops3d[name].append([p, db])
	return p

func footstep(surf: String, pos: Vector3, crouch: bool, sprint: bool) -> void:
	var db := -14.0 + (-6.0 if crouch else 0.0) + (3.0 if sprint else 0.0)
	play2d("step_" + surf, db, rng.randf_range(0.9, 1.1), "Steps")

# --- Kreatur / Welt (Namen wie in audio.js) ---
func growl(pos: Vector3) -> void: play3d("growl", pos + Vector3.UP * 2.0, 0.0, rng.randf_range(0.85, 1.05), 160.0, 8.0)
func howl(pos: Vector3, pitch := 1.0) -> void: play3d("howl", pos + Vector3.UP * 2.5, 2.0, pitch, 900.0, 40.0)
func snap(pos: Vector3, vol := 1.0) -> void: play3d("snap", pos, linear_to_db(vol) - 4.0, rng.randf_range(0.8, 1.2), 120.0, 6.0)
func breath(pos: Vector3) -> void: play3d("breath", pos + Vector3.UP * 2.4, -2.0, rng.randf_range(0.92, 1.02) if rec.has("breath") else rng.randf_range(0.8, 0.95), 40.0, 3.0)
func thump(pos: Vector3, vol := 1.0) -> void: play3d("thump", pos, linear_to_db(vol) - 4.0, rng.randf_range(0.85, 1.1), 90.0, 5.0)
func roar(pos: Vector3) -> void: play3d("roar", pos + Vector3.UP * 2.5, 4.0, rng.randf_range(0.9, 1.05), 600.0, 25.0)
func sting() -> void: play2d("sting", -8.0)
func swipe(pos: Vector3) -> void: play3d("swipe", pos + Vector3.UP * 1.8, 0.0, rng.randf_range(0.72, 0.82) if rec.has("swipe") else 1.0, 40.0, 4.0)
func crash(pos: Vector3) -> void: play3d("crash", pos, 0.0, rng.randf_range(0.8, 1.1), 200.0, 10.0)

## Klopfen: n Schläge im Abstand
func knock(pos: Vector3, n := 3, vol := 1.0) -> void:
	for i in n:
		get_tree().create_timer(i * rng.randf_range(0.45, 0.7)).timeout.connect(func(): play3d("knock", pos, linear_to_db(vol), rng.randf_range(0.95, 1.05), 700.0, 30.0))

## Umgebung je Tageszeit und Wetter: Wind immer, Sturm bei Regen/Gewitter, Vögel am Tag, Grillen nachts, See in Ufernähe
## (die letzten drei und der Sturm nur mit Aufnahmen; synthetisch gibt es einzelne Vogelrufe in _process)
## Tiefpass auf dem World-Bus: im Bauwagen dumpf (Wände), draußen aus; gleitet über ~0,3 s
var _muffle: AudioEffectLowPassFilter
var _muffle_k := 0.0
func _update_muffle(in_cabin: bool) -> void:
	if _muffle == null:
		return
	_muffle_k = move_toward(_muffle_k, 1.0 if in_cabin else 0.0, get_process_delta_time() * 3.0)
	var wi := AudioServer.get_bus_index("World")
	AudioServer.set_bus_effect_enabled(wi, 1, _muffle_k > 0.01)
	_muffle.cutoff_hz = lerpf(20000.0, 900.0, sqrt(_muffle_k))

func update_ambience(night: float, in_cabin: bool) -> void:
	_update_muffle(in_cabin)
	var inside := -8.0 if in_cabin else 0.0
	var hush := -30.0 if _hush_t > 0.0 else 0.0
	var storm := 0.0
	var wet := 0.0
	if G.weather:
		storm = clampf((float(G.weather.k["dark"]) - 0.2) / 0.3, 0.0, 1.0) # Regen ~0.5, Gewitter 1
		wet = float(G.weather.k["rain"])
	var w := loop("wind", -14.0)
	w.volume_db = lerpf(-12.0, -16.0, night) + inside + trim("wind")
	if rec.has("wind_storm"):
		_fade("wind_storm", storm, -8.0 + inside)
	if rec.has("birds_amb"):
		_fade("birds_amb", (1.0 - smoothstep(0.2, 0.6, night)) * (1.0 - 0.8 * wet), -10.0 + inside + hush)
	if rec.has("lake") and G.player:
		var p: Vector3 = G.player.global_position
		var d := Vector2(p.x - G.LAKE.x, p.z - G.LAKE.y).length()
		_fade("lake", smoothstep(G.LAKE.z * 2.2, G.LAKE.z * 1.1, d), -8.0 + inside)
	var c := loop("crickets", -60.0)
	var cdb := -18.0 if rec.has("crickets") else -24.0
	c.volume_db = lerpf(-60.0, cdb, smoothstep(0.3, 0.8, night) * (1.0 - 0.6 * wet)) + hush + inside * 0.5 + trim("crickets")
	# Spieler außer Atem (player.exhaust): Schnaufen, schneller und lauter je erschöpfter; trocken über den Schritte-Bus
	if rec.has("pant") and G.player:
		var k: float = 0.0 if G.paused or G.over else float(G.player.exhaust)
		var ps := loop("pant", -60.0, "Steps")
		ps.volume_db = linear_to_db(maxf(smoothstep(0.05, 0.7, k), 0.001)) - 9.0 + trim("pant")
		ps.pitch_scale = lerpf(0.86, 1.06, k)

func _fade(sname: String, k: float, db: float) -> void:
	loop(sname, -60.0).volume_db = db + linear_to_db(maxf(k, 0.001)) + trim(sname)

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

## leere Konservendosen an einer Schnur: ein Dutzend blecherne Schläge mit unharmonischen Obertönen, ausklingend
func _tins() -> PackedFloat32Array:
	var a := _buf(1.6)
	var t0 := 0.0
	for hit in 15:
		var f := rng.randf_range(620.0, 1500.0)
		var g := rng.randf_range(0.25, 0.6) * (1.0 - hit / 22.0)
		var at := int(t0 * RATE)
		for i in mini(int(0.16 * RATE), a.size() - at):
			var t := float(i) / RATE
			var e := exp(-t * 38.0) * g
			a[at + i] += (sin(TAU * f * t) + 0.7 * sin(TAU * f * 2.76 * t) + 0.45 * sin(TAU * f * 5.4 * t) + rng.randf_range(-0.6, 0.6) * exp(-t * 300.0)) * e * 0.5
		t0 += rng.randf_range(0.02, 0.13) * (1.0 + hit * 0.06)
		if t0 > 1.4:
			break
	return a

func tins(pos: Vector3, vol := 1.0) -> void: play3d("tins", pos, linear_to_db(vol) + 2.0, rng.randf_range(0.92, 1.1), 260.0, 16.0)

func _trap() -> PackedFloat32Array:
	var a := _buf(0.6)
	for i in a.size():
		var t := float(i) / RATE
		a[i] = (sin(t * 1240.0 * TAU) * 0.4 + sin(t * 1870.0 * TAU) * 0.3) * exp(-t / 0.12) + rng.randf_range(-1, 1) * exp(-t / 0.01)
	return a

func gunshot(pos: Vector3) -> void: play3d("gunshot", pos, 2.0, rng.randf_range(0.95, 1.05), 1200.0, 40.0)
func clack() -> void: play2d("clack", -6.0, rng.randf_range(0.9, 1.1), "Ui")
## Kammerverschluss nach dem Schuss (Aufnahme, sonst ein Klacken)
func bolt() -> void:
	if rec.has("bolt"):
		play2d("bolt", -6.0, rng.randf_range(0.97, 1.03))
	else:
		clack()
func shutter() -> void: play2d("shutter", -6.0)
func beep() -> void: play2d("beep", -14.0)
func squelch() -> void: play2d("squelch", -12.0)
var _voice_gen := 0 # Zähler: übersprungene Funkzeilen lassen ihre restlichen Silben weg
func radio_voice(sec: float) -> void:
	_voice_gen += 1
	var gen := _voice_gen
	for i in int(ceil(sec / 1.6)):
		get_tree().create_timer(0.3 + i * 1.6).timeout.connect(func():
			if gen == _voice_gen:
				play2d("voice", -10.0, rng.randf_range(0.95, 1.05)))

func stop_radio_voice() -> void:
	_voice_gen += 1
func trap_snap(pos: Vector3) -> void: play3d("trap", pos, 0.0, 1.0, 300.0, 12.0)
func place_snd() -> void: play2d("place", -8.0)
func flare(pos: Vector3) -> void: play3d("flare", pos, -6.0, 1.0, 60.0, 5.0)

# ---------------- Tiere, Kreatur, Stimmen (Nachtrag aus audio.js) ----------------
## Tonhöhen-Gleiter mit Obertönen: f(t) als Callable, Hüllkurve weich
func _glide(sec: float, f: Callable, harm := [1.0, 0.4, 0.2], rough := 0.0) -> PackedFloat32Array:
	var a := _buf(sec)
	var ph := 0.0
	for i in a.size():
		var t := float(i) / RATE
		ph += float(f.call(t / sec)) / RATE
		var v := 0.0
		for h in harm.size():
			v += sin(ph * TAU * (h + 1)) * float(harm[h])
		v += rng.randf_range(-1, 1) * rough
		a[i] = v * smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(sec - 0.08, sec, t))
	return a

func _mix(a: PackedFloat32Array, b: PackedFloat32Array, at := 0.0, g := 1.0) -> PackedFloat32Array:
	var o := int(at * RATE)
	if a.size() < o + b.size():
		a.resize(o + b.size())
	for i in b.size():
		a[o + i] += b[i] * g
	return a

func _make_more() -> void:
	# Reh: Schreien (gequält, rau) und Schrecken (kurzes Bellen)
	if not _recorded("scream"): streams["scream"] = _wav(_glide(1.3, func(k): return 900.0 + 500.0 * sin(k * PI) - 300.0 * k, [1.0, 0.6, 0.4, 0.2], 0.35))
	# Eule (zwei weiche Rufe) und Singvögel
	var hoot := _glide(0.45, func(k): return 380.0 - 40.0 * k, [1.0, 0.05])
	var owl := _mix(_mix(hoot.duplicate(), hoot, 0.7, 0.6), hoot, 1.15, 0.8)
	if not _recorded("owl"): streams["owl"] = _wav(owl)
	var bs := []
	for v in 4:
		var b := PackedFloat32Array()
		var t0 := 0.0
		for n in rng.randi_range(3, 7):
			var f0 := rng.randf_range(2800, 4200)
			var df := rng.randf_range(-1400, 1400)
			b = _mix(b, _glide(rng.randf_range(0.05, 0.12), func(k): return f0 + df * k, [1.0]), t0, rng.randf_range(0.5, 1.0))
			t0 += rng.randf_range(0.08, 0.2)
		bs.append(_wav(b))
	streams["bird"] = bs
	# Herzschlag (lub-dub)
	if not _recorded("heart"): streams["heart"] = _wav(_mix(_thud(0.25, 45.0, 0.06), _thud(0.25, 38.0, 0.07), 0.16, 0.7))
	# Gewehr: Nachladen (Schloss auf, Patronen, Schloss zu) und Leerklick
	var rl := PackedFloat32Array()
	for t in [0.0, 0.18, 0.55, 0.85, 1.15, 1.6, 1.75]:
		rl = _mix(rl, _env(_noise(0.08, 0.8, 0.4), 0.001, 0.015), t, rng.randf_range(0.6, 1.0))
	if not _recorded("reload"): streams["reload"] = _wav(rl)
	if not _recorded("dry"): streams["dry"] = _wav(_env(_noise(0.05, 0.95, 0.6), 0.001, 0.004))
	# Kreatur: Schmerz, Fressen, Holzschlag, Wurf, Aufprall
	if not _recorded("pain"): streams["pain"] = _wav(_roar(0.9))
	if not _recorded("eat"):
		var eat := PackedFloat32Array()
		for n in 6:
			eat = _mix(eat, _env(_noise(0.12, 0.3, 0.2), 0.005, 0.04), n * 0.17 + rng.randf() * 0.05, rng.randf_range(0.5, 1.0))
		streams["eat"] = _wav(eat)
	if not _recorded("wood_bang"): streams["wood_bang"] = _wav(_mix(_thud(0.6, 75.0, 0.12), _env(_noise(0.3, 0.6), 0.001, 0.05), 0.0, 0.8))
	if not _recorded("whoosh"): streams["whoosh"] = _wav(_env(_noise(0.5, 0.2, 0.85), 0.15, 0.12))
	if not _recorded("impact"): streams["impact"] = _wav(_mix(_thud(0.4, 60.0, 0.08), _env(_noise(0.4, 0.4), 0.001, 0.08), 0.0, 1.0))
	# Wölfe: Winseln, Beißen
	if not _recorded("bite"): streams["bite"] = _wav(_mix(_env(_noise(0.1, 0.9), 0.001, 0.01), _growl(0.5), 0.02, 0.7))
	# Krähen: Krächzen, Flügelschlag
	if not _recorded("caw"):
		var cs := []
		for v in 3:
			var caw := _glide(0.32, func(k): return 520.0 + 120.0 * sin(k * PI) - 80.0 * k, [1.0, 0.8, 0.6, 0.5, 0.3], 0.9)
			cs.append(_wav(_mix(caw.duplicate(), caw, 0.42, 0.9) if v > 0 else caw))
		streams["caw"] = cs
	var wings := PackedFloat32Array()
	for n in 14:
		wings = _mix(wings, _env(_noise(0.12, 0.25, 0.6), 0.02, 0.04), n * 0.09 + rng.randf() * 0.03, rng.randf_range(0.4, 1.0))
	if not _recorded("wings"): streams["wings"] = _wav(wings)
	# Nachgeahmte Stimme: Silben mit falscher, schwankender Tonhöhe ("Hallo?" / "Hilfe!" / Name)
	for kind in ["hallo", "hilfe", "name"]:
		var syl: Array = {"hallo": [[0.22, 160.0, 175.0], [0.45, 175.0, 230.0]], "hilfe": [[0.25, 210.0, 230.0], [0.35, 230.0, 190.0]],
			"name": [[0.2, 150.0, 160.0], [0.25, 165.0, 150.0], [0.5, 150.0, 110.0]]}[kind]
		var v := PackedFloat32Array()
		var t0 := 0.0
		for s in syl:
			var dur: float = s[0]
			var fa: float = s[1]
			var fb: float = s[2]
			var g := _glide(dur, func(k): return lerpf(fa, fb, k) * (1.0 + 0.04 * sin(k * 60.0)), [0.6, 1.0, 0.7, 0.45, 0.3, 0.2], 0.12)
			v = _mix(v, g, t0)
			t0 += dur + 0.06
		var y := 0.0
		for i in v.size(): # Formant-ähnliches Glätten + leichtes Verzerren
			y += (v[i] - y) * 0.35
			v[i] = clampf(y * 1.8, -0.9, 0.9)
		streams["mimic_" + kind] = _wav(v)
	# Geisterfunk: Rauschen mit Stimmfetzen
	var gh := _noise(3.0, 0.5, 0.3)
	for i in gh.size():
		gh[i] *= 0.35
	gh = _mix(gh, _voice(1.2), 0.6, 0.9)
	gh = _mix(gh, _voice(0.8), 2.0, 0.6)
	streams["ghost"] = _wav(gh)

func scream(pos: Vector3) -> void: play3d("scream", pos, 4.0, rng.randf_range(0.9, 1.1), 900.0, 50.0)
func reload() -> void: play2d("reload", -6.0)
func dry_fire() -> void: play2d("dry", -6.0)
func creature_pain(pos: Vector3) -> void: play3d("pain", pos + Vector3.UP * 2.4, 2.0, rng.randf_range(0.92, 1.06) if rec.has("pain") else rng.randf_range(1.2, 1.45), 400.0, 20.0)
## Todesschrei: Aufnahme (eigener Ton "death"), sonst tiefes Heulen und Knurren hinterher
func death_howl(pos: Vector3) -> void:
	if rec.has("death"):
		play3d("death", pos + Vector3.UP * 2.5, 4.0, 1.0, 600.0, 25.0)
		return
	howl(pos, 0.75)
	get_tree().create_timer(2.6).timeout.connect(func(): growl(pos))
func eat_snd(pos: Vector3) -> void: play3d("eat", pos + Vector3.UP, -2.0, rng.randf_range(0.8, 1.1), 50.0, 3.0)
func wood_bang(pos: Vector3) -> void: play3d("wood_bang", pos + Vector3.UP, 4.0, rng.randf_range(0.85, 1.05), 300.0, 15.0)
func whoosh(pos: Vector3) -> void: play3d("whoosh", pos, 0.0, 1.0, 60.0, 5.0)
func impact(pos: Vector3) -> void: play3d("impact", pos, 0.0, rng.randf_range(0.9, 1.1), 200.0, 10.0)
## Wolfsrudel heult: Aufnahme (Rudel + eine einzelne Stimme daneben), sonst die synthetische Heul-Stimme höher
func wolf_howl(pos: Vector3) -> void:
	if rec.has("wolves"):
		play3d("wolves", pos + Vector3.UP * 2.0, -2.0, rng.randf_range(0.95, 1.05), 900.0, 35.0)
		if rec.has("wolf_howl"):
			get_tree().create_timer(rng.randf_range(0.5, 2.0)).timeout.connect(func(): play3d("wolf_howl", pos + Vector3(rng.randf_range(-15, 15), 2, rng.randf_range(-15, 15)), 0.0, rng.randf_range(0.95, 1.05), 900.0, 35.0))
		return
	howl(pos, 1.5)
	get_tree().create_timer(0.7).timeout.connect(func(): howl(pos + Vector3(5, 0, 3), 1.65))
func wolf_growl(pos: Vector3) -> void:
	if rec.has("wolf_growl"):
		play3d("wolf_growl", pos + Vector3.UP, -2.0, rng.randf_range(0.85, 1.0), 80.0, 6.0)
	else:
		play3d("growl", pos + Vector3.UP, -2.0, rng.randf_range(1.7, 2.0), 80.0, 6.0)
func bite(pos: Vector3) -> void: play3d("bite", pos + Vector3.UP, 0.0, rng.randf_range(0.9, 1.05) if rec.has("bite") else rng.randf_range(1.2, 1.5), 40.0, 4.0)
func caw(pos: Vector3) -> void: play3d("caw", pos, -2.0, rng.randf_range(0.9, 1.1), 300.0, 15.0)
func wings(pos: Vector3) -> void: play3d("wings", pos, -4.0, rng.randf_range(0.9, 1.1), 60.0, 5.0)
func mimic(pos: Vector3, kind: String) -> void: play3d("mimic_" + kind, pos, 0.0, rng.randf_range(0.92, 1.0), 400.0, 20.0)
func ghost_radio(pos: Vector3) -> void: play3d("ghost", pos, -4.0, 1.0, 40.0, 4.0)
func footstep_at(pos: Vector3, surf: String, vol := 1.0) -> void: play3d("step_" + surf, pos, linear_to_db(vol) - 2.0, rng.randf_range(0.85, 1.0), 60.0, 4.0)

## Schreckmoment: Umgebung verstummt für ein paar Sekunden
var _hush_t := 0.0
func hush(sec := 8.0) -> void: _hush_t = sec

## Herzschlag 0..1 (aus der Nähe der Kreatur), Vögel bei Tag, Eulen bei Nacht
var heart := 0.0 # Anspannung (creature.gd setzt sie jedes Bild)
var heart_hp := 0.0 # wenig Leben (hud.gd)
var _heart_t := 0.0
var beat_at := -99.0 # Zeitpunkt des letzten Herzschlags (Bildfilter pulsiert mit)
func _process(dt: float) -> void:
	_hush_t = maxf(0.0, _hush_t - dt)
	var hk := maxf(heart, heart_hp)
	if hk > 0.05 and G.running and not G.paused:
		_heart_t -= dt
		if _heart_t <= 0.0:
			_heart_t = lerpf(1.0, 0.42, hk)
			play2d("heart", lerpf(-22.0, -8.0, hk), 1.0, "Master")
			beat_at = G.clock
	if not G.running or G.paused or G.player == null or _hush_t > 0.0:
		return
	var night: float = G.night_factor()
	var pp: Vector3 = G.player.global_position
	var rp := func(r0: float, r1: float) -> Vector3:
		var a := rng.randf() * TAU
		var d := rng.randf_range(r0, r1)
		return pp + Vector3(sin(a) * d, rng.randf_range(4, 12), cos(a) * d)
	if not rec.has("birds_amb") and rng.randf() < dt * 0.3 * (1.0 - night):
		play3d("bird", rp.call(15.0, 50.0), -10.0, rng.randf_range(0.9, 1.15), 80.0, 6.0)
	if rng.randf() < dt * 0.02 * night:
		play3d("owl", rp.call(40.0, 90.0), -6.0, rng.randf_range(0.95, 1.05), 200.0, 15.0)
