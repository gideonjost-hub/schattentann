extends CanvasLayer
## HUD: Uhr, Beweise, Leben/Ausdauer/Lampe, Meldungen, Fadenkreuz, Interaktions-Hinweis, Treffer-Rückmeldung, Untertitel.

var root: Control
var clock: Label
var ev_label: Label
var notes_box: VBoxContainer
var prompt: Label
var bars := {}
var hurt_rect: ColorRect
var hurt_a := 0.0
var fade: ColorRect
var cap_box: VBoxContainer
var obj_label: Label
var compass: Label
var note_log: Array = []
var _cap_last := {}

func _ready() -> void:
	layer = 5
	call_deferred("_ignore_mouse", self)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	hurt_rect = ColorRect.new()
	hurt_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform float a = 0.0; void fragment(){ vec2 d = UV - 0.5; float v = smoothstep(0.25, 0.75, length(d * vec2(1.3, 1.0))); COLOR = vec4(0.45, 0.0, 0.0, v * a); }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	hurt_rect.material = sm
	root.add_child(hurt_rect)
	clock = _label(Vector2(24, 18), 22)
	ev_label = _label(Vector2(24, 50), 16)
	compass = _label(Vector2(0, 14), 18)
	_at(compass, 0.5, 0.0, -200, 14, 400, 30)
	compass.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_label = _label(Vector2(0, 18), 15)
	_at(obj_label, 1.0, 0.0, -420, 18, 400, 200)
	obj_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	obj_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	notes_box = VBoxContainer.new()
	_at(notes_box, 0.0, 1.0, 24, -330, 620, 200)
	notes_box.alignment = BoxContainer.ALIGNMENT_END
	notes_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(notes_box)
	cap_box = VBoxContainer.new()
	_at(cap_box, 0.5, 1.0, -300, -190, 600, 90)
	cap_box.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(cap_box)
	var y := -120
	for k in [["hp", G.L("LEBEN", "HEALTH"), Color(0.75, 0.2, 0.18)], ["st", G.L("AUSDAUER", "STAMINA"), Color(0.75, 0.68, 0.4)], ["bat", G.L("LAMPE [F]", "LAMP [F]"), Color(0.85, 0.82, 0.6)]]:
		var l := _label(Vector2(24, 0), 12)
		_at(l, 0.0, 1.0, 24, y, 100, 20)
		l.text = k[1]
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.45)
		_at(bg, 0.0, 1.0, 130, y + 4, 180, 8)
		root.add_child(bg)
		var fg := ColorRect.new()
		fg.color = k[2]
		fg.size = Vector2(180, 8)
		bg.add_child(fg)
		bars[k[0]] = fg
		y += 24
	prompt = _label(Vector2(0, 0), 17)
	_at(prompt, 0.5, 0.5, -300, 60, 600, 30)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.55)
	_at(dot, 0.5, 0.5, -1.5, -1.5, 3, 3)
	root.add_child(dot)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	G.note_posted.connect(note)
	_build_m2()
	G.hud = self

## Verankern über Offsets (Elterngröße ist beim Aufbau noch 0)
func _at(c: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h

func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = Color(0.92, 0.89, 0.8)
	ls.outline_size = 4
	ls.outline_color = Color(0, 0, 0, 0.7)
	ls.shadow_color = Color(0, 0, 0, 0.35)
	l.label_settings = ls
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l

func note(text: String, secs := 5.0, important := false) -> void:
	note_log.push_front({"text": text, "time": G.time})
	if note_log.size() > 40:
		note_log.pop_back()
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 16
	ls.font_color = Color(1.0, 0.85, 0.5) if important else Color(0.93, 0.9, 0.82)
	ls.outline_size = 5
	ls.outline_color = Color(0, 0, 0, 0.75)
	l.label_settings = ls
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(600, 0)
	notes_box.add_child(l)
	while notes_box.get_child_count() > 4:
		notes_box.get_child(0).queue_free()
		notes_box.remove_child(notes_box.get_child(0))
	var tw := create_tween()
	tw.tween_interval(secs)
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)

func hurt(dmg: float, _from: Vector3) -> void:
	hurt_a = minf(1.0, hurt_a + dmg / 30.0)

