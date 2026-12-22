extends Node3D
## Bodenbewuchs in Zellen um den Spieler: Gras und Kräuter aus Fotos (natur/wiese.png: 128 px je Büschel, Halme verdickt –
## feine Foto-Halme zerfielen im groben Pixelraster zu schwarzen Fetzen), Farne (CC0 fern_02, im Herbst teils rostbraun), Unterholz (Beerenzweige, Nesseln, Stauden) und Falllaub
## unter Laubbäumen und Birken. Farben stehen in den Instanzdaten (linear); die Wiese im Boden-Shader nimmt dieselben Flecken.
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
var ucache := {} # Vector2i -> [je Sorte …, laub]
var hcache := {} # Vector2i -> Array[PackedFloat32Array]: jedes zweite Büschel (äußerer Ring)
var _pending: Array[Vector2i] = [] # vorab zu berechnende Zellen (in kleinen Portionen je Bild)
var _cell := Vector2i(999999, 0)
var grass_mat: ShaderMaterial
var fern_mat: ShaderMaterial
var shrub_mat: ShaderMaterial
var litter_mat: ShaderMaterial
var shrub_mmi: Array[MultiMeshInstance3D] = []
var litter_mmi: MultiMeshInstance3D

## Farben (sRGB): Gras von oliv über Stroh bis Rostgold, Sträucher, Farn
const GREEN := Color(0.31, 0.38, 0.17)
const STRAW := Color(0.52, 0.45, 0.25)
const RUST := Color(0.48, 0.32, 0.17)
const KINDS := 4 # Beerenzweige, Weidenruten, Nesseln, Stauden
const SHRUBS := [Color(0.24, 0.31, 0.15), Color(0.42, 0.2, 0.13), Color(0.4, 0.27, 0.33), Color(0.33, 0.33, 0.15)]

func _ready() -> void:
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/foliage_noaa.gdshader")
	grass_mat.set_shader_parameter("tex", load("res://assets/textures/natur/wiese.png"))
	grass_mat.set_shader_parameter("alpha_cut", 0.45)
	grass_mat.set_shader_parameter("wind", 0.6)
	grass_mat.set_shader_parameter("wind_height", 0.9)
	grass_mat.set_shader_parameter("light_gain", 0.72)
	grass_mat.set_shader_parameter("translucency", 0.45)
	grass_mat.set_shader_parameter("base_dark", 0.32)
	grass_mat.set_shader_parameter("fade", 8.0)
	grass_mat.set_shader_parameter("use_canopy", true)
	grass_mat.set_shader_parameter("recolor", 0.6) # Fotofarbe halb zur Wiesenfarbe hin
	grass_mat.set_shader_parameter("photo_avg", 0.17)
	fern_mat = ShaderMaterial.new()
	fern_mat.shader = load("res://shaders/foliage.gdshader")
	fern_mat.set_shader_parameter("use_canopy", true)
	fern_mat.set_shader_parameter("tex", load("res://assets/models/fern_02/textures/fern_02_diff_1k.jpg"))
	fern_mat.set_shader_parameter("alpha_cut", 0.0)
	fern_mat.set_shader_parameter("wind", 0.25)
	fern_mat.set_shader_parameter("wind_height", 1.0)
	fern_mat.set_shader_parameter("tint", Color(0.6, 0.6, 0.34)) # gedämpftes Unterholz
	fern_mat.set_shader_parameter("fade", 6.0)
	fern_mat.set_shader_parameter("light_gain", 0.75)
	shrub_mat = grass_mat.duplicate() as ShaderMaterial
	shrub_mat.set_shader_parameter("recolor", 0.4)
	shrub_mat.set_shader_parameter("photo_avg", 0.14)
	shrub_mat.set_shader_parameter("wind", 0.2)
	shrub_mat.set_shader_parameter("base_dark", 0.45)
	litter_mat = grass_mat.duplicate() as ShaderMaterial
	litter_mat.set_shader_parameter("recolor", -1.0)
	litter_mat.set_shader_parameter("tex", ImageTexture.create_from_image(litter_image()))
	litter_mat.set_shader_parameter("wind", 0.0)
	litter_mat.set_shader_parameter("flutter", 0.0)
	litter_mat.set_shader_parameter("base_dark", 0.0)
	litter_mat.set_shader_parameter("translucency", 0.0)
	for i in 4:
		clump_meshes.append(_clump(300 + i))
	for i in KINDS:
		shrub_mmi.append(_mmi(_shrub(500 + i, i), shrub_mat, false))
	litter_mmi = _mmi(_leaf_quad(), litter_mat, false)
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
	per_m2 = {"niedrig": 1.8, "mittel": 3.0, "hoch": 4.2, "ultra": 5.0}[q]
	fern_r = {"niedrig": 25.0, "mittel": 38.0, "hoch": 48.0, "ultra": 60.0}[q]
	grass_mat.set_shader_parameter("lod_far", radius)
	fern_mat.set_shader_parameter("lod_far", fern_r)
	shrub_mat.set_shader_parameter("lod_far", radius)
	litter_mat.set_shader_parameter("lod_far", radius)
	hcache.clear()
	_pending.clear()
	cache.clear()
	fcache.clear()
	ucache.clear()
	_cell = Vector2i(999999, 0)

