extends Node3D
## Gras (Büschel aus Foto-Halmen, CC0 grass_medium_02) und Farne (CC0 fern_02) in Zellen um den Spieler.
## Je Zelle werden die Instanzdaten einmal berechnet und zwischengespeichert; bei Zellwechsel neu zusammengesetzt.

const CELL := 8.0
var radius := 34.0 # Grasstufe (Grafik)
var per_m2 := 1.3 # Büschel je m² auf voller Wiese
var fern_r := 40.0
var clump_meshes: Array[ArrayMesh] = []
var fern_meshes: Array[Mesh] = []
var grass_mmi: Array[MultiMeshInstance3D] = []
var fern_mmi: Array[MultiMeshInstance3D] = []
var cache := {} # Vector2i -> Array[PackedFloat32Array] (je Variante)
var fcache := {}
var hcache := {} # Vector2i -> Array[PackedFloat32Array]: jedes zweite Büschel (äußerer Ring)
var _pending: Array[Vector2i] = [] # vorab zu berechnende Zellen (in kleinen Portionen je Bild)
var _cell := Vector2i(999999, 0)
var grass_mat: ShaderMaterial
var fern_mat: ShaderMaterial

func _ready() -> void:
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/foliage_noaa.gdshader")
	grass_mat.set_shader_parameter("tex", load("res://assets/models/grass_medium_02/textures/grass_medium_02_diff_1k.jpg"))
	grass_mat.set_shader_parameter("lum_alpha", true)
	grass_mat.set_shader_parameter("alpha_cut", 0.4)
	grass_mat.set_shader_parameter("wind", 0.6)
	grass_mat.set_shader_parameter("wind_height", 0.9)
	grass_mat.set_shader_parameter("tint", Color(0.44, 0.74, 0.3))
	grass_mat.set_shader_parameter("light_gain", 0.6)
	grass_mat.set_shader_parameter("translucency", 0.3)
	grass_mat.set_shader_parameter("base_dark", 0.55)
	grass_mat.set_shader_parameter("fade", 8.0)
	grass_mat.set_shader_parameter("use_canopy", true)
	fern_mat = ShaderMaterial.new()
	fern_mat.shader = load("res://shaders/foliage.gdshader")
	fern_mat.set_shader_parameter("use_canopy", true)
	fern_mat.set_shader_parameter("tex", load("res://assets/models/fern_02/textures/fern_02_diff_1k.jpg"))
	fern_mat.set_shader_parameter("alpha_cut", 0.0)
	fern_mat.set_shader_parameter("wind", 0.25)
	fern_mat.set_shader_parameter("wind_height", 1.0)
	fern_mat.set_shader_parameter("tint", Color(0.7, 0.95, 0.52)) # sattgrünes Unterholz
	fern_mat.set_shader_parameter("fade", 6.0)
	fern_mat.set_shader_parameter("light_gain", 0.75)
	for i in 4:
		clump_meshes.append(_clump(300 + i))
	var ps: PackedScene = load("res://assets/models/fern_02/fern_02_1k.gltf")
	var inst := ps.instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		fern_meshes.append((mi as MeshInstance3D).mesh)
	inst.free()
	for m in clump_meshes:
		grass_mmi.append(_mmi(m, grass_mat, false))
	for m in fern_meshes:
		fern_mmi.append(_mmi(m, fern_mat, true))
	set_quality(G.settings["quality"])

