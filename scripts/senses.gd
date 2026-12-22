extends Node3D
## Sinne: Wind, Geruch, Sichtbarkeit und Atem des Spielers. Das Biest (creature.gd) und das Wild (wildlife.gd) fragen hier,
## ob sie den Spieler riechen, sehen oder atmen hören können.
## Wind dreht langsam (alle paar Minuten) und ist im Spiel zu sehen statt als Anzeige: treibendes Laub, Gras und Kronen
## neigen sich, der Rauch des Lagerfeuers zieht mit; auf der Karte [M] steht ein Windpfeil.

const SMELL_MAX := 70.0 # so weit trägt kräftiger Wind den Geruch
const HOLD_S := 8.0 # so lange lässt sich die Luft anhalten

var ang := 0.0 # Richtung, in die der Wind weht (Welt: x = sin, z = cos)
var ang_goal := 0.0
var strength := 0.5 # 0 (still) … 1 (Sturm)
var str_goal := 0.5
var turn_t := 60.0
var visib := 1.0 # wie gut man den Spieler sieht (0 … ~1.3)
var cover := 0.0 # Deckung durch Farn, Gras, Gebüsch
var hidden := false # geduckt und schwer zu sehen (dunkler Bildrand, hud.gd)
var air := 1.0
var holding := false
var gasp := 0.0 # nach dem Luftanhalten: lautes Einatmen, das es hört
var leaves: GPUParticles3D
var leaf_mat: ParticleProcessMaterial
var _cover_t := 0.0
var _gust := 0.0

