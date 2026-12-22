extends "res://scripts/creature_body.gd"
## KI des Biests (aus creature.js): Zustände rest, roam, stalk, freeze, charge, throw, leave, flee, investigate,
## bait, hunt, feed, sabotage, lurk (unter dem Hochsitz), roof (auf dem Bauwagen), window (am Fenster), dayhunt (tags, nach einem Beweis), trapped, scare, search, stagger, recover, bluff, dead.
## Aufmerksamkeit (aware, lkp): es weiß nur, was es sieht, hört und riecht (senses.gd); verliert es den Spieler, sucht es die Gegend ab.
##  Eskalationsphasen 0–3 über Beweise und Nächte.

const BAL := {
	"evidence_phase": [8, 18, 30],
	"rest_regen": 0.6,
	"charge_cooldown": [25.0, 22.0, 20.0, 18.0],
	"rock_damage": 18.0,
	"rock_radius": 0.85,
}

var max_hp := 320.0
var hp := 320.0
var alive := true
var heading := 0.0
var phase := 0
var anger := 0
var encounter_dmg := 0.0
var event_timer := 50.0
var seen_check := 0.0
var last_seen := -99.0
var last_ate := -999.0
var last_strike := -99.0
var door_bangs := 0 # Schläge gegen den Bauwagen (ab Phase 3 bricht die Tür beim dritten)
var stuck_t := 0.0
var prog_d := -1.0
var via := {}
var detour := 0
var pending_knock := {}
var track_id := 0
var state := "rest"
var state_time := 0.0
var data := {}
var step_acc := 0.0
var side := 1
var snd_timer := 5.0
var eat := 0.0
var rocks: Array = [] # fliegende Steine {node, vel}
var bleed := 0.0
var frenzy_left := 0 # Raserei (Hinterhalt): weitere Angriffe ohne Pause, bis aufgebraucht, Camp, Fackel oder Flucht
var frenzy_on := false
var wound := 0
var aware := 0.0 # 0 = ahnungslos … 1 = weiß genau, wo der Spieler ist
var lkp := Vector3.INF # letzte bekannte Stelle des Spielers
var stag := 0.0 # aufgestauter Trefferschock
var stag_cool := 0.0
var limbs := {"legs": 0.0, "arm": 0.0, "head": 0.0} # Schaden je Körperteil
var last_stand := false # an der Höhle in die Enge getrieben: flieht nicht mehr
var _told := {} # einmalige Gedanken zum Kampf
var _ray: PhysicsRayQueryParameters3D

func _ready() -> void:
	build_body()
	var l := G.lair
	global_position = Vector3(l["x"], Terrain.height_at(l["x"], l["z"]), l["z"])
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = 2
	G.creature = self
	G.evidence_added.connect(func(_t: String, _p: int): _provoke())

func pos() -> Vector3:
	return global_position

func distance_to_player() -> float:
	var p := G.player.global_position
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

func set_state(s: String, d := {}) -> void:
	if s in ["stalk", "charge"] and not state in ["search", "stalk"]: # wer angeschlichen oder angegriffen wird, wurde bemerkt
		aware = maxf(aware, 0.7)
		if G.player:
			lkp = G.player.global_position
	if s in ["leave", "flee", "trapped", "dead", "rest", "roam", "script"]:
		frenzy_on = false
		frenzy_left = 0
	state = s
	state_time = 0.0
	data = d
	if s != "watch" and s != "script":
		peer = 0.0
	if s in ["roam", "stalk", "leave", "flee", "charge", "investigate", "watch", "search"] and G.clues:
		track_id = G.clues.new_track()
	if is_instance_valid(G.runlog):
		G.runlog.on_state(s, distance_to_player())

## Sichtlinie (Stämme, Gebäude, Felsen auf Ebene 2)
func line_blocked(a: Vector3, b: Vector3) -> bool:
	_ray.from = a
	_ray.to = b
	if get_world_3d().direct_space_state.intersect_ray(_ray).is_empty():
		return false
	# durch die Fenster des Bauwagens sieht man hindurch – in beide Richtungen
	var cb = G.camp.cabin if G.camp else null
	if cb == null:
		return true
	var inside := a if cb.in_cabin(a) else (b if cb.in_cabin(b) else Vector3.INF)
	if inside == Vector3.INF:
		return true
	var other := b if inside == a else a
	var gap: Vector3 = cb.through_window(inside, other)
	if gap == Vector3.INF:
		return true
	_ray.from = gap
	_ray.to = other
	return not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()

## Ist es von origin aus in Blickrichtung dir sichtbar (Licht nötig, nachts genügen die Augen)?
func visibility_from(origin: Vector3, dir: Vector3, cone_deg := 30.0, for_photo := false) -> Dictionary:
	var res := {"visible": false, "dist": 1e9, "eyes": false, "lamp": false} # lamp: der Lichtkegel trifft es (nachts)
	if not alive and not for_photo:
		return res
	var cosv := cos(deg_to_rad(cone_deg))
	var nf := G.night_factor()
	var wk: float = G.weather.sight_k() if G.weather and G.weather.has_method("sight_k") else 1.0
	for m in [head_marker, chest_marker]:
		var p: Vector3 = m.global_position
		var to := p - origin
		var d := to.length()
		res["dist"] = minf(res["dist"], d)
		var dot := to.dot(dir) / d
		if dot < cosv or d > 160.0 * wk:
			continue
		var flash_lit: bool = G.player.flash_on and dot > 0.9 and d < 55.0
		var flare_lit: bool = G.items != null and G.items.has_method("near_flare") and G.items.near_flare(global_position, 16.0)
		var photo_lit := for_photo and d < 26.0
		var day_lit: bool = (G.sky.day > 0.3 or G.sky.flash > 0.3) and d < 140.0 * wk
		var lit: bool = day_lit or flash_lit or flare_lit or photo_lit or d < 8.0
		var eyes_v := nf > 0.5 and d < 70.0
		if not lit and not eyes_v:
			continue
		if line_blocked(origin, p):
			continue
		if lit:
			res["visible"] = true
		if eyes_v:
			res["eyes"] = true
		if flash_lit and not day_lit:
			res["lamp"] = true
	return res

func player_sees() -> bool:
	var v := visibility_from(G.player.eye_pos(), G.player.look_dir(), 30.0)
	seen_by_lamp = v["lamp"] # der Lichtkegel trifft es
	return v["visible"] or v["eyes"]

# ---------- Lichtkegel der Taschenlampe (LICHT.md, Spielidee) ----------
# Licht verrät: nachts sieht es die Lampe von weit her (Wald und Nebel dämpfen, im Kegel auf sich gerichtet viel eher)
# und kommt nachsehen; ausgeschaltet findet es den Spieler nur über Lärm und seine Streifzüge.
# Licht blendet: im Kegel erwischt weicht es in Phase 0–1 immer zurück; ab Phase 2 reizt es das Licht nur.
# Kegel meiden: beim Anschleichen (Phase 0–2) bleibt es außerhalb des Lichtkegels.
const LAMP_SEEN_R := 150.0 # so weit sieht es eine Lampe nachts
const LAMP_DRAW := 0.035 # Grundchance je Sekunde (nah), dass es der Lampe nachgeht
var seen_by_lamp := false
var _lamp_noted := {} # einmalige Gedanken: "flinch", "anger"

## Leuchtet die Lampe gerade? (draußen, nachts, nicht im sicheren Camp)
func lamp_shows() -> bool:
	var pl = G.player
	return pl.flash_on and G.night_factor() > 0.5 and not pl.in_cabin and not (pl.in_camp and camp_safe())

## Wie stark zieht die Lampe es gerade an (0 = gar nicht); zeigt der Kegel zu ihm hin, deutlich mehr
func lamp_pull(pd: float) -> float:
	if not lamp_shows():
		return 0.0
	var wk: float = G.weather.sight_k() if G.weather and G.weather.has_method("sight_k") else 1.0
	var r := LAMP_SEEN_R * wk * (1.0 + 0.3 * _lv("lamp"))
	if pd > r:
		return 0.0
	var to := (global_position - G.player.global_position)
	to.y = 0.0
	var ld: Vector3 = G.player.look_dir()
	ld.y = 0.0
	var aim := ld.normalized().dot(to.normalized()) if to.length() > 0.1 else 0.0
	return (1.0 - pd / r) * (3.0 if aim > 0.8 else 1.0)

func _lamp_say(key: String, text: String) -> void:
	if _lamp_noted.has(key) or G.hud == null:
		return
	_lamp_noted[key] = true
	get_tree().create_timer(1.6).timeout.connect(func(): G.hud.say(text))

## Schützt das Camp? Nur solange das Feuer brennt und es noch nicht in Phase 3 ist
func camp_safe() -> bool:
	return phase < 3 and (G.camp == null or G.camp.fuel > 0.0)

func can_charge() -> bool:
	if frenzy_on:
		return true
	return G.clock - last_strike > BAL["charge_cooldown"][phase] * float(G.D["cool"])

func compute_phase() -> void:
	var off: int = G.D["phase"]
	var th: Array = BAL["evidence_phase"].map(func(v): return maxi(3, v + off))
	var e := G.evidence
	var ep := 3 if e >= th[2] else (2 if e >= th[1] else (1 if e >= th[0] else 0))
	ep = mini(ep, G.nights)
	var np := clampi(G.nights - int(G.D.get("night_lag", 1)), 0, 3)
	var p := mini(3, maxi(maxi(ep, np), anger))
	if p > phase:
		var msg := ["",
			G.L("Du spürst, dass du beobachtet wirst. Es weiß jetzt, dass du hier bist.", "You feel watched. It knows you're here now."),
			G.L("Es wird mutiger. Es kommt näher, als dir lieb ist.", "It's getting bolder. It comes closer than you'd like."),
			G.L("Es jagt dich. Nicht einmal das Lagerfeuer hält es noch fern.", "It is hunting you. Not even the campfire keeps it away anymore.")]
		G.note(msg[p], 8, true)
	phase = p

func random_point_around(cx: float, cz: float, rmin: float, rmax: float) -> Vector3:
	for i in 30:
		var a := randf() * TAU
		var r := randf_range(rmin, rmax)
		var x := cx + sin(a) * r
		var z := cz + cos(a) * r
		if absf(x) > G.HALF - 25.0 or absf(z) > G.HALF - 25.0:
			continue
		if Terrain.water_depth(x, z) > 0.2:
			continue
		if Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < G.CAMP_SAFE_R + 10.0:
			continue
		return Vector3(x, 0, z)
	return Vector3(G.lair["x"], 0, G.lair["z"])

func face_player(dt: float) -> void:
	var p := G.player.global_position
	var desired := atan2(-(p.x - global_position.x), -(p.z - global_position.z))
	heading += clampf(G.angle_diff(heading, desired), -4.0 * dt, 4.0 * dt)
	cur_speed = 0.0

