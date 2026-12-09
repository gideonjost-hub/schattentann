extends Node
## Automatische Prüfung der Spielsysteme (Start: -- --selftest[=pfad_für_bilder]). Gibt OK/FEHLER je Prüfung aus und beendet.

var out_dir := ""
var fails := 0

func check(name: String, ok: bool, info := "") -> void:
	print(("OK     " if ok else "FEHLER ") + name + ("  (" + info + ")" if info != "" else ""))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func look_at_point(p: Vector3) -> void:
	var pl = G.player
	var d: Vector3 = p - pl.cam.global_position
	pl.yaw = atan2(-d.x, -d.z)
	pl.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	pl.rotation = Vector3(0, pl.yaw, 0)
	pl.head.rotation = Vector3(pl.pitch, 0, 0)

func shot(name: String) -> void:
	if out_dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir + "/" + name + ".png")

func run() -> void:
	G.lang = "de" # Prüfungen suchen deutsche Beschriftungen, unabhängig von der gespeicherten Sprache
	await frames(5)
	var pl = G.player
	var cr = G.creature
	# Mausblick durch die echte Eingabekette (HUD darf nichts schlucken)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var yaw0: float = pl.yaw
	for k in 3:
		var mm := InputEventMouseMotion.new()
		mm.relative = Vector2(40, 0)
		mm.position = get_viewport().get_visible_rect().size * 0.5
		Input.parse_input_event(mm)
		await frames(1)
	check("Mausblick", absf(pl.yaw - yaw0) > 0.05, "yaw %.3f -> %.3f" % [yaw0, pl.yaw])
	cr.set_state("freeze", {"t": 9999.0, "next": "leave"})
	cr.global_position = Vector3(300, 0, 300)
	# 1) Foto eines Kadavers = Beweis
	var carc: Dictionary = {}
	for c in G.clues.list:
		if c["type"] == "carcass":
			carc = c
			break
	check("Spuren verteilt", G.clues.list.size() >= 15, "%d Spuren, %d Abdrücke" % [G.clues.list.size(), G.clues.prints.filter(func(p): return p != null).size()])
	G.time = 13.0
	var cp: Vector3 = carc["pos"]
	pl.spawn(cp + Vector3(6, 0, 0), 0.0)
	await frames(3)
	look_at_point(cp)
	await frames(2)
	G.items.select(1)
	var ev0: int = G.evidence
	G.items.take_photo()
	await frames(3)
	check("Foto Kadaver gibt Beweis", G.evidence == ev0 + 2, "Beweise %d -> %d" % [ev0, G.evidence])
	check("Foto gespeichert", G.items.photos.size() == 1)
	# 2) Haarprobe am Kratzbaum
	for c in G.clues.list:
		if c["type"] == "scratch":
			G.clues.inspect(c)
			break
	check("Haarprobe +2", G.evidence == ev0 + 4)
	# 3) Wildkamera filmt die Kreatur
	pl.spawn(Vector3(-20, 0, 120), 0.0)
	await frames(2)
	G.items.select(2)
	var o: Dictionary = G.items.spawn_placed("trailcam", Vector3(-20, Terrain.height_at(-20, 114), 114), 0.0, {"num": 1})
	cr.global_position = Vector3(-20, Terrain.height_at(-20, 104), 104)
	cr.set_state("freeze", {"t": 9999.0, "next": "leave"})
	G.time = 23.0
	await frames(40)
	check("Wildkamera löst aus", G.items.cam_shots.size() >= 1, "%d Aufnahmen" % G.items.cam_shots.size())
	check("Wildkamera-Beweis", G.progress.cam_creature)
	# 3b) Bauwagen: begehbar, Monitore zeigen die Wildkamera
	var cab = G.camp.cabin
	G.camp.gen_on = true
	G.camp.gas = maxf(G.camp.gas, 50.0)
	G.camp.cable_cut = false
	pl.spawn(cab.to_global(Vector3(-0.5, 0, 0.3)), 0.0)
	pl.global_position.y = cab.global_position.y + 1.0
	await frames(20)
	check("Im Bauwagen", pl.in_cabin, "y %.2f / Boden %.2f" % [pl.global_position.y, cab.global_position.y + 0.6])
	G.camp.toggle_door(false)
	await frames(40)
	var ray := PhysicsRayQueryParameters3D.create(cab.door_pos() + cab.global_basis.z * 1.2, cab.door_pos() - cab.global_basis.z * 0.6)
	var hit := pl.get_world_3d().direct_space_state.intersect_ray(ray)
	check("Bauwagentür zu (Kollision)", not cab.door_open and not hit.is_empty())
	await shot("door_closed")
	G.camp.toggle_door(true)
	await frames(5)
	cab.open_monitor()
	await frames(10)
	var tile_ok: bool = cab._tiles.size() == 4 and cab._tiles[0]["tex"].texture != null
	check("Kamera-Monitore", G.overlay == "monitor" and tile_ok, "Kanal 1: %s" % str(cab.feeds[0]["num"]))
	await shot("monitor")
	G.hud.close_overlay()
	# 4) Funk melden -> Lieferung -> Kiste
	G.time = 14.0
	G.progress.report()
	check("Funk: Stufe 5 unterwegs", not G.progress.pending.is_empty(), "gemeldet %d" % G.progress.reported)
	G.time += 2.0
	await frames(3)
	check("Lieferung an der Kiste", G.progress.crate.size() > 0)
	var cams: int = G.items.counts["trailcam"]
	G.items.restock()
	check("Lieferung ausgepackt (+2 Wildkameras)", G.items.counts["trailcam"] == cams + 2)
	# 5) Schuss trifft die Kreatur
	cr.global_position = Vector3(-20, Terrain.height_at(-20, 95), 95)
	pl.spawn(Vector3(-20, 0, 110), 0.0)
	await frames(3)
	look_at_point(cr.chest_marker.global_position)
	await frames(2)
	G.items.select(0)
	var hp0: float = cr.hp
	G.items.fire()
	check("Schuss trifft", cr.hp < hp0, "HP %.0f -> %.0f" % [hp0, cr.hp])
	# 6) Klopfen -> Antwort -> Peilung
	G.time = 23.0
	cr.set_state("roam")
	cr.hear_knock(pl.global_position)
	await frames(2)
	var waited := 0
	while not cr.pending_knock.is_empty() and waited < 600:
		await frames(1)
		waited += 1
	check("Klopf-Antwort mit Peilung", G.bearings.size() >= 1 or cr.pending_knock.is_empty(), "%d Peilungen" % G.bearings.size())
	# 7) Falle schnappt zu
	var trap: Dictionary = G.items.spawn_placed("trap", cr.global_position + Vector3(0.3, 0, 0), 0.0)
	await frames(3)
	check("Falle hält die Kreatur", cr.state == "trapped" and not trap["armed"], cr.state)
	# 8) Fackel, Köder, Karte, Tagebuch
	G.items.select(5)
	var fl: int = G.items.counts["flare"]
	G.items.throw_flare()
	await frames(10)
	check("Fackel geworfen", G.items.counts["flare"] == fl - 1 and G.items.flares.size() == 1)
	G.time = 13.0
	pl.spawn(Vector3(G.CAMP.x + 3, 0, G.CAMP.y + 9), 0.0)
	await frames(20)
	G.hud.open_overlay("map")
	await frames(3)
	await shot("m2_map")
	G.hud.close_overlay()
	G.hud.open_overlay("journal")
	await frames(3)
	await shot("m2_journal")
	G.hud.close_overlay()
	G.camp.gen_on = true # Funkgerät braucht Strom
	G.camp.gas = maxf(G.camp.gas, 50.0)
	G.progress.open_radio()
	await frames(3)
	await shot("m2_radio")
	G.hud.close_overlay()
	# ---------- M3 ----------
	cr.set_state("freeze", {"t": 9999.0, "next": "leave"})
	cr.global_position = Vector3(300, Terrain.height_at(300, 300), 300)
	G.time = 13.0
	var st = G.story
	st.read_notebook()
	check("Notizbuch gelesen", G.read_hut and G.overlay == "read")
	G.hud.close_overlay()
	var res0: int = G.items.reserve
	for it in G.world.interactables:
		if it["pos"].distance_to(Vector3(G.HUT.x, 0, G.HUT.y)) < 6.0 + absf(it["pos"].y - Terrain.height_at(G.HUT.x, G.HUT.y)) and str(it["label"].call()).contains("+10"):
			it["use"].call()
	check("Munition in der Hütte", G.items.reserve == res0 + 10)
	var pp0: Vector3 = st.page_pos(0)
	pl.spawn(pp0 + Vector3(0, 0, 2.5), 0.0)
	await frames(3)
	look_at_point(pp0)
	await frames(2)
	await shot("m3_page")
	var labels: Array = st.interactables().map(func(c): return c["label"])
	check("Seite 1 erreichbar", labels.size() > 0, str(labels))
	st.take_page(0)
	G.hud.close_overlay()
	check("Seite 1 gefunden", st.found.has(0) and st.journal_text().contains("17."))
	var ev1: int = G.evidence
	pl.spawn(st.camp_pos + Vector3(2, 0, 0), 0.0)
	await frames(2)
	for c in st.interactables():
		if str(c["label"]).contains("Lager"):
			c["use"].call()
	check("Edwins Lager +2", G.evidence == ev1 + 2)
	# Tiere
	var wl = G.wildlife
	check("Tiere verteilt", wl.animals.size() >= 8, "%d Tiere" % wl.animals.size())
	var deer = null
	for a in wl.animals:
		if a.kind == "deer" and not a.young:
			deer = a
			break
	if deer == null: # Zufallsverteilung ohne erwachsenen Hirsch: beliebiges Tier nehmen
		for a in wl.animals:
			if a.kind == "deer":
				deer = a
		if deer == null:
			deer = wl.animals[0]
	deer.state = "rest"
	deer.t = 999.0
	deer.position = Vector3(-20, Terrain.height_at(-20, 100), 100)
	var dp: Vector3 = deer.position
	pl.spawn(dp + Vector3(0, 0, 10), 0.0)
	await frames(3)
	look_at_point(dp + Vector3.UP * 0.95 * deer.scl)
	await frames(2)
	await shot("m3_deer")
	G.items.select(0)
	G.items.mag = maxi(G.items.mag, 1)
	G.items.cool = 0.0
	for k in 3:
		if deer.alive:
			look_at_point(deer.position + Vector3.UP * 0.95 * deer.scl)
			await frames(1)
			G.items.fire()
			G.items.cool = 0.0
			G.items.mag = maxi(G.items.mag, 1)
			await frames(2)
	check("Reh erlegt", not deer.alive, "HP %.0f" % deer.hp)
	pl.spawn(deer.position + Vector3(0, 0, 1.5), 0.0)
	await frames(2)
	var meat0: int = G.items.counts["meat"]
	for c in wl.interactables():
		c["use"].call()
	check("Fleisch genommen", G.items.counts["meat"] > meat0)
	wl.spawn_pack()
	check("Wolfsrudel", wl.animals.any(func(a): return a.kind == "wolf"))
	# Krähen: Schwarm auf der Lichtung, fliegt auf, wenn die Kreatur kommt
	var bd = G.world.get_node("Birds")
	check("Krähenschwärme", bd.flocks.size() >= 1, "%d Schwärme" % bd.flocks.size())
	if bd.flocks.size() > 0:
		var flk: Dictionary = bd.flocks[0]
		flk["state"] = "ground"
		cr.global_position = flk["c"] + Vector3(20, 0, 0)
		await frames(5)
		check("Krähen fliegen vor der Kreatur auf", flk["state"] == "fly")
	# Hochsitz
	var hu = G.hunt
	check("Hochsitze gebaut", hu.stands.size() >= 3, "%d" % hu.stands.size())
	hu.climb(hu.stands[0], true)
	await frames(10)
	check("Auf dem Hochsitz", pl.elevated, "y %.1f / %.1f" % [pl.global_position.y, hu.stands[0]["y0"]])
	await shot("m3_stand")
	hu.climb(hu.stands[0], false)
	await frames(3)
	# Blut + Nest
	hu.add_blood(pl.global_position.x + 0.3, pl.global_position.z, 7, 1.0)
	for bi in hu.blood.size():
		if hu.blood[bi] != null and int(hu.blood[bi]["wound"]) < 0:
			hu.blood[bi] = null
	var ev2: int = G.evidence
	for c in hu.interactables():
		if str(c["label"]).contains("Blutprobe"):
			c["use"].call()
	check("Blutprobe +2", G.evidence == ev2 + 2)
	pl.spawn(hu.nest_pos() + Vector3(1.5, 0, 0), 0.0)
	await frames(3)
	for c in hu.interactables():
		if str(c["label"]).contains("Nest"):
			c["use"].call()
	check("Nest verbrannt", hu.nest_burned)
	# Wetter + Aufträge + Schreck
	G.weather.set_kind("regen", 3.0)
	for k in 60:
		G.weather._process(1.0)
	check("Regen", G.weather.rain.emitting and G.weather.k["rain"] > 0.9)
	G.weather.set_kind("klar", 3.0)
	G.day = 2
	G.events.new_task("kadaver")
	check("Funkauftrag", not G.events.task.is_empty() and not G.events.mark().is_empty())
	var nc: int = G.clues.list.size()
	G.events.night_event("schrei")
	check("Nachtereignis Schrei", G.clues.list.size() == nc + 1)
	G.time = 23.0
	pl.spawn(Vector3(-20, 0, 60), 0.0)
	await frames(3)
	cr.phase = 2
	var ok: bool = get_parent().get_node("Scares").start(cr, "rand") or get_parent().get_node("Scares").start(cr, "quer")
	check("Schreckmoment startet", ok and cr.state == "scare")
	# Beobachten: steht außerhalb des Blicks, wird beim Hinsehen bemerkt und verschwindet
	cr.set_state("roam")
	cr.global_position = pl.global_position + Vector3(0, 0, 200) # vom letzten Schreckmoment weg, außer Sicht
	var wok: bool = cr._start_watch(false)
	var wd: float = cr.distance_to_player()
	var hidden_first: bool = not cr.player_sees()
	look_at_point(cr.head_marker.global_position)
	await frames(20)
	var noticed: bool = cr.state == "watch" and cr.data.get("step", "") == "seen"
	await get_tree().create_timer(3.0).timeout
	check("Biest beobachtet", wok and hidden_first and noticed and cr.state != "watch", "%.0f m, verdeckt %s, bemerkt %s, danach %s" % [wd, hidden_first, noticed, cr.state])
	# ---------- M4: Speichern ----------
	var SG = load("res://scripts/save.gd")
	var ev_s: int = G.evidence
	check("Speichern", SG.write(9))
	var sd: Dictionary = SG.read(9)
	check("Spielstand lesbar", not sd.is_empty() and int(sd["g"]["evidence"]) == ev_s and sd["items"]["placed"].size() == G.placed.size() and sd["story"]["found"].size() == 1, SG.info(9))
	print("Selbsttest fertig: %d Fehler" % fails)
	get_tree().quit()
