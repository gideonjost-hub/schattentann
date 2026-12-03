extends Node3D
const SaveGame := preload("res://scripts/save.gd")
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
	RenderingServer.global_shader_parameter_add("player_pos", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	G.main = self
	quality = args.get("q", G.settings["quality"])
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
	for s in ["items", "clues", "progress", "weather", "events", "story", "wildlife", "hunt"]:
		var n: Node = load("res://scripts/%s.gd" % s).new()
		n.name = s.capitalize()
		world.add_child(n)
	var menu: Node = load("res://scripts/menu.gd").new()
	add_child(menu)
	apply_quality(quality)
	Sfx.set_volumes()
	cr.max_hp = 320.0 * float(G.D["hp"])
	cr.hp = cr.max_hp
	_apply_debug_args()
	G.time = float(args.get("time", G.START_TIME))
	if args.has("loadslot"):
		SaveGame.apply(SaveGame.read(int(args["loadslot"])))
		print("Geladen: Tag %d %s, Beweise %d, Seiten %d, platziert %d, Munition %d" % [G.day, G.fmt_time(G.time), G.evidence, G.story.found.size(), G.placed.size(), G.items.reserve])
	if args.has("selftest") or args.has("shot"):
		G.running = true
		if args.has("selftest"):
			var st: Node = load("res://scripts/selftest.gd").new()
			st.out_dir = str(args["selftest"]) if str(args["selftest"]) != "1" else ""
			add_child(st)
			st.run()
		elif args.has("menu"):
			G.running = false
			match str(args["menu"]):
				"pause": G.menu.show_pause()
				"settings": G.menu.show_settings("title")
				"end": G.menu.show_end(false, "death")
				_: G.menu.show_title()
		return
	if not G.pending_load.is_empty():
		var d: Dictionary = G.pending_load
		G.pending_load = {}
		SaveGame.apply(d)
		start_game(false)
	elif G.skip_title:
		G.skip_title = false
		start_game(true)
	else:
		# Titelbild: Abenddämmerung am Lagerfeuer, Spiel steht still
		G.time = 19.6
		player.spawn(Vector3(G.CAMP.x + 6.0, 0, G.CAMP.y + 7.0), 40.0)
		player.pitch = -0.08
		G.menu.show_title()

var _last_day := 1

func start_game(intro: bool) -> void:
	G.running = true
	G.over = false
	G.paused = false
	_last_day = G.day
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if intro:
		get_tree().create_timer(0.6).timeout.connect(func(): G.note(G.L("Tag 1, Mittag. Nutze das Tageslicht, um dich umzusehen – gegen halb acht wird es dunkel.", "Day 1, noon. Use the daylight to look around – it gets dark around half past seven."), 8))
		get_tree().create_timer(4.0).timeout.connect(func(): G.note(G.L("An der Kiste im Camp [E] gibt es Nachschub. Die Straße führt zur Försterhütte.", "The crate in camp [E] has supplies. The road leads to the forester's hut."), 8))

func new_game(diff: String) -> void:
	G.reset_state()
	G.set_difficulty(diff)
	G.skip_title = true
	get_tree().reload_current_scene()

func load_game(d: Dictionary) -> void:
	G.reset_state()
	G.set_difficulty(d["g"]["diff"])
	G.pending_load = d
	get_tree().reload_current_scene()

func to_title() -> void:
	G.reset_state()
	get_tree().reload_current_scene()

func apply_quality(q: String) -> void:
	quality = q
	sky.apply_quality(q)
	grass.set_quality(q)
	forest.set_quality(q)
	var vp := get_viewport()
	vp.msaa_3d = {"niedrig": Viewport.MSAA_DISABLED, "mittel": Viewport.MSAA_2X, "hoch": Viewport.MSAA_4X, "ultra": Viewport.MSAA_8X}[q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == "niedrig" else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_scale = 0.8 if q == "niedrig" else 1.0
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if q == "niedrig" else Viewport.SCALING_3D_MODE_BILINEAR

func _apply_debug_args() -> void:
	if args.has("pos"):
		var p: PackedStringArray = args["pos"].split(",")
		G.player.spawn(Vector3(float(p[0]), 0, float(p[1])), float(p[2]) if p.size() > 2 else 0.0)
		if p.size() > 3:
			G.player.pitch = deg_to_rad(float(p[3]))
	if args.has("flash"):
		G.player.flash_on = true
	if args.has("creature"):
		var d := float(args["creature"])
		var pl = G.player
		var fwd := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		var cp: Vector3 = pl.global_position + fwd * d
		G.creature.global_position = Vector3(cp.x, Terrain.height_at(cp.x, cp.z), cp.z)
		G.creature.heading = pl.yaw + PI
		G.creature.set_state("freeze", {"t": 999.0, "next": "leave"})
		G.creature.cur_speed = 0.0

func _process(dt: float) -> void:
	RenderingServer.global_shader_parameter_set("player_pos", G.player.global_position)
	if G.running and not G.paused and not G.over:
		G.clock += dt
		if not args.has("shot"):
			G.advance_time(dt)
			if G.day != _last_day and not args.has("selftest"):
				_last_day = G.day
				SaveGame.write(0)
				if Platform.demo and G.day >= 3:
					end_game(false, "demo")
	Sfx.update_ambience(G.night_factor(), G.player.in_cabin)
	if args.has("shot"):
		_frames += 1
		if _frames == 2:
			forest.gather(G.player.global_position, true)
			grass.refresh(G.player.global_position, true)
		if _frames >= int(args.get("frames", "90")):
			var img := get_viewport().get_texture().get_image()
			img.save_png(args["shot"])
			print("Bild gespeichert: ", args["shot"], "  fps=", Engine.get_frames_per_second(), "  draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			get_tree().quit()

func _unhandled_input(e: InputEvent) -> void:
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
	get_tree().create_timer(2.0).timeout.connect(func(): G.menu.show_end(win, kind))

func _notification(what: int) -> void:
	# Fenster verliert den Fokus: pausieren
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and G.running and not G.over and G.menu and not G.menu.is_open() and not args.has("selftest") and not args.has("shot"):
		G.menu.show_pause()