## Wegpunkt um ein Hindernis: am See entlang des Ufers, sonst seitlich
func detour_point(tx: float, tz: float) -> Dictionary:
	var L := G.LAKE
	var R := L.z * 1.9 + 18.0
	var p := global_position
	var a0 := atan2(p.x - L.x, p.z - L.y)
	if Vector2(p.x - L.x, p.z - L.y).length() < R + 25.0:
		var at := atan2(tx - L.x, tz - L.y)
		var s := 1.0 if G.angle_diff(a0, at) >= 0.0 else -1.0
		var a := a0 + s * 0.9
		return {"x": L.x + sin(a) * R, "z": L.y + cos(a) * R, "t": G.clock + 25.0}
	var h := heading + (1.0 if randf() < 0.5 else -1.0) * PI * 0.5
	return {"x": p.x - sin(h) * 18.0, "z": p.z - cos(h) * 18.0, "t": G.clock + 12.0}

func move_to(tx: float, tz: float, speed: float, dt: float, avoid_camp := true) -> float:
	if limbs["legs"] >= LIMB["legs"]:
		speed *= 0.76 # lahmes Bein
	var p := global_position
	var dist := Vector2(tx - p.x, tz - p.z).length()
	if dist < 0.3:
		cur_speed = 0.0
		return dist
	if not via.is_empty():
		if Vector2(via["x"] - p.x, via["z"] - p.z).length() < 6.0 or via["t"] < G.clock:
			via = {}
		else:
			tx = via["x"]
			tz = via["z"]
	var v := Vector2(tx - p.x, tz - p.z).normalized()
	# Stämmen ausweichen
	if G.world and G.world.forest:
		for c in G.world.forest.query(p.x, p.z, 4.0):
			var o := Vector2(p.x - c.x, p.z - c.y)
			var d := o.length()
			var fwd := -o.dot(v)
			if d < 3.0 + c.z and fwd > 0.0 and d > 0.01:
				v += o / d * (1.0 - d / (3.0 + c.z)) * 1.2
	var desired := atan2(-v.x, -v.y)
	# Wasser umgehen
	var wet := func(hh: float) -> bool: return Terrain.water_depth(p.x - sin(hh) * 4.0, p.z - cos(hh) * 4.0) > 0.4
	if wet.call(desired):
		if detour == 0:
			detour = 1 if randf() < 0.5 else -1
		var found := false
		for k in range(1, 9):
			if found:
				break
			for s in [detour, -detour]:
				var hh: float = desired + s * k * 0.35
				if not wet.call(hh):
					desired = hh
					detour = s
					found = true
					break
	elif randf() < dt * 0.2:
		detour = 0
	var rate := 5.0 if speed > 5.0 else 3.0
	heading += clampf(G.angle_diff(heading, desired), -rate * dt, rate * dt)
	var step := minf(speed * dt, dist)
	var nx := p.x - sin(heading) * step
	var nz := p.z - cos(heading) * step
	if Terrain.water_depth(nx, nz) > 0.9:
		nx = p.x
		nz = p.z
		heading += (detour if detour != 0 else 1) * 0.3
	if avoid_camp and camp_safe():
		var cv := Vector2(nx - G.CAMP.x, nz - G.CAMP.y)
		var R := G.CAMP_SAFE_R + 6.0
		if cv.length() < R:
			cv = cv.normalized() * R
			nx = G.CAMP.x + cv.x
			nz = G.CAMP.y + cv.y
	var lim := G.HALF - 10.0
	nx = clampf(nx, -lim, lim)
	nz = clampf(nz, -lim, lim)
	global_position = Vector3(nx, Terrain.height_at(nx, nz), nz)
	var moved := Vector2(nx - p.x, nz - p.z).length()
	cur_speed = moved / maxf(dt, 0.0001)
	# Feststecken erkennen -> Umweg
	if via.is_empty() and dist > 6.0 and speed > 1.0 and state != "stalk" and state != "charge":
		stuck_t += dt
		if prog_d < 0.0:
			prog_d = dist
		if stuck_t > 3.0:
			if prog_d - dist < speed * 0.6:
				via = detour_point(tx, tz)
			stuck_t = 0.0
			prog_d = -1.0
	else:
		stuck_t = 0.0
		prog_d = -1.0
	# Spuren + Schritte
	step_acc += moved
	var stride := 2.3 if speed > 6.0 else 1.5
	if step_acc > stride:
		step_acc = 0.0
		side = -side
		if G.clues and G.clues.has_method("add_footprint"):
			G.clues.add_footprint(nx, nz, heading, side, track_id)
		if distance_to_player() < 55.0:
			Sfx.thump(global_position, clampf(speed / 7.0, 0.25, 1.2))
	return dist

func on_seen() -> void:
	# Es hat den Spieler noch nicht bemerkt: man sieht es, es sieht einen nicht. Versteckt bleiben und beobachten.
	if not seen_by_lamp and not frenzy_on and aware < 0.25 and distance_to_player() > 9.0 and state in ["roam", "investigate", "bait", "hunt"] and G.senses and G.senses.visib < 0.45:
		last_seen = G.clock
		if G.clock - _spied > 60.0:
			G.stats["sightings"] += 1
			Sfx.hush(6.0)
			_think("spied", G.L("Da ist es. Es hat mich nicht bemerkt. Unten bleiben, Lampe aus.", "There it is. It hasn't noticed me. Stay low, lamp off."))
		_spied = G.clock
		return
	last_seen = G.clock
	Sfx.sting()
	G.stats["sightings"] += 1
	var nxt := ""
	var lamp := seen_by_lamp and not frenzy_on
	if lamp and phase <= 1 and _lv("lamp") < 2:
		# geblendet: zuckt weg und verschwindet
		Sfx.growl(global_position)
		_lamp_say("flinch", G.L("Es ist vor dem Licht zurückgewichen. Die Lampe hält es auf Abstand. Noch.", "It flinched away from the light. The lamp keeps it at bay. For now."))
		set_state("freeze", {"t": 0.45, "next": "leave"})
		return
	match phase:
		0: nxt = "leave"
		1: nxt = "leave" if randf() < 0.45 else ("bluff" if randf() < 0.6 else "throw")
		2: nxt = ("charge" if randf() < 0.75 else "bluff") if randf() < 0.6 else ("throw" if randf() < 0.5 else "leave")
		_: nxt = "charge" if randf() < 0.8 else "throw"
	if lamp and phase >= 2 and nxt != "charge" and randf() < 0.5:
		nxt = "charge" # das Licht reizt es nur noch
		_lamp_say("anger", G.L("Das Licht hält es nicht mehr auf. Es macht es wütend.", "The light doesn't stop it anymore. It makes it angry."))
	if G.player.in_camp and camp_safe() and nxt == "charge":
		nxt = "throw"
	if frenzy_on:
		nxt = "charge"
	if nxt == "bluff" and (G.player.in_camp and camp_safe() or G.player.in_cabin or G.player.elevated):
		nxt = "leave"
	if nxt == "charge" and not can_charge():
		nxt = "throw" if randf() < 0.5 else "leave"
	if nxt == "throw" and not can_throw():
		nxt = "leave"
	set_state("freeze", {"t": 0.7 if phase >= 2 else 1.3, "next": nxt})

func on_photographed(dist: float) -> void:
	if not alive or state in ["charge", "flee", "trapped", "dead"]:
		return
	if phase >= 2 and dist < 35.0 and randf() < 0.5 and can_charge():
		set_state("charge")
	elif phase == 0 and state != "freeze":
		set_state("leave")

## Geräusch gehört (Schuss, Klopfen, Lockruf)
func hear_noise(p: Vector3, radius: float, kind := "") -> void:
	if not alive or state in ["charge", "flee", "trapped", "freeze", "dead", "rest", "bluff", "stagger", "recover", "script"]:
		return
	if Vector2(p.x - global_position.x, p.z - global_position.z).length() > radius:
		return
	if kind == "shot" and phase >= 2 and can_charge() and distance_to_player() < 120.0:
		roar()
		set_state("charge")
		return
	set_state("investigate", {"x": p.x, "z": p.z})

func take_damage(dmg: float, part := "chest", _point := Vector3.ZERO) -> void:
	if not alive:
		return
	if state in ["recover", "stagger"]:
		dmg *= 1.5 # aus dem Tritt: jetzt sitzt jeder Schuss
	aware = 1.0
	lkp = G.player.global_position
	_hurt_limb(part, dmg)
	stag += dmg
	hp -= dmg
	if is_instance_valid(G.runlog):
		G.runlog.on_hit(part, dmg)
	encounter_dmg += dmg
	G.stats["hits"] += 1
	wound += 1
	bleed = minf(1.0, bleed + dmg / 60.0)
	Sfx.creature_pain(global_position)
	if hp <= 0.0:
		die()
		return
	anger = mini(3, anger + (1 if dmg > 40.0 else 0))
	if state == "trapped": # im Fangeisen: brüllt und zerrt, kommt aber erst nach der Haltezeit los
		if randf() < 0.5:
			roar()
		return
	if _lair_fight():
		return
	if encounter_dmg > max_hp * 0.3 and Vector2(global_position.x - G.lair["x"], global_position.z - G.lair["z"]).length() > 40.0:
		G.note(G.L("Es flieht! Es blutet... die Spur führt zurück zu seinem Versteck.", "It's fleeing! It's bleeding... the trail leads back to its hiding place."), 7, true)
		set_state("flee")
	elif stag >= STAGGER and stag_cool <= 0.0:
		_stagger()
	elif not state in ["charge", "stagger", "recover"] and can_charge():
		roar()
		set_state("charge")

func die() -> void:
	alive = false
	state = "dead"
	death_t = 0.0
	Sfx.roar(global_position)
	get_tree().create_timer(1.8).timeout.connect(func(): Sfx.death_howl(global_position))
	if G.main:
		get_tree().create_timer(6.0).timeout.connect(func(): G.main.end_game(true, "kill"))

func _process(dt: float) -> void:
	if not G.running or G.paused:
		animate(0.0, alive)
		return
	compute_phase()
	state_time += dt
	stag = maxf(0.0, stag - dt * 14.0)
	stag_cool = maxf(0.0, stag_cool - dt)
	if alive:
		think(dt)
	rotation.y = heading
	look_target = G.player.eye_pos() if state in ["stalk", "freeze", "charge", "bluff", "throw", "scare", "watch", "recover", "lurk", "roof"] or (state == "script" and data.get("tense", false)) else Vector3.INF
	animate(dt, alive)
	_update_rocks(dt)
	_ambience(dt)

