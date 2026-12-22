extends "res://scripts/selftest.gd"
const SaveGame := preload("res://scripts/save.gd")
## Zweiter Teil des Selbsttests (Start: -- --selftest --teil=2): Sinne, Verstecken, Kampf, verlassene Orte, Speichern.
## Eigener Lauf, damit beide Teile gleichzeitig geprüft werden können.

var pl
var cr
var sn

func secs(t: float) -> void:
	await get_tree().create_timer(t).timeout

## wartet, bis cond wahr ist (höchstens t Sekunden)
func until(cond: Callable, t: float) -> bool:
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()

func put(o: Vector3) -> void:
	var p: Vector3 = pl.global_position + o
	cr.global_position = Vector3(p.x, Terrain.height_at(p.x, p.z), p.z)

func fresh(st := "freeze") -> void: # Biest gesund, ruhig, ahnungslos
	cr.hp = cr.max_hp
	cr.encounter_dmg = 0.0
	cr.stag = 0.0
	cr.stag_cool = 0.0
	cr.aware = 0.0
	cr.lkp = Vector3.INF
	cr.last_strike = -99.0
	cr.last_seen = -99.0
	cr.via = {}
	cr.frenzy_on = false
	cr.frenzy_left = 0
	pl.hp = 100.0
	pl.stamina = 100.0
	pl.exhaust = 0.0
	cr.set_state(st, {"t": 9999.0, "next": "leave"} if st == "freeze" else {})

