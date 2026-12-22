extends Node3D
## Spuren & Hinweise: Fußabdrücke (MultiMesh-Ringpuffer), Kadaver, Ast-Konstrukte, Kratzspuren, Unterschlupf.
## Foto-Beweise (photo_check), Untersuchen [E], Haarprobe, Gipsabdruck. Port von clues.js.

const MAX_PRINTS := 500

var list: Array = [] # {type, pos, node, name, desc, points, discovered, documented, ...}
var tracks := {} # id -> {documented, discovered, cast, x, z}
var next_track := 1
var fixed_clues := 0 # Spuren aus dem Startwert – nur die gibt es nach dem Laden wieder unter derselben Nummer
var fixed_tracks := 1
var prints: Array = [] # Index = Instanz: {x, y, z, heading, side, track, time} oder null
var print_head := 0
var print_mm: MultiMesh
var gprint_mm: MultiMesh # Abdrücke in der Wiese (plattgedrücktes Gras)
var grass_prints := {} # Graszelle (Vector2i, grass.gd CELL) -> Array[Vector2]: dort liegt das Gras platt
var seed_value := 777
var lair: Dictionary

var _wood: StandardMaterial3D
var _fur: StandardMaterial3D
var _flesh: StandardMaterial3D
var _bone: StandardMaterial3D
var _blood_mat: StandardMaterial3D

func _ready() -> void:
	G.clues = self
	print_mm = MultiMesh.new()
	print_mm.transform_format = MultiMesh.TRANSFORM_3D
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.3, 0.55)
	print_mm.mesh = pm
	print_mm.instance_count = MAX_PRINTS
	print_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = print_mm
	var m := StandardMaterial3D.new()
	m.albedo_texture = _footprint_tex()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-450, -50, -450), Vector3(900, 300, 900))
	add_child(mmi)
	# Abdrücke in der Wiese: niedergedrücktes, helles Gras statt Erde (gleicher Index wie print_mm)
	gprint_mm = MultiMesh.new()
	gprint_mm.transform_format = MultiMesh.TRANSFORM_3D
	gprint_mm.mesh = pm
	gprint_mm.instance_count = MAX_PRINTS
	gprint_mm.visible_instance_count = 0
	var gmi := MultiMeshInstance3D.new()
	gmi.multimesh = gprint_mm
	var gm := m.duplicate() as StandardMaterial3D
	gm.albedo_texture = _grass_print_tex()
	gmi.material_override = gm
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gmi.custom_aabb = mmi.custom_aabb
	add_child(gmi)
	_wood = _m(Color(0.29, 0.23, 0.16))
	_fur = _m(Color(0.42, 0.29, 0.19))
	_flesh = _m(Color(0.35, 0.09, 0.07))
	_bone = _m(Color(0.84, 0.8, 0.72))
	_blood_mat = StandardMaterial3D.new()
	_blood_mat.albedo_texture = _blood_tex()
	_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blood_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_blood_mat.roughness = 0.4
	reset(G.seed_value)

func _m(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m

static func _blob(img: Image, cx: float, cy: float, rx: float, ry: float, a: float, rot := 0.0, col := Color(0.11, 0.075, 0.045)) -> void:
	var r := maxf(rx, ry)
	for y in range(int(cy - r) - 1, int(cy + r) + 2):
		for x in range(int(cx - r) - 1, int(cx + r) + 2):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var p := Vector2(x - cx, y - cy).rotated(-rot)
			var d := sqrt(pow(p.x / rx, 2.0) + pow(p.y / ry, 2.0))
			if d >= 1.0:
				continue
			var k := a * (1.0 - smoothstep(0.7, 1.0, d))
			var old := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, maxf(old.a, k)) if k >= old.a else old)

