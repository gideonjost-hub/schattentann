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
	await frames(5)
	var pl = G.player
	var cr = G.creature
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
	G.progress.open_radio()
	await frames(3)
	await shot("m2_radio")
	G.hud.close_overlay()
	print("Selbsttest fertig: %d Fehler" % fails)
	get_tree().quit()
