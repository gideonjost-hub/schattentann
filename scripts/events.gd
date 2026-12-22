extends Node
## Mittelteil: Funk-Tagesaufträge von George (ab Tag 2 morgens) und Zufallsereignisse nachts. Port von events.js.
## Aufträge: Riss ansehen · Sichtung prüfen (frische Spur) · Wildkamera an einem Wechsel · Drahtschlingen einsammeln ·
## Funkrelais neu starten (dabei bleiben, es ist laut) · nachts auf einem Hochsitz ansitzen. Erledigt = +3 Beweise, +5 Patronen.
## Nachtereignisse: Wölfe · Nebel · Schrei · Kamera zerstört · SOS-Lampe · Klopfen an der Tür · versetzte Wildkamera · Kreis ums Camp.

var task := {} # {kind, x, z, day, track, done}
var task_day := 1
var night_done := 0
var night_at := -99.0 # -99 = noch nicht gewürfelt, -1 = diese Nacht nichts
var seen_kinds: Array = [] # schon gelaufene Nachtereignisse (erst alle anderen, dann Wiederholungen)
var task_kinds: Array = [] # schon vergebene Auftragsarten (keine Wiederholung, bis alle dran waren)
var circle := {} # Spur rund ums Camp {day}: der Jäger bemerkt sie am Morgen
var _props: Node3D # Schlingen bzw. Relais des laufenden Auftrags
var _knock := {} # Klopfen an der Tür {t, n}
const TASKS := ["kadaver", "sichtung", "kamera", "schlingen", "relais", "ansitz"]
const BOOT := 25.0 # Sekunden, bis das Relais wieder läuft
const VIGIL := 1.5 # Spielstunden auf dem Hochsitz
var _sos: Node3D # Lampe am Waldrand (Ereignis „licht“)
var _sos_t := 0.0
var _sos_track := 0
const SOS := [0.25, 0.25, 0.25, 0.25, 0.25, 0.7, 0.75, 0.25, 0.75, 0.25, 0.75, 0.7, 0.25, 0.25, 0.25, 0.25, 0.25, 2.4] # an, aus, an, aus …

func _ready() -> void:
	G.events = self
	if not Sfx.rec.has("scream"):
		Sfx.streams["scream"] = Sfx._wav(_scream())

func _scream() -> PackedFloat32Array:
	var a := Sfx._buf(1.4)
	var ph := 0.0
	for i in a.size():
		var t := float(i) / Sfx.RATE
		var f := 900.0 + 500.0 * sin(t * 3.0) * exp(-t) - t * 250.0
		ph += f / Sfx.RATE
		var v := sin(ph * TAU) * 0.6 + (fmod(ph * 2.0, 1.0) - 0.5) * 0.4 + randf_range(-0.2, 0.2)
		a[i] = v * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.9, 1.4, t)) * 0.6
	return a

static func dir_word(c: String, from := false) -> String:
	var de := {"N": ["nördlich", "Norden"], "NO": ["nordöstlich", "Nordosten"], "O": ["östlich", "Osten"], "SO": ["südöstlich", "Südosten"], "S": ["südlich", "Süden"], "SW": ["südwestlich", "Südwesten"], "W": ["westlich", "Westen"], "NW": ["nordwestlich", "Nordwesten"]}
	var en := {"N": ["north", "the north"], "NE": ["northeast", "the northeast"], "E": ["east", "the east"], "SE": ["southeast", "the southeast"], "S": ["south", "the south"], "SW": ["southwest", "the southwest"], "W": ["west", "the west"], "NW": ["northwest", "the northwest"]}
	if en.has(c) and G.lang == "en":
		return en[c][1 if from else 0]
	if de.has(c):
		return de[c][1 if from else 0]
	return c

## zufälliger Ort an Land im Ring rmin..rmax um (cx, cz)
static func random_spot(cx: float, cz: float, rmin: float, rmax: float) -> Vector2:
	for i in 40:
		var a := randf() * TAU
		var r := randf_range(rmin, rmax)
		var x := cx + cos(a) * r
		var z := cz + sin(a) * r
		if absf(x) > 360.0 or absf(z) > 360.0:
			continue
		if Terrain.in_lake(x, z, 3.0) or Terrain.height_at(x, z) > 50.0 or Terrain.slope_at(x, z) > 0.6:
			continue
		return Vector2(x, z)
	return Vector2.INF

