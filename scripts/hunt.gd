extends Node3D
## Jagd (Port von hunt.js): Hochsitze am Waldrand, Blutspuren (Kreatur blutet nach Treffern, Regen wäscht sie weg),
## Blutproben als Beweis, Nest in der Höhle mit einer Leuchtfackel anzünden (dann heilt es dort nicht mehr).

const STAND_H := 3.4
const PLAT := 1.5
const MAX_BLOOD := 400

var stands: Array = [] # {root, foot, top, y0, look, shakes}
var blood: Array = [] # {x, y, z, wound, time} oder null
var blood_head := 0
var blood_mm: MultiMesh
var sampled := {}
var nest_burned := false
var nest_fire_t := 0.0
var nest_root: Node3D
var nest_light: OmniLight3D
var nest_flames: Array = []
var _drip_acc := 0.0
var _last_cr := Vector3.INF

func _ready() -> void:
	G.hunt = self
	_build_stands()
	var mmi := MultiMeshInstance3D.new()
	blood_mm = MultiMesh.new()
	blood_mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.orientation = PlaneMesh.FACE_Y
	blood_mm.mesh = q
	blood_mm.instance_count = MAX_BLOOD
	blood_mm.visible_instance_count = 0
	var m := StandardMaterial3D.new()
	m.albedo_texture = G.clues._blood_tex() if G.clues else null
	m.albedo_color = Color(0.45, 0.03, 0.02)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.3
	m.render_priority = 1
	q.material = m
	mmi.multimesh = blood_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-500, -100, -500), Vector3(1000, 300, 1000))
	add_child(mmi)
	blood.resize(MAX_BLOOD)
	_build_nest_fire()

# ---------------- Hochsitze ----------------
func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, solid := false) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.visibility_range_end = 260.0
	parent.add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		b.collision_layer = 3
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
		mi.add_child(b)

func _stand_model(root: Node3D) -> void:
	var wood := _mat(Color(0.45, 0.34, 0.22))
	var dark := _mat(Color(0.3, 0.22, 0.15))
	var h := PLAT / 2.0
	for p in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		# Pfosten leicht nach außen gespreizt
		_box(root, Vector3(0.14, STAND_H + 1.4, 0.14), Vector3(p[0] * h * 1.08, (STAND_H + 1.4) / 2.0, p[1] * h * 1.08), wood, Vector3(-p[1] * 0.05, 0, p[0] * 0.05), true)
	_box(root, Vector3(PLAT + 0.1, 0.08, PLAT + 0.1), Vector3(0, STAND_H, 0), dark, Vector3.ZERO, true)
	# Brüstung (offen zur Leiter hinten +Z, Blick nach -Z)
	for s in [-1, 1]:
		_box(root, Vector3(0.05, 0.08, PLAT), Vector3(s * h, STAND_H + 0.95, 0), wood, Vector3.ZERO, false)
		_box(root, Vector3(0.04, 0.9, PLAT), Vector3(s * h, STAND_H + 0.5, 0), dark, Vector3.ZERO, true)
	_box(root, Vector3(PLAT, 0.08, 0.05), Vector3(0, STAND_H + 0.95, -h), wood)
	_box(root, Vector3(PLAT, 0.55, 0.04), Vector3(0, STAND_H + 0.3, -h), dark, Vector3.ZERO, true)
	# Dach
	_box(root, Vector3(PLAT + 0.5, 0.06, PLAT + 0.6), Vector3(0, STAND_H + 2.0, 0.05), dark, Vector3(0.18, 0, 0))
	G.rain_shelter(root, Vector3(PLAT + 0.3, 2.6, PLAT + 0.3), Vector3(0, STAND_H + 1.3, 0))
	# Leiter
	var lr := Node3D.new()
	root.add_child(lr)
	lr.position = Vector3(0, 0, h + 0.8)
	lr.rotation.x = -0.32
	for s in [-1, 1]:
		_box(lr, Vector3(0.07, STAND_H + 0.6, 0.07), Vector3(s * 0.28, (STAND_H + 0.6) / 2.0, 0), wood)
	for i in 10:
		_box(lr, Vector3(0.56, 0.04, 0.05), Vector3(0, 0.35 + i * 0.35, 0), wood)
	# Sitzbank
	_box(root, Vector3(PLAT - 0.3, 0.06, 0.3), Vector3(0, STAND_H + 0.45, h - 0.3), wood, Vector3.ZERO, true)

