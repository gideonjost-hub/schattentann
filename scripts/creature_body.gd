extends Node3D
## Körper des Biests (~3,3 m): ausgezehrt bis auf Rippen und Sehnen, hoher Buckel unter einer Mähne aus verfilztem Fell,
## langer Hals, knochenbleicher Hirschschädel mit leeren Höhlen und Glutpunkten, schiefes Geweih (eine Seite abgebrochen),
## an dem ein Fetzen von Edwins Absperrband hängt. Arme mit Doppel-Ellbogen bis zum Boden, Beine mit Sprunggelenk.
## Der Körper ist ein durchgehendes Mesh mit Knochen (gebacken von tools/bake_models.gd um die Gelenke aus rig_defs.gd);
## animiert werden wie bisher die Gelenk-Knoten, rig.gd überträgt sie auf die Knochen. Blick nach -z.
## Unheimlich bewegt: im Stehen ruckt die Haltung in Einzelbildern (Stop-Motion), Kopf, Schultern und Finger zucken,
## beim Beobachten legt es den Kopf schief. Die Füße bleiben von selbst auf dem Boden (Hüfthöhe aus der Beinstellung).
const Fauna := preload("res://scripts/fauna.gd")
const Defs := preload("res://scripts/rig_defs.gd")
const Rig := preload("res://scripts/rig.gd")

const L_THIGH := Defs.L_THIGH
const L_SHIN := Defs.L_SHIN
const L_META := Defs.L_META
const FOOT_H := 0.05

var rig: Skeleton3D
var hips: Node3D
var spine: Node3D
var chest: Node3D
var neck: Node3D
var neck2: Node3D
var head: Node3D
var jaw: Node3D
var arms: Array = [] # je {sh, el, el2, wr, fingers[], tips[], side}
var legs: Array = [] # je {hip, kn, an, toe, side}
var eyes: Array[MeshInstance3D] = []
var glows: Array[MeshInstance3D] = [] # Augenglanz, wächst mit der Entfernung (sonst frisst ihn das grobe Pixelraster)
var eye_mat: StandardMaterial3D
var glow_mat: ShaderMaterial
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
var peer := 0.0 # 0..1: Kopf schief legen und vorrecken (Beobachten, Fenster)

# Zucken und Stop-Motion
var _hold := 0.0
var _skipped := 0.0
var _tw_t := 2.0
var _tw := {"hx": 0.0, "hz": 0.0, "hy": 0.0, "sh": 0.0, "fi": 0.0, "nk": 0.0}
var _tw_goal := {"hx": 0.0, "hz": 0.0, "hy": 0.0, "sh": 0.0, "fi": 0.0, "nk": 0.0}
var _tw_left := 0.0
var _tilt := 0.0
var _gait := 1.0
var _t := 0.0

