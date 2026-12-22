extends "res://scripts/selftest.gd"
## Durchspiel-Bot (Start: -- --selftest --teil=5 --akt=<1|2|3> [--tempo=<n>] [--saat=<n>]): spielt das Spiel mit den echten
## Bedienungen – läuft auf eigenen Beinen, schaut Dinge an und drückt [E], fotografiert, schießt.
## akt 1: neues Spiel bis zum freien Teil (Tag 1, Nacht 1, Tag 2) · akt 2: freier Teil bis zum Hubschrauber
## akt 3: freier Teil bis zum Tod des Biests. Gibt Zeitpunkte, Beweise und Laufwege aus; bleibt er stecken, ist das ein FEHLER.

const CELL := 1.5
var grid := AStarGrid2D.new()
var t0 := 0.0 # Spielsekunden
var walked := 0.0
var hurt_n := 0
var last_hp := 100.0
var shot_t := 0.0
var dodged := false
var said := 0
var tempo := 6.0
var foes := {}
var last_state := ""

func log_line(s: String) -> void:
	print("[T%d %s | %4.0f s | %2d/%2d Bew. | HP %3.0f | P%d %s] %s" % [G.day, G.fmt_time(G.time), G.clock - t0, G.evidence, G.progress.reported, G.player.hp, G.creature.phase, G.creature.state, s])

func run() -> void:
	G.lang = "de"
	seed(int(G.main.args.get("saat", "1")) * 7919)
	tempo = float(G.main.args.get("tempo", "6"))
	Engine.max_fps = 120
	Engine.physics_ticks_per_second = 120
	G.settings["screen_shake"] = false
	await frames(5)
	G.evidence_added.connect(func(tx: String, pts: int): log_line("  +%d %s" % [pts, tx]))
	G.note_posted.connect(func(tx: String, _s: float, _i: bool): if not tx.begins_with("+"): log_line("  · " + tx.left(110)))
	_build_grid()
	t0 = G.clock
	Engine.time_scale = tempo
	match str(G.main.args.get("akt", "1")):
		"1": await _akt1()
		"2": await _akt2(false)
		"3": await _akt2(true)
	Engine.time_scale = 1.0
	log_line("ENDE: %.1f min gespielt, %.0f m gelaufen, %d Treffer eingesteckt, Zustände %s" % [(G.clock - t0) / 60.0, walked, hurt_n, str(foes)])
	print("Ergebnis: %d Fehler" % fails)
	get_tree().quit(1 if fails > 0 else 0)

# ---------------- Wegsuche ----------------
func _build_grid() -> void:
	var n := int(G.HALF * 2.0 / CELL)
	grid.region = Rect2i(0, 0, n, n)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for j in n:
		for i in n:
			var p := _at(Vector2i(i, j))
			if Terrain.water_depth(p.x, p.y) > 0.5 or Terrain.slope_at(p.x, p.y) > 1.1 or absf(p.x) > G.HALF - 8.0 or absf(p.y) > G.HALF - 8.0:
				grid.set_point_solid(Vector2i(i, j))
	for key in G.world.forest.colliders:
		for v: Vector3 in G.world.forest.colliders[key]:
			var r := v.z + 0.45
			var c := _cell(Vector2(v.x, v.y))
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var q := c + Vector2i(di, dj)
					if grid.is_in_boundsv(q) and _at(q).distance_to(Vector2(v.x, v.y)) < r:
						grid.set_point_solid(q)
	# Bauten und Felsen: Kugel-Abfrage in den Zellen rund um bekannte Orte
	var spots: Array = [G.CAMP, G.HUT, Vector2(G.lair["x"], G.lair["z"]), Vector2(G.camp.pickup_home.origin.x, G.camp.pickup_home.origin.z)]
	for id in G.PLACES:
		spots.append(Vector2(G.PLACES[id].x, G.PLACES[id].y))
	for s in spots:
		_scan(s, 24.0)

