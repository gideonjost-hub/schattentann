extends Node3D
## Felsen (CC0 rock_moss_set_01) und Baumstümpfe (CC0 tree_stump_01) verteilen, mit Sichtweite + Kollision.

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

func _free(x: float, z: float, r: float) -> bool:
	if Terrain.road_dist(x, z) < r or Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 30.0 or Vector2(x - G.HUT.x, z - G.HUT.y).length() < 18.0:
		return false
	if Terrain.height_at(x, z) < G.WATER + 0.6:
		return false
	return true

func _place(mesh: Mesh, x: float, z: float, s: float, rot: float, sink: float, vis: float, solid: bool) -> void:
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
