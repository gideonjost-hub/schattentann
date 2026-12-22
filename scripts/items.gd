extends Node3D
## Inventar, Werkzeuge, platzierbare Objekte (Wildkamera, Falle, Köder, Lockruf), Leuchtfackeln, Interaktion [E].
## Port von items.js. Platzierte Objekte liegen als Dictionary in G.placed (type, pos, yaw, node, ...).

const Hands := preload("res://scripts/hands.gd")
const Fauna := preload("res://scripts/fauna.gd")
const Look := preload("res://scripts/look.gd")
const SLOTS := [
	["rifle", "Gewehr", "Rifle"], ["camera", "Kamera", "Camera"], ["trailcam", "Wildkamera", "Trail camera"],
	["trap", "Fangeisen", "Leg-hold trap"], ["bait", "Köder", "Bait"], ["flare", "Leuchtfackel", "Flare"],
	["binoculars", "Fernglas", "Binoculars"], ["knocker", "Klopfholz", "Knocking stick"], ["lure", "Lockruf", "Lure call"],
	["tins", "Blechdosen", "Tin cans"],
]
const MAX := {"trailcam": 3, "trap": 2, "bait": 3, "flare": 3, "reserve": 20, "tins": 2}

var sel := 0
var has_gear := true # Story: Ausrüstung erst aus der Kiste (Tag 1)
var last_sel := 1
var counts := {"trailcam": 3, "trap": 2, "bait": 3, "flare": 3, "meat": 0, "lure": 0, "plaster": 2, "tins": 2}
var pelts := 0
var mag := 5
var reserve := 20
var cool := 0.0
var reloading := 0.0
var aiming := false
var aim_k := 0.0
var scoped := false
var cam_num := 0
var creature_photos := 0
var last_creature_photo := -99.0
var swap := 0.0
var use_anim := 0.0
var recoil := 0.0
var flares: Array = [] # {node, light, vel, life, resting}
var photos: Array = [] # {tex, label, day, time}
var cam_shots: Array = []

var vm: Node3D # Ego-Modelle an der Kamera
var vm_fill: OmniLight3D # weiches Streulicht der Lampe auf Hände/Gewehr
var models := {}
var muzzle_light: OmniLight3D
const MAG_POS := Vector3(0, -0.05, -0.1)
const RELOAD_S := 2.0
var _mag_out := false # altes Magazin ist bei diesem Nachladen schon herausgefallen
var _told_waste := false
var dropped: Array = [] # herausgefallene Magazine {node, vel, spin, life, rest}
var lamp: Node3D # Taschenlampe mit Batterieanzeige
var lamp_hand: Node3D
var lamp_lens: StandardMaterial3D
var lamp_tail: StandardMaterial3D
var lamp_leds: Array = []
var _gauge_t := 0.0
var _flash_was := false
var _capturing := false
var _mats := {}

func _ready() -> void:
	G.items = self
	vm = Node3D.new()
	G.player.cam.add_child(vm)
	models = {
		"rifle": _rifle_model(), "camera": _camera_model(), "trailcam": _trailcam_model(), "trap": _trap_model(),
		"bait": _bait_hand_model(), "flare": _flare_model(), "binoculars": _binocular_model(), "knocker": _knocker_model(),
		"lure": _lure_model(), "tins": _tins_model(true),
	}
	var scales := {"rifle": 0.85, "trap": 0.5, "trailcam": 0.8,  "lure": 0.45}
	for id in models:
		var m: Node3D = models[id]
		m.scale = Vector3.ONE * scales.get(id, 1.0)
		vm.add_child(m)
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	models["trap"].rotation.x = 0.9
	_add_hands()
	lamp = _lamp_model()
	vm.add_child(lamp)
	for mi in vm.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = 2
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vm_fill = OmniLight3D.new()
	vm_fill.light_cull_mask = 2
	vm_fill.omni_range = 1.4
	vm_fill.light_color = Color(1.0, 0.92, 0.8)
	vm_fill.light_energy = 0.0
	G.player.cam.add_child(vm_fill)
	vm_fill.position = Vector3(0.05, 0.15, 0.25)
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.76, 0.48)
	muzzle_light.omni_range = 25.0
	muzzle_light.light_energy = 0.0
	G.player.cam.add_child(muzzle_light)
	muzzle_light.position = Vector3(0.2, -0.1, -1.0)
	_update_visibility()

func slot_id() -> String:
	return SLOTS[sel][0]

func slot_name(i := -1) -> String:
	var s: Array = SLOTS[sel if i < 0 else i]
	return G.L(s[1], s[2])

func count_label(id: String) -> String:
	if id == "rifle":
		return "%d/%d" % [mag, reserve]
	if id == "bait":
		return ("%dF+%d" % [counts["meat"], counts["bait"]]) if counts["meat"] > 0 else str(counts["bait"])
	if counts.has(id):
		return str(counts[id])
	return ""

func select(i: int) -> void:
	if i == sel or i < 0 or i >= SLOTS.size() or not has_gear:
		return
	last_sel = sel
	sel = i
	swap = 1.0
	aiming = false
	reloading = 0.0
	_update_visibility()
	Sfx.play2d("click", -10.0)

func _update_visibility() -> void:
	for id in models:
		models[id].visible = id == slot_id()

# ---------------- Blechdosen (Alarmschnur) ----------------
const TIN_W := 2.3 # halbe Breite

## Hand: ein Bund Dosen am Strick; Boden: zwei Pflöcke, Schnur mit fünf Dosen (Meta posts, swing)
func _tins_model(hand: bool) -> Node3D:
	var g := Node3D.new()
	var tin := _mat(Color(0.42, 0.4, 0.36))
	var rust := _mat(Color(0.36, 0.2, 0.11))
	var cord := _mat(Color(0.5, 0.44, 0.32))
	var swing: Array = []
	if hand:
		for i in 4:
			var c := _cyl(0.026, 0.026, 0.065, tin if i % 2 else rust, 10)
			g.add_child(c)
			c.position = Vector3(sin(i * 2.0) * 0.035, -0.09 - i * 0.032, cos(i * 1.7) * 0.03)
			c.rotation = Vector3(0.4 * sin(i * 3.0), 0, 0.5 * cos(i * 2.0))
		_bx(g, Vector3(0.006, 0.12, 0.006), cord, Vector3(0, -0.03, 0))
		return g
	var posts: Array = []
	for s in [-1.0, 1.0]:
		var p := Node3D.new()
		g.add_child(p)
		p.position.x = s * TIN_W
		var c := _cyl(0.018, 0.024, 0.75, _mat(Color(0.3, 0.22, 0.14)), 6)
		c.position.y = 0.3
		c.rotation.z = s * -0.12
		p.add_child(c)
		posts.append(p)
	for i in 5:
		var piv := Node3D.new()
		g.add_child(piv)
		_bx(piv, Vector3(0.006, 0.09, 0.006), cord, Vector3(0, -0.045, 0))
		var c := _cyl(0.034, 0.034, 0.09, rust if i in [1, 4] else tin, 10)
		c.position.y = -0.13
		piv.add_child(c)
		swing.append(piv)
	g.set_meta("posts", posts)
	g.set_meta("swing", swing)
	return g

## Schnur zwischen den (dem Hang angepassten) Pflöcken, leicht durchhängend, Dosen daran
func _hang_tins(g: Node3D) -> void:
	var posts: Array = g.get_meta("posts")
	var a: Vector3 = (posts[0] as Node3D).position + Vector3(0, 0.6, 0)
	var b: Vector3 = (posts[1] as Node3D).position + Vector3(0, 0.6, 0)
	var at := func(t: float) -> Vector3: return a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.1, 0)
	for i in 8:
		var p: Vector3 = at.call(i / 8.0)
		var q: Vector3 = at.call((i + 1) / 8.0)
		var s := _bx(g, Vector3(p.distance_to(q), 0.007, 0.007), _mat(Color(0.5, 0.44, 0.32)), (p + q) * 0.5)
		s.rotation.z = atan2(q.y - p.y, q.x - p.x)
	var sw: Array = g.get_meta("swing")
	for i in sw.size():
		(sw[i] as Node3D).position = at.call((i + 0.5) / sw.size())

## Wer die Schnur quert (Seitenwechsel zwischen den Pflöcken), bringt die Dosen zum Scheppern
func _update_tins(o: Dictionary, dt: float) -> void:
	o["quiet"] = maxf(0.0, o["quiet"] - dt)
	o["rattle"] = maxf(0.0, o["rattle"] - dt * 0.6)
	var r: float = o["rattle"]
	for i in o["swing"].size():
		(o["swing"][i] as Node3D).rotation = Vector3(sin(G.clock * 17.0 + i * 1.3) * 0.9, 0, sin(G.clock * 13.0 + i * 2.1) * 0.5) * r + Vector3(sin(G.clock * 1.4 + i) * 0.05, 0, 0)
	var who: Array = [["p", G.player.global_position]]
	if G.creature.alive:
		who.append(["c", G.creature.global_position])
	for a in G.wildlife.animals:
		if a.alive:
			who.append([a.get_instance_id(), a.position])
	var right := Vector2(cos(o["yaw"]), -sin(o["yaw"]))
	var fwd := Vector2(-sin(o["yaw"]), -cos(o["yaw"]))
	var sides: Dictionary = o["sides"]
	for w in who:
		var d := Vector2(w[1].x - o["pos"].x, w[1].z - o["pos"].z)
		if d.length_squared() > 60.0:
			sides.erase(w[0])
			continue
		var s := signf(d.dot(fwd))
		var was: float = sides.get(w[0], s)
		sides[w[0]] = s
		if s == was or s == 0.0 or absf(d.dot(right)) > TIN_W + 0.1 or w[1].y > o["pos"].y + 1.5:
			continue
		if w[0] is String and w[0] == "c" and G.habits:
			G.habits.learn("tins", 0.5)
			if randf() < [0.0, 0.4, 0.75][G.habits.level("tins")]: # steigt drüber: nur ein leises Klicken
				Sfx.tins(o["pos"], 0.12)
				o["rattle"] = 0.15
				continue
		_rattle(o, w[0] is String and w[0] == "p", w[0] is String and w[0] == "c")