func _scan(s: Vector2, rad: float) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.42
	q.shape = sh
	q.exclude = [G.player.get_rid()]
	var sp: PhysicsDirectSpaceState3D = G.player.get_world_3d().direct_space_state
	var k := int(rad / CELL)
	var c := _cell(s)
	for j in range(-k, k + 1):
		for i in range(-k, k + 1):
			var g := c + Vector2i(i, j)
			if not grid.is_in_boundsv(g) or grid.is_point_solid(g):
				continue
			var p := _at(g)
			for h in [0.95, 1.5]:
				q.transform = Transform3D(Basis(), Vector3(p.x, Terrain.height_at(p.x, p.y) + h, p.y))
				if not sp.intersect_shape(q, 1).is_empty():
					grid.set_point_solid(g)
					break

func _at(c: Vector2i) -> Vector2:
	return Vector2(c) * CELL + Vector2.ONE * (CELL * 0.5 - G.HALF)

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(((p + Vector2.ONE * G.HALF) / CELL).floor())

func _free(p: Vector2) -> Vector2i:
	var c := _cell(p)
	var best := c
	var bd := 1e9
	for j in range(-6, 7):
		for i in range(-6, 7):
			var q := c + Vector2i(i, j)
			if grid.is_in_boundsv(q) and not grid.is_point_solid(q) and _at(q).distance_to(p) < bd:
				bd = _at(q).distance_to(p)
				best = q
	return best

func p2() -> Vector2:
	return Vector2(G.player.global_position.x, G.player.global_position.z)

func release() -> void:
	for a in ["move_fwd", "move_back", "move_left", "move_right", "sprint", "crouch", "aim", "fire"]:
		Input.action_release(a)

func press(a: String) -> void:
	Input.action_press(a)
	await get_tree().process_frame
	Input.action_release(a)
	await get_tree().process_frame

func face(d: Vector2) -> void:
	G.player.yaw = atan2(-d.x, -d.y)
	G.player.pitch = 0.0
	G.player.rotation = Vector3(0, G.player.yaw, 0)
	G.player.head.rotation = Vector3.ZERO

## Läuft hin (A*, bei Hängern ausweichen). false = nicht angekommen
func go_to(p: Vector3, r := 1.4, sprint := true, quiet := false, max_s := 240.0) -> bool:
	var goal := Vector2(p.x, p.z)
	var t := 0.0
	var tries := 0
	while tries < 6 and t < max_s:
		tries += 1
		var path := grid.get_id_path(_free(p2()), _free(goal), true)
		var i := 1
		var still := 0.0
		var lastp := p2()
		while t < max_s:
			if G.over or G.player.hp <= 0.0:
				release()
				return false
			if G.overlay != "":
				G.hud.close_overlay()
			var here := p2()
			if here.distance_to(goal) < r:
				release()
				return true
			while i < path.size() and here.distance_to(_at(path[i])) < 1.3:
				i += 1
			var to := goal if i >= path.size() else _at(path[i])
			if await _fight():
				lastp = p2()
				continue
			face(to - here)
			Input.action_press("move_fwd")
			if quiet: Input.action_press("crouch")
			elif sprint and G.player.stamina > 30.0: Input.action_press("sprint")
			elif G.player.stamina < 5.0: Input.action_release("sprint")
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			walked += lastp.distance_to(p2())
			still = still + dt if lastp.distance_to(p2()) < 0.4 * dt else 0.0
			lastp = p2()
			if G.player.frozen:
				still = 0.0
			if still > 1.5:
				var e := grid
				var ahead := _cell(here + (to - here).normalized() * 1.2)
				if e.is_in_boundsv(ahead) and ahead != _free(goal):
					e.set_point_solid(ahead)
				# Schritt zur Seite, dann neu suchen
				face((to - here).orthogonal() * (1.0 if randf() < 0.5 else -1.0) - (to - here) * 0.5)
				Input.action_press("move_fwd")
				for k in 8:
					await get_tree().process_frame
				break
			if i >= path.size() and here.distance_to(goal) > 6.0 and still > 0.8:
				break
	release()
	log_line("STECKT: Ziel %s, stehe %s, noch %.1f m" % [str(goal.round()), str(p2().round()), p2().distance_to(goal)])
	return false