func _blocked(x: float, z: float, ang: float) -> int:
	var dx := -sin(ang)
	var dz := -cos(ang)
	var n := 0
	for t in G.world.forest.query(x + dx * 30.0, z + dz * 30.0, 32.0):
		var ox: float = t.x - x
		var oz: float = t.y - z
		var along := ox * dx + oz * dz
		if along < 3.0 or along > 55.0:
			continue
		if absf(ox * dz - oz * dx) < 1.2 + t.z * 3.0 + along * 0.04:
			n += 1
	return n

func _build_stands() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var spots := []
	for k in 6000:
		if spots.size() >= 5:
			break
		var x := rng.randf_range(-320, 320)
		var z := rng.randf_range(-320, 320)
		var fd := Terrain.forest_density(x, z)
		if fd < 0.2 or fd > 0.65:
			continue
		if Terrain.in_lake(x, z, 3.0) or Terrain.slope_at(x, z) > 0.35 or Terrain.height_at(x, z) > 45.0 or Terrain.road_dist(x, z) < 8.0:
			continue
		if Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 70.0 or Vector2(x - G.HUT.x, z - G.HUT.y).length() < 40.0:
			continue
		if G.near_place(x, z, 45.0) or G.LAIR_SPOTS.any(func(s): return Vector2(x - s["x"], z - s["z"]).length() < 80.0):
			continue
		if spots.any(func(s): return Vector2(s.x - x, s.y - z).length() < 150.0):
			continue
		if G.world.forest.query(x, z, 3.0).size() > 0:
			continue
		var best := -1.0
		var bs := 1e9
		for a in 24:
			var ang := TAU * a / 24.0
			var score := _blocked(x, z, ang) * 10.0 + Terrain.forest_density(x - sin(ang) * 35.0, z - cos(ang) * 35.0) * 5.0
			if score < bs:
				bs = score
				best = ang
		if bs > 3.0:
			continue
		spots.append(Vector3(x, z, best))
	for s in spots:
		var root := Node3D.new()
		add_child(root)
		root.position = Vector3(s.x, Terrain.height_at(s.x, s.y), s.y)
		root.rotation.y = s.z
		_stand_model(root)
		var foot := root.to_global(Vector3(0, 0, PLAT / 2.0 + 1.9))
		foot.y = Terrain.height_at(foot.x, foot.z)
		var top := root.to_global(Vector3(0, STAND_H + 0.1, 0.15))
		var st := {"root": root, "foot": foot, "top": top, "y0": root.position.y + STAND_H, "look": s.z, "shakes": 0}
		stands.append(st)
		G.world.add_interactable(foot + Vector3.UP * 1.2, func(): return "" if on_stand() else G.L("Hochsitz hochklettern", "Climb up the hunting stand"), climb.bind(st, true), 2.6)

func on_stand() -> Dictionary:
	if G.player == null:
		return {}
	var p: Vector3 = G.player.global_position
	for s in stands:
		if Vector2(p.x - s["top"].x, p.z - s["top"].z).length() < 1.2 and p.y > s["y0"] - 0.3:
			return s
	return {}

func climb(st: Dictionary, up: bool, quiet := false) -> void:
	var p = G.player
	if up:
		if st.get("weak", false) and not quiet:
			G.hud.say(G.L("Die Leiter ächzt. Die Streben sind locker – das war ich nicht.", "The ladder groans. The struts are loose – that wasn't me."))
			Sfx.snap(st["foot"], 1.0)
		p.global_position = st["top"] + Vector3.UP * 0.1
		p.yaw = st["look"]
		p.rotation.y = p.yaw
		if not quiet:
			G.note(G.L("Auf dem Hochsitz. Wölfe kommen hier nicht hoch – und du siehst weit über die Lichtung. [E] wieder runter.", "On the hunting stand. Wolves can't get up here – and you can see far across the clearing. [E] to climb down."), 7)
	else:
		p.global_position = st["foot"] + Vector3.UP * 0.2
	p.velocity = Vector3.ZERO
	st["shakes"] = 0
	Sfx.footstep("wood", p.global_position, false, false)