func think(dt: float) -> void:
	if state == "script": # Story-Regie bewegt es selbst (story_flow.gd)
		return
	_answer_knock(dt)
	if state != "trapped":
		for o in G.placed:
			if o.get("type") == "trap" and o.get("armed") and Vector2(o["pos"].x - global_position.x, o["pos"].z - global_position.z).length() < 1.5:
				trapped(o)
				return
	var pd := distance_to_player()
	var night := G.night_factor()
	var pp := G.player.global_position
	_sense(dt, pd)
	# Leuchtfackeln meidet es
	if not state in ["flee", "trapped", "rest", "leave", "dead", "script", "stagger", "recover", "roof", "window"] and G.items and G.items.has_method("near_flare") and G.items.near_flare(global_position, _flare_r()):
		if G.habits:
			G.habits.learn("flare", 0.7)
		set_state("leave", {"from_flare": true})
		Sfx.growl(global_position)
	# gesehen werden?
	seen_check -= dt
	if seen_check <= 0.0 and state in ["stalk", "roam", "investigate", "bait", "hunt", "sabotage"]:
		seen_check = 0.2
		if pd < 90.0 and G.clock - last_seen > 6.0 and player_sees():
			on_seen()
			return
	if night <= 0.4 and state in ["rest", "roam"]:
		_day_watch(dt, pd)
		if state == "watch":
			return
	match state:
		"rest": _s_rest(dt, pd, night)
		"roam": _s_roam(dt, pd, night)
		"stalk": _s_stalk(dt, pd)
		"freeze":
			face_player(dt)
			if state_time > data["t"]:
				if data["next"] == "charge":
					roar()
				set_state(data["next"])
		"charge": _s_charge(dt, pd)
		"bluff": _s_bluff(dt, pd)
		"search": _s_search(dt, pd)
		"recover": _s_recover(dt)
		"stagger": _s_stagger(dt)
		"throw": _s_throw(dt, pd)
		"leave":
			if not data.has("tx"):
				var dv := Vector2(global_position.x - pp.x, global_position.z - pp.z).normalized()
				var p := random_point_around(global_position.x + dv.x * 120.0, global_position.z + dv.y * 120.0, 0.0, 30.0)
				data["tx"] = p.x
				data["tz"] = p.z
				if randf() < 0.5:
					Sfx.snap(global_position, 1.0)
			move_to(data["tx"], data["tz"], 7.5, dt)
			if randf() < dt * 0.6 and pd < 60.0:
				Sfx.snap(global_position, 0.8)
			if pd > 110.0 or state_time > 25.0:
				encounter_dmg = 0.0
				event_timer = randf_range(25.0, 45.0)
				if randf() < 0.5 and night > 0.5:
					Sfx.howl(global_position, randf_range(0.9, 1.1))
				set_state("roam")
		"flee":
			var l := G.lair
			if state_time < 0.05:
				Sfx.howl(global_position, 1.25)
			var d := move_to(l["x"], l["z"], 10.0, dt, false)
			if d < 3.0:
				encounter_dmg = 0.0
				set_state("rest")
		"investigate":
			var d := move_to(data["x"], data["z"], 4.2, dt)
			if night > 0.5 and pd < 50.0 and aware > 0.35:
				set_state("stalk", {"timer": randf_range(20, 40), "offset": randf_range(-0.9, 0.9), "dist": 40.0})
			elif d < 3.0 and night > 0.5: # am Ort des Geräuschs: absuchen
				lkp = Vector3(data["x"], 0, data["z"])
				set_state("search")
			elif d < 3.0 or state_time > 50.0:
				cur_speed = 0.0
				if state_time > 8.0 or d >= 3.0:
					set_state("roam")
		"bait": _s_bait(dt)
		"sabotage": _s_sabotage(dt)
		"watch": _s_watch(dt, pd)
		"trapped": _s_trapped(dt)
		"lurk": _s_lurk(dt, pd)
		"roof": _s_roof(dt)
		"window": _s_window(dt)
		"dayhunt": _s_dayhunt(dt, pd)
		"scare":
			if get_parent().has_node("Scares"):
				get_parent().get_node("Scares").update_scare(self, dt)
			else:
				set_state("roam")

func _s_rest(dt: float, pd: float, night: float) -> void:
	cur_speed = 0.0
	var burned: bool = G.hunt != null and G.hunt.get("nest_burned") == true
	if not burned:
		hp = minf(max_hp, hp + dt * BAL["rest_regen"])
		for l in limbs: # im Nest heilen auch die Glieder (ein gebrochenes Geweih nicht)
			if l != "head" and limbs[l] > 0.0:
				limbs[l] = maxf(0.0, limbs[l] - dt * 0.25)
		apply_limbs()
	if pd < 28.0:
		if _lair_fight():
			return
		roar()
		set_state("charge" if phase >= 1 else "leave")
		return
	if night > 0.4 and hp > max_hp * 0.55 and state_time > 15.0:
		set_state("roam")
	elif night < 0.4 and hp > max_hp * 0.8 and state_time > 30.0 and randf() < dt * 0.01:
		set_state("roam")

func _s_roam(dt: float, pd: float, night: float) -> void:
	var pp := G.player.global_position
	if not data.has("target") or state_time > 70.0:
		var t: Vector3
		if night > 0.4:
			t = random_point_around(pp.x, pp.z, 60.0, 140.0)
		else:
			t = random_point_around(global_position.x, global_position.z, 60.0, 160.0)
			if Vector2(t.x - pp.x, t.z - pp.z).length() < (150.0 if phase < 2 else 90.0): # ab Phase 2 bleibt es auch tags in der Nähe
				t = random_point_around(G.lair["x"], G.lair["z"], 20.0, 120.0)
		data["target"] = t
		state_time = 0.0
	var tg: Vector3 = data["target"]
	var d := move_to(tg.x, tg.z, 2.8 if night > 0.4 else 2.3, dt)
	if d < 3.0:
		data.erase("target")
	# frisches Fleisch lockt schon in der Dämmerung
	if night > 0.2 and G.clock - last_ate > 45.0:
		for o in G.placed:
			if o.get("type") == "bait" and o.get("strong") and not o.get("eaten") and Vector2(o["pos"].x - global_position.x, o["pos"].z - global_position.z).length() < 520.0:
				set_state("bait", {"bait": o})
				return
	if night <= 0.4:
		if pd < (90.0 if phase < 2 else 50.0):
			set_state("leave")
		elif fmod(G.time, 24.0) > 7.0 and fmod(G.time, 24.0) < 16.0 and state_time > 50.0 and randf() < dt * 0.05:
			set_state("flee")
		return
	if G.player.in_cabin and G.clock - last_siege < 170.0:
		return
	if G.clock - last_ate > 120.0:
		for o in G.placed:
			if o.get("type") == "bait" and not o.get("eaten") and Vector2(o["pos"].x - global_position.x, o["pos"].z - global_position.z).length() < 280.0:
				set_state("bait", {"bait": o})
				return
	# Lärm: wer nachts rennt, wird gehört; geduckt kommt es seltener auf einen zu
	var pl = G.player
	if pl.noise >= 0.95 and pd < 75.0 and randf() < dt * 0.5:
		set_state("investigate", {"x": pl.global_position.x, "z": pl.global_position.z})
		return
	# Licht: eine Lampe im dunklen Wald sieht es von weit her und kommt nachsehen (nicht genau dorthin)
	var lp := lamp_pull(pd)
	if lp > 0.0 and randf() < dt * LAMP_DRAW * lp:
		set_state("investigate", {"x": pl.global_position.x + randf_range(-12, 12), "z": pl.global_position.z + randf_range(-12, 12), "lamp": true})
		return
	# Geruch: in der Fahne des Spielers folgt es ihr
	if G.senses and randf() < dt * 0.4 * float(G.senses.smell(global_position)):
		_think("scent", G.L("Der Wind weht von mir weg, genau dorthin. Es kann mich riechen.", "The wind is blowing away from me, right that way. It can smell me."))
		set_state("investigate", {"x": pl.global_position.x + randf_range(-8, 8), "z": pl.global_position.z + randf_range(-8, 8)})
		return
	event_timer -= dt
	if event_timer <= 0.0:
		event_timer = [75.0, 55.0, 40.0, 30.0][phase] * randf_range(0.7, 1.3) * (1.6 if pl.crouching else 1.0) * (1.0 if lamp_shows() else 1.25) # geduckt und im Dunkeln seltener
		if pd > 300.0:
			return
		if pd < 200.0 and randf() < 0.35 and get_parent().has_node("Scares") and get_parent().get_node("Scares").start(self):
			return
		var r := randf()
		if r < 0.16:
			Sfx.howl(global_position, randf_range(0.85, 1.1))
		elif r < 0.27:
			Sfx.knock(global_position + Vector3.UP * 2.0, 2 + randi() % 3)
		elif phase >= 2 and r < 0.47:
			mimic(pd)
		elif _habit_event():
			return
		elif r < 0.62 and _can_sabotage():
			set_state("sabotage")
		elif r < 0.75 and pd < 220.0 and not G.player.in_cabin and _start_watch(false):
			return
		else:
			# meist hinter dem Spieler, manchmal seitlich am Rand des Blickfelds
			set_state("stalk", {"timer": randf_range(25, 50), "offset": randf_range(-0.9, 0.9) if randf() < 0.6 else randf_range(1.2, 1.6) * (1.0 if randf() < 0.5 else -1.0), "dist": 45.0})

