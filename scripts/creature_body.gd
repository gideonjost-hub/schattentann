extends Node3D
## Körper des Biests (~3,3 m): ausgezehrt und überlang – Wespentaille, Rippen und Wirbel stehen vor, langer Hals mit
## zwei Gelenken, Hirschschädel mit leeren Augenhöhlen und Glutpunkten, schiefes Geäst-Geweih (eine Seite abgebrochen),
## Arme mit Doppel-Ellbogen bis zum Boden, Beine mit Sprunggelenk wie beim Hirsch. Kaum Fell, nur einzelne Strähnen.
## Gelenke als Node3D-Pivots, Animation prozedural. Blick nach -z.
## Unheimlich bewegt: im Stehen ruckt die Haltung in Einzelbildern (Stop-Motion), Kopf, Schultern und Finger zucken,
## beim Beobachten legt es den Kopf schief. Die Füße bleiben von selbst auf dem Boden (Hüfthöhe aus der Beinstellung).
const Fauna := preload("res://scripts/fauna.gd")

const L_THIGH := 0.8
const L_SHIN := 0.8
const L_META := 0.52
const FOOT_H := 0.05
const L_UARM := 0.72
const L_FARM := 0.58
const L_FARM2 := 0.46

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
var _thick := 1.0 # Radien-Faktor beim Bauen (dünne Glieder lesbar halten trotz grober Pixel)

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
	skin = _vc_mat(0.7, _noise_normal(0.06, 9.0), 1.0, 0.2)
	var horn := _flat(Color(0.17, 0.145, 0.115))
	horn.roughness = 0.95
	var lichen := _flat(Color(0.33, 0.38, 0.28))
	var claw := _flat(Color(0.06, 0.05, 0.045))
	claw.roughness = 0.4
	var dark := _flat(Color(0.01, 0.008, 0.007))
	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.9, 0.85, 0.6)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.78, 0.4)
	eye_mat.emission_energy_multiplier = 6.0
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Farben: Haut aschgrau, kühl (hebt sich vom dunklen Wald ab, leuchtet im Lampenlicht; wärmer wirkt sie im Bildfilter
	# wie nackte Menschenhaut), Rücken schmutziger, Rippen und Knöchel
	# heller, Schädel knochenbleich. Dunkel war es schon auf 25 m kaum noch zu sehen.
	var D1 := Color(0.3, 0.305, 0.295) # Rücken
	var D2 := Color(0.47, 0.48, 0.46) # Haut
	var R1 := Color(0.6, 0.6, 0.56) # Rippen, Knöchel
	var B1 := Color(0.7, 0.66, 0.57) # Schädel
	var B2 := Color(0.5, 0.46, 0.39)
	var plain := _flat(D2)
	plain.roughness = 0.75
	var bone := _flat(B2)
	bone.roughness = 0.7
	var rng := RandomNumberGenerator.new()
	rng.seed = 13

	_thick = 1.2
	hips = _pivot(self, Vector3(0, 1.9, 0))
	_loft(hips, [Vector3(0, -0.12, 0.02), Vector3(0, 0.0, 0.0), Vector3(0, 0.12, 0.0)], [0.15, 0.18, 0.13], [0.11, 0.13, 0.1], [D1, D2, D2], [D2, D2, D2], skin)
	# Beckenknochen stehen vor
	for sx in [-1.0, 1.0]:
		_part(hips, _sphere(0.05), bone, Vector3(sx * 0.14, 0.06, -0.04), Vector3(1, 0.7, 1.2))
	spine = _pivot(hips, Vector3(0, 0.08, 0))
	# Wespentaille: eingefallener Bauch
	_loft(spine, [Vector3(0, 0.0, 0.0), Vector3(0, 0.18, 0.02), Vector3(0, 0.36, 0.02), Vector3(0, 0.5, 0.03)], [0.11, 0.075, 0.085, 0.13], [0.085, 0.06, 0.07, 0.1], [D2, D2, D2, D2], [D2, D2, D2, D2], skin)
	chest = _pivot(spine, Vector3(0, 0.47, 0.0))
	# Brustkorb mit Rippen: Radien springen alle 7 cm vor und zurück
	var cp := []
	var crx := []
	var crz := []
	var ctop := []
	var cbot := []
	for i in 10:
		var y := -0.02 + i * 0.068
		var k := float(i) / 9.0
		var base := sin(minf(1.0, k * 1.25) * PI * 0.62) * 0.1 + 0.12 - k * k * 0.06
		var rib := 0.016 if i % 2 == 1 and i < 9 else 0.0
		cp.append(Vector3(0, y, 0.01 + sin(k * PI) * 0.035))
		crx.append(base + rib)
		crz.append(base * 0.72 + rib * 0.8)
		ctop.append(R1 if rib > 0.0 else D2)
		cbot.append(R1.lerp(D2, 0.4) if rib > 0.0 else D2)
	_loft(chest, cp, crx, crz, ctop, cbot, skin, 14)
	# Schulterblätter stehen am Rücken heraus
	for sx in [-1.0, 1.0]:
		_part(chest, _sphere(0.09), plain, Vector3(sx * 0.11, 0.44, 0.13), Vector3(0.9, 1.3, 0.45), Vector3(0.3, sx * 0.4, 0))
	# Wirbelgrat über Rücken und Hals
	for i in 9:
		_part(chest, _cone(0.022, 0.07), horn, Vector3(0, 0.02 + i * 0.075, 0.16 + sin(float(i) / 8.0 * PI) * 0.05), Vector3.ONE, Vector3(1.2, 0, 0))
	for i in 4:
		_part(spine, _cone(0.018, 0.05), horn, Vector3(0, 0.05 + i * 0.12, 0.09), Vector3.ONE, Vector3(1.3, 0, 0))
	chest_marker = _pivot(chest, Vector3(0, 0.3, -0.12))
	neck = _pivot(chest, Vector3(0, 0.62, -0.02))
	_loft(neck, [Vector3(0, -0.04, 0.02), Vector3(0, 0.14, -0.01), Vector3(0, 0.29, -0.02)], [0.075, 0.05, 0.048], [0.07, 0.05, 0.046], [D2, D2, D2], [D2, D2, D2], skin)
	neck2 = _pivot(neck, Vector3(0, 0.28, -0.02))
	_loft(neck2, [Vector3(0, -0.02, 0.0), Vector3(0, 0.13, -0.01), Vector3(0, 0.26, -0.02)], [0.05, 0.044, 0.05], [0.048, 0.042, 0.05], [D2, D2, D2], [D2, D2, D2], skin)
	for i in 3: # Halswirbel
		_part(neck, _cone(0.016, 0.045), horn, Vector3(0, 0.03 + i * 0.1, 0.05), Vector3.ONE, Vector3(1.3, 0, 0))
		_part(neck2, _cone(0.014, 0.04), horn, Vector3(0, 0.02 + i * 0.09, 0.045), Vector3.ONE, Vector3(1.3, 0, 0))
	_thick = 1.0
	head = _pivot(neck2, Vector3(0, 0.25, -0.02))
	head.scale = Vector3.ONE * 1.3
	head_marker = _pivot(head, Vector3(0, 0.08, -0.12))
	# langer Hirschschädel: hohe Stirn, schmale Schnauze
	_loft(head, [Vector3(0, 0.07, 0.09), Vector3(0, 0.1, 0.01), Vector3(0, 0.085, -0.1), Vector3(0, 0.045, -0.22), Vector3(0, 0.015, -0.35)],
		[0.075, 0.1, 0.085, 0.05, 0.03], [0.085, 0.11, 0.09, 0.055, 0.032], [B2, B1, B1, B1, B2], [B2, B2, B2, B2, B2], skin, 14)
	# Augenglanz: weicher, additiver Lichtfleck (nur nachts), eigener Shader (zur Kamera gezogen)
	var glow_q := QuadMesh.new()
	glow_q.size = Vector2(0.14, 0.14)
	glow_mat = ShaderMaterial.new()
	glow_mat.shader = preload("res://shaders/eye_glow.gdshader")
	for sx in [-1.0, 1.0]:
		# große, leere Augenhöhlen, tief darin ein Glutpunkt
		_part(head, _capsule(0.025, 0.12), bone, Vector3(sx * 0.07, 0.14, -0.09), Vector3(1, 1, 0.8), Vector3(0.2, 0, PI * 0.5 + sx * 0.3))
		var sock := _part(head, _sphere(0.042), dark, Vector3(sx * 0.062, 0.095, -0.115), Vector3(0.9, 1.0, 1.15))
		sock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var e := _part(head, _sphere(0.014), eye_mat, Vector3(sx * 0.064, 0.092, -0.163), Vector3.ONE)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eyes.append(e)
		var g := _part(head, glow_q, glow_mat, Vector3(sx * 0.064, 0.092, -0.17), Vector3.ONE)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glows.append(g)
	# Nasenloch
	_part(head, _sphere(0.02), dark, Vector3(0, 0.04, -0.34), Vector3(1.4, 0.8, 1))
	jaw = _pivot(head, Vector3(0, -0.02, -0.04))
	_loft(jaw, [Vector3(0, 0.0, 0.05), Vector3(0, -0.02, -0.1), Vector3(0, -0.01, -0.27)], [0.065, 0.045, 0.026], [0.03, 0.025, 0.018], [B2, B2, B2], [B2, B2, B2], skin)
	for i in 8: # lange Zähne oben und unten
		var tx := (i - 3.5) * 0.011
		_part(head, _cone(0.006, 0.05), _flat(Color(0.66, 0.6, 0.47)), Vector3(tx, -0.01, -0.29 + absf(i - 3.5) * 0.012), Vector3.ONE, Vector3(PI, 0, 0))
		_part(jaw, _cone(0.005, 0.04), _flat(Color(0.58, 0.53, 0.41)), Vector3(tx * 0.8, 0.012, -0.2 + absf(i - 3.5) * 0.012), Vector3.ONE)
	# Geweih: links voll ausgebildet, rechts abgebrochen und schief
	_branch(head, Vector3(-0.07, 0.17, 0.02), Vector3(-0.55, 1.0, 0.35).normalized(), 0.58, 0.03, 3, horn, lichen, rng)
	_branch(head, Vector3(0.07, 0.17, 0.02), Vector3(0.8, 0.9, 0.5).normalized(), 0.42, 0.03, 1, horn, lichen, rng)
	_thick = 1.45
	# Arme: Schulter -> Ellbogen -> zweiter, verkehrt knickender Ellbogen -> Handgelenk -> 4 Finger mit 2 Gliedern
	for sx in [-1.0, 1.0]:
		var sh := _pivot(chest, Vector3(sx * 0.23, 0.52, 0.03))
		_part(sh, _sphere(0.06), plain, Vector3(0, 0.0, 0.0), Vector3(1.1, 1.0, 1.0))
		_loft(sh, [Vector3(0, 0.02, 0), Vector3(0, -0.2, 0.01), Vector3(0, -0.5, 0), Vector3(0, -L_UARM, 0.0)], [0.05, 0.045, 0.032, 0.034], [0.05, 0.045, 0.032, 0.034], [D2, D2, D2, R1], [D2, D2, D2, R1], skin, 8)
		var el := _pivot(sh, Vector3(0, -L_UARM, 0))
		_part(el, _sphere(0.04), bone, Vector3.ZERO, Vector3.ONE)
		_loft(el, [Vector3(0, 0.0, 0.0), Vector3(0, -0.3, 0.0), Vector3(0, -L_FARM, 0)], [0.03, 0.026, 0.028], [0.03, 0.024, 0.026], [D2, D2, R1], [D2, D2, R1], skin, 8)
		var el2 := _pivot(el, Vector3(0, -L_FARM, 0))
		_part(el2, _sphere(0.034), bone, Vector3.ZERO, Vector3.ONE)
		_loft(el2, [Vector3(0, 0.0, 0.0), Vector3(0, -0.25, 0.0), Vector3(0, -L_FARM2, 0)], [0.026, 0.022, 0.024], [0.025, 0.02, 0.02], [D2, D2, D2], [D2, D2, D2], skin, 8)
		var wr := _pivot(el2, Vector3(0, -L_FARM2, 0))
		_loft(wr, [Vector3(0, 0.0, 0), Vector3(0, -0.05, -0.005), Vector3(0, -0.1, -0.01)], [0.03, 0.05, 0.05], [0.018, 0.02, 0.016], [D2, D2, D2], [D2, D2, D2], skin, 8)
		var fingers := []
		var tips := []
		for f in 4:
			var fp := _pivot(wr, Vector3((f - 1.5) * 0.03, -0.095, -0.01))
			var l1 := 0.17 + (0.03 if f in [1, 2] else 0.0)
			_loft(fp, [Vector3(0, 0, 0), Vector3(0, -l1, 0)], [0.011, 0.009], [0.011, 0.009], [D2, R1], [D2, R1], skin, 5)
			var tp := _pivot(fp, Vector3(0, -l1, 0))
			_loft(tp, [Vector3(0, 0, 0), Vector3(0, -0.14, -0.005)], [0.009, 0.007], [0.009, 0.007], [R1, D2], [R1, D2], skin, 5)
			_part(tp, _cone(0.008, 0.08), claw, Vector3(0, -0.17, -0.015), Vector3.ONE, Vector3(PI + 0.3, 0, 0))
			fingers.append(fp)
			tips.append(tp)
		arms.append({"sh": sh, "el": el, "el2": el2, "wr": wr, "fingers": fingers, "tips": tips, "side": sx})
	# Beine: Hüfte -> Knie -> Sprunggelenk (knickt nach hinten wie beim Hirsch) -> Zehen mit Krallen
	for sx in [-1.0, 1.0]:
		var hp := _pivot(hips, Vector3(sx * 0.12, -0.04, 0))
		_loft(hp, [Vector3(0, 0.05, 0.01), Vector3(0, -0.25, 0.02), Vector3(0, -0.6, 0.0), Vector3(0, -L_THIGH, 0.0)], [0.08, 0.065, 0.042, 0.04], [0.085, 0.07, 0.045, 0.04], [D1, D2, D2, R1], [D2, D2, D2, R1], skin, 8)
		var kn := _pivot(hp, Vector3(0, -L_THIGH, 0))
		_part(kn, _sphere(0.045), bone, Vector3(0, 0, -0.01), Vector3.ONE)
		_loft(kn, [Vector3(0, 0.0, 0.0), Vector3(0, -0.2, 0.015), Vector3(0, -0.55, 0.01), Vector3(0, -L_SHIN, 0)], [0.04, 0.038, 0.026, 0.028], [0.04, 0.045, 0.028, 0.028], [D2, D2, D2, R1], [D2, D2, D2, R1], skin, 8)
		var an := _pivot(kn, Vector3(0, -L_SHIN, 0))
		_part(an, _sphere(0.035), bone, Vector3(0, 0, 0.01), Vector3.ONE)
		_loft(an, [Vector3(0, 0.0, 0.0), Vector3(0, -0.25, 0.0), Vector3(0, -L_META, 0)], [0.028, 0.022, 0.026], [0.028, 0.022, 0.024], [D2, D2, D2], [D2, D2, D2], skin, 8)
		var toe := _pivot(an, Vector3(0, -L_META, 0))
		for t in 5: # fünf Zehen wie die Abdrücke
			var tl := 0.17 if t == 2 else (0.14 if t == 1 or t == 3 else 0.1)
			_loft(toe, [Vector3((t - 2) * 0.014, 0.0, 0.0), Vector3((t - 2) * 0.026, -FOOT_H * 0.6, -tl)], [0.011, 0.008], [0.010, 0.007], [D2, D2], [D2, D2], skin, 5)
			_part(toe, _cone(0.009, 0.06), claw, Vector3((t - 2) * 0.027, -FOOT_H * 0.7, -tl - 0.03), Vector3.ONE, Vector3(-PI * 0.5 - 0.25, 0, 0))
		legs.append({"hip": hp, "kn": kn, "an": an, "toe": toe, "side": sx})
	# wenige lange, verfilzte Strähnen an Schultern, Rücken und Hüften
	var shag := CylinderMesh.new()
	shag.top_radius = 0.025
	shag.bottom_radius = 0.0
	shag.height = 1.0
	shag.radial_segments = 4
	shag.rings = 1
	var hair := _flat(Color(0.05, 0.045, 0.04))
	for i in 14:
		var host: Node3D
		var p: Vector3
		if i < 8:
			host = chest
			var a := rng.randf_range(-1.4, 1.4)
			p = Vector3(sin(a) * 0.17, rng.randf_range(0.35, 0.62), 0.04 + cos(a) * 0.12)
		elif i < 11:
			host = arms[i % 2]["sh"]
			p = Vector3(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.3, 0.0), rng.randf_range(0.0, 0.04))
		else:
			host = hips
			var a2 := rng.randf_range(-PI, PI)
			p = Vector3(sin(a2) * 0.14, rng.randf_range(-0.02, 0.08), cos(a2) * 0.1)
		var ln := rng.randf_range(0.3, 0.6)
		var outw := Vector3(p.x, 0, p.z).normalized()
		var s := _part(host, shag, hair, p - Vector3(0, ln * 0.5, 0) + outw * 0.01, Vector3(rng.randf_range(0.6, 1.1), ln, 0.6),
			Vector3(rng.randf_range(-0.1, 0.1) - outw.z * 0.12, rng.randf_range(0, TAU), outw.x * 0.12))
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Stein für den Wurf
	hand_rock = MeshInstance3D.new()
	hand_rock.mesh = _sphere(0.14)
	hand_rock.material_override = _flat(Color(0.35, 0.34, 0.32))
	hand_rock.visible = false
	arms[1]["wr"].add_child(hand_rock)
	hand_rock.position = Vector3(0, -0.2, -0.06)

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
			X.append(maxf(0.003, _cr(rx[i0], rx[i], rx[i + 1], rx[i3], u)) * _thick)
			Z.append(maxf(0.003, _cr(rz[i0], rz[i], rz[i + 1], rz[i3], u)) * _thick)
			T.append((top[i] as Color).lerp(top[i + 1], u))
			Bc.append((bot[i] as Color).lerp(bot[i + 1], u))
	P.append(pts[n - 1])
	X.append(float(rx[n - 1]) * _thick)
	Z.append(float(rz[n - 1]) * _thick)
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
	m.radial_segments = 10
	m.rings = 4
	return m

