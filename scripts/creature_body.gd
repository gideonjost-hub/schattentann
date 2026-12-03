extends Node3D
## Körper des Hohlen (~3 m): hager, Buckel, Arme bis unter die Knie, Krallen, nacktes Gesicht, Geäst-Geweih, leuchtende Augen.
const Fauna := preload("res://scripts/fauna.gd")
## Gelenke als Node3D-Pivots, Animation prozedural (Gehen, Anschleichen, Sprint, Brüllen, Ausholen, Schlag, Wurf, Tod). Blick nach -z.

var hips: Node3D
var spine: Node3D
var chest: Node3D
var neck: Node3D
var head: Node3D
var jaw: Node3D
var arms: Array = [] # je {sh, el, wr, fingers[]}
var legs: Array = [] # je {hip, kn, an}
var eyes: Array[MeshInstance3D] = []
var eye_mat: StandardMaterial3D
var glow_mat: StandardMaterial3D
var fur: StandardMaterial3D
var skin: StandardMaterial3D
var head_marker: Node3D
var chest_marker: Node3D
var hand_rock: MeshInstance3D

var cur_speed := 0.0
var walk_phase := 0.0
var hunch := 0.1
var arm_raise := 0.0
var windup := 0.0
var attack_t := 99.0
var roar_t := 99.0
var death_t := -1.0
var look_target := Vector3.INF

func _noise_normal(freq: float, strength: float) -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = strength
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_CELLULAR
	fn.frequency = freq
	fn.fractal_octaves = 3
	nt.noise = fn
	return nt