## geradeaus (im und am Bauwagen, in der Hütte)
func walk_straight(p: Vector3, r := 0.5, max_s := 6.0) -> bool:
	var goal := Vector2(p.x, p.z)
	var t := 0.0
	while t < max_s and p2().distance_to(goal) > r:
		face(goal - p2())
		Input.action_press("move_fwd")
		await get_tree().process_frame
		t += get_process_delta_time()
	release()
	return p2().distance_to(goal) <= r

## Hinsehen und [E]. want = Teil der Beschriftung, die erscheinen muss
func use(p: Vector3, want := "") -> bool:
	for k in 3:
		look_at_point(p)
		await frames(2)
		var pr: String = G.hud.prompt.text if G.hud.prompt_box.visible else ""
		if pr != "" and (want == "" or want.to_lower() in pr.to_lower()):
			await press("use")
			await frames(2)
			return true
		if want != "" and k == 2:
			log_line("KEIN PROMPT „%s“ (zu sehen: „%s“), Abstand %.1f m" % [want, pr, G.player.eye_pos().distance_to(p)])
	return false

func wait_until(f: Callable, max_s: float, why: String) -> bool:
	var t := 0.0
	while not f.call():
		if t > max_s or G.over:
			check("Warten auf " + why, false, "nach %.0f s aufgegeben" % t)
			return false
		if not await _fight():
			await get_tree().process_frame
		t += get_process_delta_time()
	return true

# ---------------- Verteidigung ----------------
## true = dieses Bild gehörte dem Kampf
func _fight() -> bool:
	var cr = G.creature
	var pl = G.player
	if pl.hp < last_hp - 1.0:
		hurt_n += 1
		log_line("getroffen (%.0f)" % (last_hp - pl.hp))
	last_hp = pl.hp
	if cr.state != last_state:
		last_state = cr.state
		foes[last_state] = int(foes.get(last_state, 0)) + 1
		dodged = false
	shot_t -= get_process_delta_time()
	if pl.in_cabin and not pl.frozen and cr.state == "window" and cr.state_time > 2.0: # Gesicht am Fenster: ein Foto, sonst stillhalten
		var cb = G.camp.cabin
		pl.flash_on = false
		if G.progress.has_proof() or cr.data.has("bot"):
			return true
		cr.data["bot"] = true
		G.items.select(1)
		await frames(12)
		look_at_point(cr.head_marker.global_position)
		await frames(3)
		await press("fire")
		await frames(5)
		log_line("Fensterfoto: Bild %s, Fenster %d, Linie frei %s" % [G.items.creature_photos, int(cr.data.get("win", -1)), not cr.line_blocked(pl.eye_pos(), cr.head_marker.global_position)])
		return true
	if pl.in_cabin or pl.frozen or not G.items.has_gear or not cr.alive or cr.state == "script":
		return false
	var d: float = cr.distance_to_player()
	# Bild vom Biest für den Hubschrauber: wenn es droht oder beobachtet, erst die Kamera
	if not G.progress.has_proof() and d < 45.0 and not cr.data.has("bot") and (cr.state == "bluff" and cr.data.has("stop") or cr.state in ["watch", "freeze"]):
		cr.data["bot"] = true
		release()
		G.items.select(1)
		look_at_point(cr.chest_marker.global_position)
		await frames(10)
		look_at_point(cr.chest_marker.global_position)
		await frames(2)
		await press("fire")
		await frames(5)
		log_line("Biest fotografiert: %d Bilder, %.0f m" % [G.items.creature_photos, d])
		return true
	if cr.state in ["charge", "bluff", "stagger", "recover"] and d < 45.0:
		Input.action_release("sprint")
		Input.action_release("move_fwd")
		G.items.select(0)
		look_at_point(cr.chest_marker.global_position + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.9) # kein Meisterschütze
		if cr.state == "charge" and str(cr.data.get("step", "")) == "leap" and not dodged:
			dodged = true
			if randf() < 0.6:
				pl.dodge(pl.global_transform.basis.x * (1.0 if randf() < 0.5 else -1.0))
		if shot_t <= 0.0 and G.items.reloading <= 0.0 and cr.state != "bluff":
			shot_t = 1.6
			Input.action_press("fire")
		await get_tree().process_frame
		Input.action_release("fire")
		return true
	return false

