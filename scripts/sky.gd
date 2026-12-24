extends Node3D
const Look := preload("res://scripts/look.gd")
## Tag/Nacht: Himmel-Shader, Sonne bzw. Mond (ein schattenwerfendes Richtungslicht), Umgebungslicht, Nebel.
## Entspricht sky.js. Wetter (weather.gd) verändert fog_k / cloud_k / dark_k.

var env: Environment
var we: WorldEnvironment
var light: DirectionalLight3D
var mat: ShaderMaterial
var day := 1.0 # 1 = heller Tag (für KI-Sicht)
var fog_k := 0.0 # Wetter
var cloud_k := 0.0
var dark_k := 0.0
var flash := 0.0 # Blitz
var t := 0.0

const NIGHT_TOP := Color(0.011, 0.018, 0.025)
const NIGHT_HOR := Color(0.035, 0.048, 0.055)
const DUSK_HOR := Color(0.9, 0.58, 0.34)

func _ready() -> void:
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/sky.gdshader")
	mat.set_shader_parameter("noise", _cloud_noise())
	var sky := Sky.new()
	sky.sky_material = mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES # kräftige Farben + Kontrast (AgX wirkte blass und kalt)
	env.tonemap_white = 4.0 # helle Flächen nicht ausbrennen
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.07
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.25
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.volumetric_fog_enabled = true
	env.volumetric_fog_length = 70.0
	env.volumetric_fog_detail_spread = 1.5
	env.volumetric_fog_gi_inject = 0.0
	env.volumetric_fog_anisotropy = 0.35 # Lichtstrahlen durch die Kronen, zur Sonne hin heller
	env.fog_aerial_perspective = float(G.look["aerial"]) # Ferne nimmt die Himmelsfarbe an (bläulich statt beige)
	env.adjustment_enabled = true
	RenderingServer.global_shader_parameter_set("cloud_shadow_tex", _shadow_noise())
	we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	light = DirectionalLight3D.new()
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	light.directional_shadow_max_distance = 90.0
	light.shadow_blur = float(G.look["shadow_blur"])
	light.shadow_bias = 0.04
	light.shadow_normal_bias = 1.5
	light.light_volumetric_fog_energy = 1.0
	add_child(light)
	# Bodennebel: flache Nebelschicht um den Spieler (nachts, Dämmerung, Morgen), dicht am Boden, nach oben dünn
	mist = FogVolume.new()
	mist.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	mist.size = Vector3(140, 7, 140)
	mist_mat = FogMaterial.new()
	mist_mat.density = 0.0
	mist_mat.height_falloff = 1.4
	mist_mat.albedo = Color(0.85, 0.9, 1.0)
	mist_mat.edge_fade = 0.4
	mist.material = mist_mat
	add_child(mist)

