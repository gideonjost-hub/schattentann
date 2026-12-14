extends RefCounted
## Tiermodelle (Ersatz für fauna.js): geformte Körper aus Profil-Schnitten (Loft) mit Gegenschattierung
## (Rücken dunkel, Bauch hell, leichte Fellsprenkel), zweigliedrige Beine mit Knie-/Sprunggelenk, Hals+Kopf als Gelenk.
## Vorne = −Z. Gebaute Meshes werden je Art/Variante zwischengespeichert.

static var _cache := {}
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
			var q := [[i, s], [i + 1, s], [i + 1, s1], [i, s], [i + 1, s1], [i, s1]]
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
			for v in ([c, rings[e][s1], rings[e][s]] if e == 0 else [c, rings[e][s], rings[e][s1]]):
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

static func _rep(v, n: int) -> Array:
	var a := []
	for i in n:
		a.append(v)
	return a

## Bein aus zwei Gliedern: Pivot (Hüfte/Schulter) -> Oberteil -> Knie-Pivot -> Unterteil -> Huf/Pfote
static func _leg(body: Node3D, at: Vector3, up_len: float, lo_len: float, r_top: float, r_mid: float, r_low: float, top: Color, bot: Color, foot: Color, hind: bool, key: String, hock := 0.06) -> Array:
	var piv := Node3D.new()
	body.add_child(piv)
	piv.position = at
	var bend := hock if hind else 0.0 # Sprunggelenk hinter der Hüfte
	var mk := key + "_u"
	if not _cache.has(mk):
		_cache[mk] = loft([Vector3(0, 0.04, 0), Vector3(0, -up_len * 0.45, bend * 0.6), Vector3(0, -up_len, bend)],
			[r_top, r_top * 0.75, r_mid], [r_top * (1.3 if hind else 1.1), r_top, r_mid], [top, top, top.lerp(bot, 0.3)], [bot, bot, bot], 8)
	_mi(piv, _cache[mk], _vc_mat())
	var knee := Node3D.new()
	piv.add_child(knee)
	knee.position = Vector3(0, -up_len, bend)
	var lk := key + "_l"
	if not _cache.has(lk):
		_cache[lk] = loft([Vector3(0, 0.01, 0), Vector3(0, -lo_len * 0.5, -bend * 0.4), Vector3(0, -lo_len, -bend * 0.5)],
			[r_mid * 0.85, r_low, r_low * 0.95], [r_mid * 0.85, r_low, r_low * 0.95], [top.lerp(bot, 0.3), top.lerp(bot, 0.4), top.lerp(bot, 0.4)], [bot, bot, bot], 7)
	_mi(knee, _cache[lk], _vc_mat())
	_mi(knee, _sphere(r_low * 1.25), _mat(foot), Vector3(0, -lo_len - 0.005, -bend * 0.5 - 0.01), Vector3.ZERO, Vector3(1.0, 0.7, 1.35))
	return [piv, knee]

static func build(a) -> void:
	a.body = Node3D.new()
	a.add_child(a.body)
	a.legs = []
	a.knees = []
	match a.kind:
		"deer": _deer(a)
		"boar": _boar(a)
		_: _wolf(a)
	a.lofts = a.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.material_override == _mat_vc)

