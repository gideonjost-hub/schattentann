extends Node3D
## Wald: Bäume verteilen, nahe Bäume (LOD 0) laufend um den Spieler sammeln, ferne (LOD 1) als feste 100-m-Blöcke.
## Überblendung bei NEAR_R (gerastert im Shader). Stämme als Kollider (Ebene 2), Abfragen für KI.

const NEAR_R := 55.0 # bis hier nahe Bäume
const MID_R := 80.0 # ab hier Fernansicht (gebackene echte Tanne, LOD 2)
const GATHER_R := 67.0 # so weit werden nahe Bäume gesammelt (mit Überblendzone)
const CHUNK := 100.0
const CELL := 25.0 # Raster für Abfragen

## Baumtypen: 0..2 Fichte (3 Varianten), 3..4 Kiefer (2 Varianten), 5 Laubbaum, 6 Birke (Laubfarbe je Instanz)
## Laubbäume und Birken mit Ballenkronen; Mischwald hell um Camp/See/Wiesen, zur Höhle des Biests
## und zu den Randhügeln hin immer mehr Fichten (die Stimmung kippt, wo es wohnt).
const Look := preload("res://scripts/look.gd")
const P := "res://assets/textures/painted/"
const NOAA := preload("res://shaders/foliage_noaa.gdshader")
const FAR_IMG := ["far_fir_0", "far_fir_1", "far_fir_2", "far_pine_0", "far_pine_1", "far_oak", "far_birch"]
const FAR_ASPECT := [0.6, 0.6, 0.6, 0.6, 0.6, 0.8, 0.5]
const T_OAK := 5
const T_BIRCH := 6
const BLOB_VAL := 0.6 # Helligkeit der Ballenkronen (Instanzfarbe × Eckfarbe × das)
const BLOB_GAIN := 0.75 # Sonnenlicht auf Ballenkronen
const NEEDLE_GAIN := 0.5 # Sonnenlicht auf Fichte/Kiefer (hellere Grundfarbe, damit der Schatten nicht schwarz wird)
## Laub (Oktober): kräftiges Grün gemischt mit Herbstfarben (Ocker, Rost, Gold – dunkler als reines Orange, sonst lachsfarben im Nebel)
const LEAF := [Color(0.62, 0.45, 0.16), Color(0.52, 0.27, 0.1), Color(0.42, 0.17, 0.09), Color(0.66, 0.54, 0.2), Color(0.38, 0.42, 0.15),
	Color(0.27, 0.36, 0.14), Color(0.5, 0.36, 0.14)]
const BIRCH_LEAF := [Color(0.7, 0.58, 0.18), Color(0.62, 0.5, 0.16), Color(0.74, 0.62, 0.24), Color(0.44, 0.46, 0.17)]
var near_meshes: Array[ArrayMesh] = []
var far_meshes: Array[ArrayMesh] = []
var far2_meshes: Array[ArrayMesh] = []
var near_mmi: Array[MultiMeshInstance3D] = []
var trees: Array = [] # [x, y, z, scale, rot, type, r, tint]
var tree_buf: Array[PackedFloat32Array] = [] # vorberechnete 16 Floats je Baum
var grid := {} # Vector2i -> Array[int] (Baum-Indizes)
var colliders := {} # Vector2i -> Array[Vector3] (x, z, r) für KI-Ausweichen
var _last_gather := Vector3(1e9, 0, 1e9)
var mat_needle: ShaderMaterial
var mat_pine: ShaderMaterial
var mat_blob: ShaderMaterial # Ballenkronen (Laubbaum, Birke): ohne Textur, Farbe aus Eckfarben × Instanzfarbe
var mat_birch_bark: ShaderMaterial
var far_mmi: Array[MultiMeshInstance3D] = []
var far2_mmi: Array[MultiMeshInstance3D] = []