## Wiesenflecken 0 (saftig, oliv) .. 1 (Stroh, Rostgold), 30–80 m groß. Gleiche Formel im Boden-Shader (meadow_patch)
static func patch(x: float, z: float) -> float:
	return clampf(0.5 + 0.3 * sin(x * 0.083 + z * 0.031) + 0.25 * sin(z * 0.071 - x * 0.047 + 1.3), 0.0, 1.0)

## Falllaub von oben: einzelne Blätter mit Lücken
static func litter_image() -> Image:
	var img := TreeGen._clear_image(64, 64)
	var rng := RandomNumberGenerator.new()
	rng.seed = 83
	for i in 60:
		var r := 29.0 * sqrt(rng.randf())
		var a := rng.randf() * TAU
		var c := Vector2(32, 32) + Vector2(cos(a), sin(a)) * r
		var ax := Vector2.from_angle(rng.randf() * TAU)
		var v := rng.randf_range(0.5, 1.0)
		for y in range(-3, 4):
			for x in range(-3, 4):
				var q := Vector2(x, y)
				if absf(q.dot(ax)) / 3.0 + absf(q.dot(ax.orthogonal())) / 1.7 < 1.0:
					TreeGen._px(img, clampi(int(c.x) + x, 0, 63), clampi(int(c.y) + y, 0, 63), v * (0.82 if q.dot(ax.orthogonal()) > 0.3 else 1.0))
	TreeGen._lift(img)
	img.generate_mipmaps()
	return img

## gekreuzte Karten; tiles = Kacheln aus wiese.png (8 × 2), bow = wie weit die Karten sich nach außen neigen
func _cards(rng: RandomNumberGenerator, count: int, w: float, h: float, tiles: Array, bow: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a0 := rng.randf() * TAU
	for b in count:
		var a := a0 + b * PI / count + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var bend := side * rng.randf_range(-bow, bow)
		var at := side * rng.randf_range(-0.1, 0.1) * w
		var hh := h * rng.randf_range(0.85, 1.15)
		var tile: int = tiles[b % tiles.size()]
		var du := 0.125
		var u0 := (tile % 8) * du
		var v0 := (tile / 8) * 0.5
		var flip := rng.randf() < 0.5
		var ua := u0 + (du - 0.004 if flip else 0.004)
		var ub := u0 + (0.004 if flip else du - 0.004)
		for s in 2:
			var f0 := s * 0.5
			var f1 := f0 + 0.5
			var p0 := at + Vector3.UP * hh * f0 + bend * f0 * f0
			var p1 := at + Vector3.UP * hh * f1 + bend * f1 * f1
			var l0 := p0 - dir * w * 0.5
			var r0 := p0 + dir * w * 0.5
			var l1 := p1 - dir * w * 0.5
			var r1 := p1 + dir * w * 0.5
			for v in [[l0, ua, f0], [r0, ub, f0], [l1, ua, f1], [r0, ub, f0], [r1, ub, f1], [l1, ua, f1]]:
				st.set_color(Color.WHITE)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(v[1], v0 + 0.497 - 0.494 * float(v[2])))
				st.add_vertex(v[0])
	return st.commit()