## Kreatur rüttelt am Hochsitz: beim dritten Mal fällt man runter
func shake(st: Dictionary) -> void:
	st["shakes"] += 1
	if st.get("weak", false): # angesägt (habits.gd): hält keinen einzigen Stoß
		st["shakes"] = 3
		st["weak"] = false
	var p = G.player
	p.shake = maxf(p.shake, 1.2)
	Sfx.crash(st["foot"])
	if st.get("solid", false): # Feuerwachturm: hält – aber es weiß, wo du bist
		if st["shakes"] == 1:
			G.note(G.L("Es hämmert gegen die Streben. Der Turm schwankt, aber er steht.", "It's hammering against the struts. The tower sways, but it stands."), 5, true)
		return
	if st["shakes"] >= 3:
		p.global_position = st["foot"] + Vector3(randf_range(-1, 1), 0.3, 0)
		p.velocity = Vector3.ZERO
		p.damage(22.0, st["top"])
		G.note(G.L("Der Hochsitz kippt – du stürzt in die Tiefe!", "The hunting stand tips over – you fall!"), 6, true)
		st["shakes"] = 0
	else:
		G.note(G.L("Es rüttelt am Hochsitz! Schieß – oder halt dich fest.", "It's shaking the stand! Shoot – or hold on.") if st["shakes"] == 1 else G.L("Die Pfosten knacken! Noch einmal, und du fällst.", "The posts are cracking! Once more and you'll fall."), 5, true)

# ---------------- Blut ----------------
func add_blood(x: float, z: float, wound, size := 1.0) -> void:
	if Terrain.in_lake(x, z, 0.1):
		return
	var y := Terrain.height_at(x, z) + 0.025
	var s := randf_range(0.22, 0.44) * size
	var b := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, 1, s))
	var i := blood_head
	blood_mm.set_instance_transform(i, Transform3D(b, Vector3(x, y, z)))
	blood_mm.visible_instance_count = maxi(blood_mm.visible_instance_count, i + 1)
	blood[i] = {"x": x, "y": y, "z": z, "wound": wound, "time": G.time}
	blood_head = (i + 1) % MAX_BLOOD

func wash_blood(max_age: float) -> void:
	for i in MAX_BLOOD:
		var b = blood[i]
		if b != null and G.time - b["time"] > max_age:
			blood_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			blood[i] = null

func inspect_blood(b: Dictionary) -> void:
	if int(b["wound"]) < 0:
		G.note(G.L("Tierblut. Hier wurde ein Tier angeschossen.", "Animal blood. An animal was shot here."), 5)
		return
	var nxt = null
	for o in blood:
		if o != null and o["wound"] == b["wound"] and o["time"] > b["time"] and (nxt == null or o["time"] < nxt["time"]):
			nxt = o
	var age := G.time - float(b["time"])
	var fresh := G.L("Noch feucht und hellrot.", "Still wet and bright red.") if age < 0.5 else (G.L("Schon angetrocknet.", "Already drying.") if age < 3.0 else G.L("Alt und dunkel.", "Old and dark."))
	var dir := G.L(" Hier endet die Spur.", " The trail ends here.")
	if nxt != null:
		var w: String = G.events.dir_word(G.compass_name(rad_to_deg(atan2(nxt["x"] - b["x"], -(nxt["z"] - b["z"])))), true)
		dir = G.L(" Die Tropfen führen nach %s." % w, " The drops lead to %s." % w)
	G.note(G.L("Blut. Viel davon – es ist verwundet. %s%s" % [fresh, dir], "Blood. A lot of it – it's wounded. %s%s" % [fresh, dir]), 8)
	if not sampled.has(b["wound"]):
		sampled[b["wound"]] = true
		Sfx.clack()
		G.add_evidence(G.L("Blutprobe des Biests", "Blood sample from the Beast"), 2)

