extends Node3D
## Körper des Hohlen (~3 m): hager, Buckel, Arme bis unter die Knie, Krallen, nacktes Gesicht, Geäst-Geweih, leuchtende Augen.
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
	fur = StandardMaterial3D.new()
	fur.albedo_color = Color(0.16, 0.13, 0.1)
	fur.roughness = 1.0
	fur.normal_enabled = true
	fur.normal_texture = _noise_normal(0.09, 14.0)
	fur.normal_scale = 1.6
	fur.uv1_triplanar = true
	fur.uv1_scale = Vector3(2.5, 2.5, 2.5)
	fur.rim_enabled = true
	fur.rim = 0.55
	fur.rim_tint = 0.35
	skin = StandardMaterial3D.new()
	skin.albedo_color = Color(0.36, 0.32, 0.29)
	skin.roughness = 0.7
	skin.normal_enabled = true
	skin.normal_texture = _noise_normal(0.05, 5.0)
	skin.uv1_triplanar = true
	skin.uv1_scale = Vector3(3, 3, 3)
	skin.subsurf_scatter_enabled = false
	var horn := StandardMaterial3D.new()
	horn.albedo_color = Color(0.3, 0.26, 0.2)
	horn.roughness = 0.9
	var lichen := StandardMaterial3D.new()
	lichen.albedo_color = Color(0.42, 0.48, 0.36)
	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.9, 0.85, 0.6)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.82, 0.45)
	eye_mat.emission_energy_multiplier = 6.0
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	hips = _pivot(self, Vector3(0, 1.42, 0))
	_part(hips, _capsule(0.26, 0.6), fur, Vector3(0, 0.05, 0), Vector3(1.15, 1, 0.85), Vector3(0, 0, PI * 0.5))
	spine = _pivot(hips, Vector3(0, 0.1, 0))
	# Bauch: eingefallen, nackt; Brustkorb mit Rippen
	_part(spine, _capsule(0.2, 0.55), skin, Vector3(0, 0.3, 0.02), Vector3(1.0, 1, 0.75))
	for i in 5:
		_part(spine, _capsule(0.035, 0.42 - i * 0.03), skin, Vector3(0, 0.42 + i * 0.075, -0.1), Vector3(1, 1, 1), Vector3(0, 0, PI * 0.5))
	chest = _pivot(spine, Vector3(0, 0.6, 0))
	_part(chest, _capsule(0.34, 0.7), fur, Vector3(0, 0.25, 0.06), Vector3(1.25, 1, 0.9))
	# Buckel
	_part(chest, _capsule(0.3, 0.5), fur, Vector3(0, 0.48, 0.2), Vector3(1.1, 0.9, 1.0), Vector3(0.6, 0, 0))
	chest_marker = _pivot(chest, Vector3(0, 0.25, -0.2))
	neck = _pivot(chest, Vector3(0, 0.62, -0.12))
	_part(neck, _capsule(0.12, 0.35), fur, Vector3(0, 0.12, -0.05), Vector3(1, 1, 1), Vector3(0.5, 0, 0))
	head = _pivot(neck, Vector3(0, 0.26, -0.14))
	head_marker = _pivot(head, Vector3(0, 0.08, -0.12))
	# Schädel, Stirn, Brauenbögen, Schnauze
	_part(head, _sphere(0.19), skin, Vector3(0, 0.08, 0), Vector3(0.95, 1.05, 1.1))
	_part(head, _sphere(0.1), skin, Vector3(0, 0.0, -0.17), Vector3(1.0, 0.8, 1.2))
	for sx in [-1.0, 1.0]:
		_part(head, _capsule(0.04, 0.16), skin, Vector3(sx * 0.07, 0.13, -0.15), Vector3(1, 1, 1), Vector3(0, 0, PI * 0.5 + sx * 0.3))
		# tiefe Augenhöhle + heller Punkt
		var sock := _part(head, _sphere(0.035), _flat(Color(0.02, 0.015, 0.01)), Vector3(sx * 0.075, 0.08, -0.155), Vector3.ONE)
		var e := _part(head, _sphere(0.014), eye_mat, Vector3(sx * 0.075, 0.08, -0.175), Vector3.ONE)
		eyes.append(e)
		sock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jaw = _pivot(head, Vector3(0, -0.04, -0.06))
	_part(jaw, _capsule(0.06, 0.2), skin, Vector3(0, -0.04, -0.1), Vector3(1.2, 0.6, 1.0), Vector3(PI * 0.5, 0, 0))
	for i in 6: # Zähne
		var tx := (i - 2.5) * 0.022
		_part(head, _cone(0.008, 0.035), _flat(Color(0.75, 0.7, 0.55)), Vector3(tx, -0.06, -0.24), Vector3.ONE, Vector3(PI, 0, 0))
	# Geweih: knorrige Äste mit Flechten
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	for sx in [-1.0, 1.0]:
		_branch(head, Vector3(sx * 0.1, 0.2, 0.02), Vector3(sx * 0.6, 1.0, 0.25).normalized(), 0.55, 0.035, 3, horn, lichen, rng)
	# Arme: Schulter -> Ellbogen -> Handgelenk -> 4 Krallenfinger
	for sx in [-1.0, 1.0]:
		var sh := _pivot(chest, Vector3(sx * 0.42, 0.45, 0.02))
		_part(sh, _sphere(0.14), fur, Vector3(0, 0, 0), Vector3(1.1, 1, 1))
		_part(sh, _capsule(0.09, 0.75), fur, Vector3(0, -0.36, 0), Vector3(1, 1, 1))
		var el := _pivot(sh, Vector3(0, -0.72, 0))
		_part(el, _capsule(0.07, 0.75), fur, Vector3(0, -0.36, 0), Vector3(1, 1, 1))
		var wr := _pivot(el, Vector3(0, -0.74, 0))
		_part(wr, _sphere(0.08), skin, Vector3(0, -0.04, 0), Vector3(0.9, 1.1, 0.6))
		var fingers := []
		for f in 4:
			var fp := _pivot(wr, Vector3((f - 1.5) * 0.035, -0.09, -0.02))
			_part(fp, _capsule(0.014, 0.2), skin, Vector3(0, -0.1, 0), Vector3.ONE)
			_part(fp, _cone(0.012, 0.07), _flat(Color(0.12, 0.1, 0.08)), Vector3(0, -0.23, -0.01), Vector3.ONE, Vector3(PI + 0.3, 0, 0))
			fingers.append(fp)
		arms.append({"sh": sh, "el": el, "wr": wr, "fingers": fingers, "side": sx})
	# Beine: Hüfte -> Knie -> Knöchel -> Fuß mit Krallenzehen
	for sx in [-1.0, 1.0]:
		var hp := _pivot(hips, Vector3(sx * 0.2, -0.05, 0))
		_part(hp, _capsule(0.12, 0.72), fur, Vector3(0, -0.34, 0), Vector3(1, 1, 1))
		var kn := _pivot(hp, Vector3(0, -0.68, 0))
		_part(kn, _capsule(0.085, 0.7), fur, Vector3(0, -0.33, 0), Vector3(1, 1, 1))
		var an := _pivot(kn, Vector3(0, -0.66, 0))
		_part(an, _capsule(0.07, 0.32), skin, Vector3(0, -0.04, -0.12), Vector3(1.2, 0.6, 1), Vector3(PI * 0.5, 0, 0))
		for t in 3:
			_part(an, _cone(0.014, 0.08), _flat(Color(0.12, 0.1, 0.08)), Vector3((t - 1) * 0.04, -0.06, -0.3), Vector3.ONE, Vector3(-PI * 0.5 - 0.3, 0, 0))
		legs.append({"hip": hp, "kn": kn, "an": an, "side": sx})
	# Stein für den Wurf
	hand_rock = MeshInstance3D.new()
	hand_rock.mesh = _sphere(0.14)
	hand_rock.material_override = _flat(Color(0.35, 0.34, 0.32))
	hand_rock.visible = false
	arms[1]["wr"].add_child(hand_rock)
	hand_rock.position = Vector3(0, -0.15, -0.05)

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
