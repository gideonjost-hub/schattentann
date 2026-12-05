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
		"evidence_log": G.evidence_log, "crate_ready_day": G.crate_ready_day, "read_hut": G.read_hut, "stats": G.stats,
		"diff": G.diff, "bearings": G.bearings, "hut_ammo": G.hut_ammo_taken, "marks": G.marks}
	var placed := []
	for o in G.placed:
		var e := {"type": o["type"], "pos": _v3(o["pos"]), "yaw": o["yaw"]}
		for k in ["num", "broken", "armed", "strong", "eaten"]:
			if o.has(k):
				e[k] = o[k]
		placed.append(e)
	var docs := []
	for i in G.clues.list.size():
		var c: Dictionary = G.clues.list[i]
		if c["documented"] or c["discovered"]:
			docs.append([i, c["documented"], c["discovered"]])
	var pr = G.progress
	return {
		"v": VERSION, "saved": Time.get_datetime_string_from_system(false, true), "g": g,
		"player": {"pos": _v3(pl.global_position), "yaw": pl.yaw, "hp": pl.hp, "battery": pl.battery},
		"camp": {"fuel": cp.fuel, "wood": cp.wood, "pile": cp.pile, "gas": cp.gas, "gen_on": cp.gen_on, "cans": cp.cans, "cable_cut": cp.cable_cut},
		"items": {"counts": it.counts, "pelts": it.pelts, "mag": it.mag, "reserve": it.reserve, "cam_num": it.cam_num, "creature_photos": it.creature_photos, "placed": placed},
		"creature": {"hp": cr.hp, "alive": cr.alive, "anger": cr.anger, "wound": cr.wound, "pos": _v3(cr.global_position)},
		"progress": {"reported": pr.reported, "claimed": pr.claimed, "delivered": pr.delivered, "crate": pr.crate, "night_vision": pr.night_vision,
			"big_caliber": pr.big_caliber, "heavy_trap": pr.heavy_trap, "extract_ready": pr.extract_ready, "cams_placed": pr.cams_placed,
			"meat_placed": pr.meat_placed, "cam_creature": pr.cam_creature},
		"clues": docs,
		"story": G.story.to_save(), "events": G.events.to_save(), "hunt": G.hunt.to_save(),
		"flow": G.flow.to_save() if G.flow else {},
		"weather": {"kind": G.weather.kind, "next": G.weather.next},
		"runlog": G.runlog.to_save() if is_instance_valid(G.runlog) else {},
	}

static func write(slot: int) -> bool:
	var f := FileAccess.open(path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(collect()))
	return true

static func read(slot: int) -> Dictionary:
	if not FileAccess.file_exists(path(slot)):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path(slot)))
	return d if d is Dictionary and int(d.get("v", 0)) == VERSION else {}

static func info(slot: int) -> String:
	var d := read(slot)
	if d.is_empty():
		return G.L("– leer –", "– empty –")
	var g: Dictionary = d["g"]
	var dn: Array = G.DIFFS.get(g["diff"], G.DIFFS["jaeger"])["name"]
	return G.L("Tag %d, %s · %d Beweise · %s", "Day %d, %s · %d evidence · %s") % [int(g["day"]), G.fmt_time(g["time"]), int(g["evidence"]), G.Lp(dn)]

static func remove(slot: int) -> void:
	if FileAccess.file_exists(path(slot)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path(slot)))

## nach dem Neuaufbau der Szene anwenden
static func apply(d: Dictionary) -> void:
	var g: Dictionary = d["g"]
	G.time = g["time"]
	G.day = int(g["day"])
	G.nights = int(g["nights"])
	G.clock = g["clock"]
	G.evidence = int(g["evidence"])
	G.evidence_log = g["evidence_log"]
	G.crate_ready_day = int(g["crate_ready_day"])
	G.read_hut = g["read_hut"]
	G.stats = g["stats"]
	G.bearings = g["bearings"]
	G.hut_ammo_taken = g["hut_ammo"]
	G.marks = g.get("marks", [])
	var p: Dictionary = d["player"]
	var pp := _to_v3(p["pos"])
	G.player.spawn(pp, rad_to_deg(p["yaw"]))
	G.player.global_position = pp + Vector3.UP * 0.1
	G.player.hp = p["hp"]
	G.player.battery = p["battery"]
	var c: Dictionary = d["camp"]
	for k in c:
		G.camp.set(k, int(c[k]) if k in ["wood", "pile", "cans"] else c[k])
	var it: Dictionary = d["items"]
	for k in it["counts"]:
		G.items.counts[k] = int(it["counts"][k])
	G.items.pelts = int(it["pelts"])
	G.items.mag = int(it["mag"])
	G.items.reserve = int(it["reserve"])
	G.items.cam_num = int(it["cam_num"])
	G.items.creature_photos = int(it["creature_photos"])
	for o in it["placed"]:
		var extra: Dictionary = o.duplicate()
		if extra.has("num"):
			extra["num"] = int(extra["num"])
		var obj: Dictionary = G.items.spawn_placed(o["type"], _to_v3(o["pos"]), o["yaw"], extra)
		if o.has("armed") and not o["armed"] and G.items.has_method("_close_jaws"):
			obj["armed"] = false
			G.items._close_jaws(obj)
		if o.has("eaten"):
			obj["eaten"] = o["eaten"]
	var cr = G.creature
	var cd: Dictionary = d["creature"]
	cr.hp = cd["hp"]
	cr.anger = int(cd["anger"])
	cr.wound = int(cd["wound"])
	var cpos := _to_v3(cd["pos"])
	cr.global_position = Vector3(cpos.x, Terrain.height_at(cpos.x, cpos.z), cpos.z)
	if not cd["alive"]:
		cr.alive = false
		cr.visible = false
	var pr = G.progress
	for k in d["progress"]:
		var v = d["progress"][k]
		pr.set(k, int(v) if k in ["reported", "cams_placed"] else v)
	for e in d["clues"]:
		var i := int(e[0])
		if i < G.clues.list.size():
			G.clues.list[i]["documented"] = e[1]
			G.clues.list[i]["discovered"] = e[2]
	G.story.from_save(d["story"])
	G.events.from_save(d["events"])
	G.hunt.from_save(d["hunt"])
	if G.flow and d.has("flow"):
		G.flow.from_save(d["flow"])
	G.weather.kind = d["weather"]["kind"]
	G.weather.next = d["weather"]["next"]
	if is_instance_valid(G.runlog):
		G.runlog.from_save(d.get("runlog", {}))