# ---------------- Bausteine ----------------
func into_cabin() -> bool:
	var cab = G.camp.cabin
	if G.player.in_cabin:
		return true
	if not await go_to(cab.door_outside, 0.8):
		return false
	if not cab.door_open:
		await use(cab.door_pos(), "Tür öffnen")
	await walk_straight(cab.door_pos() + (cab.door_pos() - cab.door_outside) * Vector3(1, 0, 1) * 0.55, 0.4)
	await frames(6)
	if not G.player.in_cabin:
		log_line("nicht im Wagen: %s" % str(cab.to_local(G.player.global_position)))
	return G.player.in_cabin

func out_of_cabin() -> void:
	var cab = G.camp.cabin
	if not G.player.in_cabin:
		return
	await walk_straight(cab.door_pos() + (cab.door_pos() - cab.door_outside) * Vector3(1, 0, 1) * 0.55, 0.45)
	if not cab.door_open:
		await use(cab.door_pos(), "Tür öffnen")
	await walk_straight(cab.door_outside, 0.6)

func at_radio() -> void:
	if await into_cabin():
		await walk_straight(G.camp.cabin.radio_pos, 1.1)
		await use(G.camp.cabin.radio_pos, "Funk")

func feed_fire(to := 80.0) -> void:
	for k in 5:
		if G.camp.fuel >= to:
			return
		if G.camp.wood <= 0:
			if G.camp.pile <= 0 and G.camp.pile_day == G.day:
				return
			await go_to(G.camp.pile_pos, 2.2)
			for w in 3:
				await use(G.camp.pile_pos + Vector3.UP * 0.5, "Holz")
			if G.camp.wood <= 0:
				return
		await go_to(G.camp.fire_pos, 2.3)
		await use(G.camp.fire_pos + Vector3.UP * 0.4)

func photograph(p: Vector3) -> bool:
	G.items.select(1)
	look_at_point(p)
	await frames(10)
	var ev := G.evidence
	await press("fire")
	await frames(20)
	return G.evidence > ev

# ---------------- Akt 1: Tag 1 bis zum freien Teil ----------------
func _step_done(what: String, want: Array) -> void:
	check(what, G.flow.step in want, "Schritt „%s“ nach %.0f s" % [G.flow.step, G.clock - t0])