# ---------------- Abgebrochenes Geweihstück (Beweis) ----------------
var antler_piece: Node3D
var antler_taken := false

func drop_antler(p: Vector3) -> void:
	if antler_piece or antler_taken:
		return
	antler_piece = Node3D.new()
	add_child(antler_piece)
	antler_piece.global_position = Vector3(p.x, Terrain.height_at(p.x, p.z) + 0.08, p.z)
	var bone := _mat(Color(0.5, 0.44, 0.34))
	_box(antler_piece, Vector3(0.05, 0.05, 0.7), Vector3.ZERO, bone, Vector3(0.05, 0.4, 0))
	_box(antler_piece, Vector3(0.035, 0.035, 0.34), Vector3(0.12, 0.05, -0.1), bone, Vector3(0.2, 1.3, 0))
	_box(antler_piece, Vector3(0.03, 0.03, 0.26), Vector3(-0.05, 0.06, 0.2), bone, Vector3(-0.3, -0.6, 0))

func _take_antler() -> void:
	antler_piece.queue_free()
	antler_piece = null
	antler_taken = true
	Sfx.clack()
	G.add_evidence(G.L("Abgebrochenes Geweihstück", "Broken piece of antler"), 4)
	G.note(G.L("Schwer wie Stein, innen noch warm. Das kann niemand wegerklären.", "Heavy as stone, still warm inside. Nobody can explain that away."), 6)

# ---------------- Nest ----------------
func _build_nest_fire() -> void:
	nest_root = Node3D.new()
	add_child(nest_root)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.5, 0.15, 0.85)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.3
	cone.height = 1.2
	cone.radial_segments = 6
	for i in 9:
		var f := MeshInstance3D.new()
		f.mesh = cone
		f.material_override = fm
		var a := TAU * i / 9.0
		f.position = Vector3(cos(a) * 1.5, 0.5, sin(a) * 1.5)
		nest_root.add_child(f)
		nest_flames.append(f)
	nest_light = OmniLight3D.new()
	nest_light.light_color = Color(1.0, 0.48, 0.19)
	nest_light.omni_range = 18.0
	nest_light.position.y = 1.2
	nest_root.add_child(nest_light)
	nest_root.visible = false
	move_nest()

func nest_pos() -> Vector3:
	return Vector3(G.lair["x"], Terrain.height_at(G.lair["x"], G.lair["z"]) + 0.6, G.lair["z"])

func move_nest() -> void:
	nest_root.position = nest_pos() - Vector3(0, 0.6, 0)
	nest_burned = false
	nest_fire_t = 0.0
	sampled.clear()

func burn_nest(silent := false) -> void:
	nest_burned = true
	nest_fire_t = 0.0 if silent else 120.0
	if silent:
		return
	G.items.counts["flare"] -= 1
	Sfx.flare(nest_pos())
	G.add_evidence(G.L("Nest des Biests in Brand gesteckt", "Set the Beast's nest on fire"), 3)
	G.note(G.L("Das Nest brennt. Hier wird es nie wieder heilen – und es weiß, wer das war.", "The nest is burning. It will never heal here again – and it knows who did it."), 9, true)
	var cr = G.creature
	if cr and cr.alive:
		cr.anger = 3
		get_tree().create_timer(2.5).timeout.connect(func(): Sfx.roar(cr.global_position))
		if cr.state != "trapped" and cr.state != "dead":
			cr.set_state("charge")

## gelockerte Streben (habits.gd) mit einem Holzscheit verkeilen
func _mend(st: Dictionary) -> void:
	if G.camp.wood <= 0:
		G.note(G.L("Dafür brauche ich ein Stück Holz.", "I need a piece of wood for that."))
		return
	G.camp.wood -= 1
	st["weak"] = false
	Sfx.wood_bang(st["foot"])
	G.note(G.L("Streben verkeilt. Der Hochsitz steht wieder fest.", "Struts wedged. The stand is solid again."))

