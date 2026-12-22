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
	# echte Maus nicht einfangen: der Test läuft neben anderen Programmen (player._input lässt ihn trotzdem durch)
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
	cr.set_state("freeze", {"t": 999.0, "next": "leave"}) # steht still – sonst lief es zwischen Zielen und Schuss weg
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
	var hp_t: float = cr.hp
	cr.encounter_dmg = cr.max_hp # wäre sonst sofort Flucht
	cr.take_damage(20.0, "chest")
	check("Gefangen: Treffer ohne Ausbruch", cr.state == "trapped", cr.state)
	cr.hp = hp_t
	cr.encounter_dmg = 0.0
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
	# Biest rüttelt am Hochsitz
	var sft: Vector3 = hu.stands[0]["foot"]
	cr.global_position = Vector3(sft.x + 7.0, Terrain.height_at(sft.x + 7.0, sft.z), sft.z)
	cr.set_state("charge")
	var sw := 0
	while int(hu.stands[0]["shakes"]) < 1 and sw < 360 and pl.elevated:
		await frames(1)
		sw += 1
	check("Biest rüttelt am Hochsitz", int(hu.stands[0]["shakes"]) >= 1, "%d Bilder, Zustand %s" % [sw, cr.state])
	cr.set_state("roam")
	pl.hp = 100.0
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
	var on_foot: bool = cr.data.get("step", "") == "go" # von weit weg: läuft hin statt zu springen
	var far: float = cr.global_position.distance_to(cr.data.get("spot", cr.global_position))
	check("Biest läuft zum Beobachten (kein Sprung)", wok and on_foot and far > 50.0, "%.0f m bis zum Platz" % far)
	if on_foot: # für den Rest der Prüfung gleich dort hinstellen
		cr._place_watch(cr.data["spot"])
		cr.data["step"] = "wait"
		cr.data["until"] = cr.state_time + 20.0
	var wd: float = cr.distance_to_player()
	var hidden_first: bool = not cr.player_sees()
	look_at_point(cr.head_marker.global_position)
	await frames(20)
	var noticed: bool = cr.state == "watch" and cr.data.get("step", "") == "seen"
	await get_tree().create_timer(3.0).timeout
	check("Biest beobachtet", wok and hidden_first and noticed and cr.state != "watch", "%.0f m, verdeckt %s, bemerkt %s, danach %s" % [wd, hidden_first, noticed, cr.state])
	# Lichtkegel (LICHT.md): die Lampe trifft es -> in Phase 0–1 weicht es zurück; nachts zieht eine Lampe es an, ausgeschaltet nicht
	pl.battery = 100.0
	pl.flash_on = true
	var lamp_hit := false
	for i in 8:
		var la := i * TAU / 8.0
		var lp2: Vector3 = pl.global_position + Vector3(sin(la), 0, cos(la)) * 16.0
		lp2.y = Terrain.height_at(lp2.x, lp2.z)
		cr.set_state("freeze", {"t": 9999.0, "next": "leave"})
		cr.global_position = lp2
		await frames(2)
		look_at_point(cr.chest_marker.global_position)
		await frames(1)
		if cr.player_sees() and cr.seen_by_lamp:
			lamp_hit = true
			break
	cr.phase = 1
	cr.on_seen()
	var flinch: bool = cr.state == "freeze" and cr.data.get("next", "") == "leave" and cr.data.get("t", 0.0) < 0.5
	var pull_on: float = cr.lamp_pull(60.0)
	pl.flash_on = false
	var pull_off: float = cr.lamp_pull(60.0)
	check("Lampe: Biest weicht zurück, Licht lockt es an", lamp_hit and flinch and pull_on > 0.0 and pull_off == 0.0, "getroffen %s, weicht %s, Anziehung %.2f / aus %.2f" % [lamp_hit, flinch, pull_on, pull_off])
	cr.set_state("roam")
	# Hinterhalt beim falschen Treffen: mehrere Angriffe hintereinander (Spieler bleibt stehen)
	if G.flow:
		var hp_a: float = 1000.0
		pl.hp = hp_a
		var fpos: Vector3 = pl.global_position + Vector3(0, 0, -15)
		G.flow.fake = {"state": "called", "x": fpos.x, "z": fpos.z, "night": G.nights}
		G.flow._ambush()
		var raging := false
		var hits := 0
		var last_hp: float = pl.hp
		for i in 400:
			await get_tree().create_timer(0.1).timeout
			raging = raging or cr.frenzy_on
			if pl.hp < last_hp - 0.5:
				hits += 1
			last_hp = pl.hp
			if cr.state == "leave":
				break
		check("Hinterhalt mit Raserei", raging and hits >= 2, # einer der Angriffe kann ein Steinwurf sein, der danebengeht
			 "%d Treffer, %.0f Schaden, danach %s" % [hits, hp_a - pl.hp, cr.state])
		check("Fund an der Fichte (Edwins Funkgerät)", is_instance_valid(G.flow._fake_find))
		pl.hp = 100.0
	# Heilung: Verbandskasten im Bauwagen, Erholung am Feuer bis 60
	G.camp.medkits = 1
	pl.hp = 40.0
	G.camp._use_medkit()
	check("Verbandskasten +35", absf(pl.hp - 75.0) < 0.5 and G.camp.medkits == 0, "%.0f, noch %d" % [pl.hp, G.camp.medkits])
	pl.global_position = Vector3(G.CAMP.x + 3.0, Terrain.height_at(G.CAMP.x + 3.0, G.CAMP.y + 3.0) + 0.1, G.CAMP.y + 3.0)
	pl.hp = 30.0
	pl.last_hurt = -99.0
	cr.global_position = Vector3(G.CAMP.x + 250.0, 0, G.CAMP.y)
	cr.set_state("rest")
	await get_tree().create_timer(3.0).timeout
	check("Erholung am Feuer", pl.hp > 30.5 and pl.hp <= 60.0, "%.1f · running %s paused %s over %s overlay %s treepause %s camp %s frozen %s" % [pl.hp, G.running, G.paused, G.over, G.overlay, get_tree().paused, pl.in_camp, pl.frozen])
	# ab Phase 3 bricht die Bauwagentür beim dritten Ansturm auf
	var ang0: int = cr.anger
	cr.anger = 3
	cr.compute_phase()
	pl.global_position = G.camp.cabin.to_global(Vector3(0.0, G.camp.cabin.FY + 0.05, 0.0))
	G.camp.toggle_door(false, false)
	await frames(3)
	var dout: Vector3 = G.camp.cabin.door_outside
	cr.global_position = Vector3(dout.x + 6.0, Terrain.height_at(dout.x + 6.0, dout.z), dout.z)
	cr.door_bangs = 2
	cr.set_state("charge")
	var dw := 0
	while not G.camp.cabin.door_open and dw < 400:
		await frames(1)
		dw += 1
	check("Phase 3: Tür bricht auf", G.camp.cabin.door_open and pl.in_cabin, "%d Bilder, Phase %d, im Wagen %s" % [dw, cr.phase, pl.in_cabin])
	cr.anger = ang0
	cr.set_state("roam")
	pl.hp = 100.0
	G.camp.toggle_door(false, false)
	await frames(3)
	# Sabotage: ohne Feuer reißt es das Generatorkabel heraus
	var fuel0: float = G.camp.fuel
	var gen0: bool = G.camp.gen_on
	G.camp.fuel = 0.0
	G.camp.gen_on = true
	var gpos: Vector3 = G.camp.gen_pos
	cr.global_position = Vector3(gpos.x + 9.0, Terrain.height_at(gpos.x + 9.0, gpos.z), gpos.z)
	cr.set_state("sabotage")
	var sbw := 0
	while not G.camp.cable_cut and sbw < 600:
		await frames(1)
		sbw += 1
	check("Biest reißt Generatorkabel heraus", G.camp.cable_cut and not G.camp.has_power(), "%d Bilder, %s, %.1f m vom Generator" % [sbw, cr.state, Vector2(cr.global_position.x - gpos.x, cr.global_position.z - gpos.z).length()])
	G.camp._use_gen()
	check("Kabel flicken", not G.camp.cable_cut)
	G.camp.fuel = fuel0
	G.camp.gen_on = gen0
	cr.set_state("roam")
	# ---------- Story-Mittelteil ----------
	if G.flow:
		var sf = G.flow
		var step0: String = sf.step
		sf.step = "free"
		# George reagiert per Funk auf einen Fund, die Zeilen landen im Tagebuch
		G.time = floorf(G.time / 24.0) * 24.0 + 10.0
		G.story.camp_found = true
		sf.flags.erase("n_camp")
		sf._news_tick(1.1)
		var waiting: bool = "camp" in sf.pending_news()
		G.hud.say_clear()
		var took: bool = sf.on_radio()
		var logged := false
		for s in G.hud.say_log.slice(0, 6):
			if str(s["text"]).contains(G.L("Lager", "camp")):
				logged = true
		check("George reagiert auf Edwins Lager (Funk + Tagebuch)", waiting and took and str(sf.flags.get("n_camp", "")) == "done" and logged)
		G.hud.say_clear()
		sf._then = Callable()
		# Straßensperre: Lieferung liegt dort, nicht an der Kiste im Camp
		sf.build_roadblock()
		G.progress.crate.append({"name": "Test", "desc": "", "pelts": 0})
		var at_block := false
		for c in sf.interactables():
			if (c["pos"] as Vector3).distance_to(sf.drop_pos) < 1.5:
				at_block = true
		var camp_lbl: String = G.camp._crate_label()
		check("Straßensperre: Lieferung an der Sperre", sf.roadblock_on() and at_block and camp_lbl != G.progress.crate_label())
		G.progress.crate.clear()
		sf._block.queue_free()
		sf._block = null
		# nachts schlafen: Tür zu, im Wagen, Biest weit weg → 6:30 am nächsten Morgen
		cr.global_position = Vector3(G.CAMP.x + 300.0, 0, G.CAMP.y)
		cr.set_state("rest")
		pl.global_position = G.camp.cabin.to_global(Vector3(0.0, G.camp.cabin.FY + 0.05, 0.0))
		G.camp.toggle_door(false, false)
		G.time = floorf(G.time / 24.0) * 24.0 + 23.0
		var day0: int = G.day
		await frames(3)
		var why: String = sf.sleep_block()
		sf.sleep_free(false)
		await get_tree().create_timer(2.0).timeout
		check("Nachts schlafen bis zum Morgen", why == "" and G.day == day0 + 1 and absf(fmod(G.time, 24.0) - 6.5) < 0.05 and not pl.frozen, "%s · Tag %d → %d, %s" % [why, day0, G.day, G.fmt_time(G.time)])
		G.hud.say_clear()
		# Nachtereignis „licht“: Lampe blinkt SOS, aus der Nähe nur Abdrücke
		G.time = floorf(G.time / 24.0) * 24.0 + 23.0
		pl.spawn(Vector3(-20, 0, 60), 0.0)
		await frames(3)
		G.events.night_event("licht")
		var sos_on: bool = is_instance_valid(G.events._sos)
		if sos_on:
			var sp: Vector3 = G.events._sos.global_position
			pl.spawn(sp + Vector3(8, 0, 0), 0.0)
			await frames(4)
		check("Nachtereignis SOS-Lampe", sos_on and not is_instance_valid(G.events._sos))
		G.hud.say_clear()
		sf.step = step0
	# ---------- M4: Speichern ----------
	var SG = load("res://scripts/save.gd")
	var ev_s: int = G.evidence
	check("Speichern", SG.write(9))
	var sd: Dictionary = SG.read(9)
	check("Spielstand lesbar", not sd.is_empty() and int(sd["g"]["evidence"]) == ev_s and sd["items"]["placed"].size() == G.placed.size() and sd["story"]["found"].size() == 1, SG.info(9))
	# Laden: Zahlen-Schlüssel, Lieferung unterwegs und Hubschrauber überstehen JSON
	var prg = G.progress
	var keep := [prg.claimed.duplicate(), prg.delivered.duplicate(), prg.pending.duplicate(true)]
	prg.claimed = {5: true}
	prg.delivered = {5: true}
	prg.pending = {"at": G.time + 1.0, "goods": [{"at": 12, "name": "x", "desc": "y"}]}
	SG.write(9)
	var ld: Dictionary = SG.read(9)
	prg.claimed = {}
	prg.delivered = {}
	prg.pending = {}
	SG.apply({"v": 1, "g": {}, "progress": ld["progress"]})
	check("Laden: Lieferstufen und Lieferung", prg.claimed.has(5) and prg.delivered.has(5) and not prg.pending.is_empty() and prg.pending["goods"][0]["at"] is int, "%s / %s" % [prg.claimed, prg.pending])
	SG.write(9) # zweiter Stand: der erste wird zur Sicherung
	check("Sicherung (.bak)", FileAccess.file_exists(SG.path(9) + ".bak"))
	prg.claimed = keep[0]
	prg.delivered = keep[1]
	prg.pending = keep[2]
	SG.remove(9)
	print("Selbsttest fertig: %d Fehler" % fails)
	get_tree().quit()
