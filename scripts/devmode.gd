extends Node3D
## Entwicklermodus (F9, Port von routes.js): Kreatur und Tiere durch Wände markiert (Zustand, Entfernung),
## Laufspuren und Ziellinie der Kreatur, Spuren auf der Karte, KI-/Leistungs-Infokasten unten links und
## Test-Knöpfe im Pausemenü (Zeit, Wetter, Kreatur herholen, Wut, Heilen, Beweise, Unverwundbar).
## An/aus wird in den Einstellungen gespeichert.

const COLORS := {"creature": Color(1.0, 0.19, 0.19), "deer": Color(1.0, 0.63, 0.19), "wolf": Color(0.25, 0.63, 1.0), "boar": Color(0.69, 0.44, 1.0)}
const NAMES := {"creature": "Das Biest", "deer": "Reh", "wolf": "Wolf", "boar": "Wildschwein"}
const STATE_DE := {
	"rest": "ruht", "roam": "streift", "watch": "beobachtet", "stalk": "schleicht an", "freeze": "erstarrt", "charge": "ANGRIFF", "throw": "wirft",
	"leave": "zieht ab", "flee": "flieht", "investigate": "untersucht", "bait": "zum Köder", "hunt": "jagt Reh", "feed": "frisst",
	"sabotage": "Wildkamera", "raid": "Überfall Camp", "trapped": "in Falle", "dead": "tot", "idle": "steht", "walk": "geht",
	"approach": "nähert sich", "circle": "kreist", "lunge": "springt an", "scare": "erschreckt", "drink": "trinkt", "graze": "äst",
}
const ACTIONS := [["h1", "+1 h"], ["h6", "+6 h"], ["night", "Nacht"], ["day", "Mittag"], ["weather", "Wetter ›"], ["summon", "Kreatur herholen"],
	["phase", "Wut +1"], ["heal", "Heilen"], ["evidence", "+5 Beweise"], ["god", "Unverwundbar"]]

var on := false
var god := false
var tracks := {} # Objekt-ID -> {node, kind, pts: PackedVector3Array, label: Label3D, line: MeshInstance3D}
var target_line: MeshInstance3D
var box: Label
var layer: CanvasLayer
var _sample := 0.0
var _ms := 16.0
var _line_mat: StandardMaterial3D

func _ready() -> void:
	G.dev = self
	on = G.dev_allowed() and (bool(G.settings.get("dev", false)) or "--dev" in OS.get_cmdline_user_args())
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.vertex_color_use_as_albedo = true
	_line_mat.no_depth_test = true
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_mat.render_priority = 10
	target_line = MeshInstance3D.new()
	target_line.mesh = ImmediateMesh.new()
	target_line.material_override = _line_mat
	target_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(target_line)
	layer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	sb.border_width_left = 3
	sb.border_color = COLORS["creature"]
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", sb)
	panel.offset_left = 12
	panel.offset_top = 92
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(panel)
	box = Label.new()
	box.add_theme_font_size_override("font_size", 12)
	box.add_theme_color_override("font_color", Color(0.93, 0.93, 0.93))
	box.add_theme_constant_override("line_spacing", 1)
	panel.add_child(box)
	_apply()

func _unhandled_input(e: InputEvent) -> void:
	if not G.dev_allowed():
		return
	if e.is_action_pressed("dev"):
		toggle()
		get_viewport().set_input_as_handled()

func toggle(force = null) -> void:
	on = (not on) if force == null else bool(force)
	G.settings["dev"] = on
	G.save_settings()
	_apply()
	if G.running:
		G.note("Entwicklermodus an (F9): Kreatur und Tiere sichtbar" if on else "Entwicklermodus aus (F9)", 3)

func _apply() -> void:
	layer.visible = on
	target_line.visible = on
	for t in tracks.values():
		t["label"].visible = on
		t["line"].visible = on
	if G.hud and G.hud.get("map_draw") != null:
		G.hud.map_draw.queue_redraw()

# ---------------- Test-Aktionen ----------------
func action(a: String) -> void:
	var cr = G.creature
	var p = G.player
	var W = G.weather
	match a:
		"h1":
			G.advance_time(1.0 * G.SECONDS_PER_HOUR)
			_say("+1 Stunde")
		"h6":
			G.advance_time(6.0 * G.SECONDS_PER_HOUR)
			_say("+6 Stunden")
		"night":
			G.time = floorf(G.time / 24.0) * 24.0 + 23.0
			_say("Nacht (23 Uhr)")
		"day":
			G.time = floorf(G.time / 24.0) * 24.0 + 12.0 + (24.0 if fmod(G.time, 24.0) > 12.0 else 0.0)
			_say("Mittag (12 Uhr)")
		"weather":
			if W:
				var order := ["klar", "nebel", "regen", "gewitter"]
				W.set_kind(order[(order.find(W.kind) + 1) % order.size()], 6.0)
				_say("Wetter: " + W.kind)
		"summon":
			if cr.alive:
				var ang: float = p.yaw + PI + randf_range(-0.5, 0.5)
				var x: float = p.global_position.x - sin(ang) * 40.0
				var z: float = p.global_position.z - cos(ang) * 40.0
				cr.global_position = Vector3(x, Terrain.height_at(x, z), z)
				cr.set_state("stalk", {"timer": 30.0, "offset": 0.4, "dist": 35.0})
				_say("Kreatur 40 m hinter dir, schleicht an")
		"phase":
			cr.anger = mini(3, cr.anger + 1)
			cr.compute_phase()
			_say("Wut +1 → Phase %d" % cr.phase)
		"heal":
			p.hp = 100.0
			p.stamina = 100.0
			p.battery = 100.0
			_say("Leben, Ausdauer, Batterie voll")
		"evidence":
			G.add_evidence("Entwickler", 5)
		"god":
			god = not god
			_say("Unverwundbar " + ("an" if god else "aus"))

