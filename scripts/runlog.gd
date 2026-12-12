extends Node
## Spielprotokoll (Port von runlog.js): zeichnet die Runde auf (Begegnungen, Schaden, Beweise, Phasen, Feuer, Verlauf),
## wird mit dem Spielstand gespeichert und am Ende als Rückblick gezeigt (Kacheln, Verlaufskurve, wichtigste Momente).

const ENC := ["stalk", "freeze", "charge", "raid", "sabotage"]
const MAX_EV := 400
const MAX_SMP := 500
const SAMPLE_EVERY := 15.0 # Sekunden Echtzeit

var events: Array = [] # {d, t, k, m, p}
var samples: Array = [] # {t, hp, dist, ev}
var st := {}
var _sample_t := 0.0
var _last_phase := 0
var _last_enc := -99.0

func _ready() -> void:
	G.runlog = self
	reset()
	G.note_posted.connect(_on_note)
	G.evidence_added.connect(func(text: String, pts: int): add("ev", text, pts))

func reset() -> void:
	events = []
	samples = []
	st = {"dmg": 0, "hurt_by": {}, "enc": 0, "closest": 999, "hits": 0, "fire_out": 0, "scares": 0}
	_sample_t = 0.0
	_last_phase = 0
	_last_enc = -99.0

func _enc_name(s: String) -> String:
	return {"stalk": G.L("schleicht dir nach", "stalks you"), "freeze": G.L("erstarrt im Licht", "freezes in the light"),
		"charge": G.L("greift an", "attacks"), "raid": G.L("überfällt das Camp", "raids the camp"), "sabotage": G.L("sabotiert das Camp", "sabotages the camp")}.get(s, s)

func add(k: String, m: String, p := 0) -> void:
	if k == "note" and OS.is_debug_build() and "--selftest" in str(OS.get_cmdline_user_args()):
		return
	events.append({"d": G.day, "t": snappedf(G.time, 0.001), "k": k, "m": m, "p": p})
	if k == "scare":
		st["scares"] += 1
	if events.size() > MAX_EV:
		for i in events.size():
			if events[i]["k"] == "note": # Hinweise zuerst opfern
				events.remove_at(i)
				break
		if events.size() > MAX_EV:
			events.remove_at(0)

func _on_note(text: String, _secs: float, _important: bool) -> void:
	if text.begins_with("+"):
		return # Beweise kommen getrennt
	if "erloschen" in text or "gone out" in text:
		st["fire_out"] += 1
		add("fire", text)
	else:
		add("note", text)

## aus creature.set_state
func on_state(s: String, d: float) -> void:
	if not s in ENC or G.clock - _last_enc < 20.0:
		return
	_last_enc = G.clock
	st["enc"] += 1
	st["closest"] = mini(st["closest"], int(d))
	add("enc", G.L("Es %s (%d m)", "It %s (%d m)") % [_enc_name(s), int(d)], int(d))

## aus player.damage (Gesundheit vorher/nachher)
func on_hurt(lost: float, from: Vector3) -> void:
	var l := int(round(lost))
	if l <= 0:
		return
	var cause := _cause(from)
	st["dmg"] += l
	st["hurt_by"][cause] = int(st["hurt_by"].get(cause, 0)) + l
	add("hurt", G.L("-%d Gesundheit (%s)", "-%d health (%s)") % [l, cause], l)

func _cause(from: Vector3) -> String:
	var cr = G.creature
	if from == Vector3.INF:
		return G.L("Sturz/Falle", "fall/trap")
	if cr.alive and Vector2(from.x - cr.global_position.x, from.z - cr.global_position.z).length() < 5.0:
		return G.L("Das Biest", "the Beast")
	if cr.state == "throw" or not cr.rocks.is_empty():
		return G.L("Steinwurf", "thrown rock")
	return G.L("Wildtier", "wild animal")

## aus creature.take_damage
func on_hit(part: String, lost: float) -> void:
	st["hits"] += 1
	var pn: String = {"head": G.L("Kopf", "head"), "chest": G.L("Brust", "chest"), "legs": G.L("Beine", "legs")}.get(part, part)
	add("hit", "%s: %s (-%d)" % [G.L("Treffer", "Hit"), pn, int(lost)], int(lost))

func on_end(kind: String) -> void:
	add("end", {"kill": G.L("Das Biest ist tot", "The Beast is dead"), "escape": G.L("Mit dem Hubschrauber entkommen", "Escaped by helicopter"),
		"death": G.L("Gestorben", "Died"), "demo": G.L("Ende der Demo", "End of the demo")}.get(kind, kind))
	sample()

func _process(dt: float) -> void:
	if not G.running or G.paused or G.over or G.creature == null:
		return
	var cr = G.creature
	if cr.phase != _last_phase:
		if cr.phase > _last_phase:
			add("phase", G.L("Die Kreatur erreicht Phase %d", "The creature reaches phase %d") % cr.phase)
		_last_phase = cr.phase
	if cr.alive and cr.state in ENC:
		st["closest"] = mini(st["closest"], int(cr.distance_to_player()))
	_sample_t += dt
	if _sample_t >= SAMPLE_EVERY:
		_sample_t = 0.0
		sample()

func sample() -> void:
	var cr = G.creature
	samples.append({"t": snappedf(G.time, 0.001), "hp": int(G.player.hp), "dist": int(minf(400.0, cr.distance_to_player())) if cr.alive else -1, "ev": G.evidence})
	if samples.size() > MAX_SMP:
		var thin := []
		for i in samples.size():
			if i % 2 == 0:
				thin.append(samples[i])
		samples = thin

