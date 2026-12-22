extends CanvasLayer
const SaveGame := preload("res://scripts/save.gd")
## Menüs (Port von menu.js/titlescreen.js): Titel, Schwierigkeit, Laden/Speichern (4 Plätze + Autosave),
## Einstellungen (Maus, Sichtfeld, Grafik, Lautstärke, Sprache DE/EN), Pause, Endbildschirm.

const UI := preload("res://scripts/ui_style.gd")
const Mixer := preload("res://scripts/mixer.gd")
const Logo := preload("res://scripts/logo.gd")

var bg: ColorRect
var shade: TextureRect # Verlauf: links dunkel hinter der Menüspalte, rechts bleibt das Bild frei
var card: Control # Spalte mit dem Inhalt; links (_mid false) oder mittig
var scroll: ScrollContainer
var box: VBoxContainer
var screen := ""
var _back := ""
var _mid := false
var _mixer: Mixer

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	G.menu = self
	bg = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.theme = UI.menu_theme()
	add_child(bg)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	g.colors = PackedColorArray([UI.scrim(0.94), UI.scrim(0.72), UI.scrim(0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 1
	shade = TextureRect.new()
	shade.texture = gt
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(shade)
	# lange Seiten (Einstellungen bei 720p) scrollen
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	card = scroll
	bg.add_child(scroll)
	box = VBoxContainer.new()
	scroll.add_child(box)
	bg.visible = false

## Titel: das Bild schließt kurz die Augen; dazwischen ändert mid_fn die Szene
func blink(mid_fn: Callable) -> void:
	var r := ColorRect.new()
	r.color = Color(0, 0, 0, 0)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(r)
	bg.move_child(r, 0)
	var tw := create_tween()
	tw.tween_property(r, "color:a", 1.0, 0.09)
	tw.tween_callback(mid_fn)
	tw.tween_interval(0.12)
	tw.tween_property(r, "color:a", 0.0, 0.22)
	tw.tween_callback(r.queue_free)

## Spalte so hoch wie der Inhalt, höchstens Bildhöhe minus Rand; links am Rand oder mittig
func _layout() -> void:
	var vp := bg.get_viewport_rect().size
	var need := box.get_combined_minimum_size()
	var h := minf(need.y, vp.y - 56.0)
	var w := need.x + (18.0 if need.y > h else 0.0)
	scroll.size = Vector2(w, h)
	scroll.position = Vector2((vp.x - w) * 0.5 if _mid else clampf(vp.x * 0.06, 24.0, 160.0), (vp.y - h) * 0.5).round()

func is_open() -> bool:
	return bg.visible

func _clear() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func _title(text: String, size := 48) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _mid else HORIZONTAL_ALIGNMENT_LEFT
	var ls := UI.label_settings(size, UI.PAPER, 2, 1.0)
	l.label_settings = ls
	_indent(l)

## Text auf Höhe der Knopfbeschriftung einrücken
func _indent(c: Control) -> void:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 0 if _mid else 16)
	m.add_child(c)
	box.add_child(m)

func _text(text: String, size := 17, col := UI.DIM) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _mid else HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_font_size_override("font_size", UI.fs(size))
	l.add_theme_color_override("font_color", col)
	_indent(l)
	return l

func _btn(text: String, cb: Callable, enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER if _mid else HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = not enabled
	b.pressed.connect(func():
		Sfx.clack()
		cb.call())
	box.add_child(b)
	return b

## Sicherheitsabfrage (eigene Seite): Ja führt yes aus, Nein springt nach back zurück
var _confirm_back: Callable
func _confirm(question: String, yes_label: String, yes: Callable, back: Callable) -> void:
	_open("confirm")
	_confirm_back = back
	_gap(6)
	_text(question, 20, UI.PAPER)
	_gap(10)
	_btn(yes_label, yes)
	_btn(G.L("Abbrechen", "Cancel"), back)

func _gap(h := 8) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	box.add_child(c)

func _open(sname: String, mid := false) -> void:
	screen = sname
	_mid = mid
	bg.visible = true
	bg.color = UI.scrim(0.0 if not G.running else 0.45)
	shade.visible = not mid
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	G.paused = G.running
	_clear()
	scroll.scroll_vertical = 0
	box.custom_minimum_size.x = 520
	box.add_theme_constant_override("separation", 4)
	if sname != "mixer":
		_mixer = null
		Sfx.stop_preview()

func close() -> void:
	bg.visible = false
	screen = ""
	if G.running and not G.over:
		G.paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------- Titel ----------------
func show_title() -> void:
	_open("title")
	box.add_child(Logo.new())
	_text((("DEMO · ") if Platform.demo else "") + G.L("Ein Wald. Ein Bauwagen. Etwas, das nachts näher kommt.", "A forest. A trailer. Something that comes closer at night."), 16)
	_gap(28)
	var cont := _latest_slot()
	if cont >= 0:
		_btn(G.L("Fortsetzen", "Continue"), func(): load_slot(cont))
		_text(SaveGame.info(cont), 14)
		_gap(6)
	_btn(G.L("Neues Spiel", "New game"), show_difficulty)
	_btn(G.L("Spiel laden", "Load game"), func(): show_slots(false, "title"), cont >= 0)
	_btn(G.L("Einstellungen", "Settings"), func(): show_settings("title"))
	_btn("English" if G.lang == "de" else "Deutsch", func():
		_set_lang("en" if G.lang == "de" else "de")
		show_title())
	_btn(G.L("Beenden", "Quit"), func(): get_tree().quit())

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
	_title(G.L("Schwierigkeit", "Difficulty"))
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
	_title(G.L("Spiel speichern", "Save game") if saving else G.L("Spiel laden", "Load game"))
	_gap()
	for s in 5:
		if saving and s == 0:
			continue
		var sl_name := G.L("Automatisch", "Autosave") if s == 0 else G.L("Platz %d", "Slot %d") % s
		var info: String = SaveGame.info(s)
		var empty: bool = SaveGame.read(s).is_empty()
		if saving:
			var do_save := func():
				if SaveGame.write(s):
					G.note(G.L("Gespeichert (Platz %d).", "Saved (slot %d).") % s, 4)
				close()
			_btn("%s:  %s" % [sl_name, info], func():
				if empty:
					do_save.call()
				else:
					_confirm(G.L("%s überschreiben?\n%s", "Overwrite %s?\n%s") % [sl_name, info], G.L("Überschreiben", "Overwrite"), do_save, func(): show_slots(true, back)))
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
	row.add_theme_constant_override("separation", 12)
	_indent(row)

func _fmt(key: String, x: float) -> String:
	if key == "fov":
		return "%d°" % int(x)
	if key.begins_with("vol"):
		return "%d %%" % int(round(x * 100.0))
	if key == "brightness":
		return "%d %%" % int(round(x * 100.0))
	return "%.2f" % x

func show_settings(back: String) -> void:
	_open("settings")
	_back = back
	_title(G.L("Einstellungen", "Settings"))
	_gap()
	_slider(G.L("Mausempfindlichkeit", "Mouse sensitivity"), "sens", 0.3, 2.5, 0.05, func(): pass)
	_slider(G.L("Sichtfeld", "Field of view"), "fov", 60.0, 95.0, 1.0, func(): pass)
	_slider(G.L("Lautstärke gesamt", "Master volume"), "vol_master", 0.0, 1.0, 0.05, Sfx.set_volumes)
	_slider(G.L("Umgebung", "Ambience"), "vol_amb", 0.0, 1.0, 0.05, Sfx.set_volumes)
	_slider(G.L("Effekte", "Effects"), "vol_sfx", 0.0, 1.0, 0.05, Sfx.set_volumes)
	_slider(G.L("Helligkeit", "Brightness"), "brightness", 0.7, 1.8, 0.05, func(): G.main.apply_paint())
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
	var us := OptionButton.new()
	for i in 4:
		us.add_item(G.L("Oberfläche: automatisch", "Interface: automatic") if i == 0 else G.L("Oberfläche: %d×", "Interface: %d×") % i, i)
	us.selected = clampi(int(G.settings.get("ui_scale", 0)), 0, 3)
	us.item_selected.connect(func(i):
		G.settings["ui_scale"] = i
		G.main.apply_ui_scale())
	box.add_child(us)
	var fs := CheckButton.new()
	fs.text = G.L("Vollbild (F11)", "Fullscreen (F11)")
	fs.button_pressed = G.settings.get("fullscreen", false)
	fs.toggled.connect(func(on):
		G.settings["fullscreen"] = on
		G.main.apply_window())
	box.add_child(fs)
	var vs := CheckButton.new()
	vs.text = G.L("VSync", "VSync")
	vs.button_pressed = bool(G.settings.get("vsync", true))
	vs.toggled.connect(func(on):
		G.settings["vsync"] = on
		G.main.apply_vsync())
	box.add_child(vs)
	var fp := CheckButton.new()
	fp.text = G.L("Bilder pro Sekunde anzeigen", "Show frames per second")
	fp.button_pressed = bool(G.settings.get("show_fps", false))
	fp.toggled.connect(func(on): G.settings["show_fps"] = on)
	box.add_child(fp)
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
	var hc := CheckButton.new()
	hc.text = G.L("Klassische Anzeige (Balken, Uhr, Aufgabe immer sichtbar)", "Classic HUD (bars, clock, task always visible)")
	hc.button_pressed = bool(G.settings.get("hud_classic", false))
	hc.toggled.connect(func(on): G.settings["hud_classic"] = on)
	box.add_child(hc)
	if G.dev_allowed(): # im Release-Export gesperrt
		var dv := CheckButton.new()
		dv.text = G.L("Entwicklermodus (F9)", "Developer mode (F9)")
		dv.button_pressed = bool(G.settings.get("dev", false))
		dv.toggled.connect(func(on):
			if is_instance_valid(G.dev):
				G.dev.toggle(on)
			else:
				G.settings["dev"] = on)
		box.add_child(dv)
	_btn(G.L("Steuerung …", "Controls …"), func():
		G.save_settings()
		show_controls(_back))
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

# ---------------- Steuerung (Tastenbelegung) ----------------
var _wait_action := ""
var _ctl_back := ""

func show_controls(back: String) -> void:
	_open("controls")
	_ctl_back = back
	_wait_action = ""
	box.custom_minimum_size.x = 620
	_title(G.L("Steuerung", "Controls"))
	box.add_theme_constant_override("separation", 4)
	_text(G.L("Klick auf eine Taste, dann die neue Taste drücken (Esc bricht ab).", "Click a key, then press the new key (Esc cancels)."), 15)
	_gap(4)
	for r in G.REBINDABLE:
		var a: String = r[0]
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = G.Lp(r[1])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := Button.new()
		b.text = G.key_name(a, false)
		b.custom_minimum_size = Vector2(200, 0)
		b.add_theme_font_size_override("font_size", UI.fs(16))
		b.text = "[ " + b.text + " ]"
		b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.pressed.connect(func():
			Sfx.clack()
			_wait_action = a
			b.text = G.L("Taste drücken …", "Press a key …"))
		row.add_child(b)
		box.add_child(row)
	_gap(4)
	_text(G.L("Maus: zielen [rechte Maustaste], schießen [linke Maustaste], Mausrad und 1–9 Ausrüstung.", "Mouse: aim [right mouse button], shoot [left mouse button], wheel and 1–9 gear."), 15)
	_text(G.L("Ausweichen: [Leertaste] mit links, rechts oder zurück. Luft anhalten: [Shift] geduckt im Stehen oder beim Zielen.", "Dodge: [Space] with left, right or back. Hold breath: [Shift] while crouched and still, or while aiming."), 15)
	_text(G.L("Gamepad: linker Stick laufen · rechter Stick umsehen · LT zielen · RT schießen · A springen · B ducken · X nachladen · Y benutzen · LB/RB Ausrüstung · L3 rennen · R3 Lampe · Start Pause · Back Tagebuch · Kreuz: hoch Karte, runter Nachtsicht, links Hubschrauber, rechts überspringen",
		"Gamepad: left stick move · right stick look · LT aim · RT shoot · A jump · B crouch · X reload · Y use · LB/RB gear · L3 sprint · R3 lamp · Start pause · Back journal · D-pad: up map, down night vision, left helicopter, right skip"), 15)
	_gap(4)
	_btn(G.L("Standardbelegung", "Reset to defaults"), func():
		G.reset_keys()
		G.save_settings()
		show_controls(_ctl_back))
	_btn(G.L("Zurück", "Back"), func():
		G.save_settings()
		show_settings(_ctl_back))

func _input(e: InputEvent) -> void:
	# Fokusrahmen ist für Gamepad/Tastatur: nach einem Mausklick nicht stehen lassen
	if e is InputEventMouseButton and not e.pressed and bg.visible and not G.pad_active:
		get_viewport().gui_release_focus.call_deferred()
	if _wait_action == "" or screen != "controls":
		return
	if e is InputEventKey and e.pressed and not e.echo:
		get_viewport().set_input_as_handled()
		var a := _wait_action
		_wait_action = ""
		var refused := false
		if e.physical_keycode != KEY_ESCAPE and e.physical_keycode != KEY_F9 and e.physical_keycode != KEY_F11:
			refused = not G.rebind(a, e.physical_keycode)
			G.save_settings()
		show_controls(_ctl_back)
		if refused:
			_text(G.L("Diese Taste ist fest belegt (Ausrüstung, Pfeile, Pause) – bitte eine andere wählen.", "That key is reserved (gear, arrows, pause) – please pick another."), 15, UI.ACCENT)

## Auf dem Ladebildschirm: Regeln des Waldes, je Laden eine
const TIPS := [
	["Der Wind trägt deinen Geruch. Geh so, dass er dir ins Gesicht weht.", "The wind carries your scent. Walk so it blows in your face."],
	["Lampe an heißt: du siehst. Und wirst gesehen.", "Lamp on means: you see. And you are seen."],
	["Es merkt sich, was du oft tust. Tu nicht zweimal dasselbe.", "It remembers what you do often. Do not do the same thing twice."],
	["Wird der Wald still, zähl nicht bis zehn. Geh.", "When the forest goes quiet, don't count to ten. Leave."],
	["Eine Dosenschnur vor der Tür schläft nicht ein.", "A string of cans by the door never falls asleep."],
	["Ein Feuer hält es fern. Meistens.", "A fire keeps it away. Mostly."],
	["Wer rennt, wird gehört. Wer kauert, wird vielleicht vergessen.", "Those who run are heard. Those who crouch may be forgotten."],
	["Steht es am Fenster, dann atme leise und lass das Licht aus.", "If it stands at the window, breathe quietly and leave the light off."],
	["Wer vor dem Schlafen nachlegt, schläft länger.", "Those who feed the fire before bed sleep longer."],
	["Nicht jede Stimme im Funk gehört George.", "Not every voice on the radio is George's."],
]
var _tip := 0

func show_loading() -> void:
	_open("loading", true)
	bg.color = UI.scrim(1.0)
	_title(G.L("Lädt …", "Loading …"), 32)
	_gap(8)
	_tip = randi() % TIPS.size()
	_text(G.L(TIPS[_tip][0], TIPS[_tip][1]), 16)

# ---------------- Pause ----------------
func show_pause() -> void:
	_open("pause")
	_title(G.L("Pause", "Paused"))
	_text(G.L("Tag %d, %s · %d Beweise", "Day %d, %s · %d evidence") % [G.day, G.fmt_time(fmod(G.time, 24.0)), G.evidence], 17)
	_gap()
	_btn(G.L("Weiter", "Resume"), close)
	var why: String = SaveGame.blocked()
	_btn(G.L("Spiel speichern", "Save game"), func(): show_slots(true, "pause"), why == "")
	if why != "":
		_text(why, 14)
	_btn(G.L("Spiel laden", "Load game"), func(): show_slots(false, "pause"))
	_btn(G.L("Einstellungen", "Settings"), func(): show_settings("pause"))
	_btn(G.L("Hauptmenü", "Main menu"), func(): _confirm(G.L("Zurück zum Hauptmenü? Nicht gespeicherter Fortschritt geht verloren.", "Return to the main menu? Unsaved progress will be lost."), G.L("Zum Hauptmenü", "Main menu"), func(): G.main.to_title(), show_pause))
	_btn(G.L("Beenden", "Quit"), func(): _confirm(G.L("Spiel beenden? Nicht gespeicherter Fortschritt geht verloren.", "Quit the game? Unsaved progress will be lost."), G.L("Beenden", "Quit"), func(): get_tree().quit(), show_pause))
	if is_instance_valid(G.dev) and G.dev.on:
		_gap()
		_text(G.L("Entwickler-Werkzeuge (F9)", "Developer tools (F9)"), 14, Color(1.0, 0.45, 0.4))
		G.dev.add_buttons(box)
		_btn("Ton-Mischpult", func(): show_mixer("pause"))

# ---------------- Ton-Mischpult (Entwickler) ----------------
func show_mixer(back: String) -> void:
	_open("mixer")
	_back = back
	box.custom_minimum_size.x = 860
	_mixer = Mixer.new()
	_mixer.build(box)
	_gap()
	_btn(G.L("Zurück", "Back"), _go_back)

# ---------------- Ende ----------------
func show_end(win: bool, kind: String) -> void:
	_open("end", true)
	bg.color = Color(0.0, 0.0, 0.0, 0.0)
	var tw := create_tween()
	tw.tween_property(bg, "color", UI.scrim(0.9), 3.0)
	var T := {
		"kill": [G.L("Das Biest ist tot.", "The Beast is dead."), G.L("%s liegt es zwischen den Tannen, größer als jedes Tier, das du je gesehen hast. Niemand im Tal wird dir glauben. Aber du hast die Beweise.", "%s it lies between the firs, bigger than any animal you have ever seen. No one in the valley will believe you. But you have the evidence.")],
		"escape": [G.L("Entkommen – mit den Beweisen.", "Escaped – with the evidence."), G.L("Der Hubschrauber hebt ab. Unter dir versinkt der Schattentann im Nebel, und für einen Moment glaubst du, zwischen den Stämmen zwei helle Augen zu sehen. In deinem Rucksack: %d Beweispunkte, Fotos, Abdrücke, Haare. Es lebt noch. Aber jetzt weiß die Welt davon." % G.evidence, "The helicopter lifts off. Below you the Schattentann sinks into the fog, and for a moment you think you see two pale eyes between the trunks. In your backpack: %d evidence points, photos, casts, hair. It is still alive. But now the world knows." % G.evidence)],
		"demo": [G.L("Ende der Demo", "End of the demo"), G.L("Du hast drei Nächte im Schattentann überlebt. Im Vollspiel geht es weiter: Edwins ganze Geschichte, die Höhle, das Nest, die Abholung – oder die Jagd bis zum Ende. Wenn dir die Demo gefallen hat, setz Schattentann auf deine Steam-Wunschliste.", "You survived three nights in the Schattentann. The full game goes on: Edwin's whole story, the cave, the nest, the extraction – or the hunt to the very end. If you enjoyed the demo, add Schattentann to your Steam wishlist.")],
		"death": [G.L("Der Wald hat dich geholt.", "The forest took you."), G.L("Man findet später nur dein Camp. Das Feuer ist aus, die Wildkameras zerschlagen. Im Schlamm daneben: Abdrücke, fast fünfzig Zentimeter lang.", "Later they only find your camp. The fire is out, the trail cameras smashed. In the mud next to it: footprints, almost fifty centimetres long.")],
	}
	var t: Array = T.get(kind, T["death"])
	var body: String = t[1]
	if kind == "kill":
		var h := fmod(G.time, 24.0)
		var when: String = G.L("Im Schein der Taschenlampe", "In the beam of your flashlight")
		if h >= 5.0 and h < 8.0: when = G.L("Im Morgengrauen", "At dawn")
		elif h >= 8.0 and h < 18.0: when = G.L("Im fahlen Tageslicht", "In the pale daylight")
		elif h >= 18.0 and h < 21.0: when = G.L("In der Dämmerung", "At dusk")
		body = body % when
	var pages: int = G.story.found.size() if G.story else 0
	if G.story and G.story.remains_found and win:
		body += G.L(" Edwins Hut hast du mitgenommen. Seine Familie wird endlich wissen, was geschah.", " You took Edwin's hat with you. His family will finally know what happened.")
	elif G.story and G.story.remains_found:
		body += G.L(" Edwins Hut steckt in deinem Rucksack. Jetzt bringt ihn niemand mehr nach Hause.", " Edwin's hat is in your backpack. Now no one will bring it home.")
	elif pages >= 4:
		body += G.L(" Was mit Edwin geschehen ist, ahnst du aus seinen Seiten. Gefunden hast du ihn nicht.", " From his pages you can guess what happened to Edwin. You never found him.")
	_gap(40)
	_title(t[0])
	_gap()
	_text(body, 19, UI.JTEXT).custom_minimum_size = Vector2(700, 0)
	_gap()
	var s: Dictionary = G.stats
	var nest := G.L(" · Nest verbrannt", " · nest burned") if G.hunt and G.hunt.nest_burned else ""
	_text(G.L("Tag %d · Beweise: %d · Fotos: %d · Schüsse: %d (Treffer %d) · Edwins Seiten: %d/7%s · Schwierigkeit: %s", "Day %d · Evidence: %d · Photos: %d · Shots: %d (hits %d) · Edwin's pages: %d/7%s · Difficulty: %s") % [G.day, G.evidence, int(s["photos"]), int(s["shots"]), int(s["hits"]), pages, nest, G.Lp(G.D["name"])], 15)
	_gap(10)
	if is_instance_valid(G.runlog):
		G.runlog.build_review(box)
	_gap(14)
	_btn(G.L("Hauptmenü", "Main menu"), func(): G.main.to_title())
	_btn(G.L("Beenden", "Quit"), func(): get_tree().quit())

func _unhandled_input(e: InputEvent) -> void:
	if (e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel")) and bg.visible:
		get_viewport().set_input_as_handled()
		match screen:
			"pause": close()
			"settings", "save", "load", "mixer":
				G.save_settings()
				_go_back()
			"diff": show_title()
			"confirm": _confirm_back.call()
			"controls":
				G.save_settings()
				show_settings(_ctl_back)

func _first_focus(n: Node) -> Control:
	for c in n.get_children():
		if c is BaseButton and not c.disabled and c.is_visible_in_tree():
			return c
		var f := _first_focus(c)
		if f:
			return f
	return null

func _process(_dt: float) -> void:
	if bg.visible:
		# Gamepad: ohne Maus braucht das Menü einen Fokus, sonst lässt sich nichts wählen
		if G.pad_active and get_viewport().gui_get_focus_owner() == null:
			var first := _first_focus(box)
			if first:
				first.grab_focus()
		_layout()
	# Titel/Ende: kein HUD, keine Ausrüstung im Bild
	var show_hud: bool = G.running and not G.over and not (G.flow and G.flow.cine)
	if G.hud and G.hud.root:
		G.hud.root.visible = show_hud
	if G.items and G.items.vm and not show_hud:
		G.items.vm.visible = false