## Untertitel für Geräusche: „[Klopfen · vorne links · fern]“
const CAP := {"growl": ["Knurren", "Growling"], "howl": ["Heulen", "Howling"], "knock": ["Klopfen", "Knocking"], "snap": ["Äste knacken", "Branches snapping"],
	"breath": ["Schweres Atmen", "Heavy breathing"], "thump": ["Schwere Schritte", "Heavy footsteps"], "roar": ["Brüllen", "Roaring"], "crash": ["Krachen", "Crashing"], "swipe": ["Etwas fliegt auf dich zu!", "Something is flying at you!"]}
func caption(sname: String, pos: Vector3) -> void:
	if not CAP.has(sname) or not G.player:
		return
	var p := G.player.global_position
	var d := Vector2(pos.x - p.x, pos.z - p.z)
	if d.length() < 3.0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_cap_last.get(sname, -99.0)) < 3.0:
		return
	_cap_last[sname] = now
	var ang := rad_to_deg(G.angle_diff(G.player.yaw, atan2(-d.x, -d.y)))
	var dir := G.L("vorne", "front") if absf(ang) < 30.0 else (G.L("hinten", "behind") if absf(ang) > 150.0 else (G.L("links", "left") if ang > 0.0 else G.L("rechts", "right")))
	var dist := G.L("nah", "near") if d.length() < 25.0 else ("" if d.length() < 90.0 else G.L("fern", "far"))
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 17
	ls.font_color = Color(1.0, 0.82, 0.4) if sname in ["roar", "swipe", "breath"] else Color(0.9, 0.9, 0.9)
	ls.outline_size = 5
	ls.outline_color = Color(0, 0, 0, 0.8)
	l.label_settings = ls
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text = "[%s · %s%s]" % [G.Lp(CAP[sname]), dir, (" · " + dist) if dist != "" else ""]
	cap_box.add_child(l)
	var tw := create_tween()
	tw.tween_interval(3.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)

func set_prompt(t: String) -> void:
	prompt.text = t

func _process(dt: float) -> void:
	if not G.player:
		return
	var p = G.player
	var wx := ""
	if G.weather and G.weather.has_method("label") and G.weather.label() != "":
		wx = "  ·  " + G.weather.label().to_upper()
	clock.text = "%s %d  ·  %s%s" % [G.L("TAG", "DAY"), G.day, G.fmt_time(G.time), wx]
	ev_label.text = "%s: %d" % [G.L("Beweise", "Evidence"), G.evidence]
	bars["hp"].size.x = 180.0 * p.hp / 100.0
	bars["st"].size.x = 180.0 * p.stamina / 100.0
	bars["bat"].size.x = 180.0 * p.battery / 100.0
	compass.text = "%s  %d°" % [G.compass_name(rad_to_deg(-p.yaw)), int(fposmod(rad_to_deg(-p.yaw), 360.0))]
	hurt_a = maxf(0.0, hurt_a - dt * 0.5)
	var low := clampf((35.0 - p.hp) / 35.0, 0.0, 1.0) * (0.35 + 0.15 * sin(Time.get_ticks_msec() / 300.0))
	(hurt_rect.material as ShaderMaterial).set_shader_parameter("a", maxf(hurt_a, low))
	_update_m2()
	if G.progress and G.progress.has_method("objective_text"):
		obj_label.text = G.progress.objective_text()

# ======================= M2: Ausrüstung, Fenster, Karte =======================
var item_labels: Array = []
var scope_rect: ColorRect
var flash_rect: ColorRect
var shot_box: VBoxContainer
var panel: PanelContainer
var panel_text: RichTextLabel
var map_root: Control
var map_tex: TextureRect
var map_draw: Control
var closed_frame := -1
const MAP_PX := 560.0