func _akt1() -> void:
	var F = G.flow
	F.begin()
	await wait_until(func(): return F.step == "wood", 40.0, "Ende der Anfangsszene")
	_step_done("Anfangsszene", ["wood"])
	for s in F.sticks:
		if F.step != "wood":
			break
		await go_to(s["pos"], 1.6)
		await use(s["pos"] + Vector3.UP * 0.7, "Reisig")
		await frames(4)
	_step_done("Holz gesammelt", ["fire"])
	await go_to(G.camp.fire_pos, 2.3)
	await use(G.camp.fire_pos + Vector3.UP * 0.4)
	await frames(4)
	_step_done("Feuer brennt", ["gen"])
	var can: Vector3 = G.camp.pickup_home * Vector3(-0.8, 1.3, -0.55)
	await go_to(can, 2.0)
	await use(can, "kanister")
	await go_to(G.camp.gen_pos, 1.8)
	await use(G.camp.gen_pos + Vector3.UP * 0.6, "Benzin")
	await use(G.camp.gen_pos + Vector3.UP * 0.6, "einschalten")
	await frames(4)
	_step_done("Generator läuft", ["crate"])
	await go_to(G.camp.crate_pos, 1.9)
	await use(G.camp.crate_pos + Vector3.UP * 0.6)
	await frames(4)
	_step_done("Ausrüstung", ["call1"])
	await wait_until(func(): return not G.hud.say_busy(), 60.0, "Ruhe am Funk")
	await at_radio()
	await wait_until(func(): return F.step == "hunt", 90.0, "Georges ersten Funkspruch")
	_step_done("Erster Funk", ["hunt"])
	await out_of_cabin()
	var tp: Vector3 = F._track_pts()[0]
	await go_to(tp, 2.0)
	await use(tp + Vector3.UP * 0.3, "Fährte")
	G.items.select(2)
	await frames(10)
	await press("fire")
	await frames(10)
	check("Wildkamera am Wechsel", F._cam_at_spot())
	await _hunt_deer()
	_step_done("Reh erlegt", ["wait", "call18", "hut"])
	log_line("zurück ins Camp")
	await into_cabin()
	if F.step == "wait":
		await walk_straight(G.camp.cabin.cot_pos, 0.9)
		await use(G.camp.cabin.cot_pos, "Ausruhen")
	await wait_until(func(): return F.step == "hut" and not G.hud.say_busy(), 160.0, "18-Uhr-Funk")
	_step_done("18-Uhr-Funk", ["hut"])
	await out_of_cabin()
	var root := Vector3(G.HUT.x, 0, G.HUT.y)
	for rp: Vector2 in _road_to_hut():
		await go_to(Vector3(rp.x, 0, rp.y), 4.0)
	await go_to(G.story.note_pos, 1.6)
	await use(G.story.note_pos, "Notizbuch")
	check("Notizbuch gelesen", G.read_hut)
	G.hud.close_overlay()
	await frames(4)
	root.y = Terrain.height_at(root.x, root.z)
	await use(root + Vector3(1.75, 1.0, -1.3), "Teller")
	await wait_until(func(): return F.step == "return", 60.0, "Aufbruch zum Rückweg")
	_step_done("Hütte untersucht", ["return"])
	var back := _road_to_hut()
	back.reverse()
	for rp: Vector2 in back:
		await go_to(Vector3(rp.x, 0, rp.y), 4.0, false)
	await go_to(Vector3(G.CAMP.x, 0, G.CAMP.y + 6.0), 4.0, false)
	_step_done("Zurück im Camp", ["report1"])
	check("Verfolger war da", F.flags.has("stalk_steps"))
	await feed_fire()
	await at_radio()
	await wait_until(func(): return F.step == "sleep", 90.0, "Georges Gute-Nacht")
	if G.camp.cabin.door_open:
		await walk_straight(G.camp.cabin.door_pos() + (G.camp.cabin.door_pos() - G.camp.cabin.door_outside) * Vector3(1, 0, 1) * 0.55, 0.45)
		await use(G.camp.cabin.door_pos(), "schließen")
	await walk_straight(G.camp.cabin.cot_pos, 0.9)
	await use(G.camp.cabin.cot_pos, "Schlafen")
	await wait_until(func(): return F.step == "call_d2", 90.0, "den Morgen")
	_step_done("Nacht 1", ["call_d2"])
	await frames(30)
	await wait_until(func(): return not G.hud.say_busy() and not G.player.frozen, 40.0, "Ruhe am Morgen")
	if not G.camp.has_power():
		await go_to(G.camp.gen_pos, 1.8)
		await use(G.camp.gen_pos + Vector3.UP * 0.6)
	await at_radio()
	await wait_until(func(): return F.step == "trail", 90.0, "Funk am zweiten Tag")
	_step_done("Funk Tag 2", ["trail"])
	await out_of_cabin()
	var pg: Vector3 = G.story.page_pos(0)
	await go_to(pg, 1.6)
	await use(pg, "Tagebuchseite")
	G.hud.close_overlay()
	await wait_until(func(): return F.step == "report_d2", 40.0, "Fund der ersten Seite")
	await wait_until(func(): return not G.hud.say_busy(), 40.0, "Gedanken")
	await at_radio()
	await wait_until(func(): return F.step == "free", 120.0, "Beginn des freien Teils")
	_step_done("Freier Teil", ["free"])