func _s_stalk(dt: float, pd: float) -> void:
	var p = G.player
	if not data.has("timer"):
		data["timer"] = randf_range(20, 40)
	if not data.has("dist"):
		data["dist"] = 40.0
	if not data.has("offset"):
		data["offset"] = randf_range(-0.9, 0.9)
	if not data.get("frenzy", false) and _lost(4.0):
		hunch = 0.1
		set_state("search")
		return
	var k := clampf(state_time / data["timer"], 0.0, 1.0)
	var want := lerpf(data["dist"], 18.0, k)
	if randf() < dt * 0.3:
		data["offset"] += randf_range(-0.4, 0.4)
	# außerhalb des Lichtkegels bleiben (offset 0 = hinter dem Spieler, PI = vor ihm im Kegel)
	if p.flash_on and phase < 3 and not data.get("frenzy", false):
		var off_front := G.angle_diff(PI, float(data["offset"])) # Abstand zur Blickrichtung
		if absf(off_front) < 0.75:
			data["offset"] = PI + signf(off_front if off_front != 0.0 else 1.0) * 0.85
	var a: float = p.yaw + data["offset"]
	var pp: Vector3 = p.global_position
	var tx: float = pp.x + sin(a) * want
	var tz: float = pp.z + cos(a) * want
	if camp_safe():
		var cv := Vector2(tx - G.CAMP.x, tz - G.CAMP.y)
		var R := G.CAMP_SAFE_R + 10.0
		if cv.length() < R:
			cv = cv.normalized() * R
			tx = G.CAMP.x + cv.x
			tz = G.CAMP.y + cv.y
	var d2 := Vector2(tx - global_position.x, tz - global_position.z).length()
	move_to(tx, tz, 5.0 if d2 > 15.0 else 2.0, dt)
	hunch = 0.45
	snd_timer -= dt
	if snd_timer <= 0.0:
		snd_timer = randf_range(5, 11)
		if pd < 45.0:
			Sfx.snap(global_position, 0.7)
		if pd < 25.0 and randf() < 0.4:
			Sfx.breath(global_position)
	if pd > 260.0:
		hunch = 0.1
		set_state("roam")
		return
	if state_time > data["timer"] and pd > 70.0:
		hunch = 0.1
		set_state("roam")
		return
	if state_time > data["timer"] and data.get("frenzy", false):
		hunch = 0.1
		if pd < 40.0 and randf() < 0.25 and can_throw():
			set_state("throw")
		else:
			roar()
			set_state("charge")
		return
	if state_time > data["timer"]:
		hunch = 0.1
		var in_camp: bool = p.in_camp and camp_safe()
		var nxt := ""
		match phase:
			0: nxt = "leave"
			1: nxt = "throw" if randf() < 0.4 else ("bluff" if randf() < 0.55 else "leave")
			2: nxt = "charge" if randf() < 0.45 else ("throw" if randf() < 0.6 else "leave")
			_: nxt = "charge" if randf() < 0.65 else ("throw" if randf() < 0.7 else "stalk")
		if in_camp and nxt == "charge":
			nxt = "throw"
		if nxt == "bluff" and (in_camp or p.in_cabin or p.elevated):
			nxt = "leave"
		if nxt == "throw" and not can_throw():
			nxt = "charge" if phase >= 2 else "leave"
		if nxt == "throw" and pd > 45.0:
			nxt = "charge" if phase >= 2 else "leave"
		if in_camp and nxt == "charge":
			nxt = "leave"
		if nxt == "charge" and not can_charge():
			nxt = "throw" if pd < 45.0 else "leave"
		if nxt == "charge":
			roar()
		if nxt == "leave" and randf() < 0.6:
			Sfx.howl(global_position, randf_range(0.9, 1.05))
		if nxt == "stalk":
			set_state("stalk", {"timer": randf_range(15, 30), "offset": randf_range(-1, 1), "dist": 30.0})
		else:
			set_state(nxt)

func _s_charge(dt: float, pd: float) -> void:
	var p = G.player
	if p.in_camp and camp_safe():
		set_state("leave")
		return
	var sp := minf(10.5 if phase >= 3 else 9.5, 4.0 + state_time * 6.0)
	hunch = 0.55
	var pp: Vector3 = p.global_position
	# Spieler im Bauwagen: zu groß für die Tür – es greift hinein oder hämmert gegen den Wagen
	if p.in_cabin and G.camp and G.camp.cabin:
		var door: Vector3 = G.camp.cabin.door_outside
		var dd := move_to(door.x, door.z, sp, dt)
		if dd < 1.6 and not data.has("hit"):
			data["hit"] = true
			last_strike = G.clock
			attack_t = 0.0
			Sfx.swipe(global_position)
			if pd < 3.6 and G.camp.cabin.door_open:
				p.damage(_strike(), global_position)
				last_siege = G.clock # es hat ihn erwischt: Ruhe für ein paar Stunden, statt die ganze Nacht im Minutentakt
				set_state("leave")
				return
			else:
				Sfx.wood_bang(global_position)
				p.shake = maxf(p.shake, 0.9)
				door_bangs += 1
				if phase >= 3 and not G.camp.cabin.door_open and door_bangs >= 3:
					# ab Phase 3 hält die Tür nicht mehr: nach dem dritten Ansturm fliegt sie auf
					door_bangs = 0
					G.camp.toggle_door(true)
					Sfx.crash(global_position)
					G.note(G.L("Die Tür fliegt auf! Es ist direkt davor!", "The door bursts open! It's right outside!"), 6, true)
					set_state("stalk", {"timer": randf_range(5, 8), "offset": randf_range(-0.6, 0.6), "dist": 12.0})
					return
				G.note(G.L("Es hämmert gegen den Wagen! Bleib weg von der Tür.", "It's hammering against the trailer! Stay away from the door.") if phase < 3 or door_bangs < 2 else G.L("Die Tür gibt nach! Noch einmal, und sie bricht auf.", "The door is giving way! Once more and it breaks open."), 5, true)
			if randf() < (0.25 if phase >= 3 else 0.6): # ab Phase 3 kommt es meist gleich wieder
				set_state("leave")
			else:
				set_state("stalk", {"timer": randf_range(14, 24), "offset": randf_range(-1, 1), "dist": 30.0})
		elif state_time > 14.0:
			set_state("leave")
		return
	# Spieler auf dem Hochsitz: es läuft zum Fuß und rüttelt an den Pfosten (beim dritten Mal stürzt er)
	if p.elevated and G.hunt and G.hunt.has_method("on_stand"):
		var st: Dictionary = G.hunt.on_stand()
		if not st.is_empty():
			var foot: Vector3 = st["foot"]
			var fd := move_to(foot.x, foot.z, sp, dt)
			if fd < 2.2:
				cur_speed = 0.0
				face_player(dt * 4.0)
				data["shake_t"] = float(data.get("shake_t", 0.6)) - dt
				if float(data["shake_t"]) <= 0.0:
					data["shake_t"] = randf_range(2.2, 3.2)
					arm_raise = 1.0
					G.hunt.shake(st)
					last_strike = G.clock
			if state_time > 16.0:
				set_state("leave")
			return
	if not frenzy_on and _lost(2.0): # aus den Augen verloren
		hunch = 0.1
		set_state("search")
		return
	match str(data.get("step", "run")):
		"run":
			# im Zickzack heran (schwerer zu treffen), auf den letzten Metern gerade
			var to := Vector2(pp.x - global_position.x, pp.z - global_position.z)
			var perp := Vector2(-to.y, to.x).normalized()
			var zz := sin(state_time * 2.3 + float(track_id)) * clampf((pd - 9.0) * 0.35, 0.0, 6.0)
			move_to(pp.x + perp.x * zz, pp.z + perp.y * zz, sp, dt)
			if pd < 7.0:
				data["step"] = "crouch"
				data["t0"] = state_time
				Sfx.growl(global_position)
		"crouch": # kurzes Ducken vor dem Sprung: das ist der Moment zum Ausweichen
			hunch = 1.0
			windup = 1.0
			move_to(pp.x, pp.z, 2.5, dt)
			if state_time - float(data["t0"]) > (0.34 if frenzy_on else 0.44):
				var aim: Vector3 = pp + Vector3(p.velocity.x, 0, p.velocity.z) * 0.22
				var dv := Vector2(aim.x - global_position.x, aim.z - global_position.z).normalized()
				heading = atan2(-dv.x, -dv.y)
				data["step"] = "leap"
				data["t0"] = state_time
				data["dir"] = dv
				Sfx.swipe(global_position)
				_think("dodge", G.L("Es duckt sich vor dem Sprung. Zur Seite springen: [Leertaste] mit links oder rechts.", "It crouches before it leaps. Jump aside: [Space] with left or right."))
		"leap":
			hunch = 0.75
			attack_t = minf(attack_t, 0.1)
			var dv: Vector2 = data["dir"]
			move_to(global_position.x + dv.x * 6.0, global_position.z + dv.y * 6.0, 15.0, dt)
			if pd < 2.2 and p.dodge_t <= 0.0:
				p.damage(_strike(), global_position)
				attack_t = 0.0
				last_strike = G.clock
				hunch = 0.1
				if _frenzy_next():
					return
				if last_stand or randf() < 0.3:
					set_state("stalk", {"timer": randf_range(4, 8) if last_stand else randf_range(18, 28), "offset": randf_range(-1, 1), "dist": 18.0 if last_stand else 40.0})
				else:
					set_state("leave")
				return
			if state_time - float(data["t0"]) > 0.62: # daneben: rutscht weiter und muss sich fangen
				last_strike = G.clock - 4.0
				G.stats["dodged"] = int(G.stats.get("dodged", 0)) + 1
				set_state("recover", {"t": 1.1 if frenzy_on else 1.7})
				return
	if state_time > 12.0:
		hunch = 0.1
		if _frenzy_next():
			return
		set_state("leave")

## Schaden eines Hiebs: Phase, Raserei, verletzter Arm
func _strike() -> float:
	return float([24.0, 30.0, 36.0, 44.0][phase]) * (1.25 if frenzy_on else 1.0) * (0.7 if limbs["arm"] >= LIMB["arm"] else 1.0)

func can_throw() -> bool:
	return limbs["arm"] < LIMB["arm"]

# ---------------- Aufmerksamkeit: sehen, hören, riechen ----------------
var _spied := -999.0
var _los_t := 0.0
var _los := false

## Einmaliger Gedanke des Jägers
func _think(key: String, text: String) -> void:
	if _told.has(key) or G.hud == null:
		return
	_told[key] = true
	G.hud.say(text)

func _sense(dt: float, pd: float) -> void:
	if G.senses == null:
		aware = 1.0
		return
	var p = G.player
	_los_t -= dt
	if _los_t <= 0.0:
		_los_t = 0.15
		_los = pd < 130.0 and not line_blocked(head_marker.global_position, p.eye_pos() - Vector3.UP * (0.0 if p.crouching else 0.3))
	var wk: float = G.weather.sight_k() if G.weather else 1.0
	var gain := 0.0
	var see := maxf(75.0 * float(G.senses.visib) * wk, 5.0)
	if _los and pd < see:
		gain += (1.0 - pd / see) * 2.2 + 0.15
	var hear: float = G.senses.loud()
	if pd < hear:
		gain += (1.0 - pd / hear) * 1.4 + 0.1
	gain += float(G.senses.smell(global_position)) * 0.7
	if p.in_cabin and pd < 60.0: # im Wagen: Licht, Ofen, Geräusche – es weiß, dass jemand drin ist
		gain = maxf(gain, 0.4)
	if gain > 0.05:
		aware = minf(1.0, aware + gain * dt)
		if aware > 0.3:
			lkp = p.global_position
	else:
		aware = maxf(0.0, aware - dt * (0.2 if state in ["stalk", "charge"] else 0.09))

## Hat es den Spieler verloren? (frühestens nach t Sekunden im Zustand)
func _lost(t: float) -> bool:
	return aware < 0.1 and state_time > t and not G.player.in_cabin and not G.player.elevated and G.senses != null