func build_body() -> void:
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.72
	skin.metallic_specular = 0.35
	skin.rim_enabled = true # feiner Saum: Umriss bleibt gegen den dunklen Wald lesbar
	skin.rim = 0.25
	skin.rim_tint = 0.5
	var bone: StandardMaterial3D = skin.duplicate()
	bone.roughness = 0.6
	bone.rim = 0.1
	_fur_mat = ShaderMaterial.new()
	_fur_mat.shader = preload("res://shaders/fur.gdshader")
	_fur_mat.set_shader_parameter("tex", Fauna.fur_tex())
	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.9, 0.85, 0.6)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.78, 0.4)
	eye_mat.emission_energy_multiplier = 6.0
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var r := Defs.beast(self)
	hips = r["hips"]
	spine = r["spine"]
	chest = r["chest"]
	neck = r["neck"]
	neck2 = r["neck2"]
	arms = r["arms"]
	legs = r["legs"]
	var rest := Defs.rest(r["joints"], self)
	rig = Rig.make(self, r["joints"], rest)
	rig.add_mesh(preload("res://assets/models/beast_body.res"), [skin, _fur_mat], rest)
	rig.add_mesh(preload("res://assets/models/beast_ends.res"), [skin], rest)
	for lg in legs: # beim Backen gespreizt, im Stand fast parallel
		(lg["hip"] as Node3D).rotation.z = lg["side"] * 0.03
	chest_marker = _pivot(chest, Vector3(0, 0.3, -0.12))

	head = _pivot(neck2, Vector3(0, 0.25, -0.02))
	head.scale = Vector3.ONE * 1.35
	head_marker = _pivot(head, Vector3(0, 0.08, -0.12))
	_part(head, preload("res://assets/models/beast_skull.res"), bone, Vector3.ZERO, Vector3.ONE)
	jaw = _pivot(head, Vector3(0, -0.005, 0.0))
	_part(jaw, preload("res://assets/models/beast_jaw.res"), bone, Vector3.ZERO, Vector3.ONE)
	# Augenglanz: weicher, additiver Lichtfleck (nur nachts), eigener Shader (zur Kamera gezogen)
	var glow_q := QuadMesh.new()
	glow_q.size = Vector2(0.14, 0.14)
	glow_mat = ShaderMaterial.new()
	glow_mat.shader = preload("res://shaders/eye_glow.gdshader")
	for sx in [-1.0, 1.0]:
		# tief in der leeren Höhle ein Glutpunkt
		var e := _part(head, _sphere(0.007), eye_mat, Vector3(sx * 0.071, 0.095, -0.108), Vector3.ONE)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eyes.append(e)
		var g := _part(head, glow_q, glow_mat, Vector3(sx * 0.074, 0.095, -0.13), Vector3.ONE)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glows.append(g)
	_antlers(bone)
	# Stein für den Wurf
	hand_rock = MeshInstance3D.new()
	hand_rock.mesh = _sphere(0.14)
	hand_rock.material_override = _flat(Color(0.35, 0.34, 0.32))
	hand_rock.visible = false
	arms[1]["wr"].add_child(hand_rock)
	hand_rock.position = Vector3(0, -0.2, -0.06)