## Fußabdruck auf Erde: lang und schmal, schmaler Mittelfuß, fünf lange Zehen mit Krallenspitzen (wie in Edwins Tagebuch).
## Heller aufgeworfener Rand um eine dunkle Mulde – sonst blieb im Pixelraster nur ein Fleck.
func _footprint_tex() -> ImageTexture:
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.36, 0.27, 0.17, 0.0))
	var parts := [[34, 52, 16, 15, 0.0], [39, 78, 8, 15, 0.1], [34, 104, 12, 14, 0.0],
		[11, 28, 3.8, 9, -0.35], [21, 18, 4.2, 10.5, -0.15], [32, 13, 4.2, 11, 0.0], [43, 15, 4.0, 10.5, 0.12], [53, 23, 3.6, 9, 0.35]]
	var rim := Color(0.4, 0.31, 0.2)
	for p in parts: # Rand zuerst, etwas größer
		_blob(img, p[0], p[1], p[2] + 3.0, p[3] + 3.0, 0.6, p[4], rim)
	var pit := Color(0.05, 0.04, 0.025)
	for p in parts:
		_blob(img, p[0], p[1], p[2], p[3], 0.95, p[4], pit)
	for c in [[8, 17, -0.35], [19, 6, -0.15], [32, 0, 0.0], [44, 3, 0.12], [56, 12, 0.35]]: # Krallen: dünne Kerben vor den Zehen
		for s in 6:
			var x := int(c[0] + sin(c[2]) * s)
			var y := int(c[1] + 4 - cos(c[2]) * s)
			if x >= 0 and y >= 0 and x < 64 and y < 128:
				img.set_pixel(x, y, Color(pit.r, pit.g, pit.b, 0.9))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Fußabdruck in der Wiese: Umriss aus umgeknickten, strohhellen Halmen (in Laufrichtung gelegt),
## Ballen und Zehen etwas dunkler (feuchte Erde schimmert durch)
func _grass_print_tex() -> ImageTexture:
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.62, 0.6, 0.36, 0.0))
	var shape := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	shape.fill(Color(0, 0, 0, 0))
	_blob(shape, 32, 78, 21, 42, 1.0)
	_blob(shape, 32, 108, 17, 16, 1.0)
	for t in [[14, 30, 7], [24, 22, 6], [34, 19, 6], [43, 22, 5.5], [51, 30, 5]]:
		_blob(shape, t[0], t[1], t[2] + 1.0, (t[2] + 1.0) * 1.2, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# Halme: kurze Striche, grob in Längsrichtung, abwechselnd stroh- und blassgrün
	for i in 260:
		var x := rng.randf_range(4, 60)
		var y := rng.randf_range(4, 124)
		if shape.get_pixel(int(x), int(y)).a < 0.5:
			continue
		var a := rng.randf_range(-0.45, 0.45) + (PI if rng.randf() < 0.2 else 0.0)
		var l := rng.randf_range(7, 16)
		var c := Color(0.78, 0.74, 0.46) if rng.randf() < 0.6 else Color(0.55, 0.62, 0.34)
		c = c * rng.randf_range(0.85, 1.1)
		for s in int(l):
			var px := int(x + sin(a) * s)
			var py := int(y - cos(a) * s)
			if px < 0 or py < 0 or px >= 64 or py >= 128:
				break
			var k := shape.get_pixel(px, py).a
			if k < 0.2:
				break
			img.set_pixel(px, py, Color(c.r, c.g, c.b, 0.95 * k))
	# Tiefster Druck (Ballen, Zehenspitzen): dunkle Erde dazwischen
	for t in [[32, 104, 9, 8], [32, 66, 10, 16], [14, 29, 3, 4], [24, 21, 3, 4], [34, 18, 3, 4]]:
		for y in range(t[1] - t[3], t[1] + t[3]):
			for x in range(t[0] - t[2], t[0] + t[2]):
				var d := Vector2(float(x - t[0]) / t[2], float(y - t[1]) / t[3]).length()
				if d < 1.0 and rng.randf() < 0.55 * (1.0 - d):
					img.set_pixel(x, y, Color(0.16, 0.12, 0.07, 0.9))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _blood_tex() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.24, 0.02, 0.015, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 26:
		var r := rng.randf_range(6, 24)
		var x := 64 + rng.randf_range(-35, 35)
		var y := 64 + rng.randf_range(-35, 35)
		for yy in range(int(y - r), int(y + r)):
			for xx in range(int(x - r), int(x + r)):
				if xx < 0 or yy < 0 or xx >= 128 or yy >= 128:
					continue
				var d := Vector2(xx - x, yy - y).length() / r
				if d < 1.0:
					var o := img.get_pixel(xx, yy)
					img.set_pixel(xx, yy, Color(0.24, 0.02, 0.015, maxf(o.a, 0.85 * (1.0 - d))))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ---------------- Erzeugung ----------------
func new_track() -> int:
	var id := next_track
	next_track += 1
	tracks[id] = {"documented": false, "discovered": false, "cast": false}
	return id

func add_footprint(x: float, z: float, heading: float, side: float, track := 0) -> void:
	if Terrain.in_lake(x, z, 0.2):
		return
	x += cos(heading) * 0.22 * side
	z += -sin(heading) * 0.22 * side
	var y := Terrain.height_at(x, z) + 0.025
	var n := Terrain.normal_at(x, z)
	var q := Quaternion(Vector3.UP, n) * Quaternion(Vector3.UP, heading)
	var b := Basis(q) * Basis.from_scale(Vector3(side, 1, 1))
	var i := print_head
	while prints.size() <= i:
		prints.append(null)
	if prints[i] != null and prints[i].get("grassy", false): # Ringpuffer: alter Abdruck fällt weg
		_grass_index(prints[i], false)
	var grassy := _is_grassy(x, z)
	var t := Transform3D(b, Vector3(x, y, z))
	var none := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	print_mm.set_instance_transform(i, none if grassy else t)
	gprint_mm.set_instance_transform(i, t if grassy else none)
	print_mm.visible_instance_count = maxi(print_mm.visible_instance_count, i + 1)
	gprint_mm.visible_instance_count = print_mm.visible_instance_count
	prints[i] = {"x": x, "y": y, "z": z, "heading": heading, "side": side, "track": track, "time": G.time - (0.0 if G.running else 30.0), "grassy": grassy}
	if grassy:
		_grass_index(prints[i], true)
	print_head = (i + 1) % MAX_PRINTS

## Steht hier dichtes Gras? (Wiese statt Waldboden/Weg)
func _is_grassy(x: float, z: float) -> bool:
	if G.world == null or G.world.grass == null:
		return false
	var w: float = G.world.grass.call("_grass_weight", x, z)
	return w > 0.45

## Abdruck in die Graszellen eintragen bzw. austragen (Gras darum liegt platt, grass.gd)
func _grass_index(p: Dictionary, add: bool) -> void:
	var pos := Vector2(p["x"], p["z"])
	var cell: float = 8.0 # grass.gd CELL
	var keys := {}
	for o in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]: # Wirkradius im Gras: 1 m
		keys[Vector2i(floori((pos.x + o.x) / cell), floori((pos.y + o.y) / cell))] = true
	for k in keys:
		var arr: Array = grass_prints.get(k, [])
		if add:
			arr.append(pos)
		else:
			arr.erase(pos)
		if arr.is_empty():
			grass_prints.erase(k)
		else:
			grass_prints[k] = arr
		if G.world and G.world.grass:
			G.world.grass.call("trample", k)