func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 10
	m.rings = 6
	return m

func _cone(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 5
	return m

func _branch(parent: Node3D, pos: Vector3, dir: Vector3, length: float, r: float, depth: int, mat: Material, lichen: Material, rng: RandomNumberGenerator) -> void:
	var n := _pivot(parent, pos)
	var up := dir
	var side := up.cross(Vector3.FORWARD).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	n.basis = Basis(side, up, side.cross(up)).orthonormalized()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.55
	cm.bottom_radius = r
	cm.height = length
	cm.radial_segments = 5
	_part(n, cm, mat, Vector3(0, length * 0.5, 0), Vector3.ONE)
	if rng.randf() < 0.35:
		_part(n, _sphere(r * 1.3), lichen, Vector3(0, length * rng.randf_range(0.3, 0.8), 0), Vector3(1, 0.6, 1))
	if depth <= 0:
		return
	for k in 2:
		var d2 := (up + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.0, 0.4), rng.randf_range(-0.6, 0.6))).normalized()
		var local := n.basis.inverse() * d2
		_branch(n, Vector3(0, length * rng.randf_range(0.55, 0.95), 0), local, length * 0.66, r * 0.65, depth - 1, mat, lichen, rng)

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
	hips.position.y = drop
	hips.rotation.z = sin(walk_phase) * amp * 0.06
	# Rumpf: Wespentaille beugt sich weit vor, Hals reckt den Kopf nach vorn
	spine.rotation.x = -(0.28 + h * 0.9 + run * 0.2) + breath * 0.02
	spine.rotation.z = -sin(walk_phase) * amp * 0.07
	chest.rotation.x = -(0.2 + h * 0.35) - breath * 0.03
	neck.rotation.x = 0.35 + h * 0.45 + _tw["nk"] - peer * 0.2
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
		(ar["el"] as Node3D).rotation.x = 0.18 + run * 0.5 + maxf(0.0, sw) * 0.3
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
	jaw.rotation.x = rk * 0.95 + windup * 0.4 + peer * 0.12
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