## Geweih: links volle Stange mit fünf Enden (bricht bei schweren Kopftreffern ab), rechts nur noch ein zersplitterter Stumpf
## mit einer Sprosse. Am linken hängt rot-weißes Absperrband.
func _antlers(mat: Material) -> void:
	var dark := Color(0.2, 0.155, 0.115)
	var tip := Color(0.62, 0.55, 0.43)
	var tube := func(parent: Node3D, pts: Array, r0: float, r1: float, c1: Color, sd: int) -> void:
		var P := []
		var R := []
		var C := []
		var n := pts.size()
		for i in n - 1:
			for k in 4:
				var u := k / 4.0
				P.append(_cr(pts[maxi(i - 1, 0)], pts[i], pts[i + 1], pts[mini(i + 2, n - 1)], u))
		P.append(pts[n - 1])
		for i in P.size():
			var t := float(i) / (P.size() - 1)
			R.append(lerpf(r0, r1, t) * (1.0 + 0.1 * sin(i * 2.3 + sd)))
			C.append(dark.lerp(c1, t * t))
		_part(parent, Fauna.loft(P, R, R, C, C, 7, sd), mat, Vector3.ZERO, Vector3.ONE)
	antler = _pivot(head, Vector3.ZERO)
	var L: Array = [Vector3(-0.07, 0.2, 0.01), Vector3(-0.17, 0.3, 0.09), Vector3(-0.33, 0.44, 0.13), Vector3(-0.45, 0.64, 0.06), Vector3(-0.47, 0.86, -0.06), Vector3(-0.41, 1.04, -0.16)]
	tube.call(antler, L, 0.03, 0.009, tip, 1)
	for q: Array in [[Vector3(-0.1, 0.23, 0.03), Vector3(-0.12, 0.27, -0.12), Vector3(-0.1, 0.39, -0.22), 0.018],
			[Vector3(-0.2, 0.33, 0.1), Vector3(-0.27, 0.36, -0.03), Vector3(-0.28, 0.5, -0.12), 0.016],
			[Vector3(-0.38, 0.51, 0.12), Vector3(-0.49, 0.56, 0.2), Vector3(-0.6, 0.68, 0.2), 0.017],
			[Vector3(-0.46, 0.68, 0.04), Vector3(-0.58, 0.78, 0.05), Vector3(-0.64, 0.92, 0.0), 0.015],
			[Vector3(-0.47, 0.84, -0.05), Vector3(-0.42, 0.94, 0.03), Vector3(-0.43, 1.05, 0.08), 0.012]]:
		tube.call(antler, [q[0], q[1], q[2]], q[3], 0.004, tip, 2)
	tube.call(head, [Vector3(0.07, 0.2, 0.01), Vector3(0.18, 0.28, 0.1), Vector3(0.29, 0.38, 0.17)], 0.03, 0.023, dark, 3)
	for i in 4: # Splitter an der Bruchstelle
		var a := i * 1.6
		tube.call(head, [Vector3(0.285, 0.375, 0.165) + Vector3(sin(a), cos(a), 0) * 0.012, Vector3(0.32, 0.42 + 0.018 * (i % 2), 0.2) + Vector3(sin(a), cos(a), 0) * 0.016], 0.009, 0.002, tip, 4 + i)
	tube.call(head, [Vector3(0.1, 0.225, 0.03), Vector3(0.15, 0.27, -0.09), Vector3(0.13, 0.38, -0.17)], 0.018, 0.004, tip, 9)
	# Edwins Absperrband: um die Stange gewickelt, ein langer Fetzen hängt herunter
	var img := Image.create(4, 8, false, Image.FORMAT_RGB8)
	for y in 8:
		for x in 4:
			img.set_pixel(x, y, Color(0.5, 0.09, 0.07) if (y + x / 2) % 4 < 2 else Color(0.62, 0.58, 0.5))
	var tm := StandardMaterial3D.new()
	tm.albedo_texture = ImageTexture.create_from_image(img)
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.roughness = 0.8
	tape = _pivot(antler, Vector3(-0.31, 0.43, 0.12))
	for i in 5:
		var q := QuadMesh.new()
		q.size = Vector2(0.045, 0.13)
		var mi := _part(tape, q, tm, Vector3(sin(i * 1.4) * 0.012, -0.05 - i * 0.12, cos(i * 1.9) * 0.012), Vector3.ONE, Vector3(sin(i * 2.1) * 0.25, i * 0.5, sin(i * 1.3) * 0.12))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wrap := CylinderMesh.new()
	wrap.top_radius = 0.031
	wrap.bottom_radius = 0.031
	wrap.height = 0.05
	wrap.radial_segments = 7
	_part(tape, wrap, tm, Vector3(0, 0.0, 0), Vector3.ONE, Vector3(0.3, 0, 0.9))

var _fur_mat: ShaderMaterial
var tape: Node3D # Fetzen Absperrband, pendelt
var antler: Node3D
var limp := 0.0 # lahmes Bein: knickt bei jedem zweiten Schritt ein
var arm_hurt := false # rechter Arm hängt
var stagger_k := 0.0 # taumelt (0…1)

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

func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 10
	m.rings = 6
	return m

func roar() -> void:
	roar_t = 0.0
	Sfx.roar(global_position)

## Bein stellen (Winkel relativ: Hüfte vor +, Knie zurück −, Sprunggelenk vor +), Zehen bleiben waagerecht.
## Gibt die Fallhöhe von der Hüfte bis zum Boden zurück.
func _leg(lg: Dictionary, a1: float, a2: float, a3: float) -> float:
	(lg["hip"] as Node3D).rotation.x = a1
	(lg["kn"] as Node3D).rotation.x = a2
	(lg["an"] as Node3D).rotation.x = a3
	(lg["toe"] as Node3D).rotation.x = -(a1 + a2 + a3)
	return L_THIGH * cos(a1) + L_SHIN * cos(a1 + a2) + L_META * cos(a1 + a2 + a3) + FOOT_H