func build_body() -> void:
	# Geformte Körperteile (Loft wie bei den Tieren), Farben als Vertexfarben, dazu Rauheits-/Normalrauschen
	fur = _vc_mat(0.95, _noise_normal(0.09, 14.0), 1.0, 0.25)
	skin = _vc_mat(0.62, _noise_normal(0.05, 6.0), 0.9, 0.15)
	var horn := _flat(Color(0.2, 0.17, 0.13))
	horn.roughness = 0.95
	var lichen := _flat(Color(0.36, 0.42, 0.31))
	var claw := _flat(Color(0.07, 0.06, 0.05))
	claw.roughness = 0.4
	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.9, 0.85, 0.6)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.78, 0.4)
	eye_mat.emission_energy_multiplier = 6.0
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Farben: Fell fast schwarz mit Braunstich, Haut aschgrau, Schädel knochenbleich
	var F1 := Color(0.075, 0.064, 0.052)
	var F2 := Color(0.13, 0.11, 0.088)
	var S1 := Color(0.3, 0.28, 0.25)
	var S2 := Color(0.19, 0.17, 0.15)
	var B1 := Color(0.56, 0.52, 0.44)
	var B2 := Color(0.33, 0.3, 0.25)
	var rng := RandomNumberGenerator.new()
	var fur_p := _flat(F1) # Grundformen ohne Vertexfarben
	fur_p.roughness = 0.95
	fur_p.normal_enabled = true
	fur_p.normal_texture = fur.normal_texture
	fur_p.uv1_triplanar = true
	var skin_p := _flat(B2)
	skin_p.roughness = 0.65
	rng.seed = 13

	hips = _pivot(self, Vector3(0, 1.42, 0))
	_loft(hips, [Vector3(0, -0.16, 0.02), Vector3(0, 0.0, 0.0), Vector3(0, 0.16, 0.0)], [0.2, 0.27, 0.22], [0.15, 0.19, 0.15], [F2, F1, F1], [F2, F2, F2], fur)
	spine = _pivot(hips, Vector3(0, 0.1, 0))
	# eingefallener Bauch
	_loft(spine, [Vector3(0, 0.0, 0.0), Vector3(0, 0.22, 0.02), Vector3(0, 0.45, 0.03), Vector3(0, 0.66, 0.05)], [0.2, 0.16, 0.19, 0.25], [0.14, 0.1, 0.13, 0.17], [S2, S2, S1, S1], [S2, S2, S2, S2], skin)
	chest = _pivot(spine, Vector3(0, 0.6, 0))
	# Brustkorb mit Buckel (Rücken = +z), Schulterpartie breit
	_loft(chest, [Vector3(0, -0.04, 0.05), Vector3(0, 0.2, 0.09), Vector3(0, 0.44, 0.13), Vector3(0, 0.62, 0.1), Vector3(0, 0.74, 0.02)],
		[0.25, 0.34, 0.41, 0.36, 0.17], [0.17, 0.25, 0.28, 0.24, 0.13], [F2, F1, F1, F1, F1], [F2, F2, F2, F2, F2], fur, 14)
	_loft(chest, [Vector3(0, 0.2, 0.22), Vector3(0, 0.42, 0.3), Vector3(0, 0.62, 0.22)], [0.2, 0.26, 0.18], [0.1, 0.12, 0.09], [F1, F1, F1], [F1, F1, F1], fur)
	# Wirbelgrat
	for i in 7:
		var y := 0.1 + i * 0.09
		var z := 0.3 + sin(float(i) / 6.0 * PI) * 0.12
		_part(chest, _cone(0.03, 0.1 - absf(i - 3) * 0.01), horn, Vector3(0, y, z), Vector3.ONE, Vector3(1.3, 0, 0))
	chest_marker = _pivot(chest, Vector3(0, 0.25, -0.2))
	neck = _pivot(chest, Vector3(0, 0.62, -0.12))
	_loft(neck, [Vector3(0, -0.06, 0.06), Vector3(0, 0.1, -0.02), Vector3(0, 0.27, -0.13)], [0.13, 0.095, 0.08], [0.12, 0.085, 0.075], [F1, F1, S2], [F2, S2, S2], fur)
	head = _pivot(neck, Vector3(0, 0.26, -0.14))
	head_marker = _pivot(head, Vector3(0, 0.08, -0.12))
	# langer, knochiger Schädel mit Schnauze
	_loft(head, [Vector3(0, 0.08, 0.1), Vector3(0, 0.11, 0.02), Vector3(0, 0.09, -0.08), Vector3(0, 0.04, -0.18), Vector3(0, 0.0, -0.27)],
		[0.09, 0.125, 0.115, 0.075, 0.04], [0.1, 0.13, 0.11, 0.07, 0.045], [B2, B1, B1, B1, B2], [S2, B2, B2, B2, B2], skin, 14)
	# Augenglanz: weicher, additiver Lichtfleck (nur nachts)
	var glow_q := QuadMesh.new()
	glow_q.size = Vector2(0.09, 0.09)
	glow_mat = StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.no_depth_test = false
	glow_mat.albedo_color = Color(1.0, 0.75, 0.35, 0.0)
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = gr
	glow_mat.albedo_texture = gt
	for sx in [-1.0, 1.0]:
		# Brauenwulst, Wangenknochen, tiefe Augenhöhle mit Glanz
		_part(head, _capsule(0.03, 0.13), skin_p, Vector3(sx * 0.06, 0.155, -0.12), Vector3(1, 1, 0.8), Vector3(0.2, 0, PI * 0.5 + sx * 0.35))
		_part(head, _capsule(0.022, 0.12), skin_p, Vector3(sx * 0.085, 0.04, -0.1), Vector3.ONE, Vector3(PI * 0.5, sx * 0.25, 0))
		var sock := _part(head, _sphere(0.038), _flat(Color(0.012, 0.01, 0.008)), Vector3(sx * 0.058, 0.1, -0.145), Vector3(1, 0.8, 0.7))
		sock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var e := _part(head, _sphere(0.016), eye_mat, Vector3(sx * 0.058, 0.098, -0.168), Vector3.ONE)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eyes.append(e)
		var g := _part(head, glow_q, glow_mat, Vector3(sx * 0.058, 0.098, -0.19), Vector3.ONE)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jaw = _pivot(head, Vector3(0, -0.04, -0.06))
	_loft(jaw, [Vector3(0, 0.0, 0.04), Vector3(0, -0.02, -0.08), Vector3(0, -0.01, -0.19)], [0.075, 0.06, 0.035], [0.035, 0.03, 0.022], [B2, B2, B2], [S2, S2, S2], skin)
	for i in 6: # Zähne oben und unten
		var tx := (i - 2.5) * 0.016
		_part(head, _cone(0.007, 0.04), _flat(Color(0.7, 0.65, 0.5)), Vector3(tx, -0.035, -0.24 + absf(i - 2.5) * 0.008), Vector3.ONE, Vector3(PI, 0, 0))
		_part(jaw, _cone(0.006, 0.03), _flat(Color(0.62, 0.57, 0.44)), Vector3(tx * 0.8, 0.012, -0.16 + absf(i - 2.5) * 0.008), Vector3.ONE)
	# Geweih: knorrige Äste mit Flechten
	for sx in [-1.0, 1.0]:
		_branch(head, Vector3(sx * 0.08, 0.2, 0.03), Vector3(sx * 0.6, 1.0, 0.3).normalized(), 0.5, 0.032, 3, horn, lichen, rng)
	# Arme: Schulter -> Ellbogen -> Handgelenk -> 4 lange Krallenfinger
	for sx in [-1.0, 1.0]:
		var sh := _pivot(chest, Vector3(sx * 0.42, 0.45, 0.02))
		_part(sh, _sphere(0.11), fur_p, Vector3(sx * -0.04, 0.03, 0.03), Vector3(1.1, 0.9, 1.0))
		_loft(sh, [Vector3(0, 0.02, 0), Vector3(0, -0.18, 0.01), Vector3(0, -0.5, 0), Vector3(0, -0.74, 0.01)], [0.085, 0.07, 0.05, 0.045], [0.08, 0.068, 0.05, 0.045], [F1, F1, F2, S2], [F1, F1, F2, S2], fur)
		var el := _pivot(sh, Vector3(0, -0.72, 0))
		_loft(el, [Vector3(0, 0.02, 0.01), Vector3(0, -0.2, 0.0), Vector3(0, -0.55, 0), Vector3(0, -0.74, 0)], [0.05, 0.048, 0.032, 0.03], [0.048, 0.045, 0.03, 0.026], [S2, S2, S2, S2], [S2, S2, S2, S2], skin)
		var wr := _pivot(el, Vector3(0, -0.74, 0))
		_loft(wr, [Vector3(0, 0.0, 0), Vector3(0, -0.06, -0.005), Vector3(0, -0.12, -0.01)], [0.045, 0.07, 0.065], [0.03, 0.035, 0.025], [S2, S2, S2], [S2, S2, S2], skin)
		var fingers := []
		for f in 4:
			var fp := _pivot(wr, Vector3((f - 1.5) * 0.034, -0.11, -0.012))
			var fl := 0.2 + (0.04 if f in [1, 2] else 0.0)
			_loft(fp, [Vector3(0, 0, 0), Vector3(0, -fl * 0.5, -0.005), Vector3(0, -fl, -0.01)], [0.014, 0.011, 0.008], [0.013, 0.01, 0.007], [S2, S2, S2], [S2, S2, S2], skin, 6)
			_part(fp, _cone(0.01, 0.08), claw, Vector3(0, -fl - 0.035, -0.02), Vector3.ONE, Vector3(PI + 0.35, 0, 0))
			fingers.append(fp)
		arms.append({"sh": sh, "el": el, "wr": wr, "fingers": fingers, "side": sx})
	# Beine: Hüfte -> Knie -> Knöchel -> langer Fuß mit Krallenzehen
	for sx in [-1.0, 1.0]:
		var hp := _pivot(hips, Vector3(sx * 0.2, -0.05, 0))
		_loft(hp, [Vector3(0, 0.06, 0.01), Vector3(0, -0.2, 0.02), Vector3(0, -0.5, 0.0), Vector3(0, -0.7, 0.0)], [0.14, 0.12, 0.075, 0.06], [0.15, 0.13, 0.08, 0.06], [F1, F1, F2, F2], [F1, F1, F2, F2], fur)
		var kn := _pivot(hp, Vector3(0, -0.68, 0))
		_loft(kn, [Vector3(0, 0.02, 0.0), Vector3(0, -0.15, 0.025), Vector3(0, -0.45, 0.01), Vector3(0, -0.68, 0)], [0.065, 0.07, 0.04, 0.034], [0.07, 0.08, 0.045, 0.034], [S2, S2, S2, S2], [S2, S2, S2, S2], skin)
		var an := _pivot(kn, Vector3(0, -0.66, 0))
		_loft(an, [Vector3(0, -0.01, 0.05), Vector3(0, -0.05, -0.06), Vector3(0, -0.07, -0.24)], [0.05, 0.065, 0.05], [0.04, 0.035, 0.025], [S2, S2, S2], [S2, S2, S2], skin)
		for t in 3:
			_part(an, _cone(0.014, 0.08), claw, Vector3((t - 1) * 0.04, -0.07, -0.28), Vector3.ONE, Vector3(-PI * 0.5 - 0.3, 0, 0))
		legs.append({"hip": hp, "kn": kn, "an": an, "side": sx})
	# Zottelsträhnen an Schultern, Buckel, Hüften und Oberarmen (bricht die Silhouette)
	var shag := CylinderMesh.new()
	shag.top_radius = 0.035
	shag.bottom_radius = 0.0
	shag.height = 1.0
	shag.radial_segments = 4
	shag.rings = 1
	for i in 30:
		var host: Node3D
		var p: Vector3
		if i < 14:
			host = chest
			var a := rng.randf_range(-1.7, 1.7)
			p = Vector3(sin(a) * 0.36, rng.randf_range(0.2, 0.62), 0.06 + cos(a) * 0.22)
		elif i < 22:
			host = arms[i % 2]["sh"]
			p = Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.45, 0.0), rng.randf_range(-0.03, 0.07))
		else:
			host = hips
			var a2 := rng.randf_range(-PI, PI)
			p = Vector3(sin(a2) * 0.24, rng.randf_range(-0.05, 0.12), cos(a2) * 0.16)
		var ln := rng.randf_range(0.18, 0.38)
		var outw := Vector3(p.x, 0, p.z).normalized()
		var s := _part(host, shag, fur_p, p - Vector3(0, ln * 0.5, 0) + outw * 0.015, Vector3(rng.randf_range(0.7, 1.3), ln, 0.7),
			Vector3(rng.randf_range(-0.15, 0.15) - outw.z * 0.18, rng.randf_range(0, TAU), outw.x * 0.18))
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Stein für den Wurf
	hand_rock = MeshInstance3D.new()
	hand_rock.mesh = _sphere(0.14)
	hand_rock.material_override = _flat(Color(0.35, 0.34, 0.32))
	hand_rock.visible = false
	arms[1]["wr"].add_child(hand_rock)
	hand_rock.position = Vector3(0, -0.15, -0.05)