func interactables() -> Array:
	var out := []
	var pp: Vector3 = G.player.global_position
	var st := on_stand()
	if not st.is_empty():
		out.append({"pos": st["top"] + Vector3.UP * 0.9, "label": G.L("Runterklettern", "Climb down"), "use": climb.bind(st, false), "r": 3.0})
	for s in stands:
		if s.get("weak", false) and st.is_empty() and (s["foot"] as Vector3).distance_to(pp) < 4.0:
			out.append({"pos": s["foot"] + Vector3.UP * 0.4, "label": G.L("Gelockerte Streben verkeilen (1 Holz)", "Wedge the loosened struts (1 wood)"), "use": _mend.bind(s), "r": 3.2})
	var best = null
	var bd := 1.8
	for b in blood:
		if b == null:
			continue
		var d := Vector2(b["x"] - pp.x, b["z"] - pp.z).length()
		if d < bd:
			bd = d
			best = b
	if best != null:
		out.append({"pos": Vector3(best["x"], best["y"], best["z"]), "label": G.L("Blutspur untersuchen", "Examine the blood trail") if sampled.has(best["wound"]) else G.L("Blutprobe nehmen", "Take a blood sample"), "use": inspect_blood.bind(best)})
	if antler_piece and antler_piece.global_position.distance_to(pp) < 3.0:
		out.append({"pos": antler_piece.global_position, "label": G.L("Geweihstück aufheben", "Pick up the piece of antler"), "use": _take_antler})
	var np := nest_pos()
	if not nest_burned and Vector2(pp.x - np.x, pp.z - np.z).length() < 3.5:
		var n: int = G.items.counts["flare"]
		out.append({"pos": np, "label": G.L("Nest mit einer Leuchtfackel anzünden", "Set the nest on fire with a flare") if n > 0 else G.L("Nest (eine Leuchtfackel würde es in Brand setzen)", "Nest (a flare would set it on fire)"), "use": func():
			if G.items.counts["flare"] > 0:
				burn_nest()
			else:
				G.note(G.L("Du brauchst eine Leuchtfackel, um das Nest anzuzünden.", "You need a flare to set the nest on fire."), 5)})
	return out

func _process(dt: float) -> void:
	if G.player:
		G.player.elevated = not on_stand().is_empty()
	# verwundete Kreatur tropft Blut
	var cr = G.creature
	if cr and cr.alive and cr.bleed > 0.02:
		var p: Vector3 = cr.global_position
		if _last_cr != Vector3.INF:
			_drip_acc += Vector2(p.x - _last_cr.x, p.z - _last_cr.z).length()
		if _drip_acc > lerpf(4.0, 1.4, cr.bleed):
			_drip_acc = 0.0
			add_blood(p.x + randf_range(-0.3, 0.3), p.z + randf_range(-0.3, 0.3), cr.wound, 0.8 + cr.bleed)
		_last_cr = p
		cr.bleed = maxf(0.0, cr.bleed - dt * 0.004)
	# Nestfeuer
	if nest_fire_t > 0.0:
		nest_fire_t -= dt
		var k := clampf(nest_fire_t / 30.0, 0.0, 1.0)
		nest_root.visible = k > 0.0
		var t := G.clock
		nest_light.light_energy = (3.0 + sin(t * 13.0) * 0.6 + randf() * 0.4) * k
		for i in nest_flames.size():
			var s := (0.7 + sin(t * (8.0 + i)) * 0.25 + randf() * 0.15) * (0.3 + 0.7 * k)
			nest_flames[i].scale = Vector3(1, s, 1)
			nest_flames[i].position.y = 0.2 + s * 0.45
	elif nest_root.visible:
		nest_root.visible = false

func to_save() -> Dictionary:
	return {"nest": nest_burned, "antler_taken": antler_taken, "antler": [antler_piece.global_position.x, antler_piece.global_position.z] if antler_piece else []}

func from_save(d: Dictionary) -> void:
	antler_taken = d.get("antler_taken", false)
	var ap: Array = d.get("antler", [])
	if ap.size() == 2:
		drop_antler(Vector3(ap[0], 0, ap[1]))
	if d.get("nest", false):
		burn_nest(true)
