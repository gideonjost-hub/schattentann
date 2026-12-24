extends CharacterBody3D
## Spieler (Ego-Perspektive): Bewegung, Ausdauer, Leben, Taschenlampe mit Batterie. Entspricht player.js.

const WALK := 3.4
const SPRINT := 6.4
const CROUCH := 1.7
const EYE := 1.65
const EYE_CROUCH := 1.0

var cam: Camera3D
var head: Node3D
var flash: SpotLight3D
var bounce: OmniLight3D # vom Lichtfleck zurückgeworfenes Licht
var yaw := 0.0
var pitch := 0.0
var hp := 100.0
var stamina := 100.0
var winded := false # leer gerannt, Sprint gesperrt bis 25 %
var exhaust := 0.0 # 0..1 außer Atem: schweres Atmen (audio.gd) und Schwärze am Blickrand (hud.gd), statt Ausdauer-Balken
var battery := 100.0
var flash_on := false
var crouching := false
var eye := EYE
var bob := 0.0
var step_acc := 0.0
var shake := 0.0
var flinch := Vector2.ZERO
var flicker := 0.0 # Lampe setzt kurz aus (scares)
var elevated := false # auf dem Hochsitz
var last_hurt := -99.0
const REGEN_MAX := 60.0
var in_camp := false
var in_cabin := false
var aim_k := 0.0
var fov_target := -1.0 # von items.gd gesetzt (Zielfernrohr, Fernglas)
var noise := 0.0 # wie laut man gerade ist (KI)
var dodge_t := 0.0 # > 0: Ausweichsprung, nichts trifft (Biest, Keiler)
var dodge_cool := 0.0
var sway := Vector2.ZERO # Zittern beim Zielen
var frozen := false # Zwischensequenz / Schlaf: keine Bewegung, kein Umsehen

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	collision_layer = 1
	collision_mask = 1
	floor_max_angle = deg_to_rad(48)
	floor_snap_length = 0.6
	head = Node3D.new()
	head.position.y = EYE
	add_child(head)
	cam = Camera3D.new()
	cam.fov = G.settings["fov"]
	cam.near = 0.05
	cam.far = 1400.0
	head.add_child(cam)
	flash = SpotLight3D.new()
	flash.position = Vector3(0.18, -0.22, -0.2)
	flash.spot_range = 80.0
	flash.spot_angle = float(G.look["lamp_angle"])
	flash.spot_angle_attenuation = float(G.look["lamp_edge"])
	flash.spot_attenuation = 0.7 # flacher Abfall: Lichtkegel reicht spürbar weiter
	flash.light_energy = 0.0
	flash.light_color = Color(1.0, 0.93, 0.8)
	flash.light_volumetric_fog_energy = 0.2 # nur ein Hauch Lichtkegel: mehr macht die Ferne milchig-weiß und verdeckt, was man sucht
	flash.shadow_enabled = true
	flash.shadow_bias = 0.03
	flash.light_size = 0.04
	flash.light_cull_mask = 0xFFFFF & ~2 # Ego-Modelle (Ebene 2) nicht anstrahlen
	flash.light_projector = _lamp_mask() # Lampen-Struktur statt perfektem Kreis (LICHT.md)
	if args_has("nomask"):
		flash.light_projector = null
	cam.add_child(flash)
	bounce = OmniLight3D.new() # indirektes Licht, billig: ein schattenloses Licht knapp vor der getroffenen Fläche
	bounce.omni_range = 7.0
	bounce.omni_attenuation = 1.1
	bounce.light_specular = 0.0
	bounce.light_volumetric_fog_energy = 0.0
	bounce.light_color = Color(1.0, 0.88, 0.7)
	bounce.light_energy = 0.0
	bounce.visible = false
	bounce.top_level = true
	add_child(bounce)

func spawn(p: Vector3, yaw_deg := 0.0) -> void:
	global_position = Vector3(p.x, Terrain.height_at(p.x, p.z) + 0.1, p.z)
	yaw = deg_to_rad(yaw_deg)
	pitch = 0.0
	velocity = Vector3.ZERO

func _input(e: InputEvent) -> void:
	if not G.running or G.paused or frozen:
		return
	if e is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or args_has("selftest")):
		var m: Vector2 = e.relative
		if m.length() > 220.0:
			return # Ausreißer (Kamerasprünge)
		var k: float = 0.0022 * G.settings["sens"] * (0.35 if aim_k > 0.8 else 1.0)
		yaw -= m.x * k
		pitch -= m.y * k * (-1.0 if G.settings["invert_y"] else 1.0)
		pitch = clampf(pitch, -1.45, 1.45)