func _rattle(o: Dictionary, own: bool, beast: bool) -> void:
	o["rattle"] = 1.0
	if o["quiet"] > 0.0:
		return
	o["quiet"] = 5.0
	Sfx.tins(o["pos"])
	if own: # selbst hineingelaufen: das hört man weit
		if G.night_factor() > 0.4:
			G.creature.hear_noise(o["pos"], 90.0)
		return
	G.stats["alarms"] = int(G.stats.get("alarms", 0)) + 1
	if beast and G.creature.phase <= 1 and G.creature.state in ["stalk", "roam", "investigate"] and randf() < 0.6:
		G.creature.set_state("leave") # erschrickt vor dem Lärm

func tins_near(p: Vector3, r: float) -> Dictionary:
	for o in G.placed:
		if o["type"] == "tins" and Vector2(o["pos"].x - p.x, o["pos"].z - p.z).length() < r:
			return o
	return {}

## Stein, mit dem das Biest eine Falle ausgelöst hat (creature._spring_trap)
func add_trap_stone(o: Dictionary) -> void:
	var m := SphereMesh.new()
	m.radius = 0.1
	m.height = 0.15
	m.radial_segments = 7
	m.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(Color(0.33, 0.32, 0.3))
	mi.position = Vector3(0.02, 0.09, 0)
	mi.rotation = Vector3(0.4, 1.0, 0.2)
	o["node"].add_child(mi)

# ---------------- Fotos (Tagebuch, Beweiswand im Bauwagen, Spielstand) ----------------
signal photos_changed

## beste Bilder für die Beweiswand: erst Bilder mit Beweiswert, dann die neuesten
func wall_photos(n: int) -> Array:
	var all: Array = (cam_shots + photos)
	var good := all.filter(func(p): return int(p.get("points", 0)) > 0)
	return (good + all.filter(func(p): return int(p.get("points", 0)) <= 0)).slice(0, n)

func _pack_photo(p: Dictionary) -> Dictionary:
	if not p.has("b64"): # klein und gepackt (~8 KB), einmal je Bild
		var img: Image = (p["tex"] as ImageTexture).get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(256, 144, Image.INTERPOLATE_BILINEAR)
		p["b64"] = Marshalls.raw_to_base64(img.save_webp_to_buffer(true, 0.7))
	return {"img": p["b64"], "label": p["label"], "points": p.get("points", 0), "cam": p.get("cam", false)}

func photos_to_save() -> Array:
	return wall_photos(12).map(_pack_photo)

func photos_from_save(a) -> void:
	if not (a is Array):
		return
	for e in a:
		var img := Image.new()
		if not (e is Dictionary) or img.load_webp_from_buffer(Marshalls.base64_to_raw(str(e.get("img", "")))) != OK:
			continue
		var p := {"tex": ImageTexture.create_from_image(img), "label": str(e.get("label", "")), "points": int(e.get("points", 0)), "cam": e.get("cam", false), "b64": e["img"]}
		(cam_shots if p["cam"] else photos).append(p)
	photos_changed.emit()

## Ausrüstungskiste im Camp
func restock() -> void:
	if G.progress and not (G.flow and G.flow.roadblock_on()) and G.progress.collect_delivery(): # sonst liegt sie an der Straßensperre
		return
	if G.crate_ready_day > G.day:
		G.note(G.L("Die Kiste ist leer. Morgen früh kommt Nachschub.", "The crate is empty. More supplies arrive tomorrow morning."))
		return
	G.crate_ready_day = G.day + 1
	if not has_gear:
		has_gear = true
		select(0)
	reserve = maxi(reserve, MAX["reserve"])
	G.player.battery = 100.0
	for k in ["trailcam", "trap", "tins"]:
		var n := 0
		for p in G.placed:
			if p["type"] == k and not p.get("broken", false):
				n += 1
		counts[k] = maxi(counts[k], MAX[k] - n)
	counts["bait"] = maxi(counts["bait"], MAX["bait"])
	counts["flare"] = mini(MAX["flare"], counts["flare"] + 1) # Fackeln sind knapp: eine pro Tag, mehr nur per Lieferung
	counts["plaster"] = maxi(counts["plaster"], 2)
	if G.camp:
		G.camp.cans = maxi(G.camp.cans, 1)
		G.camp.medkits = mini(2, G.camp.medkits + 1)
	G.note(G.L("Ausrüstung aufgefüllt: Munition, Batterien, Köder, 1 Fackel, Gips, 1 Benzinkanister, Verbandszeug (Verbandskasten im Bauwagen).", "Equipment restocked: ammo, batteries, bait, 1 flare, plaster, 1 fuel can, bandages (first-aid kit in the trailer)."))
	Sfx.play2d("click", -8.0)

## Ausruhen auf der Pritsche (nur tagsüber)
func rest() -> void:
	if G.flow and G.flow.story_game():
		if G.flow.can_sleep():
			if G.camp.cabin.door_open:
				G.hud.say(G.L("Erst mache ich die Tür zu.", "I'll shut the door first."))
			else:
				G.flow.sleep()
		elif G.flow.step == "wait":
			G.flow.rest_until_call()
		elif G.flow.step == "free":
			G.flow.sleep_free()
		elif G.flow.scripted() and G.day <= 1:
			G.hud.say(G.L("Jetzt nicht. Schlafen kann ich heute Nacht.", "Not now. I can sleep tonight."))
		else:
			G.hud.say(G.L("Schlafen? Nicht, solange da draußen dieses Ding herumläuft.", "Sleep? Not while that thing is out there."))
		return
	var t := fmod(G.time, 24.0)
	if not (t >= 6.0 and t < 18.5):
		G.note(G.L("Nachts schläft hier draußen niemand.", "Nobody sleeps out here at night."))
		return
	if G.creature.distance_to_player() < 70.0:
		G.note(G.L("Du kannst nicht ruhen... irgendetwas ist ganz in der Nähe.", "You can't rest... something is very close."))
		return
	G.hud.fade_out(func():
		G.time = floorf(G.time / 24.0) * 24.0 + 19.0
		G.player.hp = 100.0
		G.player.stamina = 100.0
		G.note(G.L("Du wachst auf. Die Sonne geht bald unter.", "You wake up. The sun will set soon.")))

# ---------------- Eingabe ----------------
func _can_act() -> bool:
	return G.running and not G.paused and G.overlay == "" and G.player.hp > 0.0 and not G.player.frozen

func _unhandled_input(e: InputEvent) -> void:
	if not _can_act():
		return
	for i in SLOTS.size():
		if e.is_action_pressed("slot_%d" % (i + 1)):
			select(i)
	if e.is_action_pressed("prev_item"):
		# Gamepad: LB/RB blättern; Tastatur: Q springt zur zuletzt benutzten Ausrüstung
		select((sel - 1 + SLOTS.size()) % SLOTS.size() if e is InputEventJoypadButton else last_sel)
	if e.is_action_pressed("next_item"):
		select((sel + 1) % SLOTS.size())
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select((sel + 1) % SLOTS.size())
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			select((sel - 1 + SLOTS.size()) % SLOTS.size())

func _process(dt: float) -> void:
	if not G.running:
		return
	var act := _can_act()
	cool = maxf(0.0, cool - dt)
	swap = maxf(0.0, swap - dt * 4.0)
	use_anim = maxf(0.0, use_anim - dt * 3.0)
	recoil = maxf(0.0, recoil - dt * 5.0)
	var id := slot_id()
	var gact := act and has_gear
	var rmb := gact and Input.is_action_pressed("aim")
	var lmb_hit := gact and Input.is_action_just_pressed("fire")
	var lmb_held := gact and Input.is_action_pressed("fire")
	var p = G.player
	p.fov_target = -1.0
	var bino := false
	aiming = false
	match id:
		"rifle":
			aiming = rmb and reloading <= 0.0
			if reloading > 0.0:
				reloading -= dt
				if reloading <= 0.0:
					var n := mini(5, reserve) # volles Magazin aus dem Vorrat
					mag = n
					reserve -= n
					Sfx.bolt()
			elif gact and Input.is_action_just_pressed("reload"):
				if mag < 5 and reserve > 0:
					_start_reload()
				elif G.hud:
					G.hud.peek("bar", 2.5) # Magazin voll oder nichts mehr da: Munition kurz zeigen
			elif lmb_hit and cool <= 0.0:
				if mag > 0:
					fire()
				elif reserve > 0:
					_start_reload()
				else:
					Sfx.dry_fire() # Leerklick (Regler „Leerklick“ im Ton-Mischpult)
					cool = 0.3
					G.note(G.L("Keine Munition mehr. Nachschub an der Kiste im Camp.", "Out of ammo. More at the crate in camp."), 4)
		"camera":
			if lmb_hit and cool <= 0.0:
				take_photo()
		"binoculars":
			if rmb or lmb_held or (G.main and G.main.args.has("glass")): # --glass: Testbild durchs Fernglas
				p.fov_target = 13.0
				bino = true
		"knocker":
			if lmb_hit and cool <= 0.0:
				cool = 7.0
				use_anim = 1.0
				Sfx.knock(p.global_position + Vector3.UP * 1.5, 3, 1.0)
				G.creature.hear_knock(p.global_position)
		"flare":
			if lmb_hit and cool <= 0.0 and counts["flare"] > 0:
				throw_flare()
		"trailcam", "trap", "bait", "lure", "tins":
			if lmb_hit and cool <= 0.0:
				place(id)
	# Zielfernrohr: Anlegen, ab 85 % Scope-Ansicht (FOV 12 = 6×)
	aim_k = clampf(aim_k + (dt * 4.0 if aiming else -dt * 7.0), 0.0, 1.0)
	scoped = aim_k > 0.85
	vm.visible = not scoped and has_gear
	p.aim_k = aim_k
	if aiming:
		p.fov_target = 12.0 if scoped else float(G.settings["fov"]) * 0.7
	if G.hud and G.hud.has_method("set_scope"):
		G.hud.set_scope((aim_k - 0.85) / 0.15 if scoped else 0.0, bino)
	muzzle_light.light_energy = maxf(0.0, muzzle_light.light_energy - dt * 60.0)
	_update_interact(act)
	_update_placed(dt)
	_update_dropped(dt)
	_update_flares(dt)
	_update_viewmodel(dt)

