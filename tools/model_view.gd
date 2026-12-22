extends Node3D
## Schnelle Kontrollbilder der Figuren ohne Spielwelt (~5 s):
## Godot --path . res://tools/model_view.tscn -- --was=biest|kopf|hand|reh|wolf|schwein --bild=<pfad.png> [--nacht]

var args := {}
var frames := 0
var items: Array = [] # [Knoten, Callable je Bild]
var cam: Camera3D

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	AudioServer.set_bus_mute(0, true)
	G.running = false
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.34, 0.34)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.68, 0.72)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.7, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.2, 0.19, 0.15)
	fl.material_override = fm
	add_child(fl)
	cam = Camera3D.new()
	add_child(cam)
	if args.has("nacht"):
		G.time = 0.0
		env.background_color = Color(0.01, 0.012, 0.02)
		env.ambient_light_energy = 0.06
		sun.light_energy = 0.0
		var sp := SpotLight3D.new()
		sp.spot_range = 40.0
		sp.light_energy = 14.0
		sp.spot_angle = 40.0
		cam.add_child(sp)
	else:
		G.time = 12.0
	pass
	match str(args.get("was", "biest")):
		"biest": _beasts()
		"kopf": _heads()
		"hand": _hands()
		"reh": _animals("deer")
		"wolf": _animals("wolf")
		"schwein": _animals("boar")

func _beast(x: float, yaw: float, setup: Callable) -> Node3D:
	var b: Node3D = load("res://scripts/creature_body.gd").new()
	add_child(b)
	b.build_body()
	b.position.x = x
	b.rotation.y = yaw
	items.append([b, setup])
	return b

func _beasts() -> void:
	var poses := [
		[PI, func(b): b.hunch = 0.1],
		[PI * 0.5, func(b): b.hunch = 0.1],
		[0.4, func(b): b.hunch = 0.1],
		[PI * 0.75, func(b): b.hunch = 0.45; b.cur_speed = 2.0],
		[PI * 0.55, func(b): b.hunch = 0.55; b.cur_speed = 9.0],
		[PI * 0.85, func(b): b.hunch = 0.3; b.roar_t = 0.6],
		[PI * 0.8, func(b): b.hunch = 1.0; b.windup = 1.0],
		[PI * 0.95, func(b): b.hunch = 0.32; b.peer = 1.0; b.look_target = cam.global_position],
	]
	for i in poses.size():
		_beast((i % 4 - 1.5) * 3.0, poses[i][0], poses[i][1]).position.z = -4.5 * (i / 4)
	# hintere Reihe erhöht zeigen
	for i in range(4, 8):
		items[i][0].position.y = 3.6
		items[i][0].position.z = 0.0
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 7.4
	cam.position = Vector3(0, 3.6, 12)

func _heads() -> void:
	for i in 4:
		var yaw: float = [PI, PI * 0.72, PI * 0.5, PI * 0.8][i]
		var b := _beast((i - 1.5) * 1.6, yaw, func(b): b.hunch = 0.1; b.roar_t = 0.6 if i == 3 else 9.0)
		b.position.y = -1.9
	cam.fov = 30.0
	cam.position = Vector3(0, 0.95, 5.6)

func _hands() -> void:
	var H = load("res://scripts/hands.gd")
	var cfg := [[1.0, 0.0, 0.0, Vector3(0, -PI * 0.5, 0)], [1.0, 0.4, 0.2, Vector3(0, PI * 0.5, 0)], [1.0, 1.25, 0.6, Vector3(-0.3, -0.9, 0.2)], [-1.0, 0.9, 0.5, Vector3(0.2, 0.6, 0.6)], [-1.0, 1.5, 0.8, Vector3(0, 1.4, 0)], [1.0, 1.5, 0.8, Vector3(0.5, 2.6, 0)]]
	for i in cfg.size():
		var h: Node3D = H.make(cfg[i][0], cfg[i][1], cfg[i][2])
		add_child(h)
		h.position = Vector3((i % 3 - 1) * 0.3, 0.62 - (i / 3) * 0.24, 0)
		h.rotation = cfg[i][3]
	var a: Node3D = H.make_arm()
	add_child(a)
	a.position = Vector3(-0.3, 0.2, 0)
	a.rotation = Vector3(0, 0, -PI * 0.5)
	cam.fov = 32.0
	cam.near = 0.01
	cam.position = Vector3(0, 0.45, 0.95)

func _animals(kind: String) -> void:
	var W = load("res://scripts/wildlife.gd")
	var F = load("res://scripts/fauna.gd")
	var w = W.new() # nur für die Animation, nicht im Baum
	var poses := ["steht", "frisst", "läuft", "liegt", "Variante 1", "jung", "vorn", "hinten"]
	for i in poses.size():
		var a = W.Animal.new()
		a.kind = kind
		a.variant = 1 if i == 4 else (2 if i == 5 and kind != "wolf" else 0)
		F.build(a)
		a.head0 = a.head.position
		add_child(a)
		if i == 5:
			a.scl = 0.62
			a.scale = Vector3.ONE * 0.62
		a.position = Vector3((i % 4 - 1.5) * 1.85, 1.45 if i < 4 else 0.0, 0.0)
		var yaw: float = PI * 0.5 if i < 6 else (PI if i == 6 else 0.3)
		var idx := i
		items.append([a, func(an):
			an.heading = yaw + 0.25
			an.speed = 7.0 if idx == 2 else 0.0
			an.graze = idx == 1
			an.alert = 0.0
			an.look_t = 5.0
			an.lie = idx == 3
			w._animate(an, 0.03, 5.0)])
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.2
	cam.position = Vector3(0.25, 1.4, 8)

func _process(_dt: float) -> void:
	frames += 1
	for it: Array in items:
		(it[1] as Callable).call(it[0])
		if it[0].has_method("build_body"):
			it[0].animate(0.03, true)
	if frames == 50:
		get_viewport().get_texture().get_image().save_png(args.get("bild", "user://figur.png"))
		get_tree().quit()
