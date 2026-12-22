extends CanvasLayer
## HUD: Uhr, Beweise, Leben/Ausdauer/Lampe, Meldungen, Fadenkreuz, Interaktions-Hinweis, Treffer-Rückmeldung, Untertitel.

var root: Control
var clock: Label
var ev_label: Label
var notes_box: VBoxContainer
var prompt: Label
var bars := {}
var hurt_a := 0.0 # Treffer-Blitz (roter Rand im Bildfilter)
var bars_card: PanelContainer # Balken nur mit „Klassische Anzeige“ (Einstellungen)
var clock_card: PanelContainer
var compass_card: PanelContainer
var _peek := {} # Anzeige -> Restsekunden: Uhr, Aufgabe, Leiste tauchen nur kurz auf, wenn sich etwas ändert
var _seen := {} # letzter Stand je Anzeige (Tag, Beweise, Wetter, Aufgabe, Leiste)
var fade: ColorRect
var cap_box: VBoxContainer
var obj_label: Label
var compass: Label
var note_log: Array = []
var say_log: Array = [] # gesprochene Zeilen und Gedanken fürs Tagebuch (neueste vorn): {text, who, time}
var _cap_last := {}
var obj_card: PanelContainer
var obj_head: Label
var prompt_box: PanelContainer
var prompt_key: PanelContainer
var prompt_key_label: Label
var bat_label: Label # „LAMPE [F]“: Taste folgt Belegung/Gerät
const UI := preload("res://scripts/ui_style.gd")
const BAR_W := 170.0

func _ready() -> void:
	layer = 5
	call_deferred("_ignore_mouse", self)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# Uhr + Beweise: Karte oben links
	var tl := _card(UI.CARD)
	clock_card = tl
	_at(tl, 0.0, 0.0, 18, 16, 0, 0)
	var tlv := VBoxContainer.new()
	tlv.add_theme_constant_override("separation", 0)
	tl.add_child(tlv)
	clock = _label(Vector2.ZERO, 21, tlv)
	ev_label = _label(Vector2.ZERO, 15, tlv)
	ev_label.label_settings.font_color = UI.ACCENT
	# Kompass: Pille oben Mitte
	var cpill := _card(UI.CARD, 20)
	compass_card = cpill
	_at(cpill, 0.5, 0.0, -90, 14, 180, 0)
	compass = _label(Vector2.ZERO, 17, cpill)
	compass.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Aufgabe: Karte oben rechts mit gelbem Kopf
	obj_card = _card(UI.CARD)
	_at(obj_card, 1.0, 0.0, -398, 16, 380, 0)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 2)
	obj_card.add_child(ov)
	obj_head = _label(Vector2.ZERO, 14, ov)
	obj_head.label_settings.font_color = UI.ACCENT
	obj_label = _label(Vector2.ZERO, 15, ov)
	obj_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	obj_label.custom_minimum_size = Vector2(350, 0)
	notes_box = VBoxContainer.new()
	_at(notes_box, 0.0, 1.0, 18, -356, 620, 200)
	notes_box.grow_vertical = Control.GROW_DIRECTION_BEGIN # viele Meldungen wachsen nach oben, nie über die Balken
	notes_box.alignment = BoxContainer.ALIGNMENT_END
	notes_box.add_theme_constant_override("separation", 6)
	notes_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(notes_box)
	cap_box = VBoxContainer.new()
	_at(cap_box, 0.5, 1.0, -300, -360, 600, 90)
	cap_box.alignment = BoxContainer.ALIGNMENT_END
	cap_box.add_theme_constant_override("separation", 4)
	root.add_child(cap_box)
	# Leben/Ausdauer/Lampe: dicke runde Balken auf einer Karte unten links
	var bc := _card(UI.CARD)
	bars_card = bc
	_at(bc, 0.0, 1.0, 18, -146, 0, 0)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 3)
	bc.add_child(bv)
	for k in [["hp", G.L("LEBEN", "HEALTH"), UI.RED], ["st", G.L("AUSDAUER", "STAMINA"), Color(0.35, 0.8, 0.4)], ["bat", G.L("LAMPE [F]", "LAMP [F]"), UI.ACCENT]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		bv.add_child(row)
		var l := _label(Vector2.ZERO, 12, row)
		l.custom_minimum_size = Vector2(88, 0)
		l.text = k[1]
		if k[0] == "bat":
			bat_label = l
		var bg := Panel.new()
		bg.custom_minimum_size = Vector2(BAR_W + 6, 16)
		bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bg.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.03, 0.05, 0.85), UI.INK, 8, 2, 0, 0.0))
		row.add_child(bg)
		var fg := Panel.new()
		var fs := UI.box(k[2], k[2].lightened(0.35), 5, 0, 0, 0.0)
		fs.border_width_top = 2 # heller Glanzstreifen oben
		fg.add_theme_stylebox_override("panel", fs)
		fg.position = Vector2(3, 3)
		fg.size = Vector2(BAR_W, 10)
		bg.add_child(fg)
		bars[k[0]] = fg
	# Interaktion: Pille mit Tastenkappe
	var pc := CenterContainer.new() # hält die Pille mittig, egal wie lang der Text ist
	_at(pc, 0.5, 0.5, -400, 54, 800, 40)
	root.add_child(pc)
	prompt_box = _card(UI.CARD, 18)
	root.remove_child(prompt_box)
	pc.add_child(prompt_box)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 10)
	ph.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_box.add_child(ph)
	prompt_key = PanelContainer.new()
	var ks := UI.box(UI.SEL, UI.INK, 7, 2, 3, 2.0)
	ks.content_margin_left = 8
	ks.content_margin_right = 8
	prompt_key.add_theme_stylebox_override("panel", ks)
	ph.add_child(prompt_key)
	var kl := _label(Vector2.ZERO, 15, prompt_key)
	prompt_key_label = kl
	kl.text = "E"
	kl.label_settings = UI.label_settings(15, UI.SEL_TEXT, 0, 0.8)
	kl.label_settings.shadow_color = Color(0, 0, 0, 0)
	prompt = _label(Vector2.ZERO, 17, ph)
	prompt_box.visible = false
	# Fadenkreuz: runder Punkt mit dunklem Rand
	var dot := Panel.new()
	dot.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.85), Color(0, 0, 0, 0.6), 4, 1, 0, 0.0))
	_at(dot, 0.5, 0.5, -3, -3, 6, 6)
	root.add_child(dot)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	G.note_posted.connect(note)
	_build_m2()
	_build_speech()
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

