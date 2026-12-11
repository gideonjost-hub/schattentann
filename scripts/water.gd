extends MeshInstance3D
## See-Fläche (Wasserspiegel G.WATER). Spiegelung über Bildschirmraum-Reflexionen (Grafikstufe hoch/ultra).

func _ready() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(G.LAKE.z * 4.0, G.LAKE.z * 4.0)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	mesh = pm
	position = Vector3(G.LAKE.x, G.WATER, G.LAKE.y)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 6.0
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	fn.fractal_octaves = 3
	nt.noise = fn
	m.set_shader_parameter("wave", nt)
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(_dt: float) -> void:
	# Glanzstreifen nur bei Tageslicht
	(material_override as ShaderMaterial).set_shader_parameter("glint", 1.0 - G.night_factor())