func _vc_mat(rough: float, nrm: Texture2D, nscale: float, rim: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.normal_enabled = true
	m.normal_texture = nrm
	m.normal_scale = nscale
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(2.5, 2.5, 2.5)
	m.rim_enabled = true
	m.rim = rim
	m.rim_tint = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _loft(parent: Node3D, pts: Array, rx: Array, rz: Array, top: Array, bot: Array, mat: Material, seg := 10) -> MeshInstance3D:
	# Mittellinie und Radien per Catmull-Rom verfeinern (3 Zwischenschnitte je Abschnitt) -> runde Silhouette
	var P := []
	var X := []
	var Z := []
	var T := []
	var Bc := []
	var n := pts.size()
	for i in n - 1:
		for k in 3:
			var u := k / 3.0
			var i0 := maxi(i - 1, 0)
			var i3 := mini(i + 2, n - 1)
			P.append(_cr(pts[i0], pts[i], pts[i + 1], pts[i3], u))
			X.append(maxf(0.003, _cr(rx[i0], rx[i], rx[i + 1], rx[i3], u)))
			Z.append(maxf(0.003, _cr(rz[i0], rz[i], rz[i + 1], rz[i3], u)))
			T.append((top[i] as Color).lerp(top[i + 1], u))
			Bc.append((bot[i] as Color).lerp(bot[i + 1], u))
	P.append(pts[n - 1])
	X.append(rx[n - 1])
	Z.append(rz[n - 1])
	T.append(top[n - 1])
	Bc.append(bot[n - 1])
	return _part(parent, Fauna.loft(P, X, Z, T, Bc, seg, n * 7 + seg), mat, Vector3.ZERO, Vector3.ONE)

func _cr(p0, p1, p2, p3, u: float):
	return 0.5 * ((2.0 * p1) + (p2 - p0) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (3.0 * p1 - p0 - 3.0 * p2 + p3) * u * u * u)
func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m

func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	return n

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	return mi

func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2.0)
	m.radial_segments = 12
	m.rings = 6
	return m

