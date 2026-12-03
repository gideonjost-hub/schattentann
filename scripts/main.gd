extends Node3D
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
	apply_quality(quality)
	_apply_debug_args()
	G.running = true
	G.time = float(args.get("time", G.START_TIME))
	if args.has("selftest"):
		var st: Node = load("res://scripts/selftest.gd").new()
		st.out_dir = str(args["selftest"]) if str(args["selftest"]) != "1" else ""
		add_child(st)
		st.run()
		return
	if not args.has("shot"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_tree().create_timer(0.6).timeout.connect(func(): G.note(G.L("Tag 1, Mittag. Nutze das Tageslicht, um dich umzusehen – gegen halb acht wird es dunkel.", "Day 1, noon. Use the daylight to look around – it gets dark around half past seven."), 8))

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
	if e.is_action_pressed("pause"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			G.paused = true
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			G.paused = false
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not G.over and G.menu == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		G.paused = false

func end_game(win: bool, kind: String) -> void:
	if G.over:
		return
	G.over = true
	G.running = false
	var t := G.L("Der Hohle ist tot.", "The Hollow One is dead.") if kind == "kill" else (G.L("Entkommen – mit den Beweisen.", "Escaped – with the evidence.") if kind == "escape" else G.L("Der Wald hat dich geholt.", "The forest took you."))
	G.note(t, 30, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