## ein Grasbüschel: 3 Karten, je Variante andere Büschel aus der Textur vorn
func _clump(seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var i := seed_v % 4
	return _cards(rng, 3, 0.95, 0.95, [[2, 3, 2], [3, 4, 5], [4, 5, 4], [1, 2, 5]][i], 0.2)

func _shrub(seed_v: int, kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	return _cards(rng, 3, [0.7, 0.85, 0.75, 0.8][kind], [0.6, 0.7, 0.8, 0.75][kind], [[8, 9], [12, 13, 15], [6], [7]][kind], 0.2)

func _leaf_quad() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_color(Color.WHITE)
		st.set_normal(Vector3.UP)
		st.set_uv(v)
		st.add_vertex(Vector3(v.x - 0.5, 0, v.y - 0.5))
	return st.commit()

func _grass_weight(x: float, z: float) -> float:
	var d := Terrain.forest_density(x, z)
	var w := lerpf(1.0, 0.22, smoothstep(0.3, 0.85, d))
	if Terrain.road_dist(x, z) < 2.6:
		return 0.0
	for c in Terrain.clear_spots:
		if Vector2(x - c.x, z - c.y).length() < c.z:
			return 0.0
	if G.near_place(x, z, -2.0):
		w *= 0.35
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
		var pn := patch(x, z)
		# kleine Flecken (5–10 m): kurz abgefressen und lückig gegen hohe Horste – sonst stand die Wiese wie ein Maisfeld
		var pt := clampf(0.5 + 0.35 * sin(x * 0.29 + z * 0.17) * sin(z * 0.23 - x * 0.11 + 2.0) + 0.25 * sin(x * 0.61 - z * 0.43), 0.0, 1.0)
		if pt < 0.3 and rng.randf() < 0.45 * (1.0 - pt / 0.3):
			continue
		var hs := lerpf(0.42, 1.05, smoothstep(0.15, 0.85, pt)) * rng.randf_range(0.7, 1.2)
		if Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 45.0:
			hs *= 0.6 # Lichtung am Camp: niedergetreten
		var s := rng.randf_range(0.6, 0.95) * lerpf(1.15, 0.8, pn)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * hs, s))
		var dry := clampf(pn * 1.15 - 0.1 + (1.0 - pt) * 0.25 + rng.randf_range(-0.22, 0.22), 0.0, 1.0)
		var c := GREEN.lerp(STRAW, smoothstep(0.15, 0.75, dry)).lerp(RUST, smoothstep(0.72, 1.0, dry) * 0.75)
		c = (c * rng.randf_range(0.86, 1.1)).srgb_to_linear()
		var flat := 0.0
		for sp in steps:
			flat = maxf(flat, 1.0 - smoothstep(0.45, 1.0, (sp as Vector2).distance_to(Vector2(x, z))))
		if flat > 0.0: # niedergetreten: flach, breit, heller (Büschel reichen ~0,5 m über ihre Mitte hinaus)
			b = b * Basis.from_scale(Vector3(1.0 + flat * 0.3, 1.0 - flat * 0.88, 1.0 + flat * 0.3))
			c = c.lerp(Color(0.78, 0.7, 0.42).srgb_to_linear(), flat * 0.65)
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
		var c := Color(1, 1, 1).lerp(Color(1.9, 0.95, 0.45), smoothstep(0.1, 0.7, rng.randf())) * rng.randf_range(0.8, 1.05) # Herbst: viele Wedel schon rostbraun
		out[rng.randi() % out.size()].append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, x, b.x.y, b.y.y, b.z.y, y, b.x.z, b.y.z, b.z.z, z, c.r, c.g, c.b, 1.0]))
	fcache[key] = out
	return out