func _ready() -> void:
	G.senses = self
	ang = randf() * TAU
	ang_goal = ang
	leaves = GPUParticles3D.new()
	leaves.amount = 46
	leaves.lifetime = 7.0
	leaves.preprocess = 7.0
	leaves.local_coords = false
	leaves.visibility_aabb = AABB(Vector3(-30, -12, -30), Vector3(60, 24, 60))
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaf_mat = ParticleProcessMaterial.new()
	leaf_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	leaf_mat.emission_box_extents = Vector3(18, 4, 18)
	leaf_mat.spread = 14.0
	leaf_mat.gravity = Vector3(0, -0.55, 0)
	leaf_mat.angle_max = 360.0
	leaf_mat.angular_velocity_min = -220.0
	leaf_mat.angular_velocity_max = 220.0
	leaf_mat.turbulence_enabled = true
	leaf_mat.turbulence_noise_strength = 0.8
	leaf_mat.turbulence_noise_scale = 4.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	g.colors = PackedColorArray([Color(0.5, 0.36, 0.12), Color(0.38, 0.17, 0.07), Color(0.56, 0.45, 0.15), Color(0.3, 0.28, 0.12)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	leaf_mat.color_initial_ramp = gt
	leaves.process_material = leaf_mat
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.05)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.roughness = 1.0
	q.material = m
	leaves.draw_pass_1 = q
	add_child(leaves)

## Windrichtung als Einheitsvektor (x, z)
func dir() -> Vector2:
	return Vector2(sin(ang), cos(ang))

## Wind sofort setzen (Story, Prüfungen); hold = Sekunden bis zur nächsten Drehung
func set_wind(to: Vector2, k: float, hold := 240.0) -> void:
	ang = atan2(to.x, to.y)
	ang_goal = ang
	strength = k
	str_goal = k
	turn_t = hold

## Geruch des Spielers an der Stelle `at` (0 = nichts … 1 = direkt vor der Nase): trägt in einer Fahne mit dem Wind,
## gegen den Wind nur ein paar Meter. Regen wäscht ihn weg, im Bauwagen bleibt er drin.
func smell(at: Vector3) -> float:
	var p = G.player
	if p == null or p.in_cabin:
		return 0.0
	var v := Vector2(at.x - p.global_position.x, at.z - p.global_position.z)
	var d := v.length()
	if d < 0.5:
		return 1.0
	var along := smoothstep(0.45, 0.92, (v / d).dot(dir()))
	var reach := lerpf(4.0, lerpf(22.0, SMELL_MAX, strength), along)
	if G.weather:
		reach *= 1.0 - 0.6 * float(G.weather.rain_k())
	if p.elevated:
		reach *= 0.6
	return clampf(1.0 - d / reach, 0.0, 1.0)

## Hörweite des Spielers in Metern (Schritte, Schnaufen, Luftholen)
func loud() -> float:
	var p = G.player
	var r: float = 90.0 * pow(clampf(p.noise, 0.0, 1.0), 1.35) # Rennen 90, Gehen ~38, Schleichen ~15
	if p.exhaust > 0.35:
		r = maxf(r, 20.0 * p.exhaust)
	if gasp > 0.0:
		r = maxf(r, 16.0)
	if not holding:
		r = maxf(r, 6.5) # ruhiger Atem
	if G.weather:
		r *= 1.0 - 0.45 * float(G.weather.rain_k())
	return r

func _cover_at(x: float, z: float) -> float:
	var c := 0.0
	if G.world and G.world.grass:
		c = clampf(G.world.grass._grass_weight(x, z), 0.0, 1.0) * 0.45
	c = maxf(c, clampf(Terrain.forest_density(x, z), 0.0, 1.0) * 0.75)
	if G.world and G.world.forest and not G.world.forest.query(x, z, 1.6).is_empty():
		c = maxf(c, 0.85) # an einen Stamm gedrückt
	return c

func _process(dt: float) -> void:
	var p = G.player
	if p == null or not G.running or G.paused:
		return
	# Wind
	turn_t -= dt
	if turn_t <= 0.0:
		turn_t = randf_range(120.0, 260.0)
		ang_goal = ang + randf_range(-1.5, 1.5)
		str_goal = randf_range(0.25, 0.75)
	var sk := str_goal
	if G.weather:
		sk = maxf(sk, 0.95 * maxf(float(G.weather.k["dark"]) * 2.0 - 0.3, 0.0))
		sk = lerpf(sk, 0.12, float(G.weather.k["fog"]) * (1.0 - float(G.weather.rain_k()))) # Nebel: fast windstill
	strength = lerpf(strength, sk, minf(1.0, dt * 0.15))
	ang += clampf(G.angle_diff(ang, ang_goal), -0.02 * dt, 0.02 * dt)
	_gust = 0.75 + 0.25 * sin(G.clock * 0.43) + 0.2 * sin(G.clock * 1.17 + 2.0)
	var d := dir()
	RenderingServer.global_shader_parameter_set("wind_vec", d * strength * _gust)
	leaves.global_position = p.global_position + Vector3(-d.x * 9.0, 4.5, -d.y * 9.0)
	leaf_mat.direction = Vector3(d.x, -0.12, d.y)
	leaf_mat.initial_velocity_min = 0.6 + strength * 3.0
	leaf_mat.initial_velocity_max = 1.4 + strength * 5.0
	leaves.emitting = not p.in_cabin
	if G.camp and G.camp.smoke:
		(G.camp.smoke.process_material as ParticleProcessMaterial).gravity = Vector3(d.x * strength * 1.1, 0.25, d.y * strength * 1.1)
	# Atem: geduckt und still oder im Zielfernrohr mit der Sprint-Taste anhalten
	var hs: float = Vector2(p.velocity.x, p.velocity.z).length()
	var can: bool = ((p.crouching and hs < 0.6) or p.aim_k > 0.8) and G.overlay == "" and not p.frozen
	var want: bool = can and Input.is_action_pressed("sprint") and p.exhaust < 0.6
	if holding and (not want or air <= 0.0):
		if air < 0.45:
			gasp = 1.2
			if G.hud:
				p.exhaust = maxf(p.exhaust, 0.45 * (1.0 - air))
		holding = false
	elif not holding and want and air > 0.3:
		holding = true
	air = clampf(air + (-dt / HOLD_S if holding else dt / 5.0), 0.0, 1.0)
	gasp = maxf(0.0, gasp - dt)
	# Sichtbarkeit
	_cover_t -= dt
	if _cover_t <= 0.0:
		_cover_t = 0.25
		cover = _cover_at(p.global_position.x, p.global_position.z)
	var night := G.night_factor()
	var light := lerpf(1.0, 0.3, night)
	if G.weather:
		light *= 1.0 - 0.35 * float(G.weather.k["fog"])
	if p.flash_on:
		light = maxf(light, 1.15 * night)
	if night > 0.3 and G.items and G.items.near_flare(p.global_position, 12.0):
		light = 1.0
	if p.in_camp and G.camp and G.camp.fuel > 0.0:
		light = maxf(light, 0.8)
	var motion := 0.6 if hs < 0.4 else (1.3 if hs > 4.5 else 1.0)
	var posture := (0.6 * (1.0 - 0.7 * cover)) if p.crouching else (1.0 - 0.3 * cover)
	visib = light * motion * posture
	hidden = p.crouching and visib < 0.2 and not p.in_cabin

func to_save() -> Dictionary:
	return {"ang": ang, "k": str_goal}

func from_save(d: Dictionary) -> void:
	ang = float(d.get("ang", ang))
	ang_goal = ang
	str_goal = float(d.get("k", str_goal))
	strength = str_goal
