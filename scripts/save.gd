extends RefCounted
## Spielstände (Port von save.js): user://save_<slot>.json, Plätze 0 (automatisch, jeden Morgen) und 1–4.
## Die Welt ist deterministisch (fester Startwert), deshalb wird nur der veränderliche Zustand gespeichert.
## Laden: Szene neu laden, main.gd wendet G.pending_load an, sobald alles gebaut ist.

const VERSION := 1

static func path(slot: int) -> String:
	return "user://save_%d.json" % slot

static func _v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

static func _to_v3(a) -> Vector3:
	return Vector3(a[0], a[1], a[2]) if a is Array and a.size() == 3 else Vector3.ZERO

static func collect() -> Dictionary:
	var pl = G.player
	var cr = G.creature
	var cp = G.camp
	var it = G.items
	var g := {"time": G.time, "day": G.day, "nights": G.nights, "clock": G.clock, "evidence": G.evidence,
		"evidence_log": G.evidence_log, "lair": G.lair["index"], "crate_ready_day": G.crate_ready_day, "read_hut": G.read_hut, "stats": G.stats,
		"diff": G.diff, "bearings": G.bearings, "hut_ammo": G.hut_ammo_taken, "marks": G.marks}
	var placed := []
	for o in G.placed:
		var e := {"type": o["type"], "pos": _v3(o["pos"]), "yaw": o["yaw"]}
		for k in ["num", "broken", "armed", "strong", "eaten", "sprung"]:
			if o.has(k):
				e[k] = o[k]
		placed.append(e)
	var docs := []
	for i in G.clues.fixed_clues: # später entstandene Spuren gibt es nach dem Laden nicht mehr
		var c: Dictionary = G.clues.list[i]
		if c["documented"] or c["discovered"] or c.get("hair", false):
			docs.append([i, c["documented"], c["discovered"], c.get("hair", false)])
	var trk := [] # Fährten: sonst gäbe dieselbe Spur nach jedem Laden wieder Beweise
	for id in G.clues.tracks:
		var t: Dictionary = G.clues.tracks[id]
		if id < G.clues.fixed_tracks and (t["documented"] or t["discovered"] or t["cast"]):
			trk.append([id, t["documented"], t["discovered"], t["cast"], t.get("x"), t.get("z")])
	var pr = G.progress
	return {
		"v": VERSION, "saved": Time.get_datetime_string_from_system(false, true), "g": g,
		"player": {"pos": _v3(pl.global_position), "yaw": pl.yaw, "hp": pl.hp, "battery": pl.battery},
		"camp": {"fuel": cp.fuel, "wood": cp.wood, "pile": cp.pile, "gas": cp.gas, "gen_on": cp.gen_on, "cans": cp.cans, "cable_cut": cp.cable_cut, "medkits": cp.medkits},
		"items": {"counts": it.counts, "pelts": it.pelts, "mag": it.mag, "reserve": it.reserve, "cam_num": it.cam_num, "creature_photos": it.creature_photos, "placed": placed, "photos": it.photos_to_save()},
		"creature": {"hp": cr.hp, "alive": cr.alive, "anger": cr.anger, "wound": cr.wound, "limbs": cr.limbs, "pos": _v3(cr.global_position)},
		"progress": {"reported": pr.reported, "claimed": pr.claimed, "delivered": pr.delivered, "crate": pr.crate, "night_vision": pr.night_vision,
			"big_caliber": pr.big_caliber, "heavy_trap": pr.heavy_trap, "extract_ready": pr.extract_ready, "cams_placed": pr.cams_placed,
			"meat_placed": pr.meat_placed, "cam_creature": pr.cam_creature, "pending": pr.pending,
			"heli_at": -1.0 if pr.heli.is_empty() else (float(pr.heli["at"]) if pr.heli.get("state", "") == "waiting" else G.time)},
		"clues": docs, "tracks": trk,
		"story": G.story.to_save(), "events": G.events.to_save(), "hunt": G.hunt.to_save(),
		"senses": G.senses.to_save(), "habits": G.habits.to_save(), "places": G.places.to_save(),
		"flow": G.flow.to_save() if G.flow else {},
		"weather": {"kind": G.weather.kind, "next": G.weather.next},
		"runlog": G.runlog.to_save() if is_instance_valid(G.runlog) else {},
	}

