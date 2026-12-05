extends Node3D
## Krähenschwärme (Port von birds.js): picken auf Lichtungen, fliegen krächzend auf, wenn das Biest
## (oder der Spieler) kommt – ein Warnzeichen. Alle Vögel in 3 MultiMeshes (Körper, linker/rechter Flügel).

const MAX_BIRDS := 40
var flocks: Array = [] # {c, dest, state, t, t0, birds, orbit, dir, caw_t}
var mm_body: MultiMesh
var mm_wl: MultiMesh
var mm_wr: MultiMesh
var _noted := false

func _ready() -> void:

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.04, 0.04, 0.05)
	mat.roughness = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := PrismMesh.new() # spitz nach vorn: Schnabel/Kopf
	body.size = Vector3(0.16, 0.44, 0.15)
	var wing := _wing_mesh()
	mm_body = _mm(body, mat)
	mm_wl = _mm(wing, mat)
	mm_wr = _mm(wing, mat)
	reset()

func _mm(mesh: Mesh, mat: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = MAX_BIRDS
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm

## Flügel: Trapez von der Schulter (x=0) nach außen (+x), Handschwingen gefingert
func _wing_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(0, 0, -0.08), Vector3(0.46, 0, -0.03), Vector3(0.48, 0, 0.1), Vector3(0, 0, 0.13)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[i])
	for k in 3: # Finger
		var x := 0.38 + k * 0.04
		for v in [Vector3(x, 0, 0.0), Vector3(x + 0.14, 0, 0.03 + k * 0.04), Vector3(x, 0, 0.07)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()

func reset() -> void:
	flocks.clear()
	for i in 3:
		spawn_flock(true)

func _pp() -> Vector3:
	return G.player.global_position if G.player else Vector3.ZERO

## Lichtung suchen (wenig Wald, kein See, nicht am Camp)
func spawn_flock(initial := false) -> void:
	var pp := _pp()
	for tries in 40:
		var a := randf() * TAU
		var r := randf_range(60, 200) if initial else randf_range(150, 300)
		var x := pp.x + sin(a) * r
		var z := pp.z + cos(a) * r
		if absf(x) > G.HALF - 30.0 or absf(z) > G.HALF - 30.0:
			continue
		if Terrain.forest_density(x, z) > 0.35 or Terrain.in_lake(x, z, 4.0):
			continue
		if Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 50.0:
			continue
		var c := Vector3(x, Terrain.height_at(x, z), z)
		var f := {"c": c, "dest": c, "state": "ground", "t": 0.0, "t0": 1.0, "birds": [], "orbit": randf() * TAU,
			"dir": 1.0 if randf() < 0.5 else -1.0, "caw_t": randf_range(3, 7)}
		for i in randi_range(6, 11):
			var bx := x + randf_range(-5, 5)
			var bz := z + randf_range(-5, 5)
			f["birds"].append({"pos": Vector3(bx, Terrain.height_at(bx, bz), bz), "vel": Vector3.ZERO, "yaw": randf() * TAU,
				"flap": randf() * 6.0, "hop": 0.0, "peck": randf() * 3.0, "off_a": randf() * TAU, "off_r": randf_range(2, 7),
				"off_h": randf_range(-3, 3), "landed": true})
		flocks.append(f)
		return

## Aufscheuchen: weg von der Störung, neuer Landeplatz 120–200 m weiter
func take_off(f: Dictionary, from: Vector3, by_creature := false) -> void:
	var c: Vector3 = f["c"]
	var away := atan2(c.x - from.x, c.z - from.z)
	var tx := clampf(c.x + sin(away) * randf_range(120, 200), -G.HALF + 30.0, G.HALF - 30.0)
	var tz := clampf(c.z + cos(away) * randf_range(120, 200), -G.HALF + 30.0, G.HALF - 30.0)
	f["dest"] = Vector3(tx, Terrain.height_at(tx, tz), tz)
	f["state"] = "fly"
	f["t"] = randf_range(25, 45)
	f["t0"] = f["t"]
	for b in f["birds"]:
		b["vel"] = Vector3(sin(away) * randf_range(3, 5) + randf_range(-1, 1), randf_range(4, 6), cos(away) * randf_range(3, 5) + randf_range(-1, 1))
		b["landed"] = false
	var p := c + Vector3.UP * 2.0
	Sfx.wings(p)
	Sfx.caw(p)
	get_tree().create_timer(randf_range(0.6, 1.1)).timeout.connect(func(): Sfx.caw(p))
	get_tree().create_timer(randf_range(1.6, 2.4)).timeout.connect(func(): Sfx.caw(p + Vector3.UP * 15.0))
	f["caw_t"] = randf_range(2, 4)
	if by_creature and not _noted and c.distance_to(_pp()) < 160.0:
		_noted = true
		get_tree().create_timer(1.5).timeout.connect(func(): G.note(G.L("Krähen fliegen kreischend auf. Irgendetwas hat sie aufgeschreckt – und du warst es nicht.", "Crows burst up, screeching. Something startled them – and it wasn't you."), 7, true))

## Von außen (Schuss, Leuchtfackel …): alle Schwärme im Umkreis aufscheuchen
func scare(pos: Vector3, r: float) -> void:
	for f in flocks:
		if f["state"] == "ground" and Vector2(f["c"].x - pos.x, f["c"].z - pos.z).length() < r:
			take_off(f, pos)

func _process(dt: float) -> void:
	if not G.running or G.paused or G.player == null:
		return
	var pp := _pp()
	var cr = G.creature
	for f in flocks.duplicate():
		var c: Vector3 = f["c"]
		var pd := Vector2(c.x - pp.x, c.z - pp.z).length()
		if f["state"] == "ground":
			var cd: float = Vector2(c.x - cr.global_position.x, c.z - cr.global_position.z).length() if cr != null and cr.alive else 999.0
			var p_r: float = 30.0 if G.player.noise >= 1.0 else (8.0 if G.player.crouching else 15.0)
			if cd < 55.0:
				take_off(f, cr.global_position, true)
			elif pd < p_r:
				take_off(f, pp)
			elif pd > 360.0:
				flocks.erase(f)
				spawn_flock()
				continue
			f["caw_t"] -= dt
			if f["caw_t"] < 0.0:
				f["caw_t"] = randf_range(3, 7)
				if pd < 140.0:
					Sfx.caw(c + Vector3.UP)
		else:
			f["t"] -= dt
			f["orbit"] += f["dir"] * dt * 0.35
			f["caw_t"] -= dt
			if f["caw_t"] < 0.0:
				f["caw_t"] = randf_range(2, 5)
				Sfx.caw(f["birds"][0]["pos"])
			var landed := 0
			var dest: Vector3 = f["dest"]
			var k := clampf(1.0 - f["t"] / f["t0"], 0.0, 1.0)
			var center: Vector3 = c.lerp(dest, k) + Vector3.UP * 18.0
			for b in f["birds"]:
				if b["landed"]:
					landed += 1
					continue
				var tgt: Vector3
				if f["t"] > 0.0:
					var a: float = f["orbit"] + b["off_a"]
					tgt = center + Vector3(sin(a) * b["off_r"], b["off_h"], cos(a) * b["off_r"])
				else:
					var lx: float = dest.x + sin(b["off_a"]) * b["off_r"] * 0.7
					var lz: float = dest.z + cos(b["off_a"]) * b["off_r"] * 0.7
					tgt = Vector3(lx, Terrain.height_at(lx, lz), lz)
				var to: Vector3 = tgt - b["pos"]
				if f["t"] <= 0.0 and to.length() < 0.6:
					b["pos"] = tgt
					b["vel"] = Vector3.ZERO
					b["landed"] = true
					landed += 1
					continue
				b["vel"] += to.normalized() * 12.0 * dt
				b["vel"] = b["vel"].limit_length(9.0 if to.length() > 6.0 else maxf(1.5, to.length() * 1.5))
				b["pos"] += b["vel"] * dt
				var gy := Terrain.height_at(b["pos"].x, b["pos"].z)
				if b["pos"].y < gy:
					b["pos"].y = gy
				if Vector2(b["vel"].x, b["vel"].z).length() > 0.3:
					b["yaw"] = atan2(b["vel"].x, b["vel"].z)
			if f["t"] <= 0.0 and landed == f["birds"].size():
				f["state"] = "ground"
				f["c"] = dest
	_write(dt)

func _write(dt: float) -> void:
	var n := 0
	for f in flocks:
		for b in f["birds"]:
			if n >= MAX_BIRDS:
				break
			var flying: bool = not b["landed"]
			var y_off := 0.08
			var pitch := 0.0
			var flap_a := -1.35 # angelegt
			if flying:
				b["flap"] += dt * 11.0
				flap_a = sin(b["flap"]) * 0.9 if b["vel"].y > -1.0 else 0.15
			else:
				b["peck"] -= dt
				if b["peck"] < 0.0:
					b["peck"] = randf_range(0.5, 2.5)
					if randf() < 0.3:
						b["hop"] = 0.25
						b["yaw"] += randf_range(-1, 1)
				b["hop"] = maxf(0.0, b["hop"] - dt)
				y_off += sin(b["hop"] / 0.25 * PI) * 0.12 if b["hop"] > 0.0 else 0.0
				pitch = 0.5 if b["peck"] < 0.25 else 0.0
			var basis := Basis(Vector3.UP, b["yaw"] + PI) * Basis(Vector3.RIGHT, -PI * 0.5 + pitch)
			var xf := Transform3D(basis, b["pos"] + Vector3.UP * y_off)
			mm_body.set_instance_transform(n, xf)
			var wb := Basis(Vector3.UP, b["yaw"] + PI)
			var wo: Vector3 = b["pos"] + Vector3.UP * (y_off + 0.03)
			mm_wl.set_instance_transform(n, Transform3D(wb * Basis(Vector3.FORWARD, flap_a) * Basis.from_scale(Vector3(1, 1, 1)), wo + wb * Vector3(0.05, 0, 0)))
			mm_wr.set_instance_transform(n, Transform3D(wb * Basis(Vector3.FORWARD, -flap_a) * Basis.from_scale(Vector3(-1, 1, 1)), wo + wb * Vector3(-0.05, 0, 0)))
			n += 1
	mm_body.visible_instance_count = n
	mm_wl.visible_instance_count = n
	mm_wr.visible_instance_count = n