func _build_m2() -> void:
	# Ausrüstungsleiste unten Mitte
	var bar := HBoxContainer.new()
	_at(bar, 0.5, 1.0, -470, -44, 940, 30)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 14)
	root.add_child(bar)
	for i in 9:
		var l := Label.new()
		var ls := LabelSettings.new()
		ls.font_size = 13
		ls.outline_size = 4
		ls.outline_color = Color(0, 0, 0, 0.8)
		l.label_settings = ls
		bar.add_child(l)
		item_labels.append(l)
	# Zielfernrohr / Fernglas
	scope_rect = ColorRect.new()
	scope_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SCOPE_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	scope_rect.material = sm
	scope_rect.visible = false
	root.add_child(scope_rect)
	flash_rect = ColorRect.new()
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(1, 1, 1, 0)
	root.add_child(flash_rect)
	shot_box = VBoxContainer.new()
	_at(shot_box, 1.0, 1.0, -320, -300, 300, 190)
	root.add_child(shot_box)
	# Fenster (Funkgerät, Tagebuch, Notizbuch)
	panel = PanelContainer.new()
	_at(panel, 0.5, 0.5, -420, -320, 840, 640)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.085, 0.07, 0.94)
	sb.border_color = Color(0.45, 0.4, 0.3)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	panel_text = RichTextLabel.new()
	panel_text.bbcode_enabled = true
	panel_text.add_theme_font_size_override("normal_font_size", 16)
	panel_text.add_theme_font_size_override("bold_font_size", 16)
	panel_text.add_theme_color_override("default_color", Color(0.9, 0.87, 0.78))
	panel.add_child(panel_text)
	panel.visible = false
	root.add_child(panel)
	# Karte
	map_root = Control.new()
	_at(map_root, 0.5, 0.5, -MAP_PX * 0.5, -MAP_PX * 0.5, MAP_PX, MAP_PX)
	map_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_tex = TextureRect.new()
	map_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_tex.stretch_mode = TextureRect.STRETCH_SCALE
	map_tex.modulate = Color(1, 1, 1, 0.93)
	map_root.add_child(map_tex)
	map_draw = Control.new()
	map_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_draw.clip_contents = true
	map_draw.draw.connect(_draw_map)
	map_root.add_child(map_draw)
	map_root.visible = false
	root.add_child(map_root)

const SCOPE_SHADER := """shader_type canvas_item;
uniform float k = 0.0;
uniform bool bino = false;
uniform vec2 res = vec2(1600.0, 900.0);
void fragment() {
	vec2 p = (UV - 0.5) * vec2(res.x / res.y, 1.0);
	if (bino) {
		float d = min(length(p - vec2(-0.2, 0.0)), length(p - vec2(0.2, 0.0)));
		COLOR = vec4(0.0, 0.0, 0.0, smoothstep(0.38, 0.42, d));
	} else {
		float d = length(p);
		float a = smoothstep(0.43, 0.45, d);
		float cross = ((abs(p.x) < 0.0012 || abs(p.y) < 0.0012) && d < 0.43) ? 1.0 : 0.0;
		float post = (abs(p.x) < 0.004 && p.y > 0.03 && d < 0.43) ? 1.0 : 0.0;
		COLOR = vec4(0.0, 0.0, 0.0, max(a, max(cross, post) * 0.9) * k);
	}
}"""

func set_scope(k: float, bino: bool) -> void:
	scope_rect.visible = k > 0.0 or bino
	var sm := scope_rect.material as ShaderMaterial
	sm.set_shader_parameter("k", k)
	sm.set_shader_parameter("bino", bino)
	sm.set_shader_parameter("res", get_viewport().get_visible_rect().size)

func flash() -> void:
	flash_rect.color.a = 0.85
	var tw := create_tween()
	tw.tween_property(flash_rect, "color:a", 0.0, 0.35)

func show_cam_shot(tex: Texture2D, label: String) -> void:
	for c in shot_box.get_children():
		c.queue_free()
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(288, 162)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot_box.add_child(tr)
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 12)
	shot_box.add_child(l)
	shot_box.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(7.0)
	tw.tween_property(shot_box, "modulate:a", 0.0, 1.0)

func fade_out(cb: Callable) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 1.2)
	tw.tween_callback(cb)
	tw.tween_interval(0.8)
	tw.tween_property(fade, "color:a", 0.0, 1.5)

# ---------------- Fenster ----------------
func open_overlay(oname: String) -> void:
	G.overlay = oname
	panel.visible = oname in ["radio", "journal", "read"]
	map_root.visible = oname == "map"
	if oname == "journal":
		_render_journal()
	if oname == "map":
		if map_tex.texture == null:
			map_tex.texture = _make_map_texture()
		map_draw.queue_redraw()