func _road_to_hut() -> Array:
	var out := []
	var on := false
	var road: Array[Vector2] = Terrain.road
	var a := 0
	var b := 0
	for i in road.size():
		if road[i].distance_to(G.CAMP) < road[a].distance_to(G.CAMP): a = i
		if road[i].distance_to(G.HUT) < road[b].distance_to(G.HUT): b = i
	for i in range(a, b + (1 if b >= a else -1), 1 if b >= a else -1):
		out.append(road[i])
	return out

func _hunt_deer() -> bool:
	for k in 8:
		var best = null
		var bd := 130.0
		for a in G.wildlife.animals:
			var d: float = a.position.distance_to(G.player.global_position)
			if a.kind == "deer" and a.alive and not a.young and d < bd:
				bd = d
				best = a
		if best == null:
			await go_to(Vector3(G.flow.hunt_spot.x, 0, G.flow.hunt_spot.y), 25.0, false, true, 60.0)
			await frames(30)
			continue
		if bd > 42.0:
			await go_to(best.position, 40.0, false, bd < 70.0, 40.0)
			continue
		G.items.select(0)
		await frames(10)
		Input.action_press("crouch")
		Input.action_press("aim")
		for s in 40:
			look_at_point(best.position + Vector3.UP * 0.8 * best.scl)
			await get_tree().process_frame
		if not G.creature.line_blocked(G.player.eye_pos(), best.position + Vector3.UP * 0.8):
			await press("fire")
			await frames(12)
		else:
			release()
			await go_to(best.position, maxf(6.0, bd - 8.0), false, true, 12.0)
		release()
		if not best.alive:
			log_line("Reh erlegt auf %.0f m" % bd)
			await go_to(best.position, 1.8, false)
			await use(best.position + Vector3.UP * 0.3, "Fleisch")
			return true
	return false

# ---------------- Akt 2 und 3: freier Teil ----------------
func _akt2(kill: bool) -> void:
	G.flow.debug_jump("free")
	G.time = 24.0 + 9.5
	G.items.select(0)
	G.read_hut = true
	await frames(10)
	var day_ev := G.evidence
	while not G.over and G.day < 12:
		log_line("—— Tag %d beginnt, Beweise gestern +%d" % [G.day, G.evidence - day_ev])
		day_ev = G.evidence
		await _day(kill)
		if G.over:
			break
		await _evening()
		if G.over:
			break
		if kill and (G.progress.big_caliber or G.day >= 5):
			await _beast_hunt()
		elif G.progress.extract_ready:
			await _fly_out()
		else:
			await _sleep_night()
	check("Ende erreicht", G.over, "Tag %d, %s, Biest %.0f/%.0f" % [G.day, "Biest tot" if not G.creature.alive else "Biest lebt", G.creature.hp, G.creature.max_hp])

func _targets() -> Array:
	var out := []
	for c in G.clues.list:
		if not c["documented"]:
			out.append({"pos": c["pos"], "kind": "foto", "c": c})
	for i in 7:
		if not G.story.found.has(i):
			out.append({"pos": G.story.page_pos(i), "kind": "seite"})
	for id in G.PLACES:
		if not G.places.found.has(id):
			out.append({"pos": G.places.note_at[id], "kind": "ort", "id": id})
	var m: Dictionary = G.events.mark()
	if not m.is_empty() and str(m["kind"]) in ["sichtung", "kamera", "schlingen"]:
		out.append({"pos": Vector3(m["x"], Terrain.height_at(m["x"], m["z"]), m["z"]), "kind": "auftrag", "task": m})
	if G.flow.roadblock_on() and G.progress.crate.size() > 0:
		out.append({"pos": G.flow.drop_pos, "kind": "lieferung"})
	return out

var _skip := {}

