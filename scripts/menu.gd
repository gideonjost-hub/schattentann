extends CanvasLayer
const SaveGame := preload("res://scripts/save.gd")
## Menüs (Port von menu.js/titlescreen.js): Titel, Schwierigkeit, Laden/Speichern (4 Plätze + Autosave),
## Einstellungen (Maus, Sichtfeld, Grafik, Lautstärke, Sprache DE/EN), Pause, Endbildschirm.

var bg: ColorRect
var box: VBoxContainer
var screen := ""
var _back := ""
var theme_ui: Theme

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	G.menu = self
	theme_ui = _make_theme()
	bg = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.025, 0.02, 0.72)
	bg.theme = theme_ui
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	box = VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	bg.visible = false

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.13, 0.09, 0.92)
	sb.border_color = Color(0.45, 0.36, 0.22)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	var hov := sb.duplicate()
	hov.bg_color = Color(0.3, 0.22, 0.12, 0.95)
	hov.border_color = Color(0.85, 0.65, 0.35)
	var dis := sb.duplicate()
	dis.bg_color = Color(0.1, 0.09, 0.07, 0.7)
	t.set_stylebox("normal", "Button", sb)
	t.set_stylebox("hover", "Button", hov)
	t.set_stylebox("pressed", "Button", hov)
	t.set_stylebox("focus", "Button", hov)
	t.set_stylebox("disabled", "Button", dis)
	t.set_color("font_color", "Button", Color(0.9, 0.86, 0.76))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.9, 0.65))
	t.set_color("font_color", "Label", Color(0.88, 0.84, 0.74))
	return t

func is_open() -> bool:
	return bg.visible

func _clear() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func _title(text: String, size := 44) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.92, 0.82, 0.62))
	box.add_child(l)

func _text(text: String, size := 17, col := Color(0.75, 0.72, 0.64)) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	box.add_child(l)
	return l