# ---------------- Reh ----------------
## Reh (Schulter ~0,83 m, Kruppe etwas höher): kompakter Rumpf mit tiefer Brust, nach hinten aufgezogenem Bauch und
## runder, hoher Keule; großer weißer Spiegel ohne sichtbaren Wedel. Kräftiger, aufrecht getragener Hals, keilförmiger
## Kopf mit großen Lauschern, schwarzem Windfang, weißem Fleck darüber und hellem Kinn. Dünne Vorderläufe, hinten
## Keule mit deutlich abgewinkeltem Sprunggelenk. Fell sommerrot (Variante 0/1) bzw. graubraun (2), Bock (1) mit Gehörn.
static func _deer(a) -> void:
	var top := Color(0.88, 0.54, 0.27) if a.variant != 2 else Color(0.68, 0.53, 0.38) # Sommerrot / Winter-Graubraun
	var mid := top.lerp(Color(0.8, 0.64, 0.46), 0.4)
	var bot := Color(0.84, 0.74, 0.58) if a.variant != 2 else Color(0.74, 0.68, 0.6)
	var rump := Color(0.94, 0.92, 0.86)
	var dark := top.darkened(0.4)
	var key := "deer%d" % a.variant
	if not _cache.has(key):
		# Rumpf: z von der Brust (vorn, −z) bis zum Spiegel; y = Mitte, rx = halbe Breite, ry = halbe Höhe.
		# Oberkante: Widerrist 0,83, Kruppe 0,9; Unterkante: Brust 0,49, Flanke 0,6
		var zs := [-0.44, -0.385, -0.295, -0.165, -0.035, 0.09, 0.2, 0.31, 0.405, 0.46]
		var ys := [0.7, 0.68, 0.66, 0.67, 0.69, 0.72, 0.74, 0.75, 0.74, 0.73]
		var rx := [0.07, 0.11, 0.125, 0.125, 0.12, 0.115, 0.12, 0.13, 0.11, 0.05]
		var ry := [0.1, 0.15, 0.17, 0.165, 0.14, 0.12, 0.13, 0.15, 0.13, 0.06]
		var pts := []
		for i in zs.size():
			pts.append(Vector3(0, ys[i], zs[i]))
		var tops := [top, top, top, top, top, top, top, top, top.lerp(rump, 0.45), rump]
		var bots := [mid, bot, bot, bot, bot, bot, mid, rump.lerp(mid, 0.3), rump, rump]
		_cache[key] = loft(pts, rx, ry, tops, bots, 14, 3)
		# Hals: aus der Brust steil nach oben, unten breit (Drossel), oben schlank
		_cache[key + "_neck"] = loft([Vector3(0, -0.13, 0.09), Vector3(0, 0.0, 0.0), Vector3(0, 0.12, -0.06), Vector3(0, 0.23, -0.1), Vector3(0, 0.31, -0.12)],
			[0.085, 0.07, 0.057, 0.05, 0.048], [0.13, 0.105, 0.08, 0.068, 0.064], [top, top, top, top, top], [mid, mid, bot, bot, mid], 10, 4)
		# Kopf: hohe Stirn mit breiten Wangen, zur Schnauze schmal und schräg nach unten
		_cache[key + "_head"] = loft([Vector3(0, 0.335, -0.11), Vector3(0, 0.345, -0.17), Vector3(0, 0.33, -0.24), Vector3(0, 0.295, -0.32), Vector3(0, 0.268, -0.385)],
			[0.056, 0.067, 0.053, 0.035, 0.027], [0.062, 0.069, 0.054, 0.038, 0.031], [top, top, top.darkened(0.08), top.darkened(0.18), dark], [mid, bot, mid, mid, bot], 10, 5)
	_mi(a.body, _cache[key], _vc_mat())
	# Spiegel: großer weißer Fleck am Hinterteil (Wedel beim Reh unsichtbar)
	a.rump = _mi(a.body, _sphere(0.1), _mat(rump), Vector3(0, 0.8, 0.46), Vector3.ZERO, Vector3(1.05, 1.3, 0.42)) # gespreizt beim Flüchten (wildlife._animate)
	var hoof := Color(0.07, 0.06, 0.05)
	for p in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		var hind: bool = p[1] > 0
		var lg: Array
		if hind: # Keule oben, Sprunggelenk deutlich hinten, langer dünner Lauf darunter
			lg = _leg(a.body, Vector3(p[0] * 0.08, 0.76, 0.3), 0.36, 0.4, 0.095, 0.038, 0.025, top, mid, hoof, true, key + "h", 0.1)
		else:
			lg = _leg(a.body, Vector3(p[0] * 0.075, 0.7, -0.28), 0.3, 0.4, 0.062, 0.035, 0.024, top, mid, hoof, false, key + "f")
		a.legs.append(lg[0])
		a.knees.append(lg[1])
	a.head = Node3D.new()
	a.body.add_child(a.head)
	a.head.position = Vector3(0, 0.82, -0.37)
	_mi(a.head, _cache[key + "_neck"], _vc_mat())
	_mi(a.head, _cache[key + "_head"], _vc_mat())
	# schwarzer Windfang, weißer Fleck darüber, helles Kinn, große dunkle Augen
	_mi(a.head, _sphere(0.027), _mat(Color(0.04, 0.04, 0.04), 0.3), Vector3(0, 0.265, -0.392), Vector3.ZERO, Vector3(1.0, 0.85, 0.7))
	_mi(a.head, _sphere(0.026), _mat(Color(0.93, 0.91, 0.86)), Vector3(0, 0.29, -0.36), Vector3(0.6, 0, 0), Vector3(1.15, 0.45, 0.9))
	_mi(a.head, _sphere(0.025), _mat(Color(0.92, 0.9, 0.84)), Vector3(0, 0.24, -0.35), Vector3.ZERO, Vector3(1.0, 0.6, 1.3))
	for s in [-1, 1]:
		_mi(a.head, _sphere(0.017), _mat(Color(0.03, 0.03, 0.03), 0.15), Vector3(s * 0.052, 0.34, -0.215))
		_eye(a, Vector3(s * 0.058, 0.342, -0.222))
		# Lauscher: groß, oval, schräg nach oben-außen (V-Form)
		var ear := _mi(a.head, _sphere(0.07), _mat(top.darkened(0.55), 0.95), Vector3(s * 0.065, 0.44, -0.12), Vector3(0.2, s * 0.65, s * 0.5), Vector3(0.6, 1.3, 0.18))
		_mi(ear, _sphere(0.055), _mat(Color(0.42, 0.36, 0.3), 0.95), Vector3(0, 0.0, -0.02), Vector3.ZERO, Vector3(0.78, 0.85, 0.5))
		_mi(ear, _sphere(0.03), _mat(dark), Vector3(0, 0.055, 0.0), Vector3.ZERO, Vector3(0.6, 0.5, 1.1)) # dunkler Rand oben
		a.ears.append(ear)
	if a.variant == 1: # Bock: kurzes Gehörn mit drei Enden auf Rosenstöcken zwischen den Lauschern
		var horn := _mat(Color(0.5, 0.42, 0.32), 0.85)
		for s in [-1, 1]:
			_mi(a.head, _sphere(0.017), horn, Vector3(s * 0.03, 0.39, -0.16))
			var beam := Node3D.new()
			a.head.add_child(beam)
			beam.position = Vector3(s * 0.03, 0.39, -0.16)
			beam.rotation = Vector3(0.15, 0, s * 0.14)
			var c := CylinderMesh.new()
			c.top_radius = 0.006
			c.bottom_radius = 0.013
			c.height = 0.2
			c.radial_segments = 5
			_mi(beam, c, horn, Vector3(0, 0.1, 0))
			var t := CylinderMesh.new()
			t.top_radius = 0.004
			t.bottom_radius = 0.008
			t.height = 0.07
			t.radial_segments = 4
			_mi(beam, t, horn, Vector3(0, 0.1, -0.03), Vector3(-1.0, 0, 0)) # Vordersprosse
			_mi(beam, t, horn, Vector3(0, 0.16, 0.025), Vector3(0.9, 0, 0)) # Hintersprosse