func _day(_kill: bool) -> void:
	await out_of_cabin()
	if G.crate_ready_day <= G.day:
		await go_to(G.camp.crate_pos, 1.9)
		await use(G.camp.crate_pos + Vector3.UP * 0.6)
	await feed_fire(60.0)
	if G.camp.cans > 0 and G.camp.gas < 75.0:
		await go_to(G.camp.gen_pos, 1.8)
		await use(G.camp.gen_pos + Vector3.UP * 0.6, "Benzin")
	while fmod(G.time, 24.0) < 18.0 and G.player.hp > 35.0 and not G.over:
		if G.progress.unreported() >= 8:
			await at_radio()
			await _report()
			await out_of_cabin()
		var best = null
		var bs := 1e9
		for t in _targets():
			var key := str((t["pos"] as Vector3).round())
			if _skip.get(key, 0) >= 2:
				continue
			var d: float = G.player.global_position.distance_to(t["pos"])
			if t["kind"] in ["auftrag", "lieferung"]:
				d *= 0.4
			if d < bs:
				bs = d
				best = t
		if best == null:
			log_line("nichts mehr zu finden")
			await wait_until(func(): return fmod(G.time, 24.0) >= 18.0, 400.0, "den Abend")
			return
		var k := str((best["pos"] as Vector3).round())
		_skip[k] = int(_skip.get(k, 0)) + 1
		var p: Vector3 = best["pos"]
		match str(best["kind"]):
			"foto":
				if await go_to(p, 4.5, false):
					if not await photograph(p):
						await go_to(p, 2.4, false)
						await photograph(p)
					if best["c"]["type"] == "scratch":
						await go_to(p, 1.8, false)
						await use(p, "Haarprobe")
			"seite":
				if await go_to(p, 1.6, false):
					await use(p, "Seite")
					G.hud.close_overlay()
			"ort":
				if await go_to(p, 1.7, false):
					await use(p, "Lesen")
					G.hud.close_overlay()
					var lp: Vector3 = G.places.loot_at[best["id"]]
					await go_to(lp, 1.8, false)
					await use(lp, "Kiste")
			"lieferung":
				await go_to(p, 2.0)
				await use(p + Vector3.UP * 0.6, "Lieferung")
			"auftrag":
				_skip.erase(k)
				await _do_task(best["task"], p)

func _do_task(m: Dictionary, p: Vector3) -> void:
	await go_to(p, 3.0, false)
	match str(m["kind"]):
		"kamera":
			G.items.select(2)
			await frames(10)
			await press("fire")
		"sichtung":
			for q in G.clues.prints:
				if q != null and q["track"] in [m["track"], m["track"] + 1]:
					await go_to(Vector3(q["x"], 0, q["z"]), 2.5, false)
					await photograph(Vector3(q["x"], q["y"], q["z"]))
					break
		"schlingen":
			for s in m["sn"]:
				var sp := Vector3(s[0], Terrain.height_at(s[0], s[1]), s[1])
				await go_to(sp, 1.6, false)
				await use(sp + Vector3.UP * 0.3)
	await frames(10)
	if not m["done"]:
		_skip[str(p.round())] = 2
		log_line("Auftrag %s nicht erledigt" % m["kind"])
	else:
		log_line("Auftrag %s erledigt" % m["kind"])

func _report() -> void:
	await wait_until(func(): return not G.hud.say_busy(), 90.0, "Ruhe am Funk")
	for k in 4:
		if G.overlay != "radio":
			await use(G.camp.cabin.radio_pos, "Funk")
			await wait_until(func(): return not G.hud.say_busy(), 90.0, "Funkgespräch")
	if G.overlay == "radio":
		await press("reload")
		log_line("gemeldet: %d Punkte" % G.progress.reported)
		if G.progress.extract_ready and G.progress.heli.is_empty() and str(G.main.args.get("akt", "1")) == "2":
			await press("heli")
			log_line("Hubschrauber gerufen für %s" % G.fmt_time(G.progress.heli.get("at", 0.0)))
	await press("use")
	G.hud.close_overlay()

func _evening() -> void:
	await feed_fire(95.0)
	if not G.camp.has_power():
		await go_to(G.camp.gen_pos, 1.8)
		await use(G.camp.gen_pos + Vector3.UP * 0.6)
		if not G.camp.gen_on:
			await use(G.camp.gen_pos + Vector3.UP * 0.6)
	await at_radio()
	if G.camp.has_power():
		await _report()
	if G.player.hp < 80.0 and G.camp.medkits > 0:
		await walk_straight(G.camp.cabin.medkit_pos, 0.8)
		await use(G.camp.cabin.medkit_pos, "Wunden")

