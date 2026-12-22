extends Node3D
const CabinScript := preload("res://scripts/cabin.gd")
## Camp: Lagerfeuer (Brennstoff, Holz), Zelt, Bauwagen, Kiste, Holzstapel, Generator. Entspricht camp.js + Camp-Teil von world.js.

const CARRY_MAX := 4
var fuel := 100.0 # Feuer 0..100
var wood := 0 # getragene Scheite
var pile := 5 # Holzstapel (5 pro Tag)
var gas := 70.0 # Generator-Tank
var gen_on := false
var cans := 0
var cable_cut := false
var medkits := 1 # Verbandskasten im Bauwagen (Nachschub: 1 pro Tag aus der Kiste, höchstens 2)
var fire_light: OmniLight3D
var flames: GPUParticles3D
var tongues: Array[MeshInstance3D] = []
var sparks: GPUParticles3D
var smoke: GPUParticles3D
var fire_snd: AudioStreamPlayer3D
var gen_snd: AudioStreamPlayer3D # Laufgeräusch (nur mit Aufnahme)
var _gen_k := 0.0
var _gen_pw := -1 # Stromzustand im letzten Bild (-1 = noch keiner)
var fire_pos: Vector3
var cabin # cabin.gd
var crate_pos: Vector3
var pile_pos: Vector3
var gen_pos: Vector3
var _flick := 0.0
var _warned := false
var pickup: Node3D # Pickup (fährt in der Anfangsszene ins Camp)
var pickup_home: Transform3D
var pickup_can: MeshInstance3D # Benzinkanister auf der Ladefläche
var door: Node3D # Fahrertür (nur Optik, sackt mit den Reifen ab)
var tires: Array = [] # [Reifen, Felge]
var tires_flat := false
var pile_node: Node3D

func _ready() -> void:
	var c := Vector3(G.CAMP.x, Terrain.height_at(G.CAMP.x, G.CAMP.y), G.CAMP.y)
	fire_pos = c
	_build_fire(c)
	_build_tent(c + Vector3(-7.5, 0, -3.0), 0.5)
	_build_pickup(c + Vector3(-5.0, 0, -10.0), 1.9)
	cabin = _build_cabin(c + Vector3(9.0, 0, -6.0), -0.35)
	crate_pos = c + Vector3(3.5, 0, 4.5)
	_box(crate_pos + Vector3(0, 0.35, 0), Vector3(1.2, 0.7, 0.7), _planks(Color(1.5, 1.2, 0.85)), 0.4, true)
	pile_pos = c + Vector3(-4.5, 0, 6.0)
	_build_pile(pile_pos)
	gen_pos = c + Vector3(13.0, 0, -1.0)
	_box(gen_pos + Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.6), _worn(Color(0.98, 0.74, 0.1), 0.5, true, 1.4), 0.0, true)
	if Sfx.rec.has("generator"):
		gen_snd = Sfx.loop3d("generator", self, -60.0, 3.0, 50.0)
		gen_snd.position = to_local(gen_pos + Vector3(0, 0.4, 0))
	G.camp = self
	call_deferred("_register")

func _mat(col: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m

## Lack, Blech, Stoff und Stein mit Schmutz: grobes Fleckenbild (im Code gewürfelt) über der Grundfarbe
static var _grime_tex: Array = [null, null]
func _worn(col: Color, rough := 0.85, rust := false, scale := 0.6) -> StandardMaterial3D:
	var k := 1 if rust else 0
	if _grime_tex[k] == null:
		var fn := FastNoiseLite.new()
		fn.seed = 11 + k
		fn.frequency = 0.03
		fn.fractal_octaves = 4
		var fine := FastNoiseLite.new()
		fine.seed = 5
		fine.frequency = 0.16
		var a := fn.get_seamless_image(128, 128)
		var b := fine.get_seamless_image(128, 128)
		var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
		for y in 128:
			for x in 128:
				var n := a.get_pixel(x, y).r
				var f := b.get_pixel(x, y).r
				var c := Color.WHITE * lerpf(0.8, 1.05, f) * lerpf(0.66, 1.0, smoothstep(0.3, 0.55, n))
				if rust and n + (f - 0.5) * 0.35 > 0.72:
					c = Color(0.95, 0.42, 0.2) * lerpf(0.4, 0.75, f)
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		_grime_tex[k] = ImageTexture.create_from_image(img)
	var m := _mat(col, rough)
	m.albedo_texture = _grime_tex[k]
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	return m

const NAT := "res://assets/textures/natur/"

## Bretter: h_braun (verwittert), h_dunkel (Boden, senkrecht) oder h_rot (abblätternder roter Lack)
func _planks(tint: Color, kind := "braun") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(NAT + "h_%s_d.jpg" % kind)
	m.normal_enabled = true
	m.normal_texture = load(NAT + "h_%s_n.jpg" % kind)
	m.roughness = 0.85
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.45, 0.45, 0.45)
	return m

