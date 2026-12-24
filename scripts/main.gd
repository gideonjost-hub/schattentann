extends Node3D
const SaveGame := preload("res://scripts/save.gd")
const Look := preload("res://scripts/look.gd")
const UI := preload("res://scripts/ui_style.gd")
## Einstieg: baut Welt, Camp, Spieler, Kreatur, HUD; Spielschleife (Zeit, Umgebung), Grafikstufen, Spielende.
## Testbilder per Kommandozeile:  Godot --path . -- --shot=C:/pfad/bild.png --time=22 --pos=x,z,yaw,pitch --frames=120 [--flash] [--creature=25]

var world: Node3D
var forest: Node3D
var grass: Node3D
var terrain: Node3D
var sky: Node3D
var args := {}
var _frames := 0
var quality := "mittel"

func _ready() -> void:
	if not Engine.has_meta("player_pos"): # Szene wird bei neuem Spiel neu geladen, Parameter nur einmal anlegen
		Engine.set_meta("player_pos", true)
		RenderingServer.global_shader_parameter_add("player_pos", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
		# Kronendach-Karte (forest.build_canopy, shaders/canopy.gdshaderinc)
		RenderingServer.global_shader_parameter_add("canopy_tex", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, null)
		RenderingServer.global_shader_parameter_add("cloud_shadow_tex", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, null)
		RenderingServer.global_shader_parameter_add("cloud_shadow", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, 0, 0, 1))
		RenderingServer.global_shader_parameter_add("wind_vec", RenderingServer.GLOBAL_VAR_TYPE_VEC2, Vector2.ZERO)
		RenderingServer.global_shader_parameter_add("canopy_set", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(-G.HALF, 1.0 / G.SIZE, 0.0, 0.0))
		# Nebel der Wildtiere (sky.gd, shaders/animal*.gdshader)
		RenderingServer.global_shader_parameter_add("animal_fog", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.5, 0.5, 0.5, 0.01))
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not G.dev_allowed(): # Release-Export: Test- und Entwickler-Optionen gesperrt
		args = {"mute": "1"} if args.has("mute") else {}
	# Testläufe (Bilder, Selbsttest) ohne Ton
	AudioServer.set_bus_mute(0, args.has("mute") or args.has("shot") or args.has("selftest"))
	if args.has("lair"): # --lair=<0-3>: Höhlenplatz
		G.pick_lair(int(args["lair"]))
	G.main = self
	G.look = Look.V # Grafikwerte (Retro-Stil), vor allem anderen
	var style: Node = preload("res://scripts/style.gd").new() # vor allem anderen: sieht jeden neuen Mesh-Knoten
	style.name = "Style"
	add_child(style)
	quality =args.get("q", G.settings["quality"])
	G.settings["quality"] = quality
	sky = preload("res://scripts/sky.gd").new()
	add_child(sky)
	G.sky = sky
	world = preload("res://scripts/world.gd").new()
	world.name = "World"
	add_child(world)
	G.world = world
	terrain = preload("res://scripts/terrain_mesh.gd").new()
	world.add_child(terrain)
	forest = preload("res://scripts/forest.gd").new()
	world.add_child(forest)
	world.forest = forest
	grass = preload("res://scripts/grass.gd").new()
	world.add_child(grass)
	world.grass = grass
	var water := preload("res://scripts/water.gd").new()
	world.add_child(water)
	var props := preload("res://scripts/props.gd").new()
	world.add_child(props)
	world.props = props
	var camp := preload("res://scripts/camp.gd").new()
	world.add_child(camp)
	var player := preload("res://scripts/player.gd").new()
	add_child(player)
	G.player = player
	player.spawn(Vector3(G.CAMP.x + 3.0, 0, G.CAMP.y + 9.0), 180.0)
	var cr := preload("res://scripts/creature.gd").new()
	add_child(cr)
	var scares: Node = load("res://scripts/scares.gd").new()
	scares.name = "Scares"
	add_child(scares)
	var hud := preload("res://scripts/hud.gd").new()
	add_child(hud)
	for s in ["runlog", "items", "clues", "progress", "weather", "events", "story", "wildlife", "hunt", "senses", "habits", "places", "birds", "story_flow", "devmode"]:
		var n: Node = load("res://scripts/%s.gd" % s).new()
		n.name = s.capitalize()
		world.add_child(n)
	var menu: Node = load("res://scripts/menu.gd").new()
	add_child(menu)
	apply_quality(quality)
	Sfx.set_volumes()
	apply_window()
	apply_vsync()
	apply_ui_scale()
	for f: Callable in [apply_ui_scale, _on_resized]:
		if not get_window().size_changed.is_connected(f):
			get_window().size_changed.connect(f)
	cr.max_hp = 320.0 * float(G.D["hp"])
	cr.hp = cr.max_hp
	_apply_debug_args()
	if args.has("off"):
		for o in str(args["off"]).split(","):
			match o:
				"msaa": get_viewport().msaa_3d = Viewport.MSAA_DISABLED
				"ssil": sky.env.ssil_enabled = false
				"ssr": sky.env.ssr_enabled = false
				"ssao": sky.env.ssao_enabled = false
				"vol": sky.env.volumetric_fog_enabled = false
				"glow": sky.env.glow_enabled = false
				"shadow": sky.light.shadow_enabled = false
				"grass": grass.visible = false
				"gun": G.player.cam.cull_mask &= ~2 # Ego-Modelle (Gewehr, Hände) aus
				"trees": forest.visible = false
				"near": for m in forest.near_mmi + forest.shadow_mmi: m.visible = false
				"far": for m in forest.far_mmi: m.visible = false
				"far2": for m in forest.far2_mmi: m.visible = false
				"half": get_viewport().scaling_3d_scale = 0.5
	if args.has("slot"):
		G.items.select(int(args["slot"]))
	if args.has("pixel"): # --pixel=<n>: Pixelgröße fürs Testbild (1 = feine Details prüfen)
		G.look = G.look.duplicate()
		G.look["pixel"] = float(args["pixel"])
		apply_paint()
		apply_render_scale()
	G.time = float(args.get("time", G.START_TIME))
	if args.has("loadslot"):
		SaveGame.apply(SaveGame.read(int(args["loadslot"])))
		print("Geladen: Tag %d %s, Beweise %d, Seiten %d, platziert %d, Munition %d" % [G.day, G.fmt_time(G.time), G.evidence, G.story.found.size(), G.placed.size(), G.items.reserve])
	if args.has("selftest") or args.has("shot"):
		G.running = true
		if args.has("story"):
			G.flow.debug_jump(str(args["story"]))
			if args.has("flowcall"):
				G.flow.call(str(args["flowcall"]))
		if args.has("selftest"):
			var st: Node = load({"2": "res://scripts/selftest2.gd", "3": "res://scripts/nachtprobe.gd", "4": "res://scripts/selftest4.gd", "5": "res://scripts/durchspiel.gd"}.get(str(args.get("teil", "1")), "res://scripts/selftest.gd")).new()
			st.out_dir = str(args["selftest"]) if str(args["selftest"]) != "1" else ""
			add_child(st)
			st.run()
		elif args.has("menu"):
			G.running = false
			match str(args["menu"]):
				"pause": G.menu.show_pause()
				"settings": G.menu.show_settings("title")
				"controls": G.menu.show_controls("title")
				"confirm": G.menu._confirm(G.L("Spiel beenden? Nicht gespeicherter Fortschritt geht verloren.", "Quit the game? Unsaved progress will be lost."), G.L("Beenden", "Quit"), func(): pass, G.menu.show_pause)
				"loading": G.menu.show_loading()
				"mixer": G.menu.show_mixer("pause")
				"end":
					for i in 40:
						G.time += 0.5
						G.player.hp = 100.0 - i * 1.5
						G.runlog.sample()
					for m in ["Es schleicht dir nach (32 m)", "-24 Gesundheit (Das Biest)", "Treffer: Brust (-30)", "Die Kreatur erreicht Phase 2", "Das Feuer ist erloschen"]:
						G.runlog.add("enc" if m.begins_with("Es") else ("hurt" if m.begins_with("-") else ("hit" if m.begins_with("Tr") else ("phase" if m.begins_with("Die") else "fire"))), m, 20)
					G.menu.show_end(false, "death")
				_:
					_title_scene()
					G.menu.show_title()
		return
	if not G.pending_load.is_empty():
		var d: Dictionary = G.pending_load
		G.pending_load = {}
		SaveGame.apply(d)
		start_game(false)
	elif G.skip_title:
		G.skip_title = false
		start_game(true)
	elif args.has("mixer"): # Ton-Mischpult direkt (mit --nostory ohne Story-Regie)
		start_game(false)
		G.menu.show_mixer("pause")
	else:
		_title_scene()
		G.menu.show_title()