## Maske der Taschenlampe (Projektor) wie bei einer echten Stablampe: heller Kern, weich auslaufender Hof mit einem Hauch
## Reflektor-Ring, dahinter schwaches Streulicht bis zum Rand (man sieht, was neben dem Kegel steht, statt eine Scheibe
## mit harter Kante vor sich herzuschieben). Kern neutral, außen wärmer.
static func _lamp_mask() -> ImageTexture:
	const N := 256
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in N:
		for x in N:
			var dx := (x + 0.5) / N * 2.0 - 1.0
			var dy := (y + 0.5) / N * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var a := atan2(dy, dx)
			var v := 0.46 * exp(-pow(r / 0.2, 2.0)) # Kern
			v += 0.4 * (1.0 - smoothstep(0.06, 0.6, r)) # Hof
			v += 0.03 * exp(-pow((r - 0.47 - 0.008 * sin(a * 3.0)) / 0.035, 2.0)) # Reflektor-Ring
			v += 0.075 * (1.0 - smoothstep(0.55, 0.98, r)) # Streulicht
			v *= 1.0 + 0.03 * sin(a * 7.0 + r * 9.0) + rng.randf_range(-0.015, 0.015) # Glas nicht ganz sauber
			v = clampf(v, 0.0, 1.0)
			# Projektor-Bilder werden als sRGB gelesen: Kurve vorher umkehren, sonst fällt der Hof zu schnell ab
			var warm := smoothstep(0.1, 0.6, r)
			img.set_pixel(x, y, Color(v, v * lerpf(1.0, 0.94, warm), v * lerpf(1.0, 0.82, warm)).linear_to_srgb())
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func args_has(k: String) -> bool:
	return G.main != null and G.main.args.has(k)

func toggle_flash() -> void:
	if battery <= 0.0:
		G.note(G.L("Die Batterie ist leer.", "The battery is dead."))
		return
	flash_on = not flash_on
	Sfx.play2d("click", -12.0)

func damage(amount: float, from: Vector3 = Vector3.INF) -> void:
	if G.over or (is_instance_valid(G.dev) and G.dev.god):
		return
	if dodge_t > 0.0 and from != Vector3.INF:
		return
	var dmg := amount * float(G.D["dmg"])
	hp -= dmg
	last_hurt = G.clock
	if is_instance_valid(G.runlog):
		G.runlog.on_hurt(dmg, from)
	shake = maxf(shake, clampf(dmg / 30.0, 0.3, 1.2))
	if from != Vector3.INF:
		var to := (from - global_position)
		var local := global_transform.basis.inverse() * to
		flinch = Vector2(-signf(local.x) * 0.08, 0.12)
	if G.hud:
		G.hud.hurt(dmg, from)
	Sfx.play2d("hurt", -6.0)
	if hp <= 0.0:
		hp = 0.0
		if G.main:
			G.main.end_game(false, "death")

## Ausweichsprung: Springen + seitlich/rückwärts. Kurz, flach, ~3 m; kostet Ausdauer, 0,42 s lang trifft nichts.
func dodge(d: Vector3) -> void:
	d = d.normalized()
	velocity = d * 8.2 + Vector3.UP * 2.1
	dodge_t = 0.42
	dodge_cool = 0.9
	stamina = maxf(0.0, stamina - 18.0)
	var lx := (global_transform.basis.inverse() * d).x
	flinch = Vector2(-lx * 0.1, -0.05)
	Sfx.footstep(surface(), global_position, false, true)
	Sfx.whoosh(global_position)

