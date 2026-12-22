extends Node
## Schreckmomente (Port von scares.js): es steht am Rand des Lichtkegels, läuft quer durchs Blickfeld
## oder schaut durchs Bauwagenfenster. Wird von creature.gd über den Knoten "Scares" (Geschwister) gestartet.

const COOLDOWN := 300.0
var last_scare := -1e9

func _ahead(a: float, d: float) -> Vector2:
	var p = G.player
	var y: float = p.yaw - a
	var pp: Vector3 = p.global_position
	return Vector2(pp.x - sin(y) * d, pp.z - cos(y) * d)

func _dry(q: Vector2) -> bool:
	return not Terrain.in_lake(q.x, q.y, 0.0)

func _visible(q: Vector2, h := 1.6) -> bool:
	var e: Vector3 = G.player.cam.global_position
	return not G.creature.line_blocked(e, Vector3(q.x, Terrain.height_at(q.x, q.y) + h, q.y))

func _put(cr, q: Vector2) -> void:
	cr.global_position = Vector3(q.x, Terrain.height_at(q.x, q.y), q.y)

## Auftritt: es war schon in der Nähe (start verlangt < 110 m) – die letzten Meter Spur führen von dort zum Auftrittsort
func _arrive(cr, q: Vector2) -> void:
	var from := Vector2(cr.global_position.x, cr.global_position.z)
	var dir := (q - from).normalized() if from.distance_to(q) > 0.5 else Vector2(0, 1)
	var hd := atan2(-dir.x, -dir.y)
	if G.clues and G.clues.has_method("add_footprint"):
		for k in 6:
			var s := q - dir * (k * 1.1 + 0.6)
			G.clues.add_footprint(s.x, s.y, hd, 1.0 if k % 2 == 0 else -1.0, cr.track_id)
	_put(cr, q)

func start(cr, force := "") -> bool:
	if force == "" and (cr.phase < 1 or G.night_factor() < 0.6 or G.clock - last_scare < COOLDOWN):
		return false
	var p = G.player
	if p.hp <= 0.0 or G.overlay != "":
		return false
	if force == "" and cr.distance_to_player() > 110.0: # kein Sprung aus der Ferne: es muss schon nah sein
		return false
	var kinds := ["fenster"] if p.in_cabin else (["quer", "rand", "rand"] if p.flash_on else ["quer", "rand"])
	var kind: String = force if force != "" else kinds.pick_random()
	var st := {}
	match kind:
		"fenster": st = _stage_window(cr)
		"quer": st = _stage_cross(cr)
		_: st = _stage_edge(cr)
	if st.is_empty():
		return false
	last_scare = G.clock
	Sfx.hush(10.0)
	st["kind"] = kind
	st["step"] = "hush"
	st["t"] = randf_range(2.5, 4.0)
	cr.set_state("scare", st)
	return true

func _stage_window(cr) -> Dictionary:
	var cab: Node3D = G.camp.cabin if G.camp else null
	if cab == null:
		return {}
	var e: Vector3 = G.player.cam.global_position
	var look: Vector3 = -G.player.cam.global_transform.basis.z
	var cand := []
	for l in [Vector3(-0.8, 0, 2.9), Vector3(-1.5, 0, -2.9), Vector3(4.6, 0, 0)]:
		var w := cab.to_global(l)
		var v := Vector2(w.x - e.x, w.z - e.z)
		if (v.x * look.x + v.y * look.z) / maxf(v.length(), 0.01) < 0.5:
			cand.append(w)
	if cand.is_empty():
		return {}
	var w: Vector3 = cand.pick_random()
	_arrive(cr, Vector2(w.x, w.z))
	return {"hold": randf_range(1.2, 1.8), "wait": 14.0}

func _stage_cross(cr) -> Dictionary:
	var d := randf_range(20, 30)
	var side := 1.0 if randf() < 0.5 else -1.0
	var mid := _ahead(0.0, d)
	var y: float = G.player.yaw
	var r := Vector2(cos(y), -sin(y))
	var a := mid - r * 16.0 * side
	var b := mid + r * 26.0 * side
	if not (_dry(a) and _dry(mid) and _dry(b)) or not _visible(mid):
		return {}
	_arrive(cr, a)
	return {"to": b, "hold": 0.0, "wait": 7.0}

func _stage_edge(cr) -> Dictionary:
	for i in 6:
		var q := _ahead(randf_range(0.3, 0.42) * (1.0 if randf() < 0.5 else -1.0), randf_range(15, 24))
		if not _dry(q) or not _visible(q):
			continue
		_arrive(cr, q)
		return {"hold": randf_range(0.5, 0.9), "wait": 12.0}
	return {}

func _look_cos(cr) -> float:
	var cam: Camera3D = G.player.cam
	var v: Vector3 = cr.head_marker.global_position - cam.global_position
	return v.normalized().dot(-cam.global_transform.basis.z)

func update_scare(cr, dt: float) -> void:
	var D: Dictionary = cr.data
	var kind: String = D["kind"]
	if kind == "fenster": # bückt sich zum Fenster und legt den Kopf schief
		cr.hunch = 0.65
		cr.peer = 1.0
	match D["step"]:
		"hush":
			cr.face_player(dt)
			if cr.state_time > D["t"]:
				D["step"] = "show"
				D["t0"] = cr.state_time
				if kind == "fenster":
					Sfx.breath(cr.global_position)
					get_tree().create_timer(0.9).timeout.connect(func(): Sfx.thump(cr.global_position + Vector3.UP, 1.0))
		"show":
			if kind == "quer":
				cr.move_to(D["to"].x, D["to"].y, 8.5, dt, false)
			else:
				cr.face_player(dt)
			var seen: bool = _look_cos(cr) > (0.985 if kind == "rand" else 0.9) and (cr.player_sees() or kind == "fenster")
			if seen:
				Sfx.sting()
				cr.last_seen = G.clock
				if is_instance_valid(G.runlog):
					G.runlog.add("scare", {"fenster": G.L("Es sah durchs Fenster herein", "It looked in through the window"), "quer": G.L("Es lief durch den Lichtkegel", "It walked through the beam of light"), "rand": G.L("Es stand am Rand des Lichts", "It stood at the edge of the light")}[kind])
				D["step"] = "hold"
				D["t0"] = cr.state_time
			elif cr.state_time - D["t0"] > D["wait"]:
				_end(cr)
		"hold":
			if kind == "quer":
				cr.move_to(D["to"].x, D["to"].y, 8.5, dt, false)
				if cr.state_time - D["t0"] > 1.2:
					_end(cr)
				return
			cr.face_player(dt)
			if cr.state_time - D["t0"] > D["hold"]:
				if kind == "rand":
					G.player.flicker = 0.35
				D["step"] = "gone"
				D["t0"] = cr.state_time
		"gone":
			var p: Vector3 = G.player.global_position
			if kind == "fenster":
				var v := Vector2(cr.global_position.x - p.x, cr.global_position.z - p.z).normalized()
				cr.face_player(dt)
				var np := Vector2(cr.global_position.x, cr.global_position.z) + v * 3.0 * dt
				_put(cr, np)
			if cr.state_time - D["t0"] > (0.12 if kind == "rand" else 0.9):
				_end(cr) # läuft wirklich davon (Spur und Schritte stimmen), statt sich in Luft aufzulösen

func _end(cr) -> void:
	cr.hunch = 0.1
	cr.event_timer = randf_range(40, 70)
	cr.set_state("leave")