func _shut_door() -> void:
	var cab = G.camp.cabin
	if cab.door_open:
		await walk_straight(cab.door_pos() + (cab.door_pos() - cab.door_outside) * Vector3(1, 0, 1) * 0.55, 0.45)
		await use(cab.door_pos(), "schließen")

func _sleep_night() -> void:
	await into_cabin()
	await _shut_door()
	var d := G.day
	if fmod(G.time, 24.0) > 6.5 and fmod(G.time, 24.0) < 18.5 and G.flow.sleep_block(true) == "": # verletzt zurück: hinlegen
		await walk_straight(G.camp.cabin.cot_pos, 0.9, 3.0)
		await use(G.camp.cabin.cot_pos, "")
		await wait_until(func(): return not G.player.frozen, 30.0, "Ausruhen")
		log_line("tagsüber geruht")
	await wait_until(func(): return fmod(G.time, 24.0) >= 21.1 or fmod(G.time, 24.0) < 5.0 or G.day > d, 300.0, "Schlafenszeit")
	var t := 0.0
	while G.day == d and not G.over and t < 900.0:
		if not G.camp.cabin.door_open and not G.player.frozen and G.flow.sleep_block() == "" and G.player.in_cabin:
			await walk_straight(G.camp.cabin.cot_pos, 0.9, 3.0)
			await use(G.camp.cabin.cot_pos, "Schlafen")
			await frames(90)
		await _fight()
		await get_tree().process_frame
		t += get_process_delta_time()
	log_line("Nacht vorbei")
	await wait_until(func(): return not G.player.frozen, 30.0, "Aufwachen")

func _fly_out() -> void:
	if G.progress.heli.is_empty():
		log_line("kein Hubschrauber gerufen?")
		return
	await into_cabin()
	await _shut_door()
	await wait_until(func(): return G.progress.heli["state"] == "landed", 1200.0, "die Landung")
	await out_of_cabin()
	await go_to(G.progress.heli["lz"], 3.5)
	await frames(10)

## Nachts mit Köder und Falle ansitzen und schießen, bis es liegt
func _beast_hunt() -> void:
	await out_of_cabin()
	var cr = G.creature
	var c := Vector2(G.lair["x"], G.lair["z"])
	var spot: Vector2 = G.CAMP + (c - G.CAMP).normalized() * minf(110.0, G.CAMP.distance_to(c) * 0.5)
	await go_to(Vector3(spot.x, 0, spot.y), 3.0)
	if G.items.counts["trap"] > 0:
		G.items.select(3)
		await frames(10)
		await press("fire")
	G.items.select(4)
	await frames(10)
	await press("fire")
	var back := spot + (G.CAMP - spot).normalized() * 24.0
	await go_to(Vector3(back.x, 0, back.y), 2.0)
	G.items.select(0)
	Input.action_press("crouch")
	var d := G.day
	var t := 0.0
	while G.day == d and cr.alive and not G.over and G.player.hp > 0.0:
		var dt := get_process_delta_time()
		t += dt
		if await _fight():
			Input.action_press("crouch")
			continue
		var dist: float = cr.distance_to_player()
		if dist < 60.0 and shot_t <= 0.0 and G.items.reloading <= 0.0 and not G.creature.line_blocked(G.player.eye_pos(), cr.chest_marker.global_position):
			look_at_point(cr.chest_marker.global_position + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.7)
			await press("fire")
			shot_t = 2.0
		if G.player.hp < 30.0:
			log_line("Rückzug")
			await go_to(Vector3(G.CAMP.x, 0, G.CAMP.y + 4.0), 3.0)
			await _evening()
			await _sleep_night()
			return
		await get_tree().process_frame
	release()
	log_line("Ansitz vorbei nach %.0f s, Biest %.0f/%.0f, Munition %d+%d" % [t, cr.hp, cr.max_hp, G.items.mag, G.items.reserve])
	if not cr.alive:
		await wait_until(func(): return G.over, 60.0, "das Ende")