## Suchen: zur letzten bekannten Stelle, dann schnüffelnd ein paar Punkte ringsum ab (der Geruch zieht es in die richtige Richtung)
func _s_search(dt: float, pd: float) -> void:
	var p = G.player
	if not data.has("pts"):
		var c := lkp if lkp != Vector3.INF else global_position
		var pts: Array = [Vector2(c.x, c.z)]
		for i in 4 + mini(phase, 2):
			var q := Vector2(c.x, c.z) + Vector2.from_angle(randf() * TAU) * randf_range(6.0, 19.0)
			if Terrain.water_depth(q.x, q.y) < 0.3:
				pts.append(q)
		data["pts"] = pts
		data["i"] = 0
		data["wait"] = 0.0
	hunch = 0.62
	if aware > 0.55:
		hunch = 0.1
		_think("found", G.L("Es hat mich!", "It's got me!"))
		if phase >= 2 and can_charge() and not (p.in_camp and camp_safe()):
			roar()
			set_state("charge")
		elif phase >= 1 and not (p.in_camp and camp_safe()):
			set_state("bluff")
		else:
			roar()
			set_state("leave")
		return
	if pd < 40.0 and p.crouching and G.senses.hidden:
		_think("search", G.L("Es hat mich verloren. Es sucht. Nicht bewegen, [Shift] halten: Luft anhalten.", "It lost me. It's searching. Don't move, hold [Shift]: hold your breath."))
	if float(data["wait"]) > 0.0: # wittern: Kopf hin und her
		cur_speed = 0.0
		data["wait"] = float(data["wait"]) - dt
		heading += sin(state_time * 1.9) * 0.7 * dt
		if randf() < dt * 0.5 and pd < 45.0:
			Sfx.breath(global_position)
		if float(data["wait"]) <= 0.0:
			var sm: float = G.senses.smell(global_position)
			if sm > 0.05: # Witterung: nächster Punkt näher am Spieler
				var g := global_position.lerp(p.global_position, clampf(sm + 0.25, 0.0, 0.7))
				data["pts"].insert(data["i"], Vector2(g.x, g.z))
			elif int(data["i"]) >= (data["pts"] as Array).size():
				G.stats["evaded"] = int(G.stats.get("evaded", 0)) + 1
				hunch = 0.1
				_think("evaded", G.L("Es zieht weiter.", "It's moving on."))
				event_timer = randf_range(30.0, 50.0)
				set_state("leave" if pd < 60.0 else "roam")
		return
	if int(data["i"]) >= (data["pts"] as Array).size() or state_time > 75.0:
		data["wait"] = 0.1
		data["i"] = 99
		return
	var t: Vector2 = data["pts"][data["i"]]
	if move_to(t.x, t.y, 4.6 if int(data["i"]) == 0 else 2.4, dt) < 1.6:
		data["i"] = int(data["i"]) + 1
		data["wait"] = randf_range(1.4, 3.0)

# ---------------- Kampf: Finte, Straucheln, Verletzungen, letztes Gefecht ----------------
const LIMB := {"legs": 54.0, "arm": 40.0, "head": 130.0} # Schaden, ab dem das Körperteil verletzt ist
const STAGGER := 48.0 # Trefferschock: zwei schnelle Brusttreffer oder ein Kopftreffer

## Scheinangriff: rast heran, bremst wenige Meter davor, brüllt. Wer stehen bleibt, sieht es abdrehen; wer rennt, wird gejagt.
func _s_bluff(dt: float, pd: float) -> void:
	var p = G.player
	if p.in_camp and camp_safe():
		set_state("leave")
		return
	if not data.has("stop"):
		if state_time < 0.05:
			roar()
		hunch = 0.55
		move_to(p.global_position.x, p.global_position.z, minf(9.5, 4.0 + state_time * 6.0), dt)
		if pd < 6.0:
			data["stop"] = state_time
			roar()
			p.shake = maxf(p.shake, 0.7)
		elif state_time > 12.0:
			set_state("leave")
		return
	hunch = 0.3
	face_player(dt)
	var ran: bool = Vector2(p.velocity.x, p.velocity.z).length() > 4.5
	if ran:
		_think("bluff_ran", G.L("Nicht rennen! Rennen macht mich zur Beute.", "Don't run! Running makes me prey."))
		aware = 1.0
		set_state("charge")
	elif state_time - float(data["stop"]) > 2.3:
		hunch = 0.1
		_think("bluff", G.L("Es wollte nur sehen, ob ich renne.", "It only wanted to see whether I'd run."))
		G.stats["bluffs"] = int(G.stats.get("bluffs", 0)) + 1
		Sfx.growl(global_position)
		set_state("leave")

## Sprung ging daneben: es fängt sich, der Rücken ist offen (Treffer ×1,5)
func _s_recover(dt: float) -> void:
	hunch = 1.0
	cur_speed = 0.0
	if state_time < 0.35: # rutscht aus
		global_position.x -= sin(heading) * 5.0 * dt
		global_position.z -= cos(heading) * 5.0 * dt
		global_position.y = Terrain.height_at(global_position.x, global_position.z)
	elif state_time > float(data["t"]) * 0.6:
		face_player(dt)
	if state_time > float(data["t"]):
		hunch = 0.1
		if _frenzy_next():
			return
		if last_stand or phase >= 2 and randf() < 0.55:
			set_state("stalk", {"timer": randf_range(3, 6), "offset": randf_range(-1.6, 1.6), "dist": 14.0, "frenzy": last_stand})
		else:
			set_state("leave")

func _stagger() -> void:
	stag = 0.0
	stag_cool = 6.0
	Sfx.creature_pain(global_position)
	_think("stagger", G.L("Es taumelt! Nachsetzen!", "It's staggering! Keep firing!"))
	set_state("stagger", {"t": 1.5})

func _s_stagger(dt: float) -> void:
	cur_speed = 0.0
	stagger_k = sin(clampf(state_time / float(data["t"]), 0.0, 1.0) * PI)
	if state_time < 0.4: # nach hinten geworfen
		global_position.x += sin(heading) * 2.6 * dt
		global_position.z += cos(heading) * 2.6 * dt
		global_position.y = Terrain.height_at(global_position.x, global_position.z)
	if state_time > float(data["t"]):
		stagger_k = 0.0
		if frenzy_on or last_stand or (can_charge() and phase >= 1):
			roar()
			set_state("charge")
		else:
			set_state("leave")

func _hurt_limb(part: String, dmg: float) -> void:
	if not limbs.has(part):
		return
	var before: float = limbs[part]
	limbs[part] = before + dmg
	if before >= LIMB[part] or limbs[part] < LIMB[part]:
		return
	apply_limbs()
	stag = STAGGER
	match part:
		"legs": G.note(G.L("Das Bein knickt weg. Es hinkt – jetzt ist es langsamer als du.", "Its leg buckles. It's limping – now it's slower than you."), 6, true)
		"arm": G.note(G.L("Der rechte Arm hängt schlaff herab. Steine wirft es keine mehr.", "Its right arm hangs limp. No more throwing rocks."), 6, true)
		"head":
			G.note(G.L("Ein Krachen – ein Stück Geweih bricht ab und fällt ins Laub.", "A crack – a piece of antler breaks off and falls into the leaves."), 6, true)
			if G.hunt:
				G.hunt.drop_antler(global_position)

## Sichtbare Folgen am Körper (auch nach dem Laden)
func apply_limbs() -> void:
	limp = 1.0 if limbs["legs"] >= LIMB["legs"] else 0.0
	arm_hurt = limbs["arm"] >= LIMB["arm"]
	if antler:
		antler.visible = limbs["head"] < LIMB["head"]

## An der Höhle gestellt und schwer verletzt (oder das Nest brennt): es flieht nicht mehr, es kämpft
func _lair_fight() -> bool:
	if last_stand:
		return false
	var burned: bool = G.hunt != null and G.hunt.nest_burned
	if Vector2(global_position.x - G.lair["x"], global_position.z - G.lair["z"]).length() > 45.0 or distance_to_player() > 60.0:
		return false
	if hp > max_hp * (0.7 if burned else 0.4):
		return false
	last_stand = true
	roar()
	G.note(G.L("Es kann nirgendwo mehr hin. Und du auch nicht.", "It has nowhere left to go. And neither do you."), 7, true)
	set_state("charge")
	start_frenzy(5)
	return true

func _s_throw(dt: float, pd: float) -> void:
	face_player(dt)
	arm_raise = clampf(state_time / 1.1, 0.0, 1.0)
	if state_time > 1.1 and not data.has("thrown"):
		data["thrown"] = true
		arm_raise = 0.0
		attack_t = 0.0
		_throw_rock()
	if state_time > 2.2:
		if _frenzy_next():
			return
		if phase >= 2 and randf() < 0.5:
			set_state("stalk", {"timer": randf_range(10, 20), "offset": randf_range(-1, 1), "dist": 30.0})
		else:
			set_state("leave")

func _throw_rock() -> void:
	var from: Vector3 = arms[1]["wr"].global_position
	var target: Vector3 = G.player.global_position + Vector3.UP * 1.2 + G.player.velocity * 0.6
	var to: Vector3 = target - from
	var flat := Vector2(to.x, to.z).length()
	var t := clampf(flat / 22.0, 0.4, 1.6)
	var vel := Vector3(to.x / t, (to.y + 0.5 * 9.8 * t * t) / t, to.z / t)
	vel += Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * (1.5 - phase * 0.3)
	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.3
	rock.mesh = sm
	rock.material_override = hand_rock.material_override
	get_parent().add_child(rock)
	rock.global_position = from
	rocks.append({"node": rock, "vel": vel, "t": 0.0})
	Sfx.swipe(from)
	Sfx.whoosh(from)

func _update_rocks(dt: float) -> void:
	for r in rocks.duplicate():
		var n: MeshInstance3D = r["node"]
		r["vel"].y -= 9.8 * dt
		r["t"] += dt
		var old := n.global_position
		n.global_position += r["vel"] * dt
		n.rotate_x(dt * 8.0)
		var pp := G.player.global_position + Vector3.UP * 1.0
		# Wände, Stämme, Felsen (Ebene 2) halten den Stein auf – kein Wurf mehr durch den Bauwagen
		_ray.from = old
		_ray.to = n.global_position
		var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
		if not hit.is_empty() and old.distance_to(hit["position"]) < old.distance_to(pp) - 0.3:
			var hp: Vector3 = hit["position"]
			if G.player.in_cabin: # schlägt gegen die Bretterwand
				Sfx.wood_bang(hp - Vector3.UP)
			else:
				Sfx.impact(hp)
			n.queue_free()
			rocks.erase(r)
		elif n.global_position.distance_to(pp) < BAL["rock_radius"]:
			G.player.damage(BAL["rock_damage"], n.global_position)
			Sfx.crash(n.global_position)
			n.queue_free()
			rocks.erase(r)
		elif n.global_position.y < Terrain.height_at(n.global_position.x, n.global_position.z) or r["t"] > 4.0:
			Sfx.impact(n.global_position)
			n.queue_free()
			rocks.erase(r)