## Regen: Abdrücke älter als max_age Spielstunden verschwinden
func wash_prints(max_age: float) -> void:
	for i in prints.size():
		var p = prints[i]
		if p != null and G.time - p["time"] > max_age:
			print_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			gprint_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			if p.get("grassy", false):
				_grass_index(p, false)
			prints[i] = null

## Neue Welt: alle gesetzten Spuren entfernen und mit neuem Startwert verteilen
func reset(seed_v: int) -> void:
	for c in list:
		if c.get("node") != null:
			c["node"].queue_free()
	list = []
	tracks = {}
	next_track = 1
	prints = []
	print_head = 0
	print_mm.visible_instance_count = 0
	gprint_mm.visible_instance_count = 0
	for k in grass_prints.keys():
		if G.world and G.world.grass:
			G.world.grass.call("trample", k)
	grass_prints.clear()
	seed_value = seed_v
	_seed(seed_v)
	if G.creature:
		G.creature.track_id = new_track()

func _add_static(type: String, pos: Vector3, node: Node3D, extra := {}) -> Dictionary:
	var defs := {
		"carcass": [G.L("Gerissenes Reh", "Torn deer"), 2, G.L("Ein Reh, regelrecht zerrissen. Keine Bissspuren wie von Wölfen. Eher... als hätten Hände es auseinandergezogen.", "A deer, literally torn apart. No bite marks like from wolves. More like... hands pulled it apart.")],
		"sticks": [G.L("Ast-Konstrukt", "Branch structure"), 2, G.L("Dicke Äste, sorgfältig gegeneinander gestellt. Das war kein Sturm. Etwas markiert hier sein Revier.", "Thick branches, carefully leaned against each other. That was no storm. Something is marking its territory here.")],
		"scratch": [G.L("Kratzspuren", "Scratch marks"), 1, G.L("Tiefe Kratzer in der Rinde, fast drei Meter über dem Boden. Kein Bär reicht so hoch.", "Deep scratches in the bark, almost three metres above the ground. No bear reaches that high.")],
		"lair": [G.L("Unterschlupf", "Shelter"), 5, G.L("Ein Unterschlupf zwischen den Felsen. Knochen, ein Nest aus Zweigen, der Gestank von Aas. Hier schläft es.", "A shelter between the rocks. Bones, a nest of twigs, the stench of carrion. This is where it sleeps.")],
	}
	var d: Array = defs[type]
	var c := {"type": type, "pos": pos, "node": node, "name": d[0], "points": d[1], "desc": d[2], "discovered": false, "documented": false}
	c.merge(extra, true)
	list.append(c)
	return c

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _cyl(r1: float, r2: float, h: float, seg := 6) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r2
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 8
	s.rings = 4
	return s

