extends Node3D
## Gelände-Mesh (16×16 Kacheln à 50 m, damit unsichtbare Teile weggelassen werden) + Kollision als Höhenfeld.

const CHUNKS := 16
var material: ShaderMaterial

static func tex(path: String) -> Texture2D:
	return load(path) as Texture2D

func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/terrain.gdshader")
	var T := "res://assets/textures/"
	for pair in [["leaves", "forest_leaves_02"], ["needles", "forest_ground_04"], ["meadow", "aerial_grass_rock"], ["road", "gravel_road"], ["rock", "rock_face"]]:
		material.set_shader_parameter(pair[0] + "_a", tex(T + pair[1] + "/" + pair[1] + "_Diffuse_1k.jpg"))
		material.set_shader_parameter(pair[0] + "_n", tex(T + pair[1] + "/" + pair[1] + "_nor_gl_1k.jpg"))
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	fn.fractal_octaves = 4
	nt.noise = fn
	material.set_shader_parameter("macro", nt)
	material.set_shader_parameter("water_level", G.WATER)
	_build_mesh()
	_build_collision()

## Splat-Gewichte: r Wald, g Wiese, b Weg, a Fels
func splat_at(x: float, z: float) -> Color:
	var d := Terrain.forest_density(x, z)
	var road := 1.0 - smoothstep(2.0, 4.5, Terrain.road_dist(x, z))
	var dc := Vector2(x - G.CAMP.x, z - G.CAMP.y).length()
	road = maxf(road, (1.0 - smoothstep(6.0, 10.5, dc)) * 0.8) # Camp: festgetretene Erde
	var dh := Vector2(x - G.HUT.x, z - G.HUT.y).length()
	road = maxf(road, (1.0 - smoothstep(5.0, 10.0, dh)) * 0.7)
	var rock := smoothstep(0.5, 0.85, Terrain.slope_at(x, z))
	var lake := Vector2(x - G.LAKE.x, z - G.LAKE.y).length()
	if Terrain.height_at(x, z) < G.WATER + 0.4 and lake < G.LAKE.z * 1.9:
		road = maxf(road, 0.6) # Schlamm am Ufer
	var forest := smoothstep(0.25, 0.6, d)
	var c := Color(forest, 1.0 - forest, 0.0, 0.0)
	c = c * (1.0 - road)
	c.b = road
	c = c * (1.0 - rock)
	c.a = rock
	return c

func _build_mesh() -> void:
	var cells := Terrain.N / CHUNKS # 16 Zellen je Kachel
	var W := Terrain.N + 1
	var S := Terrain.S
	# Normalen + Splat einmal fürs ganze Gitter
	var normals := PackedVector3Array()
	normals.resize(W * W)
	var splats := PackedColorArray()
	splats.resize(W * W)
	for iz in W:
		for ix in W:
			var x := ix * S - G.HALF
			var z := iz * S - G.HALF
			var hl := Terrain.heights[iz * W + maxi(ix - 1, 0)]
			var hr := Terrain.heights[iz * W + mini(ix + 1, W - 1)]
			var hu := Terrain.heights[maxi(iz - 1, 0) * W + ix]
			var hd := Terrain.heights[mini(iz + 1, W - 1) * W + ix]
			normals[iz * W + ix] = Vector3(hl - hr, 2.0 * S, hu - hd).normalized()
			splats[iz * W + ix] = splat_at(x, z)
	for cz in CHUNKS:
		for cx in CHUNKS:
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var cols := PackedColorArray()
			var tans := PackedFloat32Array()
			var idx := PackedInt32Array()
			var ox := cx * cells
			var oz := cz * cells
			var cw := cells + 1
			for j in cw:
				for i in cw:
					var gx := ox + i
					var gz := oz + j
					var k := gz * W + gx
					verts.append(Vector3(gx * S - G.HALF, Terrain.heights[k], gz * S - G.HALF))
					var n := normals[k]
					norms.append(n)
					cols.append(splats[k])
					var t := Vector3(1, 0, 0) - n * n.x
					t = t.normalized()
					tans.append_array([t.x, t.y, t.z, 1.0])
			for j in cells:
				for i in cells:
					var a := j * cw + i
					var d := a + 1
					var b := a + cw
					var c := b + 1
					idx.append_array([a, d, b, d, c, b])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_TANGENT] = tans
			arr[Mesh.ARRAY_COLOR] = cols
			arr[Mesh.ARRAY_INDEX] = idx
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(0, material)
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			add_child(mi)

func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	var shape := HeightMapShape3D.new()
	var W := Terrain.N + 1
	shape.map_width = W
	shape.map_depth = W
	var data := PackedFloat32Array()
	data.resize(W * W)
	for k in W * W:
		data[k] = Terrain.heights[k] / Terrain.S # gleichmäßig skaliert (siehe unten)
	shape.map_data = data
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3.ONE * Terrain.S
	body.add_child(cs)
	add_child(body)