func _s_bait(dt: float) -> void:
	var b = data.get("bait")
	if b == null or b.get("eaten") or not G.placed.has(b):
		set_state("roam")
		return
	if data.has("spring"):
		_spring_trap(dt)
		return
	var d := move_to(b["pos"].x, b["pos"].z, 3.6, dt)
	if d > 3.0 and state_time > 70.0:
		last_ate = G.clock
		set_state("roam")
		return
	if d < 6.5 and not data.has("looked"):
		data["looked"] = true
		var tp := _trap_near(b["pos"])
		if not tp.is_empty() and randf() < [0.0, 0.6, 0.92][_lv("trap")]:
			data["spring"] = tp
			data["spring_t"] = 2.6
	if d < 0.7: # direkt über dem Köder (eine Falle daneben schnappt so sicher zu)
		cur_speed = 0.0
		eat += dt
		if randf() < dt * 0.6:
			Sfx.eat_snd(global_position)
		if eat > (24.0 if b.get("strong") else 14.0):
			b["eaten"] = true
			if b.has("node"):
				b["node"].visible = false
			eat = 0.0
			last_ate = G.clock
			event_timer = randf_range(10, 20)
			set_state("roam")

func _s_trapped(dt: float) -> void:
	cur_speed = 0.0
	face_player(dt * 0.5)
	if randf() < dt * 0.5:
		Sfx.growl(global_position)
	var heavy: bool = G.progress != null and G.progress.get("heavy_trap") == true
	var hold := (6.0 if phase >= 3 else 10.0) * (2.5 if heavy else 1.0)
	if state_time > hold:
		var t = data.get("trap")
		if t != null and G.placed.has(t):
			if t.has("node"):
				t["node"].queue_free()
			G.placed.erase(t)
		Sfx.crash(global_position)
		set_state("charge" if phase >= 2 else "flee")

func trapped(trap: Dictionary) -> void:
	trap["armed"] = false
	if G.items and G.items.has_method("snap_trap"):
		G.items.snap_trap(trap)
	if G.habits:
		G.habits.learn("trap", 1.0)
	set_state("trapped", {"trap": trap})
	G.note(G.L("Ein metallisches Schnappen... dann ein Brüllen, das durch den ganzen Wald hallt.", "A metallic snap... then a roar that echoes through the whole forest."), 7, true)
	roar()

func _ambience(dt: float) -> void:
	var pd := distance_to_player()
	var tense: bool = alive and (state in ["stalk", "freeze", "charge", "bluff", "throw", "watch", "search", "recover", "stagger"] or (state == "script" and data.get("tense", false))) and pd < 40.0
	Sfx.heart = clampf(1.0 - pd / 40.0, 0.2, 1.0) if tense else 0.0
	_ghost_radio(dt)

# ---------------- Nachahmung (ab Phase 2) ----------------
var mimic_count := 0
var _name_noted := false
var _step_noted := false
var _ghost_t := -1.0
var _ghost_noted := false

## Rufe mit Menschenstimme oder Klopfen aus der falschen Richtung
func mimic(pd: float) -> void:
	var pp: Vector3 = G.player.global_position
	if randf() < 0.55 and pd < 170.0:
		var kind := "name" if phase >= 3 and randf() < 0.4 else ("hallo" if randf() < 0.5 else "hilfe")
		Sfx.mimic(global_position + Vector3.UP * 2.2, kind)
		mimic_count += 1
		if mimic_count == 1:
			get_tree().create_timer(1.4).timeout.connect(func(): G.note(G.L("Eine Stimme. Ein Mensch? Hier draußen, mitten in der Nacht …", "A voice. A person? Out here, in the middle of the night …"), 7, true))
		elif kind == "name" and not _name_noted:
			_name_noted = true
			get_tree().create_timer(1.4).timeout.connect(func(): G.note(G.L("Es ruft – mit einer Stimme, die fast wie deine klingt.", "It's calling – with a voice that sounds almost like yours."), 7, true))
		if randf() < 0.5:
			set_state("stalk", {"timer": randf_range(20, 35), "offset": randf_range(-0.9, 0.9), "dist": 40.0})
	else:
		var a := randf() * TAU
		var d := randf_range(70, 130)
		var fake := Vector3(pp.x + sin(a) * d, Terrain.height_at(pp.x, pp.z) + 3.0, pp.z + cos(a) * d)
		Sfx.knock(fake, 2 + randi() % 3)

## Spieler macht einen Schritt: beim Anschleichen geht es im Takt mit (nur hören, nicht sehen)
func mimic_step() -> void:
	if not alive or phase < 1 or state != "stalk":
		return
	var pd := distance_to_player()
	if pd < 12.0 or pd > 48.0 or randf() > 0.65:
		return
	var p := global_position + Vector3.UP * 0.2
	get_tree().create_timer(randf_range(0.16, 0.3)).timeout.connect(func(): Sfx.footstep_at(p, "leaves", 0.7))
	if not _step_noted and pd < 40.0:
		_step_noted = true
		get_tree().create_timer(0.9).timeout.connect(func(): G.note(G.L("Hinter dir … Schritte. Im selben Takt wie deine.", "Behind you … footsteps. In step with yours."), 6, true))

## Geisterfunk: nachts rauscht das Funkgerät im Bauwagen – niemand hat gerufen
func _ghost_radio(dt: float) -> void:
	if phase < 2 or G.night_factor() < 0.6 or G.camp == null or not G.camp.has_power():
		return
	if G.flow and G.flow.story_game() and str(G.flow.fake.get("state", "")) in ["", "called"]:
		return # erst nach dem falschen George – sonst nimmt der Geisterfunk den Trick vorweg
	var rp: Vector3 = G.camp.cabin.global_position + Vector3.UP * 1.2
	if rp.distance_to(G.player.global_position) > 25.0:
		return
	if _ghost_t < 0.0:
		_ghost_t = randf_range(40, 90)
	_ghost_t -= dt
	if _ghost_t > 0.0:
		return
	_ghost_t = randf_range(150, 300)
	Sfx.ghost_radio(rp)
	if not _ghost_noted:
		_ghost_noted = true
		get_tree().create_timer(2.2).timeout.connect(func(): G.note(G.L("Das Funkgerät rauscht. „Hier … George …“ – aber George hat nicht gerufen.", "The radio hisses. 'George … here …' – but George didn't call."), 8, true))

# ---------------- Treffer, Klopfen (M2) ----------------
const DMG := {"head": 70.0, "chest": 30.0, "legs": 18.0}

## Trefferkugeln für Schüsse: [{center, r, part, dmg}]
func hit_spheres() -> Array:
	if not alive:
		return []
	var el: Node3D = arms[1]["el"]
	return [
		{"center": el.global_position, "r": 0.22, "part": "arm", "dmg": 22.0},
		{"center": head_marker.global_position, "r": 0.3, "part": "head", "dmg": DMG["head"]},
		{"center": chest_marker.global_position, "r": 0.62, "part": "chest", "dmg": DMG["chest"]},
		{"center": global_position + Vector3.UP * 0.75, "r": 0.5, "part": "legs", "dmg": DMG["legs"]},
	]

func hear_knock(p: Vector3) -> void:
	if not alive:
		return
	if Vector2(p.x - global_position.x, p.z - global_position.z).length() > 480.0:
		return
	var active := G.night_factor() > 0.3
	if not active and randf() > 0.3:
		return
	pending_knock = {"t": randf_range(2.5, 5.0), "n": randi_range(2, 4), "from": Vector2(p.x, p.z)}
	if active and state in ["roam", "rest"] and randf() < 0.4 + phase * 0.15:
		set_state("investigate", {"x": p.x + randf_range(-25, 25), "z": p.z + randf_range(-25, 25)})

func _answer_knock(dt: float) -> void:
	if pending_knock.is_empty():
		return
	pending_knock["t"] -= dt
	if pending_knock["t"] > 0.0:
		return
	Sfx.knock(global_position + Vector3.UP * 2.0, pending_knock["n"], 1.0)
	var f: Vector2 = pending_knock["from"]
	var d := Vector2(global_position.x - f.x, global_position.z - f.y).length()
	var ang := atan2(global_position.x - f.x, global_position.z - f.y) + randf_range(-0.12, 0.12) * minf(1.0, d / 150.0)
	G.bearings = G.bearings.filter(func(b): return G.time - b["time"] < 3.0).slice(-3)
	G.bearings.append({"x": f.x, "z": f.y, "ang": ang, "time": G.time})
	var deg := fposmod(rad_to_deg(atan2(global_position.x - f.x, -(global_position.z - f.y))), 360.0)
	var dirs_de := ["Norden", "Nordosten", "Osten", "Südosten", "Süden", "Südwesten", "Westen", "Nordwesten"]
	var dirs_en := ["the north", "the northeast", "the east", "the southeast", "the south", "the southwest", "the west", "the northwest"]
	var k := int(round(deg / 45.0)) % 8
	var hint := G.L(" Wo sich die Linien kreuzen, ist es.", " Where the lines cross, that's where it is.") if G.bearings.size() >= 2 else G.L(" Klopf an einem zweiten Ort – wo sich die Linien kreuzen, ist es.", " Knock at a second spot – where the lines cross, that's where it is.")
	G.note(G.L("Antwort aus %s. Peilung auf der Karte [M] eingetragen.%s" % [dirs_de[k], hint], "Answer from %s. Bearing marked on the map [M].%s" % [dirs_en[k], hint]), 8)
	pending_knock = {}

# ---------------- Beobachten: es steht plötzlich da, wo man gerade nicht hingesehen hat ----------------
var day_watch_t := 240.0
var _watch_noted := false

## Platz neben/hinter dem Blick (unbemerkt), halb verdeckt an einem Stamm, mit freier Sicht zum Spieler
func _watch_spot(day: bool, k := 1.0) -> Vector3:
	var pl = G.player
	var e: Vector3 = pl.eye_pos()
	var look: Vector3 = pl.look_dir()
	var lyaw := atan2(-look.x, -look.z)
	for i in 30:
		var ang := lyaw + (1.0 if randf() < 0.5 else -1.0) * randf_range(1.35, 2.7)
		var d := (randf_range(22.0, 38.0) if day else randf_range(16.0, 28.0)) * k
		var q := Vector2(e.x - sin(ang) * d, e.z - cos(ang) * d)
		if absf(q.x) > G.HALF - 25.0 or absf(q.y) > G.HALF - 25.0 or Terrain.water_depth(q.x, q.y) > 0.1:
			continue
		if camp_safe() and Vector2(q.x - G.CAMP.x, q.y - G.CAMP.y).length() < G.CAMP_SAFE_R + 8.0:
			continue
		var trees: Array = G.world.forest.query(q.x, q.y, 5.0) if G.world and G.world.forest else []
		if Terrain.forest_density(q.x, q.y) > 0.6:
			continue # tief im Wald verdecken die Kronen es
		if day and trees.is_empty():
			continue # tagsüber nur am Waldrand
		if not trees.is_empty():
			var t: Vector3 = trees[randi() % trees.size()]
			var to_e := Vector2(e.x - t.x, e.z - t.y).normalized()
			var perp := Vector2(-to_e.y, to_e.x) * (1.0 if randf() < 0.5 else -1.0)
			q = Vector2(t.x, t.y) + perp * (t.z + 0.6) + to_e * 0.3
		var h := Terrain.height_at(q.x, q.y)
		if Terrain.water_depth(q.x, q.y) > 0.1 or line_blocked(e, Vector3(q.x, h + 2.9, q.y)):
			continue
		return Vector3(q.x, h, q.y)
	return Vector3.INF