## Titelszene: Abend im Camp, das Biest steht am Waldrand. Alle paar Sekunden „blinzelt“ das Bild, danach steht es
## woanders – jedes Mal näher, bis es weg ist. Das Spiel steht dabei still.
const TITLE_AT := {"time": 19.9, "at": Vector2(2, 9), "yaw": 30.0, "pitch": 0.0}
## Entfernung, seitlicher Versatz, Haltung je Schritt ({} = nicht zu sehen)
const TITLE_STEPS := [
	{"cr": 34.0, "side": 14.0, "pose": "watch"},
	{"cr": 27.0, "side": 5.0, "pose": "watch"},
	{"cr": 19.0, "side": 11.0, "pose": "peer"},
	{},
	{"cr": 9.5, "side": 4.5, "pose": "peer"},
	{},
]
var _title_step := 0
var _title_t := 7.0
var _title_sc := {}

func _title_scene() -> void:
	var player = G.player
	var sc: Dictionary = TITLE_AT.duplicate()
	for k in ["time", "yaw", "pitch"]: # Bildaufbau ausprobieren: --ttime, --tyaw, --tpitch, --tat=x,z, --tstep=<n>
		if args.has("t" + k):
			sc[k] = float(args["t" + k])
	if args.has("tat"):
		var ta := str(args["tat"]).split(",")
		sc["at"] = Vector2(float(ta[0]), float(ta[1]))
	G.time = float(sc["time"])
	var at: Vector2 = sc["at"]
	player.spawn(Vector3(G.CAMP.x + at.x, 0, G.CAMP.y + at.y), float(sc["yaw"]))
	player.pitch = float(sc["pitch"])
	player.rotation = Vector3(0, player.yaw, 0) # der Spieler dreht sich sonst erst, wenn das Spiel läuft
	player.head.rotation = Vector3(player.pitch, 0, 0)
	_title_sc = sc
	_title_step = int(args.get("tstep", "0"))
	_title_place()