func _mmi(mesh: Mesh, mat: Material, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi

func set_quality(q: String) -> void:
	radius = {"niedrig": 22.0, "mittel": 32.0, "hoch": 42.0, "ultra": 48.0}[q]
	per_m2 = {"niedrig": 1.3, "mittel": 2.4, "hoch": 3.1, "ultra": 3.4}[q]
	fern_r = {"niedrig": 25.0, "mittel": 38.0, "hoch": 48.0, "ultra": 60.0}[q]
	grass_mat.set_shader_parameter("lod_far", radius)
	fern_mat.set_shader_parameter("lod_far", fern_r)
	hcache.clear()
	_pending.clear()
	cache.clear()
	fcache.clear()
	_cell = Vector2i(999999, 0)

## ein Büschel aus ~9 gebogenen Halmen (je 4 Segmente)
func _clump(seed_v: int) -> ArrayMesh:
	# 3 gekreuzte, leicht gebogene Karten; jede zeigt einen Ausschnitt des Halm-Atlas (mehrere Halme).
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a0 := rng.randf() * TAU
	for b in 4:
		var a := a0 + b * PI / 4.0 + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0, sin(a))
		var bend := Vector3(-dir.z, 0, dir.x) * rng.randf_range(-0.18, 0.18)
		var h := rng.randf_range(0.5, 0.88)
		var w := rng.randf_range(0.65, 0.95)
		var u0 := rng.randf_range(0.0, 0.45)
		var u1 := u0 + 0.55
		var v0 := 0.03
		var v1 := 0.91
		var segs := 3
		for s in segs:
			var f0 := float(s) / segs
			var f1 := float(s + 1) / segs
			var p0 := Vector3.UP * h * f0 + bend * f0 * f0
			var p1 := Vector3.UP * h * f1 + bend * f1 * f1
			var c0 := Color.WHITE * lerpf(0.5, 1.0, f0)
			var c1 := Color.WHITE * lerpf(0.5, 1.0, f1)
			var va := v1 + (v0 - v1) * f0
			var vb := v1 + (v0 - v1) * f1
			var n := (Vector3.UP * 0.7 + bend.normalized() * 0.3).normalized() if bend.length() > 0.01 else Vector3.UP
			var l0 := p0 - dir * w * 0.5
			var r0 := p0 + dir * w * 0.5
			var l1 := p1 - dir * w * 0.5
			var r1 := p1 + dir * w * 0.5
			for v in [[l0, Vector2(u0, va), c0], [r0, Vector2(u1, va), c0], [l1, Vector2(u0, vb), c1], [r0, Vector2(u1, va), c0], [r1, Vector2(u1, vb), c1], [l1, Vector2(u0, vb), c1]]:
				st.set_color(v[2])
				st.set_normal(n)
				st.set_uv(v[1])
				st.add_vertex(v[0])
	return st.commit()

func _grass_weight(x: float, z: float) -> float:
	var d := Terrain.forest_density(x, z)
	var w := lerpf(1.0, 0.22, smoothstep(0.3, 0.85, d))
	if Terrain.road_dist(x, z) < 2.6:
		return 0.0
	for c in Terrain.clear_spots:
		if Vector2(x - c.x, z - c.y).length() < c.z:
			return 0.0
	var dt := Terrain.trail_dist(x, z)
	if dt < 0.8:
		return 0.0
	if dt < 1.6:
		w *= 0.35
	var dc := Vector2(x - G.CAMP.x, z - G.CAMP.y).length()
	if dc < 8.0:
		return 0.0
	if dc < 45.0:
		w = maxf(w, 0.9)
	if dc < 16.0:
		w *= 0.75
	if Vector2(x - G.HUT.x, z - G.HUT.y).length() < 7.0:
		return 0.0
	if Terrain.height_at(x, z) < G.WATER + 0.15:
		return 0.0
	if Terrain.slope_at(x, z) > 0.9:
		w *= 0.3
	return w

