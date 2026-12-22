extends "res://scripts/selftest2.gd"
## Vierter Teil des Selbsttests (-- --selftest --teil=4): Lernen des Biests (habits.gd), Blechdosen, Beweiswand, Fotos im Spielstand.

func run() -> void:
	G.lang = "de"
	await frames(5)
	pl = G.player
	cr = G.creature
	sn = G.senses
	var hb = G.habits
	G.camp.fuel = 0.0
	pl.flash_on = false
	G.weather.set_kind("klar", 99.0)
	fresh()
	cr.global_position = Vector3(300, 0, 300)
	G.time = 24.5
	# ---------- Falle neben Köder ----------
	hb.learn("trap", 1.0)
	check("Stufe 1 nach einer Falle", hb.level("trap") == 1)
	hb.learn("trap", 2.0)
	check("Stufe 2", hb.level("trap") == 2 and hb.journal_text() != "")
	pl.spawn(Vector3(-20, 0, 120), 0.0)
	pl.frozen = true
	await secs(0.3)
	var bp: Vector3 = pl.global_position + Vector3(0, 0, -30)
	bp.y = Terrain.height_at(bp.x, bp.z)
	var bait: Dictionary = G.items.spawn_placed("bait", bp, 0.0)
	var trap: Dictionary = G.items.spawn_placed("trap", bp + Vector3(1.0, 0, 0), 0.0)
	var sprung := false
	for i in 6: # 92 %: spätestens nach ein paar Anläufen
		fresh()
		cr.global_position = bp + Vector3(0, 0, -9)
		cr.set_state("bait", {"bait": bait})
		sprung = await until(func(): return not trap["armed"], 7.0)
		if sprung and trap.get("sprung", false):
			break
		G.items.pick_up(trap)
		trap = G.items.spawn_placed("trap", bp + Vector3(1.0, 0, 0), 0.0)
	check("Biest löst die Falle mit einem Stein aus", trap.get("sprung", false) and cr.state != "trapped", cr.state)
	G.items.pick_up(trap)
	G.items.pick_up(bait)
	# ---------- Dosen ----------
	fresh()
	var tp: Vector3 = pl.global_position + Vector3(0, 0, -12)
	tp.y = Terrain.height_at(tp.x, tp.z)
	var tins: Dictionary = G.items.spawn_placed("tins", tp, 0.0)
	cr.global_position = tp + Vector3(0.5, 0, -4)
	var al: int = int(G.stats.get("alarms", 0))
	cr.phase = 2
	cr.anger = 2
	cr.set_state("investigate", {"x": tp.x + 0.5, "z": tp.z + 6.0})
	var rang: bool = await until(func(): return int(G.stats.get("alarms", 0)) > al, 6.0)
	check("Dosen scheppern, wenn es hindurchläuft", rang, cr.state)
	G.time = 13.0
	look_at_point(tp + Vector3.UP * 0.4)
	await secs(0.4)
	await shot("t4_dosen")
	G.time = 24.5
	# ---------- Hochsitz ----------
	fresh()
	cr.anger = 1
	hb.pts["stand"] = 1.5
	var st: Dictionary = G.hunt.stands[0]
	G.hunt.climb(st, true)
	await secs(0.3)
	cr.global_position = st["foot"] + Vector3(14, 0, 14)
	var ok := false
	for i in 40:
		if cr._habit_event():
			ok = true
			break
	check("Es lauert unter dem Hochsitz", ok and cr.state == "lurk", cr.state)
	await until(func(): return cr.data.has("there") or cr.state != "lurk", 12.0)
	G.hunt.climb(st, false)
	await secs(0.5)
	check("Beim Herunterklettern greift es an oder droht", cr.state in ["charge", "bluff", "leave", "freeze", "throw"], cr.state)
	st["weak"] = true
	fresh()
	cr.global_position = Vector3(300, 0, 300)
	G.camp.wood = 1
	var it: Array = G.hunt.interactables().filter(func(c): return str(c["label"]).begins_with("Gelockerte"))
	if not it.is_empty():
		it[0]["use"].call()
	check("Streben lassen sich flicken", it.size() == 1 and not st["weak"] and G.camp.wood == 0)
	# ---------- Dach ----------
	hb.pts["cabin"] = 1.5
	pl.frozen = false
	var cb = G.camp.cabin
	pl.spawn(cb.to_global(Vector3(0, cb.FY + 0.1, 0.3)), 0.0)
	pl.global_position = cb.to_global(Vector3(0, cb.FY + 0.1, 0.3))
	cb.toggle_door(false, false)
	await secs(0.4)
	check("Im Wagen", pl.in_cabin)
	cr.roof_night = -1
	cr.global_position = cb.to_global(Vector3(-1.5, 0, -9))
	ok = false
	for i in 40:
		if cr._habit_event():
			ok = true
			break
	var up: bool = await until(func(): return cr.state == "roof" and str(cr.data.get("step")) == "walk", 6.0)
	await secs(1.5)
	check("Schritte auf dem Dach", ok and up and cr.global_position.y > cb.global_position.y + 2.5, "%s, Höhe %.1f" % [cr.state, cr.global_position.y - cb.global_position.y])
	pl.global_position = cb.to_global(Vector3(1.6, 0.3, 9.0))
	await secs(0.1)
	look_at_point(cr.chest_marker.global_position)
	G.time = 13.0
	await frames(3)
	await shot("t4_dach")
	G.time = 24.5
	var down: bool = await until(func(): return cr.state != "roof", 3.0)
	check("Draußen gesehen: es springt herunter", down, cr.state)
	# ---------- Am Fenster ----------
	fresh()
	cr.phase = 1
	pl.spawn(cb.to_global(Vector3(-1.6, cb.FY + 0.1, 0)), 0.0)
	pl.global_position = cb.to_global(Vector3(-1.6, cb.FY + 0.05, -0.3))
	G.camp.toggle_door(false, false)
	await secs(0.3)
	cr.start_window(0)
	await secs(2.5)
	look_at_point(cr.head_marker.global_position)
	await frames(4)
	var clear_line: bool = not cr.line_blocked(pl.eye_pos(), cr.head_marker.global_position)
	check("Biest am Fenster: Sicht durch die Scheibe", cr.state == "window" and clear_line, "%s, frei %s" % [cr.state, clear_line])
	check("Nicht durch die Wand", cr.line_blocked(pl.eye_pos() + cb.global_transform.basis.x * 0.0, cb.to_global(Vector3(-2.9, 1.2, 3.0))))
	await shot("t4_fenster")
	G.items.creature_photos = 0
	G.items.last_creature_photo = -999.0
	G.progress.cam_creature = false
	check("Ohne Bild kein Hubschrauber", not G.progress.has_proof())
	G.items.take_photo()
	await secs(0.3)
	check("Foto durchs Fenster zählt", G.items.creature_photos == 1 and G.progress.has_proof(), cr.state)
	cr.set_state("rest")
	cr.global_position = Vector3(300, 0, 300)
	await frames(2)
	cr.start_window(1)
	await secs(1.0)
	look_at_point(cb.to_global(Vector3(cb.WINS[1][0], cb.WIN_Y, cb.WID * 0.5)))
	pl.flash_on = true
	var hb_lamp: float = hb.pts["lamp"]
	hb.pts["lamp"] = 0.0
	var fled: bool = await until(func(): return cr.state == "leave", 3.0)
	pl.flash_on = false
	hb.pts["lamp"] = hb_lamp
	check("Lampe verscheucht es vom Fenster (Phase 1)", fled, cr.state)
	# ---------- Nächte: jede neue Phase kommt sicher ----------
	var fl: Dictionary = G.flow.flags.duplicate()
	var n0: int = G.nights
	var f0: Dictionary = G.flow.fake.duplicate()
	G.flow.fake = {"x": 0.0}
	for ph in [1, 2, 3]:
		cr.phase = ph
		G.flow.flags.erase("wake_p%d" % ph)
		G.flow.flags.erase("woke")
		var pn: Dictionary = G.flow._wake_plan(46.0, 54.5)
		check("Phase %d weckt in der ersten Nacht" % ph, not pn.is_empty() and float(pn["at"]) > 46.5 and float(pn["at"]) < 54.5, str(pn))
		check("… aber nur einmal je Nacht", G.flow._wake_plan(float(pn.get("at", 50.0)), 54.5).is_empty())
	G.flow.fake = {}
	G.nights = 3
	G.camp.gen_on = true
	G.camp.gas = 50.0
	G.camp.cable_cut = false
	G.flow.flags.erase("woke")
	var pf: Dictionary = G.flow._wake_plan(46.0, 54.5)
	check("Der falsche George weckt auch Schläfer", str(pf.get("kind", "")) == "funk" and fmod(float(pf["at"]), 24.0) > 0.5 and fmod(float(pf["at"]), 24.0) < 1.5, str(pf))
	G.nights = n0
	G.flow.flags = fl
	G.flow.fake = f0
	# ---------- Tagsüber hinlegen ----------
	fresh("rest")
	cr.global_position = Vector3(300, 0, 300)
	G.time = floorf(G.time / 24.0) * 24.0 + 13.0
	pl.global_position = cb.to_global(Vector3(-1.6, cb.FY + 0.05, 0.0))
	G.camp.toggle_door(false, false)
	pl.hp = 20.0
	var ngt: int = G.nights
	await frames(3)
	G.flow.sleep_free()
	await until(func(): return not pl.frozen and fmod(G.time, 24.0) >= 20.0, 6.0)
	check("Tagsüber hinlegen bis 20 Uhr", absf(fmod(G.time, 24.0) - 20.0) < 0.2 and pl.hp >= 55.0 and G.nights == ngt, "%s, HP %.0f" % [G.fmt_time(G.time), pl.hp])
	G.hud.say_clear()
	# ---------- Tagsüber: Beweise machen es wütend ----------
	fresh()
	G.time = 37.0
	G.camp.toggle_door(true, false)
	pl.spawn(Vector3(-20, 0, 60), 0.0)
	pl.frozen = false
	await secs(0.2)
	cr.global_position = pl.global_position + Vector3(0, 0, 130)
	cr.hp = cr.max_hp
	cr.phase = 2
	cr.anger = 2
	cr.last_strike = -999.0
	var came := false
	for i in 12:
		cr.set_state("roam")
		cr.dayhunt_at = -999.0
		cr._provoke()
		came = cr.state == "dayhunt"
		if came:
			break
	var att: bool = await until(func(): return cr.state in ["bluff", "charge"], 40.0)
	check("Beweis am Tag: es kommt", came and att, cr.state)
	pl.hp = 100.0
	# ---------- Kratzspuren lassen sich fotografieren ----------
	fresh()
	cr.global_position = Vector3(300, 0, 300)
	var tried := 0
	var hit := 0
	for c in G.clues.list:
		if c["type"] != "scratch" or c["documented"] or tried >= 6:
			continue
		tried += 1
		var cp: Vector3 = c["pos"]
		var tr0: Array = G.world.forest.trees.reduce(func(b, t): return t if b == null or Vector2(t[0] - cp.x, t[2] - cp.z).length() < Vector2(b[0] - cp.x, b[2] - cp.z).length() else b, null)
		var od := Vector2(cp.x - float(tr0[0]), cp.z - float(tr0[2])).normalized()
		pl.spawn(Vector3(cp.x + od.x * 4.0, 0, cp.z + od.y * 4.0), 0.0)
		await frames(3)
		look_at_point(cp)
		await frames(3)
		G.clues.photo_check(pl.cam.global_position, -pl.cam.global_transform.basis.z)
		hit += 1 if c["documented"] else 0
	check("Kratzspuren zählen als Foto", tried > 0 and hit >= tried - 1, "%d von %d" % [hit, tried])
	G.time = 24.5
	# ---------- Wölfe fürchten das Biest ----------
	fresh()
	pl.spawn(Vector3(-20, 0, 60), 0.0)
	cr.global_position = Vector3(300, 0, 300)
	G.wildlife.spawn_pack()
	await secs(0.3)
	var wolf = G.wildlife.animals.filter(func(a): return a.kind == "wolf")[0]
	var calm: bool = wolf.state != "flee"
	put(Vector3(0, 0, -40))
	wolf.position = cr.global_position + Vector3(8, 0, 0)
	await secs(0.3)
	check("Wölfe fliehen vor dem Biest", calm and wolf.state == "flee", wolf.state)
	# ---------- Vergessen ----------
	fresh()
	cr.global_position = Vector3(300, 0, 300)
	hb.used.clear()
	var before: float = hb.pts["trap"]
	G.nights += 1
	await frames(4)
	check("Ohne die Gewohnheit verlernt es", hb.pts["trap"] < before, "%.1f → %.1f" % [before, hb.pts["trap"]])
	# ---------- Fotos, Beweiswand, Speichern ----------
	G.time = 13.0
	pl.frozen = false
	for i in 7:
		pl.spawn(Vector3(-20 + i * 6, 0, 120), i * 50.0)
		await frames(3)
		await G.items._capture_screen("Testbild %d" % i, 2 if i % 2 == 0 else 0)
	check("Fotos an der Wand", cb._wall.get_child_count() > 20, "%d Teile" % cb._wall.get_child_count())
	pl.spawn(cb.to_global(Vector3(0.9, cb.FY + 0.1, -0.3)), 0.0)
	pl.global_position = cb.to_global(Vector3(1.2, cb.FY + 0.1, -0.35))
	await secs(0.4)
	look_at_point(cb.wall_pos)
	await secs(0.5)
	await shot("t4_wand")
	cr.set_state("roam")
	hb.pts["stand"] = 1.5
	var s := JSON.stringify(SaveGame.collect())
	var d: Dictionary = JSON.parse_string(s)
	G.items.photos.clear()
	hb.pts["stand"] = 0.0
	for o in G.placed.duplicate():
		G.items.pick_up(o)
	SaveGame.apply(d)
	check("Spielstand mit Bildern", G.items.photos.size() == 8 and s.length() < 400000, "%d Bilder, %d KB" % [G.items.photos.size(), s.length() / 1024])
	check("Gelerntes und Dosen gespeichert", hb.level("stand") >= 1 and not G.items.tins_near(tp, 1.0).is_empty())
	print("Selbsttest Teil 4 fertig: %d Fehler" % fails)
	get_tree().quit(1 if fails > 0 else 0)