func close_overlay() -> void:
	if G.overlay == "monitor" and G.camp and G.camp.cabin:
		G.camp.cabin.close_monitor()
	G.overlay = ""
	panel.visible = false
	map_root.visible = false
	closed_frame = Engine.get_process_frames()

func set_panel_text(bb: String) -> void:
	panel_text.clear()
	panel_text.append_text(bb)

func _unhandled_input(e: InputEvent) -> void:
	if not G.running or G.paused:
		return
	if e.is_action_pressed("journal"):
		if G.overlay == "journal":
			close_overlay()
		elif G.overlay == "":
			open_overlay("journal")
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("map"):
		if G.overlay == "map":
			close_overlay()
		elif G.overlay == "":
			open_overlay("map")
	elif e.is_action_pressed("use") and G.overlay in ["radio", "journal", "read", "map", "monitor"]:
		close_overlay()
		get_viewport().set_input_as_handled()

func _render_journal() -> void:
	panel_text.clear()
	var t := "[font_size=24][b]%s[/b][/font_size]\n\n" % G.L("Tagebuch", "Journal")
	if G.progress:
		t += G.progress.journal_text() + "\n"
	if G.story:
		var stt: String = G.story.journal_text()
		if stt != "":
			t += stt + "\n"
	t += "[b]%s[/b] (%d)\n" % [G.L("Beweise", "Evidence"), G.evidence]
	for e in G.evidence_log:
		t += "+%d  %s  [color=#888]%s[/color]\n" % [e["points"], e["text"], G.fmt_time(e["time"])]
	panel_text.append_text(t)
	var shots: Array = []
	if G.items:
		shots = G.items.cam_shots + G.items.photos
	if shots.size() > 0:
		panel_text.append_text("\n[b]%s[/b]\n" % G.L("Fotos & Wildkamera-Aufnahmen", "Photos & trail camera pictures"))
		for s in shots.slice(0, 12):
			panel_text.add_image(s["tex"], 240, 135)
			panel_text.append_text("  [color=#aaa]%s[/color]\n" % s["label"])
	panel_text.append_text("\n[b]%s[/b]\n" % G.L("Meldungen", "Messages"))
	for n in note_log.slice(0, 20):
		panel_text.append_text("[color=#999]%s[/color]  %s\n" % [G.fmt_time(n["time"]), n["text"]])
	panel_text.append_text("\n[color=#888]%s[/color]" % G.L("[Tab] oder [E] schließen", "[Tab] or [E] close"))

# ---------------- Karte ----------------
func _make_map_texture() -> ImageTexture:
	var n := 200
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for iz in n:
		for ix in n:
			var x := (ix + 0.5) / n * G.SIZE - G.HALF
			var z := (iz + 0.5) / n * G.SIZE - G.HALF
			var h := Terrain.height_at(x, z)
			var c := Color(0.62, 0.6, 0.46).lerp(Color(0.27, 0.34, 0.24), clampf(Terrain.forest_density(x, z), 0.0, 1.0))
			if h > 30.0:
				c = c.lerp(Color(0.5, 0.47, 0.42), clampf((h - 30.0) / 40.0, 0.0, 1.0))
			if Terrain.road_dist(x, z) < 2.5:
				c = Color(0.72, 0.66, 0.52)
			if h < G.WATER:
				c = Color(0.25, 0.36, 0.42)
			if fmod(absf(h), 10.0) < 0.6:
				c = c.darkened(0.15)
			img.set_pixel(ix, iz, c)
	return ImageTexture.create_from_image(img)

func _w2m(x: float, z: float) -> Vector2:
	return Vector2((x + G.HALF) / G.SIZE * MAP_PX, (z + G.HALF) / G.SIZE * MAP_PX)