## Magazin wechseln: das alte fällt heraus – mit allen Patronen, die noch darin sind (frühes Nachladen verschwendet Munition)
func _start_reload() -> void:
	reloading = RELOAD_S
	_mag_out = false
	if mag > 0:
		G.stats["wasted"] = int(G.stats.get("wasted", 0)) + mag
		if not _told_waste and G.hud:
			_told_waste = true
			G.hud.say(G.L("Das Magazin war noch nicht leer. Die Patronen darin sind weg.", "That magazine wasn't empty. The rounds in it are gone."))
	mag = 0
	get_tree().create_timer(0.2).timeout.connect(Sfx.clack) # Magazin raus
	get_tree().create_timer(1.35).timeout.connect(Sfx.clack) # neues rein

# ---------------- Gewehr ----------------
func fire() -> void:
	mag -= 1
	cool = 1.15
	G.stats["shots"] += 1
	recoil = 1.0
	G.player.shake = maxf(G.player.shake, 0.35)
	muzzle_light.light_energy = 8.0
	var cam: Camera3D = G.player.cam
	Sfx.gunshot(cam.global_position)
	get_tree().create_timer(0.5).timeout.connect(Sfx.bolt)
	G.creature.hear_noise(G.player.global_position, 500.0, "shot")
	var bn := G.world.get_node_or_null("Birds")
	if bn:
		bn.scare(G.player.global_position, 220.0)
	if G.wildlife and G.wildlife.has_method("scare"):
		G.wildlife.scare(G.player.global_position, 120.0)
	var origin := cam.global_position
	var dir := -cam.global_transform.basis.z
	var spread := 0.0005 if scoped else (0.003 if aiming else 0.018)
	dir = (dir + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * spread).normalized()
	var spheres: Array = G.creature.hit_spheres().map(func(s): s["who"] = G.creature; return s)
	if G.wildlife and G.wildlife.has_method("hit_spheres"):
		spheres.append_array(G.wildlife.hit_spheres())
	var best = null
	var best_t := 400.0
	for s in spheres:
		var oc: Vector3 = origin - s["center"]
		var b := oc.dot(dir)
		var c: float = oc.length_squared() - s["r"] * s["r"]
		var disc: float = b * b - c
		if disc < 0.0:
			continue
		var t := -b - sqrt(disc)
		if t > 0.0 and t < best_t:
			best_t = t
			best = s
	if best != null:
		var hit := origin + dir * best_t
		if not G.creature.line_blocked(origin, hit):
			var mult := 1.7 if G.progress and G.progress.big_caliber else 1.0
			best["who"].take_damage(best["dmg"] * mult, best["part"], hit)

# ---------------- Kamera ----------------
func take_photo() -> void:
	cool = 1.4
	muzzle_light.light_color = Color(0.9, 0.94, 1.0)
	muzzle_light.omni_range = 40.0
	muzzle_light.light_energy = 14.0
	get_tree().create_timer(0.08).timeout.connect(func(): muzzle_light.light_color = Color(1.0, 0.76, 0.48); muzzle_light.omni_range = 25.0)
	Sfx.shutter()
	if G.hud.has_method("flash"):
		G.hud.flash()
	G.stats["photos"] += 1
	var cam: Camera3D = G.player.cam
	var origin := cam.global_position
	var dir := -cam.global_transform.basis.z
	var results: Array = []
	var cr = G.creature
	if cr.alive or true:
		var info: Dictionary = cr.visibility_from(origin, dir, 24.0, true)
		if info.get("visible", false) and info["dist"] < 70.0:
			cr.on_photographed(info["dist"])
			if G.clock - last_creature_photo > 25.0 and creature_photos < 3 and cr.alive:
				last_creature_photo = G.clock
				creature_photos += 1
				var dm := int(round(info["dist"]))
				results.append({"text": G.L("Foto: Das Biest (%d m)" % dm, "Photo: the Beast (%d m)" % dm), "points": 6})
				G.stats["sightings"] += 1
			else:
				results.append({"text": G.L("Noch ein Foto vom Biest", "Another photo of the Beast"), "points": 0})
	if G.clues:
		results.append_array(G.clues.photo_check(origin, dir))
	var label := " · ".join(results.map(func(r): return r["text"])) if results.size() > 0 else G.L("Nichts Besonderes", "Nothing special")
	var gained := 0
	for r in results:
		if r["points"] > 0:
			G.add_evidence(r["text"], r["points"])
			gained += r["points"]
	_capture_screen(label, gained)
	if gained == 0:
		G.note(label if results.size() > 0 else G.L("Foto gespeichert. Nichts Ungewöhnliches darauf.", "Photo saved. Nothing unusual on it."))

func _capture_screen(label: String, points := 0) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(384, 216, Image.INTERPOLATE_BILINEAR)
	photos.push_front({"tex": ImageTexture.create_from_image(img), "label": label, "points": points})
	if photos.size() > 24:
		photos.pop_back()
	photos_changed.emit()

# ---------------- Platzieren ----------------
func place_point(dist := 2.2) -> Vector3:
	var p = G.player
	var x: float = p.global_position.x - sin(p.yaw) * dist
	var z: float = p.global_position.z - cos(p.yaw) * dist
	return Vector3(x, Terrain.height_at(x, z), z)

func place(type: String) -> void:
	var use_meat: bool = type == "bait" and counts["meat"] > 0
	if (counts["meat"] if use_meat else counts[type]) <= 0:
		if type == "lure":
			G.note(G.L("Noch kein Lockruf. George schickt einen ab 12 gemeldeten Beweispunkten (Funkgerät im Bauwagen).", "No lure call yet. George sends one from 12 reported evidence points (radio in the trailer)."))
		else:
			G.note(G.L("Keine %s mehr. Hol Nachschub im Camp." % slot_name(), "No %s left. Get more at camp." % slot_name().to_lower()))
		cool = 0.5
		return
	var pos := place_point(1.4 if type == "trailcam" else 2.0)
	if type == "trailcam":
		cam_num += 1
	var o := spawn_placed(type, pos, G.player.yaw, {"strong": use_meat, "num": cam_num})
	if use_meat:
		counts["meat"] -= 1
	else:
		counts[type] -= 1
	cool = 0.6
	use_anim = 1.0
	Sfx.place_snd()
	var heavy: bool = G.progress != null and G.progress.heavy_trap
	var msg := ""
	match type:
		"trailcam": msg = G.L("Wildkamera %d aufgestellt." % o["num"], "Trail camera %d set up." % o["num"])
		"trap": msg = G.L("Schweres Fangeisen gespannt.", "Heavy leg-hold trap set.") if heavy else G.L("Fangeisen gespannt.", "Leg-hold trap set.")
		"bait":
			msg = G.L("Frisches Fleisch ausgelegt. Der Geruch lockt es schon in der Dämmerung – und von weit her.", "Fresh meat put out. The smell draws it in already at dusk – and from far away.") if use_meat else G.L("Dosenköder ausgelegt. Nachts lockt der Geruch.", "Canned bait put out. At night the smell draws it in.")
			if G.player.in_camp:
				msg += G.L(" Aber so nah am Feuer traut es sich nicht heran.", " But this close to the fire it won't dare come near.")
		"tins": msg = G.L("Schnur mit Blechdosen gespannt. Wer hindurchläuft, den hört man.", "String of tin cans set up. Anything that walks through it can be heard.")
		"lure": msg = G.L("Lockruf aufgestellt. Nachts ruft er alle paar Minuten in den Wald.", "Lure call set up. At night it calls into the forest every few minutes.")
	G.note(msg)
	if G.progress:
		G.progress.on_place(type, o)

## Platziertes Objekt erzeugen (auch beim Laden eines Spielstands)
func spawn_placed(type: String, pos: Vector3, yaw: float, o := {}) -> Dictionary:
	var root := Node3D.new()
	var obj := {"type": type, "pos": pos, "yaw": yaw, "node": root}
	match type:
		"trailcam":
			var post := _cyl(0.04, 0.05, 1.0, _mat(Color(0.29, 0.22, 0.15)))
			post.position.y = 0.5
			root.add_child(post)
			var cam := _trailcam_model()
			cam.position.y = 1.05
			root.add_child(cam)
			obj.merge({"num": o.get("num", 0), "cool": 0.0, "scan": 0.0, "led": cam.get_meta("led"), "night_hit": -1, "broken": false, "cam": cam})
		"trap":
			var t := _trap_model()
			t.position.y = 0.02
			root.add_child(t)
			obj.merge({"armed": true, "jaws": t.get_meta("jaws")})
		"lure":
			var l := _lure_model()
			root.add_child(l)
			obj.merge({"call_t": 4.0, "led": l.get_meta("led")})
		"tins":
			var tn := _tins_model(false)
			root.add_child(tn)
			for s in [-1.0, 1.0]: # Pflöcke dem Hang anpassen
				var e := Vector2(pos.x + cos(yaw) * TIN_W * s, pos.z - sin(yaw) * TIN_W * s)
				(tn.get_meta("posts")[0 if s < 0.0 else 1] as Node3D).position.y = Terrain.height_at(e.x, e.y) - pos.y
			_hang_tins(tn)
			obj.merge({"rattle": 0.0, "quiet": 0.0, "sides": {}, "swing": tn.get_meta("swing")})
		_:
			var b := _bait_model(o.get("strong", false))
			root.add_child(b)
			obj.merge({"eaten": false, "placed_at": o.get("placed_at", G.clock), "strong": o.get("strong", false)})
	add_child(root)
	root.global_position = pos
	root.rotation.y = yaw
	G.placed.append(obj)
	if o.get("broken", false) and type == "trailcam":
		_break_cam(obj)
	if o.get("armed", true) == false and type == "trap":
		_close_jaws(obj)
	if o.get("eaten", false) and type == "bait":
		obj["eaten"] = true
		root.visible = false
	return obj