func _cell_data(key: Vector2i) -> Array:
	if cache.has(key):
		return cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var out: Array = []
	for i in clump_meshes.size():
		out.append(PackedFloat32Array())
	var n := int(CELL * CELL * per_m2)
	var steps: Array = G.clues.grass_prints.get(key, []) if G.clues else [] # Fußabdrücke: Gras liegt platt
	for i in n:
		var x := (key.x + rng.randf()) * CELL
		var z := (key.y + rng.randf()) * CELL
		if rng.randf() > _grass_weight(x, z):
			continue
		var y := Terrain.height_at(x, z)
		# großflächige Flecken: sattgrün/hoch gegen gelbgrün/niedrig (wie natürliche Wiese)
		var pn := clampf(0.5 + 0.3 * sin(x * 0.083 + z * 0.031) + 0.25 * sin(z * 0.071 - x * 0.047 + 1.3), 0.0, 1.0)
		# kleine Flecken (5–10 m): kurz abgefressen und lückig gegen hohe Horste – sonst stand die Wiese wie ein Maisfeld
		var pt := clampf(0.5 + 0.35 * sin(x * 0.29 + z * 0.17) * sin(z * 0.23 - x * 0.11 + 2.0) + 0.25 * sin(x * 0.61 - z * 0.43), 0.0, 1.0)
		if pt < 0.3 and rng.randf() < 0.45 * (1.0 - pt / 0.3):
			continue
		var hs := lerpf(0.42, 1.05, smoothstep(0.15, 0.85, pt)) * rng.randf_range(0.7, 1.2)
		var s := rng.randf_range(0.7, 1.2) * lerpf(1.15, 0.8, pn)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * hs, s))
		var dry := rng.randf_range(0.0, 1.0)
		dry = dry * dry * 0.55 # meist grün, einzelne goldene Büschel
		dry = minf(1.0, dry + (1.0 - pt) * 0.3) # kurze Flecken gelblicher
		var c := Color(0.92, 1.0, 0.92).lerp(Color(1.2, 1.04, 0.6), dry).lerp(Color(1.1, 1.06, 0.68), pn * 0.55) * rng.randf_range(0.85, 1.1)
		var flat := 0.0
		for sp in steps:
			flat = maxf(flat, 1.0 - smoothstep(0.45, 1.0, (sp as Vector2).distance_to(Vector2(x, z))))
		if flat > 0.0: # niedergetreten: flach, breit, heller (Büschel reichen ~0,5 m über ihre Mitte hinaus)
			b = b * Basis.from_scale(Vector3(1.0 + flat * 0.3, 1.0 - flat * 0.88, 1.0 + flat * 0.3))
			c = c.lerp(Color(1.3, 1.2, 0.72), flat * 0.65)
		out[rng.randi() % out.size()].append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, x, b.x.y, b.y.y, b.z.y, y, b.x.z, b.y.z, b.z.z, z, c.r, c.g, c.b, 1.0]))
	cache[key] = out
	var half: Array = []
	for a in out:
		half.append((a as PackedFloat32Array).slice(0, (a.size() / 32) * 16))
	hcache[key] = half
	return out

func _fern_data(key: Vector2i) -> Array:
	if fcache.has(key):
		return fcache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 99
	var out: Array = []
	for i in fern_meshes.size():
		out.append(PackedFloat32Array())
	for i in 7:
		var x := (key.x + rng.randf()) * CELL
		var z := (key.y + rng.randf()) * CELL
		var d := Terrain.forest_density(x, z)
		if rng.randf() > smoothstep(0.2, 0.7, d) * 0.85:
			continue
		if Terrain.road_dist(x, z) < 3.5 or Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 20.0:
			continue
		var y := Terrain.height_at(x, z) - 0.05
		var s := rng.randf_range(0.9, 1.7)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		var c := Color(1, 1, 1).lerp(Color(1.25, 1.0, 0.6), rng.randf_range(0.0, 0.35)) * rng.randf_range(0.8, 1.1)
		out[rng.randi() % out.size()].append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, x, b.x.y, b.y.y, b.z.y, y, b.x.z, b.y.z, b.z.z, z, c.r, c.g, c.b, 1.0]))
	fcache[key] = out
	return out