func run() -> void:
	G.lang = "de"
	await frames(5)
	pl = G.player
	cr = G.creature
	sn = G.senses
	G.camp.fuel = 100.0
	pl.flash_on = false
	G.weather.set_kind("klar", 99.0)
	fresh()
	cr.global_position = Vector3(300, 0, 300)
	# ---------- Wind und Geruch ----------
	pl.spawn(Vector3(-20, 0, 120), 0.0)
	sn.set_wind(Vector2(0, -1), 0.6, 999.0) # weht nach Norden
	var pp: Vector3 = pl.global_position
	var lee: float = sn.smell(pp + Vector3(0, 0, -25))
	var luv: float = sn.smell(pp + Vector3(0, 0, 25))
	check("Geruch trägt mit dem Wind", lee > 0.3 and luv == 0.0, "25 m davor %.2f, dahinter %.2f" % [lee, luv])
	var deer = G.wildlife.make("deer", pp.x, pp.z - 25.0, 0)
	deer.state = "idle"
	deer.t = 99.0
	await secs(0.3)
	check("Reh wittert den Spieler im Wind", deer.state == "flee", deer.state)
	G.wildlife.remove(deer)
	sn.set_wind(Vector2(0, 1), 0.6, 999.0)
	Input.action_press("crouch")
	await secs(0.5)
	deer = G.wildlife.make("deer", pp.x, pp.z - 25.0, 0)
	deer.state = "idle"
	deer.t = 99.0
	await secs(0.5)
	check("Gegen den Wind bleibt das Reh ruhig", deer.state != "flee", deer.state)
	G.wildlife.remove(deer)
	# ---------- Luft anhalten ----------
	Input.action_press("sprint")
	await secs(0.6)
	var held: bool = sn.holding and sn.air < 1.0
	var quiet: float = sn.loud()
	Input.action_release("sprint")
	await secs(0.2)
	check("Luft anhalten macht leise", held and quiet < 1.0 and sn.loud() >= 6.0, "%.1f m statt %.1f m" % [quiet, sn.loud()])
	# ---------- Verstecken und Suchen ----------
	G.time = 24.5
	cr.anger = 1
	var spot := Vector3(-20, 0, 120)
	pl.spawn(spot, 0.0)
	await secs(0.5)
	check("Geduckt im Dunkeln schwer zu sehen", sn.hidden, "Sichtbarkeit %.2f" % sn.visib)
	fresh()
	put(Vector3(0, 0, 34)) # hinter dem Spieler: sieht er es, reagiert es darauf
	cr.set_state("stalk", {"timer": 60.0, "offset": 0.0, "dist": 34.0})
	cr.aware = 0.35
	sn.set_wind(Vector2(0, -1), 0.5, 999.0)
	var lost: bool = await until(func(): return cr.state == "search", 9.0)
	check("Biest verliert den Versteckten und sucht", lost, "%s, aufmerksam %.2f" % [cr.state, cr.aware])
	await shot("t2_suche")
	cr.set_state("search")
	cr.aware = 0.0
	cr.data = {"pts": [Vector2(cr.global_position.x, cr.global_position.z)], "i": 0, "wait": 0.0}
	var gave_up: bool = await until(func(): return cr.state in ["leave", "roam"], 8.0)
	check("Suche ohne Fund: es zieht weiter", gave_up and int(G.stats.get("evaded", 0)) >= 1, cr.state)
	fresh()
	put(Vector3(0, 0, -16))
	cr.set_state("search")
	pl.battery = 100.0
	pl.flash_on = true
	look_at_point(cr.chest_marker.global_position)
	Input.action_release("crouch")
	var got: bool = await until(func(): return cr.state in ["bluff", "charge"], 6.0)
	check("Lampe verrät den Versteckten", got, cr.state)
	pl.flash_on = false
	# ---------- Finte ----------
	fresh()
	put(Vector3(0, 0, -20))
	cr.set_state("bluff")
	var stood: bool = await until(func(): return cr.state == "leave", 9.0)
	check("Finte: Stehenbleiben – es dreht ab", stood and pl.hp >= 100.0, "%s, Leben %.0f" % [cr.state, pl.hp])
	fresh()
	put(Vector3(0, 0, -20))
	cr.set_state("bluff")
	await until(func(): return cr.data.has("stop"), 6.0)
	Input.action_press("move_back")
	Input.action_press("sprint")
	var chased: bool = await until(func(): return cr.state == "charge", 3.0)
	Input.action_release("move_back")
	Input.action_release("sprint")
	check("Finte: Wegrennen – es greift an", chased, cr.state)
	# ---------- Sprung und Ausweichen ----------
	pl.spawn(spot, 0.0)
	fresh()
	put(Vector3(0, 0, -12))
	cr.set_state("charge")
	await until(func(): return pl.hp < 100.0 or cr.state == "recover", 8.0)
	check("Sprung trifft den Stehenden", pl.hp < 100.0, "Leben %.0f, %s" % [pl.hp, cr.state])
	pl.spawn(spot, 0.0)
	fresh()
	put(Vector3(0, 0, -12))
	cr.set_state("charge")
	await until(func(): return cr.data.get("step", "") == "leap", 8.0)
	var from: Vector3 = pl.global_position
	Input.action_press("move_left")
	await get_tree().physics_frame
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	var dodged: bool = await until(func(): return cr.state == "recover" or pl.hp < 100.0, 3.0)
	Input.action_release("move_left")
	check("Ausweichsprung", dodged and pl.hp >= 100.0 and pl.stamina < 95.0 and from.distance_to(pl.global_position) > 1.2, "Leben %.0f, %.1f m, %s" % [pl.hp, from.distance_to(pl.global_position), cr.state])
	await shot("t2_daneben")
	var h0: float = cr.hp
	cr.set_state("recover", {"t": 5.0})
	cr.take_damage(10.0, "chest")
	check("Treffer nach dem Ausweichen ×1,5", absf(h0 - cr.hp - 15.0) < 0.01, "%.1f" % (h0 - cr.hp))
	# ---------- Taumeln und Verletzungen ----------
	fresh()
	put(Vector3(0, 0, -30))
	cr.set_state("charge")
	await frames(2)
	cr.take_damage(30.0, "chest")
	cr.take_damage(30.0, "chest")
	check("Zwei schnelle Treffer: es taumelt", cr.state == "stagger", cr.state)
	await secs(0.6)
	await shot("t2_taumeln")
	cr.limbs = {"legs": 0.0, "arm": 0.0, "head": 0.0}
	fresh()
	for part in ["legs", "legs", "legs", "arm", "arm"]:
		cr.take_damage(20.0, part)
		cr.hp = cr.max_hp
	check("Bein lahm, Arm hängt", cr.limp > 0.0 and cr.arm_hurt and not cr.can_throw())
	var ev0: int = G.evidence
	cr.take_damage(70.0, "head")
	cr.hp = cr.max_hp
	cr.take_damage(70.0, "head")
	check("Geweih bricht ab", not cr.antler.visible and G.hunt.antler_piece != null)
	var ap: Vector3 = G.hunt.antler_piece.global_position
	pl.spawn(ap + Vector3(1, 0, 0), 0.0)
	await frames(2)
	for c in G.hunt.interactables():
		if str(c["label"]).contains("Geweih"):
			c["use"].call()
	check("Geweihstück +4", G.evidence == ev0 + 4 and G.hunt.antler_piece == null)
	# ---------- Letztes Gefecht ----------
	fresh()
	pl.spawn(Vector3(G.lair["x"] + 14.0, 0, G.lair["z"]), 0.0)
	cr.global_position = Vector3(G.lair["x"], Terrain.height_at(G.lair["x"], G.lair["z"]), G.lair["z"])
	cr.hp = cr.max_hp * 0.3
	cr.encounter_dmg = cr.max_hp
	cr.take_damage(5.0, "chest")
	check("Letztes Gefecht an der Höhle", cr.last_stand and cr.state == "charge" and cr.frenzy_on, cr.state)
	fresh()
	cr.last_stand = false
	# ---------- Verlassene Orte ----------
	var pc = G.places
	var ev1: int = G.evidence
	for id in G.PLACES:
		pl.spawn(pc.loot_at[id] + Vector3(0.6, 0, 0.6), 0.0)
		pl.global_position = pc.loot_at[id] + Vector3(0.6, 0.2, 0.6)
		var n := 0
		for c in pc.interactables():
			if str(c["label"]).contains("Kiste") or str(c["label"]).contains("Lesen"):
				c["use"].call()
				n += 1
		G.hud.close_overlay()
		if n < 2: # Schriftstück liegt weiter weg als die Kiste
			pl.global_position = pc.note_at[id] + Vector3(0.5, 0.2, 0.5)
			for c in pc.interactables():
				if str(c["label"]).contains("Lesen"):
					c["use"].call()
			G.hud.close_overlay()
	check("Alle Orte: gelesen und geplündert", pc.found.size() == 5 and pc.looted.size() == 5 and G.evidence == ev1 + 5, "%d/%d, Beweise +%d" % [pc.found.size(), pc.looted.size(), G.evidence - ev1])
	check("Orte im Tagebuch und auf der Karte", pc.journal_text().contains("1974") and pc.map_marks().size() == 5)
	pc.climb()
	await secs(0.4)
	check("Auf dem Feuerwachturm", pl.elevated and pl.global_position.y > pc.tower["y0"] - 0.1, "y %.1f / %.1f" % [pl.global_position.y, pc.tower["y0"]])
	await shot("t2_turm")
	var ft: Vector3 = pc.tower["foot"]
	fresh()
	cr.global_position = Vector3(ft.x + 7.0, Terrain.height_at(ft.x + 7.0, ft.z), ft.z)
	cr.set_state("charge")
	await until(func(): return int(pc.tower["shakes"]) >= 1, 6.0)
	check("Turm hält dem Biest stand", int(pc.tower["shakes"]) >= 1 and pl.hp >= 100.0 and pl.elevated, "%d Stöße, Leben %.0f" % [pc.tower["shakes"], pl.hp])
	G.hunt.climb(pc.tower, false)
	# ---------- Aufträge ----------
	var ex = G.events
	G.time = 13.0
	fresh()
	cr.global_position = Vector3(300, 0, 300)
	ex.new_task("schlingen")
	var sn0: Array = ex.task["sn"][0]
	pl.spawn(Vector3(sn0[0] + 1.6, 0, sn0[1] + 1.6), 0.0)
	await frames(3)
	look_at_point(Vector3(sn0[0], Terrain.height_at(sn0[0], sn0[1]) + 0.8, sn0[1]))
	await frames(3)
	await shot("t2_schlinge")
	var ts: Dictionary = JSON.parse_string(JSON.stringify(ex.to_save()))
	ex.from_save(ts)
	for i in 3:
		pl.spawn(Vector3(ex.task["sn"][i][0] + 1.0, 0, ex.task["sn"][i][1]), 0.0)
		ex.interactables()[0]["use"].call()
	await frames(3)
	check("Auftrag Schlingen (auch nach dem Laden)", ex.task["done"])
	ex.new_task("relais")
	var rp := Vector3(ex.task["x"], 0, ex.task["z"])
	pl.spawn(rp + Vector3(1.0, 0, 5.0), 0.0)
	await frames(3)
	look_at_point(Vector3(rp.x, Terrain.height_at(rp.x, rp.z) + 2.6, rp.z))
	await frames(3)
	await shot("t2_relais")
	ex.interactables()[0]["use"].call()
	pl.spawn(rp + Vector3(0, 0, 30.0), 0.0)
	await frames(3)
	check("Relais: weglaufen bricht ab", float(ex.task["boot"]) < 0.0)
	pl.spawn(rp + Vector3(0, 0, 4.0), 0.0)
	await frames(2)
	ex.interactables()[0]["use"].call()
	ex.task["boot"] = 0.3
	await secs(0.6)
	check("Auftrag Relais", ex.task["done"])
	ex.new_task("ansitz")
	G.time = 21.0
	G.nights = 1
	for st in G.hunt.stands:
		if Vector2(st["root"].global_position.x - ex.task["x"], st["root"].global_position.z - ex.task["z"]).length() < 3.0:
			G.hunt.climb(st, true)
	await secs(0.3)
	var sat: float = ex.task.get("sat", 0.0)
	ex.task["sat"] = 1.499
	await secs(0.3)
	check("Auftrag Ansitz", sat > 0.0 and ex.task["done"], "gesessen %.3f h" % sat)
	ex.new_task("sichtung")
	ts = JSON.parse_string(JSON.stringify(ex.to_save()))
	ex.from_save(ts)
	check("Sichtung nach dem Laden lösbar", G.clues.tracks.has(ex.task["track"]) and not ex.task["done"])
	# ---------- Nachtereignisse ----------
	G.time = 24.0
	fresh()
	cr.anger = 2
	G.camp.fuel = 0.0
	G.camp.toggle_door(false, false)
	pl.global_position = G.camp.cabin.to_global(Vector3(-0.3, 0.7, 0.2))
	await secs(0.3)
	ex.night_event("klopfen")
	await secs(0.5)
	var kn: bool = not ex._knock.is_empty() and cr.state == "leave"
	G.camp.toggle_door(true, false)
	await frames(3)
	check("Klopfen an der Tür", kn and ex._knock.is_empty() and pl.in_cabin)
	G.camp.fuel = 100.0
	await secs(0.3)
	pl.spawn(Vector3(-20, 0, 60), 0.0)
	var tc: Dictionary = G.items.spawn_placed("trailcam", Vector3(0, Terrain.height_at(0, 40), 40), 0.0, {"num": 7})
	var shots0: int = G.items.cam_shots.size()
	await ex._moved_camera(tc)
	var cd2 := Vector2(tc["pos"].x - G.CAMP.x, tc["pos"].z - G.CAMP.y).length()
	check("Versetzte Wildkamera zeigt das Camp", G.items.cam_shots.size() == shots0 + 1 and cd2 > 30.0 and cd2 < 39.0, "%.0f m vom Feuer" % cd2)
	await secs(0.4)
	if out_dir != "":
		G.items.cam_shots[0]["tex"].get_image().save_png(out_dir + "/t2_kamera.png")
	var trap: Dictionary = G.items.spawn_placed("trap", Vector3(-19.2, Terrain.height_at(-19.2, 117.6), 117.6), 0.0)
	var trap2: Dictionary = G.items.spawn_placed("trap", Vector3(-20.8, Terrain.height_at(-20.8, 117.6), 117.6), 0.0)
	G.items.snap_trap(trap2)
	G.items.spawn_placed("bait", Vector3(-20, Terrain.height_at(-20, 117), 117), 0.0, {"strong": true})
	G.items.spawn_placed("bait", Vector3(-18.6, Terrain.height_at(-18.6, 116.5), 116.5), 0.0)
	G.time = 13.0
	pl.spawn(Vector3(-20, 0, 120), 0.0)
	await frames(3)
	look_at_point(trap["pos"] + Vector3(-0.6, 0, -0.4))
	G.hud.visible = false
	await secs(0.6)
	await shot("t2_fallen")
	G.hud.visible = true
	ex.night_event("kreis")
	G.day += 1
	ex.circle["day"] = G.day
	pl.spawn(Vector3(G.CAMP.x + 32.5, 0, G.CAMP.y), 0.0)
	await frames(4)
	check("Kreis ums Camp bemerkt", ex.circle.is_empty())
	# ---------- Wölfe ----------
	G.time = 24.0
	var wl = G.wildlife
	for a in wl.animals.duplicate():
		if a.kind == "wolf":
			wl.remove(a)
	pl.spawn(Vector3(-20, 0, 60), 0.0)
	wl.spawn_pack()
	var brave: float = wl.nerve
	wl._nerve(20.0)
	check("Rudel verliert den Mut", brave > 0.0 and wl.animals.filter(func(a): return a.kind == "wolf" and a.state != "flee").is_empty())
	for a in wl.animals.duplicate():
		if a.kind == "wolf":
			wl.remove(a)
	# ---------- Fährten im Spielstand ----------
	G.clues.tracks[2]["documented"] = true
	G.clues.tracks[2]["discovered"] = true
	var sc: Dictionary = {}
	for c in G.clues.list:
		if c["type"] == "scratch":
			sc = c
			break
	sc["hair"] = true
	var d0: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.collect()))
	G.clues.tracks[2]["documented"] = false
	sc["hair"] = false
	SaveGame.apply(d0)
	check("Fährten und Haarproben bleiben nach dem Laden erledigt", G.clues.tracks[2]["documented"] and sc["hair"])
	# ---------- Speichern ----------
	fresh()
	cr.global_position = Vector3(300, 0, 300)
	var d: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.collect()))
	check("Spielstand enthält Höhle, Orte, Verletzungen", int(d["g"]["lair"]) == G.lair["index"] and d["places"]["found"].size() == 5 and float(d["creature"]["limbs"]["legs"]) > 0.0)
	pc.found.clear()
	pc.looted.clear()
	cr.limbs = {"legs": 0.0, "arm": 0.0, "head": 0.0}
	cr.apply_limbs()
	SaveGame.apply(d)
	check("Laden stellt sie wieder her", pc.found.size() == 5 and pc.looted.size() == 5 and cr.limp > 0.0 and not cr.antler.visible)
	var old := d.duplicate(true) # Spielstand von vor dem Umbau: Felder fehlen
	for k in ["places", "senses"]:
		old.erase(k)
	old["g"].erase("lair")
	old["creature"].erase("limbs")
	SaveGame.apply(old)
	check("Alter Spielstand lädt", cr.limp == 0.0)
	var idx := {}
	for i in 60:
		G.pick_lair()
		idx[G.lair["index"]] = true
	check("Höhle wechselt", idx.size() == 4, str(idx.keys()))
	print("Selbsttest Teil 2 fertig: %d Fehler" % fails)
	get_tree().quit(1 if fails > 0 else 0)