func _place_watch(p: Vector3) -> void:
	global_position = p
	var pp := G.player.global_position
	heading = atan2(-(pp.x - p.x), -(pp.z - p.z))
	cur_speed = 0.0
	if G.clues and G.clues.has_method("add_footprint"): # es hat dort gestanden: zwei Abdrücke
		for s in [-1, 1]:
			G.clues.add_footprint(p.x - cos(heading) * 0.16 * s, p.z + sin(heading) * 0.16 * s, heading, s, track_id)

func _start_watch(day: bool) -> bool:
	if player_sees():
		return false
	var p := _watch_spot(day)
	if p == Vector3.INF:
		return false
	set_state("watch", {"day": day, "step": "wait", "until": randf_range(18.0, 30.0), "moves": 0})
	if global_position.distance_to(p) > 12.0:
		# kein Sprung mehr: es läuft außer Sicht hin (Spur und Peilung stimmen)
		data["step"] = "go"
		data["spot"] = p
	else:
		_place_watch(p)
	return true

## tagsüber ab und zu (nicht während der Story-Regie)
func _day_watch(dt: float, pd: float) -> void:
	day_watch_t -= dt
	if day_watch_t > 0.0:
		return
	day_watch_t = randf_range(240.0, 420.0) / (1.0 + phase * 0.35)
	if pd < 400.0 and not G.player.in_cabin and not (G.flow and G.flow.scripted()):
		_start_watch(true)

func _s_watch(dt: float, pd: float) -> void:
	var day: bool = data["day"]
	hunch = 0.32 if day else 0.15 # tags gebückt wie ein Raubtier (aufrecht wirkte es wie eine Schaufensterpuppe)
	if data["step"] == "go":
		hunch = 0.5
		var sp: Vector3 = data["spot"]
		var gd := move_to(sp.x, sp.z, 7.5, dt)
		if gd < 1.2:
			data["step"] = "wait"
			data["until"] = state_time + randf_range(18.0, 30.0)
			_place_watch(Vector3(sp.x, global_position.y, sp.z))
		elif (player_sees() and pd < 90.0) or state_time > 80.0 or pd > (240.0 if day else 120.0):
			set_state("leave") # unterwegs bemerkt (oder verlaufen): es dreht ab
		return
	face_player(dt)
	if data["step"] == "wait":
		peer = move_toward(peer, 0.5, dt * 0.2)
		seen_check -= dt
		if seen_check <= 0.0:
			seen_check = 0.15
			if player_sees():
				data["step"] = "seen"
				data["t0"] = state_time
				data["hold"] = randf_range(1.2, 2.4) if not day else randf_range(2.0, 3.5)
				last_seen = G.clock
				G.stats["sightings"] += 1
				Sfx.sting()
				if is_instance_valid(G.runlog):
					G.runlog.add("scare", G.L("Es stand zwischen den Bäumen und sah dich an", "It stood between the trees, watching you"))
				if not _watch_noted:
					_watch_noted = true
					get_tree().create_timer(1.0).timeout.connect(func(): G.note(G.L("Da steht etwas zwischen den Bäumen. Groß. Dürr. Es sieht dich an.", "Something is standing between the trees. Tall. Gaunt. It's looking at you."), 7, true))
				return
		if pd > (170.0 if day else 80.0) or (not day and G.night_factor() < 0.3):
			set_state("roam")
			return
		if state_time > data["until"]:
			# nicht bemerkt: rückt näher, an eine neue Stelle außerhalb des Blicks
			var p := _watch_spot(day, 0.7) if data["moves"] < 2 and not player_sees() else Vector3.INF
			if p == Vector3.INF:
				set_state("leave")
				return
			data["moves"] += 1
			data["step"] = "go"
			data["spot"] = p
		return
	# gesehen: starrt zurück, legt den Kopf schief, dann weg (oder ab Phase 2 nachts: Angriff/Wurf)
	peer = move_toward(peer, 1.0, dt * 1.5)
	if state_time - data["t0"] > data["hold"]:
		if not day and phase >= 2 and pd < 45.0:
			on_seen()
		else:
			Sfx.snap(global_position, 1.0)
			set_state("leave")

## Raserei (Hinterhalt beim falschen Treffen): nach einem Angriff kurz umkreisen und sofort wieder angreifen
func start_frenzy(extra: int) -> void:
	frenzy_on = true
	frenzy_left = extra

func _frenzy_next() -> bool:
	if not frenzy_on:
		return false
	if frenzy_left <= 0:
		frenzy_on = false
		return false
	frenzy_left -= 1
	set_state("stalk", {"timer": randf_range(2.5, 4.5), "offset": randf_range(-1.7, 1.7), "dist": 16.0, "frenzy": true})
	return true

# ---------------- Sabotage: Generatorkabel herausreißen ----------------
## Nur wenn das Feuer das Camp nicht mehr schützt (Feuer aus oder Phase 3), der Spieler im Camp ist und der
## Generator läuft – höchstens einmal pro Nacht. Danach: kein Strom (Funk, Monitore, Licht), man muss hinaus und flicken.
var sabotage_night := -1

func _can_sabotage() -> bool:
	return not camp_safe() and sabotage_night != G.nights and G.camp != null and G.camp.gen_on and not G.camp.cable_cut \
		and Vector2(G.player.global_position.x - G.CAMP.x, G.player.global_position.z - G.CAMP.y).length() < 60.0

func _s_sabotage(dt: float) -> void:
	if G.camp == null or G.camp.cable_cut:
		set_state("leave")
		return
	var gp: Vector3 = G.camp.gen_pos
	var d := move_to(gp.x, gp.z, 3.4, dt, false)
	hunch = 0.5
	if d < 1.8:
		sabotage_night = G.nights
		G.camp.cable_cut = true
		arm_raise = 1.0
		Sfx.crash(gp)
		Sfx.wood_bang(gp)
		G.note(G.L("Draußen ein Reißen und Scheppern – dann erstirbt der Generator. Es war am Kabel.", "Outside, a tearing and clattering – then the generator dies. It went for the cable."), 7, true)
		set_state("leave")
	elif state_time > 60.0:
		set_state("roam")

# ---------------- Gelernt (habits.gd): Falle auslösen, unter dem Hochsitz lauern, aufs Dach vom Bauwagen ----------------
func _lv(k: String) -> int:
	return G.habits.level(k) if G.habits else 0

## Leuchtfackeln: je öfter man sie wirft, desto näher traut es sich heran
func _flare_r() -> float:
	return ([7.0, 5.5, 4.5] if phase >= 3 else [13.0, 9.5, 7.0])[_lv("flare")]

func _trap_near(p: Vector3) -> Dictionary:
	for o in G.placed:
		if o["type"] == "trap" and o.get("armed") and Vector2(o["pos"].x - p.x, o["pos"].z - p.z).length() < 3.0:
			return o
	return {}

## bleibt vor dem Köder stehen, wittert, hebt einen Stein auf und wirft ihn in das Eisen
func _spring_trap(dt: float) -> void:
	var o: Dictionary = data["spring"]
	cur_speed = 0.0
	hunch = 0.45
	if not G.placed.has(o) or not o.get("armed", false):
		data.erase("spring")
		return
	var to := Vector2(o["pos"].x - global_position.x, o["pos"].z - global_position.z)
	heading += clampf(G.angle_diff(heading, atan2(-to.x, -to.y)), -3.0 * dt, 3.0 * dt)
	data["spring_t"] -= dt
	arm_raise = clampf(1.2 - float(data["spring_t"]), 0.0, 1.0)
	if data["spring_t"] <= 0.0:
		arm_raise = 0.0
		attack_t = 0.0
		G.items.snap_trap(o)
		o["sprung"] = true # ein Stein klemmt im Eisen (items: Beschriftung)
		Sfx.impact(o["pos"])
		G.items.add_trap_stone(o)
		data.erase("spring")

## Gewohnheiten ausnutzen (statt eines gewöhnlichen Auftritts)
func _habit_event() -> bool:
	var pl = G.player
	if G.flow and G.flow.scripted():
		return false
	if pl.elevated and _lv("stand") >= 1 and randf() < 0.6:
		var st: Dictionary = G.hunt.on_stand()
		if not st.is_empty() and not st.get("solid", false):
			set_state("lurk", {"st": st, "side": randf_range(-0.8, 0.8)})
			return true
	if not pl.elevated and _lv("stand") >= 2:
		var st: Dictionary = G.habits.favourite_stand()
		if not st.is_empty() and not st.get("weak", false) and Vector2(pl.global_position.x - st["foot"].x, pl.global_position.z - st["foot"].z).length() > 60.0:
			st["weak"] = true # außer Sicht: Streben gelockert (hunt.gd)
	if pl.in_cabin and _lv("cabin") >= 1 and roof_night != G.nights and randf() < 0.55:
		roof_night = G.nights
		set_state("roof", {"step": "go"})
		return true
	return false

# ---------------- Am Tag: es duldet keine Beweise mehr (ab Phase 2) ----------------
var dayhunt_at := -999.0
var last_siege := -999.0 # zuletzt im Bauwagen getroffen

## Beweis genommen: ab Phase 2 kommt es dafür auch bei Tageslicht – höchstens alle ~6 Spielstunden, nie am Camp
func _provoke() -> void:
	if not alive or phase < 2 or G.night_factor() > 0.4 or not state in ["rest", "roam", "leave", "watch"] or hp < max_hp * 0.4:
		return
	if (G.flow and G.flow.scripted()) or G.player.in_cabin or G.player.elevated or G.clock - dayhunt_at < 240.0 or G.clock - last_strike < 60.0:
		return
	var pp: Vector3 = G.player.global_position
	var pd := distance_to_player()
	if Vector2(pp.x - G.CAMP.x, pp.z - G.CAMP.y).length() < 75.0 or pd < 35.0 or pd > 420.0 or randf() > 0.55 + 0.15 * phase:
		return
	dayhunt_at = G.clock
	set_state("dayhunt")