func _break_cam(obj: Dictionary) -> void:
	obj["broken"] = true
	var c: Node3D = obj["cam"]
	c.rotation.z = 1.3
	c.position.y = 0.1

func pick_up(obj: Dictionary) -> void:
	obj["node"].queue_free()
	G.placed.erase(obj)
	if obj["type"] == "trailcam" and obj.get("broken", false):
		G.note(G.L("Die Wildkamera ist zerstört.", "The trail camera is destroyed."))
		return
	if obj["type"] == "bait" and obj.get("eaten", false):
		return
	if obj["type"] == "bait" and obj.get("strong", false):
		counts["meat"] += 1
	else:
		counts[obj["type"]] += 1
	Sfx.play2d("click", -8.0)
	for i in SLOTS.size():
		if SLOTS[i][0] == obj["type"]:
			G.note(G.L("%s eingesammelt." % slot_name(i), "%s collected." % slot_name(i)))

func _update_placed(dt: float) -> void:
	for o in G.placed.duplicate():
		match o["type"]:
			"trailcam":
				if o["broken"]:
					o["led"].visible = false
					continue
				o["led"].visible = sin(G.clock * 3.0 + o["num"]) > 0.85
				o["cool"] -= dt
				o["scan"] -= dt
				if o["cool"] > 0.0 or o["scan"] > 0.0 or _capturing:
					continue
				o["scan"] = 0.3
				var lens: Vector3 = o["pos"] + Vector3.UP * 1.05
				var fwd := Vector2(-sin(o["yaw"]), -cos(o["yaw"]))
				var targets: Array = []
				if G.creature.alive:
					targets.append({"p": G.creature.global_position, "h": 1.9, "who": "creature"})
				if G.wildlife and G.wildlife.has_method("cam_targets"):
					targets.append_array(G.wildlife.cam_targets())
				for t in targets:
					var d2 := Vector2(t["p"].x - o["pos"].x, t["p"].z - o["pos"].z)
					var d := d2.length()
					if d > 22.0 or d < 1.0 or d2.dot(fwd) / d < 0.82:
						continue
					if G.creature.line_blocked(lens, t["p"] + Vector3.UP * t["h"]):
						continue
					_trail_capture(o, t)
					break
			"lure":
				var active := G.night_factor() > 0.35
				o["led"].visible = active and sin(G.clock * 4.0) > 0.0
				if not active:
					continue
				o["call_t"] -= dt
				if o["call_t"] <= 0.0:
					o["call_t"] = randf_range(45.0, 80.0)
					var p: Vector3 = o["pos"] + Vector3.UP * 0.9
					Sfx.knock(p, 3, 0.9)
					get_tree().create_timer(2.2).timeout.connect(func(): Sfx.howl(p, 0.72))
					G.creature.hear_noise(o["pos"], 650.0, "lure")
			"tins": _update_tins(o, dt)
			"trap":
				if o["armed"]:
					var pp: Vector3 = G.player.global_position
					if Vector2(pp.x - o["pos"].x, pp.z - o["pos"].z).length() < 0.45:
						snap_trap(o)
						G.player.damage(25.0)
						G.note(G.L("Au! Du bist in deine eigene Falle getreten.", "Ouch! You stepped into your own trap."))

func snap_trap(o: Dictionary) -> void:
	o["armed"] = false
	_close_jaws(o)
	Sfx.trap_snap(o["pos"])

func _close_jaws(o: Dictionary) -> void:
	o["armed"] = false
	var j: Array = o["jaws"]
	j[0].rotation = Vector3(-1.45, 0, 0) # Bügel stehen hoch und greifen ineinander
	j[1].rotation = Vector3(-1.45, PI, 0)

## Bild aus Sicht einer Wildkamera (nachts IR = grünlich-grau, mit Infrarot-Strahler)
func render_cam(o: Dictionary, fov := 62.0) -> ImageTexture:
	var vp := SubViewport.new()
	vp.size = Vector2i(240, 135) # grob wie das Spielbild (Retro), danach Palette + Raster (Look.retro_image)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var c := Camera3D.new()
	c.fov = fov
	c.far = 260.0
	c.near = 0.25 # sonst sieht sie ihr eigenes Gehäuse von innen, vom Infrarot weiß überstrahlt
	vp.add_child(c)
	add_child(vp)
	var lens: Vector3 = o["pos"] + Vector3.UP * 1.05
	c.global_position = lens
	c.look_at(lens + Vector3(-sin(o["yaw"]) * 10.0, -0.3, -cos(o["yaw"]) * 10.0))
	var night := G.night_factor() > 0.5
	var ir: OmniLight3D = null
	if G.night_factor() > 0.3:
		ir = OmniLight3D.new()
		ir.omni_range = 45.0
		ir.omni_attenuation = 0.55 # reicht weiter in die Tiefe
		ir.light_volumetric_fog_energy = 0.0 # sonst leuchtet der Nebel direkt vor der Linse
		ir.light_energy = 6.0 * smoothstep(0.3, 0.8, G.night_factor())
		add_child(ir)
		ir.global_position = lens
	vm.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if ir:
		ir.queue_free()
	vm.visible = not scoped
	img.convert(Image.FORMAT_RGB8)
	for y in img.get_height():
		for x in img.get_width():
			var col := img.get_pixel(x, y)
			var l := col.r * 0.3 + col.g * 0.59 + col.b * 0.11
			if night:
				l = clampf(l * 1.6 + randf_range(-0.04, 0.04), 0.0, 1.0)
				img.set_pixel(x, y, Color(l * 0.85, l, l * 0.82))
			else:
				img.set_pixel(x, y, Color(lerpf(l, col.r, 0.7), lerpf(l, col.g, 0.7), lerpf(l, col.b, 0.7)))
	return ImageTexture.create_from_image(Look.retro_image(img, night))

func _trail_capture(o: Dictionary, target: Dictionary) -> void:
	o["cool"] = 18.0
	_capturing = true
	var tex: ImageTexture = await render_cam(o)
	_capturing = false
	var lbl := G.L("Wildkamera %d – Tag %d, %s" % [o["num"], G.day, G.fmt_time(G.time)], "Trail camera %d – day %d, %s" % [o["num"], G.day, G.fmt_time(G.time)])
	cam_shots.push_front({"tex": tex, "label": lbl, "cam": true, "points": 4 if target["who"] == "creature" else 0})
	if cam_shots.size() > 20:
		cam_shots.pop_back()
	photos_changed.emit()
	if G.hud.has_method("show_cam_shot"):
		G.hud.show_cam_shot(tex, G.L("WILDKAMERA %d · %s", "TRAIL CAM %d · %s") % [o["num"], G.fmt_time(G.time)])
	G.note(G.L("Wildkamera %d hat etwas fotografiert. Alle Aufnahmen: Tagebuch [Tab]." % o["num"], "Trail camera %d took a picture. All pictures: journal [Tab]." % o["num"]))
	Sfx.beep()
	if target["who"] == "creature":
		if G.progress:
			G.progress.on_cam_creature()
		if o["night_hit"] != G.nights:
			o["night_hit"] = G.nights
			G.add_evidence(G.L("Wildkamera %d: große, aufrechte Gestalt" % o["num"], "Trail camera %d: large, upright figure" % o["num"]), 4)

# ---------------- Leuchtfackeln ----------------
func throw_flare() -> void:
	counts["flare"] -= 1
	cool = 1.0
	use_anim = 1.0
	var cam: Camera3D = G.player.cam
	var dir := -cam.global_transform.basis.z
	var n := _flare_model()
	n.scale = Vector3.ONE * 1.6
	add_child(n)
	n.global_position = cam.global_position + dir * 0.6
	var glow := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	glow.mesh = sm
	var gm := StandardMaterial3D.new()
	gm.emission_enabled = true
	gm.emission = Color(1.0, 0.25, 0.15)
	gm.emission_energy_multiplier = 30.0
	gm.albedo_color = Color(1, 0.3, 0.2)
	glow.material_override = gm
	n.add_child(glow)
	glow.position.z = -0.14
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.23, 0.13)
	l.omni_range = 34.0
	l.omni_attenuation = 1.5
	add_child(l)
	if flares.size() >= 3:
		_extinguish(flares[0])
	flares.append({"node": n, "light": l, "vel": dir * 15.0 + Vector3(0, 3.5, 0), "life": 60.0, "resting": false})
	Sfx.flare(n.global_position)
	G.note(G.L("Leuchtfackel geworfen. Licht hält es auf Abstand.", "Flare thrown. Light keeps it at a distance."))

func _extinguish(f: Dictionary) -> void:
	f["node"].queue_free()
	f["light"].queue_free()
	flares.erase(f)