func _draw_map() -> void:
	var d := map_draw
	var font := ThemeDB.fallback_font
	var ink := Color(0.15, 0.1, 0.05)
	d.draw_rect(Rect2(Vector2.ZERO, Vector2(MAP_PX, MAP_PX)), Color(0.1, 0.08, 0.05), false, 2.0)
	var cp := _w2m(G.CAMP.x, G.CAMP.y)
	d.draw_circle(cp, 6.0, Color(1.0, 0.6, 0.2))
	d.draw_string(font, cp + Vector2(9, 5), "Camp", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)
	var hp := _w2m(G.HUT.x, G.HUT.y)
	d.draw_rect(Rect2(hp - Vector2(4, 4), Vector2(8, 8)), Color(0.35, 0.22, 0.12))
	d.draw_string(font, hp + Vector2(8, 5), G.L("Försterhütte", "Forester's hut"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)
	for b in G.bearings:
		var a := _w2m(b["x"], b["z"])
		var e := _w2m(b["x"] + sin(b["ang"]) * 600.0, b["z"] + cos(b["ang"]) * 600.0)
		d.draw_line(a, e, Color(0.75, 0.1, 0.1, 0.8), 2.0)
	if G.clues:
		for m in G.clues.map_markers():
			var p := _w2m(m["x"], m["z"])
			if m["type"] == "lair":
				d.draw_circle(p, 8.0, Color(0.3, 0.0, 0.0))
				d.draw_string(font, p + Vector2(10, 5), G.L("Höhle", "Cave"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.3, 0, 0))
			else:
				d.draw_circle(p, 3.5, Color(0.15, 0.45, 0.15) if m["documented"] else Color(0.6, 0.15, 0.1))
	if G.story:
		var hn: Dictionary = G.story.next_hint()
		if not hn.is_empty():
			var p := _w2m(hn["x"], hn["z"])
			d.draw_arc(p, 14.0, 0.0, TAU, 24, Color(0.75, 0.15, 0.1, 0.7), 1.5)
			d.draw_string(font, p + Vector2(16, 5), G.L("Seite %d?", "Page %d?") % (hn["i"] + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.1, 0.05))
	if G.events:
		var tk: Dictionary = G.events.mark()
		if not tk.is_empty():
			var p := _w2m(tk["x"], tk["z"])
			d.draw_string(font, p + Vector2(-4, 7), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.85, 0.35, 0.0))
	var pcol := {"trailcam": Color(0.1, 0.3, 0.7), "trap": Color(0.3, 0.3, 0.3), "bait": Color(0.6, 0.1, 0.1), "lure": Color(0.1, 0.6, 0.2)}
	for o in G.placed:
		var p := _w2m(o["pos"].x, o["pos"].z)
		d.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), pcol[o["type"]])
	if G.progress and not G.progress.heli.is_empty():
		var lz: Vector3 = G.progress.heli["lz"]
		var p := _w2m(lz.x, lz.z)
		d.draw_arc(p, 8.0, 0.0, TAU, 20, Color(0.9, 0.1, 0.1), 2.0)
		d.draw_string(font, p + Vector2(10, 5), "LZ", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.6, 0.05, 0.05))
	var pp := _w2m(G.player.global_position.x, G.player.global_position.z)
	var y: float = G.player.yaw
	var f := Vector2(-sin(y), -cos(y))
	var s := Vector2(-f.y, f.x)
	var tri := PackedVector2Array([pp + f * 11.0, pp - f * 6.0 + s * 6.0, pp - f * 6.0 - s * 6.0])
	d.draw_colored_polygon(tri, Color(0.95, 0.95, 0.95))
	if is_instance_valid(G.dev):
		G.dev.draw_map(d, _w2m)
	tri.append(tri[0])
	d.draw_polyline(tri, Color(0, 0, 0), 1.5)
	d.draw_string(font, Vector2(8, MAP_PX - 10), G.L("[M] schließen · Norden oben", "[M] close · north up"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)

func _update_m2() -> void:
	if G.items:
		for i in 9:
			var id: String = G.items.SLOTS[i][0]
			var l: Label = item_labels[i]
			var cnt: String = G.items.count_label(id)
			l.text = "%d %s%s" % [i + 1, G.items.slot_name(i), (" " + cnt) if cnt != "" else ""]
			var on: bool = i == G.items.sel
			l.label_settings.font_color = Color(1.0, 0.86, 0.5) if on else Color(0.8, 0.78, 0.72, 0.75)
			l.label_settings.font_size = 15 if on else 13
	if G.overlay == "map":
		map_draw.queue_redraw()

## Kein HUD-Element darf Mausereignisse schlucken (bei gefangener Maus sitzt der Zeiger in der Bildmitte)
func _ignore_mouse(n: Node) -> void:
	if n is Control:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)
	if n == self and panel:
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