func add_carcass(x: float, z: float, fresh := false) -> Dictionary:
	var y := Terrain.height_at(x, z)
	var g := Node3D.new()
	add_child(g)
	g.global_position = Vector3(x, y, z)
	g.rotation.y = randf() * TAU
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.4, 2.4)
	_mesh(g, pm, _blood_mat, Vector3(0, 0.03, 0), Vector3(0, randf() * TAU, 0))
	_mesh(g, _sphere(0.4), _fur, Vector3(0, 0.15, 0), Vector3.ZERO, Vector3(1.6, 0.45, 0.8))
	_mesh(g, _sphere(0.25), _flesh, Vector3(0.4, 0.12, 0.3), Vector3.ZERO, Vector3(1.2, 0.5, 1.0))
	for i in 5:
		var t := TorusMesh.new()
		t.inner_radius = 0.2
		t.outer_radius = 0.235
		t.rings = 10
		t.ring_segments = 4
		_mesh(g, t, _bone, Vector3(-0.3 + i * 0.13, 0.12, 0), Vector3(0, 0, PI * 0.5), Vector3(1, 1, 0.5))
	for i in 3:
		_mesh(g, _cyl(0.03, 0.025, 0.7, 5), _fur, Vector3(randf_range(-1.1, 1.1), 0.05, randf_range(-1.1, 1.1)), Vector3(PI * 0.5, 0, randf() * TAU))
	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = 0.12
	head.height = 0.35
	head.radial_segments = 6
	_mesh(g, head, _fur, Vector3(-1.0, 0.1, 0.5), Vector3(0, 0, PI * 0.5))
	var c := _add_static("carcass", Vector3(x, y + 0.3, z), g, {"fresh": fresh, "born": G.clock})
	if fresh:
		c["desc"] = G.L("Ein frisch gerissenes Reh. Das Blut ist noch warm. Es war gerade eben hier.", "A freshly killed deer. The blood is still warm. It was here just now.")
	return c

func add_sticks(x: float, z: float, rng: RandomNumberGenerator) -> void:
	var y := Terrain.height_at(x, z)
	var g := Node3D.new()
	add_child(g)
	g.global_position = Vector3(x, y, z)
	g.rotation.y = rng.randf() * TAU
	if rng.randf() < 0.5:
		# Zelt aus 7 Ästen, oben zusammengelehnt
		for i in 7:
			var ln := rng.randf_range(3.2, 4.4)
			var a := TAU * i / 7.0
			var base := Vector3(cos(a) * 0.75, -0.15, sin(a) * 0.75)
			var top := Vector3(0, ln * 0.92, 0)
			var mi := _mesh(g, _cyl(0.05, 0.08, ln, 5), _wood, (base + top) * 0.5)
			mi.basis = Basis(Quaternion(Vector3.UP, (top - base).normalized()))
	else:
		for r in [0.6, -0.6]:
			_mesh(g, _cyl(0.06, 0.1, 4.2, 5), _wood, Vector3(0, 1.7, 0), Vector3(0, 0, r))
		_mesh(g, _cyl(0.05, 0.06, 2.6, 5), _wood, Vector3(0, 2.6, 0), Vector3(0, 0, PI * 0.5))
	_add_static("sticks", Vector3(x, y + 1.5, z), g)