func _label(pos: Vector2, size: int, parent: Node = null) -> Label:
	var l := Label.new()
	l.label_settings = UI.label_settings(size)
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else root).add_child(l)
	return l

## Halbtransparente Karte (wächst mit dem Inhalt)
func _card(bg: Color, radius := 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(bg, UI.EDGE, radius, 3, 3, 8.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	return p

func note(text: String, secs := 5.0, important := false) -> void:
	note_log.push_front({"text": text, "time": G.time})
	if note_log.size() > 40:
		note_log.pop_back()
	# Meldung als Karte; wichtige mit orangem Rand
	var l := PanelContainer.new()
	var sb := UI.box(UI.CARD, UI.ORANGE if important else UI.EDGE, 12, 3, 3, 8.0)
	if important:
		sb.border_width_left = 8
	l.add_theme_stylebox_override("panel", sb)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tx := Label.new()
	tx.label_settings = UI.label_settings(16, UI.WARN if important else UI.PAPER, 4)
	tx.text = text
	tx.autowrap_mode = TextServer.AUTOWRAP_WORD
	tx.custom_minimum_size = Vector2(minf(560.0, 14.0 + text.length() * 8.6), 0)
	tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(tx)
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
const CAP := {"growl": ["Knurren", "Growling"], "howl": ["Heulen", "Howling"], "wolves": ["Wolfsgeheul", "Wolves howling"], "wolf_howl": ["Wolfsgeheul", "Wolf howling"], "wolf_growl": ["Knurren", "Growling"], "hooves": ["Hufgetrappel", "Hooves"], "tire": ["Zischen am Pickup", "Hissing by the pickup"], "knock": ["Klopfen", "Knocking"], "snap": ["Äste knacken", "Branches snapping"],
	"breath": ["Schweres Atmen", "Heavy breathing"], "thump": ["Schwere Schritte", "Heavy footsteps"], "roar": ["Brüllen", "Roaring"], "death": ["Ein langer Todesschrei", "A long death cry"], "crash": ["Krachen", "Crashing"], "swipe": ["Etwas fliegt auf dich zu!", "Something is flying at you!"],
	"scream": ["Ein Schrei", "A scream"], "wood_bang": ["Schläge gegen Holz", "Pounding on wood"], "ghost": ["Rauschen und eine Stimme im Funk", "Static and a voice on the radio"],
	"mimic_": ["Eine Stimme ruft", "A voice calling"], "step_": ["Schritte", "Footsteps"], "thunder": ["Donner", "Thunder"], "tins": ["Dosen scheppern", "Cans rattling"]}
func caption(sname: String, pos: Vector3, flat := false) -> void:
	for pre in ["mimic_", "step_"]: # Varianten (mimic_hallo, step_leaves …) teilen einen Text
		if sname.begins_with(pre):
			sname = pre
	if not CAP.has(sname) or not G.player:
		return
	var p := G.player.global_position
	var d := Vector2(pos.x - p.x, pos.z - p.z)
	if d.length() < 3.0 and not flat:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_cap_last.get(sname, -99.0)) < 3.0:
		return
	_cap_last[sname] = now
	var ang := rad_to_deg(G.angle_diff(G.player.yaw, atan2(-d.x, -d.y)))
	var dir := "" if flat else G.L("vorne", "front") if absf(ang) < 30.0 else (G.L("hinten", "behind") if absf(ang) > 150.0 else (G.L("links", "left") if ang > 0.0 else G.L("rechts", "right")))
	var dist := "" if flat else G.L("nah", "near") if d.length() < 25.0 else ("" if d.length() < 90.0 else G.L("fern", "far"))
	var l := PanelContainer.new()
	l.add_theme_stylebox_override("panel", UI.box(Color(UI.CARD.r, UI.CARD.g, UI.CARD.b, UI.CARD.a * 0.85), Color(0, 0, 0, 0.0), 14, 0, 0, 6.0))
	l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tx := Label.new()
	tx.label_settings = UI.label_settings(17, UI.ACCENT if sname in ["roar", "swipe", "breath", "mimic_", "ghost", "tins"] else UI.PAPER, 4)
	tx.text = G.Lp(CAP[sname]) + ((" · " + dir) if dir != "" else "") + ((" · " + dist) if dist != "" else "")
	tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(tx)
	cap_box.add_child(l)
	var tw := create_tween()
	tw.tween_interval(3.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)

## Bilder pro Sekunde (Einstellung „show_fps“), klein oben in der Mitte unter dem Kompass
var _fps_label: Label
func _update_fps() -> void:
	var on: bool = G.settings.get("show_fps", false)
	if _fps_label == null:
		if not on:
			return
		_fps_label = Label.new()
		_fps_label.label_settings = UI.label_settings(16, UI.PAPER, 2)
		_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fps_label.text = "000 FPS"
		root.add_child(_fps_label)
		_fps_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_fps_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
		_fps_label.position.y = 56
	_fps_label.visible = on
	if on and Engine.get_process_frames() % 15 == 0:
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()

func set_prompt(t: String) -> void:
	# „[E] …“ (aus items) → gelbe Tastenkappe mit der aktuellen Belegung + Text. Nicht noch einmal durch keys_in:
	# der Rest kommt schon übersetzt aus G.L (doppelt ersetzen tauscht nach einem Tastentausch zurück)
	if t.begins_with("[E] "):
		t = "[" + G.key_name("use") + "] " + t.substr(4)
	var close := t.find("] ")
	var key := t.begins_with("[") and close > 1 and close < 24
	prompt_key.visible = key
	if key:
		prompt_key_label.text = t.substr(1, close - 1)
	prompt.text = t.substr(close + 2) if key else t
	prompt_box.visible = t != ""

func _process(dt: float) -> void:
	if not G.player:
		return
	_process_speech(dt)
	if bat_label and Engine.get_process_frames() % 30 == 0:
		bat_label.text = G.L("LAMPE [F]", "LAMP [F]")
	_update_fps()
	var p = G.player
	var wx := ""
	if G.weather and G.weather.has_method("label") and G.weather.label() != "":
		wx = "  ·  " + G.weather.label().to_upper()
	clock.text = "%s %d  ·  %s%s" % [G.L("TAG", "DAY"), G.day, G.fmt_time(G.time), wx]
	ev_label.text = "%s: %d" % [G.L("Beweise", "Evidence"), G.evidence]
	for k in [["hp", p.hp], ["st", p.stamina], ["bat", p.battery]]:
		var w: float = BAR_W * clampf(float(k[1]) / 100.0, 0.0, 1.0)
		bars[k[0]].size.x = maxf(w, 10.0) # runde Ecken brauchen etwas Breite
		bars[k[0]].visible = w > 1.0
	compass.text = "%s  %d°" % [G.compass_name(rad_to_deg(-p.yaw)), int(fposmod(rad_to_deg(-p.yaw), 360.0))]
	_update_body(dt, p)
	_update_m2()
	var has_obj := false
	if G.progress and G.progress.has_method("objective_text"):
		var ot: String = G.progress.objective_text()
		var head := ""
		if ot.begins_with(G.L("AUFGABE", "TASK") + "\n"):
			head = ot.get_slice("\n", 0)
			ot = ot.substr(head.length() + 1)
		obj_head.text = head
		obj_head.visible = head != ""
		if obj_label.text != ot:
			obj_label.text = ot
			obj_card.reset_size() # schrumpft wieder, wenn der Text kürzer wird
		has_obj = ot != "" or head != ""
		_changed("obj", ot, 9.0)
	# Wenig Text: Uhr, Kompass, Aufgabe und Leiste erscheinen nur kurz, wenn sich etwas ändert, und auf der Karte
	_changed("clock", "%d|%d|%s" % [G.day, G.evidence, wx], 5.0)
	var classic: bool = G.settings.get("hud_classic", false)
	var on_map := G.overlay == "map"
	var reading: bool = G.overlay in ["journal", "read", "radio"] # das Fenster läge halb über den Karten
	var bino: bool = G.items != null and G.items.slot_id() == "binoculars" and p.fov_target > 0.0
	for k in _peek:
		_peek[k] = maxf(0.0, float(_peek[k]) - dt)
	_show(clock_card, not reading and (classic or on_map or _peek.get("clock", 0.0) > 0.0), dt)
	_show(compass_card, classic or on_map or bino, dt)
	_show(obj_card, has_obj and not reading and (classic or on_map or _peek.get("obj", 0.0) > 0.0), dt)
	_show(bars_card, classic, dt)
	if G.items:
		_show(hotbar, G.items.has_gear and (classic or on_map or _peek.get("bar", 0.0) > 0.0), dt)

## Anzeige `what` kurz einblenden (Sekunden)
func peek(what: String, secs := 3.0) -> void:
	_peek[what] = maxf(float(_peek.get(what, 0.0)), secs)

## Wert `what` beobachten: ändert er sich, taucht die Anzeige `secs` lang auf (nicht beim allerersten Wert, außer bei der Aufgabe)
func _changed(what: String, v: String, secs: float) -> void:
	if _seen.get(what) == v:
		return
	if _seen.has(what) or what == "obj":
		peek(what, secs)
	_seen[what] = v

## weich ein-/ausblenden
func _show(c: CanvasItem, on: bool, dt: float) -> void:
	c.modulate.a = move_toward(c.modulate.a, 1.0 if on else 0.0, dt * (5.0 if on else 2.0))
	c.visible = c.modulate.a > 0.01

## Körperzustand ohne Balken, über den Bildfilter: Treffer und wenig Leben = roter Rand (pulsiert mit dem Herzschlag),
## blasse Farben; außer Atem = Schwärze von außen (pulsiert mit dem Atem), dazu Herzschlag und Schnaufen (audio.gd)
var _hide_k := 0.0
func _update_body(dt: float, p) -> void:
	hurt_a = maxf(0.0, hurt_a - dt * 0.6)
	var alive: bool = p.hp > 0.0 and not G.over
	var low := clampf((45.0 - p.hp) / 45.0, 0.0, 1.0) if alive else 0.0
	Sfx.heart_hp = clampf((40.0 - p.hp) / 40.0, 0.0, 1.0) * 0.9 if alive else 0.0
	var beat := exp(-maxf(0.0, G.clock - Sfx.beat_at) * 6.0)
	var tired: float = float(p.exhaust) * (0.88 + 0.12 * sin(G.clock * 6.5)) if alive else 0.0
	# geduckt im Dunkeln/in Deckung: der Rand wird etwas dunkler – so merkt man, dass man schwer zu sehen ist
	_hide_k = move_toward(_hide_k, 1.0 if G.senses and G.senses.hidden and alive else 0.0, dt * 1.2)
	tired = maxf(tired, _hide_k * 0.3)
	if G.senses and G.senses.holding:
		tired = maxf(tired, (1.0 - float(G.senses.air)) * 0.75)
	if G.main and G.main._paint_mat:
		var m: ShaderMaterial = G.main._paint_mat
		m.set_shader_parameter("hurt", maxf(hurt_a, low * (0.45 + 0.45 * beat)))
		m.set_shader_parameter("pale", clampf((55.0 - p.hp) / 55.0, 0.0, 1.0) * 0.6 if alive else 0.0)
		m.set_shader_parameter("tired", tired)

# ======================= M2: Ausrüstung, Fenster, Karte =======================
var item_labels: Array = []
var item_tiles: Array = []
var hotbar: HBoxContainer
var _tile_on: StyleBoxFlat
var _tile_off: StyleBoxFlat
var scope_rect: ColorRect
var flash_rect: ColorRect
var shot_box: VBoxContainer
var panel: PanelContainer
var panel_text: RichTextLabel
var map_root: Control
var map_tex: TextureRect
var map_draw: Control
var closed_frame := -1
const MAP_PX := 600.0

func _build_m2() -> void:
	# Ausrüstungsleiste unten Mitte
	# Kacheln mit Nummer-Plakette; die gewählte ist gelb und etwas höher
	var bar := HBoxContainer.new()
	hotbar = bar
	_at(bar, 0.5, 1.0, -560, -58, 1120, 46)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	root.add_child(bar)
	_tile_off = UI.box(UI.CARD, UI.EDGE, 10, 3, 3, 4.0)
	_tile_on = UI.box(UI.SEL, UI.INK, 10, 3, 5, 4.0)
	_tile_on.expand_margin_top = 6
	for i in 10:
		var tile := PanelContainer.new()
		tile.add_theme_stylebox_override("panel", _tile_off)
		tile.size_flags_vertical = Control.SIZE_SHRINK_END
		bar.add_child(tile)
		var l := Label.new()
		l.label_settings = UI.label_settings(13, UI.PAPER, 4)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(l)
		item_labels.append(l)
		item_tiles.append(tile)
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
	var sb := UI.box(UI.JOURNAL, UI.INK, 20, 4, 6, 22.0)
	sb.set_content_margin_all(26)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 6)
	panel.add_theme_stylebox_override("panel", sb)
	panel_text = RichTextLabel.new()
	panel_text.bbcode_enabled = true
	panel_text.add_theme_font_override("normal_font", UI.font(0.25))
	panel_text.add_theme_font_override("bold_font", UI.font(0.9))
	panel_text.add_theme_font_size_override("normal_font_size", UI.fs(16))
	panel_text.add_theme_font_size_override("bold_font_size", UI.fs(16))
	panel_text.add_theme_color_override("default_color", UI.JTEXT)
	panel.add_child(panel_text)
	panel.visible = false
	root.add_child(panel)
	# Karte
	map_root = Control.new()
	_at(map_root, 0.5, 0.5, -MAP_PX * 0.5 - 110.0, -MAP_PX * 0.5, MAP_PX, MAP_PX)
	map_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_tex = TextureRect.new()
	map_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_tex.stretch_mode = TextureRect.STRETCH_SCALE
	map_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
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
	l.add_theme_font_size_override("font_size", UI.fs(12))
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
	panel_text.append_text((bb).replace("[font_size=24]", "[font_size=%d]" % UI.fs(24)))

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
	if G.habits:
		var ht: String = G.habits.journal_text()
		if ht != "":
			t += ht + "\n"
	if G.places and G.places.journal_text() != "":
		t += G.places.journal_text() + "\n"
	t += "[b]%s[/b] (%d)\n" % [G.L("Beweise", "Evidence"), G.evidence]
	for e in G.evidence_log:
		t += "+%d  %s  [color=#888]%s[/color]\n" % [e["points"], e["text"], G.fmt_time(e["time"])]
	panel_text.append_text((t).replace("[font_size=24]", "[font_size=%d]" % UI.fs(24)))
	var shots: Array = []
	if G.items:
		shots = G.items.cam_shots + G.items.photos
	if shots.size() > 0:
		panel_text.append_text(("\n[b]%s[/b]\n" % G.L("Fotos & Wildkamera-Aufnahmen", "Photos & trail camera pictures")))
		for s in shots.slice(0, 12):
			panel_text.add_image(s["tex"], 240, 135)
			panel_text.append_text(("  [color=#aaa]%s[/color]\n" % s["label"]))
	if say_log.size() > 0:
		panel_text.append_text(("\n[b]%s[/b]\n" % G.L("Gespräche und Gedanken", "Conversations and thoughts")))
		for s in say_log.slice(0, 30):
			var w: String = s["who"]
			var head := "George" if w in ["george", "fake"] else (G.L("Ich", "Me") if w == "me" else "")
			var line: String = ("[b]%s:[/b] %s" % [head, s["text"]]) if head != "" else "[i]%s[/i]" % s["text"]
			panel_text.append_text(("[color=#999]%s[/color]  %s\n" % [G.fmt_time(s["time"]), line]))
	panel_text.append_text(("\n[b]%s[/b]\n" % G.L("Meldungen", "Messages")))
	for n in note_log.slice(0, 20):
		panel_text.append_text(("[color=#999]%s[/color]  %s\n" % [G.fmt_time(n["time"]), n["text"]]))
	panel_text.append_text(("\n[color=#888]%s[/color]" % G.L("[Tab] oder [E] schließen", "[Tab] or [E] close")))

