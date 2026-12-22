extends Node3D
## Felsen, Baumstümpfe, Büsche, Wildkräuter, Totholz (alle CC0 Poly Haven) verteilen, mit Sichtweite + Kollision.

var rock_meshes: Array[Mesh] = []
var stump_mesh: Mesh

func _meshes(path: String) -> Array[Mesh]:
	var out: Array[Mesh] = []
	var ps: PackedScene = load(path)
	var inst := ps.instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		out.append((mi as MeshInstance3D).mesh)
	inst.free()
	return out

func _ready() -> void:
	rock_meshes = _meshes("res://assets/models/rock_moss_set_01/rock_moss_set_01_1k.gltf")
	stump_mesh = _meshes("res://assets/models/tree_stump_01/tree_stump_01_1k.gltf")[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2025
	var placed := 0
	var tries := 0
	while placed < 260 and tries < 6000:
		tries += 1
		var x := rng.randf_range(-385, 385)
		var z := rng.randf_range(-385, 385)
		var slope := Terrain.slope_at(x, z)
		var d := Terrain.forest_density(x, z)
		if rng.randf() > 0.15 + slope * 0.8 + d * 0.3:
			continue
		if not _free(x, z, 6.0):
			continue
		var s := rng.randf_range(0.6, 1.6) * (1.6 if slope > 0.6 else 1.0)
		_place(rock_meshes[rng.randi() % rock_meshes.size()], x, z, s, rng.randf() * TAU, 0.35 * s, 170.0, true)
		placed += 1
	# Felsen um die Höhlenplätze
	for sp in G.LAIR_SPOTS:
		for i in 8:
			var a := TAU * i / 8.0 + rng.randf_range(-0.2, 0.2)
			var r := rng.randf_range(9.0, 14.0)
			_place(rock_meshes[rng.randi() % rock_meshes.size()], sp["x"] + cos(a) * r, sp["z"] + sin(a) * r, rng.randf_range(2.0, 3.2), rng.randf() * TAU, 1.0, 220.0, true)
	placed = 0
	tries = 0
	while placed < 70 and tries < 3000:
		tries += 1
		var x := rng.randf_range(-380, 380)
		var z := rng.randf_range(-380, 380)
		if Terrain.forest_density(x, z) < 0.4 or not _free(x, z, 5.0):
			continue
		_place(stump_mesh, x, z, rng.randf_range(0.8, 1.3), rng.randf() * TAU, 0.3, 120.0, true)
		placed += 1
	_vegetation(rng)

func _free(x: float, z: float, r: float) -> bool:
	if Terrain.road_dist(x, z) < r or Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 30.0 or Vector2(x - G.HUT.x, z - G.HUT.y).length() < 18.0:
		return false
	if G.near_place(x, z, 1.5):
		return false
	if Terrain.height_at(x, z) < G.WATER + 0.6:
		return false
	return true

func _place(mesh: Mesh, x: float, z: float, s: float, rot: float, sink: float, vis: float, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	mi.position = Vector3(x, Terrain.height_at(x, z) - sink * 0.4, z)
	mi.rotation.y = rot
	mi.scale = Vector3.ONE * s
	mi.visibility_range_end = vis
	mi.visibility_range_end_margin = 15.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if solid:
		var aabb := mesh.get_aabb()
		var b := StaticBody3D.new()
		b.collision_layer = 3
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = maxf(aabb.size.x, aabb.size.z) * 0.4
		sh.height = aabb.size.y
		cs.shape = sh
		cs.position = Vector3(aabb.get_center().x, aabb.get_center().y, aabb.get_center().z)
		b.add_child(cs)
		mi.add_child(b)
	return mi

func _m(id: String) -> Array[Mesh]:
	return _meshes("res://assets/models/%s/%s_1k.gltf" % [id, id])

## Unterholz: Büsche am Waldrand, Kräuter/Brennnesseln, Totholz und liegende Stämme im Wald
func _vegetation(rng: RandomNumberGenerator) -> void:
	# [Meshes, Gruppen, Walddichte min/max, Größe min/max, Sichtweite, Schatten, fest, Abstand zu Wegen, je Gruppe, Gruppenradius]
	var sets := [
		[_m("shrub_02"), 650, 0.12, 0.8, 1.4, 2.3, 85.0, true, false, 4.0, 4, 4.0],
		[_m("shrub_03"), 500, 0.05, 0.7, 1.6, 2.6, 45.0, false, false, 3.0, 5, 3.0],
		[_m("shrub_04"), 300, 0.3, 1.0, 1.4, 2.2, 45.0, false, false, 3.0, 3, 3.0],
		[_m("weed_plant_02"), 500, 0.0, 0.6, 2.4, 3.4, 40.0, false, false, 2.5, 6, 2.5],
		[_m("nettle_plant"), 450, 0.15, 0.7, 3.0, 4.2, 40.0, false, false, 3.0, 7, 2.0],
		[_m("dry_branches_medium_01"), 500, 0.35, 1.0, 0.8, 1.3, 45.0, false, false, 3.0, 2, 3.0],
		[_m("dead_tree_trunk"), 80, 0.4, 1.0, 0.8, 1.1, 130.0, true, true, 5.0, 1, 0.0],
		[_m("tree_stump_02"), 60, 0.4, 1.0, 0.8, 1.2, 120.0, true, true, 5.0, 1, 0.0],
	]
	for s in sets:
		var meshes: Array[Mesh] = s[0]
		# Oktober: Büsche und Kräuter oliv bis rostgelb (die Scans sind dunkel und blaugrau), Totholz unverändert
		var ov: StandardMaterial3D = null
		if not s[8] and meshes[0].resource_path.find("dry_branches") < 0:
			ov = (meshes[0].surface_get_material(0) as StandardMaterial3D).duplicate()
			ov.albedo_color = [Color(1.1, 0.92, 0.42), Color(1.05, 0.7, 0.36), Color(0.92, 0.98, 0.5)][sets.find(s) % 3]
			ov.backlight_enabled = true
			ov.backlight = Color(0.26, 0.22, 0.07)
		var placed := 0
		var tries := 0
		while placed < s[1] and tries < s[1] * 12:
			tries += 1
			var x := rng.randf_range(-385, 385)
			var z := rng.randf_range(-385, 385)
			var d := Terrain.forest_density(x, z)
			if d < s[2] or d > s[3] or Terrain.slope_at(x, z) > 0.75:
				continue
			# Büsche gehäuft am Waldrand (Übergang Wiese/Wald)
			if rng.randf() > 0.35 + 0.65 * (1.0 - absf(d - (s[2] + s[3]) * 0.5) / maxf(0.01, (s[3] - s[2]) * 0.5)):
				continue
			if not _free_soft(x, z, s[9]):
				continue
			for j in int(s[10]):
				var a := rng.randf() * TAU
				var rr: float = s[11] * sqrt(rng.randf())
				var px := x + cos(a) * rr
				var pz := z + sin(a) * rr
				if j > 0 and not _free_soft(px, pz, s[9]):
					continue
				var mi := _place(meshes[rng.randi() % meshes.size()], px, pz, rng.randf_range(s[4], s[5]), rng.randf() * TAU, 0.05, s[6], s[8])
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if s[7] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if ov:
					mi.material_override = ov
			placed += 1

## wie _free, aber Unterholz darf näher ans Camp (nicht direkt hinein)
func _free_soft(x: float, z: float, r: float) -> bool:
	if Terrain.road_dist(x, z) < r or Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 14.0 or Vector2(x - G.HUT.x, z - G.HUT.y).length() < 9.0:
		return false
	return Terrain.height_at(x, z) > G.WATER + 0.4 and not G.near_place(x, z, -1.0)