func add_scratch(t: Array, rng: RandomNumberGenerator) -> void:
	var g := Node3D.new()
	add_child(g)
	var tr: float = t[6] * 0.9
	g.global_position = Vector3(t[0], t[1], t[2])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.79, 0.7, 0.56)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var a := rng.randf() * TAU
	for i in 4:
		var off := (i - 1.5) * 0.06
		var q := QuadMesh.new()
		q.size = Vector2(0.035, 0.6)
		var aa := a + off * 3.0
		_mesh(g, q, mat, Vector3(sin(aa) * (tr + 0.02), 2.5 + i * 0.05, cos(aa) * (tr + 0.02)), Vector3(0, aa, 0.15))
	# Punkt auf der zerkratzten Rinde, nicht in der Stammmitte: dort traf der Sichtstrahl immer erst den Stamm, Fotos zählten nie
	_add_static("scratch", Vector3(t[0] + sin(a) * (tr + 0.3), t[1] + 2.2, t[2] + cos(a) * (tr + 0.3)), g)

func walk_trail(x: float, z: float, heading: float, steps: int, rng: RandomNumberGenerator) -> void:
	var id := new_track()
	var side := 1.0
	for i in steps:
		heading += rng.randf_range(-0.175, 0.175)
		x -= sin(heading) * 0.85
		z -= cos(heading) * 0.85
		if absf(x) > G.HALF - 20.0 or absf(z) > G.HALF - 20.0:
			break
		add_footprint(x, z, heading, side, id)
		side = -side