func _process(_dt: float) -> void:
	if not G.running or G.paused or G.over:
		return
	_update_sos(_dt)
	_update_knock(_dt)
	_update_circle()
	if G.flow and G.flow.scripted(): # Tag 1, Nacht 1 und Tag 2 erzählt die Regie
		return
	var h := fmod(G.time, 24.0)
	if G.day >= 2 and task_day < G.day and h >= 8.0 and h < 12.0:
		new_task()
	if not task.is_empty() and not task["done"]:
		_update_task(_dt)
	if not task.is_empty() and not task["done"] and _is_done():
		_complete()
	if G.nights > night_done and (h >= 21.0 or h < 3.0):
		var t := h + 24.0 if h < 3.0 else h
		if night_at == -99.0:
			night_at = randf_range(maxf(21.5, t), 26.0) if randf() < (1.0 if G.flow and G.flow.story_game() else 0.65) else -1.0 # Story: jede Nacht etwas
		if night_at < 0.0:
			night_done = G.nights
			night_at = -99.0
		elif t >= night_at:
			night_done = G.nights
			night_at = -99.0
			night_event()

func _spot() -> Vector2:
	for i in 30:
		var s := random_spot(G.CAMP.x, G.CAMP.y, 150.0, 380.0)
		if s != Vector2.INF and not G.near_place(s.x, s.y, 14.0) and Vector2(s.x - G.lair["x"], s.y - G.lair["z"]).length() > 90.0:
			return s
	return Vector2.INF

func new_task(kind := "") -> void:
	if kind == "":
		var opts := TASKS.filter(func(k): return k not in task_kinds)
		if opts.is_empty():
			task_kinds.clear()
			opts = TASKS.filter(func(k): return k != task.get("kind", ""))
		kind = opts.pick_random()
	if kind not in task_kinds:
		task_kinds.append(kind)
	var s := _spot()
	if kind == "ansitz":
		var st: Dictionary = G.hunt.stands.pick_random()
		s = Vector2(st["root"].global_position.x, st["root"].global_position.z)
	if s == Vector2.INF:
		return
	var T := {"kind": kind, "x": s.x, "z": s.y, "day": G.day, "done": false}
	if kind == "schlingen":
		var sn := []
		for i in 3:
			var q := random_spot(s.x, s.y, 5.0, 15.0)
			sn.append([q.x, q.y, false] if q != Vector2.INF else [s.x + i * 3.0, s.y, false])
		T["sn"] = sn
	task = T
	_build_task()
	task_day = G.day
	var dx := s.x - G.CAMP.x
	var dz := s.y - G.CAMP.y
	var dir := dir_word(G.compass_name(rad_to_deg(atan2(dx, -dz))))
	var m := int(round(Vector2(dx, dz).length() / 50.0)) * 50
	var msg := ""
	match kind:
		"kadaver": msg = G.L("»George an Camp. Ein Jäger hat %d Meter %s vom Camp ein gerissenes Reh gefunden. So was hat er noch nie gesehen. Schauen Sie es sich an und machen Sie Fotos. Ende.«" % [m, dir], "“George to camp. A hunter found a torn-apart deer %d metres %s of the camp. Says he's never seen anything like it. Go take a look and take photos. Over.”" % [m, dir])
		"sichtung": msg = G.L("»George hier. Zwei Wanderer haben letzte Nacht %d Meter %s vom Camp etwas Großes gesehen. Aufrecht, sagen sie. Prüfen Sie, ob es Spuren gibt. Ende.«" % [m, dir], "“George here. Two hikers saw something big last night, %d metres %s of the camp. Upright, they say. Check whether there are tracks. Over.”" % [m, dir])
		"schlingen": msg = G.L("»George an Camp. Irgendwer legt %d Meter %s vom Camp Drahtschlingen aus, drei Stück. Eine Wanderin ist mit dem Fuß hineingeraten. Sammeln Sie die Dinger ein, bevor es dunkel wird. Ende.«" % [m, dir], "“George to camp. Someone is setting wire snares %d metres %s of the camp, three of them. A hiker caught her foot in one. Collect those things before dark. Over.”" % [m, dir])
		"relais": msg = G.L("»George … hören … mich? Das Funkrelais %d Meter %s vom Camp fällt ständig aus. Schalten Sie es neu ein und bleiben Sie dabei, bis es wieder läuft. Es macht dabei leider Lärm. Ende.«" % [m, dir], "“George … do you … read me? The radio relay %d metres %s of the camp keeps cutting out. Restart it and stay with it until it's running again. It makes a racket, I'm afraid. Over.”" % [m, dir])
		"ansitz": msg = G.L("»George hier. Der Hochsitz %d Meter %s vom Camp hat freie Sicht über die Lichtung. Setzen Sie sich heute Abend nach acht für anderthalb Stunden hinauf und schreiben Sie auf, was vorbeikommt. Ende.«" % [m, dir], "“George here. The hunting stand %d metres %s of the camp overlooks the clearing. Sit up there tonight after eight for an hour and a half and write down whatever comes past. Over.”" % [m, dir])
		_: msg = G.L("»George. %d Meter %s vom Camp gibt es einen alten Wildwechsel. Stellen Sie dort eine Wildkamera auf, dann sehen wir mehr. Ende.«" % [m, dir], "“George. There's an old game trail %d metres %s of the camp. Set up a trail camera there, then we'll see more. Over.”" % [m, dir])
	Sfx.squelch()
	Sfx.radio_voice(minf(4.5, 1.2 + msg.length() / 45.0))
	G.note(G.L("Funk: %s (Ort auf der Karte [M] als ! markiert)" % msg, "Radio: %s (spot marked on the map [M] with !)" % msg), 14, true)

