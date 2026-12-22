extends RefCounted
## Tiermodelle: durchgehende Körper mit Knochen (assets/models, gebacken von tools/bake_models.gd um die Gelenke aus
## rig_defs.gd), dazu bewegliche Lauscher, Augen, Spiegel, Gehörn und Hauer als eigene Knoten. Vorne = −Z.
## loft() baut nebenbei Schläuche aus Profil-Schnitten (Geweih des Biests, Gewehrschaft, Fleisch).

const Defs := preload("res://scripts/rig_defs.gd")
const Rig := preload("res://scripts/rig.gd")
static var _fur_tex: ImageTexture
static var _fur_mat: ShaderMaterial
static var _mat_vc: ShaderMaterial
static var _mat_vc_ol := {}
static var _mats := {}
static var _eye_mats := {}
const SH := preload("res://shaders/animal.gdshader") # eigener, schwächerer Nebel (Tiere heben sich in der Ferne ab)
const SH_OL := preload("res://shaders/animal_outline.gdshader")
const SH_EYE := preload("res://shaders/animal_eyes.gdshader")
## Konturfarbe je Art: beim Reh ein dunkles Rotbraun, sonst wirkt es in der Ferne grau statt rot
const OUTLINE_COL := {"deer": Color(0.2, 0.085, 0.04), "wolf": Color(0.16, 0.15, 0.14), "boar": Color(0.08, 0.06, 0.05)}
const EYE_COL := {"deer": Color(0.75, 1.0, 0.6), "wolf": Color(0.95, 0.95, 0.4), "boar": Color(1.0, 0.45, 0.25)}

## Rumpf, Hals, Kopf, Beine (Eckfarben). Die Variante mit Kontur schaltet wildlife._outline für ferne Tiere ein.
static func _vc_mat() -> ShaderMaterial:
	if _mat_vc == null:
		_mat_vc = ShaderMaterial.new()
		_mat_vc.shader = SH
		_mat_vc.set_shader_parameter("use_vc", true)
		_mat_vc.set_shader_parameter("rough", 0.92)
	return _mat_vc

static func vc_mat_outline(kind: String) -> ShaderMaterial:
	if not _mat_vc_ol.has(kind):
		var m: ShaderMaterial = _vc_mat().duplicate()
		var ol := ShaderMaterial.new()
		ol.shader = SH_OL
		ol.set_shader_parameter("dark", OUTLINE_COL.get(kind, Color(0.08, 0.07, 0.06)))
		m.next_pass = ol
		_mat_vc_ol[kind] = m
	return _mat_vc_ol[kind]

static func vc_mat() -> ShaderMaterial:
	return _vc_mat()

static func _mat(c: Color, rough := 0.6) -> ShaderMaterial:
	var k := c.to_html() + str(rough)
	if not _mats.has(k):
		var m := ShaderMaterial.new()
		m.shader = SH
		m.set_shader_parameter("albedo", c)
		m.set_shader_parameter("rough", rough)
		_mats[k] = m
	return _mats[k]