## 3D-Rauschen 64³ für die Wolken: im PNG liegen 8×8 Scheiben nebeneinander
func _cloud_noise() -> ImageTexture3D:
	var img := (load("res://assets/textures/natur/wolken.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var slices: Array[Image] = []
	for z in 64:
		slices.append(img.get_region(Rect2i((z % 8) * 64, (z / 8) * 64, 64, 64)))
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGB8, 64, 64, 64, false, slices)
	return tex

## Weiches, kachelbares Rauschen für die Wolkenschatten (canopy.gdshaderinc)
var _shadow_tex: ImageTexture
func _shadow_noise() -> ImageTexture:
	var fn := FastNoiseLite.new()
	fn.seed = 21
	fn.frequency = 0.022
	fn.fractal_octaves = 3
	var img := fn.get_seamless_image(128, 128)
	img.convert(Image.FORMAT_L8)
	_shadow_tex = ImageTexture.create_from_image(img)
	return _shadow_tex

## Das Auge gewöhnt sich ans Licht am Standort: unter dichten Kronen und im Bauwagen wird das Bild langsam heller, draußen
## wieder dunkler. Kommt nur aus dem Ort (nicht aus dem Bild), pumpt also nie beim Umsehen.
var afterglow := 0.0
var adapt := 0.0
var _adapt_new := true
func _adapt_to_place(dt: float, nf: float) -> float:
	var p = G.player
	if p == null or not is_instance_valid(G.world) or G.world.forest == null:
		return 0.0
	var q: Vector3 = p.global_position
	var want := 0.0
	if p.in_cabin:
		want = Look.dn(G.look["exp_cabin"], nf) * (0.35 if G.camp and G.camp.has_power() else 1.0)
	else:
		want = float(G.look["exp_wood"]) * smoothstep(0.08, 0.32, G.world.forest.canopy_at(q.x, q.z)) * (1.0 - nf * 0.75)
	adapt = want if _adapt_new else lerpf(adapt, want, minf(1.0, dt * 0.9))
	_adapt_new = false
	return adapt

var mist: FogVolume
var mist_mat: FogMaterial

## Grafikstufe: niedrig / mittel / hoch / ultra
func apply_quality(q: String) -> void:
	env.ssao_enabled = q != "niedrig"
	env.volumetric_fog_enabled = q != "niedrig"
	env.ssr_enabled = q == "hoch" or q == "ultra"
	env.ssil_enabled = q == "ultra"
	# SSAO/SSIL in halber Auflösung: kaum sichtbarer Unterschied, deutlich billiger
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
	light.directional_shadow_max_distance = {"niedrig": 50.0, "mittel": 80.0, "hoch": 110.0, "ultra": 150.0}[q]
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == "niedrig" else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	RenderingServer.directional_shadow_atlas_set_size(2048 if q == "niedrig" else 4096, true)

func sun_direction(h: float) -> Vector3:
	# Bogen: Aufgang im Osten (+x), mittags im Süden (+z), Untergang im Westen (-x)
	var a := (h - G.SUNRISE) / (G.SUNSET - G.SUNRISE) * PI
	return Vector3(cos(a), sin(a) * 0.82, sin(a) * 0.5 + 0.12).normalized()

func _process(dt: float) -> void:
	t += dt
	var h := fmod(G.time, 24.0)
	var nf := G.night_factor()
	var sun := sun_direction(h)
	var moon := sun_direction(fmod(h + 12.0, 24.0))
	moon = Vector3(moon.x, absf(moon.y) * 0.9 + 0.25, -moon.z * 0.4 - 0.3).normalized()
	var elev := sun.y
	day = clampf(1.0 - nf, 0.0, 1.0) * (1.0 - dark_k * 0.5)
	var dusk := smoothstep(0.35, 0.0, absf(elev - 0.05)) * (1.0 - nf * 0.6)

	# Himmelsfarben
	var top := (G.look["day_top"] as Color).lerp(Color(0.24, 0.33, 0.52), dusk * 0.7).lerp(NIGHT_TOP, nf) # Dämmerung: warmes Graublau statt Lila
	var hor := (G.look["day_hor"] as Color).lerp(DUSK_HOR, dusk * 0.5).lerp(NIGHT_HOR, nf)
	var grey := Color(0.42, 0.45, 0.49).lerp(Color(0.03, 0.035, 0.045), nf)
	top = top.lerp(grey * 0.9, cloud_k * 0.85)
	hor = hor.lerp(grey, cloud_k * 0.8)
	if flash > 0.0:
		top = top.lerp(Color(0.6, 0.65, 0.8), flash)
		hor = hor.lerp(Color(0.7, 0.72, 0.85), flash)
		flash = maxf(0.0, flash - dt * 3.0)
	var sun_c := Color(1.0, 0.91, 0.76).lerp(Color(1.0, 0.6, 0.32), dusk) # warm gegen kühlen Himmel
	sun_c = sun_c.lerp(Color(0.82, 0.86, 0.88), fog_k * 0.85) # im Nebel kein warmer Sonnenhof (wurde ein beiger Ring)
	mat.set_shader_parameter("top_col", top)
	mat.set_shader_parameter("hor_col", hor)
	# unter dem Horizont: im Wetternebel Nebelgrau (abgedunkelt wurde der Dämmerungston ein brauner Streifen)
	mat.set_shader_parameter("ground_col", hor.darkened(0.6).lerp(Color(0.6, 0.64, 0.68) * (1.0 - nf * 0.9), smoothstep(0.0, 0.5, fog_k)))
	mat.set_shader_parameter("sun_col", sun_c)
	mat.set_shader_parameter("sun_dir", sun)
	mat.set_shader_parameter("moon_dir", moon)
	# Nachglühen im Westen nach Sonnenuntergang (auch im Spiegelbild des Sees, water.gd)
	afterglow = smoothstep(-0.42, -0.06, elev) * smoothstep(0.1, -0.05, elev)
	mat.set_shader_parameter("afterglow", afterglow)
	mat.set_shader_parameter("night", nf)
	mat.set_shader_parameter("dusk", dusk)
	mat.set_shader_parameter("t", t)
	# nachts weniger Wolken (Sterne sichtbar), Wetter mehr
	mat.set_shader_parameter("cloud_cover", lerpf(lerpf(0.4, 0.3, nf), 0.86, cloud_k))
	mat.set_shader_parameter("cloud_dark", dark_k)
	mat.set_shader_parameter("cloud_lit", Color(1.0, 0.97, 0.93).lerp(Color(1.0, 0.62, 0.34), dusk).lerp(Color(0.19, 0.23, 0.28), nf) * (1.0 - cloud_k * 0.55))
	mat.set_shader_parameter("cloud_top", top.lerp(Color(0.72, 0.76, 0.82), 0.45 * (1.0 - nf)))
	mat.set_shader_parameter("cloud_shade", Color(0.5, 0.54, 0.6).lerp(Color(0.46, 0.38, 0.38), dusk).lerp(Color(0.018, 0.024, 0.031), nf) * (1.0 - cloud_k * 0.25))

	# Licht: Sonne am Tag, Mond in der Nacht (gleiches Licht, damit nur EINE Schattenkarte)
	var use_moon := nf > 0.55
	mat.set_shader_parameter("light_dir", moon if use_moon else sun)
	var dir := moon if use_moon else sun
	light.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	if use_moon:
		light.light_color = Color(0.66, 0.76, 0.92)
		light.light_energy = float(G.look["moon"]) * smoothstep(0.55, 0.85, nf) * (1.0 - cloud_k * 0.6)
	else:
		light.light_color = sun_c
		light.light_energy = float(G.look["sun"]) * smoothstep(-0.02, 0.22, elev) * (1.0 - cloud_k * 0.65) * (1.0 - nf)
	light.shadow_enabled = light.light_energy > 0.02
	light.light_energy += flash * 2.0

	env.ambient_light_color = Color(0.35, 0.43, 0.52) # Mondlicht-Grundton
	env.ambient_light_sky_contribution = lerpf(1.0, 0.45, nf)
	env.ambient_light_energy = Look.dn(G.look["ambient"], nf) + flash * 2.0
	env.background_energy_multiplier = lerpf(1.0, 0.8, nf)
	var blue_hour := smoothstep(0.02, 0.35, nf) * smoothstep(0.95, 0.5, nf)
	env.tonemap_exposure = Look.dn(G.look["exposure"], nf) * (1.0 + blue_hour * float(G.look["exp_dusk"]) + _adapt_to_place(dt, nf)) # Dämmerungssehen
	# Wolkenschatten: ziehen mit den Wolken; bei geschlossener Decke und nachts keine
	var wind_t := t * 0.0011
	RenderingServer.global_shader_parameter_set("cloud_shadow", Vector4(wind_t, wind_t * 0.4, float(G.look["cloud_shadow"]) * (1.0 - nf) * (1.0 - cloud_k) * (1.0 - fog_k * 0.7) * smoothstep(0.02, 0.25, elev), 0.5))
	env.adjustment_saturation = Look.dn(G.look["sat"], nf) * (1.0 - dusk * 0.12) * (1.0 - cloud_k * 0.15)
	env.adjustment_contrast = Look.dn(G.look["contrast"], nf)
	# Nebel: Distanz (Ferne) + volumetrisch (Lichtkegel der Lampe)
	# feste graugrüne Nebelfarbe, dichter Distanznebel (Retro: die Welt endet nach wenigen hundert Metern im Grau)
	var fog_c: Color = (G.look["fog_col"][0] as Color).lerp(G.look["fog_dusk"], dusk * 0.7)
	env.fog_sun_scatter = lerpf(0.12, 0.06, dusk) * (1.0 - nf) * (1.0 - fog_k) # zur Sonne hin leuchtet der Dunst
	env.fog_light_color = fog_c.lerp(G.look["fog_col"][1], nf).lerp(Color(0.5, 0.54, 0.57) * (1.0 - nf * 0.9), fog_k * 0.8)
	# Wetternebel: kühles Grau statt Beige – Himmel mit eingenebelt, keine warme Himmelsfarbe in der Ferne
	env.fog_sky_affect = 0.25 + fog_k * 0.6
	env.fog_aerial_perspective = float(G.look["aerial"]) * (1.0 - fog_k * 0.85)
	# durchs Glas (Fernglas, Zielfernrohr) weniger Dunst: die Optik holt Kontrast zurück, sonst hilft der Zoom kaum
	var glass := 1.0
	if G.player and G.player.cam:
		var zoom := float(G.settings["fov"]) / maxf(G.player.cam.fov, 1.0)
		glass = lerpf(1.0, 0.6, clampf((zoom - 1.0) / 3.0, 0.0, 1.0))
	# Tagesgang: Frühnebel hängt bis etwa neun im Tal, mittags klar, gegen Abend zieht es wieder zu
	var veil := 1.0 + 1.1 * smoothstep(9.5, 6.5, h) + 0.45 * smoothstep(15.5, 18.5, h)
	env.fog_density = (Look.dn([float(G.look["fog"][0]) * veil, G.look["fog"][1]], nf) + fog_k * 0.025) * glass
	# Wildtiere (animal.gdshader) rechnen ihren schwächeren Nebel selbst, mit derselben Farbe und Dichte
	var fc := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	RenderingServer.global_shader_parameter_set("animal_fog", Vector4(fc.r, fc.g, fc.b, env.fog_density))
	env.fog_height = -10.0
	env.fog_height_density = 0.0
	# Lichtstrahlen durch die Kronen; tagsüber dünn
	var haze := lerpf(0.0009, 0.0032, dusk) * float(G.look["haze"]) * (1.0 - nf) * (1.0 - cloud_k * 0.6)
	env.volumetric_fog_density = (haze + lerpf(0.0, 0.004, nf) + fog_k * 0.012) * glass
	env.volumetric_fog_albedo = Color(0.85, 0.88, 0.92).lerp(Color(0.92, 0.88, 0.82), dusk).lerp(Color(0.86, 0.88, 0.9), cloud_k).lerp(Color(0.85, 0.88, 0.92), nf).lerp(Color(0.78, 0.84, 0.9), fog_k)
	env.volumetric_fog_emission = Color(0, 0, 0)
	# Wetternebel und Frühnebel bekommen Himmelslicht: ohne wurden lange Wege durch den Bodennebel ein schwarzer Streifen am Horizont
	env.volumetric_fog_ambient_inject = lerpf(fog_k * 0.6, 0.12, nf)
	# Bodennebel: nachts und im Morgengrauen dicht, tagsüber weg
	var morning := smoothstep(4.0, 6.0, h) * smoothstep(9.5, 7.0, h)
	var md := maxf(nf * 0.016, morning * 0.014) + dusk * 0.006 + fog_k * 0.03
	mist_mat.density = md
	mist.visible = md > 0.002 and env.volumetric_fog_enabled
	if G.player:
		var pp: Vector3 = G.player.global_position
		mist.global_position = Vector3(pp.x, pp.y + 1.2, pp.z)
	# kühl, auch morgens: warm angestrahlt wurde der Bodennebel bei tiefer Sonne ein brauner Streifen am Horizont
	mist_mat.albedo = Color(0.85, 0.9, 1.0).lerp(Color(0.62, 0.66, 0.68), nf).lerp(Color(0.82, 0.87, 0.92), fog_k)
	light.light_volumetric_fog_energy = lerpf(1.0, 0.3, dusk) * (1.0 - fog_k * 0.5)