func _title_place() -> void:
	var player = G.player
	var cr = G.creature
	var st: Dictionary = TITLE_STEPS[_title_step % TITLE_STEPS.size()]
	cr.visible = not st.is_empty()
	if st.is_empty():
		return
	var yw: float = player.yaw
	var fwd := Vector3(-sin(yw), 0, -cos(yw))
	var right := Vector3(cos(yw), 0, -sin(yw))
	var cp: Vector3 = (player.global_position as Vector3) + fwd * float(st["cr"]) + right * float(st["side"])
	cr.global_position = Vector3(cp.x, Terrain.height_at(cp.x, cp.z), cp.z)
	var to: Vector3 = player.global_position - cr.global_position
	cr.heading = atan2(-to.x, -to.z)
	cr.rotation.y = cr.heading
	cr.set_state("script", {"tense": true})
	cr.peer = 1.0 if st["pose"] == "peer" else 0.4
	cr.hunch = 0.0 if st["pose"] == "peer" else 0.32
	for i in 8: # Haltung sofort einnehmen (das Spiel läuft auf dem Titel nicht)
		cr.animate(0.25, true)

func _title_tick(dt: float) -> void:
	_title_t -= dt
	if _title_t > 0.0:
		return
	_title_t = randf_range(6.0, 11.0)
	G.menu.blink(func():
		_title_step += 1
		_title_place())

var _last_day := 1
var _gpu_sum := 0.0
var _cpu_sum := 0.0
var _proc_sum := 0.0
var _proc_list: Array[float] = []
var _phys_list: Array[float] = []
var _dt_list: Array[float] = []
var _last_us := 0
var _bench_n := 0

func start_game(intro: bool) -> void:
	G.running = true
	G.over = false
	G.paused = false
	_last_day = G.day
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if intro and G.flow and not args.has("nostory"):
		G.flow.begin()
	elif intro:
		get_tree().create_timer(0.6).timeout.connect(func(): G.note(G.L("Tag 1, 8 Uhr morgens. Nutze das Tageslicht, um dich umzusehen – gegen halb acht abends wird es dunkel.", "Day 1, 8 in the morning. Use the daylight to look around – it gets dark around half past seven in the evening."), 8))
		get_tree().create_timer(4.0).timeout.connect(func(): G.note(G.L("An der Kiste im Camp [E] gibt es Nachschub. Die Straße führt zu Edwins Hütte.", "The crate in camp [E] has supplies. The road leads to Edwin's hut."), 8))

func new_game(diff: String) -> void:
	G.reset_state()
	G.set_difficulty(diff)
	G.pick_lair()
	G.skip_title = true
	_reload()

func load_game(d: Dictionary) -> void:
	G.reset_state()
	G.set_difficulty(d["g"]["diff"])
	G.pick_lair(int(d["g"].get("lair", 0))) # vor dem Aufbau der Welt: Wald, Spuren und Tagebuch-Strecke hängen daran
	G.pending_load = d
	_reload()