func _update_flares(dt: float) -> void:
	for f in flares.duplicate():
		f["life"] -= dt
		if f["life"] <= 0.0:
			_extinguish(f)
			continue
		var n: Node3D = f["node"]
		if not f["resting"]:
			f["vel"].y -= 15.0 * dt
			n.global_position += f["vel"] * dt
			n.rotation.x += dt * 8.0
			var g := Terrain.height_at(n.global_position.x, n.global_position.z) + 0.05
			if n.global_position.y < g:
				n.global_position.y = g
				f["vel"] *= 0.35
				f["vel"].y = absf(f["vel"].y) * 0.25
				if f["vel"].length() < 0.6:
					f["resting"] = true
					n.rotation = Vector3(0, randf() * TAU, 0)
		var fl := randf_range(0.75, 1.0)
		var fade := minf(1.0, f["life"] / 6.0)
		f["light"].global_position = n.global_position + Vector3.UP * 0.5
		f["light"].light_energy = 3.0 * fl * fade

func near_flare(pos: Vector3, r: float) -> bool:
	for f in flares:
		var p: Vector3 = f["node"].global_position
		if Vector2(p.x - pos.x, p.z - pos.z).length() < r:
			return true
	return false

# ---------------- Interaktion [E] ----------------
func _update_interact(act: bool) -> void:
	var cam: Camera3D = G.player.cam
	var cp := cam.global_position
	var dir := -cam.global_transform.basis.z
	var best = null
	var best_score := 1e9
	var cands: Array = []
	# Beschriftung erst für Punkte in Reichweite (label darf ein Callable sein) – sonst jedes Bild alle Texte der Welt
	for it in G.world.interactables:
		if (it["pos"] - cp).length_squared() < 36.0:
			cands.append({"pos": it["pos"], "label": it["label"], "use": it["use"], "r": it.get("r", 3.0)})
	for o in G.placed:
		if (o["pos"] - cp).length_squared() > 36.0:
			continue
		var lbl := ""
		match o["type"]:
			"trailcam": lbl = G.L("Zerstörte Wildkamera entfernen", "Remove destroyed trail camera") if o["broken"] else G.L("Wildkamera %d abbauen" % o["num"], "Take down trail camera %d" % o["num"])
			"trap": lbl = G.L("Falle aufheben", "Pick up trap") if o["armed"] else (G.L("Leere Falle aufheben – ein Stein klemmt darin", "Pick up empty trap – a stone is stuck in it") if o.get("sprung", false) else G.L("Zugeschnappte Falle aufheben", "Pick up sprung trap"))
			"bait": lbl = G.L("Reste", "Leftovers") if o["eaten"] else (G.L("Fleisch aufheben", "Pick up meat") if o["strong"] else G.L("Köder aufheben", "Pick up bait"))
			"lure": lbl = G.L("Lockruf abbauen", "Take down lure call")
			"tins": lbl = G.L("Dosenschnur abnehmen", "Take down the can string")
		cands.append({"pos": o["pos"] + Vector3.UP * (1.0 if o["type"] == "trailcam" else 0.1), "label": lbl, "use": pick_up.bind(o), "r": 2.6})
	for sys in [G.clues, G.camp, G.wildlife, G.hunt, G.story, G.events, G.flow, G.places]:
		if sys != null and sys.has_method("interactables"):
			for c in sys.interactables():
				cands.append({"pos": c["pos"], "label": c["label"], "use": c["use"], "r": c.get("r", 3.2)})
	for c in cands:
		var d3: Vector3 = c["pos"] - cp
		var d := d3.length()
		if d > c["r"]:
			continue
		var dot := d3.dot(dir) / maxf(d, 0.001)
		if dot < 0.8 and d > 1.3:
			continue
		var score := d * (1.0 + (1.0 - dot) * 5.0) # was in Blickrichtung liegt, gewinnt vor dem etwas Näheren
		if score >= best_score:
			continue
		if c["label"] is Callable:
			c["label"] = c["label"].call()
		if c["label"] == "" or c["label"] == null:
			continue
		if score < best_score:
			best_score = score
			best = c
	G.hud.set_prompt(("[E] " + best["label"]) if best != null and act else "")
	if best != null and act and Input.is_action_just_pressed("use") and G.hud.closed_frame != Engine.get_process_frames():
		best["use"].call()

# ---------------- Ego-Modell ----------------
func _update_viewmodel(dt: float) -> void:
	var id := slot_id()
	var m: Node3D = models[id]
	var p = G.player
	var hs := Vector2(p.velocity.x, p.velocity.z).length()
	var bob := sin(p.bob * 2.0) * 0.012 * minf(1.0, hs / 3.0)
	var bob_x := cos(p.bob) * 0.01 * minf(1.0, hs / 3.0)
	var base := {
		"rifle": Vector3(0.21, -0.25, -0.5), "camera": Vector3(0.13, -0.2, -0.42), "trailcam": Vector3(0.17, -0.2, -0.42),
		"trap": Vector3(0.2, -0.26, -0.45), "bait": Vector3(0.2, -0.22, -0.4), "flare": Vector3(0.17, -0.19, -0.38),
		"binoculars": Vector3(0.0, -0.17, -0.3), "knocker": Vector3(0.2, -0.2, -0.5), "lure": Vector3(0.18, -0.5, -0.45), "tins": Vector3(0.16, -0.12, -0.5),
	}
	var t: Vector3 = base[id]
	if id == "rifle" and aiming:
		t = Vector3(0, -0.07, -0.25)
	if id == "binoculars" and p.fov_target > 0.0 and p.fov_target < 20.0:
		t = Vector3(0, -0.05, -0.12)
	if id == "rifle" and reloading > 0.0:
		t += Vector3(-0.08, -0.02, 0.04)
	t.y -= swap * 0.3
	t += Vector3(bob_x, bob, recoil * 0.06)
	m.position = m.position.lerp(t, minf(1.0, dt * 14.0))
	if id == "rifle":
		var rl := 1.0 if reloading > 0.0 else 0.0
		m.rotation = m.rotation.lerp(Vector3(recoil * 0.12 + rl * 0.15, rl * 0.25, rl * 0.7), minf(1.0, dt * 10.0))
		# Magazinwechsel: altes rutscht heraus und fällt (_drop_mag), neues kommt von unten
		var mg: Node3D = m.get_meta("mag")
		if reloading > 0.0:
			var ph := RELOAD_S - reloading
			var y := -0.3
			if ph < 0.3:
				y = -ph / 0.3 * 0.08
			elif ph >= 1.1:
				y = -0.08 * (1.0 - clampf((ph - 1.1) / 0.3, 0.0, 1.0))
			mg.position = MAG_POS + Vector3(0, y, 0)
			mg.visible = ph < 0.3 or ph >= 1.1
			if ph >= 0.3 and not _mag_out:
				_mag_out = true
				_drop_mag()
		else:
			mg.position = MAG_POS
			mg.visible = true
	elif id == "knocker":
		m.rotation.x = -0.4 - use_anim * 1.2
	elif id == "bait":
		var has_meat: bool = counts["meat"] > 0
		(m.get_meta("can") as Node3D).visible = not has_meat
		(m.get_meta("meat") as Node3D).visible = has_meat
	elif id == "flare":
		m.rotation.x = 1.1 - use_anim * 1.5
	_update_arms()
	vm_fill.light_energy = lerpf(vm_fill.light_energy, 0.45 if G.player.flash_on else 0.0, minf(1.0, dt * 10.0))
	_update_lamp(dt)


# ---------------- Hände ----------------
## Griffhaltung je Gegenstand: [rechts, links], jeweils [Position, Drehung, Krümmung, Daumen] im Modellraum (null = frei)
const HAND_POSES := {
	"rifle": [[Vector3(0.045, -0.035, 0.07), Vector3(-0.6, 0, 0), 1.25, 0.6], [Vector3(-0.045, -0.06, -0.34), Vector3(0, -1.2, PI / 2), 0.9, 0.5]],
	"camera": [[Vector3(0.088, -0.01, 0.07), Vector3(0, 0.15, 0), 1.0, 0.3], [Vector3(-0.088, -0.01, 0.07), Vector3(0, -0.15, 0), 1.0, 0.3]],
	"trailcam": [[Vector3(0.095, -0.05, 0.1), Vector3(0, 0.1, 0), 1.0, 0.3], [Vector3(-0.095, -0.05, 0.1), Vector3(0, -0.1, 0), 1.0, 0.3]],
	"binoculars": [[Vector3(0.08, -0.005, 0.1), Vector3.ZERO, 1.1, 0.4], [Vector3(-0.08, -0.005, 0.1), Vector3.ZERO, 1.1, 0.4]],
	"flare": [[Vector3(0.035, 0.045, 0.03), Vector3(-PI / 2, 0, 0), 1.5, 0.8], null],
	"knocker": [[Vector3(0.04, 0.045, 0.2), Vector3(-PI / 2, 0, 0), 1.5, 0.8], null],
	"bait": [[Vector3(0.03, -0.045, 0.12), Vector3(0, 0, -PI / 2), 0.4, 0.2], null],
	"trap": [[Vector3(0.26, 0.02, 0.1), Vector3.ZERO, 1.3, 0.6], null],
	"lure": [[Vector3(0.067, 0.45, 0.1), Vector3.ZERO, 1.5, 0.8], null],
	"tins": [[Vector3(0.035, -0.02, 0.1), Vector3(-0.2, 0, 0), 1.4, 0.7], null],
}
var _hands := {} # id -> [rechts, links]
var _arms: Array[Node3D] = []

func _add_hands() -> void:
	for id in HAND_POSES:
		var m: Node3D = models[id]
		var pair := [null, null]
		for i in 2:
			var pose = HAND_POSES[id][i]
			if pose == null:
				continue
			var h := Hands.make(1.0 if i == 0 else -1.0, pose[2], pose[3])
			h.position = pose[0]
			h.rotation = pose[1]
			h.scale = Vector3.ONE / m.scale.x
			m.add_child(h)
			pair[i] = h
		_hands[id] = pair
	for i in 2:
		var a := Hands.make_arm()
		vm.add_child(a)
		_arms.append(a)

