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
	if G.progress and G.progress.has_method("objective_text"):
		obj_label.text = G.progress.objective_text()