## Sichtweite der fernen Bäume je Grafikstufe (Nebel verdeckt den Rand)
func set_quality(q: String) -> void:
	var r: float = {"niedrig": 230.0, "mittel": 330.0, "hoch": 480.0, "ultra": 650.0}[q]
	# dichter Tagesnebel (Retro): dahinter ist ohnehin nichts mehr zu sehen (exp(-4.5) ≈ 1 %)
	var fog: float = Look.dn(G.look.get("fog", [0.0, 0.0]), 0.0)
	if fog > 0.0:
		r = maxf(minf(r, 4.5 / fog), MID_R + 40.0)
	# Blöcke (100 m, halbe Diagonale ~71 m) nur zeichnen, wo ihre LOD-Stufe vorkommen kann
	for m in far_mmi:
		m.visibility_range_end = minf(MID_R + 75.0, r)
	for m in far2_mmi:
		m.visibility_range_begin = MID_R - 75.0
		m.visibility_range_end = r
		m.visibility_range_end_margin = 30.0
		m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
var mat_bark: ShaderMaterial

func _ready() -> void:
	var T := "res://assets/textures/pine_bark/pine_bark_"
	mat_bark = ShaderMaterial.new()
	mat_bark.shader = load("res://shaders/bark.gdshader")
	mat_bark.set_shader_parameter("albedo_tex", load(T + "Diffuse_1k.jpg"))
	mat_bark.set_shader_parameter("normal_tex", load(T + "nor_gl_1k.jpg"))
	mat_bark.set_shader_parameter("uv_scale", Vector2(1.0, 1.0))
	mat_bark.set_shader_parameter("tint", Color(0.6, 0.55, 0.5)) # Stämme dunkler, weniger orange
	# Kronen: kleine Pixel-Texturen; Farbe = Eckfarbe × Instanzfarbe × tint (× TEX_GAIN, weil die Texturen im Mittel
	# dunkler sind als eine weiße Fläche); Ballenkronen abgedunkelt, sonst überstrahlt die Sonnenseite weiß
	var g := TreeGen.TEX_GAIN
	var needle_t := ImageTexture.create_from_image(TreeGen.fir_image())
	mat_blob = _foliage_mat(ImageTexture.create_from_image(TreeGen.leaf_image()), Color(BLOB_VAL * g, BLOB_VAL * g, BLOB_VAL * g))
	mat_blob.set_shader_parameter("light_gain", BLOB_GAIN)
	mat_blob.set_shader_parameter("alpha_cut", 0.4)
	mat_blob.set_shader_parameter("translucency", 0.2)
	mat_blob.set_shader_parameter("wind", 0.3)
	mat_blob.set_shader_parameter("flutter", 0.0)
	# Fichte/Kiefer: geschlossene Formen wie die Ballenkronen, Nadelfarbe im Material
	mat_needle = mat_blob.duplicate() as ShaderMaterial
	mat_needle.set_shader_parameter("tex", needle_t)
	mat_needle.set_shader_parameter("tint", TreeGen.FIR_COL * g)
	mat_needle.set_shader_parameter("light_gain", NEEDLE_GAIN)
	mat_pine = mat_needle.duplicate() as ShaderMaterial
	mat_pine.set_shader_parameter("tex", ImageTexture.create_from_image(TreeGen.pine_image()))
	mat_pine.set_shader_parameter("tint", TreeGen.PINE_COL * g)
	mat_birch_bark = mat_bark.duplicate() as ShaderMaterial
	mat_birch_bark.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(TreeGen.birch_bark_image()))
	var flat := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	flat.fill(Color(0.5, 0.5, 1.0))
	mat_birch_bark.set_shader_parameter("normal_tex", ImageTexture.create_from_image(flat))
	mat_birch_bark.set_shader_parameter("tint", Color(0.72, 0.73, 0.72)) # reines Weiß brannte in Sonne und Lampe aus
	for i in 3:
		near_meshes.append(TreeGen.fir(0, 100 + i))
		far_meshes.append(TreeGen.fir(1, 100 + i))
		far2_meshes.append(TreeGen.impostor(FAR_ASPECT[i]))
	for i in 2:
		near_meshes.append(TreeGen.pine(0, 200 + i))
		far_meshes.append(TreeGen.pine(1, 200 + i))
		far2_meshes.append(TreeGen.impostor(FAR_ASPECT[3 + i]))
	near_meshes.append(TreeGen.oak(0, 300))
	far_meshes.append(TreeGen.oak(1, 300))
	far2_meshes.append(TreeGen.impostor(FAR_ASPECT[T_OAK]))
	near_meshes.append(TreeGen.birch(0, 400))
	far_meshes.append(TreeGen.birch(1, 400))
	far2_meshes.append(TreeGen.impostor(FAR_ASPECT[T_BIRCH]))
	_scatter()
	build_canopy()
	_build_far()
	_build_near()
	_build_colliders()