## Unterarme vom Handgelenk schräg nach hinten unten zum (unsichtbaren) Ellbogen ausrichten
func _update_arms() -> void:
	var pair: Array = _hands.get(slot_id(), [null, null])
	if pair[1] == null and lamp and lamp.visible and lamp_hand.visible: # linke Hand hält die Lampe
		pair = [pair[0], lamp_hand]
	for i in 2:
		var h: Node3D = pair[i]
		var a := _arms[i]
		a.visible = h != null
		if h == null:
			continue
		var w := vm.to_local(h.global_position)
		var y := (Vector3(0.12, -0.24, 0.32) if i == 0 else Vector3(-0.3, -0.26, 0.22)).normalized() # links: Ellbogen nach außen
		var x := y.cross(Vector3.BACK).normalized()
		a.transform = Transform3D(Basis(x, y, x.cross(y)), w)
# ---------------- Modelle ----------------
func _mat(c: Color, emit := 0.0) -> StandardMaterial3D:
	var key := "%s_%f" % [c.to_html(), emit]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	_mats[key] = m
	return m

func _bx(parent: Node3D, size: Vector3, m: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi

func _cyl(r1: float, r2: float, h: float, m: Material, seg := 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r2
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	return mi

## Zylinder entlang -z
func _tube(parent: Node3D, r1: float, r2: float, h: float, m: Material, pos: Vector3, seg := 10) -> MeshInstance3D:
	var c := _cyl(r1, r2, h, m, seg)
	c.rotation.x = PI * 0.5
	c.position = pos
	parent.add_child(c)
	return c

func _rifle_model() -> Node3D:
	# Repetierbüchse: geformter Holzschaft (Loft) mit Pistolengriff und Schaftbacke, runde Systemhülse,
	# Kammerstängel mit Kugel, Abzugsbügel, Laufmündung, Zielfernrohr mit Türmen, Riemenbügel, Gummikappe
	var g := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.vertex_color_use_as_albedo = true
	wood.vertex_color_is_srgb = true
	wood.roughness = 0.72
	wood.metallic_specular = 0.22
	wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.11, 0.115, 0.12)
	metal.metallic = 0.75
	metal.roughness = 0.38
	var blued := StandardMaterial3D.new()
	blued.albedo_color = Color(0.07, 0.075, 0.085)
	blued.metallic = 0.85
	blued.roughness = 0.28
	var rubber := _mat(Color(0.05, 0.05, 0.05))
	var W1 := Color(0.34, 0.21, 0.11)
	var W2 := Color(0.23, 0.135, 0.065)
	var Wd := Color(0.17, 0.1, 0.05)
	# Schaft: Kolben hinten (+z) bis Vorderschaft (−z); rx = Breite, ry = Höhe
	var sp := [Vector3(0, -0.035, 0.3), Vector3(0, -0.03, 0.24), Vector3(0, -0.02, 0.16), Vector3(0, -0.008, 0.09), Vector3(0, -0.012, 0.04),
		Vector3(0, -0.018, -0.04), Vector3(0, -0.022, -0.16), Vector3(0, -0.024, -0.3), Vector3(0, -0.02, -0.44), Vector3(0, -0.014, -0.5)]
	var srx := [0.023, 0.025, 0.023, 0.019, 0.02, 0.026, 0.026, 0.025, 0.022, 0.016]
	var sry := [0.062, 0.056, 0.044, 0.03, 0.03, 0.032, 0.03, 0.027, 0.022, 0.014]
	var stop := []
	var sbot := []
	for i in sp.size():
		stop.append(W1)
		sbot.append(W2 if i != 4 else Wd)
	_vmi(g, Fauna.loft(sp, srx, sry, stop, sbot, 12, 5), wood)
	# Pistolengriff (schräg nach unten-hinten) und Schaftbacke
	_vmi(g, Fauna.loft([Vector3(0, -0.02, 0.03), Vector3(0, -0.06, 0.05), Vector3(0, -0.095, 0.075)], [0.019, 0.018, 0.017], [0.024, 0.022, 0.02], [W2, W2, Wd], [W2, Wd, Wd], 10, 6), wood)
	_vmi(g, Fauna.loft([Vector3(0, 0.012, 0.22), Vector3(0, 0.02, 0.17), Vector3(0, 0.012, 0.12)], [0.019, 0.02, 0.016], [0.012, 0.016, 0.008], [W1, W1, W1], [W1, W1, W1], 10, 7), wood)
	_bx(g, Vector3(0.048, 0.12, 0.018), rubber, Vector3(0, -0.035, 0.31))
	# Systemhülse, Wechselmagazin (fällt beim Nachladen heraus, Meta "mag"), Abzug
	_tube(g, 0.019, 0.019, 0.3, metal, Vector3(0, 0.018, -0.17), 14)
	_tube(g, 0.016, 0.019, 0.03, metal, Vector3(0, 0.018, -0.005), 14)
	var magn := Node3D.new()
	magn.position = MAG_POS
	g.add_child(magn)
	_bx(magn, Vector3(0.03, 0.034, 0.07), _mat(Color(0.07, 0.07, 0.075)), Vector3(0, 0.003, 0))
	_bx(magn, Vector3(0.034, 0.008, 0.075), metal, Vector3(0, -0.016, 0))
	g.set_meta("mag", magn)
	var guard := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.019
	tm.outer_radius = 0.024
	tm.rings = 16
	tm.ring_segments = 6
	guard.mesh = tm
	guard.material_override = metal
	guard.rotation = Vector3(0, 0, PI * 0.5)
	guard.scale = Vector3(1, 0.55, 1.25)
	guard.position = Vector3(0, -0.045, -0.02)
	g.add_child(guard)
	var trig := _bx(g, Vector3(0.006, 0.026, 0.007), metal, Vector3(0, -0.045, -0.025))
	trig.rotation.x = -0.25
	# Kammerstängel mit Kugel (rechts)
	var bolt := _bx(g, Vector3(0.045, 0.009, 0.009), blued, Vector3(0.035, 0.022, -0.04))
	bolt.rotation.z = -0.35
	var knob := MeshInstance3D.new()
	var ks := SphereMesh.new()
	ks.radius = 0.011
	ks.height = 0.022
	knob.mesh = ks
	knob.material_override = blued
	knob.position = Vector3(0.025, 0, 0)
	bolt.add_child(knob)
	g.set_meta("bolt", bolt)
	# Lauf mit Mündung
	_tube(g, 0.0095, 0.0125, 0.6, blued, Vector3(0, 0.022, -0.6), 12)
	_tube(g, 0.011, 0.011, 0.025, metal, Vector3(0, 0.022, -0.89), 12)
	# Zielfernrohr mit Ringen und Türmen
	var SY := 0.082
	var SZ := -0.16
	_tube(g, 0.0165, 0.0165, 0.2, blued, Vector3(0, SY, SZ), 16)
	_tube(g, 0.026, 0.0165, 0.05, blued, Vector3(0, SY, SZ - 0.125), 16)
	_tube(g, 0.026, 0.026, 0.05, blued, Vector3(0, SY, SZ - 0.175), 16)
	_tube(g, 0.022, 0.022, 0.06, blued, Vector3(0, SY, SZ + 0.14), 16)
	_tube(g, 0.023, 0.023, 0.018, rubber, Vector3(0, SY, SZ + 0.175), 16)
	var lens := _tube(g, 0.023, 0.023, 0.003, _mat(Color(0.25, 0.35, 0.4), 0.15), Vector3(0, SY, SZ - 0.2), 16)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tur := _cyl(0.01, 0.01, 0.022, metal, 12)
	tur.position = Vector3(0, SY + 0.024, SZ + 0.01)
	g.add_child(tur)
	var tur2 := _cyl(0.009, 0.009, 0.02, metal, 12)
	tur2.rotation.z = PI * 0.5
	tur2.position = Vector3(0.024, SY, SZ + 0.01)
	g.add_child(tur2)
	for dz in [-0.065, 0.06]:
		_bx(g, Vector3(0.012, 0.03, 0.014), metal, Vector3(0, SY - 0.03, SZ + dz))
		_tube(g, 0.019, 0.019, 0.014, metal, Vector3(0, SY, SZ + dz), 14)
	# Riemenbügel
	for z in [0.22, -0.42]:
		var sw := MeshInstance3D.new()
		var st := TorusMesh.new()
		st.inner_radius = 0.008
		st.outer_radius = 0.011
		st.rings = 10
		st.ring_segments = 4
		sw.mesh = st
		sw.material_override = metal
		sw.rotation = Vector3(0, 0, PI * 0.5)
		sw.position = Vector3(0, -0.09 if z > 0.0 else -0.05, z)
		g.add_child(sw)
	return g

func _vmi(parent: Node3D, mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)
	return mi

func _camera_model() -> Node3D:
	var g := Node3D.new()
	var body := _mat(Color(0.13, 0.13, 0.14))
	var grip := _mat(Color(0.06, 0.06, 0.065))
	_bx(g, Vector3(0.15, 0.092, 0.05), body)
	_bx(g, Vector3(0.036, 0.096, 0.062), grip, Vector3(0.062, 0, -0.004)) # Griff rechts
	_bx(g, Vector3(0.05, 0.028, 0.05), body, Vector3(0, 0.056, -0.002)) # Sucherbuckel
	_bx(g, Vector3(0.032, 0.02, 0.012), grip, Vector3(0, 0.055, 0.028)) # Augenmuschel
	_bx(g, Vector3(0.086, 0.06, 0.004), grip, Vector3(-0.02, -0.006, 0.0255)) # Bildschirm mit Rand
	_bx(g, Vector3(0.076, 0.05, 0.002), _mat(Color(0.2, 0.3, 0.31), 0.35), Vector3(-0.02, -0.006, 0.0285))
	for i in 3: # Knöpfe
		_bx(g, Vector3(0.009, 0.007, 0.004), _mat(Color(0.4, 0.4, 0.41)), Vector3(0.037, 0.016 - i * 0.018, 0.0265))
	var dial := _cyl(0.012, 0.012, 0.009, _mat(Color(0.35, 0.35, 0.36)), 10)
	dial.position = Vector3(-0.05, 0.05, 0)
	g.add_child(dial)
	_bx(g, Vector3(0.013, 0.007, 0.013), _mat(Color(0.6, 0.12, 0.08)), Vector3(0.05, 0.05, -0.006)) # Auslöser
	_tube(g, 0.034, 0.036, 0.06, grip, Vector3(0.0, -0.005, -0.05), 14)
	return g

func _trailcam_model() -> Node3D:
	var g := Node3D.new()
	var shell := _mat(Color(0.27, 0.28, 0.18))
	var dark := _mat(Color(0.12, 0.12, 0.08))
	var brown := _mat(Color(0.24, 0.17, 0.1))
	_bx(g, Vector3(0.15, 0.22, 0.09), shell)
	_bx(g, Vector3(0.158, 0.02, 0.098), dark, Vector3(0, 0.105, 0)) # Regenkante
	_bx(g, Vector3(0.156, 0.012, 0.094), dark, Vector3(0, -0.03, 0)) # Gehäusefuge
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 14: # Tarnflecken vorn und hinten
		var s := Vector3(rng.randf_range(0.025, 0.05), rng.randf_range(0.015, 0.035), 0.002)
		_bx(g, s, brown if i % 2 else dark, Vector3(rng.randf_range(-0.045, 0.045), rng.randf_range(-0.09, 0.085), 0.0455 if i < 7 else -0.0455))
	_bx(g, Vector3(0.164, 0.028, 0.012), _mat(Color(0.07, 0.07, 0.06)), Vector3(0, 0.045, 0.05)) # Spanngurt
	_bx(g, Vector3(0.03, 0.036, 0.016), _mat(Color(0.36, 0.36, 0.34)), Vector3(0.03, 0.045, 0.053)) # Schnalle
	_bx(g, Vector3(0.012, 0.045, 0.03), _mat(Color(0.36, 0.36, 0.34)), Vector3(0.08, -0.03, 0)) # Verschluss
	var ant := _cyl(0.004, 0.005, 0.1, dark, 6)
	ant.position = Vector3(-0.055, 0.16, 0)
	g.add_child(ant)
	_bx(g, Vector3(0.11, 0.05, 0.006), dark, Vector3(0, 0.07, -0.046)) # Infrarotfeld
	for i in 10:
		_bx(g, Vector3(0.01, 0.01, 0.004), _mat(Color(0.3, 0.1, 0.1)), Vector3(-0.04 + (i % 5) * 0.02, 0.08 - (i / 5) * 0.02, -0.05))
	_tube(g, 0.028, 0.03, 0.02, _mat(Color(0.02, 0.02, 0.02)), Vector3(0, 0.01, -0.052), 12)
	_tube(g, 0.016, 0.016, 0.004, _mat(Color(0.2, 0.28, 0.33), 0.1), Vector3(0, 0.01, -0.063), 12)
	var led := _bx(g, Vector3(0.014, 0.014, 0.01), _mat(Color(1.0, 0.12, 0.12), 8.0), Vector3(0.05, -0.07, -0.048))
	g.set_meta("led", led)
	return g

func _trap_model() -> Node3D:
	var g := Node3D.new()
	var metal := _mat(Color(0.23, 0.19, 0.16)) # angerostet
	var bare := _mat(Color(0.4, 0.38, 0.35))
	_bx(g, Vector3(0.56, 0.018, 0.05), metal)
	_bx(g, Vector3(0.05, 0.018, 0.3), metal)
	for s in [-1.0, 1.0]: # Federn an beiden Enden
		_bx(g, Vector3(0.09, 0.012, 0.045), bare, Vector3(s * 0.27, 0.02, 0)).rotation.z = s * 0.25
	var jaws: Array = []
	for k in 2:
		var j := Node3D.new()
		g.add_child(j)
		j.position.y = 0.015
		# Bügel aus 7 Segmenten (halber Ring) mit Zähnen nach innen-oben
		for s in 7:
			var a := PI * (s + 0.5) / 7.0
			var seg := _bx(j, Vector3(0.018, 0.02, 0.104), metal, Vector3(cos(a) * 0.22, 0, sin(a) * 0.22))
			seg.rotation.y = -a
			var tooth := _cyl(0.0, 0.011, 0.045, bare, 4)
			tooth.position = Vector3(cos(a) * 0.215, 0.03, sin(a) * 0.215)
			j.add_child(tooth)
		jaws.append(j)
	# gespannt: Bügel liegen flach nach beiden Seiten
	jaws[0].rotation = Vector3(-0.12, 0, 0)
	jaws[1].rotation = Vector3(-0.12, PI, 0)
	var plate := _cyl(0.06, 0.06, 0.012, bare, 10)
	plate.position.y = 0.02
	g.add_child(plate)
	g.set_meta("jaws", jaws)
	return g

## Köder für die Hand: Dose oder, wenn man Fleisch dabei hat, das Fleisch (Meta "can"/"meat")
func _bait_hand_model() -> Node3D:
	var g := Node3D.new()
	var can := _can()
	can.scale = Vector3.ONE * 0.6
	can.position = Vector3(0.0, 0.03, 0.03)
	g.add_child(can)
	var meat := _bait_model(true)
	meat.scale = Vector3.ONE * 0.6
	g.add_child(meat)
	g.set_meta("can", can)
	g.set_meta("meat", meat)
	return g

## offene Konservendose: Blech mit Rillen, Papierbanderole, aufgebogener Deckel
func _can() -> Node3D:
	var g := Node3D.new()
	var tin := _mat(Color(0.5, 0.5, 0.48))
	for part in [[0.05, 0.12, tin, 0.0], [0.052, 0.006, tin, 0.06], [0.052, 0.006, tin, -0.06], [0.0515, 0.075, _mat(Color(0.5, 0.13, 0.08)), 0.0], [0.0522, 0.02, _mat(Color(0.8, 0.72, 0.5)), 0.008], [0.045, 0.004, _mat(Color(0.3, 0.13, 0.08)), 0.0625]]:
		var c := _cyl(part[0], part[0], part[1], part[2], 12)
		c.position.y = part[3]
		g.add_child(c)
	var lid := _cyl(0.047, 0.047, 0.004, tin, 12)
	lid.position = Vector3(0, 0.1, -0.055)
	lid.rotation.x = 1.25
	g.add_child(lid)
	return g


func _bait_model(strong: bool) -> Node3D:
	var g := Node3D.new()
	var red := _mat(Color(0.4, 0.1, 0.075))
	if not strong: # Dosenfleisch: ein Haufen Brocken, daneben die leeren Dosen
		for i in 7:
			var a := TAU * i / 7.0
			var b := _bx(g, Vector3(0.09, 0.06, 0.08), _mat(Color(0.33, 0.15, 0.1)), Vector3(cos(a) * 0.08 * (i % 3), 0.03 + 0.03 * (i % 2), sin(a) * 0.08 * (i % 3)))
			b.rotation = Vector3(a, a * 2.0, 0.3)
		for p in [[0.24, 0.0, 0.05, 0.4], [-0.2, 0.12, 0.06, 1.9]]:
			var can := _can()
			can.position = Vector3(p[0], p[2], p[1])
			can.rotation = Vector3(PI * 0.5, p[3], 0)
			g.add_child(can)
		return g
	# Keule: grobes Fleischstück mit Fettrand, Sehnen und Knochen
	var ham := _vmi(g, Fauna.loft([Vector3(-0.24, 0.1, 0), Vector3(-0.13, 0.1, 0.0), Vector3(0.03, 0.11, 0.01), Vector3(0.16, 0.09, 0.0), Vector3(0.25, 0.08, 0)],
		[0.06, 0.13, 0.15, 0.09, 0.035], [0.05, 0.085, 0.1, 0.065, 0.03],
		[Color(0.45, 0.12, 0.09), Color(0.36, 0.08, 0.06), Color(0.4, 0.1, 0.075), Color(0.33, 0.08, 0.06), Color(0.55, 0.4, 0.33)],
		[Color(0.6, 0.45, 0.36), Color(0.52, 0.32, 0.26), Color(0.55, 0.36, 0.28), Color(0.45, 0.2, 0.16), Color(0.55, 0.4, 0.33)], 9, 21), _meat_mat())
	ham.rotation.y = 0.2
	var bone := _cyl(0.02, 0.024, 0.16, _mat(Color(0.78, 0.74, 0.64)), 6)
	bone.rotation.z = PI * 0.5
	bone.position = Vector3(0.31, 0.078, -0.05)
	g.add_child(bone)
	for i in 3:
		_bx(g, Vector3(0.1, 0.035, 0.05), red, Vector3(-0.06 + i * 0.08, 0.025, 0.15 - i * 0.02)).rotation.y = i * 0.9
	g.scale = Vector3.ONE * 1.25
	return g

func _meat_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.45
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _lure_model() -> Node3D:
	var g := Node3D.new()
	var post := _cyl(0.03, 0.04, 0.7, _mat(Color(0.29, 0.22, 0.15)), 6)
	post.position.y = 0.35
	g.add_child(post)
	_bx(g, Vector3(0.2, 0.24, 0.14), _mat(Color(0.23, 0.27, 0.19)), Vector3(0, 0.82, 0))
	_bx(g, Vector3(0.206, 0.02, 0.146), _mat(Color(0.12, 0.13, 0.1)), Vector3(0, 0.93, 0))
	_bx(g, Vector3(0.15, 0.1, 0.006), _mat(Color(0.12, 0.13, 0.1)), Vector3(0, 0.8, 0.071)) # Batteriefach
	for i in 4:
		_bx(g, Vector3(0.11, 0.006, 0.004), _mat(Color(0.3, 0.32, 0.26)), Vector3(0, 0.77 + i * 0.02, 0.075))
	_bx(g, Vector3(0.12, 0.012, 0.012), _mat(Color(0.35, 0.35, 0.33)), Vector3(0, 0.975, 0)) # Tragegriff
	for sx in [-0.055, 0.055]:
		_bx(g, Vector3(0.012, 0.04, 0.012), _mat(Color(0.35, 0.35, 0.33)), Vector3(sx, 0.955, 0))
	_tube(g, 0.075, 0.03, 0.07, _mat(Color(0.08, 0.09, 0.1)), Vector3(0, 0.84, -0.09), 14)
	var led := _bx(g, Vector3(0.02, 0.02, 0.02), _mat(Color(0.25, 1.0, 0.38), 8.0), Vector3(0.07, 0.92, -0.072))
	g.set_meta("led", led)
	return g

func _flare_model() -> Node3D:
	var g := Node3D.new()
	_tube(g, 0.022, 0.022, 0.24, _mat(Color(0.69, 0.16, 0.11)), Vector3.ZERO, 8)
	_tube(g, 0.024, 0.024, 0.04, _mat(Color(0.13, 0.13, 0.13)), Vector3(0, 0, -0.13), 8)
	return g

func _binocular_model() -> Node3D:
	var g := Node3D.new()
	var m := _mat(Color(0.11, 0.13, 0.12))
	for x in [-0.04, 0.04]:
		_tube(g, 0.028, 0.032, 0.13, m, Vector3(x, 0, 0), 10)
	_bx(g, Vector3(0.05, 0.02, 0.05), m)
	return g

func _knocker_model() -> Node3D:
	var g := Node3D.new()
	_tube(g, 0.025, 0.035, 0.55, _mat(Color(0.42, 0.29, 0.17)), Vector3.ZERO, 7)
	return g

# ---------------- Taschenlampe (Batterieanzeige am Gerät statt Balken) ----------------
## Stablampe mit vier LEDs oben am Griff. Am Gewehr sitzt sie links am Vorderschaft, bei einhändigen Dingen
## hält sie die linke Hand; bei Kamera, Wildkamera und Fernglas (beide Hände belegt) ist sie nicht zu sehen.
func _lamp_model() -> Node3D:
	var g := Node3D.new()
	var body := _mat(Color(0.2, 0.2, 0.22))
	var rubber := _mat(Color(0.05, 0.05, 0.05))
	_tube(g, 0.016, 0.016, 0.13, body, Vector3(0, 0, 0.02), 10)
	_tube(g, 0.017, 0.025, 0.04, body, Vector3(0, 0, -0.065), 12) # Kopf, vorn breit
	_tube(g, 0.018, 0.018, 0.014, rubber, Vector3(0, 0, 0.09), 10)
	lamp_tail = StandardMaterial3D.new() # Ladeanzeige hinten (zeigt zur Kamera): grün, gelb, rot, blinkt fast leer
	lamp_tail.albedo_color = Color(0.04, 0.05, 0.04)
	lamp_tail.emission_enabled = true
	_tube(g, 0.013, 0.013, 0.004, lamp_tail, Vector3(0, 0, 0.0985), 12)
	lamp_lens = StandardMaterial3D.new()
	lamp_lens.albedo_color = Color(0.55, 0.55, 0.5)
	lamp_lens.emission_enabled = true
	lamp_lens.emission = Color(1.0, 0.95, 0.8)
	_tube(g, 0.022, 0.022, 0.004, lamp_lens, Vector3(0, 0, -0.087), 12)
	_bx(g, Vector3(0.014, 0.006, 0.07), rubber, Vector3(0, 0.016, 0.04)) # Leiste für die LEDs
	for i in 4:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.04, 0.05, 0.04)
		m.emission_enabled = true
		lamp_leds.append(m)
		_bx(g, Vector3(0.01, 0.006, 0.012), m, Vector3(0, 0.0185, 0.066 - i * 0.017))
	lamp_hand = Hands.make(-1.0, 1.5, 0.8)
	lamp_hand.position = Vector3(-0.028, 0.035, -0.035) # greift vorn am Kopf, die LEDs hinten bleiben frei
	lamp_hand.rotation = Vector3(-PI / 2, 0, 0)
	g.add_child(lamp_hand)
	return g