## Zucken: kurze, harte Ausschläge von Kopf, Hals, Schulter oder Fingern, die langsam zurückgehen
func _twitch(dt: float, calm: bool) -> void:
	_tw_t -= dt
	if _tw_t <= 0.0:
		_tw_t = randf_range(0.8, 2.6) if calm else randf_range(2.5, 6.0)
		_tw_left = randf_range(0.15, 0.5)
		match randi() % 5:
			0: _tw_goal["hz"] = randf_range(0.35, 0.75) * (1.0 if randf() < 0.5 else -1.0)
			1: _tw_goal["hy"] = randf_range(-0.6, 0.6)
			2: _tw_goal["hx"] = randf_range(-0.35, 0.3)
			3: _tw_goal["sh"] = randf_range(0.2, 0.45) * (1.0 if randf() < 0.5 else -1.0)
			_: _tw_goal["fi"] = randf_range(0.5, 1.0)
		if randf() < 0.3:
			_tw_goal["nk"] = randf_range(-0.25, 0.25)
	_tw_left -= dt
	if _tw_left <= 0.0:
		for k in _tw_goal:
			_tw_goal[k] = 0.0
	for k in _tw:
		var goal: float = _tw_goal[k]
		var rate := 40.0 if absf(goal) > absf(_tw[k]) else 2.5 # schnell hin, langsam zurück
		_tw[k] = lerpf(_tw[k], goal, minf(1.0, dt * rate))