func _say(t: String) -> void:
	G.note("[Entwickler] " + t, 3)

## Knöpfe für das Pausemenü
func add_buttons(parent: Container) -> void:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for ac in ACTIONS:
		var b := Button.new()
		b.text = ac[1]
		b.add_theme_font_size_override("font_size", 13)
		var id: String = ac[0]
		b.pressed.connect(func(): action(id))
		grid.add_child(b)
	parent.add_child(grid)

# ---------------- Markierungen ----------------
func _track_for(obj: Node3D, kind: String) -> Dictionary:
	var id := obj.get_instance_id()
	if tracks.has(id):
		return tracks[id]
	var lab := Label3D.new()
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.no_depth_test = true
	lab.fixed_size = true
	lab.pixel_size = 0.0011
	lab.font_size = 22
	lab.outline_size = 8
	lab.outline_modulate = Color(0, 0, 0, 0.9)
	lab.modulate = COLORS[kind]
	lab.render_priority = 11
	lab.outline_render_priority = 10
	lab.visible = on
	add_child(lab)
	var line := MeshInstance3D.new()
	line.mesh = ImmediateMesh.new()
	line.material_override = _line_mat
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.visible = on
	add_child(line)
	var t := {"node": obj, "kind": kind, "pts": PackedVector3Array(), "label": lab, "line": line}
	tracks[id] = t
	return t

func _creature_target(cr) -> Variant:
	var d: Dictionary = cr.data
	if not cr.via.is_empty():
		return Vector2(cr.via["x"], cr.via["z"])
	if cr.state in ["charge", "stalk", "throw", "freeze"]:
		return Vector2(G.player.global_position.x, G.player.global_position.z)
	for k in ["bait", "deer", "cam"]:
		if d.has(k) and d[k] is Dictionary and d[k].has("pos"):
			return Vector2(d[k]["pos"].x, d[k]["pos"].z)
		if d.has(k) and d[k] is Node3D and is_instance_valid(d[k]):
			return Vector2(d[k].global_position.x, d[k].global_position.z)
	if d.has("tx"):
		return Vector2(d["tx"], d["tz"])
	if d.has("x") and d.has("z"):
		return Vector2(d["x"], d["z"])
	if d.has("target") and d["target"] is Vector3:
		return Vector2(d["target"].x, d["target"].z)
	return null

func _process(dt: float) -> void:
	_ms = lerpf(_ms, dt * 1000.0, 0.08)
	if not on or G.player == null or G.creature == null:
		return
	var cr = G.creature
	var list := [[cr, "creature", cr.state if cr.alive else "dead"]]
	if G.wildlife:
		for a in G.wildlife.animals:
			if is_instance_valid(a):
				list.append([a, a.kind, a.state if a.alive else "dead"])
	var seen := {}
	for it in list:
		seen[(it[0] as Node3D).get_instance_id()] = true
	for id in tracks.keys():
		if not seen.has(id):
			tracks[id]["label"].queue_free()
			tracks[id]["line"].queue_free()
			tracks.erase(id)
	_sample -= dt
	var do_sample := _sample <= 0.0
	if do_sample:
		_sample = 0.5
	var pp: Vector3 = G.player.global_position
	for it in list:
		var n: Node3D = it[0]
		var kind: String = it[1]
		var t := _track_for(n, kind)
		var p := n.global_position
		var h := 3.6 if kind == "creature" else (1.6 if kind == "deer" else 1.2)
		var lab: Label3D = t["label"]
		lab.position = p + Vector3.UP * h
		lab.text = "● %s: %s · %d m" % [NAMES.get(kind, kind), STATE_DE.get(it[2], it[2]), int(Vector2(p.x - pp.x, p.z - pp.z).length())]
		if do_sample:
			var pts: PackedVector3Array = t["pts"]
			if pts.is_empty() or Vector2(pts[-1].x - p.x, pts[-1].z - p.z).length() > 0.3:
				pts.append(p + Vector3.UP * 0.6)
				if pts.size() > (1800 if kind == "creature" else 400):
					pts.remove_at(0)
				t["pts"] = pts
				_draw_line(t["line"].mesh, pts, COLORS[kind] * Color(1, 1, 1, 0.8))
	# Ziellinie der Kreatur
	var im: ImmediateMesh = target_line.mesh
	im.clear_surfaces()
	var tg = _creature_target(cr) if cr.alive else null
	if tg != null:
		var tgv: Vector2 = tg
		var a: Vector3 = cr.global_position + Vector3.UP * 2.0
		var b := Vector3(tgv.x, Terrain.height_at(tgv.x, tgv.y) + 1.0, tgv.y)
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		var segs := int(clampf(a.distance_to(b) / 1.5, 1.0, 200.0))
		for i in segs: # gestrichelt
			if i % 2 == 0:
				im.surface_set_color(Color(1, 1, 1, 0.9))
				im.surface_add_vertex(a.lerp(b, float(i) / segs))
				im.surface_add_vertex(a.lerp(b, float(i + 1) / segs))
		im.surface_end()
	_update_box(tg)