## Halterung je Gegenstand, LEDs nach Batteriestand (grün/gelb/rot, unter 10 % blinkt die letzte), Lichtkegel kommt aus der Lampe
func _update_lamp(dt: float) -> void:
	var p = G.player
	var id := slot_id()
	if p.flash_on != _flash_was:
		_flash_was = p.flash_on
		_gauge_t = 2.5 # nach dem Schalten zeigt die Lampe kurz den Stand, auch beim Ausschalten
	_gauge_t = maxf(0.0, _gauge_t - dt)
	var on_rifle := id == "rifle"
	var held := id in ["flare", "knocker", "bait", "trap", "lure", "tins"]
	lamp.visible = vm.visible and (on_rifle or held)
	if on_rifle:
		var rm: Node3D = models["rifle"]
		if lamp.get_parent() != rm:
			lamp.reparent(rm, false)
		lamp.position = Vector3(-0.047, 0.05, -0.19) # links an der Zielfernrohr-Montage
		lamp.rotation = Vector3(0, 0, 0.6) # LEDs zur Kamera gedreht
		lamp.scale = Vector3.ONE / rm.scale.x
		lamp_hand.visible = false
	else:
		if lamp.get_parent() != vm:
			lamp.reparent(vm, false)
		var t := Vector3(-0.15, -0.2, -0.4) + Vector3(0, -swap * 0.3, 0)
		lamp.position = lamp.position.lerp(t, minf(1.0, dt * 14.0)) if lamp.position.distance_to(t) < 0.3 else t
		lamp.rotation = Vector3(0.12, 0.18, -0.45) # leicht zur Mitte, LEDs zur Kamera
		lamp.scale = Vector3.ONE
		lamp_hand.visible = true
	var lit: bool = p.flash_on or _gauge_t > 0.0
	var b: float = p.battery
	var n := int(ceil(b / 25.0)) if lit else 0
	var c := Color(0.08, 0.55, 0.1) if b > 50.0 else (Color(0.85, 0.6, 0.04) if b > 25.0 else Color(0.8, 0.05, 0.03))
	if b < 10.0 and fmod(G.clock, 0.8) < 0.4:
		n = 0
	for i in 4:
		var m: StandardMaterial3D = lamp_leds[i]
		var on := i < n
		m.albedo_color = c if on else Color(0.04, 0.05, 0.04)
		m.emission = c if on else Color.BLACK
		m.emission_energy_multiplier = 0.55 if on else 0.0 # mehr überstrahlt zu Weiß, dann ist die Farbe weg
	lamp_lens.emission_energy_multiplier = 3.0 if p.flash_on else 0.0
	var any := n > 0
	lamp_tail.albedo_color = c if any else Color(0.04, 0.05, 0.04)
	lamp_tail.emission = c if any else Color.BLACK
	lamp_tail.emission_energy_multiplier = 0.55 if any else 0.0
	# Lichtkegel aus der Lampe (Ego-Modelle sind vom Licht ausgenommen, Ebene 2)
	var fl: SpotLight3D = p.flash
	if lamp.visible:
		fl.global_position = lamp.to_global(Vector3(0, 0, -0.1))
	else:
		fl.position = Vector3(0.18, -0.22, -0.2)