func _bark() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(NAT + "r_kiefer_d.jpg")
	m.albedo_color = Color(1.1, 1.08, 1.05)
	m.normal_enabled = true
	m.normal_texture = load(NAT + "r_kiefer_n.jpg")
	m.uv1_scale = Vector3(1, 1, 1)
	return m

func _box(pos: Vector3, size: Vector3, mat: Material, rot := 0.0, solid := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	add_child(mi)
	mi.global_position = pos
	mi.rotation.y = rot
	if solid:
		var b := StaticBody3D.new()
		b.collision_layer = 3
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
		mi.add_child(b)
	return mi

func _log(a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r * 1.05
	cm.height = a.distance_to(b)
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = mat
	add_child(mi)
	mi.global_position = (a + b) * 0.5
	var up := (b - a).normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	mi.global_basis = Basis(side, up, side.cross(up)).orthonormalized()
	return mi

# ---------------- Lagerfeuer ----------------
func _radial_tex(inner: Color, outer: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t

func _particles(amount: int, life: float, mat: ParticleProcessMaterial, size: float, draw: StandardMaterial3D) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.process_material = mat
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = draw
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 10, 6))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func _build_fire(c: Vector3) -> void:
	# Steinring + Scheite
	var stone := _worn(Color(0.6, 0.6, 0.58), 0.95)
	stone.albedo_texture = load(NAT + "b_fels_d.jpg")
	stone.uv1_scale = Vector3.ONE * 1.3
	for i in 11:
		var a := TAU * i / 11.0
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.28
		s.mesh = sm
		s.material_override = stone
		add_child(s)
		s.global_position = c + Vector3(cos(a) * 0.85, 0.08, sin(a) * 0.85)
		s.scale = Vector3(randf_range(0.8, 1.3), 1, randf_range(0.8, 1.2))
	var bark := _bark()
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		_log(c + Vector3(cos(a) * 0.55, 0.05, sin(a) * 0.55), c + Vector3(cos(a) * 0.08, 0.45, sin(a) * 0.08), 0.07, bark)
	# Glut
	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color(0.1, 0.05, 0.03)
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.35, 0.08)
	ember.emission_energy_multiplier = 2.0
	var em := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.55
	cyl.height = 0.06
	em.mesh = cyl
	em.material_override = ember
	add_child(em)
	em.global_position = c + Vector3(0, 0.03, 0)
	# Flammen
	var fm := ParticleProcessMaterial.new()
	fm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fm.emission_sphere_radius = 0.28
	fm.direction = Vector3.UP
	fm.spread = 8.0
	fm.initial_velocity_min = 0.6
	fm.initial_velocity_max = 1.3
	fm.gravity = Vector3(0, 0.8, 0)
	fm.scale_min = 0.6
	fm.scale_max = 1.2
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.6))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1, 0.1))
	var sct := CurveTexture.new()
	sct.curve = sc
	fm.scale_curve = sct
	var cr := Gradient.new()
	cr.set_color(0, Color(1.0, 0.72, 0.35, 0.9))
	cr.add_point(0.4, Color(1.0, 0.45, 0.1, 0.8))
	cr.set_color(cr.get_point_count() - 1, Color(0.4, 0.08, 0.02, 0.0))
	var crt := GradientTexture1D.new()
	crt.gradient = cr
	fm.color_ramp = crt
	var fd := StandardMaterial3D.new()
	fd.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fd.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fd.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fd.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fd.vertex_color_use_as_albedo = true
	fd.albedo_texture = _radial_tex(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	fd.albedo_color = Color(1.15, 0.78, 0.5)
	fd.disable_receive_shadows = true
	fd.albedo_color = Color(0.5, 0.26, 0.12)
	flames = _particles(26, 0.9, fm, 0.55, fd)
	flames.global_position = c + Vector3(0, 0.15, 0)
	for i in 2: # züngelnde Flammen (shaders/flame.gdshader), die Teilchen geben nur noch den Schein
		var q := QuadMesh.new()
		q.size = Vector2(1.25, 1.75) if i == 0 else Vector2(0.95, 1.2)
		q.center_offset = Vector3(0, q.size.y * 0.5, 0)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/flame.gdshader")
		m.set_shader_parameter("seed", 1.7 + i * 5.3)
		var f := MeshInstance3D.new()
		f.mesh = q
		f.material_override = m
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
		add_child(f)
		f.global_position = c + Vector3(0.12 * i, 0.06, -0.1 * i)
		tongues.append(f)
	# Funken
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spm.emission_sphere_radius = 0.25
	spm.direction = Vector3.UP
	spm.spread = 25.0
	spm.initial_velocity_min = 1.5
	spm.initial_velocity_max = 3.2
	spm.gravity = Vector3(0, 0.4, 0)
	spm.turbulence_enabled = true
	spm.turbulence_noise_strength = 1.5
	spm.scale_min = 0.6
	spm.scale_max = 1.0
	var sd := fd.duplicate() as StandardMaterial3D
	sd.albedo_color = Color(4.0, 1.8, 0.6)
	sparks = _particles(18, 2.2, spm, 0.035, sd)
	sparks.global_position = c + Vector3(0, 0.4, 0)
	# Rauch
	var smm := ParticleProcessMaterial.new()
	smm.direction = Vector3.UP
	smm.spread = 12.0
	smm.initial_velocity_min = 0.6
	smm.initial_velocity_max = 1.0
	smm.gravity = Vector3(0.25, 0.15, 0.1)
	smm.scale_min = 1.0
	smm.scale_max = 2.0
	var sc2 := Curve.new()
	sc2.add_point(Vector2(0, 0.4))
	sc2.add_point(Vector2(1, 2.5))
	var sct2 := CurveTexture.new()
	sct2.curve = sc2
	smm.scale_curve = sct2
	var sg := Gradient.new()
	sg.set_color(0, Color(0.3, 0.3, 0.3, 0.0))
	sg.add_point(0.15, Color(0.35, 0.35, 0.35, 0.22))
	sg.set_color(sg.get_point_count() - 1, Color(0.4, 0.4, 0.42, 0.0))
	var sgt := GradientTexture1D.new()
	sgt.gradient = sg
	smm.color_ramp = sgt
	var smd := StandardMaterial3D.new()
	smd.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smd.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smd.vertex_color_use_as_albedo = true
	smd.albedo_texture = _radial_tex(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	smd.disable_receive_shadows = true
	smoke = _particles(20, 6.0, smm, 0.9, smd)
	smoke.global_position = c + Vector3(0, 1.0, 0)
	# Licht
	fire_light = OmniLight3D.new()
	fire_light.light_color = Color(1.0, 0.55, 0.22)
	fire_light.omni_range = 26.0
	fire_light.omni_attenuation = 1.4
	fire_light.light_energy = 3.0
	fire_light.shadow_enabled = true
	fire_light.light_volumetric_fog_energy = 0.6
	add_child(fire_light)
	fire_light.global_position = c + Vector3(0, 0.9, 0)
	fire_snd = Sfx.loop3d("fire", self, -6.0, 3.0, 45.0)
	fire_snd.global_position = c + Vector3(0, 0.5, 0)

## Firstzelt: Stoffbahnen mit leichtem Durchhang, Giebel hinten zu, vorne halb offene Tür,
## Stangen + Firststange, Bodenplane, Spannleinen mit Heringen
func _build_tent(p: Vector3, rot: float) -> void:
	var cloth := _worn(Color(0.92, 0.5, 0.12), 0.85) # kräftiges Orange
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := _mat(Color(0.04, 0.045, 0.04), 1.0)
	var root := Node3D.new()
	add_child(root)
	root.global_position = Vector3(p.x, Terrain.height_at(p.x, p.z), p.z)
	root.rotation.y = rot
	var L := 1.4
	var W := 1.2
	var H := 1.3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var NL := 6
	var NW := 4
	for side in [-1.0, 1.0]:
		var grid := []
		for i in NL + 1:
			var row := []
			var z := lerpf(-L, L, float(i) / NL)
			for j in NW + 1:
				var k := float(j) / NW # 0 = First, 1 = Boden
				var sag := sin(k * PI) * 0.07 * (0.6 + 0.4 * sin(float(i) / NL * PI))
				var x: float = side * W * k
				var y := H * (1.0 - k)
				var n: Vector2 = Vector2(side * H, W).normalized()
				row.append(Vector3(x - n.x * sag, y - n.y * sag, z))
			grid.append(row)
		for i in NL:
			for j in NW:
				var q := [grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]]
				for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
					st.add_vertex(v)
	# Giebel hinten
	st.add_vertex(Vector3(-W, 0, -L)); st.add_vertex(Vector3(W, 0, -L)); st.add_vertex(Vector3(0, H, -L))
	# vorne: eine Türbahn zu, die andere aufgerollt
	st.add_vertex(Vector3(0, H, L)); st.add_vertex(Vector3(-W, 0, L)); st.add_vertex(Vector3(-0.1, 0, L + 0.05))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = cloth
	root.add_child(mi)
	# dunkler Innenraum hinter der offenen Tür
	var inner := SurfaceTool.new()
	inner.begin(Mesh.PRIMITIVE_TRIANGLES)
	inner.add_vertex(Vector3(0, H * 0.96, L - 0.05)); inner.add_vertex(Vector3(-0.1, 0, L - 0.05)); inner.add_vertex(Vector3(W * 0.96, 0, L - 0.05))
	inner.generate_normals()
	var imi := MeshInstance3D.new()
	imi.mesh = inner.commit()
	imi.material_override = dark
	root.add_child(imi)
	# aufgerollte Türbahn
	var roll := CylinderMesh.new()
	roll.top_radius = 0.07
	roll.bottom_radius = 0.07
	roll.height = 1.2
	roll.radial_segments = 8
	var rmi := MeshInstance3D.new()
	rmi.mesh = roll
	rmi.material_override = cloth
	root.add_child(rmi)
	rmi.position = Vector3(W * 0.55, H * 0.5, L + 0.05)
	rmi.rotation.z = atan2(W, H)
	# Stangen + Firststange
	var pole := _mat(Color(0.55, 0.56, 0.55), 0.4)
	for z in [-L - 0.02, L + 0.02]:
		var c := CylinderMesh.new()
		c.top_radius = 0.015
		c.bottom_radius = 0.015
		c.height = H + 0.15
		c.radial_segments = 6
		var pm := MeshInstance3D.new()
		pm.mesh = c
		pm.material_override = pole
		root.add_child(pm)
		pm.position = Vector3(0, (H + 0.15) * 0.5, z)
	var ridge := CylinderMesh.new()
	ridge.top_radius = 0.012
	ridge.bottom_radius = 0.012
	ridge.height = L * 2.0 + 0.1
	ridge.radial_segments = 6
	var rp := MeshInstance3D.new()
	rp.mesh = ridge
	rp.material_override = pole
	root.add_child(rp)
	rp.position = Vector3(0, H + 0.01, 0)
	rp.rotation.x = PI * 0.5
	# Bodenplane
	var sheet := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(W * 2.2, 0.01, L * 2.3)
	sheet.mesh = sb
	sheet.material_override = _mat(Color(0.15, 0.3, 0.6), 0.7)
	root.add_child(sheet)
	sheet.position = Vector3(0, 0.01, 0.05)
	# Spannleinen + Heringe (vom First schräg nach außen)
	var rope := _mat(Color(0.8, 0.78, 0.7), 0.9)
	for z in [-L - 0.02, L + 0.02]:
		var a := Vector3(0, H + 0.1, z)
		var b := Vector3(0, 0, z + signf(z) * 1.1)
		var line := CylinderMesh.new()
		line.top_radius = 0.004
		line.bottom_radius = 0.004
		line.height = a.distance_to(b)
		line.radial_segments = 4
		var lm := MeshInstance3D.new()
		lm.mesh = line
		lm.material_override = rope
		root.add_child(lm)
		lm.position = (a + b) * 0.5
		lm.rotation.x = -signf(z) * atan2(1.1, H + 0.1)
		var peg := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.02, 0.12, 0.02)
		peg.mesh = pb
		peg.material_override = pole
		root.add_child(peg)
		peg.position = b + Vector3(0, 0.04, 0)
	for side in [-1.0, 1.0]:
		for z in [-L * 0.6, L * 0.6]:
			var peg := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(0.02, 0.1, 0.02)
			peg.mesh = pb
			peg.material_override = pole
			root.add_child(peg)
			peg.position = Vector3(side * (W + 0.08), 0.03, z)
	var b := StaticBody3D.new()
	b.collision_layer = 3
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(W * 1.6, H, L * 2)
	cs.shape = sh
	cs.position.y = H * 0.5
	b.add_child(cs)
	root.add_child(b)