## Läuft ungesehen in den Rücken des Spielers. Vorzeichen: Vögel fliegen auf, dann ist der Wald still. Danach Finte oder Angriff.
func _s_dayhunt(dt: float, pd: float) -> void:
	var p = G.player
	var pp: Vector3 = p.global_position
	if p.in_cabin or (p.in_camp and camp_safe()) or state_time > 110.0:
		set_state("leave")
		return
	hunch = 0.55
	var a: float = p.yaw + float(data.get_or_add("off", randf_range(-0.7, 0.7))) # Rücken des Spielers
	var back := pp + Vector3(sin(a), 0, cos(a)) * 18.0
	move_to(back.x, back.z, 9.0 if pd > 90.0 else (6.0 if pd > 45.0 else 4.2), dt)
	if pd < 95.0 and not data.has("sign"):
		data["sign"] = true
		var bn := G.world.get_node_or_null("Birds")
		if bn:
			bn.scare(global_position, 90.0)
		Sfx.hush(14.0)
		_think("dayhunt", G.L("Die Vögel sind weg. Alle auf einmal. Es ist hellichter Tag …", "The birds are gone. All at once. It's broad daylight …"))
	seen_check -= dt
	if seen_check > 0.0 or not data.has("sign"):
		return
	seen_check = 0.2
	var seen := pd < 60.0 and player_sees()
	if pd < 24.0 or seen:
		G.stats["sightings"] += 1
		last_seen = G.clock
		Sfx.sting()
		aware = 1.0
		lkp = pp
		if randf() < (0.35 if phase < 3 else 0.7) and can_charge():
			roar()
			set_state("charge")
		else:
			set_state("bluff")

# ---------------- Am Fenster des Bauwagens ----------------
## Es steht draußen vor der Scheibe und sieht herein. Wer stillhält und das Licht auslässt, den findet es nicht.
## Lampe auf die Scheibe: in Phase 0–1 schreckt es zurück, danach greift es an. Wer herumläuft, reizt es.
func start_window(i := -1) -> void:
	var cb = G.camp.cabin
	if i < 0: # vorderes Fenster, vor dem der Spieler steht oder liegt – sonst sähe er nur eine leere Scheibe
		var lx: float = cb.to_local(G.player.global_position).x
		i = 0 if absf(lx - float(cb.WINS[0][0])) < absf(lx - float(cb.WINS[1][0])) else 1
	global_position = cb.window_spot(i, 2.6)
	set_state("window", {"win": i, "until": randf_range(17.0, 24.0), "lamp": 0.0, "loud": 0.0, "bangs": 0, "b": 1.5})
	heading = cb.global_rotation.y + (0.0 if cb.WINS[i][1] > 0.0 else PI)
	if G.clues:
		for s in [-1, 1]:
			G.clues.add_footprint(global_position.x - cos(heading) * 0.2 * s, global_position.z + sin(heading) * 0.2 * s, heading, s, track_id)

func _s_window(dt: float) -> void:
	var cb = G.camp.cabin
	var p = G.player
	var i: int = data["win"]
	cur_speed = 0.0
	hunch = 0.62
	peer = move_toward(peer, 1.0, dt * 0.4)
	# Schädel genau vor die Scheibe schieben (gebückt; die Wand verdeckt, dass die Füße dabei etwas einsinken)
	var pane: Vector3 = cb.to_global(Vector3(cb.WINS[i][0], cb.WIN_Y, cb.WINS[i][1] * cb.WID * 0.5))
	var out_dir: Vector3 = cb.global_transform.basis.z * float(cb.WINS[i][1])
	var fix: Vector3 = pane + out_dir * 0.75 - head_marker.global_position
	var gp := global_position + fix * minf(1.0, dt * 2.5)
	gp.y = clampf(gp.y, cb.window_spot(i).y - 1.3, cb.window_spot(i).y)
	global_position = gp
	if not p.in_cabin: # er kommt heraus
		global_position = cb.window_spot(i, 2.0)
		roar()
		set_state("charge" if phase >= 1 and can_charge() else "bluff")
		return
	data["b"] = float(data["b"]) - dt
	if float(data["b"]) <= 0.0:
		data["b"] = randf_range(3.2, 4.8)
		Sfx.breath(global_position)
		cb.haze[i] = minf(1.0, float(cb.haze[i]) + 0.55)
	var dot: float = (pane - p.eye_pos()).normalized().dot(p.look_dir())
	if dot > 0.75 and not data.has("seen"):
		data["seen"] = true
		G.stats["sightings"] += 1
		last_seen = G.clock
		Sfx.sting()
		G.hud.say(G.L("Am Fenster. Es sieht herein. … Nicht bewegen. Kein Licht.", "At the window. It's looking in. … Don't move. No light."))
	data["lamp"] = float(data["lamp"]) + dt if p.flash_on and dot > 0.8 else 0.0
	if float(data["lamp"]) > 0.7:
		if phase <= 1 and _lv("lamp") < 2:
			Sfx.growl(global_position)
			Sfx.snap(global_position, 1.0)
			G.hud.say(G.L("Das Licht mag es nicht. Es ist weg.", "It doesn't like the light. It's gone."))
			set_state("leave")
		else:
			roar()
			set_state("charge")
		return
	if p.noise > 0.45:
		data["loud"] = float(data["loud"]) + dt
	if float(data["loud"]) > 0.8:
		data["loud"] = 0.0
		data["bangs"] = int(data["bangs"]) + 1
		data["until"] = float(data["until"]) + 6.0
		Sfx.wood_bang(pane)
		p.shake = maxf(p.shake, 0.7)
		if int(data["bangs"]) >= 2 and phase >= 2:
			roar()
			set_state("charge")
			return
	if state_time > float(data["until"]):
		Sfx.snap(global_position, 0.8)
		G.stats["evaded"] = int(G.stats.get("evaded", 0)) + 1
		G.hud.say(G.L("Es ist weg. Nur der Atem ist noch auf der Scheibe.", "It's gone. Only its breath is still on the glass."))
		if G.flow and G.flow._once("pane"):
			G.add_evidence(G.L("Abdruck an der Scheibe: vier Finger, jeder so lang wie meine Hand", "Print on the window pane: four fingers, each as long as my hand"), 2)
		set_state("leave")

## unter dem Hochsitz: im Rücken des Spielers an die Leiter, stillhalten, warten
func _s_lurk(dt: float, pd: float) -> void:
	var st: Dictionary = data["st"]
	var a: float = float(st["look"]) + PI + float(data["side"])
	var foot: Vector3 = st["foot"]
	var q := Vector2(foot.x - sin(a) * 7.0, foot.z - cos(a) * 7.0)
	hunch = 0.6
	if not data.has("there"):
		if move_to(q.x, q.y, 3.0 if pd < 40.0 else 5.0, dt) < 1.5 or state_time > 60.0:
			data["there"] = state_time
		return
	face_player(dt)
	cur_speed = 0.0
	peer = move_toward(peer, 0.6, dt * 0.3)
	if randf() < dt * 0.08:
		Sfx.breath(global_position)
	if not G.player.elevated: # er kommt herunter
		roar()
		set_state("charge" if phase >= 1 and can_charge() else "bluff")
	elif player_sees() and pd < 30.0:
		G.stats["sightings"] += 1
		last_seen = G.clock
		Sfx.sting()
		set_state("freeze", {"t": 1.0, "next": "charge" if phase >= 2 and can_charge() else "leave"})
	elif state_time - float(data["there"]) > 100.0:
		set_state("leave")

var roof_night := -1

## aufs Dach: schwere Schritte über dem Kopf, Stille über der Pritsche, dann springt es ab.
## Kommt der Spieler heraus, hockt es über der Tür. Harmlos, solange er drinbleibt.
func _s_roof(dt: float) -> void:
	var cb = G.camp.cabin
	var top: float = cb.FY + cb.HGT + 0.5
	match str(data["step"]):
		"go":
			var bk: Vector3 = cb.to_global(Vector3(-1.5, 0, -2.6)) # Rückseite, dem Feuer abgewandt
			if move_to(bk.x, bk.z, 5.0, dt, false) < 1.6:
				data["step"] = "walk"
				data["x"] = -2.4
				data["goal"] = 2.2
				data["laps"] = 0
				data["foot"] = 0.0
				Sfx.crash(global_position + Vector3.UP * 2.5)
				G.player.shake = maxf(G.player.shake, 0.6)
			elif state_time > 60.0 or not G.player.in_cabin:
				set_state("leave")
			return
		"walk":
			var x: float = data["x"]
			var g: float = data["goal"]
			var nx := move_toward(x, g, dt * 0.85)
			data["x"] = nx
			cur_speed = 0.85
			hunch = 0.9
			heading = lerp_angle(heading, cb.global_rotation.y - (PI * 0.5 if g > x else -PI * 0.5), minf(1.0, dt * 4.0))
			data["foot"] = float(data["foot"]) + dt
			if data["foot"] > 0.95:
				data["foot"] = 0.0
				var at: Vector3 = cb.to_global(Vector3(nx, top, 0))
				Sfx.play3d("thump", at, 1.0, randf_range(0.7, 0.85), 60.0, 6.0)
				Sfx.play3d("wood_bang", at, -14.0, randf_range(0.6, 0.75), 60.0, 5.0)
				G.player.shake = maxf(G.player.shake, 0.12)
			if absf(nx - g) < 0.05:
				data["laps"] += 1
				if data["laps"] == 1:
					data["goal"] = cb.to_local(G.player.global_position).x
				else:
					data["step"] = "wait"
					data["t"] = randf_range(7.0, 11.0)
		"wait": # steht genau über einem und horcht
			cur_speed = 0.0
			hunch = 1.0
			data["t"] -= dt
			if randf() < dt * 0.25:
				Sfx.breath(cb.to_global(Vector3(data["x"], top - 2.0, 0)))
			if data["t"] <= 0.0:
				_roof_down(false)
				return
	global_position = cb.to_global(Vector3(data["x"], top, 0))
	if not G.player.in_cabin:
		_roof_down(true)

func _roof_down(caught: bool) -> void:
	var cb = G.camp.cabin
	var p: Vector3 = cb.to_global(Vector3(data["x"], 0, 3.6 if caught else -2.8))
	global_position = Vector3(p.x, Terrain.height_at(p.x, p.z), p.z)
	Sfx.thump(global_position, 1.4)
	G.player.shake = maxf(G.player.shake, 0.5)
	hunch = 0.3
	if caught:
		G.stats["sightings"] += 1
		last_seen = G.clock
		roar()
		set_state("charge" if phase >= 2 and can_charge() and not camp_safe() else "leave")
	else:
		set_state("leave")