# ---------------- Karte ----------------
## Wanderkarte: Papier, Höhenlinien (alle 4 m, jede fünfte kräftig), Wald als kleine Zeichen, See mit Uferlinien,
## Schotterstraße, Planquadrate A–F / 1–6. Ein Kartenpixel = 2 Bildpunkte, ohne Glättung.
func _make_map_texture() -> ImageTexture:
	var n := int(MAP_PX / 2.0)
	var paper := Color(0.83, 0.79, 0.66)
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var hs := PackedFloat32Array()
	hs.resize((n + 1) * (n + 1))
	for iz in n + 1:
		for ix in n + 1:
			hs[iz * (n + 1) + ix] = Terrain.height_at(float(ix) / n * G.SIZE - G.HALF, float(iz) / n * G.SIZE - G.HALF)
	var wood := Color(0.62, 0.68, 0.5)
	for iz in n:
		for ix in n:
			var x := (ix + 0.5) / n * G.SIZE - G.HALF
			var z := (iz + 0.5) / n * G.SIZE - G.HALF
			var h := hs[iz * (n + 1) + ix]
			var hr := hs[iz * (n + 1) + ix + 1]
			var hd := hs[(iz + 1) * (n + 1) + ix]
			var c := paper
			if Terrain.forest_density(x, z) > 0.45:
				c = wood
			c = c.lightened(clampf((hd - h + h - hr) * 0.05, -0.1, 0.1)) if hd > h else c.darkened(clampf((h - hd) * 0.05, 0.0, 0.12)) # Schummerung, Licht von Norden
			if h < G.WATER:
				var depth := Terrain.water_depth(x, z)
				c = Color(0.42, 0.56, 0.62) if fmod(depth, 1.4) > 0.35 else Color(0.33, 0.46, 0.53)
				if hr >= G.WATER or hd >= G.WATER:
					c = Color(0.16, 0.26, 0.32)
			else:
				var k := floorf(h / 4.0)
				if floorf(hr / 4.0) != k or floorf(hd / 4.0) != k:
					var top := maxf(k, maxf(floorf(hr / 4.0), floorf(hd / 4.0)))
					c = c.lerp(Color(0.5, 0.33, 0.18), 0.75 if int(top) % 5 == 0 else 0.35)
				if hr < G.WATER or hd < G.WATER:
					c = Color(0.16, 0.26, 0.32)
			var rd := Terrain.road_dist(x, z)
			if rd < 3.2:
				c = Color(0.95, 0.9, 0.76) if rd < 1.7 else Color(0.3, 0.22, 0.14)
			img.set_pixel(ix, iz, c)
	# Waldzeichen: Fichte (Dreieck) bzw. Laubbaum (Punkt) im versetzten Raster
	var ink := Color(0.3, 0.4, 0.26)
	for iy in range(4, n - 4, 9):
		for ix0 in range(5 + (4 if (iy / 9) % 2 else 0), n - 4, 9):
			var x := float(ix0) / n * G.SIZE - G.HALF
			var z := float(iy) / n * G.SIZE - G.HALF
			if Terrain.forest_density(x, z) < 0.5 or Terrain.road_dist(x, z) < 9.0 or Terrain.height_at(x, z) < G.WATER + 0.5:
				continue
			for p in [[0, -2], [0, -1], [-1, 0], [0, 0], [1, 0], [-2, 1], [-1, 1], [0, 1], [1, 1], [2, 1], [0, 2]]:
				img.set_pixel(ix0 + p[0], iy + p[1], ink)
	# Planquadrate und Falten
	for i in range(1, 6):
		var g := int(n * i / 6.0)
		for k in n:
			if k % 4 < 2:
				img.set_pixel(g, k, img.get_pixel(g, k).lerp(Color(0.25, 0.3, 0.4), 0.3))
				img.set_pixel(k, g, img.get_pixel(k, g).lerp(Color(0.25, 0.3, 0.4), 0.3))
	for g in [int(n / 3.0), int(n * 2 / 3.0)]: # Falten: heller Grat, dunkler Schatten daneben
		for k in n:
			img.set_pixel(g + 1, k, img.get_pixel(g + 1, k).lightened(0.18))
			img.set_pixel(g + 2, k, img.get_pixel(g + 2, k).darkened(0.12))
			img.set_pixel(k, g + 1, img.get_pixel(k, g + 1).lightened(0.12))
			img.set_pixel(k, g + 2, img.get_pixel(k, g + 2).darkened(0.1))
	for k in n:
		for e in 2:
			for p in [Vector2i(e, k), Vector2i(n - 1 - e, k), Vector2i(k, e), Vector2i(k, n - 1 - e)]:
				img.set_pixelv(p, Color(0.2, 0.15, 0.1))
	return ImageTexture.create_from_image(img)