func _foliage_mat(t: Texture2D, tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader")
	m.set_shader_parameter("tex", t)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("wind", 0.5)
	m.set_shader_parameter("alpha_cut", 0.4)
	return m

## Kronen-/Rindenmaterial je Baumtyp (needle, pine, blob bzw. bark, birch)
func _crown_mat(i: int, needle: ShaderMaterial, pine: ShaderMaterial, blob: ShaderMaterial) -> ShaderMaterial:
	return blob if i >= T_OAK else (pine if i >= 3 else needle)

## Material-Kopie mit LOD-Grenzen
func _lod(m: ShaderMaterial, near: float, far: float) -> ShaderMaterial:
	var c := m.duplicate() as ShaderMaterial
	c.set_shader_parameter("lod_near", near)
	c.set_shader_parameter("lod_far", far)
	return c

func _ok_spot(x: float, z: float) -> bool:
	if absf(x) > 396.0 or absf(z) > 396.0:
		return false
	if Terrain.road_dist(x, z) < 5.5:
		return false
	if Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 42.0:
		return false
	if Vector2(x - G.HUT.x, z - G.HUT.y).length() < 22.0:
		return false
	if G.near_place(x, z):
		return false
	for s in G.LAIR_SPOTS:
		if Vector2(x - s["x"], z - s["z"]).length() < 18.0:
			return false
	if Terrain.height_at(x, z) < G.WATER + 0.9:
		return false
	if Vector2(x - G.LAKE.x, z - G.LAKE.y).length() < G.LAKE.z * 1.55:
		return false
	if Terrain.slope_at(x, z) > 1.1:
		return false
	return true

func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var rng_oak := RandomNumberGenerator.new()
	rng_oak.seed = 815
	var rng_mix := RandomNumberGenerator.new() # Mischwald: eigener Zufall, Positionen bleiben wie bisher
	rng_mix.seed = 816
	var step := 4.6
	var n := int(G.SIZE / step)
	for iz in n:
		for ix in n:
			var x := -G.HALF + (ix + rng.randf()) * step
			var z := -G.HALF + (iz + rng.randf()) * step
			var d := Terrain.forest_density(x, z)
			var edge := smoothstep(0.72, 0.9, maxf(absf(x), absf(z)) / G.HALF) # Randhügel dicht bewaldet
			var p := maxf(pow(d, 1.5) * 0.92, edge * 0.85) + 0.025
			if rng.randf() > p:
				continue
			if not _ok_spot(x, z):
				continue
			var pine := rng.randf() < lerpf(0.45, 0.15, d) # am Waldrand/auf Wiesen mehr Kiefern
			var type := (3 + rng.randi() % 2) if pine else rng.randi() % 3
			var s := rng.randf_range(0.72, 1.35) * lerpf(0.85, 1.15, d)
			if edge > 0.3:
				s *= 1.3
			var y := Terrain.height_at(x, z) - 0.15
			var tint := Color.from_hsv(rng.randf_range(0.22, 0.32), rng.randf_range(0.05, 0.25), rng.randf_range(0.85, 1.1))
			var r := (0.3 if pine else 0.36) * s
			var bark_tint := 1.0
			# Laubbäume am Waldrand und auf Wiesen (eigener Zufall: übrige Verteilung bleibt gleich)
			if rng_oak.randf() < lerpf(0.3, 0.0, smoothstep(0.15, 0.6, d)) and edge < 0.3:
				type = T_OAK
				s = rng_oak.randf_range(0.7, 1.05)
				tint = LEAF[rng_oak.randi() % LEAF.size()] * rng_oak.randf_range(0.9, 1.05)
				r = 0.55 * s
				bark_tint = 0.0
			# Mischwald: gloom = 1 nahe der Höhle des Biests und auf den Randhügeln (dort bleibt Fichtenwald),
			# sonst viele Laubbäume und Birken auch mitten im Wald
			var gloom := maxf(smoothstep(250.0, 110.0, Vector2(x - G.lair["x"], z - G.lair["z"]).length()), edge)
			var leafy := lerpf(0.3, 0.0, gloom) * lerpf(1.0, 0.75, smoothstep(0.5, 0.9, d))
			if type < T_OAK:
				tint *= lerpf(1.0, 0.82, gloom) # Fichten am Biest dunkler
			var m_roll := rng_mix.randf()
			var m_birch := rng_mix.randf() < 0.4
			var m_s := rng_mix.randf_range(0.75, 1.15)
			var m_col := rng_mix.randi()
			if type != T_OAK and m_roll < leafy:
				type = T_BIRCH if m_birch else T_OAK
				s = m_s
				tint = (BIRCH_LEAF[m_col % BIRCH_LEAF.size()] if m_birch else LEAF[m_col % LEAF.size()])
				r = (0.25 if m_birch else 0.55) * s
				bark_tint = 0.0
			var idx := trees.size()
			trees.append([x, y, z, s, rng.randf() * TAU, type, r, tint])
			var b := Basis(Vector3.UP, trees[idx][4]).scaled(Vector3(s, s * rng.randf_range(0.92, 1.12), s))
			var buf := PackedFloat32Array([b.x.x, b.y.x, b.z.x, x, b.x.y, b.y.y, b.z.y, y, b.x.z, b.y.z, b.z.z, z, tint.r, tint.g, tint.b, bark_tint])
			tree_buf.append(buf)
			var key := Vector2i(floori(x / CELL), floori(z / CELL))
			if not grid.has(key):
				grid[key] = []
			grid[key].append(idx)
			if not colliders.has(key):
				colliders[key] = []
			colliders[key].append(Vector3(x, z, r))
	print("Bäume: %d" % trees.size())

func _mm(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm

func _build_far() -> void:
	var nc := int(G.SIZE / CHUNK)
	var per := {} # Vector3i(cx, cz, type) -> PackedFloat32Array
	for i in trees.size():
		var t: Array = trees[i]
		var k := Vector3i(floori((t[0] + G.HALF) / CHUNK), floori((t[2] + G.HALF) / CHUNK), t[5])
		if not per.has(k):
			per[k] = PackedFloat32Array()
		per[k].append_array(tree_buf[i])
	for lod in [1, 2]:
		var lo: float = NEAR_R if lod == 1 else MID_R
		var hi: float = MID_R if lod == 1 else 1e6
		var meshes: Array[ArrayMesh] = far_meshes if lod == 1 else far2_meshes
		var fb := _lod(mat_bark, lo, hi)
		var fn := _lod(mat_needle, lo, hi)
		var fp := _lod(mat_pine, lo, hi)
		var fl := _lod(mat_blob, lo, hi)
		var fbb := _lod(mat_birch_bark, lo, hi)
		# ferne Bäume ohne Alpha-zu-Abdeckung (klein auf dem Bild, spart viel Füllrate)
		for fm: ShaderMaterial in [fn, fp, fl]:
			fm.shader = NOAA
		for i in meshes.size():
			if lod == 2: # Fernansicht: ein gemaltes Bild je Baumform
				var v := BLOB_VAL * TreeGen.TEX_GAIN if i >= T_OAK else 1.0
				var im := _foliage_mat(load(P + FAR_IMG[i] + ".png"), Color(v, v, v))
				im.shader = NOAA
				im.set_shader_parameter("translucency", 0.2)
				im.set_shader_parameter("light_gain", BLOB_GAIN if i >= T_OAK else NEEDLE_GAIN) # wie die nahen Bäume
				im.set_shader_parameter("lod_near", lo)
				im.set_shader_parameter("lod_far", hi)
				im.set_shader_parameter("alpha_cut", 0.35)
				im.set_shader_parameter("wind", 0.15)
				meshes[i].surface_set_material(0, im)
				continue
			meshes[i].surface_set_material(0, fbb if i == T_BIRCH else fb)
			meshes[i].surface_set_material(1, _crown_mat(i, fn, fp, fl))
		for k in per:
			var buf: PackedFloat32Array = per[k]
			var mm := _mm(meshes[k.z], buf.size() / 16)
			mm.buffer = buf
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			if lod == 1:
				far_mmi.append(mmi)
			else:
				far2_mmi.append(mmi)

func _build_near() -> void:
	var nb := _lod(mat_bark, -1000.0, NEAR_R)
	var nn := _lod(mat_needle, -1000.0, NEAR_R)
	var np := _lod(mat_pine, -1000.0, NEAR_R)
	var nl := _lod(mat_blob, -1000.0, NEAR_R)
	var nbb := _lod(mat_birch_bark, -1000.0, NEAR_R)
	for i in near_meshes.size():
		var fm := _crown_mat(i, nn, np, nl)
		var bm: ShaderMaterial = nbb if i == T_BIRCH else nb
		near_meshes[i].surface_set_material(0, bm)
		near_meshes[i].surface_set_material(1, fm)
		# Schatten aus dem groben Mesh (spart den Großteil der Dreiecke in den 4 Schattenkaskaden)
		var sm: ArrayMesh
		if i == T_BIRCH:
			sm = TreeGen.birch(1, 400)
		elif i == T_OAK:
			sm = TreeGen.oak(1, 300)
		else:
			sm = TreeGen.pine(1, 200 + i - 3) if i >= 3 else TreeGen.fir(1, 100 + i)
		sm.surface_set_material(0, bm)
		sm.surface_set_material(1, fm)
		near_meshes[i].shadow_mesh = sm
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _mm(near_meshes[i], 0)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mmi)
		near_mmi.append(mmi)

## nahe Bäume um pos neu sammeln (nur wenn sich der Spieler merklich bewegt hat)
func gather(pos: Vector3, force := false) -> void:
	if not force and Vector2(pos.x - _last_gather.x, pos.z - _last_gather.z).length() < 6.0:
		return
	_last_gather = pos
	var bufs: Array[PackedFloat32Array] = []
	for i in near_meshes.size():
		bufs.append(PackedFloat32Array())
	var r := int(ceil(GATHER_R / CELL))
	var c := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	var r2 := GATHER_R * GATHER_R
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var key := c + Vector2i(dx, dz)
			if not grid.has(key):
				continue
			for idx in grid[key]:
				var t: Array = trees[idx]
				var ddx: float = t[0] - pos.x
				var ddz: float = t[2] - pos.z
				if ddx * ddx + ddz * ddz < r2:
					bufs[t[5]].append_array(tree_buf[idx])
	for i in near_mmi.size():
		var mm := near_mmi[i].multimesh
		var n := bufs[i].size() / 16
		mm.instance_count = n
		if n > 0:
			mm.buffer = bufs[i]

func _build_colliders() -> void:
	var bodies := {}
	for t in trees:
		var k := Vector2i(floori((t[0] + G.HALF) / CHUNK), floori((t[2] + G.HALF) / CHUNK))
		if not bodies.has(k):
			var b := StaticBody3D.new()
			b.collision_layer = 3 # Ebene 1 (Boden/Spieler) + 2 (Sichtlinie)
			add_child(b)
			bodies[k] = b
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = t[6]
		sh.height = 6.0
		cs.shape = sh
		cs.position = Vector3(t[0], t[1] + 3.0, t[2])
		bodies[k].add_child(cs)

## Stämme in der Nähe (für KI-Ausweichen): ruft f(Vector3(x, z, r)) auf
func query(x: float, z: float, rad: float) -> Array:
	var out := []
	var r := int(ceil(rad / CELL))
	var c := Vector2i(floori(x / CELL), floori(z / CELL))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var key := c + Vector2i(dx, dz)
			if colliders.has(key):
				for v in colliders[key]:
					if absf(v.x - x) < rad + v.z and absf(v.y - z) < rad + v.z:
						out.append(v)
	return out

func _process(_dt: float) -> void:
	if G.player:
		var t0 := Time.get_ticks_usec()
		gather(G.player.global_position)
		G.perf_add("wald", Time.get_ticks_usec() - t0)

## Kronendach-Karte für die Shader (siehe LICHT.md): Kronenfläche aller Bäume je 3,1-m-Zelle über die ganze Welt,
## weichgezeichnet. Wert = Anteil verdeckter Himmel (0..1).
const CANOPY_RES := 256
const CANOPY_AO := 0.5 # wie stark dichtes Kronendach das Himmelslicht dämpft
var canopy_img: Image
func build_canopy() -> void:
	var n := CANOPY_RES
	var cell := G.SIZE / n
	var cover := PackedFloat32Array()
	cover.resize(n * n)
	for t in trees:
		var r: float = maxf(1.2, float(t[6]) * 4.0 + 1.0) # Kronenradius grob aus Stammradius und Typ
		if int(t[5]) <= 2:
			r = 1.6 * float(t[3]) + 0.8 # Fichten: schmal
		var area := PI * r * r / (cell * cell) # Kronenfläche in Zellen
		var ix := int((float(t[0]) + G.HALF) / cell)
		var iz := int((float(t[2]) + G.HALF) / cell)
		if ix >= 0 and iz >= 0 and ix < n and iz < n:
			cover[iz * n + ix] += area
	canopy_img = Image.create(n, n, false, Image.FORMAT_L8)
	for iz in n:
		for ix in n:
			# überlappende Kronen: Bedeckung 1 − e^(−Fläche)
			canopy_img.set_pixel(ix, iz, Color(1.0 - exp(-cover[iz * n + ix]), 0, 0))
	# weichzeichnen: verkleinern und wieder vergrößern (Kronen reichen über ihre Zelle hinaus)
	var soft := canopy_img.duplicate() as Image
	soft.resize(n / 4, n / 4, Image.INTERPOLATE_BILINEAR)
	soft.resize(n, n, Image.INTERPOLATE_BILINEAR)
	for iz in n:
		for ix in n:
			var v := maxf(soft.get_pixel(ix, iz).r * 1.15, canopy_img.get_pixel(ix, iz).r * 0.7)
			canopy_img.set_pixel(ix, iz, Color(clampf(v, 0.0, 1.0), 0, 0))
	RenderingServer.global_shader_parameter_set("canopy_tex", ImageTexture.create_from_image(canopy_img))
	set_canopy_shadow(-1.0)

## Sonnenschatten-Weite (sky.apply_quality): ab dort übernimmt die Karte den Kronenschatten; < 0 = Wert behalten
var _canopy_far := 80.0
func set_canopy_shadow(far: float) -> void:
	if far > 0.0:
		_canopy_far = far
	RenderingServer.global_shader_parameter_set("canopy_set", Vector4(-G.HALF, 1.0 / G.SIZE, CANOPY_AO, _canopy_far))

## Kronendach an einer Stelle (0..1), z. B. für Spiellogik
func canopy_at(x: float, z: float) -> float:
	if canopy_img == null:
		return 0.0
	var n := CANOPY_RES
	return canopy_img.get_pixel(clampi(int((x + G.HALF) / G.SIZE * n), 0, n - 1), clampi(int((z + G.HALF) / G.SIZE * n), 0, n - 1)).r