## Zwergsträucher (Waldrand, lichter Wald) und Falllaub unter Laubbäumen: [je Sorte …, laub]
func _under_data(key: Vector2i) -> Array:
	if ucache.has(key):
		return ucache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 177
	var out: Array = []
	for i in KINDS + 1:
		out.append(PackedFloat32Array())
	for i in 18:
		var x := (key.x + rng.randf()) * CELL
		var z := (key.y + rng.randf()) * CELL
		var kind: int = [0, 0, 1, 1, 2, 3, 3][rng.randi() % 7]
		var roll := rng.randf()
		var d := Terrain.forest_density(x, z)
		var spot := smoothstep(0.1, 0.6, sin(x * 0.19 + 1.7) * sin(z * 0.23 + x * 0.05)) # wächst in Teppichen
		if roll > spot * smoothstep(0.12, 0.45, d) * lerpf(1.0, 0.55, smoothstep(0.7, 0.95, d)):
			continue
		if not _open(x, z):
			continue
		var s := rng.randf_range(0.75, 1.3)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.7, 1.05), s))
		var c: Color = SHRUBS[rng.randi() % 4] * rng.randf_range(0.85, 1.15)
		_push(out[kind], b, Vector3(x, Terrain.height_at(x, z) - 0.03, z), c.srgb_to_linear())
	var o := Vector2(key) * CELL
	var F = G.world.forest if G.world else null
	if F:
		var gk := Vector2i(floori(o.x / F.CELL), floori(o.y / F.CELL))
		for gz in range(-1, 2):
			for gx in range(-1, 2):
				for ti in F.grid.get(gk + Vector2i(gx, gz), []):
					var t: Array = F.trees[ti]
					if t[5] < F.T_OAK or t[0] < o.x or t[0] >= o.x + CELL or t[2] < o.y or t[2] >= o.y + CELL:
						continue
					var rad: float = (3.2 if t[5] == F.T_BIRCH else 4.6) * t[3]
					for k in 15:
						var q := Vector2(t[0], t[2]) + Vector2.from_angle(rng.randf() * TAU) * rad * sqrt(rng.randf())
						if not _open(q.x, q.y):
							continue
						var y := Terrain.height_at(q.x, q.y)
						var n := Vector3(y - Terrain.height_at(q.x + 0.5, q.y), 0.5, y - Terrain.height_at(q.x, q.y + 0.5)).normalized()
						var ang := rng.randf() * TAU
						var bx := Vector3(cos(ang), 0, sin(ang))
						bx = (bx - n * bx.dot(n)).normalized()
						var s := rng.randf_range(1.1, 1.8)
						_push(out[KINDS], Basis(bx, n, bx.cross(n)).scaled(Vector3.ONE * s), Vector3(q.x, y + 0.05, q.y), ((t[7] as Color) * rng.randf_range(0.75, 1.1)).srgb_to_linear())
	ucache[key] = out
	return out

func _open(x: float, z: float) -> bool:
	if Terrain.road_dist(x, z) < 3.2 or Terrain.trail_dist(x, z) < 1.2 or Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 11.0 or Vector2(x - G.HUT.x, z - G.HUT.y).length() < 7.0:
		return false
	for c in Terrain.clear_spots:
		if Vector2(x - c.x, z - c.y).length() < c.z:
			return false
	return Terrain.height_at(x, z) > G.WATER + 0.3 and Terrain.slope_at(x, z) < 0.9

func _push(a: PackedFloat32Array, b: Basis, p: Vector3, c: Color) -> void:
	a.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z, c.r, c.g, c.b, 1.0]))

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
	var ub: Array = []
	for i in KINDS + 1:
		ub.append(PackedFloat32Array())
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if Vector2(dx, dz).length() * CELL > radius + CELL:
				continue
			var d := _under_data(cell + Vector2i(dx, dz))
			for i in KINDS + 1:
				ub[i].append_array(d[i])
	for i in KINDS:
		_fill(shrub_mmi[i].multimesh, ub[i])
	_fill(litter_mmi.multimesh, ub[KINDS])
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
				ucache.erase(k)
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
			_under_data(k)
		G.perf_add("gras_vorab", Time.get_ticks_usec() - t1)