# ---------------- Wolf ----------------
static func _wolf(a) -> void:
	var top := Color(0.4, 0.38, 0.34) if a.variant == 0 else Color(0.28, 0.26, 0.24)
	var bot := Color(0.7, 0.67, 0.6)
	var key := "wolf%d" % a.variant
	if not _cache.has(key):
		var zs := [-0.5, -0.4, -0.22, 0.0, 0.2, 0.37, 0.47]
		var ys := [0.68, 0.68, 0.66, 0.63, 0.63, 0.64, 0.63]
		var pts := []
		for i in zs.size():
			pts.append(Vector3(0, ys[i], zs[i]))
		_cache[key] = loft(pts, [0.08, 0.12, 0.13, 0.11, 0.1, 0.11, 0.06], [0.11, 0.17, 0.19, 0.15, 0.12, 0.13, 0.07], _rep(top.darkened(0.1), 7), _rep(bot, 7), 12, 6)
		_cache[key + "_neck"] = loft([Vector3(0, -0.04, 0.08), Vector3(0, 0.06, -0.03), Vector3(0, 0.14, -0.12)], [0.11, 0.1, 0.085], [0.15, 0.13, 0.1], _rep(top, 3), _rep(bot, 3), 10, 7)
		_cache[key + "_head"] = loft([Vector3(0, 0.19, -0.08), Vector3(0, 0.2, -0.17), Vector3(0, 0.16, -0.27), Vector3(0, 0.135, -0.36), Vector3(0, 0.13, -0.39)],
			[0.075, 0.08, 0.042, 0.028, 0.02], [0.075, 0.075, 0.042, 0.027, 0.02], [top, top, top, top.darkened(0.2), top.darkened(0.4)], [bot, bot, bot, bot, top], 10, 8)
		_cache[key + "_tail"] = loft([Vector3(0, 0.64, 0.46), Vector3(0, 0.58, 0.6), Vector3(0, 0.47, 0.72), Vector3(0, 0.37, 0.77)],
			[0.035, 0.055, 0.05, 0.022], [0.035, 0.06, 0.05, 0.022], [top, top, top.darkened(0.2), top.darkened(0.5)], [bot, bot, top, top.darkened(0.5)], 8, 9)
	_mi(a.body, _cache[key], _vc_mat())
	_mi(a.body, _cache[key + "_tail"], _vc_mat())
	var paw := top.darkened(0.35)
	for p in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		var hind: bool = p[1] > 0
		var lg := _leg(a.body, Vector3(p[0] * 0.075, 0.62, 0.36 if hind else -0.33), 0.28, 0.32, 0.07 if hind else 0.055, 0.032, 0.02, top, bot, paw, hind, key + ("h" if hind else "f"))
		a.legs.append(lg[0])
		a.knees.append(lg[1])
	a.head = Node3D.new()
	a.body.add_child(a.head)
	a.head.position = Vector3(0, 0.72, -0.44)
	_mi(a.head, _cache[key + "_neck"], _vc_mat())
	_mi(a.head, _cache[key + "_head"], _vc_mat())
	_mi(a.head, _sphere(0.02), _mat(Color(0.04, 0.04, 0.04), 0.3), Vector3(0, 0.135, -0.395))
	var ear := PrismMesh.new()
	ear.size = Vector3(0.065, 0.1, 0.025)
	for s in [-1, 1]:
		_mi(a.head, _sphere(0.011), _mat(Color(0.55, 0.45, 0.15), 0.2), Vector3(s * 0.045, 0.215, -0.2))
		_eye(a, Vector3(s * 0.05, 0.218, -0.208))
		a.ears.append(_mi(a.head, ear, _mat(top.darkened(0.1)), Vector3(s * 0.045, 0.29, -0.12), Vector3(0, 0, s * 0.25)))