## Schrift auf der Karte: dunkle Tinte mit Papierrand, damit Linien darunter nicht stören; am rechten Rand nach links
func _mtext(p: Vector2, t: String, col: Color, size := 16) -> void:
	var font := UI.font(0.7 if size <= 16 else 1.0)
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if p.x + w > MAP_PX - 6.0:
		p.x -= w + 24.0
	p = p.round()
	map_draw.draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0.88, 0.84, 0.72))
	map_draw.draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _w2m(x: float, z: float) -> Vector2:
	return Vector2((x + G.HALF) / G.SIZE * MAP_PX, (z + G.HALF) / G.SIZE * MAP_PX)

func _draw_map() -> void:
	var d := map_draw
	var ink := Color(0.15, 0.1, 0.05)
	for q in 6: # Planquadrate am Rand
		_mtext(Vector2((q + 0.5) * MAP_PX / 6.0 - 4.0, 18), "ABCDEF"[q], Color(0.3, 0.34, 0.42))
		_mtext(Vector2(8, (q + 0.5) * MAP_PX / 6.0 + 5.0), str(q + 1), Color(0.3, 0.34, 0.42))
	var cp := _w2m(G.CAMP.x, G.CAMP.y)
	d.draw_colored_polygon(PackedVector2Array([cp + Vector2(0, -9), cp + Vector2(9, 7), cp + Vector2(-9, 7)]), Color(0.75, 0.3, 0.08)) # Zelt
	_mtext(cp + Vector2(13, 6), "Camp", ink)
	var hp := _w2m(G.HUT.x, G.HUT.y)
	d.draw_rect(Rect2(hp - Vector2(4, 4), Vector2(8, 8)), Color(0.35, 0.22, 0.12))
	_mtext(hp + Vector2(8, 5), G.L("Edwins Hütte", "Edwin's hut"), ink)
	for b in G.bearings:
		var a := _w2m(b["x"], b["z"])
		var e := _w2m(b["x"] + sin(b["ang"]) * 600.0, b["z"] + cos(b["ang"]) * 600.0)
		d.draw_line(a, e, Color(0.75, 0.1, 0.1, 0.8), 2.0)
	if G.clues:
		for m in G.clues.map_markers():
			var p := _w2m(m["x"], m["z"])
			if m["type"] == "lair":
				d.draw_circle(p, 8.0, Color(0.3, 0.0, 0.0))
				_mtext(p + Vector2(10, 5), G.L("Höhle", "Cave"), Color(0.3, 0, 0))
			else:
				d.draw_circle(p, 3.5, Color(0.15, 0.45, 0.15) if m["documented"] else Color(0.6, 0.15, 0.1))
	if G.story:
		var hn: Dictionary = G.story.next_hint()
		if not hn.is_empty():
			var p := _w2m(hn["x"], hn["z"])
			d.draw_arc(p, 14.0, 0.0, TAU, 24, Color(0.75, 0.15, 0.1, 0.7), 1.5)
			_mtext(p + Vector2(16, 5), G.L("Seite %d?", "Page %d?") % (hn["i"] + 1), Color(0.55, 0.1, 0.05))
	if G.flow:
		for m in G.flow.map_marks():
			var p := _w2m(m["x"], m["z"])
			d.draw_arc(p, 11.0, 0.0, TAU, 24, Color(0.85, 0.35, 0.0), 2.5)
			_mtext(p + Vector2(14, 6), m["text"], Color(0.7, 0.25, 0.0))
	if G.places:
		for m in G.places.map_marks():
			var p := _w2m(m["x"], m["z"])
			d.draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), ink, m["done"], -1.0 if m["done"] else 2.0)
			_mtext(p + Vector2(8, 5), m["text"], ink)
	if G.events:
		var tk: Dictionary = G.events.mark()
		if not tk.is_empty():
			var p := _w2m(tk["x"], tk["z"])
			_mtext(p + Vector2(-4, 7), "!", Color(0.85, 0.35, 0.0), 32)
	var pcol := {"trailcam": Color(0.1, 0.3, 0.7), "trap": Color(0.3, 0.3, 0.3), "bait": Color(0.6, 0.1, 0.1), "lure": Color(0.1, 0.6, 0.2), "tins": Color(0.45, 0.4, 0.3)}
	for o in G.placed:
		var p := _w2m(o["pos"].x, o["pos"].z)
		d.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), pcol[o["type"]])
	if G.progress and not G.progress.heli.is_empty():
		var lz: Vector3 = G.progress.heli["lz"]
		var p := _w2m(lz.x, lz.z)
		d.draw_arc(p, 8.0, 0.0, TAU, 20, Color(0.9, 0.1, 0.1), 2.0)
		_mtext(p + Vector2(10, 5), "LZ", Color(0.6, 0.05, 0.05))
	var pp := _w2m(G.player.global_position.x, G.player.global_position.z)
	var y: float = G.player.yaw
	var f := Vector2(-sin(y), -cos(y))
	var s := Vector2(-f.y, f.x)
	var tri := PackedVector2Array([pp + f * 11.0, pp - f * 6.0 + s * 6.0, pp - f * 6.0 - s * 6.0])
	d.draw_colored_polygon(tri, Color(0.85, 0.12, 0.08))
	if is_instance_valid(G.dev):
		G.dev.draw_map(d, _w2m)
	tri.append(tri[0])
	d.draw_polyline(tri, Color(1, 0.97, 0.9), 2.0)
	# Windpfeil: zeigt, wohin er weht (und damit den eigenen Geruch trägt)
	if G.senses:
		var wd: Vector2 = G.senses.dir()
		var wc := Vector2(MAP_PX - 40, 52)
		var wl := 12.0 + 12.0 * float(G.senses.strength)
		var wt := wc + wd * wl
		var ws := Vector2(-wd.y, wd.x)
		d.draw_line(wc - wd * wl, wt, ink, 3.0)
		d.draw_colored_polygon(PackedVector2Array([wt + wd * 8.0, wt - wd * 3.0 + ws * 6.0, wt - wd * 3.0 - ws * 6.0]), ink)
		_mtext(wc + Vector2(-18, 48), "Wind", ink)
	_mtext(Vector2(8, MAP_PX - 10), G.L("[M] schließen · Norden oben", "[M] close · north up"), ink)