func to_title() -> void:
	G.reset_state()
	_reload()

## Szene neu laden; vorher „Lädt …“ zeigen (der Aufbau der Welt dauert ein paar Sekunden, sonst steht das Bild still)
func _reload() -> void:
	if G.menu:
		G.menu.show_loading()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().reload_current_scene()

func apply_quality(q: String) -> void:
	quality = q
	sky.apply_quality(q)
	grass.set_quality(q)
	forest.set_quality(q)
	forest.set_canopy_shadow(sky.light.directional_shadow_max_distance) # dort endet der echte Kronenschatten
	var vp := get_viewport()
	# harte Pixelkanten: Kantenglättung wäre verschwendet
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	apply_render_scale()
	apply_paint()

## Bildfilter (shaders/paint.gdshader) über dem 3D-Bild, unter dem HUD: grobe Pixel, Farbstimmung, Vignette,
## Filmkorn, wenige Farbstufen mit feinem Raster
var _paint: CanvasLayer
var _paint_mat: ShaderMaterial
func apply_paint() -> void:
	if _paint == null:
		_paint = CanvasLayer.new()
		_paint.layer = -1
		var cr := ColorRect.new()
		cr.set_anchors_preset(Control.PRESET_FULL_RECT)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_paint_mat = ShaderMaterial.new()
		_paint_mat.shader = load("res://shaders/paint.gdshader")
		cr.material = _paint_mat
		_paint.add_child(cr)
		add_child(_paint)
	var lk := G.look
	var st: Color = lk["shadow_tint"]
	var lt: Color = lk["light_tint"]
	_paint_mat.set_shader_parameter("shadow_tint", Vector3(st.r, st.g, st.b))
	_paint_mat.set_shader_parameter("light_tint", Vector3(lt.r, lt.g, lt.b))
	_paint_mat.set_shader_parameter("pixel", pixel_size())
	_paint_mat.set_shader_parameter("levels", float(lk["levels"]))
	_paint_mat.set_shader_parameter("dither", float(lk["dither"]))
	_paint_mat.set_shader_parameter("gamma", float(G.settings.get("brightness", 1.0)))

var _glass := false
## Durch Fernglas und Zielfernrohr feinere Pixel (Look "glass_pixel"), damit man Wild in der Ferne erkennt.
## Umgeschaltet erst ab halbem Zoom, dann fällt der Wechsel nicht auf.
func _update_glass() -> void:
	var p = G.player
	var on: bool = p.fov_target > 0.0 and p.fov_target < 20.0 and p.cam.fov < 30.0
	if on == _glass:
		return
	_glass = on
	var px := maxf(1.0, pixel_size() - 1.0) if on else pixel_size()
	get_viewport().scaling_3d_scale = 1.0 / maxf(1.0, px)
	if _paint_mat:
		_paint_mat.set_shader_parameter("pixel", px)

## Pixelgröße in Bildpunkten: aus der Fensterhöhe, damit das Bild auf jedem Schirm ~360–480 Zeilen hat
## (720p: 2, 1080p und 1440p: 3, 4K: 5). --pixel=<n> bzw. Look "pixel" > 0 legt sie fest.
func pixel_size() -> float:
	var fix := float(G.look["pixel"])
	if fix > 0.0:
		return maxf(1.0, fix)
	return maxf(1.0, roundf(get_window().size.y / float(G.look["lines"])))

## Fenstergröße geändert: Pixelgröße folgt
func _on_resized() -> void:
	if _paint_mat:
		_paint_mat.set_shader_parameter("pixel", pixel_size())
		apply_render_scale()

## 3D wirklich in 1/pixel Auflösung, scharf hochskaliert (grobe Pixel, HUD bleibt scharf; spart viel GPU)
func apply_render_scale() -> void:
	_glass = false # Fernglas-Pixel prüft _update_glass im nächsten Bild neu
	var vp := get_viewport()
	vp.scaling_3d_scale = 1.0 / pixel_size()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST

## Oberfläche ganzzahlig skalieren (Pixelschrift bleibt scharf): Auto = 1× bis ~1340 px Fensterhöhe (1080p), 2× ab ~1340 (1440p), 3× ab ~2060 (4K).
## Der Bildfilter rechnet mit echten Bildschirmpixeln (FRAGCOORD) und bleibt davon unberührt.
func apply_vsync() -> void:
	if args.has("bench"):
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if G.settings.get("vsync", true) else DisplayServer.VSYNC_DISABLED)