## Augenleuchten (zwei Billboards je Tier, Stärke setzt wildlife._eyes je Bild)
static func _eye(a, pos: Vector3) -> void:
	if not _eye_mats.has(a.kind):
		var m := ShaderMaterial.new()
		m.shader = SH_EYE
		m.set_shader_parameter("col", EYE_COL[a.kind])
		_eye_mats[a.kind] = m
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mi := _mi(a.head, q, _eye_mats[a.kind], pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	mi.set_meta("nostyle", true)
	a.eyes.append(mi)

## Loft: Ringe um eine Mittellinie. pts = Mittelpunkte, rx/ry = Halbachsen, top/bot = Rücken-/Bauchfarbe je Schnitt
static func loft(pts: Array, rx: Array, ry: Array, top: Array, bot: Array, seg := 12, seed_v := 1) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var rings := []
	var norms := []
	var cols := []
	for i in n:
		var c: Vector3 = pts[i]
		var t: Vector3 = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := t.cross(Vector3.UP)
		side = Vector3.RIGHT if side.length() < 0.1 else side.normalized()
		var up := side.cross(t).normalized()
		var ring := []
		var nr := []
		var cr := []
		var ax: float = rx[i]
		var ay: float = ry[i]
		for s in seg:
			var a := TAU * s / seg
			ring.append(c + side * cos(a) * ax + up * sin(a) * ay)
			var nn := (side * cos(a) / maxf(ax, 0.001) + up * sin(a) / maxf(ay, 0.001)).normalized()
			nr.append(nn)
			var k := smoothstep(-0.85, -0.1, nn.y)
			var col: Color = (bot[i] as Color).lerp(top[i], k)
			cr.append(col * rng.randf_range(0.9, 1.06))
		rings.append(ring)
		norms.append(nr)
		cols.append(cr)
	for i in n - 1:
		for s in seg:
			var s1 := (s + 1) % seg
			var q := [[i, s], [i + 1, s1], [i + 1, s], [i, s], [i, s1], [i + 1, s1]] # im Uhrzeigersinn = Vorderseite außen (sonst dreht Godot die Normalen nach innen: Rücken schwarz, Bauch hell)
			for v in q:
				st.set_color(cols[v[0]][v[1]])
				st.set_normal(norms[v[0]][v[1]])
				st.add_vertex(rings[v[0]][v[1]])
	# Kappen
	for e in [0, n - 1]:
		var c: Vector3 = pts[e]
		var t: Vector3 = (pts[mini(e + 1, n - 1)] - pts[maxi(e - 1, 0)]).normalized() * (-1.0 if e == 0 else 1.0)
		var cc: Color = (bot[e] as Color).lerp(top[e], 0.5)
		for s in seg:
			var s1 := (s + 1) % seg
			for v in ([c, rings[e][s], rings[e][s1]] if e == 0 else [c, rings[e][s1], rings[e][s]]):
				st.set_color(cc)
				st.set_normal(t)
				st.add_vertex(v)
	return st.commit()

static func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.visibility_range_end = 170.0
	parent.add_child(mi)
	return mi

static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 8
	s.rings = 4
	return s

## Fellsträhnen 128×64: oben dicht, unten in Zotteln auslaufend
static func _fur_image() -> Image:
	var img := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 0.5, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tuft := PackedFloat32Array()
	for i in 13:
		tuft.append(rng.randf_range(0.62, 1.0))
	for x in 128:
		var t := x / 10.0
		var k := 1.0 - absf(fmod(t, 1.0) - 0.5) * 2.0 # Zottel: Mitte lang, Rand kurz
		var ln := 64.0 * tuft[int(t) % 13] * lerpf(0.55, 1.0, sqrt(k)) * rng.randf_range(0.88, 1.0)
		var base := rng.randf_range(0.55, 1.0)
		for y in int(ln):
			var v := base * lerpf(0.7, 1.05, y / 64.0) * rng.randf_range(0.9, 1.1)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	img.generate_mipmaps()
	return img

static func fur_tex() -> ImageTexture:
	if _fur_tex == null:
		_fur_tex = ImageTexture.create_from_image(_fur_image())
	return _fur_tex

const MODELS := {
	"deer": [preload("res://assets/models/deer0.res"), null, preload("res://assets/models/deer2.res")],
	"wolf": [preload("res://assets/models/wolf0.res"), preload("res://assets/models/wolf1.res"), null],
	"boar": [preload("res://assets/models/boar0.res"), null, preload("res://assets/models/boar2.res")],
}

static func build(a) -> void:
	var r := Defs.animal(a, a.kind)
	a.body = r["body"]
	a.head = r["head"]
	a.legs = r["legs"]
	a.knees = r["knees"]
	var rest := Defs.rest(r["joints"], a)
	a.rig = Rig.make(a, r["joints"], rest)
	var m: Mesh = MODELS[a.kind][a.variant]
	if m == null:
		m = MODELS[a.kind][0]
	var mats: Array = [_vc_mat()]
	if m.get_surface_count() > 1:
		if _fur_mat == null:
			_fur_mat = ShaderMaterial.new()
			_fur_mat.shader = preload("res://shaders/fur_animal.gdshader")
			_fur_mat.set_shader_parameter("tex", fur_tex())
		mats.append(_fur_mat)
	var mi: MeshInstance3D = a.rig.add_mesh(m, mats, rest)
	mi.visibility_range_end = 170.0
	a.lofts = [mi]
	match a.kind:
		"deer": _deer(a)
		"boar": _boar(a)
		_: _wolf(a)

## Reh: Spiegel (spreizt sich bei Flucht), große Lauscher, dunkle Augen, Bock (1) mit Gehörn
static func _deer(a) -> void:
	var top := Color(0.35, 0.235, 0.15)
	a.rump = _mi(a.body, _sphere(0.1), _mat(Color(0.78, 0.74, 0.66)), Vector3(0, 0.79, 0.425), Vector3.ZERO, Vector3(1.05, 1.3, 0.42))
	for s in [-1, 1]:
		_mi(a.head, _sphere(0.016), _mat(Color(0.03, 0.025, 0.02), 0.1), Vector3(s * 0.045, 0.352, -0.205))
		_eye(a, Vector3(s * 0.052, 0.354, -0.215))
		var ear := _mi(a.head, _sphere(0.07), _mat(top.darkened(0.2), 0.95), Vector3(s * 0.066, 0.45, -0.12), Vector3(0.2, s * 0.65, s * 0.62), Vector3(0.62, 1.3, 0.2))
		_mi(ear, _sphere(0.055), _mat(Color(0.42, 0.34, 0.27), 0.95), Vector3(0, 0.0, -0.02), Vector3.ZERO, Vector3(0.78, 0.9, 0.5))
		a.ears.append(ear)
	if a.variant == 1:
		var horn := _mat(Color(0.42, 0.34, 0.25), 0.85)
		for s in [-1, 1]:
			var H := Color(0.3, 0.23, 0.16)
			var T := Color(0.72, 0.64, 0.5)
			for q in [[[Vector3(0.026, 0.385, -0.15), Vector3(0.04, 0.47, -0.145), Vector3(0.05, 0.6, -0.15)], 0.014], [[Vector3(0.041, 0.49, -0.147), Vector3(0.046, 0.52, -0.18), Vector3(0.044, 0.565, -0.2)], 0.008], [[Vector3(0.046, 0.54, -0.145), Vector3(0.054, 0.565, -0.115), Vector3(0.056, 0.6, -0.1)], 0.007]]:
				var P: Array = (q[0] as Array).map(func(v): return Vector3(v.x * s, v.y, v.z))
				var rr: float = q[1]
				_mi(a.head, loft(P, [rr, rr * 0.8, 0.003], [rr, rr * 0.8, 0.003], [H, H, T], [H, H, T], 6), _vc_mat())
			_mi(a.head, _sphere(0.019), horn, Vector3(s * 0.027, 0.392, -0.15), Vector3.ZERO, Vector3(1, 0.6, 1))

static func _wolf(a) -> void:
	for s in [-1, 1]:
		_mi(a.head, _sphere(0.0115), _mat(Color(0.6, 0.46, 0.12), 0.2), Vector3(s * 0.042, 0.212, -0.198))
		_mi(a.head, _sphere(0.006), _mat(Color(0.02, 0.02, 0.02), 0.2), Vector3(s * 0.045, 0.213, -0.207))
		_eye(a, Vector3(s * 0.05, 0.218, -0.212))

static func _boar(a) -> void:
	for s in [-1, 1]:
		_mi(a.head, _sphere(0.012), _mat(Color(0.03, 0.02, 0.02), 0.15), Vector3(s * 0.088, 0.02, -0.165))
		_eye(a, Vector3(s * 0.094, 0.025, -0.175))
		if a.variant != 2: # Hauer
			var I := Color(0.86, 0.81, 0.68)
			var k := 1.0 if a.variant == 1 else 0.55
			var P := [Vector3(s * 0.045, -0.115, -0.35), Vector3(s * 0.078, -0.1, -0.365), Vector3(s * (0.078 + 0.012 * k), -0.1 + 0.055 * k, -0.35)]
			_mi(a.head, loft(P, [0.011, 0.009, 0.002], [0.011, 0.009, 0.002], [I, I, I], [I, I, I], 6), _vc_mat())