## Dinge des Auftrags in die Welt setzen (auch nach dem Laden: Riss, Spur, Schlingen und Relais stehen nicht im Spielstand)
func _build_task() -> void:
	if is_instance_valid(_props):
		_props.queue_free()
	_props = null
	if task.is_empty() or task["done"]:
		return
	var x: float = task["x"]
	var z: float = task["z"]
	match str(task["kind"]):
		"kadaver":
			G.clues.add_carcass(x, z, false)
		"sichtung":
			task["track"] = G.clues.next_track
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			G.clues.walk_trail(x, z, randf() * TAU, 26, rng)
		"schlingen":
			_props = Node3D.new()
			add_child(_props)
			for sn in task["sn"]:
				var n := _snare_model()
				_props.add_child(n)
				n.global_position = Vector3(sn[0], Terrain.height_at(sn[0], sn[1]), sn[1])
				n.rotation.y = float(sn[0]) * 3.7
				n.visible = not sn[2]
		"relais":
			_props = _relay_model()
			add_child(_props)
			_props.global_position = Vector3(x, Terrain.height_at(x, z), z)

func _part(p: Node3D, mesh: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO, emit := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.7
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	p.add_child(mi)
	return mi

static func _bx(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b

static func _cy(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r * 1.1
	c.height = h
	c.radial_segments = 7
	c.rings = 1
	return c

## gebogene Gerte, daran eine Drahtschlaufe in Kniehöhe; ein Stofffetzen macht sie im Gras auffindbar
func _snare_model() -> Node3D:
	var g := Node3D.new()
	var wood := Color(0.35, 0.26, 0.17)
	_part(g, _cy(0.03, 1.5), wood, Vector3(-0.45, 0.7, 0), Vector3(0, 0, -0.3))
	_part(g, _cy(0.02, 0.7), wood, Vector3(-0.03, 1.33, 0), Vector3(0, 0, -1.7))
	_part(g, _cy(0.006, 0.7), Color(0.6, 0.6, 0.58), Vector3(0.28, 0.95, 0))
	var loop := TorusMesh.new()
	loop.inner_radius = 0.17
	loop.outer_radius = 0.19
	loop.rings = 14
	loop.ring_segments = 4
	_part(g, loop, Color(0.62, 0.6, 0.55), Vector3(0.28, 0.42, 0), Vector3(PI / 2, 0, 0))
	_part(g, _bx(0.16, 0.22, 0.01), Color(0.62, 0.12, 0.09), Vector3(-0.12, 1.22, 0.02), Vector3(0, 0.3, 0.2))
	return g

## Funkrelais: Gittermast auf einem Betonsockel mit Schaltkasten und Lampe
func _relay_model() -> Node3D:
	var g := Node3D.new()
	var steel := Color(0.47, 0.48, 0.48)
	_part(g, _bx(1.1, 0.24, 1.1), Color(0.42, 0.42, 0.4), Vector3(0, 0.08, 0))
	for p in [Vector2(-0.26, -0.26), Vector2(0.26, -0.26), Vector2(0.0, 0.28)]:
		_part(g, _cy(0.025, 7.0), steel, Vector3(p.x, 3.6, p.y))
	for i in 9:
		var y := 0.6 + i * 0.75
		_part(g, _bx(0.56, 0.025, 0.025), steel, Vector3(0, y, -0.26), Vector3(0, 0, 0.5 if i % 2 else -0.5))
		_part(g, _bx(0.6, 0.025, 0.025), steel, Vector3(0.13, y, 0.01), Vector3(0, 1.12, 0.5 if i % 2 else -0.5))
		_part(g, _bx(0.6, 0.025, 0.025), steel, Vector3(-0.13, y, 0.01), Vector3(0, -1.12, 0.5 if i % 2 else -0.5))
	_part(g, _bx(1.5, 0.03, 0.03), steel, Vector3(0, 7.0, 0))
	for i in 5:
		_part(g, _cy(0.012, 0.5 - i * 0.05), steel, Vector3(-0.6 + i * 0.3, 7.0, 0))
	_part(g, _bx(0.55, 0.75, 0.3), Color(0.33, 0.42, 0.36), Vector3(0, 1.25, 0.46))
	_part(g, _bx(0.45, 0.62, 0.02), Color(0.27, 0.35, 0.3), Vector3(0, 1.25, 0.62))
	_part(g, _bx(0.16, 0.12, 0.01), Color(0.9, 0.75, 0.15), Vector3(0.1, 1.42, 0.635))
	g.set_meta("led", _part(g, _bx(0.05, 0.05, 0.03), Color(1.0, 0.15, 0.08), Vector3(-0.14, 1.45, 0.64), Vector3.ZERO, 3.0))
	var body := StaticBody3D.new()
	body.collision_layer = 3
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.8, 7.0, 1.0)
	cs.shape = sh
	cs.position = Vector3(0, 3.5, 0.1)
	body.add_child(cs)
	g.add_child(body)
	return g

func _snares_left() -> int:
	return (task["sn"] as Array).filter(func(sn): return not sn[2]).size()

func interactables() -> Array:
	var out := []
	if task.is_empty() or task["done"] or not is_instance_valid(_props):
		return out
	var pp: Vector3 = G.player.global_position
	if Vector2(pp.x - float(task["x"]), pp.z - float(task["z"])).length() > 30.0:
		return out
	match str(task["kind"]):
		"schlingen":
			for i in (task["sn"] as Array).size():
				var sn: Array = task["sn"][i]
				if not sn[2]:
					out.append({"pos": Vector3(sn[0], Terrain.height_at(sn[0], sn[1]) + 0.6, sn[1]), "label": G.L("Drahtschlinge abbauen (noch %d)" % _snares_left(), "Take down the wire snare (%d left)" % _snares_left()), "use": _take_snare.bind(i), "r": 3.0})
		"relais":
			if float(task.get("boot", -1.0)) < 0.0:
				out.append({"pos": _props.to_global(Vector3(0, 1.3, 0.65)), "label": G.L("Funkrelais neu starten", "Restart the radio relay"), "use": _start_relay, "r": 2.6})
	return out

func _take_snare(i: int) -> void:
	task["sn"][i][2] = true
	_props.get_child(i).visible = false
	Sfx.clack()
	match _snares_left():
		2: G.hud.say(G.L("Dicker Draht. Den biegt man nicht ohne Zange.", "Thick wire. You don't bend that without pliers."))
		1: G.hud.say(G.L("Kein Zangenabdruck. Nirgends. Und die Schlaufe ist viel zu groß für ein Reh.", "No plier marks. None at all. And the loop is far too big for a deer."))
		0: G.hud.say(G.L("Das hier hat niemand mit Werkzeug gemacht. Das wurde mit den Fingern gedreht.", "Nobody made this with tools. It was twisted by hand."))

func _start_relay() -> void:
	task["boot"] = BOOT
	Sfx.clack()
	Sfx.beep()
	G.note(G.L("Das Relais startet. Bleib in der Nähe, bis die Lampe grün wird.", "The relay is starting up. Stay close until the lamp turns green."), 6)
	G.creature.hear_noise(_props.global_position, 420.0, "relay")

## laufende Aufträge: Relais (dabei bleiben), Ansitz (Zeit auf dem richtigen Hochsitz zählt)
func _update_task(dt: float) -> void:
	match str(task["kind"]):
		"relais":
			var b: float = task.get("boot", -1.0)
			if b <= 0.0 or not is_instance_valid(_props):
				return
			if G.player.global_position.distance_to(_props.global_position) > 18.0:
				task["boot"] = -1.0
				G.note(G.L("Zu weit weg – das Relais ist wieder ausgefallen. Noch einmal von vorn.", "Too far away – the relay has cut out again. Start over."), 6)
				return
			var nb := maxf(0.0, b - dt)
			task["boot"] = nb
			if int(b / 2.5) != int(nb / 2.5):
				Sfx.play3d("beep", _props.global_position + Vector3.UP * 1.4, 0.0, 0.8, 120.0, 8.0)
			(_props.get_meta("led") as Node3D).visible = nb <= 0.0 or fmod(nb, 0.5) > 0.25
			if b > BOOT * 0.5 and nb <= BOOT * 0.5 and G.creature.alive and G.creature.distance_to_player() < 260.0 and G.creature.state in ["roam", "rest"]:
				G.creature._start_watch(G.night_factor() < 0.4) # der Lärm macht es neugierig
			if nb <= 0.0:
				var m: StandardMaterial3D = (_props.get_meta("led") as MeshInstance3D).material_override
				m.albedo_color = Color(0.2, 1.0, 0.3)
				m.emission = m.albedo_color
		"ansitz":
			var h := fmod(G.time, 24.0)
			if h < 20.0 and h >= 6.0:
				return
			var st: Dictionary = G.hunt.on_stand()
			if st.is_empty() or Vector2(st["root"].global_position.x - float(task["x"]), st["root"].global_position.z - float(task["z"])).length() > 3.0:
				return
			var sat: float = task.get("sat", 0.0)
			if sat == 0.0:
				G.note(G.L("Du sitzt an. Bleib anderthalb Stunden oben und halte die Augen offen.", "You're keeping watch. Stay up here for an hour and a half and keep your eyes open."), 6)
			task["sat"] = sat + dt / G.SECONDS_PER_HOUR
			if sat < VIGIL * 0.6 and float(task["sat"]) >= VIGIL * 0.6 and G.creature.alive and G.creature.distance_to_player() < 260.0 and G.creature.state in ["roam", "rest"]:
				G.creature._start_watch(G.night_factor() < 0.4)

func _is_done() -> bool:
	var T := task
	match T["kind"]:
		"schlingen": return _snares_left() == 0
		"relais": return float(T.get("boot", -1.0)) == 0.0
		"ansitz": return float(T.get("sat", 0.0)) >= VIGIL
		"kadaver":
			for c in G.clues.list:
				if c["type"] == "carcass" and c["documented"] and Vector2(c["pos"].x - T["x"], c["pos"].z - T["z"]).length() < 1.0:
					return true
		"sichtung":
			for id in [T["track"], T["track"] + 1]:
				if G.clues.tracks.has(id) and G.clues.tracks[id]["documented"]:
					return true
		_:
			for o in G.placed:
				if o["type"] == "trailcam" and Vector2(o["pos"].x - T["x"], o["pos"].z - T["z"]).length() < 35.0:
					return true
	return false

func _complete() -> void:
	task["done"] = true
	G.items.reserve += 5
	Sfx.squelch()
	G.note(G.L("Funk: »Gute Arbeit, das hilft uns weiter. Nehmen Sie sich fünf Patronen aus der Reserve. Ende.« (+5 Patronen)", "Radio: “Good work, that helps us. Take five rounds from the reserve. Over.” (+5 rounds)"), 8)
	var done := {"kadaver": G.L("Riss fotografiert", "kill photographed"), "sichtung": G.L("Spur der Sichtung fotografiert", "sighting tracks photographed"), "kamera": G.L("Wildkamera am Wechsel aufgestellt", "trail camera set up at the game trail"), "schlingen": G.L("von Hand gedrehte Drahtschlingen", "wire snares twisted by hand"), "relais": G.L("Funkrelais läuft wieder", "radio relay running again"), "ansitz": G.L("Beobachtungen vom Hochsitz", "observations from the hunting stand")}
	G.add_evidence(G.L("Auftrag von George: %s" % done[task["kind"]], "George's task: %s" % done[task["kind"]]), 3)

## Karten-/Kompassmarke des offenen Auftrags
func mark() -> Dictionary:
	if not task.is_empty() and not task["done"] and task["day"] == G.day:
		return task
	return {}

func night_event(kind := "") -> void:
	var cams: Array = G.placed.filter(func(o): return o["type"] == "trailcam" and not o.get("broken", false))
	if kind == "":
		var opts := ["woelfe", "nebel", "schrei"]
		if cams.size() > 0 and G.creature.phase >= 1:
			opts.append("kamera")
		if G.nights >= 2:
			opts.append("licht")
			opts.append("kreis")
		if cams.size() > 0 and G.creature.alive and G.creature.phase >= 1 and G.creature.state in ["roam", "rest"]:
			opts.append("foto")
		if G.creature.alive and G.player.in_cabin and not G.camp.cabin.door_open and not G.creature.camp_safe() and G.creature.state in ["roam", "rest"]:
			opts.append("klopfen")
		var fresh := opts.filter(func(k): return k not in seen_kinds)
		if not fresh.is_empty():
			opts = fresh
		kind = opts.pick_random()
	if kind not in seen_kinds:
		seen_kinds.append(kind)
	var pp: Vector3 = G.player.global_position
	match kind:
		"woelfe":
			if G.wildlife and G.wildlife.has_method("spawn_pack"):
				G.wildlife.spawn_pack()
		"nebel":
			G.weather.set_kind("nebel", randf_range(2.0, 3.5))
			G.note(G.L("Eine Nebelbank kriecht aus dem Tal herauf. In wenigen Minuten siehst du die Hand nicht mehr vor Augen.", "A bank of fog creeps up from the valley. In a few minutes you won't be able to see your hand in front of your face."), 7, true)
		"schrei":
			var s := random_spot(pp.x, pp.z, 120.0, 220.0)
			if s == Vector2.INF:
				return
			Sfx.scream(Vector3(s.x, Terrain.height_at(s.x, s.y) + 1.0, s.y))
			var c: Dictionary = G.clues.add_carcass(s.x, s.y, true)
			c["born"] = G.clock
			var dir := dir_word(G.compass_name(rad_to_deg(atan2(s.x - pp.x, -(s.y - pp.z)))), true)
			get_tree().create_timer(1.5).timeout.connect(func(): G.note(G.L("Ein Schrei aus Richtung %s, dann Stille. Irgendetwas ist dort gestorben." % dir, "A scream from %s, then silence. Something died out there." % dir), 7, true))
		"kamera":
			if cams.is_empty():
				return
			var cam: Dictionary = cams.pick_random()
			G.items._break_cam(cam)
			G.note(G.L("Wildkamera %d: Signal verloren. Das letzte Bild ist schwarz – bis auf zwei helle Punkte." % cam["num"], "Trail camera %d: signal lost. The last picture is black – except for two bright dots." % cam["num"]), 7, true)
		"licht":
			var s := random_spot(pp.x, pp.z, 55.0, 85.0)
			if s == Vector2.INF:
				return
			_start_sos(Vector3(s.x, Terrain.height_at(s.x, s.y) + 1.3, s.y))
		"klopfen":
			_knock = {"t": 0.0, "n": 0}
		"foto":
			if not cams.is_empty():
				_moved_camera(cams.pick_random())
		"kreis":
			_make_circle()

# ---------------- Klopfen an der Bauwagentür ----------------
## Dreimal klopfen, Pause, noch einmal – dann eine Stimme (ab Phase 2). Wer öffnet, findet nur Abdrücke, die wegführen.
func _update_knock(dt: float) -> void:
	if _knock.is_empty():
		return
	var cab = G.camp.cabin
	var door: Vector3 = cab.door_pos()
	_knock["t"] += dt
	var t: float = _knock["t"]
	var n: int = _knock["n"]
	if n == 0:
		_knock["n"] = 1
		var out: Vector3 = cab.door_outside
		var away := Vector2(out.x - door.x, out.z - door.z).normalized()
		var id: int = G.clues.new_track()
		for k in 16: # Spur von der Tür in den Wald, dort ist es dann auch
			var q := Vector2(out.x, out.z) + away * (k * 1.6)
			G.clues.add_footprint(q.x, q.y, atan2(-away.x, -away.y), 1.0 if k % 2 == 0 else -1.0, id)
		var e := Vector2(out.x, out.z) + away * 40.0
		G.creature.global_position = Vector3(e.x, Terrain.height_at(e.x, e.y), e.y)
		G.creature.set_state("leave")
		Sfx.knock(door, 3, 1.0)
		get_tree().create_timer(2.0).timeout.connect(func(): G.hud.say(G.L("Es klopft. An meiner Tür.", "Someone's knocking. On my door.")))
	elif n == 1 and t > 9.0:
		_knock["n"] = 2
		Sfx.knock(door, 3, 1.0)
	elif n == 2 and t > 15.0:
		_knock["n"] = 3
		if G.creature.phase >= 2:
			Sfx.mimic(door, "hallo")
		else:
			Sfx.breath(door)
	if cab.door_open or t > 45.0 or not G.player.in_cabin:
		if cab.door_open:
			G.hud.say(G.L("Niemand. Nur Abdrücke, von der Stufe bis in den Wald.", "No one. Just prints, from the step into the forest."))
		elif t > 45.0:
			G.hud.say(G.L("Still. Ich mache nicht auf.", "Quiet. I'm not opening that door."))
		_knock = {}

# ---------------- Versetzte Wildkamera ----------------
## Eine Wildkamera meldet sich – mit einem Bild vom eigenen Camp. Sie steht jetzt wirklich dort am Waldrand.
func _moved_camera(o: Dictionary) -> void:
	var c := Vector2(G.camp.cabin.global_position.x, G.camp.cabin.global_position.z)
	var best := Vector2.INF
	for i in 40:
		# hinter dem Bauwagen, vom Feuer aus gesehen: dessen Schein würde das Infrarotbild überstrahlen
		var q := G.CAMP + (c - G.CAMP).normalized().rotated(randf_range(-0.9, 0.9)) * randf_range(32.0, 37.0)
		if Terrain.in_lake(q.x, q.y, 2.0) or G.world.forest.query(q.x, q.y, 1.2).size() > 0 or Vector2(G.player.global_position.x - q.x, G.player.global_position.z - q.y).length() < 25.0:
			continue
		best = q
		var h := Terrain.height_at(q.x, q.y)
		if not G.creature.line_blocked(Vector3(q.x, h + 1.05, q.y), G.camp.cabin.global_position + Vector3.UP * 3.6):
			break
	if best == Vector2.INF:
		return
	var aim := c - best
	o["pos"] = Vector3(best.x, Terrain.height_at(best.x, best.y), best.y)
	o["yaw"] = atan2(-aim.x, -aim.y)
	o["node"].global_position = o["pos"]
	o["node"].rotation.y = o["yaw"]
	o["cool"] = 60.0
	var id: int = G.clues.new_track()
	var back := -aim.normalized()
	for k in 8:
		var q := best + back * (0.8 + k * 1.6)
		G.clues.add_footprint(q.x, q.y, atan2(-back.x, -back.y), 1.0 if k % 2 == 0 else -1.0, id)
	G.items._capturing = true
	var tex: ImageTexture = await G.items.render_cam(o, 36.0) # enger Ausschnitt: der Wagen soll zu erkennen sein
	G.items._capturing = false
	var lbl := G.L("Wildkamera %d – Tag %d, %s", "Trail camera %d – day %d, %s") % [o["num"], G.day, G.fmt_time(G.time)]
	G.items.cam_shots.push_front({"tex": tex, "label": lbl})
	G.hud.show_cam_shot(tex, G.L("WILDKAMERA %d · %s", "TRAIL CAM %d · %s") % [o["num"], G.fmt_time(G.time)])
	Sfx.beep()
	G.hud.say(G.L("Kamera %d hat ausgelöst. Das … das ist mein Camp." % o["num"], "Camera %d went off. That … that's my camp." % o["num"]))
	G.hud.say(G.L("Dort habe ich sie nicht aufgestellt.", "That's not where I put it."))

# ---------------- Kreis ums Camp ----------------
func _make_circle() -> void:
	var id: int = G.clues.new_track()
	var a := randf() * TAU
	var n := 128
	for i in n:
		a += TAU / n
		var r: float = G.CAMP_SAFE_R + 2.5 + sin(a * 3.0) * 1.2
		var q := G.CAMP + Vector2(sin(a), cos(a)) * r
		G.clues.add_footprint(q.x, q.y, a - PI / 2, 1.0 if i % 2 == 0 else -1.0, id)
	circle = {"day": G.day + (1 if fmod(G.time, 24.0) > 12.0 else 0)}

func _update_circle() -> void:
	if circle.is_empty() or G.day < int(circle["day"]):
		return
	var d := Vector2(G.player.global_position.x - G.CAMP.x, G.player.global_position.z - G.CAMP.y).length()
	if absf(d - G.CAMP_SAFE_R - 2.5) < 2.5:
		circle = {}
		G.hud.say(G.L("Abdrücke. Sie führen einmal rund um das Camp. Und noch einmal.", "Prints. They go all the way around the camp. And around again."))
		G.hud.say(G.L("Es ist die ganze Nacht im Kreis gelaufen. Genau dort, wo das Licht aufhört.", "It walked in circles all night. Right where the light ends."))

## Lampe am Waldrand blinkt SOS – wie Edwins Lampe. Wer hingeht, findet nur große Abdrücke; nach 2 min geht sie aus.
func _start_sos(p: Vector3) -> void:
	if is_instance_valid(_sos):
		_sos.queue_free()
	_sos = Node3D.new()
	add_child(_sos)
	_sos.global_position = p
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	bulb.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.95, 0.78)
	m.disable_fog = true # das Signal soll durch den Nebel blinken
	bulb.material_override = m
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sos.add_child(bulb)
	var l := OmniLight3D.new()
	l.omni_range = 7.0
	l.light_energy = 1.6
	l.light_color = Color(1.0, 0.92, 0.75)
	_sos.add_child(l)
	_sos_t = 0.0
	_sos_track = G.clues.new_track()
	G.note(G.L("Am Waldrand blinkt eine Lampe. Kurz, kurz, kurz – lang, lang, lang – kurz, kurz, kurz.", "A lamp is blinking at the forest edge. Short, short, short – long, long, long – short, short, short."), 8, true)

func _update_sos(dt: float) -> void:
	if not is_instance_valid(_sos):
		return
	_sos_t += dt
	var cyc := 0.0
	for d in SOS:
		cyc += d
	var t := fmod(_sos_t, cyc)
	var on := false
	for i in SOS.size():
		if t < SOS[i]:
			on = i % 2 == 0
			break
		t -= SOS[i]
	_sos.visible = on
	var p: Vector3 = _sos.global_position
	var near := G.player.global_position.distance_to(p) < 22.0
	if near or _sos_t > 120.0:
		# aus – und wo die Lampe war, nur Abdrücke, die in den Wald führen
		var a := randf() * TAU
		for k in 4:
			var q := p + Vector3(sin(a), 0, cos(a)) * (k * 1.6)
			G.clues.add_footprint(q.x, q.z, a, 1.0 if k % 2 == 0 else -1.0, _sos_track)
		_sos.queue_free()
		_sos = null
		if near:
			G.hud.say(G.L("Aus. Niemand da. Nur Abdrücke – barfuß, viel zu groß.", "Gone dark. No one here. Only prints – barefoot, far too big."))

func to_save() -> Dictionary:
	return {"task": task, "task_day": task_day, "night_done": night_done, "seen": seen_kinds, "kinds": task_kinds}

func from_save(d: Dictionary) -> void:
	task = d.get("task", {})
	task_day = d.get("task_day", 1)
	night_done = d.get("night_done", 0)
	seen_kinds = d.get("seen", [])
	task_kinds = d.get("kinds", [])
	_build_task()
