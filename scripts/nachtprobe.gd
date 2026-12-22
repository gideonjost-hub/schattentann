extends "res://scripts/selftest.gd"
## Balance-Messung (Start: -- --selftest --teil=3 --phase=<0-3> --bot=lampe|leise): ein einfacher Bot verbringt eine Nacht
## (21:30–4:30) außerhalb des Camps, 5× beschleunigt. Gibt aus, wie oft ihm das Biest begegnet und was es kostet.
## lampe: geht mit Licht umher; leise: schleicht ohne Licht und hockt sich hin, wenn es sucht.
## Läuft auch mit --headless. Kein Bestanden/Durchgefallen, nur Zahlen.

func run() -> void:
	await frames(5)
	var pl = G.player
	var cr = G.creature
	var ph := int(G.main.args.get("phase", "1"))
	var quiet: bool = str(G.main.args.get("bot", "lampe")) == "leise"
	seed(int(G.main.args.get("saat", "1")) * 7919)
	Engine.max_fps = 120
	G.events.night_done = 99 # keine Zufallsereignisse (Wölfe laufen von selbst zu)
	G.time = 21.5
	G.day = ph + 1
	G.nights = 1
	cr.anger = ph
	pl.spawn(Vector3(-20, 0, 60), 0.0)
	cr.global_position = Vector3(60, Terrain.height_at(60, -60), -60)
	cr.set_state("roam")
	pl.flash_on = not quiet
	Engine.time_scale = 5.0
	var n := {}
	var last := ""
	var lost := 0.0
	var hits := 0
	var bites := 0
	var hp: float = 100.0
	var goal := Vector2(pl.global_position.x, pl.global_position.z)
	var shot_t := 0.0
	var dodged := false
	var stuck := 0.0
	var close := 0.0 # Sekunden mit dem Biest unter 40 m
	while G.time < 28.5:
		var dt := get_process_delta_time()
		pl.battery = 100.0
		var p2 := Vector2(pl.global_position.x, pl.global_position.z)
		if pl.hp < hp - 1.0:
			lost += hp - pl.hp
			hits += 1
			if hp - pl.hp < 10.0:
				bites += 1
		pl.hp = 100.0
		hp = 100.0
		if cr.state != last:
			last = cr.state
			n[last] = int(n.get(last, 0)) + 1
			dodged = false
		var d: float = cr.distance_to_player()
		if d < 40.0:
			close += dt
		var threat: bool = cr.state in ["charge", "bluff", "stagger", "recover"] and d < 45.0
		var hide: bool = quiet and (cr.state == "search" or cr.state == "stalk") and d < 60.0
		stuck += dt
		if p2.distance_to(goal) < 3.0 or stuck > 25.0:
			stuck = 0.0
			for i in 20:
				goal = p2 + Vector2.from_angle(randf() * TAU) * randf_range(20.0, 60.0)
				if goal.length() < 260.0 and goal.distance_to(G.CAMP) > 60.0 and not Terrain.in_lake(goal.x, goal.y, 4.0):
					break
		if threat:
			look_at_point(cr.chest_marker.global_position)
			Input.action_release("move_fwd")
			shot_t -= dt
			if shot_t <= 0.0 and d < 35.0: # jeder zweite Schuss sitzt
				shot_t = 2.2
				if randf() < 0.5:
					cr.take_damage(30.0, "chest")
			if cr.state == "charge" and str(cr.data.get("step", "")) == "leap" and not dodged:
				dodged = true
				if randf() < 0.6:
					pl.dodge(pl.global_transform.basis.x * (1.0 if randf() < 0.5 else -1.0))
		else:
			pl.yaw = atan2(p2.x - goal.x, p2.y - goal.y)
			pl.rotation = Vector3(0, pl.yaw, 0)
			if hide:
				Input.action_release("move_fwd")
			else:
				Input.action_press("move_fwd")
		if quiet:
			Input.action_press("crouch")
		await get_tree().process_frame
	Engine.time_scale = 1.0
	print("NACHT Phase %d %s: Anschleichen %d, Suchen %d, Finten %d, Angriffe %d, Würfe %d, Beobachten %d, Schreck %d | Treffer %d (Wölfe %d), Schaden %.0f | nah %.0f s | Biest %.0f/%.0f" % [ph, "leise" if quiet else "Lampe",
		n.get("stalk", 0), n.get("search", 0), n.get("bluff", 0), n.get("charge", 0), n.get("throw", 0), n.get("watch", 0), n.get("scare", 0), hits, bites, lost, close, cr.hp, cr.max_hp])
	get_tree().quit(0)