func refresh(pos: Vector3, force := false) -> void:
	var cell := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	if cell == _cell and not force:
		return
	_cell = cell
	var bufs: Array = []
	for i in clump_meshes.size():
		bufs.append(PackedFloat32Array())
	var fb: Array = []
	for i in fern_meshes.size():
		fb.append(PackedFloat32Array())
	var r := int(ceil(radius / CELL))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if Vector2(dx, dz).length() * CELL > radius + CELL:
				continue
			var key := cell + Vector2i(dx, dz)
			var d := _cell_data(key)
			if Vector2(dx, dz).length() * CELL > radius * 0.55: # außen nur jedes zweite Büschel
				d = hcache[key]
			for i in d.size():
				bufs[i].append_array(d[i])
	var rf := int(ceil(fern_r / CELL))
	for dz in range(-rf, rf + 1):
		for dx in range(-rf, rf + 1):
			if Vector2(dx, dz).length() * CELL > fern_r + CELL:
				continue
			var d := _fern_data(cell + Vector2i(dx, dz))
			for i in d.size():
				fb[i].append_array(d[i])
	for i in grass_mmi.size():
		_fill(grass_mmi[i].multimesh, bufs[i])
	for i in fern_mmi.size():
		_fill(fern_mmi[i].multimesh, fb[i])
	# Zwischenspeicher begrenzen: nur weit entfernte Zellen verwerfen
	if cache.size() > 1600:
		var lim := (maxf(radius, fern_r) / CELL + 6.0)
		for k in cache.keys():
			if Vector2(k - cell).length() > lim:
				cache.erase(k)
				hcache.erase(k)
		for k in fcache.keys():
			if Vector2(k - cell).length() > lim:
				fcache.erase(k)
	# Ring um den Sichtbereich vorab berechnen (nächste Zellen zuerst), damit beim Weitergehen nichts stockt
	_pending.clear()
	var rr := int(ceil(maxf(radius, fern_r) / CELL)) + 3
	var want: Array = []
	for dz in range(-rr, rr + 1):
		for dx in range(-rr, rr + 1):
			var k := cell + Vector2i(dx, dz)
			if Vector2(dx, dz).length() <= rr and (not cache.has(k) or not fcache.has(k)):
				want.append([Vector2(dx, dz).length(), k])
	want.sort_custom(func(a, b): return a[0] > b[0])
	for w in want:
		_pending.append(w[1])

## Fußabdruck in Zelle key (clues.gd): Zelle neu berechnen, sichtbare Zellen gesammelt neu füllen
var _trample_dirty := false
var _trample_t := 0.0
func trample(key: Vector2i) -> void:
	if not cache.has(key):
		return
	cache.erase(key)
	hcache.erase(key)
	if Vector2(key - _cell).length() * CELL <= radius + CELL:
		_trample_dirty = true

## Zwischenspeicher verwerfen (z. B. nach neuen Freiflächen) und neu füllen
func invalidate() -> void:
	cache.clear()
	hcache.clear()
	_pending.clear()
	if G.player:
		refresh(G.player.global_position, true)

func _fill(mm: MultiMesh, buf: PackedFloat32Array) -> void:
	var n := buf.size() / 16
	mm.instance_count = n
	if n > 0:
		mm.buffer = buf

func _process(_dt: float) -> void:
	if G.player:
		var t0 := Time.get_ticks_usec()
		_trample_t -= _dt
		if _trample_dirty and _trample_t <= 0.0: # höchstens 2× pro Sekunde
			_trample_dirty = false
			_trample_t = 0.5
			refresh(G.player.global_position, true)
		refresh(G.player.global_position)
		G.perf_add("gras", Time.get_ticks_usec() - t0)
		# Vorausberechnung mit Zeitbudget je Bild
		var t1 := Time.get_ticks_usec()
		while not _pending.is_empty() and Time.get_ticks_usec() - t1 < 1500:
			var k: Vector2i = _pending.pop_back()
			_cell_data(k)
			_fern_data(k)
		G.perf_add("gras_vorab", Time.get_ticks_usec() - t1)