func apply_ui_scale() -> void:
	var f := int(G.settings.get("ui_scale", 0))
	if f <= 0:
		f = clampi(int(floor((get_window().size.y + 100.0) / 720.0)), 1, 3) # +100: Taskleiste/Titelleiste kürzen das Fenster
	get_window().content_scale_factor = float(f)

func apply_window() -> void:
	if args.has("shot") or args.has("selftest"):
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if G.settings.get("fullscreen", false) else DisplayServer.WINDOW_MODE_WINDOWED)

func _apply_debug_args() -> void:
	if args.has("pad"): # Tastennamen wie mit Gamepad
		G.set_pad_active(true)
	if args.has("canopypng"): # Kronendach-Karte als Bild speichern
		forest.canopy_img.save_png(str(args["canopypng"]))
	if args.has("nocanopy"): # Vergleich ohne Kronendach-Karte
		RenderingServer.global_shader_parameter_set("canopy_set", Vector4(-G.HALF, 1.0 / G.SIZE, 0.0, 0.0))
	if args.has("bright"): # Helligkeit testen
		G.settings["brightness"] = float(args["bright"])
		apply_paint()
	if args.has("fps"):
		G.settings["show_fps"] = true
	if args.has("overlay"): # --overlay=map|journal
		get_tree().create_timer(0.5).timeout.connect(func(): G.hud.open_overlay(str(args["overlay"])))
	if args.has("say"): # Sprechblase + Geräusch-Untertitel testen
		G.hud.say(G.L("Ich sollte Holz nachlegen [E], bevor es dunkel wird.", "I should add wood [E] before it gets dark."), "")
		get_tree().create_timer(0.3).timeout.connect(func(): G.hud.caption("mimic_hallo", G.player.global_position + Vector3(-30, 0, -10)))
		get_tree().create_timer(0.4).timeout.connect(func(): G.hud.caption("thunder", G.player.global_position, true))
	if args.has("pos"):
		var p: PackedStringArray = args["pos"].split(",")
		G.player.spawn(Vector3(float(p[0]), 0, float(p[1])), float(p[2]) if p.size() > 2 else 0.0)
		if p.size() > 3:
			G.player.pitch = deg_to_rad(float(p[3]))
		if p.size() > 4:
			G.player.global_position.y += float(p[4])
	if args.has("animal"):
		var wlf = world.get_node("Wildlife")
		# --akind=deer (nur diese Art, mittig) --adist=<m> --avar=<variante> --ayaw=<grad, 0 = Seitenansicht>
		var kinds: Array = [str(args["akind"])] if args.has("akind") else ["deer", "wolf", "boar"]
		var i := 0 if kinds.size() == 3 else 1
		for kd in kinds:
			var fw: Vector3 = G.player.global_position + Vector3(-sin(G.player.yaw), 0, -cos(G.player.yaw)) * float(args.get("adist", "5")) + Vector3(cos(G.player.yaw), 0, -sin(G.player.yaw)) * (i - 1) * 2.2
			var an = wlf.make(kd, fw.x, fw.z, int(args.get("avar", "1")))
			wlf.animals.erase(an)
			if args.has("pose"):
				an.set_meta("pose", str(args["pose"]))
				wlf.posed.append(an)
			an.heading = G.player.yaw + PI * 0.5 + deg_to_rad(float(args.get("ayaw", "0")))
			an.rotation.y = an.heading
			an.legs[0].rotation.x = 0.4
			an.legs[3].rotation.x = 0.4
			an.legs[1].rotation.x = -0.4
			an.legs[2].rotation.x = -0.4
			i += 1
	if args.has("crows"):
		var bd = world.get_node("Birds")
		bd.flocks.clear()
		var fw: Vector3 = G.player.global_position + Vector3(-sin(G.player.yaw), 0, -cos(G.player.yaw)) * 12.0
		bd.spawn_flock(true)
		var fk: Dictionary = bd.flocks[0]
		for b in fk["birds"]:
			var q: Vector3 = fw + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
			b["pos"] = Vector3(q.x, Terrain.height_at(q.x, q.z), q.z)
		fk["c"] = fw
	if args.has("flash"):
		G.player.flash_on = true
	if args.has("hp"): # --hp=<n>: roter Rand, blasse Farben, Herzschlag
		G.player.hp = float(args["hp"])
	if args.has("battery"): # --battery=<n>: LEDs an der Lampe
		G.player.battery = float(args["battery"])
	if args.has("tired"): # außer Atem: Schwärze am Rand, Schnaufen
		G.player.stamina = 0.0
		G.player.winded = true
	if args.has("weather"): # --weather=regen|nebel|gewitter: sofort voll
		G.weather.set_kind(str(args["weather"]), 99.0)
		for k in ["fog", "rain", "cloud", "dark"]:
			G.weather.k[k] = G.weather.KINDS[G.weather.kind][k]
	if args.has("rainvis"): # Regentropfen knallrot und dick (Test)
		G.weather.rain_mat.albedo_color = Color(3, 0, 0, 1)
		(G.weather.rain.draw_pass_1 as QuadMesh).size = Vector2(0.06, 0.6)
		(G.weather.rain.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(2.5, 1, 2.5) # alle Tropfen direkt über dem Spieler
	if args.has("noshelter"): # Vergleich: alle Regenschutz-Kästen entfernen
		for c in find_children("*", "GPUParticlesCollisionBox3D", true, false):
			c.queue_free()
	if args.has("shelter"): # --shelter: Regenschutz-Kasten 20×6×20 m, 12 m vor dem Spieler (Regen-Kollision prüfen)
		var f2 := Vector3(-sin(G.player.yaw), 0, -cos(G.player.yaw))
		var sp: Vector3 = G.player.global_position + f2 * 12.0
		var holder := Node3D.new()
		world.add_child(holder)
		G.rain_shelter(holder, Vector3(20, 6, 20), sp + Vector3.UP * 3.0)
	if args.has("undertree"): # --undertree=<typ 0-6>: unter den nächsten Baum dieses Typs stellen, Blick nach oben (Kronen von unten prüfen)
		var want := int(args["undertree"])
		var pp: Vector3 = G.player.global_position
		var best: Array = []
		var bd := INF
		for t in world.forest.trees:
			var d := Vector2(t[0] - pp.x, t[2] - pp.z).length()
			if int(t[5]) == want and d < bd:
				bd = d
				best = t
		if not best.is_empty():
			G.player.spawn(Vector3(best[0] + 1.6, 0, best[2] + 0.4), 80.0)
			G.player.pitch = deg_to_rad(float(args.get("upitch", "62")))
	if args.has("prints"): # --prints: Spur des Biests quer vor dem Spieler (Fußabdrücke im Gras prüfen)
		var pl = G.player
		var f := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		var s: Vector3 = pl.global_position + f * 3.0 - Vector3(f.z, 0, -f.x) * -4.0
		G.clues.walk_trail(s.x, s.z, pl.yaw - PI * 0.5, 12, RandomNumberGenerator.new())
	if args.has("window"): # --window=<0-2>: im Bauwagen vor diesem Fenster stehen; mit --atwindow steht das Biest davor
		var cb = G.camp.cabin
		var wi := int(args["window"])
		var side: float = cb.WINS[wi][1]
		var zd: Vector3 = cb.global_transform.basis.z * side
		G.player.spawn(cb.to_global(Vector3(cb.WINS[wi][0] + float(args.get("wx", "0.0")), 0, -0.35 * side)), rad_to_deg(atan2(-zd.x, -zd.z)) + float(args.get("wyaw", "0")))
		G.player.global_position.y = cb.to_global(Vector3(0, cb.FY + 0.05, 0)).y
		G.camp.toggle_door(false, false)
		if args.has("atwindow"):
			get_tree().create_timer(0.3).timeout.connect(func(): G.creature.start_window(wi))
	if args.has("creature"):
		var d := float(args["creature"])
		var pl = G.player
		var fwd := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		var cp: Vector3 = pl.global_position + fwd * d
		G.creature.global_position = Vector3(cp.x, Terrain.height_at(cp.x, cp.z), cp.z)
		G.creature.heading = pl.yaw + PI + deg_to_rad(float(args.get("cyaw", 0.0)))
		G.creature.set_state("freeze", {"t": 999.0, "next": "leave"})
		G.creature.cur_speed = 0.0
	if args.has("cpose"): # --cpose=walk|stalk|run|roar|throw|peer|watch|dead (mit --creature): Haltung des Biests prüfen
		var cr = G.creature
		var ps := str(args["cpose"])
		cr.set_state("script", {"tense": ps in ["peer", "watch"]})
		match ps:
			"walk": cr.hunch = 0.1
			"stalk": cr.hunch = 0.5
			"run": cr.hunch = 0.55
			"peer": cr.peer = 1.0
			"watch": # Beobachten bei Tag: gebückt, Kopf leicht schief
				cr.hunch = 0.32
				cr.peer = 0.5
			"dead":
				cr.alive = false
				cr.death_t = 4.5
		var spd: float = {"walk": 2.2, "stalk": 1.4, "run": 9.0}.get(ps, 0.0)
		get_tree().process_frame.connect(func():
			cr.cur_speed = spd
			if ps == "roar":
				cr.roar_t = 0.7
			elif ps == "throw":
				cr.arm_raise = 1.0)
	if args.has("watch"): # --watch: Biest stellt sich zum Beobachten hin, der Spieler dreht sich danach zu ihm um
		for i in 10:
			await get_tree().process_frame
		var cr = G.creature
		cr.set_state("roam")
		print("watch: ", cr._start_watch(G.night_factor() < 0.4), " ", cr.global_position, " d=", cr.distance_to_player())
		if cr.data.get("step", "") == "go": # fürs Bild gleich an den Platz
			cr._place_watch(cr.data["spot"])
			cr.data["step"] = "wait"
			cr.data["until"] = cr.state_time + 30.0
		var to: Vector3 = cr.global_position - G.player.global_position
		G.player.yaw = atan2(-to.x, -to.z)
		for i in 20:
			await get_tree().process_frame
		print("watch danach: ", cr.state, " ", cr.data.get("step", ""), " ", cr.global_position, " yaw=", G.player.yaw, " sieht=", cr.player_sees(), " vis=", cr.visible)
	if args.has("camshot"): # --camshot=<pfad.png>: Wildkamera-Bild aus Spielersicht speichern (nach ~30 Bildern)
		for i in 30:
			await get_tree().process_frame
		var o := {"pos": G.player.global_position - Vector3.UP * (G.player.global_position.y - Terrain.height_at(G.player.global_position.x, G.player.global_position.z)), "yaw": G.player.yaw}
		var tex: ImageTexture = await G.items.render_cam(o)
		tex.get_image().save_png(str(args["camshot"]))

func _process(dt: float) -> void:
	RenderingServer.global_shader_parameter_set("player_pos", G.player.global_position)
	_update_glass()
	if _paint_mat:
		var nf := G.night_factor()
		_paint_mat.set_shader_parameter("night", nf)
		_paint_mat.set_shader_parameter("vignette", Look.dn(G.look["vignette"], nf))
		_paint_mat.set_shader_parameter("grain", Look.dn(G.look["grain"], nf))
		_paint_mat.set_shader_parameter("time", G.clock)
	if G.running and not G.paused and not G.over:
		G.clock += dt
		if not args.has("shot"):
			G.advance_time(dt * G.clock_rate())
			if G.day != _last_day and not args.has("selftest"):
				_last_day = G.day
				SaveGame.write(0)
				if Platform.demo and G.day >= 4: # nach Nacht 3 (falscher George, Nachahmungen)
					end_game(false, "demo")
	if not G.running and not _title_sc.is_empty() and not args.has("shot") and G.menu.bg.visible:
		_title_tick(dt)
	Sfx.update_ambience(G.night_factor(), G.player.in_cabin)
	if args.has("tour"): # feste Ansichten (scripts/bildertour.gd) statt eines Einzelbilds
		_frames += 1
		if _frames == 5:
			for cl in find_children("*", "CanvasLayer", true, false):
				if cl != _paint:
					(cl as CanvasLayer).visible = false
			if is_instance_valid(G.dev):
				G.dev.on = false
				G.dev._apply()
			var tour: Node = load("res://scripts/bildertour.gd").new()
			add_child(tour)
			tour.run()
	elif args.has("shot"):
		_frames += 1
		if args.has("nohud") and _frames == 5: # Testbilder ohne HUD/Entwickler-Infokasten (Bildfilter bleibt)
			for cl in find_children("*", "CanvasLayer", true, false):
				if cl != _paint:
					(cl as CanvasLayer).visible = false
			if is_instance_valid(G.dev): # Entwicklermodus nur für dieses Bild aus (Einstellung bleibt)
				G.dev.on = false
				G.dev._apply()
		if args.has("tired"): # Ausdauer bleibt leer
			G.player.stamina = 0.0
		if args.has("reload") and _frames == int(args.get("frames", "90")) - maxi(int(args["reload"]), 24): # --reload[=<bilder vor dem Foto>]: Magazinwechsel, altes Magazin fällt
			G.items.mag = 3
			G.items._start_reload()
		if args.has("walk") and _frames > 40:
			var f := Vector3(-sin(G.player.yaw), 0, -cos(G.player.yaw))
			var np := G.player.global_position + f * dt * 6.0
			np.y = Terrain.height_at(np.x, np.z) + 0.05
			G.player.global_position = np
		if args.has("bench"):
			var vp_rid := get_viewport().get_viewport_rid()
			if _frames == 3:
				var BC := preload("res://scripts/bench_clock.gd")
				get_tree().root.add_child(BC.new(true))
				get_tree().root.add_child(BC.new(false))
				if args.has("benchprof"):
					BC.setup_profile(get_tree().root)
			if _frames == 40: # Physik der Anlaufbilder nicht mitzählen
				preload("res://scripts/bench_clock.gd").phys_ms = 0.0
			if _frames == 5:
				G.perf_on = true
				RenderingServer.viewport_set_measure_render_time(vp_rid, true)
			elif _frames > 40:
				_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
				_cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu()
				var BCs := preload("res://scripts/bench_clock.gd")
				# Skriptzeit des vorigen Bildes (main läuft vor „last“) und Physik seit dem vorigen Bild
				_proc_sum += BCs.proc_ms + BCs.phys_ms
				_proc_list.append(BCs.proc_ms)
				_phys_list.append(BCs.phys_ms)
				BCs.phys_ms = 0.0
				var now := Time.get_ticks_usec()
				if _last_us > 0: _dt_list.append((now - _last_us) / 1000.0)
				_last_us = now
				_bench_n += 1
		if _frames == 2:
			forest.gather(G.player.global_position, true)
			grass.refresh(G.player.global_position, true)
		if _frames >= int(args.get("frames", "90")):
			var img := get_viewport().get_texture().get_image()
			img.save_png(args["shot"])
			if _bench_n > 0:
				_proc_list.sort()
				_phys_list.sort()
				_dt_list.sort()
				print("BILDZEIT Median %.2f ms, 95%% %.2f ms, Max %.2f ms" % [_dt_list[_dt_list.size() / 2], _dt_list[int(_dt_list.size() * 0.95)], _dt_list[-1]])
				for k in G.perf: print("  %s: Schnitt %.2f ms, Max %.2f ms, %d Aufrufe, Spitzen %s" % [k, G.perf[k][0] / 1000.0 / G.perf[k][2], G.perf[k][1] / 1000.0, G.perf[k][2], str(G.perf[k][3])])
				print("PHYSIK Median %.2f ms, Max %.2f ms" % [_phys_list[_phys_list.size() / 2], _phys_list[-1]])
				print("SKRIPTE Median %.2f ms, 90%% %.2f ms, Max %.2f ms" % [_proc_list[_proc_list.size() / 2], _proc_list[int(_proc_list.size() * 0.9)], _proc_list[-1]])
				if args.has("benchprof"):
					preload("res://scripts/bench_clock.gd").report()
				print("BENCH %s: GPU %.2f ms, CPU-Render %.2f ms, Skripte %.2f ms" % [quality, _gpu_sum / _bench_n, _cpu_sum / _bench_n, _proc_sum / _bench_n])
			print("Bild gespeichert: ", args["shot"], "  fps=", Engine.get_frames_per_second(), "  draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			get_tree().quit()

func _input(e: InputEvent) -> void:
	# zuletzt benutztes Gerät merken (Tastennamen in Texten, Menü-Fokus)
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		G.set_pad_active(true)
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.relative.length() > 4.0):
		G.set_pad_active(false)

func _unhandled_input(e: InputEvent) -> void:
	if args.has("selftest"): # echte Tasten/Klicks ins Testfenster öffneten das Pausemenü – danach hingen alle Biest-Prüfungen
		return
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F11:
		G.settings["fullscreen"] = not G.settings.get("fullscreen", false)
		G.save_settings()
		apply_window()
	if e.is_action_pressed("flashlight") and G.running and not G.paused:
		G.player.toggle_flash()
	if e.is_action_pressed("pause") and G.running and not G.over and not G.menu.is_open():
		get_viewport().set_input_as_handled()
		if G.overlay != "":
			G.hud.close_overlay()
		else:
			G.menu.show_pause()
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and G.running and not G.over and not G.menu.is_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		G.paused = false

func end_game(win: bool, kind: String) -> void:
	if G.over:
		return
	G.over = true
	G.running = false
	SaveGame.remove(0)
	Platform.on_end(kind)
	if is_instance_valid(G.runlog):
		G.runlog.on_end(kind)
	get_tree().create_timer(2.0).timeout.connect(func(): G.menu.show_end(win, kind))

func _notification(what: int) -> void:
	# Fenster verliert den Fokus: pausieren
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and G.running and not G.over and G.menu and not G.menu.is_open() and not args.has("selftest") and not args.has("shot"):
		G.menu.show_pause()
