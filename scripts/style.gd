extends Node
## Comic-Stil für alles, was im Code aus Grundformen gebaut wird (Camp, Bauwagen, Gegenstände, Tiere, Hände):
## - Kisten (BoxMesh) bekommen abgerundete Kanten (fängt Licht an den Kanten, wirkt wie Spielzeug/Knetmodell)
## - Materialien: weiches Umlicht (Lambert-Wrap), Randlicht, kräftigere Farben
## Läuft automatisch für jeden neuen MeshInstance3D (node_added); Material/Knoten mit Meta "nostyle" bleiben unberührt.

const SAT := 1.22 # Sättigung der Grundfarben
const VAL := 0.94 # Helligkeit der Grundfarben (Toon-Licht macht die ganze Lichtseite voll hell -> etwas dunkler, sonst brennt Haut aus)

var _pending: Array[MeshInstance3D] = []
var _box_cache := {}
var _done_mats := {}

func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)

func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)

func _on_node_added(n: Node) -> void:
	if n is MeshInstance3D:
		_pending.append(n)

func _process(_dt: float) -> void:
	if _pending.is_empty():
		return
	var list := _pending
	_pending = []
	for mi in list:
		if is_instance_valid(mi) and not mi.has_meta("nostyle"):
			style_mesh(mi)

func style_mesh(mi: MeshInstance3D) -> void:
	var mat := mi.material_override
	if mi.mesh is BoxMesh and _roundable(mat):
		var bm: BoxMesh = mi.mesh
		mi.mesh = rounded_box(bm.size)
		if mat == null:
			mi.material_override = bm.material
			mat = bm.material
	if mat is StandardMaterial3D:
		style_mat(mat)
	elif mi.mesh:
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				style_mat(m)

## Nur ohne Textur oder mit Triplanar-Abbildung runden (die BoxMesh-UV-Aufteilung ändert sich sonst)
func _roundable(mat: Material) -> bool:
	if mat == null:
		return true
	if mat is StandardMaterial3D:
		var m: StandardMaterial3D = mat
		if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			return false
		return m.albedo_texture == null or m.uv1_triplanar
	return false

func style_mat(m: StandardMaterial3D) -> void:
	if _done_mats.has(m) or m.has_meta("nostyle"):
		return
	_done_mats[m] = true
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or m.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return
	if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and m.albedo_color.a < 0.95:
		return # Glas, Rauch, Lichtkegel
	# Comic-Licht: Licht- und Schattenseite mit weicher Kante (Breite = Rauheit, daher 0.3–0.5).
	# Nichtmetalle matt: kein Glanzpunkt und keine Himmelsspiegelung (bei der niedrigen Rauheit spiegelten
	# Hände und Gewehrschaft den Himmel als weiße Flecken). Metall behält Glanz und Rauheit.
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if m.metallic < 0.5:
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.metallic_specular = 0.0
		m.roughness = clampf(m.roughness, 0.3, 0.5)
	# Randlicht: Godot macht es bei niedriger Rauheit schmal und grell -> schwächer und in der Eigenfarbe
	# (sonst weiße Kanten an Daumen und Gewehrschaft im Gegenlicht)
	if not m.rim_enabled:
		m.rim_enabled = true
		m.rim = 0.3
	m.rim = minf(m.rim, 0.18)
	m.rim_tint = maxf(m.rim_tint, 0.85)
	var c := m.albedo_color
	if c.s > 0.08 and c.v > 0.25: # dunkle Töne (Metall, Schatten) nicht bunt machen
		c = Color.from_hsv(c.h, minf(1.0, c.s * SAT), minf(1.0, c.v * VAL), c.a)
	m.albedo_color = c

## Quader mit runden Kanten (Radius nach kleinster Seite), gleiche Größe wie BoxMesh, gecacht
func rounded_box(size: Vector3) -> ArrayMesh:
	var key := "%.3f_%.3f_%.3f" % [size.x, size.y, size.z]
	if _box_cache.has(key):
		return _box_cache[key]
	var mn := minf(size.x, minf(size.y, size.z))
	var r := clampf(mn * 0.22, 0.003, 0.05)
	var seg := 3 if r > 0.012 else 2
	var h := size * 0.5
	var inner := h - Vector3(r, r, r)
	# Stützstellen je Achse: Rundung unten, Rundung oben (Sinus-verteilt)
	var axes := []
	for a in 3:
		var hv: float = h[a]
		var iv: float = inner[a]
		var pts: Array[float] = []
		for i in seg + 1:
			pts.append(-iv - r * cos(PI * 0.5 * float(i) / seg))
		for i in seg + 1:
			pts.append(iv + r * sin(PI * 0.5 * float(i) / seg))
		pts[0] = -hv
		pts[-1] = hv
		axes.append(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 6 Seiten: Normalenachse n, Vorzeichen s, Flächenachsen u, v
	for f in [[0, 1, 1, 2], [0, -1, 2, 1], [1, 1, 2, 0], [1, -1, 0, 2], [2, 1, 0, 1], [2, -1, 1, 0]]:
		var n: int = f[0]
		var s: float = f[1]
		var ua: int = f[2]
		var va: int = f[3]
		var us: Array = axes[ua]
		var vs: Array = axes[va]
		var grid := []
		for j in vs.size():
			var row := []
			for i in us.size():
				var p := Vector3.ZERO
				p[n] = s * h[n]
				p[ua] = us[i]
				p[va] = vs[j]
				var q := p.clamp(-inner, inner)
				var d := p - q
				var nn := d.normalized() if d.length() > 0.00001 else Vector3.ZERO
				if nn == Vector3.ZERO:
					nn[n] = s
				row.append([q + nn * r, nn, Vector2((p[ua] + h[ua]) / size[ua], (p[va] + h[va]) / size[va])])
			grid.append(row)
		for j in vs.size() - 1:
			for i in us.size() - 1:
				var a: Array = grid[j][i]
				var b: Array = grid[j][i + 1]
				var c: Array = grid[j + 1][i + 1]
				var d2: Array = grid[j + 1][i]
				for v in [a, c, b, a, d2, c]: # im Uhrzeigersinn = Vorderseite
					st.set_normal(v[1])
					st.set_uv(v[2])
					st.add_vertex(v[0])
	st.index()
	var mesh := st.commit()
	_box_cache[key] = mesh
	return mesh