func _draw_line(im: ImmediateMesh, pts: PackedVector3Array, c: Color) -> void:
	im.clear_surfaces()
	if pts.size() < 2:
		return
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for q in pts:
		im.surface_set_color(c)
		im.surface_add_vertex(q)
	im.surface_end()

func _update_box(tg) -> void:
	layer.visible = G.overlay == ""
	var cr = G.creature
	var pl = G.player
	var W = G.weather
	var camp = G.camp
	var cnt := {"deer": 0, "wolf": 0, "boar": 0}
	if G.wildlife:
		for a in G.wildlife.animals:
			if a.alive and cnt.has(a.kind):
				cnt[a.kind] += 1
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var cp: Vector3 = cr.global_position
	var lines := PackedStringArray()
	lines.append("ENTWICKLERMODUS (F9)%s" % ("  · UNVERWUNDBAR" if god else ""))
	lines.append("Leistung: %d FPS (%.1f ms) · %d Aufrufe · %dk Dreiecke · %s" % [Engine.get_frames_per_second(), _ms, draws, prims / 1000, G.settings["quality"]])
	lines.append("Das Biest: %s (%d s)" % [STATE_DE.get(cr.state, cr.state), int(cr.state_time)])
	lines.append("  Phase %d · Wut %d · HP %d/%d · %d m" % [cr.phase, cr.anger, int(cr.hp), int(cr.max_hp), int(cr.distance_to_player())])
	var tgt := ""
	if tg != null:
		tgt = " → Ziel %d / %d" % [int(tg.x), int(tg.y)]
	lines.append("  Pos %d / %d%s" % [int(cp.x), int(cp.z), tgt])
	lines.append("  Angriff %s · Camp %s · Blut %d %%" % ["bereit" if cr.can_charge() else "Pause", "sicher" if cr.camp_safe() else "UNSICHER", int(cr.bleed * 100.0)])
	lines.append("Rehe: %d · Wölfe: %d · Wildschweine: %d" % [cnt["deer"], cnt["wolf"], cnt["boar"]])
	if W:
		lines.append("Wetter: %s (Wechsel in %.1f h) · %s Uhr, Tag %d" % [W.kind, maxf(0.0, W.next - G.time), G.fmt_time(fmod(G.time, 24.0)), G.day])
	if camp:
		lines.append("Feuer %d %% · Strom %s%s" % [int(camp.fuel), "an" if camp.has_power() else "aus", " (Kabel!)" if camp.cable_cut else ""])
	var flags := ""
	if pl.elevated:
		flags += " · Hochsitz"
	if pl.in_cabin:
		flags += " · Bauwagen"
	if pl.in_camp:
		flags += " · Camp"
	lines.append("Du: %d / %d · HP %d%s" % [int(pl.global_position.x), int(pl.global_position.z), int(pl.hp), flags])
	box.text = "\n".join(lines)

## Spuren auf der Karte (aus hud._draw_map)
func draw_map(d: Control, w2m: Callable) -> void:
	if not on:
		return
	var font := ThemeDB.fallback_font
	for t in tracks.values():
		var kind: String = t["kind"]
		var pts: PackedVector3Array = t["pts"]
		var col: Color = COLORS[kind]
		if pts.size() >= 2:
			var mp := PackedVector2Array()
			for q in pts:
				mp.append(w2m.call(q.x, q.z))
			d.draw_polyline(mp, col * Color(1, 1, 1, 0.9 if kind == "creature" else 0.55), 2.0 if kind == "creature" else 1.0)
		var n: Node3D = t["node"]
		if not is_instance_valid(n):
			continue
		var p: Vector2 = w2m.call(n.global_position.x, n.global_position.z)
		d.draw_circle(p, 5.0 if kind == "creature" else 3.0, col)
		if kind == "creature":
			var txt: String = STATE_DE.get(G.creature.state, G.creature.state)
			d.draw_string_outline(font, p + Vector2(-30, -9), txt, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, 3, Color(0, 0, 0, 0.8))
			d.draw_string(font, p + Vector2(-30, -9), txt, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, col)