func _physics_process(dt: float) -> void:
	if not G.running or G.paused or G.over:
		return
	if frozen:
		velocity = Vector3.ZERO
		return
	var input := Input.get_vector("move_left", "move_right", "move_fwd", "move_back")
	if G.overlay != "" and G.overlay != "map":
		input = Vector2.ZERO
	crouching = Input.is_action_pressed("crouch")
	var moving := input.length() > 0.1
	# Ganz leer gerannt: erst ab 25 % wieder sprinten (sonst stotternder Sprint an der Grenze)
	if stamina <= 0.5:
		winded = true
	elif stamina >= 25.0:
		winded = false
	var sprint := Input.is_action_pressed("sprint") and moving and not crouching and not winded and aim_k < 0.3
	var speed := CROUCH if crouching else (SPRINT if sprint else WALK)
	if hp < 30.0:
		speed *= 0.85
	if Terrain.water_depth(global_position.x, global_position.z) > 0.3:
		speed *= 0.55
	# Ausdauer: ~10 s Sprint (≈ 64 m), voll in ~8 s im Stehen bzw. ~12 s im Gehen
	stamina = clampf(stamina + (-10.0 if sprint else (13.0 if not moving else 8.0)) * dt, 0.0, 100.0)
	var bs := Basis(Vector3.UP, yaw)
	var wish := bs * Vector3(input.x, 0, input.y)
	var target := wish * speed
	if G.flow:
		target = G.flow.brake(global_position, target)
	var accel := 10.0 if is_on_floor() else 2.0
	if dodge_t <= 0.0:
		velocity.x = lerpf(velocity.x, target.x, minf(1.0, accel * dt))
		velocity.z = lerpf(velocity.z, target.z, minf(1.0, accel * dt))
	dodge_t = maxf(0.0, dodge_t - dt)
	dodge_cool = maxf(0.0, dodge_cool - dt)
	if is_on_floor():
		if Input.is_action_just_pressed("jump") and moving and input.y > -0.3 and stamina > 18.0 and dodge_cool <= 0.0 and Terrain.water_depth(global_position.x, global_position.z) < 0.3:
			dodge(bs * Vector3(input.x, 0, maxf(input.y, 0.0)))
		elif Input.is_action_just_pressed("jump") and stamina > 10.0 and not crouching:
			velocity.y = 4.6
			stamina -= 8.0
	else:
		velocity.y -= 14.0 * dt
	move_and_slide()
	# Rand der Karte
	var lim := G.HALF - 6.0
	global_position.x = clampf(global_position.x, -lim, lim)
	global_position.z = clampf(global_position.z, -lim, lim)
	# Sicherheitsnetz: nie unter das Gelände fallen
	var gh := Terrain.height_at(global_position.x, global_position.z)
	if global_position.y < gh - 1.0:
		global_position.y = gh + 0.2
		velocity.y = 0.0

	# Schritte + Kopfwippen
	var hs := Vector2(velocity.x, velocity.z).length()
	noise = hs / SPRINT
	if is_on_floor() and hs > 0.5:
		bob += dt * hs * 1.9
		step_acc += hs * dt
		var stride := 0.75 if crouching else (1.25 if sprint else 0.95)
		if step_acc > stride:
			step_acc = 0.0
			Sfx.footstep(surface(), global_position, crouching, sprint)
			if G.creature:
				G.creature.mimic_step()
	else:
		bob = lerpf(bob, round(bob / PI) * PI, minf(1.0, dt * 6.0))
	in_camp = Terrain.in_camp(global_position.x, global_position.z, G.CAMP_SAFE_R)
	in_cabin = G.camp != null and G.camp.cabin != null and G.camp.cabin.in_cabin(global_position)