## Animation je Bild
func animate(dt: float, alive: bool) -> void:
	if death_t >= 0.0:
		_death_anim(dt)
		return
	_t += dt
	var watching := look_target != Vector3.INF
	var still := cur_speed < 0.6
	var busy := roar_t < 1.4 or attack_t < 0.45 or windup > 0.0 or arm_raise > 0.0
	_twitch(dt, watching and still)
	# Stop-Motion: steht es und beobachtet, springt die Haltung nur in Einzelbildern weiter
	if still and watching and not busy and dt > 0.0:
		_hold -= dt
		_skipped += dt
		if _hold > 0.0:
			_glow(alive)
			return
		dt = _skipped # die ausgelassene Zeit nachholen
		_skipped = 0.0
		_hold = randf_range(0.07, 0.2)
	else:
		_skipped = 0.0
	var sp := cur_speed
	var run := clampf((sp - 3.5) / 5.0, 0.0, 1.0)
	# ungleichmäßiger, hinkender Takt
	_gait = lerpf(_gait, 1.0 + sin(walk_phase * 0.5) * 0.3, minf(1.0, dt * 3.0))
	walk_phase += dt * sp * lerpf(1.05, 0.7, run) * _gait
	var amp := clampf(sp / 2.5, 0.0, 1.0) * lerpf(0.5, 0.75, run)
	var h := clampf(hunch + run * 0.3, 0.0, 1.0)
	var breath := sin(_t * 1.7) * (1.0 - amp)
	# Beine
	var drop := 0.0
	for i in 2:
		var lg: Dictionary = legs[i]
		var ph := walk_phase + (0.0 if i == 0 else PI)
		var s := sin(ph)
		var lift := maxf(0.0, cos(ph)) * amp
		var a1 := 0.42 + h * 1.0 + s * amp * 0.62
		var a2 := -1.05 - h * 1.4 - lift * 1.0
		var a3 := 0.78 + h * 0.6 + lift * 0.55
		drop = maxf(drop, _leg(lg, a1, a2, a3))
	var lp := limp * amp * maxf(0.0, sin(walk_phase))
	hips.position.y = drop - lp * 0.22 - stagger_k * 0.25
	hips.rotation.z = sin(walk_phase) * amp * 0.06 + lp * 0.3 + stagger_k * 0.25
	# Rumpf: Wespentaille beugt sich weit vor, Hals reckt den Kopf nach vorn
	spine.rotation.x = -(0.4 + h * 0.8 + run * 0.2) + breath * 0.02
	spine.rotation.z = -sin(walk_phase) * amp * 0.07
	chest.rotation.x = -(0.3 + h * 0.3) - breath * 0.03
	neck.rotation.x = 0.42 + h * 0.4 + _tw["nk"] - peer * 0.2
	neck.rotation.z = _tw["nk"] * 0.6
	neck2.rotation.x = 0.2 + h * 0.3 + peer * 0.15
	var lean := spine.rotation.x + chest.rotation.x + neck.rotation.x + neck2.rotation.x
	head.rotation.x = -lean + _tw["hx"] - peer * 0.1
	# Arme: hängen lang herab, schlenkern nachlaufend; beim Rennen greifen sie weit nach vorn
	var comp := -(spine.rotation.x + chest.rotation.x)
	for i in 2:
		var ar: Dictionary = arms[i]
		var ph := walk_phase + (PI if i == 0 else 0.0) - 0.5
		var sw := sin(ph) * amp
		(ar["sh"] as Node3D).rotation.x = comp * 0.9 + 0.05 + h * 0.25 + sw * (0.35 + run * 0.6) + run * 0.5
		(ar["sh"] as Node3D).rotation.z = ar["side"] * (0.12 + absf(_tw["sh"]) * (1.0 if signf(_tw["sh"]) == ar["side"] else 0.0))
		(ar["el"] as Node3D).rotation.x = 0.3 + run * 0.45 + maxf(0.0, sw) * 0.3
		(ar["el2"] as Node3D).rotation.x = -0.32 - run * 0.2 + sin(ph - 0.6) * amp * 0.2 # verkehrt herum
		(ar["wr"] as Node3D).rotation.x = 0.15 + sin(ph - 1.0) * amp * 0.25
		var curl: float = 0.35 + _tw["fi"] * (1.0 if i == 1 else 0.6) + sin(_t * 0.9 + i) * 0.08
		var fi := 0
		for f in ar["fingers"]:
			(f as Node3D).rotation.x = curl + sin(_t * 2.3 + fi * 1.7) * 0.05
			fi += 1
		for tp in ar["tips"]:
			(tp as Node3D).rotation.x = curl * 0.9
	# Brüllen: tief vorgebeugt, Kopf nach vorn gestoßen, Maul weit auf, Arme nach vorn-unten mit gespreizten
	# Klauen, alles zittert (früher Arme waagerecht zur Seite – sah aus wie eine T-Pose)
	roar_t += dt
	var rk := 0.0
	if roar_t < 1.4:
		rk = sin(roar_t / 1.4 * PI)
	var shiver := sin(_t * 47.0) * 0.035 * rk
	spine.rotation.x -= rk * 0.35
	chest.rotation.x -= rk * 0.15
	neck.rotation.x -= rk * 0.1
	head.rotation.x += rk * 0.45 + shiver
	spine.rotation.x += stagger_k * 0.75 # wirft den Oberkörper zurück
	head.rotation.x += stagger_k * 0.4
	jaw.rotation.x = stagger_k * 0.6 + rk * 0.95 + windup * 0.4 + peer * 0.12
	for ar in arms:
		(ar["sh"] as Node3D).rotation.z = ar["side"] * (0.12 + rk * 0.18) + shiver
		(ar["sh"] as Node3D).rotation.x -= rk * 0.55
		(ar["el"] as Node3D).rotation.x += rk * 0.55
		(ar["el2"] as Node3D).rotation.x -= rk * 0.25
		(ar["wr"] as Node3D).rotation.x -= rk * 0.4
		for f in ar["fingers"]:
			(f as Node3D).rotation.x -= rk * 0.7
	# Ausholen (rechter Arm hoch), Schlag, Wurf
	var right: Dictionary = arms[1]
	var rsh: Node3D = right["sh"]
	var rel: Node3D = right["el"]
	if windup > 0.0:
		rsh.rotation.x = lerpf(rsh.rotation.x, -2.6, windup)
		rel.rotation.x = lerpf(rel.rotation.x, 0.9, windup)
		windup = maxf(0.0, windup - dt * 1.5)
	attack_t += dt
	if attack_t < 0.45:
		var k := attack_t / 0.45
		rsh.rotation.x = lerpf(-2.6, 0.9, k)
		rsh.rotation.z = lerpf(0.2, -0.6, k)
		rel.rotation.x = lerpf(0.9, 0.1, k)
	if arm_raise > 0.0:
		rsh.rotation.x = -2.9 * arm_raise
		rel.rotation.x = 1.0 * arm_raise
		(right["el2"] as Node3D).rotation.x = 0.4 * arm_raise
	if arm_hurt:
		rsh.rotation = Vector3(0.1 + sin(walk_phase) * 0.15, 0, 0.05)
		rel.rotation.x = 0.05
	hand_rock.visible = arm_raise > 0.05
	# Kopf zum Ziel drehen, beim Beobachten schief legen
	var yaw_t := 0.0
	if watching:
		var to := look_target - head.global_position
		var local := global_transform.basis.inverse() * to
		yaw_t = clampf(atan2(-local.x, -local.z), -1.1, 1.1)
		_tilt = lerpf(_tilt, (0.45 if still else 0.12) * (1.0 + peer), minf(1.0, dt * 0.8))
	else:
		_tilt = lerpf(_tilt, 0.0, minf(1.0, dt * 2.0))
	neck2.rotation.y = lerpf(neck2.rotation.y, yaw_t * 0.4, minf(1.0, dt * 5.0))
	head.rotation.y = lerpf(head.rotation.y, yaw_t * 0.6, minf(1.0, dt * 5.0)) + _tw["hy"] * 0.3
	head.rotation.z = _tilt + _tw["hz"]
	_glow(alive)

