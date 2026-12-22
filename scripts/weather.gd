extends Node3D
## Wetter: klar, Nebel, Regen, Gewitter mit weichen Übergängen. Wirkt auf Himmel/Nebel (sky.gd: fog_k, cloud_k,
## dark_k, flash), Sicht der Kreatur (sight_k), Feuer (rain_k), Spuren (Regen wäscht alte Abdrücke weg). Port von weather.js.

const KINDS := {
	"klar": {"fog": 0.0, "rain": 0.0, "cloud": 0.0, "dark": 0.0, "name": ["klar", "clear"]},
	"nebel": {"fog": 1.0, "rain": 0.0, "cloud": 0.35, "dark": 0.15, "name": ["Nebel", "fog"]},
	"regen": {"fog": 0.3, "rain": 1.0, "cloud": 0.9, "dark": 0.35, "name": ["Regen", "rain"]},
	"gewitter": {"fog": 0.4, "rain": 1.0, "cloud": 1.0, "dark": 0.5, "name": ["Gewitter", "thunderstorm"]},
}

var kind := "klar"
var _told := {}
var next := 18.0 # erster Tag bleibt bis zum Abend klar
var k := {"fog": 0.0, "rain": 0.0, "cloud": 0.0, "dark": 0.0}
var flash := 0.0
var bolt_t := 10.0
var wash_t := 0.0
var rain: GPUParticles3D
var rain_mat: StandardMaterial3D
var rain_snd: AudioStreamPlayer
var roof_snd: AudioStreamPlayer # Regen aufs Bauwagendach (nur mit Aufnahme)
var _in_k := 0.0 # 0 draußen … 1 im Bauwagen (weich)

func _ready() -> void:
	G.weather = self
	rain = GPUParticles3D.new()
	rain.amount = 4000
	rain.lifetime = 1.6
	rain.preprocess = 1.6
	rain.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	rain.local_coords = false
	# Dächer (G.rain_shelter): Tropfen fallen ~18 m/s – mit den üblichen 30 Schritten/s rutschten sie ~1 m
	# durchs Dach, bevor die Kollision griff. 120 Schritte/s + Kollisionsradius = halbe Strichlänge.
	rain.fixed_fps = 120
	rain.collision_base_size = 0.35
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 1, 22)
	pm.direction = Vector3(0.08, -1, 0)
	pm.spread = 2.0
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 19.0
	pm.gravity = Vector3.ZERO
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT # Dächer: G.rain_shelter
	rain.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.8) # bei 1/4-Auflösung gingen dünnere Striche im Raster unter
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.72, 0.77, 0.82, 0.5)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA # Tropfen direkt vor der Kamera nicht als lange Balken
	m.distance_fade_min_distance = 0.6
	m.distance_fade_max_distance = 3.5
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	rain_mat = m
	q.material = m
	rain.draw_pass_1 = q
	rain.emitting = false
	add_child(rain)
	# Ton: Regen-Rauschen (Schleife) + Donner
	if not Sfx.rec.has("rain"): # sonst Aufnahme (audio.gd)
		Sfx.streams["rain"] = Sfx._wav(Sfx._seam(Sfx._noise(3.0, 0.55, 0.35), 0.4), true)
	if not Sfx.rec.has("thunder"):
		Sfx.streams["thunder"] = Sfx._wav(_thunder())
	rain_snd = AudioStreamPlayer.new()
	rain_snd.stream = Sfx.streams["rain"]
	rain_snd.bus = "Amb"
	rain_snd.volume_db = -60.0
	add_child(rain_snd)
	if Sfx.rec.has("rain_roof"):
		roof_snd = AudioStreamPlayer.new()
		roof_snd.stream = Sfx.streams["rain_roof"]
		roof_snd.bus = "Amb"
		roof_snd.volume_db = -60.0
		add_child(roof_snd)

func _thunder() -> PackedFloat32Array:
	var a := Sfx._buf(5.0)
	var y := 0.0
	var y2 := 0.0
	for i in a.size():
		var t := float(i) / Sfx.RATE
		y += (randf_range(-1, 1) - y) * 0.03
		y2 += (y - y2) * 0.05
		var env := (exp(-t / 0.08) * 0.8 + 0.6) * exp(-t / 1.6) * (0.7 + 0.3 * sin(t * 7.0 + sin(t * 2.3) * 3.0))
		a[i] = clampf(y2 * 9.0 * env, -1.0, 1.0)
	return a