## Schreiben: erst in <datei>.tmp, dann den alten Stand als .bak behalten und umbenennen – ein Absturz beim
## Speichern zerstört so nie den letzten guten Stand.
static func write(slot: int) -> bool:
	var p := path(slot)
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(collect()))
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		return false
	var abs_p := ProjectSettings.globalize_path(p)
	if FileAccess.file_exists(p):
		var bak := abs_p + ".bak"
		if FileAccess.file_exists(p + ".bak"):
			DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(abs_p, bak)
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), abs_p) == OK

static func _parse(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (d is Dictionary) or not (d.get("g") is Dictionary):
		return {}
	var v := int(d.get("v", 0))
	if v < 1 or v > VERSION: # aus einer neueren Spielversion: nicht anfassen
		return {}
	return migrate(d)

## Lesen: kaputte Datei → Sicherung (.bak) versuchen
static func read(slot: int) -> Dictionary:
	var d := _parse(path(slot))
	if d.is_empty():
		d = _parse(path(slot) + ".bak")
	return d

## Ältere Spielstände auf den aktuellen Aufbau bringen (bei jeder Erhöhung von VERSION hier einen Schritt ergänzen)
static func migrate(d: Dictionary) -> Dictionary:
	# v1 → v2 usw.: if int(d["v"]) < 2: ... ; d["v"] = 2
	d["v"] = VERSION
	return d

static func info(slot: int) -> String:
	var d := read(slot)
	if d.is_empty():
		return G.L("– leer –", "– empty –")
	var g: Dictionary = d["g"]
	var dn: Array = G.DIFFS.get(str(g.get("diff", "jaeger")), G.DIFFS["jaeger"])["name"]
	return G.L("Tag %d, %s · %d Beweise · %s", "Day %d, %s · %d evidence · %s") % [int(g.get("day", 1)), G.fmt_time(float(g.get("time", 8.0))), int(g.get("evidence", 0)), G.Lp(dn)]

static func remove(slot: int) -> void:
	for p in [path(slot), path(slot) + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

## Speichern gesperrt (Grund) – mitten in einem Angriff oder einer geskripteten Szene würde der Stand
## das Biest auf "Ruhe" zurücksetzen
static func blocked() -> String:
	var cr = G.creature
	if cr and cr.alive and cr.state == "script": # Regie bewegt das Biest gerade (Verfolger, Hinterhalt)
		return G.L("Jetzt nicht – gerade passiert etwas.", "Not now – something is happening.")
	if cr and cr.alive and (cr.frenzy_on or (cr.state in ["charge", "stalk", "freeze", "throw", "scare", "trapped", "lurk", "roof", "window", "dayhunt", "search", "bluff", "stagger", "recover"] and cr.distance_to_player() < 90.0)):
		return G.L("Nicht speichern, solange das Biest in der Nähe ist.", "Can't save while the beast is close.")
	return ""

## Schlüssel aus JSON zurück in Zahlen (JSON kennt nur Text-Schlüssel und Kommazahlen)
static func _int_keys(v) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			out[int(k)] = true
	return out

static func _goods(a) -> Array:
	var out: Array = []
	if a is Array:
		for g in a:
			if g is Dictionary:
				var e: Dictionary = g.duplicate()
				for k in ["at", "pelts"]:
					if e.has(k):
						e[k] = int(e[k])
				out.append(e)
	return out

## nach dem Neuaufbau der Szene anwenden (fehlende Felder behalten den Startwert)
static func apply(d: Dictionary) -> void:
	var g: Dictionary = d.get("g", {})
	G.time = float(g.get("time", G.time))
	G.day = int(g.get("day", G.day))
	G.nights = int(g.get("nights", G.nights))
	G.clock = float(g.get("clock", G.clock))
	G.evidence = int(g.get("evidence", G.evidence))
	G.evidence_log = g.get("evidence_log", G.evidence_log)
	G.crate_ready_day = int(g.get("crate_ready_day", G.crate_ready_day))
	G.read_hut = g.get("read_hut", G.read_hut)
	G.stats = g.get("stats", G.stats)
	G.bearings = g.get("bearings", G.bearings)
	G.hut_ammo_taken = g.get("hut_ammo", G.hut_ammo_taken)
	G.marks = g.get("marks", [])
	var p: Dictionary = d.get("player", {})
	if p.has("pos"):
		var pp := _to_v3(p["pos"])
		G.player.spawn(pp, rad_to_deg(float(p.get("yaw", 0.0))))
		G.player.global_position = pp + Vector3.UP * 0.1
	G.player.hp = float(p.get("hp", G.player.hp))
	G.player.battery = float(p.get("battery", G.player.battery))
	var c: Dictionary = d.get("camp", {})
	for k in c:
		G.camp.set(k, int(c[k]) if k in ["wood", "pile", "cans", "medkits"] else c[k])
	var it: Dictionary = d.get("items", {})
	var counts: Dictionary = it.get("counts", {})
	for k in counts:
		G.items.counts[k] = int(counts[k])
	for k in ["pelts", "mag", "reserve", "cam_num", "creature_photos"]:
		if it.has(k):
			G.items.set(k, int(it[k]))
	G.items.photos_from_save(it.get("photos", []))
	for o in it.get("placed", []):
		var extra: Dictionary = o.duplicate()
		if extra.has("num"):
			extra["num"] = int(extra["num"])
		var obj: Dictionary = G.items.spawn_placed(o["type"], _to_v3(o["pos"]), o["yaw"], extra)
		if o.has("armed") and not o["armed"] and G.items.has_method("_close_jaws"):
			obj["armed"] = false
			G.items._close_jaws(obj)
			if o.get("sprung", false):
				obj["sprung"] = true
				G.items.add_trap_stone(obj)
		if o.has("eaten"):
			obj["eaten"] = o["eaten"]
	var cr = G.creature
	var cd: Dictionary = d.get("creature", {})
	cr.hp = float(cd.get("hp", cr.hp))
	cr.anger = int(cd.get("anger", cr.anger))
	cr.wound = int(cd.get("wound", cr.wound))
	for k in cr.limbs:
		cr.limbs[k] = float(cd.get("limbs", {}).get(k, 0.0))
	cr.apply_limbs()
	if cd.has("pos"):
		var cpos := _to_v3(cd["pos"])
		cr.global_position = Vector3(cpos.x, Terrain.height_at(cpos.x, cpos.z), cpos.z)
	if not cd.get("alive", true):
		cr.alive = false
		cr.visible = false
	var pr = G.progress
	var pd: Dictionary = d.get("progress", {})
	for k in pd:
		var v = pd[k]
		match k:
			"reported", "cams_placed":
				v = int(v)
			"claimed", "delivered":
				v = _int_keys(v)
			"crate":
				v = _goods(v)
			"pending":
				if v is Dictionary and v.has("at"):
					v = {"at": float(v["at"]), "goods": _goods(v.get("goods", []))}
				else:
					v = {}
			"heli_at":
				continue
		pr.set(k, v)
	if float(pd.get("heli_at", -1.0)) >= 0.0:
		pr.request_extraction(float(pd["heli_at"]))
	for e in d.get("clues", []):
		var i := int(e[0])
		if i < G.clues.list.size():
			G.clues.list[i]["documented"] = e[1]
			G.clues.list[i]["discovered"] = e[2]
			if e.size() > 3 and e[3]:
				G.clues.list[i]["hair"] = true
	for e in d.get("tracks", []):
		if G.clues.tracks.has(int(e[0])):
			var t: Dictionary = G.clues.tracks[int(e[0])]
			t["documented"] = e[1]
			t["discovered"] = e[2]
			t["cast"] = e[3]
			if e[4] != null:
				t["x"] = float(e[4])
				t["z"] = float(e[5])
	if d.has("story"):
		G.story.from_save(d["story"])
	if d.has("events"):
		G.events.from_save(d["events"])
	if d.has("hunt"):
		G.hunt.from_save(d["hunt"])
	if G.flow and d.has("flow"):
		G.flow.from_save(d["flow"])
	G.senses.from_save(d.get("senses", {}))
	G.habits.from_save(d.get("habits", {}))
	G.places.from_save(d.get("places", {}))
	var w: Dictionary = d.get("weather", {})
	G.weather.kind = w.get("kind", G.weather.kind)
	G.weather.next = w.get("next", G.weather.next)
	if is_instance_valid(G.runlog):
		G.runlog.from_save(d.get("runlog", {}))
