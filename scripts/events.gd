extends Node
## Mittelteil: Funk-Tagesaufträge von George (ab Tag 2 morgens) und Zufallsereignisse nachts. Port von events.js.
## Aufträge: Riss ansehen · Sichtung prüfen (frische Spur) · Wildkamera an einem Wechsel. Erledigt = +3 Beweise, +5 Patronen.

var task := {} # {kind, x, z, day, track, done}
var task_day := 1
var night_done := 0
var night_at := -99.0 # -99 = noch nicht gewürfelt, -1 = diese Nacht nichts
var seen_kinds: Array = [] # schon gelaufene Nachtereignisse (erst alle anderen, dann Wiederholungen)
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
	if G.flow and G.flow.scripted(): # Tag 1, Nacht 1 und Tag 2 erzählt die Regie
		return
	var h := fmod(G.time, 24.0)
	if G.day >= 2 and task_day < G.day and h >= 8.0 and h < 12.0:
		new_task()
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
		if s != Vector2.INF and Vector2(s.x - G.lair["x"], s.y - G.lair["z"]).length() > 90.0:
			return s
	return Vector2.INF

func new_task(kind := "") -> void:
	if kind == "":
		kind = ["kadaver", "sichtung", "kamera"].pick_random()
	var s := _spot()
	if s == Vector2.INF:
		return
	var T := {"kind": kind, "x": s.x, "z": s.y, "day": G.day, "done": false}
	if kind == "kadaver":
		G.clues.add_carcass(s.x, s.y, false)
	if kind == "sichtung":
		T["track"] = G.clues.next_track
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		G.clues.walk_trail(s.x, s.y, randf() * TAU, 26, rng)
	task = T
	task_day = G.day
	var dx := s.x - G.CAMP.x
	var dz := s.y - G.CAMP.y
	var dir := dir_word(G.compass_name(rad_to_deg(atan2(dx, -dz))))
	var m := int(round(Vector2(dx, dz).length() / 50.0)) * 50
	var msg := ""
	match kind:
		"kadaver": msg = G.L("»George an Camp. Ein Jäger hat %d Meter %s vom Camp ein gerissenes Reh gefunden. So was hat er noch nie gesehen. Schauen Sie es sich an und machen Sie Fotos. Ende.«" % [m, dir], "“George to camp. A hunter found a torn-apart deer %d metres %s of the camp. Says he's never seen anything like it. Go take a look and take photos. Over.”" % [m, dir])
		"sichtung": msg = G.L("»George hier. Zwei Wanderer haben letzte Nacht %d Meter %s vom Camp etwas Großes gesehen. Aufrecht, sagen sie. Prüfen Sie, ob es Spuren gibt. Ende.«" % [m, dir], "“George here. Two hikers saw something big last night, %d metres %s of the camp. Upright, they say. Check whether there are tracks. Over.”" % [m, dir])
		_: msg = G.L("»George. %d Meter %s vom Camp gibt es einen alten Wildwechsel. Stellen Sie dort eine Wildkamera auf, dann sehen wir mehr. Ende.«" % [m, dir], "“George. There's an old game trail %d metres %s of the camp. Set up a trail camera there, then we'll see more. Over.”" % [m, dir])
	Sfx.squelch()
	Sfx.radio_voice(minf(4.5, 1.2 + msg.length() / 45.0))
	G.note(G.L("Funk: %s (Ort auf der Karte [M] als ! markiert)" % msg, "Radio: %s (spot marked on the map [M] with !)" % msg), 14, true)

func _is_done() -> bool:
	var T := task
	match T["kind"]:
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
	G.note(G.L("Funk: »Gute Arbeit, das hilft uns weiter. In der Kiste liegen fünf Patronen extra für Sie. Ende.« (+5 Patronen)", "Radio: “Good work, that helps us. There are five extra rounds for you in the crate. Over.” (+5 rounds)"), 8)
	var done := {"kadaver": G.L("Riss fotografiert", "kill photographed"), "sichtung": G.L("Spur der Sichtung fotografiert", "sighting tracks photographed"), "kamera": G.L("Wildkamera am Wechsel aufgestellt", "trail camera set up at the game trail")}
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
	return {"task": task, "task_day": task_day, "night_done": night_done, "seen": seen_kinds}

func from_save(d: Dictionary) -> void:
	task = d.get("task", {})
	task_day = d.get("task_day", 1)
	night_done = d.get("night_done", 0)
	seen_kinds = d.get("seen", [])