func label() -> String:
	return "" if kind == "klar" else G.Lp(KINDS[kind]["name"])

func rain_k() -> float:
	return k["rain"]

## Sichtweite-Faktor für die Kreatur
func sight_k() -> float:
	return 1.0 - k["fog"] * 0.55 - k["rain"] * 0.15

func roll() -> void:
	var r := randf()
	var nk := ""
	if kind == "regen" and r < 0.3:
		nk = "gewitter"
	elif r < 0.45:
		nk = "klar"
	elif r < 0.65:
		nk = "nebel"
	else:
		nk = "regen"
	if nk == kind:
		nk = "klar"
	kind = nk
	next = G.time + (randf_range(1.5, 3.5) if nk == "gewitter" else randf_range(3.0, 8.0))
	if G.running and nk != "klar":
		var msg := {
			"nebel": G.L("Nebel zieht auf. Die Sicht wird schlecht – für dich und für es.", "Fog is rolling in. Visibility is getting poor – for you and for it."),
			"regen": G.L("Es beginnt zu regnen. Alte Spuren werden weggewaschen, neue drücken sich tief in den Schlamm.", "It starts to rain. Old tracks get washed away, new ones press deep into the mud."),
			"gewitter": G.L("Ein Gewitter. Bei jedem Blitz siehst du für einen Moment, was zwischen den Bäumen steht.", "A thunderstorm. With every flash of lightning you see for a moment what is standing between the trees."),
		}
		# als Gedanke, und nur beim ersten Mal – danach sieht und hört man es ja
		if G.hud and not _told.has(nk):
			_told[nk] = true
			G.hud.say(msg[nk])

func set_kind(nk: String, hours := 4.0) -> void:
	kind = nk
	next = G.time + hours

func _process(dt: float) -> void:
	if not G.running or G.paused:
		return
	if G.time >= next:
		roll()
	var target: Dictionary = KINDS[kind]
	var r := minf(1.0, dt * 0.08)
	for key in ["fog", "rain", "cloud", "dark"]:
		k[key] = lerpf(k[key], target[key], r)
	flash = maxf(0.0, flash - dt * 5.0)
	if kind == "gewitter" and k["rain"] > 0.6:
		bolt_t -= dt
		if bolt_t <= 0.0:
			bolt_t = randf_range(7.0, 25.0)
			flash = 1.0
			get_tree().create_timer(0.12).timeout.connect(func(): flash = maxf(flash, 0.55))
			var dist := randf_range(0.3, 3.8)
			get_tree().create_timer(dist).timeout.connect(func(): Sfx.play2d("thunder", lerpf(-4.0, -14.0, dist / 3.8), randf_range(0.85, 1.1), "Amb"))
	wash_t -= dt
	if k["rain"] > 0.6 and wash_t <= 0.0:
		wash_t = 8.0
		if G.clues:
			G.clues.wash_prints(2.0)
		if G.hunt and G.hunt.has_method("wash_blood"):
			G.hunt.wash_blood(2.0)
	# Himmel
	if G.sky:
		G.sky.fog_k = k["fog"]
		G.sky.cloud_k = k["cloud"]
		G.sky.dark_k = k["dark"]
		G.sky.flash = flash
	# Regen um den Spieler
	var rk: float = k["rain"]
	rain.emitting = rk > 0.03
	rain.amount_ratio = clampf(rk, 0.05, 1.0)
	rain_mat.albedo_color.a = 0.5 * (1.0 - G.night_factor() * 0.88) # nachts keine leuchtenden Striche
	if G.player:
		rain.global_position = G.player.global_position + Vector3(0, 14, 0)
	var inside: bool = G.player != null and G.player.in_cabin
	_in_k = move_toward(_in_k, 1.0 if inside else 0.0, dt * 2.5)
	var vol := rk * lerpf(1.0, 0.25 if roof_snd else 0.35, _in_k)
	if vol > 0.02 and not rain_snd.playing:
		rain_snd.play()
	rain_snd.volume_db = linear_to_db(maxf(0.0005, vol * 0.5)) + Sfx.trim("rain")
	if roof_snd: # drinnen trommelt der Regen aufs Dach
		var rv := rk * _in_k
		if rv > 0.02 and not roof_snd.playing:
			roof_snd.play()
		roof_snd.volume_db = linear_to_db(maxf(0.0005, rv * 0.5)) - 2.0 + Sfx.trim("rain_roof")