func _process(dt: float) -> void:
	if not G.running:
		return
	# rechter Stick: umsehen (Kurve: feine Ausrichtung in der Mitte, schnell am Rand); je Bild, wie die Maus
	if not G.paused and not frozen and not G.over and G.overlay == "":
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if look != Vector2.ZERO:
			var lk: float = 2.6 * G.settings["sens"] * (0.35 if aim_k > 0.8 else 1.0) * dt
			look = look * look.length()
			yaw -= look.x * lk
			pitch = clampf(pitch - look.y * lk * 0.7 * (-1.0 if G.settings["invert_y"] else 1.0), -1.45, 1.45)
	# Erholung: im Bauwagen oder am brennenden Lagerfeuer langsam bis 60 (~20 Gesundheit pro Minute), nicht direkt nach Treffern
	if not G.paused and hp > 0.0 and hp < REGEN_MAX and G.clock - last_hurt > 20.0 and (in_cabin or (in_camp and G.camp and G.camp.fuel > 0.0)):
		hp = minf(REGEN_MAX, hp + dt * 0.35)
	# außer Atem: steigt schnell, klingt nach dem Rennen langsam ab (man schnauft noch eine Weile)
	var ex_t := clampf((45.0 - stamina) / 45.0, 0.0, 1.0)
	if winded:
		ex_t = maxf(ex_t, 0.8)
	exhaust = lerpf(exhaust, ex_t, minf(1.0, dt * (2.5 if ex_t > exhaust else 0.3)))
	eye = lerpf(eye, EYE_CROUCH if crouching else EYE, minf(1.0, dt * 8.0))
	shake = maxf(0.0, shake - dt * 1.6)
	flinch = flinch.lerp(Vector2.ZERO, minf(1.0, dt * 5.0))
	var hs := Vector2(velocity.x, velocity.z).length()
	var bob_amp := clampf(hs / 6.0, 0.0, 1.0) * 0.045
	head.position = Vector3(cos(bob * 0.5) * bob_amp * 0.6, eye + sin(bob) * bob_amp, 0)
	var sx := (randf() - 0.5) * shake * 0.05
	var sy := (randf() - 0.5) * shake * 0.05
	# Zielen: ruhig nur geduckt, ausgeruht und mit angehaltenem Atem [Shift]
	var sw_k := 0.0
	if aim_k > 0.5:
		sw_k = 0.0042 * (1.0 + exhaust * 3.0) * (0.55 if crouching else 1.0) * (1.0 + clampf((50.0 - hp) / 50.0, 0.0, 1.0)) + hs * 0.002
		if G.senses and G.senses.holding:
			sw_k *= 0.1
	sway = sway.lerp(Vector2(sin(G.clock * 1.3) + 0.5 * sin(G.clock * 2.9 + 1.0), sin(G.clock * 1.75 + 0.6) + 0.4 * sin(G.clock * 3.7)) * sw_k, minf(1.0, dt * 6.0))
	rotation = Vector3(0, yaw, 0)
	head.rotation = Vector3(pitch + flinch.y + sy + sway.y, flinch.x + sx + sway.x, flinch.x * 0.6)
	var ft: float = fov_target if fov_target > 0.0 else float(G.settings["fov"])
	cam.fov = lerpf(cam.fov, ft, minf(1.0, dt * 12.0))

	# Taschenlampe: Batterie, Flackern bei wenig Strom, Abdunkeln bei nahen Flächen
	if flash_on:
		battery = maxf(0.0, battery - dt * 0.12)
		if battery <= 0.0:
			flash_on = false
			G.note(G.L("Die Batterie ist leer.", "The battery is dead."))
	var e := 0.0
	if flash_on:
		e = float(G.look["lamp"])
		if battery < 5.0 and randf() < 0.2:
			e *= randf_range(0.1, 0.6)
		if flicker > 0.0:
			flicker -= dt
			e *= 0.05 if fmod(flicker, 0.18) < 0.09 else 0.6
		e *= _near_factor(dt)
	flash.light_energy = lerpf(flash.light_energy, e, minf(1.0, dt * 20.0))
	flash.visible = flash.light_energy > 0.01
	# Streulicht vom Lichtfleck: nah kräftig (Wand, Boden, Stamm), ab ~7 m nichts mehr
	var bk := clampf(1.0 - _hit_d / 7.0, 0.0, 1.0)
	bounce.light_energy = float(G.look["lamp_bounce"]) * bk * (flash.light_energy / float(G.look["lamp"]) / maxf(_nf, 0.05)) if flash.visible else 0.0
	bounce.visible = bounce.light_energy > 0.01
	bounce.global_position = _hit_p

## Abdunkeln, wenn die Lampe auf eine nahe Fläche zeigt (sonst brennt sie aus): der Fleck bleibt etwa gleich hell, egal wie
## nah man steht. Abstand 10× je Sekunde gemessen, der Übergang läuft weich (wie das Auge, das sich anpasst).
var _nf := 1.0
var _nf_t := 0.0
var _hit_d := NEAR_REF
var _hit_p := Vector3.ZERO
const NEAR_REF := 9.0 # ab hier volle Stärke
func _near_factor(dt: float) -> float:
	_nf_t -= dt
	if _nf_t <= 0.0:
		_nf_t = 0.1
		var from := cam.global_position
		var dir := -cam.global_transform.basis.z
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * NEAR_REF, 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		_hit_d = NEAR_REF
		_hit_p = from + dir * 3.0
		if hit:
			_hit_d = from.distance_to(hit["position"])
			_hit_p = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.5
	_nf = lerpf(_nf, clampf(pow(_hit_d / NEAR_REF, 0.95), 0.07, 1.0), minf(1.0, dt * 9.0))
	return _nf

func surface() -> String:
	var x := global_position.x
	var z := global_position.z
	if in_cabin:
		return "wood"
	if Terrain.water_depth(x, z) > 0.05:
		return "water"
	if Terrain.road_dist(x, z) < 2.8:
		return "gravel"
	if Terrain.forest_density(x, z) > 0.45:
		return "leaves"
	return "grass"

func look_dir() -> Vector3:
	return -cam.global_transform.basis.z

func eye_pos() -> Vector3:
	return cam.global_position