func _update_m2() -> void:
	if G.items:
		var all := "%d%s" % [G.items.sel, G.items.has_gear]
		for i in 10:
			var id: String = G.items.SLOTS[i][0]
			var l: Label = item_labels[i]
			var cnt: String = G.items.count_label(id)
			l.text = "%d %s%s" % [(i + 1) % 10, G.items.slot_name(i), (" " + cnt) if cnt != "" else ""]
			all += "|" + cnt
			var on: bool = i == G.items.sel
			l.label_settings.font_color = UI.SEL_TEXT if on else UI.PAPER
			l.label_settings.shadow_color = Color(0, 0, 0, 0) if on else UI.INK
			l.label_settings.outline_size = 0 if on else 2
			l.label_settings.font_size = UI.fs(14 if on else 13)
			item_tiles[i].add_theme_stylebox_override("panel", _tile_on if on else _tile_off)
			item_tiles[i].modulate.a = 1.0 if on else 0.85
		_changed("bar", all, 3.0) # Auswahl oder Vorrat geändert (Schuss, Nachladen, Aufheben): Leiste kurz zeigen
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

# ======================= Gedanken und Funksprüche (Story) =======================
## Eine Zeile nach der anderen unten in der Mitte: Gedanken des Jägers (helle Sprechblase, schräg),
## George über Funk (türkise Karte mit Kopfzeile) oder eigene Sätze („DU“). Liegt über dem Schwarzbild,
## damit auch Zwischensequenzen und die Nacht im Pickup erzählt werden können.
var _say_q: Array = [] # {text, who, secs}
var _say_t := 0.0
var _say_box: PanelContainer
var _say_head: Label
var _say_text: Label
var _say_cur := {}
var _stamp: Label

