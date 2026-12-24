extends MeshInstance3D
## See-Fläche (Wasserspiegel G.WATER). Spiegelung rechnet der Shader selbst (alle Grafikstufen).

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
	var m := material_override as ShaderMaterial
	var nf := G.night_factor()
	m.set_shader_parameter("glint", 1.0 - nf)
	if G.sky: # Spiegelbild: Himmelsfarben und Sonne aus dem Himmel
		var sm: ShaderMaterial = G.sky.mat
		var hor: Color = sm.get_shader_parameter("hor_col")
		var dim: float = G.sky.env.background_energy_multiplier
		m.set_shader_parameter("sky_top", (sm.get_shader_parameter("top_col") as Color) * dim)
		m.set_shader_parameter("sky_hor", hor * dim)
		m.set_shader_parameter("wood_col", hor.lerp(Color(0.07, 0.1, 0.08) * (1.0 - nf * 0.9), 0.62))
		var sd: Vector3 = sm.get_shader_parameter("sun_dir")
		m.set_shader_parameter("sun_dir", sd)
		m.set_shader_parameter("afterglow", G.sky.afterglow)
		m.set_shader_parameter("sun_col", sm.get_shader_parameter("sun_col"))
		m.set_shader_parameter("sun_glint", (1.0 - nf) * (1.0 - G.sky.cloud_k) * smoothstep(-0.02, 0.08, sd.y))
	# nachts: Mondbahn auf dem Wasser (bei Wolken/Regen schwächer)
	var mg := 0.0
	if G.sky and nf > 0.5:
		mg = smoothstep(0.55, 0.85, nf) * (1.0 - G.sky.cloud_k * 0.85)
		# Richtung wie der Mond, aber flach (höchstens 16°): bei hohem Mond läge die Spiegelung sonst direkt vor den Füßen
		# am Ufer; so zieht sich die Bahn bis zum Horizont unter dem Mond
		var md: Vector3 = G.sky.mat.get_shader_parameter("moon_dir")
		var hz := Vector2(md.x, md.z).normalized()
		var el := minf(asin(clampf(md.y, -1.0, 1.0)), deg_to_rad(16.0))
		m.set_shader_parameter("moon_dir", Vector3(hz.x * cos(el), sin(el), hz.y * cos(el)))
	m.set_shader_parameter("moon_glint", mg)