func to_save() -> Dictionary:
	return {"events": events, "samples": samples, "st": st, "last_phase": _last_phase}

func from_save(d) -> void:
	reset()
	if not d is Dictionary:
		return
	events = d.get("events", [])
	samples = d.get("samples", [])
	_last_phase = int(d.get("last_phase", 0))
	for k in d.get("st", {}):
		st[k] = d["st"][k]

# ---------------- Rückblick (Endbildschirm) ----------------
func key_moments() -> Array:
	var key := []
	for e in events:
		var k: String = e["k"]
		var p := int(e.get("p", 0))
		if k in ["enc", "hit", "phase", "fire", "end", "scare", "task", "night"] or (k == "hurt" and p >= 15) or (k == "ev" and p >= 5):
			key.append(e)
	if key.size() > 8:
		key = key.slice(0, 2) + key.slice(key.size() - 6)
	return key

const ICON := {"enc": "◆", "hit": "✦", "phase": "▲", "fire": "✕", "end": "■", "hurt": "●", "ev": "+", "scare": "◆", "task": "✉", "night": "☾"}

## Baut den Rückblick in einen Container (Kacheln, Kurve, Liste)
func build_review(parent: Container) -> void:
	var tiles := HBoxContainer.new()
	tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	tiles.add_theme_constant_override("separation", 26)
	parent.add_child(tiles)
	var closest: int = st["closest"]
	for t in [[str(G.day), G.L("Tage", "Days")], [str(G.evidence), G.L("Beweise", "Evidence")], [str(st["enc"]), G.L("Begegnungen", "Encounters")],
			["–" if closest > 900 else "%d m" % closest, G.L("am nächsten", "closest")], [str(st["dmg"]), G.L("Schaden", "Damage")],
			[str(st["hits"]), G.L("Treffer am Biest", "Hits on it")], [str(st["fire_out"]), G.L("Feuer aus", "Fire out")]]:
		var v := VBoxContainer.new()
		var a := Label.new()
		a.text = t[0]
		a.add_theme_font_size_override("font_size", 24)
		a.add_theme_color_override("font_color", Color(0.91, 0.88, 0.8))
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var b := Label.new()
		b.text = t[1]
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Color(0.65, 0.62, 0.55))
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(a)
		v.add_child(b)
		tiles.add_child(v)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	parent.add_child(row)
	var chart := Control.new()
	chart.custom_minimum_size = Vector2(400, 120)
	chart.draw.connect(_draw_chart.bind(chart))
	row.add_child(chart)
	var lst := Label.new()
	var lines := []
	for e in key_moments():
		lines.append("T%d %s   %s %s" % [e["d"], G.fmt_time(fmod(float(e["t"]), 24.0)), ICON.get(e["k"], "·"), e["m"]])
	lst.text = "\n".join(lines)
	lst.add_theme_font_size_override("font_size", 12)
	lst.add_theme_color_override("font_color", Color(0.78, 0.75, 0.67))
	lst.custom_minimum_size = Vector2(420, 0)
	lst.autowrap_mode = TextServer.AUTOWRAP_OFF
	lst.clip_text = true
	row.add_child(lst)

func _draw_chart(c: Control) -> void:
	var W := c.size.x
	var H := c.size.y
	var P := 8.0
	var font := c.get_theme_default_font()
	if samples.size() < 2:
		c.draw_string(font, Vector2(P, H * 0.5), G.L("Zu kurz für einen Verlauf.", "Too short for a chart."), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.88, 0.8, 0.5))
		return
	var t0: float = samples[0]["t"]
	var t1: float = samples[-1]["t"]
	var span := maxf(0.01, t1 - t0)
	var X := func(t: float) -> float: return P + (t - t0) / span * (W - 2.0 * P)
	var Y := func(v: float) -> float: return H - P - v * (H - 2.0 * P)
	c.draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, 0.03))
	# Nächte als dunkle Bänder (20:00–6:30)
	var d := floorf(t0 / 24.0) * 24.0 - 24.0
	while d < t1:
		var a := maxf(t0, d + 20.0)
		var b := minf(t1, d + 30.5)
		if b > a:
			c.draw_rect(Rect2(X.call(a), P, X.call(b) - X.call(a), H - 2.0 * P), Color(0.24, 0.31, 0.47, 0.25))
		d += 24.0
	var evmax := 10.0
	for s in samples:
		evmax = maxf(evmax, float(s["ev"]))
	var pe := PackedVector2Array()
	var ph := PackedVector2Array()
	for s in samples:
		pe.append(Vector2(X.call(float(s["t"])), Y.call(float(s["ev"]) / evmax)))
		ph.append(Vector2(X.call(float(s["t"])), Y.call(float(s["hp"]) / 100.0)))
	c.draw_polyline(pe, Color(0.91, 0.88, 0.8, 0.55), 2.0)
	c.draw_polyline(ph, Color(0.78, 0.35, 0.29), 2.5)
	for e in events:
		var t: float = e["t"]
		if t < t0 or t > t1:
			continue
		if e["k"] in ["enc", "scare"]:
			c.draw_rect(Rect2(X.call(t) - 1.5, P, 3, 16), Color(0.88, 0.63, 0.25))
		elif e["k"] == "hurt":
			c.draw_rect(Rect2(X.call(t) - 1.5, H - P - 14, 3, 14), Color(0.78, 0.35, 0.29))