func _seed(seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var spot := func(min_camp: float) -> Vector2:
		for k in 200:
			var x := rng.randf_range(-330, 330)
			var z := rng.randf_range(-330, 330)
			if Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < min_camp:
				continue
			if Terrain.in_lake(x, z, 2.0) or Terrain.height_at(x, z) > 50.0:
				continue
			return Vector2(x, z)
		return Vector2.ZERO
	for i in 4:
		var p: Vector2 = spot.call(110.0)
		add_carcass(p.x, p.y)
	for i in 6:
		var p: Vector2 = spot.call(90.0)
		add_sticks(p.x, p.y, rng)
	var trees: Array = G.world.forest.trees.filter(func(t): return absf(t[0]) < 340.0 and absf(t[2]) < 340.0 and t[1] < 50.0)
	for i in 10:
		var t: Array = trees[rng.randi() % trees.size()]
		if Vector2(t[0] - G.CAMP.x, t[2] - G.CAMP.y).length() > 70.0:
			add_scratch(t, rng)
	# alte Trampelpfade aus der Höhle
	var lx: float = G.lair["x"]
	var lz: float = G.lair["z"]
	var to_c := atan2(lx, lz)
	var e := Vector2(lx - sin(to_c) * 9.0, lz - cos(to_c) * 9.0)
	for i in 4:
		var h := atan2(e.x, e.y) + rng.randf_range(-0.8, 0.8)
		walk_trail(e.x, e.y, h, 70 + rng.randi() % 60, rng)
	lair = _add_static("lair", Vector3(lx, Terrain.height_at(lx, lz) + 1.5, lz), null)
	fixed_clues = list.size()
	fixed_tracks = next_track

# ---------------- Abfragen ----------------
func _seen(origin: Vector3, dir: Vector3, p: Vector3, max_d: float, cone := 0.88) -> bool:
	var d3 := p - origin
	var d := d3.length()
	if d > max_d or d3.dot(dir) / d < cone:
		return false
	var lit: bool = G.night_factor() < 0.65 or d < 16.0 or (G.player.flash_on and d < 35.0)
	if not lit:
		return false
	return not G.creature.line_blocked(origin, p)

## Fotografiert: alle neu dokumentierten Spuren als [{text, points}]
func photo_check(origin: Vector3, dir: Vector3) -> Array:
	var res: Array = []
	for c in list:
		if c["documented"]:
			continue
		if _seen(origin, dir, c["pos"], 30.0 if c["type"] == "lair" else 16.0):
			c["documented"] = true
			c["discovered"] = true
			res.append({"text": G.L("Foto: %s" % c["name"], "Photo: %s" % c["name"]), "points": c["points"]})
	var done := {}
	for p in prints:
		if p == null:
			continue
		var tr = tracks.get(p["track"])
		if tr == null or tr["documented"] or done.has(p["track"]):
			continue
		if _seen(origin, dir, Vector3(p["x"], p["y"] + 0.1, p["z"]), 11.0, 0.85):
			tr["documented"] = true
			tr["discovered"] = true
			tr["x"] = p["x"]
			tr["z"] = p["z"]
			done[p["track"]] = true
			res.append({"text": G.L("Foto: riesige Fußspuren", "Photo: huge footprints"), "points": 1})
	return res

func interactables() -> Array:
	var out: Array = []
	var pp: Vector3 = G.player.global_position
	for c in list:
		if absf(c["pos"].x - pp.x) > 5.0 or absf(c["pos"].z - pp.z) > 5.0:
			continue
		var lbl := G.L("Kratzspuren untersuchen – Haarprobe nehmen", "Examine the scratch marks – take a hair sample") if c["type"] == "scratch" and not c.get("hair", false) else G.L("%s untersuchen" % c["name"], "Examine the %s" % c["name"].to_lower())
		out.append({"pos": c["pos"], "label": lbl, "use": inspect.bind(c)})
	var best = null
	var bd := 2.2
	for p in prints:
		if p == null:
			continue
		var d := Vector2(p["x"] - pp.x, p["z"] - pp.z).length()
		if d < bd:
			bd = d
			best = p
	if best != null:
		var tr = tracks.get(best["track"])
		var gips: int = G.items.counts["plaster"]
		var can_cast: bool = tr != null and not tr["cast"] and gips > 0
		out.append({"pos": Vector3(best["x"], best["y"], best["z"]),
			"label": G.L("Gipsabdruck nehmen (Gips: %d)" % gips, "Make a plaster cast (plaster: %d)" % gips) if can_cast else G.L("Fußabdruck untersuchen", "Examine the footprint"),
			"use": inspect_print.bind(best, can_cast)})
	return out

func inspect(c: Dictionary) -> void:
	c["discovered"] = true
	var extra := "" if c["documented"] else G.L(" (Mit der Kamera [2] fotografieren, um es als Beweis zu sichern.)", " (Photograph it with the camera [2] to secure it as evidence.)")
	G.note(c["desc"] + extra, 9)
	if c["type"] == "scratch" and not c.get("hair", false):
		c["hair"] = true
		Sfx.play2d("click", -8.0)
		G.add_evidence(G.L("Haarprobe von einem Kratzbaum – schwarz, borstig, fast 20 cm lang", "Hair sample from a scratched tree – black, bristly, almost 20 cm long"), 2)

func inspect_print(p: Dictionary, cast := false) -> void:
	var tr = tracks.get(p["track"])
	if cast and tr != null and not tr["cast"] and G.items.counts["plaster"] > 0:
		tr["cast"] = true
		tr["discovered"] = true
		tr["x"] = p["x"]
		tr["z"] = p["z"]
		G.items.counts["plaster"] -= 1
		Sfx.place_snd()
		G.add_evidence(G.L("Gipsabdruck eines Fußabdrucks (48 cm, fünf Zehen)", "Plaster cast of a footprint (48 cm, five toes)"), 3)
		return
	var age: float = G.time - p["time"]
	var fresh := G.L("Ganz frisch.", "Very fresh.") if age < 1.0 else (G.L("Ein paar Stunden alt.", "A few hours old.") if age < 6.0 else G.L("Schon älter, die Ränder sind verwischt.", "Older, the edges are blurred."))
	var dir := G.compass_name(rad_to_deg(-p["heading"]))
	if tr != null:
		tr["discovered"] = true
		tr["x"] = p["x"]
		tr["z"] = p["z"]
	var txt := G.L("Ein Fußabdruck, fast 50 cm lang. Fünf Zehen, tief eingedrückt. %s Die Spur führt nach %s." % [fresh, dir], "A footprint, almost 50 cm long. Five toes, pressed in deep. %s The trail leads %s." % [fresh, dir])
	if tr != null and not tr["documented"]:
		txt += G.L(" [Foto = Beweis]", " [photo = evidence]")
	G.note(txt, 9)

func _process(_dt: float) -> void:
	for c in list:
		if c["type"] == "carcass" and c.get("fresh", false) and G.clock - c["born"] > 240.0:
			c["fresh"] = false
			c["desc"] = G.L("Ein Reh, regelrecht zerrissen. Keine Bissspuren wie von Wölfen. Eher... als hätten Hände es auseinandergezogen.", "A deer, literally torn apart. No bite marks like from wolves. More like... hands pulled it apart.")

## Karte: entdeckte Spuren
func map_markers() -> Array:
	var m: Array = []
	for c in list:
		if c["discovered"]:
			m.append({"x": c["pos"].x, "z": c["pos"].z, "type": c["type"], "documented": c["documented"]})
	for id in tracks:
		var t: Dictionary = tracks[id]
		if t["discovered"] and t.has("x"):
			m.append({"x": t["x"], "z": t["z"], "type": "print", "documented": t["documented"]})
	return m