func _build_speech() -> void:
	var cc := VBoxContainer.new() # wächst nach oben, Unterkante knapp über der Ausrüstungsleiste
	_at(cc, 0.5, 1.0, -420, -260, 840, 192)
	cc.alignment = BoxContainer.ALIGNMENT_END
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	_say_box = PanelContainer.new()
	_say_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_say_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(_say_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_say_box.add_child(v)
	_say_head = Label.new()
	_say_head.label_settings = UI.label_settings(13, UI.ACCENT, 4, 0.8)
	_say_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_say_head)
	_say_text = Label.new()
	_say_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	_say_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_say_text)
	_say_box.visible = false
	_stamp = Label.new()
	_stamp.label_settings = UI.label_settings(34, UI.PAPER, 2, 0.8)
	_stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_at(_stamp, 0.5, 0.5, -400, -120, 800, 60)
	_stamp.modulate.a = 0.0
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stamp)

## who: "" = Gedanke, "george" = Funk, "me" = eigener Satz, "fake" = Funk (sieht aus wie George)
func say(text: String, who := "", secs := 0.0) -> void:
	say_log.push_front({"text": text, "who": who, "time": G.time})
	if say_log.size() > 80:
		say_log.pop_back()
	_say_q.append({"text": text, "who": who, "secs": secs if secs > 0.0 else clampf(2.0 + text.length() * 0.055, 2.6, 9.0)})