# ---------------- Wildschwein ----------------
static func _boar(a) -> void:
	var top := Color(0.2, 0.17, 0.14) if a.variant != 2 else Color(0.4, 0.31, 0.22)
	var bot := top.lightened(0.12)
	var key := "boar%d" % a.variant
	if not _cache.has(key):
		var zs := [-0.55, -0.42, -0.2, 0.05, 0.3, 0.48, 0.57]
		var ys := [0.55, 0.57, 0.56, 0.52, 0.5, 0.5, 0.48]
		var pts := []
		for i in zs.size():
			pts.append(Vector3(0, ys[i], zs[i]))
		_cache[key] = loft(pts, [0.13, 0.19, 0.21, 0.2, 0.19, 0.16, 0.06], [0.2, 0.29, 0.31, 0.27, 0.24, 0.2, 0.08], _rep(top.darkened(0.2), 7), _rep(bot, 7), 14, 10)
		_cache[key + "_head"] = loft([Vector3(0, 0.0, 0.06), Vector3(0, -0.02, -0.1), Vector3(0, -0.06, -0.25), Vector3(0, -0.1, -0.38), Vector3(0, -0.11, -0.43)],
			[0.16, 0.14, 0.095, 0.06, 0.055], [0.2, 0.17, 0.11, 0.065, 0.06], _rep(top, 5), _rep(bot, 5), 12, 11)
		_cache[key + "_mane"] = loft([Vector3(0, 0.8, -0.5), Vector3(0, 0.86, -0.3), Vector3(0, 0.82, -0.05), Vector3(0, 0.74, 0.2)],
			[0.03, 0.045, 0.04, 0.02], [0.05, 0.07, 0.06, 0.03], _rep(top.darkened(0.4), 4), _rep(top.darkened(0.3), 4), 6, 12)
	_mi(a.body, _cache[key], _vc_mat())
	_mi(a.body, _cache[key + "_mane"], _vc_mat())
	var hoof := Color(0.06, 0.05, 0.05)
	for p in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		var hind: bool = p[1] > 0
		var lg := _leg(a.body, Vector3(p[0] * 0.11, 0.42, 0.38 if hind else -0.36), 0.2, 0.21, 0.08 if hind else 0.07, 0.042, 0.032, top, bot, hoof, hind, key + ("h" if hind else "f"))
		a.legs.append(lg[0])
		a.knees.append(lg[1])
	a.head = Node3D.new()
	a.body.add_child(a.head)
	a.head.position = Vector3(0, 0.56, -0.52)
	_mi(a.head, _cache[key + "_head"], _vc_mat())
	var disc := CylinderMesh.new()
	disc.top_radius = 0.058
	disc.bottom_radius = 0.058
	disc.height = 0.03
	disc.radial_segments = 10
	_mi(a.head, disc, _mat(Color(0.32, 0.22, 0.2), 0.4), Vector3(0, -0.11, -0.44), Vector3(PI / 2, 0, 0))
	var ear := PrismMesh.new()
	ear.size = Vector3(0.07, 0.1, 0.025)
	for s in [-1, 1]:
		_mi(a.head, _sphere(0.012), _mat(Color(0.03, 0.03, 0.03), 0.2), Vector3(s * 0.085, 0.03, -0.17))
		_eye(a, Vector3(s * 0.09, 0.035, -0.175))
		a.ears.append(_mi(a.head, ear, _mat(top.darkened(0.2)), Vector3(s * 0.09, 0.16, -0.02), Vector3(-0.3, 0, s * 0.5)))
		if a.variant == 1:
			var tusk := CylinderMesh.new()
			tusk.top_radius = 0.003
			tusk.bottom_radius = 0.012
			tusk.height = 0.08
			tusk.radial_segments = 5
			_mi(a.head, tusk, _mat(Color(0.9, 0.87, 0.78), 0.4), Vector3(s * 0.065, -0.08, -0.36), Vector3(-0.3, 0, -s * 0.7))