func _btn(text: String, cb: Callable, enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.pressed.connect(func():
		Sfx.clack()
		cb.call())
	box.add_child(b)
	return b

func _gap(h := 8) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	box.add_child(c)

func _open(sname: String) -> void:
	screen = sname
	bg.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	G.paused = G.running
	_clear()

func close() -> void:
	bg.visible = false
	screen = ""
	if G.running and not G.over:
		G.paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------- Titel ----------------
func show_title() -> void:
	_open("title")
	bg.color = Color(0.01, 0.015, 0.01, 0.45)
	_gap(60)
	_title("SCHATTENTANN" + (" – DEMO" if Platform.demo else ""), 64)
	_text(G.L("Ein Wald. Eine Hütte. Etwas, das nachts näher kommt.", "A forest. A hut. Something that comes closer at night."), 18)
	_gap(20)
	var cont := _latest_slot()
	if cont >= 0:
		_btn(G.L("Fortsetzen", "Continue") + "  (" + SaveGame.info(cont) + ")", func(): load_slot(cont))
	_btn(G.L("Neues Spiel", "New game"), show_difficulty)
	_btn(G.L("Spiel laden", "Load game"), func(): show_slots(false, "title"))
	_btn(G.L("Einstellungen", "Settings"), func(): show_settings("title"))
	_btn("Deutsch / English", func():
		_set_lang("en" if G.lang == "de" else "de")
		show_title())
	_btn(G.L("Beenden", "Quit"), func(): get_tree().quit())
	_gap(20)
	_text(G.L("WASD laufen · Maus umsehen · E benutzen · F Lampe · 1–9 Ausrüstung · Tab Tagebuch · M Karte · Esc Pause", "WASD move · mouse look · E use · F lamp · 1–9 gear · Tab journal · M map · Esc pause"), 14, Color(0.6, 0.58, 0.52))

func _latest_slot() -> int:
	var best := -1
	var bt := ""
	for s in 5:
		var d: Dictionary = SaveGame.read(s)
		if not d.is_empty() and str(d.get("saved", "")) > bt:
			bt = str(d["saved"])
			best = s
	return best

func show_difficulty() -> void:
	_open("diff")
	_title(G.L("Schwierigkeit", "Difficulty"), 36)
	_gap()
	for k in ["wanderer", "jaeger", "albtraum"]:
		var dd: Dictionary = G.DIFFS[k]
		_btn(G.Lp(dd["name"]), func(): G.main.new_game(k))
		_text(G.Lp(dd["desc"]), 15)
	_gap()
	_btn(G.L("Zurück", "Back"), show_title)

# ---------------- Spielstände ----------------
func show_slots(saving: bool, back: String) -> void:
	_open("save" if saving else "load")
	_back = back
	_title(G.L("Spiel speichern", "Save game") if saving else G.L("Spiel laden", "Load game"), 36)
	_gap()
	for s in 5:
		if saving and s == 0:
			continue
		var sl_name := G.L("Automatisch", "Autosave") if s == 0 else G.L("Platz %d", "Slot %d") % s
		var info: String = SaveGame.info(s)
		var empty: bool = SaveGame.read(s).is_empty()
		if saving:
			_btn("%s:  %s" % [sl_name, info], func():
				if SaveGame.write(s):
					G.note(G.L("Gespeichert (Platz %d).", "Saved (slot %d).") % s, 4)
				close())
		else:
			_btn("%s:  %s" % [sl_name, info], func(): load_slot(s), not empty)
	_gap()
	_btn(G.L("Zurück", "Back"), _go_back)

func load_slot(s: int) -> void:
	var d: Dictionary = SaveGame.read(s)
	if d.is_empty():
		return
	G.main.load_game(d)

func _go_back() -> void:
	match _back:
		"pause": show_pause()
		_: show_title()

# ---------------- Einstellungen ----------------
func _slider(label: String, key: String, lo: float, hi: float, step: float, apply: Callable) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(220, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(G.settings[key])
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(240, 24)
	var v := Label.new()
	v.custom_minimum_size = Vector2(60, 0)
	v.text = _fmt(key, s.value)
	s.value_changed.connect(func(x):
		G.settings[key] = x
		v.text = _fmt(key, x)
		apply.call())
	row.add_child(s)
	row.add_child(v)
	box.add_child(row)

func _fmt(key: String, x: float) -> String:
	if key == "fov":
		return "%d°" % int(x)
	if key.begins_with("vol"):
		return "%d %%" % int(round(x * 100.0))
	return "%.2f" % x

func show_settings(back: String) -> void:
	_open("settings")
	_back = back
	_title(G.L("Einstellungen", "Settings"), 36)
	_gap()
	_slider(G.L("Mausempfindlichkeit", "Mouse sensitivity"), "sens", 0.3, 2.5, 0.05, func(): pass)
	_slider(G.L("Sichtfeld", "Field of view"), "fov", 60.0, 95.0, 1.0, func(): pass)
	_slider(G.L("Lautstärke gesamt", "Master volume"), "vol_master", 0.0, 1.0, 0.05, Sfx.set_volumes)
	_slider(G.L("Umgebung", "Ambience"), "vol_amb", 0.0, 1.0, 0.05, Sfx.set_volumes)
	_slider(G.L("Effekte", "Effects"), "vol_sfx", 0.0, 1.0, 0.05, Sfx.set_volumes)
	var q := OptionButton.new()
	var qs := ["niedrig", "mittel", "hoch", "ultra"]
	var qn := [G.L("Grafik: niedrig", "Graphics: low"), G.L("Grafik: mittel", "Graphics: medium"), G.L("Grafik: hoch", "Graphics: high"), G.L("Grafik: ultra", "Graphics: ultra")]
	for i in 4:
		q.add_item(qn[i], i)
	q.selected = qs.find(G.settings["quality"])
	q.item_selected.connect(func(i):
		G.settings["quality"] = qs[i]
		G.main.apply_quality(qs[i]))
	box.add_child(q)
	var rs := OptionButton.new()
	var scales := [1.0, 0.85, 0.7]
	for i in 3:
		rs.add_item(G.L("3D-Auflösung: %d %%", "3D resolution: %d %%") % int(scales[i] * 100.0), i)
	rs.selected = maxi(0, scales.find(snappedf(float(G.settings.get("render_scale", 1.0)), 0.05)))
	rs.item_selected.connect(func(i):
		G.settings["render_scale"] = scales[i]
		G.main.apply_render_scale())
	box.add_child(rs)
	var fs := CheckButton.new()
	fs.text = G.L("Vollbild (F11)", "Fullscreen (F11)")
	fs.button_pressed = G.settings.get("fullscreen", false)
	fs.toggled.connect(func(on):
		G.settings["fullscreen"] = on
		G.main.apply_window())
	box.add_child(fs)
	var pf := CheckButton.new()
	pf.text = G.L("Malfilter (Pinselstil)", "Paint filter (brush style)")
	pf.button_pressed = bool(G.settings.get("paint", true))
	pf.toggled.connect(func(on):
		G.settings["paint"] = on
		G.main.apply_paint())
	box.add_child(pf)
	var inv := CheckButton.new()
	inv.text = G.L("Maus-Y umkehren", "Invert mouse Y")
	inv.button_pressed = G.settings["invert_y"]
	inv.toggled.connect(func(on): G.settings["invert_y"] = on)
	box.add_child(inv)
	var cap := CheckButton.new()
	cap.text = G.L("Untertitel für Geräusche", "Captions for sounds")
	cap.button_pressed = G.settings["captions"]
	cap.toggled.connect(func(on): G.settings["captions"] = on)
	box.add_child(cap)
	var dv := CheckButton.new()
	dv.text = G.L("Entwicklermodus (F9)", "Developer mode (F9)")
	dv.button_pressed = bool(G.settings.get("dev", false))
	dv.toggled.connect(func(on):
		if is_instance_valid(G.dev):
			G.dev.toggle(on)
		else:
			G.settings["dev"] = on)
	box.add_child(dv)
	_btn(G.L("Sprache: Deutsch", "Language: English"), func():
		_set_lang("en" if G.lang == "de" else "de")
		show_settings(_back))
	_gap()
	_btn(G.L("Zurück", "Back"), func():
		G.save_settings()
		_go_back())

func _set_lang(l: String) -> void:
	G.lang = l
	G.settings["lang"] = l
	G.save_settings()

# ---------------- Pause ----------------
func show_pause() -> void:
	_open("pause")
	bg.color = Color(0.02, 0.025, 0.02, 0.72)
	_title(G.L("Pause", "Paused"), 40)
	_text(G.L("Tag %d, %s · %d Beweise", "Day %d, %s · %d evidence") % [G.day, G.fmt_time(fmod(G.time, 24.0)), G.evidence], 17)
	_gap()
	_btn(G.L("Weiter", "Resume"), close)
	_btn(G.L("Spiel speichern", "Save game"), func(): show_slots(true, "pause"))
	_btn(G.L("Spiel laden", "Load game"), func(): show_slots(false, "pause"))
	_btn(G.L("Einstellungen", "Settings"), func(): show_settings("pause"))
	_btn(G.L("Hauptmenü", "Main menu"), func(): G.main.to_title())
	_btn(G.L("Beenden", "Quit"), func(): get_tree().quit())
	if is_instance_valid(G.dev) and G.dev.on:
		_gap()
		_text(G.L("Entwickler-Werkzeuge (F9)", "Developer tools (F9)"), 14, Color(1.0, 0.45, 0.4))
		G.dev.add_buttons(box)

# ---------------- Ende ----------------
func show_end(win: bool, kind: String) -> void:
	_open("end")
	bg.color = Color(0.0, 0.0, 0.0, 0.0)
	var tw := create_tween()
	tw.tween_property(bg, "color", Color(0.01, 0.01, 0.01, 0.9), 3.0)
	var T := {
		"kill": [G.L("Der Hohle ist tot.", "The Hollow One is dead."), G.L("Im Morgengrauen liegt es zwischen den Tannen, größer als jedes Tier, das du je gesehen hast. Niemand im Tal wird dir glauben. Aber du hast die Beweise.", "At dawn it lies between the firs, bigger than any animal you have ever seen. No one in the valley will believe you. But you have the evidence.")],
		"escape": [G.L("Entkommen – mit den Beweisen.", "Escaped – with the evidence."), G.L("Der Hubschrauber hebt ab. Unter dir versinkt der Schattentann im Nebel, und für einen Moment glaubst du, zwischen den Stämmen zwei helle Augen zu sehen. In deinem Rucksack: %d Beweispunkte, Fotos, Abdrücke, Haare. Es lebt noch. Aber jetzt weiß die Welt davon." % G.evidence, "The helicopter lifts off. Below you the Schattentann sinks into the fog, and for a moment you think you see two pale eyes between the trunks. In your backpack: %d evidence points, photos, casts, hair. It is still alive. But now the world knows." % G.evidence)],
		"demo": [G.L("Ende der Demo", "End of the demo"), G.L("Du hast zwei Nächte im Schattentann überlebt. Im Vollspiel geht es weiter: Albrechts ganze Geschichte, die Höhle, das Nest, die Abholung – oder die Jagd bis zum Ende. Wenn dir die Demo gefallen hat, setz Schattentann auf deine Steam-Wunschliste.", "You survived two nights in the Schattentann. The full game goes on: Albrecht's whole story, the cave, the nest, the extraction – or the hunt to the very end. If you enjoyed the demo, add Schattentann to your Steam wishlist.")],
		"death": [G.L("Der Wald hat dich geholt.", "The forest took you."), G.L("Man findet später nur dein Camp. Das Feuer ist aus, die Wildkameras zerschlagen. Im Schlamm daneben: Abdrücke, fast fünfzig Zentimeter lang.", "Later they only find your camp. The fire is out, the trail cameras smashed. In the mud next to it: footprints, almost fifty centimetres long.")],
	}
	var t: Array = T.get(kind, T["death"])
	var body: String = t[1]
	var pages: int = G.story.found.size() if G.story else 0
	if G.story and G.story.remains_found:
		body += G.L(" Albrechts Hut hast du mitgenommen. Seine Familie wird endlich wissen, was geschah.", " You took Albrecht's hat with you. His family will finally know what happened.")
	elif pages >= 4:
		body += G.L(" Was mit Albrecht geschehen ist, ahnst du aus seinen Seiten. Gefunden hast du ihn nicht.", " From his pages you can guess what happened to Albrecht. You never found him.")
	_gap(40)
	_title(t[0], 42)
	_gap()
	_text(body, 19, Color(0.85, 0.82, 0.74)).custom_minimum_size = Vector2(700, 0)
	_gap()
	var s: Dictionary = G.stats
	var nest := G.L(" · Nest verbrannt", " · nest burned") if G.hunt and G.hunt.nest_burned else ""
	_text(G.L("Tag %d · Beweise: %d · Fotos: %d · Schüsse: %d (Treffer %d) · Albrechts Seiten: %d/7%s · Schwierigkeit: %s", "Day %d · Evidence: %d · Photos: %d · Shots: %d (hits %d) · Albrecht's pages: %d/7%s · Difficulty: %s") % [G.day, G.evidence, int(s["photos"]), int(s["shots"]), int(s["hits"]), pages, nest, G.Lp(G.D["name"])], 15)
	_gap(10)
	if is_instance_valid(G.runlog):
		G.runlog.build_review(box)
	_gap(14)
	_btn(G.L("Hauptmenü", "Main menu"), func(): G.main.to_title())
	_btn(G.L("Beenden", "Quit"), func(): get_tree().quit())

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause") and bg.visible:
		get_viewport().set_input_as_handled()
		match screen:
			"pause": close()
			"settings", "save", "load":
				G.save_settings()
				_go_back()
			"diff": show_title()

func _process(_dt: float) -> void:
	# Titel/Ende: kein HUD, keine Ausrüstung im Bild
	var show_hud: bool = G.running and not G.over
	if G.hud and G.hud.root:
		G.hud.root.visible = show_hud
	if G.items and G.items.vm and not show_hud:
		G.items.vm.visible = false