func say_busy() -> bool:
	return not _say_q.is_empty() or not _say_cur.is_empty()

func say_clear() -> void:
	_say_q.clear()
	_say_cur = {}
	_say_box.visible = false

## Großer Text in der Bildmitte (Uhrzeit, Tag)
func stamp(text: String, secs := 3.0) -> void:
	_stamp.text = text
	var tw := create_tween()
	tw.tween_property(_stamp, "modulate:a", 1.0, 0.6)
	tw.tween_interval(secs)
	tw.tween_property(_stamp, "modulate:a", 0.0, 0.8)

func _show_line(l: Dictionary) -> void:
	var who: String = l["who"]
	var radio := who in ["george", "fake"]
	var bg := UI.NOTE if who == "" else (UI.RADIO if radio else UI.CARD)
	var a := 0.93 if who == "" else 0.9
	var sb := UI.box(Color(bg.r, bg.g, bg.b, a), UI.INK, 16 if who == "" else 12, 3, 3, 10.0)
	_say_box.add_theme_stylebox_override("panel", sb)
	_say_head.visible = who != ""
	_say_head.text = (G.L("GEORGE · FUNK", "GEORGE · RADIO") if radio else G.L("DU", "YOU"))
	if who == "":
		var ls := UI.label_settings(19, UI.NOTE_TEXT, 0)
		ls.font = UI.font_italic()
		ls.shadow_color = Color(0, 0, 0, 0)
		_say_text.label_settings = ls
		_say_text.text = l["text"]
	else:
		_say_text.label_settings = UI.label_settings(18, UI.PAPER, 5)
		_say_text.text = ("»%s«" if G.lang == "de" else "“%s”") % l["text"]
	_say_text.custom_minimum_size = Vector2(minf(620.0, 40.0 + l["text"].length() * 9.5), 0)
	_say_box.reset_size()
	_say_box.visible = true
	_say_box.modulate.a = 0.0
	if radio:
		Sfx.squelch()
		Sfx.radio_voice(maxf(1.0, float(l["secs"]) - 1.0))

func _process_speech(dt: float) -> void:
	if G.paused:
		return
	if _say_cur.is_empty():
		if _say_q.is_empty():
			return
		_say_cur = _say_q.pop_front()
		_say_t = 0.0
		_show_line(_say_cur)
	# Überspringen (Eingabe / Kreuz rechts): Zeile blendet sofort aus; das Gespräch steht im Tagebuch
	if Input.is_action_just_pressed("skip") and _say_t < float(_say_cur["secs"]) - 0.3:
		_say_t = maxf(_say_t, float(_say_cur["secs"]) - 0.3)
		Sfx.stop_radio_voice()
	_say_t += dt
	var secs: float = _say_cur["secs"]
	_say_box.modulate.a = clampf(minf(_say_t / 0.25, (secs - _say_t) / 0.3), 0.0, 1.0)
	if _say_t >= secs:
		_say_cur = {}
		_say_box.visible = false