func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 8
	return m

func _cone(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 6
	return m

func _branch(parent: Node3D, pos: Vector3, dir: Vector3, length: float, r: float, depth: int, mat: Material, lichen: Material, rng: RandomNumberGenerator) -> void:
	var n := _pivot(parent, pos)
	var up := dir
	var side := up.cross(Vector3.FORWARD).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	n.basis = Basis(side, up, side.cross(up)).orthonormalized()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.6
	cm.bottom_radius = r
	cm.height = length
	cm.radial_segments = 6
	_part(n, cm, mat, Vector3(0, length * 0.5, 0), Vector3.ONE)
	if rng.randf() < 0.6:
		_part(n, _sphere(r * 1.3), lichen, Vector3(0, length * rng.randf_range(0.3, 0.8), 0), Vector3(1, 0.6, 1))
	if depth <= 0:
		return
	for k in 2:
		var d2 := (up + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(0.0, 0.5), rng.randf_range(-0.5, 0.5))).normalized()
		var local := n.basis.inverse() * d2
		_branch(n, Vector3(0, length * rng.randf_range(0.6, 0.95), 0), local, length * 0.62, r * 0.65, depth - 1, mat, lichen, rng)

func roar() -> void:
	roar_t = 0.0
	Sfx.roar(global_position)