## Alter Pickup (vorne = +x): Kabine, Motorhaube, offene Ladefläche mit Plane und Kanister, Räder mit Felgen, Lichter
func _build_pickup(p: Vector3, rot: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = Vector3(p.x, Terrain.height_at(p.x, p.z), p.z)
	root.rotation.y = rot
	pickup = root
	var paint := _worn(Color(0.13, 0.5, 0.56), 0.45, true) # Türkis-Lack
	paint.metallic = 0.3
	var glass := _mat(Color(0.05, 0.06, 0.07), 0.1)
	glass.metallic = 0.5
	var black := _mat(Color(0.05, 0.05, 0.05), 0.9)
	var chrome := _mat(Color(0.6, 0.6, 0.62), 0.3)
	chrome.metallic = 0.8
	var bx := func(size: Vector3, m: Material, pos: Vector3, rz := 0.0) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = m
		mi.position = pos
		mi.rotation.z = rz
		root.add_child(mi)
		return mi
	bx.call(Vector3(4.7, 0.5, 1.84), paint, Vector3(0, 0.78, 0)) # Unterbau
	bx.call(Vector3(1.35, 0.24, 1.76), paint, Vector3(1.7, 1.12, 0), -0.05) # Motorhaube
	bx.call(Vector3(1.4, 0.72, 1.8), paint, Vector3(0.35, 1.38, 0)) # Kabine
	bx.call(Vector3(1.25, 0.06, 1.74), paint, Vector3(0.3, 1.76, 0)) # Dach
	bx.call(Vector3(0.05, 0.55, 1.6), glass, Vector3(1.07, 1.42, 0), 0.35) # Frontscheibe
	bx.call(Vector3(0.03, 0.36, 1.45), glass, Vector3(-0.36, 1.5, 0)) # Heckscheibe
	for s in [-1.0, 1.0]:
		bx.call(Vector3(0.9, 0.4, 0.02), glass, Vector3(0.4, 1.5, s * 0.905)) # Seitenfenster
		bx.call(Vector3(0.02, 0.6, 0.02), black, Vector3(0.0, 1.1, s * 0.91)) # Türfuge
		bx.call(Vector3(2.0, 0.42, 0.06), paint, Vector3(-1.4, 1.24, s * 0.89)) # Bordwand
		bx.call(Vector3(0.06, 0.12, 0.2), black, Vector3(0.98, 1.45, s * 1.0)) # Spiegel
		bx.call(Vector3(0.04, 0.12, 0.22), _mat(Color(1.0, 0.95, 0.8), 0.2), Vector3(2.36, 1.02, s * 0.68)) # Scheinwerfer
		bx.call(Vector3(0.04, 0.12, 0.12), _mat(Color(0.6, 0.05, 0.04), 0.3), Vector3(-2.37, 1.1, s * 0.82)) # Rücklicht
	bx.call(Vector3(0.06, 0.42, 1.84), paint, Vector3(-2.36, 1.24, 0)) # Heckklappe
	bx.call(Vector3(1.95, 0.04, 1.72), _mat(Color(0.2, 0.2, 0.2), 0.8), Vector3(-1.4, 1.04, 0)) # Ladeboden
	bx.call(Vector3(0.04, 0.26, 1.0), black, Vector3(2.36, 1.0, 0)) # Grill
	bx.call(Vector3(0.12, 0.16, 1.9), chrome, Vector3(2.42, 0.7, 0)) # Stoßstange vorne
	bx.call(Vector3(0.12, 0.16, 1.9), chrome, Vector3(-2.42, 0.7, 0))
	# Ladung: Plane über einem Bündel + Kanister
	var tarp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	tarp.mesh = sm
	tarp.material_override = _worn(Color(0.22, 0.42, 0.2), 0.9)
	tarp.position = Vector3(-1.6, 1.15, 0.2)
	tarp.scale = Vector3(1.3, 0.45, 0.9)
	root.add_child(tarp)
	pickup_can = bx.call(Vector3(0.18, 0.34, 0.3), _mat(Color(0.85, 0.12, 0.08), 0.6), Vector3(-0.8, 1.23, -0.55)) # Kanister
	# Räder: Reifen + Felge
	for x in [1.5, -1.45]:
		for s in [-1.0, 1.0]:
			var tire := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = 0.38
			tm.bottom_radius = 0.38
			tm.height = 0.26
			tm.radial_segments = 16
			tire.mesh = tm
			tire.material_override = black
			tire.position = Vector3(x, 0.38, s * 0.84)
			tire.rotation.x = PI * 0.5
			root.add_child(tire)
			var rim := MeshInstance3D.new()
			var rm := CylinderMesh.new()
			rm.top_radius = 0.2
			rm.bottom_radius = 0.2
			rm.height = 0.27
			rm.radial_segments = 10
			rim.mesh = rm
			rim.material_override = chrome
			rim.position = Vector3(x, 0.38, s * 0.845)
			rim.rotation.x = PI * 0.5
			root.add_child(rim)
			tires.append([tire, rim])
	for mi in root.get_children():
		if mi is MeshInstance3D:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var b := StaticBody3D.new()
	b.collision_layer = 3
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(4.8, 1.5, 1.9)
	cs.shape = sh
	cs.position.y = 0.95
	b.add_child(cs)
	root.add_child(b)
	# Fahrertür (links, -Z): Gelenk vorne an der A-Säule, schwenkt nach außen
	door = Node3D.new()
	door.position = Vector3(1.04, 0, -0.93)
	root.add_child(door)
	var dpanel := MeshInstance3D.new()
	var dbm := BoxMesh.new()
	dbm.size = Vector3(1.02, 0.58, 0.05)
	dpanel.mesh = dbm
	dpanel.material_override = paint
	dpanel.position = Vector3(-0.52, 1.03, 0)
	door.add_child(dpanel)
	var dwin := MeshInstance3D.new()
	var dwm := BoxMesh.new()
	dwm.size = Vector3(0.86, 0.38, 0.03)
	dwin.mesh = dwm
	dwin.material_override = glass
	dwin.position = Vector3(-0.5, 1.5, -0.005)
	door.add_child(dwin)
	var dframe := MeshInstance3D.new()
	var dfm := BoxMesh.new()
	dfm.size = Vector3(0.06, 0.42, 0.04)
	dframe.mesh = dfm
	dframe.material_override = paint
	dframe.position = Vector3(-0.97, 1.5, 0)
	door.add_child(dframe)
	var handle := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(0.16, 0.04, 0.04)
	handle.mesh = hbm
	handle.material_override = chrome
	handle.position = Vector3(-0.85, 1.22, -0.04)
	door.add_child(handle)
	pickup_home = root.global_transform

## Bauwagen: eigenes Skript (begehbar, Funkstation, Monitore)
func _build_cabin(p: Vector3, rot: float) -> Node3D:
	var cb := CabinScript.new()
	add_child(cb)
	cb.build(self, p, rot)
	return cb

func _build_pile(p: Vector3) -> void:
	var bark := _bark()
	var y := Terrain.height_at(p.x, p.z)
	pile_node = Node3D.new()
	add_child(pile_node)
	for row in 3:
		for i in 5 - row:
			var z := (i - (4 - row) * 0.5) * 0.24
			var a := Vector3(p.x - 0.6, y + 0.12 + row * 0.2, p.z + z)
			_log(a, a + Vector3(1.2, 0, randf_range(-0.05, 0.05)), 0.11, bark).reparent(pile_node)

# ---------------- Ablauf ----------------
func _process(dt: float) -> void:
	if pile_node:
		pile_node.visible = pile > 0 or not (G.flow and G.flow.story_game() and G.day == 1)
	if not G.running:
		_fire_visual(dt)
		return
	if not G.paused:
		var night := G.night_factor()
		var burn := 100.0 / (7.0 * G.SECONDS_PER_HOUR) * float(G.D["fire"])
		if G.weather and G.weather.has_method("rain_k"):
			burn *= 1.0 + G.weather.rain_k() * 0.35
		fuel = maxf(0.0, fuel - burn * dt)
		if fuel < 25.0 and fuel > 0.0 and not _warned and night > 0.3:
			_warned = true
			G.note(G.L("Das Lagerfeuer brennt herunter. Leg Holz nach [E].", "The campfire is burning low. Add wood [E]."), 6)
		if fuel <= 0.0 and _warned:
			_warned = false
			G.note(G.L("Das Lagerfeuer ist erloschen. Das Camp ist nicht mehr sicher.", "The campfire has gone out. The camp is no longer safe."), 7, true)
		# Generator: verbraucht nur nachts
		if gen_on and not cable_cut:
			if night > 0.3:
				gas = maxf(0.0, gas - dt * 0.05)
			if gas <= 0.0:
				gen_on = false
				G.note(G.L("Der Generator stottert und geht aus. Kein Benzin.", "The generator sputters and dies. No fuel."), 6)
		_gen_sound(dt)
	_fire_visual(dt)

func has_power() -> bool:
	return gen_on and not cable_cut and gas > 0.0

func _fire_visual(dt: float) -> void:
	var k := clampf(fuel / 40.0, 0.0, 1.0)
	_flick += dt * 9.0
	var fl := 0.82 + 0.1 * sin(_flick) + 0.08 * sin(_flick * 2.3 + 1.0) + randf_range(-0.04, 0.04)
	fire_light.light_energy = 8.0 * k * fl
	fire_light.visible = k > 0.01
	flames.emitting = k > 0.01
	for f in tongues:
		f.visible = k > 0.01
		(f.material_override as ShaderMaterial).set_shader_parameter("power", clampf(k, 0.0, 1.0))
	flames.amount_ratio = clampf(0.25 + k, 0.0, 1.0)
	sparks.emitting = k > 0.2
	smoke.emitting = fuel > 0.0
	fire_snd.volume_db = linear_to_db(maxf(0.001, k)) - 6.0 + Sfx.trim("fire")
	# Schatten des Feuers nur in der Nähe (kostet 6 Durchgänge)
	if G.player:
		fire_light.shadow_enabled = G.player.global_position.distance_to(fire_pos) < 45.0

func add_wood() -> bool:
	if wood <= 0:
		return false
	wood -= 1
	var was := fuel
	fuel = minf(100.0, fuel + 30.0)
	if was <= 0.0:
		if G.flow and G.flow.step in ["wood", "fire"]: # Tag 1: das Feuer brennt zum ersten Mal, und vom Biest weiß noch niemand
			return true
		G.note(G.L("Das Feuer brennt wieder. Solange es brennt, hält es Abstand.", "The fire is burning again. As long as it burns, it keeps its distance."), 5)
	return true

# ---------------- Interaktionen [E] (M2) ----------------
const PILE_DAILY := 5
var pile_day := 1

func _register() -> void:
	var W = G.world
	W.add_interactable(fire_pos + Vector3.UP * 0.4, _fire_label, _feed_fire, 3.2)
	W.add_interactable(pile_pos + Vector3.UP * 0.5, _pile_label, _take_pile, 3.2)
	W.add_interactable(gen_pos + Vector3.UP * 0.6, _gen_label, _use_gen, 3.0)
	W.add_interactable(crate_pos + Vector3.UP * 0.6, _crate_label, func(): G.items.restock(), 3.0)
	var door: Vector3 = cabin.radio_pos
	W.add_interactable(door, func(): return G.progress.radio_label(), func(): G.progress.open_radio(), 1.9)
	W.add_interactable(cabin.monitor_pos, func(): return G.L("Kamera-Monitore ansehen", "Watch the camera monitors"), func(): cabin.open_monitor(), 1.9)
	W.add_interactable(cabin.cot_pos, _cot_label, func(): G.items.rest(), 2.0)
	W.add_interactable(cabin.medkit_pos, _medkit_label, _use_medkit, 1.8)
	W.add_interactable(cabin.wall_pos, func(): return G.L("Beweiswand und Tagebuch ansehen", "Look at the evidence wall and journal"), func(): G.hud.open_overlay("journal"), 1.5)
	W.add_interactable(cabin.door_pos(), _door_label, _use_door, 1.7)
	W.add_interactable(pickup_home * Vector3(-0.8, 1.3, -0.55), _can_label, _take_can, 2.6)

func _crate_label() -> String:
	var d: String = G.progress.crate_label()
	if d != "" and not (G.flow and G.flow.roadblock_on()):
		return d
	return G.L("Ausrüstung auffüllen", "Restock equipment") if G.crate_ready_day <= G.day else G.L("Kiste leer (morgen wieder)", "Crate empty (refilled tomorrow)")

func _fire_label() -> String:
	var f := int(round(fuel))
	if wood > 0:
		return G.L("Holz nachlegen (Feuer %d %%, Holz: %d)" % [f, wood], "Add wood (fire %d %%, wood: %d)" % [f, wood]) if fuel > 0.0 else G.L("Feuer neu entfachen (Holz: %d)" % wood, "Relight the fire (wood: %d)" % wood)
	return G.L("Lagerfeuer %d %% – Holz vom Stapel holen" % f, "Campfire %d %% – get wood from the pile" % f) if fuel > 0.0 else G.L("Feuer aus – du brauchst Holz", "Fire out – you need wood")

func _feed_fire() -> void:
	if wood <= 0:
		G.note(G.L("Kein Holz. Am Holzstapel im Camp sammeln [E].", "No wood. Collect some at the woodpile in camp [E]."), 6)
		return
	add_wood()
	_warned = false
	Sfx.snap(fire_pos, 1.0)
	Sfx.place_snd()

func _refill_pile() -> void:
	if G.day != pile_day:
		pile_day = G.day
		pile = maxi(pile, PILE_DAILY)

func _pile_label() -> String:
	_refill_pile()
	if pile <= 0 and not pile_node.visible:
		return ""
	if wood >= CARRY_MAX:
		return G.L("Holzstapel (%d) – du trägst schon %d Scheite" % [pile, CARRY_MAX], "Woodpile (%d) – you're already carrying %d logs" % [pile, CARRY_MAX])
	return G.L("Holz nehmen (Stapel: %d)" % pile, "Take wood (pile: %d)" % pile) if pile > 0 else G.L("Holzstapel leer – morgen wieder", "Woodpile empty – refilled tomorrow")

func _take_pile() -> void:
	_refill_pile()
	if pile <= 0 or wood >= CARRY_MAX:
		return
	pile -= 1
	wood += 1
	Sfx.snap(pile_pos, 0.7)

func _gen_label() -> String:
	if cable_cut:
		return G.L("Generator: Kabel herausgerissen – flicken", "Generator: cable ripped out – patch it")
	var g := int(round(gas))
	if cans > 0 and gas < 75.0:
		return G.L("Generator: Benzin nachfüllen (Tank %d %%, Kanister: %d)" % [g, cans], "Generator: refuel (tank %d %%, cans: %d)" % [g, cans])
	return G.L("Generator %s (Tank %d %%)" % ["ausschalten" if gen_on else "einschalten", g], "Generator: switch %s (tank %d %%)" % ["off" if gen_on else "on", g])

func _use_gen() -> void:
	if cable_cut:
		cable_cut = false
		Sfx.place_snd()
		G.note(G.L("Kabel notdürftig geflickt. Der Generator läuft wieder.", "Cable patched up. The generator is running again."), 5)
		return
	if cans > 0 and gas < 75.0:
		cans -= 1
		gas = minf(100.0, gas + 60.0)
		Sfx.place_snd()
		return
	if gas <= 0.0:
		G.note(G.L("Kein Benzin. Kanister gibt es an der Kiste.", "No fuel. Cans are in the crate."), 5)
		return
	gen_on = not gen_on
	Sfx.play2d("click", -6.0)

func hud_alerts() -> Array:
	var a: Array = []
	if G.flow and G.flow.step in ["intro", "wood", "fire"]:
		return a
	if fuel <= 0.0:
		a.append(G.L("Lagerfeuer aus – Camp nicht sicher!", "Campfire out – camp not safe!"))
	elif fuel < 25.0:
		a.append(G.L("Lagerfeuer %d %% – Holz nachlegen" % int(fuel), "Campfire %d %% – add wood" % int(fuel)))
	if cable_cut:
		a.append(G.L("Generator: Kabel herausgerissen", "Generator: cable ripped out"))
	return a

# ---------------- Verbandskasten ----------------
const MEDKIT_HP := 35.0

func _medkit_label() -> String:
	if medkits <= 0:
		return G.L("Verbandskasten (leer – Nachschub morgen in der Kiste)", "First-aid kit (empty – more in the crate tomorrow)")
	if G.player.hp >= 99.0:
		return G.L("Verbandskasten (%d) – gerade nicht nötig" % medkits, "First-aid kit (%d) – not needed right now" % medkits)
	return G.L("Wunden verbinden (+%d Gesundheit, noch %d)" % [int(MEDKIT_HP), medkits], "Dress wounds (+%d health, %d left)" % [int(MEDKIT_HP), medkits])

func _use_medkit() -> void:
	if medkits <= 0 or G.player.hp >= 99.0:
		return
	medkits -= 1
	G.player.hp = minf(100.0, G.player.hp + MEDKIT_HP)
	Sfx.place_snd()
	G.note(G.L("Verband angelegt. Das brennt – aber es hält.", "Bandage applied. It stings – but it holds."), 4)

# ---------------- Bauwagentür, Pickup-Reifen ----------------
func toggle_door(open: bool = not cabin.door_open, snd := true) -> void:
	cabin.toggle_door(open, snd)

func _cot_label() -> String:
	if not (G.flow and G.flow.story_game()):
		return G.L("Auf der Pritsche ausruhen (bis zum Abend)", "Rest on the cot (until evening)")
	if G.flow.can_sleep():
		return G.L("Schlafen – erst die Tür zumachen", "Sleep – shut the door first") if cabin.door_open else G.L("Schlafen", "Sleep")
	if G.flow.step == "wait":
		return G.L("Ausruhen, bis George sich meldet", "Rest until George calls")
	if G.flow.step == "free":
		var h := fmod(G.time, 24.0)
		if h >= 6.0 and h < 19.0:
			return G.L("Hinlegen bis zum Abend (Tür zu)", "Lie down until evening (door shut)")
		return G.L("Schlafen bis zum Morgen (nachts, Tür zu)", "Sleep until morning (at night, door shut)")
	return G.L("Pritsche", "Cot")

func _door_label() -> String:
	return G.L("Tür schließen", "Close the door") if cabin.door_open else G.L("Tür öffnen", "Open the door")

func _use_door() -> void:
	toggle_door()

## Zerstochene Reifen: platt gedrückt, Wagen sackt ab
func set_tires_flat(on: bool) -> void:
	if on == tires_flat:
		return
	tires_flat = on
	var k := 0.5 if on else 1.0
	for t in tires:
		var tire: MeshInstance3D = t[0]
		var rim: MeshInstance3D = t[1]
		tire.scale = Vector3(1.22 if on else 1.0, 1.15 if on else 1.0, k)
		tire.position.y = 0.38 * k
		rim.position.y = 0.38 * k + (0.02 if on else 0.0)
	for c in pickup.get_children():
		if c is MeshInstance3D and not tires.any(func(t): return t[0] == c or t[1] == c):
			c.position.y += -0.17 if on else 0.17
	door.position.y += -0.17 if on else 0.17

func _can_label() -> String:
	if pickup_can == null or not pickup_can.visible:
		return ""
	return G.L("Benzinkanister nehmen", "Take the fuel can")

func _take_can() -> void:
	pickup_can.visible = false
	cans += 1
	Sfx.place_snd()
	if G.flow:
		G.flow.on_event("can")

## Generator: Anwerfen/Ausgehen bei jedem Wechsel (Schalter, Benzin, Kabel), Laufgeräusch blendet ein und aus
func _gen_sound(dt: float) -> void:
	var pw := has_power()
	if _gen_pw >= 0 and int(pw) != _gen_pw and Sfx.rec.has("gen_start"):
		Sfx.play3d("gen_start" if pw else "gen_stop", gen_pos + Vector3(0, 0.4, 0), -4.0, 1.0, 50.0, 3.0)
	_gen_pw = int(pw)
	if gen_snd:
		_gen_k = move_toward(_gen_k, 1.0 if pw else 0.0, dt * (0.6 if pw else 1.2))
		gen_snd.volume_db = linear_to_db(maxf(0.001, _gen_k)) - 8.0 + Sfx.trim("generator")