func _glow(alive: bool) -> void:
	rig.sync()
	tape.rotation = Vector3(sin(_t * 1.3) * 0.12 - head.rotation.x * 0.6 + clampf(cur_speed * 0.12, 0.0, 1.0), 0, sin(_t * 0.9) * 0.1)
	# Augen nur nachts sichtbar
	var nf := G.night_factor()
	eye_mat.emission_energy_multiplier = lerpf(0.5, 8.0, nf) if alive else 0.0
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		var k := clampf(cam.global_position.distance_to(head.global_position) / 6.0, 1.0, 7.0) / 1.3 # Kopf ist 1,3-fach skaliert
		for g in glows:
			g.scale = Vector3.ONE * k
	glow_mat.set_shader_parameter("strength", nf if alive else 0.0)

func _death_anim(dt: float) -> void:
	death_t += dt
	var t := death_t
	var a := smoothstep(0.0, 1.2, t) # zurückgeworfen
	var b := smoothstep(1.0, 2.0, t) # Knie knicken
	var c := smoothstep(1.8, 3.0, t) # nach vorn
	neck.rotation.x = lerpf(0.4, -0.9, a) * (1.0 - c)
	neck2.rotation.x = lerpf(0.2, -0.4, a) * (1.0 - c) + c * 0.5
	jaw.rotation.x = a * 0.8 * (1.0 - c * 0.5)
	head.rotation.z = c * 0.6
	for lg in legs:
		_leg(lg, lerpf(0.42, 0.95, b), lerpf(-1.05, -2.0, b), lerpf(0.78, 1.3, b))
	hips.position.y = lerpf(1.9, 0.75, b) - c * 0.5
	hips.rotation.z = c * 1.3 # kippt auf die Seite
	spine.rotation.x = lerpf(-0.3, -0.7, c)
	chest.rotation.x = lerpf(-0.2, -0.3, c)
	for ar in arms:
		(ar["sh"] as Node3D).rotation.x = lerpf(0.4, -1.3, c)
		(ar["sh"] as Node3D).rotation.z = ar["side"] * lerpf(0.12, 0.5, c)
		(ar["el2"] as Node3D).rotation.x = lerpf(-0.3, 0.6, c)
		var spasm := sin(t * 11.0) * 0.4 if t > 3.0 and t < 5.5 else 0.0
		for f in ar["fingers"]:
			(f as Node3D).rotation.x = 0.4 + spasm
		for tp in ar["tips"]:
			(tp as Node3D).rotation.x = 0.4 + spasm * 0.7
	eye_mat.emission_energy_multiplier = maxf(0.0, 6.0 - t * 2.0)
	glow_mat.set_shader_parameter("strength", maxf(0.0, 1.0 - t * 0.5))
	rig.sync()