## Animation je Bild
func animate(dt: float, alive: bool) -> void:
	if death_t >= 0.0:
		_death_anim(dt)
		return
	var sp := cur_speed
	var run := clampf((sp - 3.0) / 5.0, 0.0, 1.0)
	walk_phase += dt * (sp * (1.5 - run * 0.5)) * 1.1
	var s := sin(walk_phase)
	var amp := clampf(sp / 3.0, 0.0, 1.0) * lerpf(0.45, 0.85, run)
	# Haltung: Buckel / Anschleichen
	var h := hunch + run * 0.25
	hips.position.y = 1.42 - h * 0.3 - absf(cos(walk_phase)) * 0.05 * amp
	spine.rotation.x = -(0.25 + h * 0.6)
	chest.rotation.x = -(0.15 + h * 0.3)
	neck.rotation.x = 0.45 + h * 0.5
	for i in 2:
		var lg: Dictionary = legs[i]
		var ph := s if i == 0 else -s
		lg["hip"].rotation.x = ph * amp * 0.6 + h * 0.35
		lg["kn"].rotation.x = -(maxf(0.0, -ph) * amp * 1.1 + 0.15 + h * 0.5)
		lg["an"].rotation.x = h * 0.2 + maxf(0.0, ph) * amp * 0.3
		var ar: Dictionary = arms[i]
		ar["sh"].rotation.x = -ph * amp * 0.5 + 0.15 + h * 0.4
		ar["sh"].rotation.z = ar["side"] * 0.12
		ar["el"].rotation.x = 0.25 + run * 0.6
		for f in ar["fingers"]:
			f.rotation.x = 0.4 + sin(walk_phase * 0.3 + f.get_index()) * 0.1
	# Brüllen: Kopf hoch, Arme auseinander, Maul auf
	roar_t += dt
	var rk := 0.0
	if roar_t < 1.4:
		rk = sin(roar_t / 1.4 * PI)
	neck.rotation.x -= rk * 0.9
	head.rotation.x = -rk * 0.4
	jaw.rotation.x = rk * 0.6 + windup * 0.4
	for ar in arms:
		ar["sh"].rotation.z = ar["side"] * (0.12 + rk * 0.9)
	# Ausholen (rechte Pranke hoch), Schlag, Wurf
	var right: Dictionary = arms[1]
	if windup > 0.0:
		right["sh"].rotation.x = lerpf(right["sh"].rotation.x, -2.4, windup)
		right["el"].rotation.x = lerpf(right["el"].rotation.x, 1.1, windup)
		windup = maxf(0.0, windup - dt * 1.5)
	attack_t += dt
	if attack_t < 0.45:
		var k := attack_t / 0.45
		right["sh"].rotation.x = lerpf(-2.4, 0.6, k)
		right["sh"].rotation.z = lerpf(0.2, -0.5, k)
		right["el"].rotation.x = lerpf(1.0, 0.2, k)
	if arm_raise > 0.0:
		right["sh"].rotation.x = -2.8 * arm_raise
		right["el"].rotation.x = 1.2 * arm_raise
	hand_rock.visible = arm_raise > 0.05
	# Kopf zum Ziel drehen
	if look_target != Vector3.INF:
		var to := look_target - head.global_position
		var local := global_transform.basis.inverse() * to
		var yaw_t := clampf(atan2(-local.x, -local.z), -1.0, 1.0)
		head.rotation.y = lerpf(head.rotation.y, yaw_t, minf(1.0, dt * 4.0))
	# Augen nur nachts sichtbar
	var nf := G.night_factor()
	eye_mat.emission_energy_multiplier = lerpf(0.5, 8.0, nf) if alive else 0.0
	glow_mat.albedo_color.a = nf * 0.8 if alive else 0.0

func _death_anim(dt: float) -> void:
	death_t += dt
	var t := death_t
	var a := smoothstep(0.0, 1.2, t) # zurückgeworfen
	var b := smoothstep(1.0, 2.0, t) # Knie knicken
	var c := smoothstep(1.8, 3.0, t) # nach vorn
	neck.rotation.x = lerpf(0.5, -0.8, a) * (1.0 - c)
	jaw.rotation.x = a * 0.7 * (1.0 - c)
	for lg in legs:
		lg["kn"].rotation.x = -b * 1.6
		lg["hip"].rotation.x = b * 1.2
	hips.position.y = lerpf(1.42, 0.6, b) - c * 0.35
	spine.rotation.x = lerpf(-0.3, -1.45, c)
	for ar in arms:
		ar["sh"].rotation.x = lerpf(0.2, -1.4, c)
		for f in ar["fingers"]:
			f.rotation.x = 0.4 + (sin(t * 9.0) * 0.3 if t > 3.0 and t < 5.0 else 0.0)
	eye_mat.emission_energy_multiplier = maxf(0.0, 6.0 - t * 2.0)
	glow_mat.albedo_color.a = maxf(0.0, 0.8 - t * 0.4)