# ---------------- herausgefallene Magazine ----------------
func _drop_mag() -> void:
	var src: Node3D = models["rifle"].get_meta("mag")
	var m := Node3D.new()
	for c in src.get_children():
		var mi := (c as MeshInstance3D).duplicate() as MeshInstance3D
		mi.layers = 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		m.add_child(mi)
	G.world.add_child(m)
	m.global_transform = src.global_transform
	m.scale = Vector3.ONE * 0.85
	var p = G.player
	var side: Vector3 = p.global_transform.basis.x
	var fwd: Vector3 = -p.global_transform.basis.z # weggeworfen: die linke Hand wirft es nach vorn links
	dropped.append({"node": m, "vel": p.velocity * 0.6 + fwd * 1.9 + Vector3.UP * 0.8 - side * 1.1, "spin": Vector3(randf_range(-6, 6), randf_range(-4, 4), randf_range(-6, 6)), "life": 120.0, "rest": false})
	while dropped.size() > 8:
		var o: Dictionary = dropped.pop_front()
		o["node"].queue_free()

func _update_dropped(dt: float) -> void:
	for o in dropped.duplicate():
		var n: Node3D = o["node"]
		o["life"] -= dt
		if o["life"] <= 0.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			dropped.erase(o)
			continue
		if o["rest"]:
			continue
		var v: Vector3 = o["vel"]
		v.y -= 9.8 * dt
		o["vel"] = v
		var to := n.global_position + v * dt
		var q := PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP * 0.05, to - Vector3.UP * 0.02, 1, [G.player.get_rid()])
		var hit := n.get_world_3d().direct_space_state.intersect_ray(q)
		var gy := Terrain.height_at(to.x, to.z)
		if hit or to.y <= gy + 0.015:
			to = (hit["position"] if hit else Vector3(to.x, gy, to.z)) + Vector3.UP * 0.015
			o["rest"] = true
			n.rotation = Vector3(0, n.rotation.y, PI * 0.5 * (1.0 if randf() < 0.5 else -1.0)) # liegt auf der Seite
			Sfx.play3d("place", to, -6.0, randf_range(0.75, 0.9), 25.0, 2.0)
		else:
			n.rotation += o["spin"] * dt
		n.global_position = to
