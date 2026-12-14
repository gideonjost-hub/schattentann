extends RefCounted
## Ton-Mischpult (Entwickler-Werkzeug, Pausemenü im Entwicklermodus oder `-- --mixer`): jeder Ton mit eigenem Pegel-Regler
## in dB, Probehören, Speichern nach assets/sounds/pegel.cfg (Sfx.levels, gelesen beim Start). Regler wirken sofort,
## auch auf laufende Schleifen (Wind, Grillen, Feuer …). Töne, die noch nicht erzeugt wurden (z. B. Wetter vor dem
## ersten Spielstart), fehlen in der Liste.

const UI := preload("res://scripts/ui_style.gd")
const MIN_DB := -30.0
const MAX_DB := 12.0
const LIGHT_TEAL := Color(0.5, 0.78, 0.76)

## Gruppen und Anzeigenamen; was hier fehlt, landet unter „Sonstige“
const GROUPS := [
	["Umgebung", ["wind", "wind_storm", "rain", "thunder", "crickets", "birds_amb", "bird", "lake", "fire", "engine", "rain_roof"]],
	["Tiere", ["owl", "caw", "wings", "wolves", "wolf_howl", "wolf_growl", "whine", "bite", "hooves", "scream", "deer_bark", "grunt", "squeal"]],
	["Das Biest", ["growl", "howl", "roar", "breath", "thump", "pain", "death", "eat", "swipe", "mimic_hallo", "mimic_hilfe", "mimic_name", "ghost"]],
	["Welt", ["snap", "crash", "knock", "wood_bang", "whoosh", "impact", "tire"]],
	["Camp", ["generator", "gen_start", "gen_stop", "door_open", "door_close", "door_bolt"]],
	["Schritte", ["step_grass", "step_leaves", "step_gravel", "step_wood", "step_water"]],
	["Spieler und Ausrüstung", ["pant", "gunshot", "bullet_hit", "bodyfall", "bolt", "reload", "clack", "dry", "shutter", "flare", "trap", "place", "heart", "hurt", "sting"]],
	["Funk und Oberfläche", ["squelch", "voice", "beep", "click"]],
]
const NAMES := {
	"wind": "Wind", "wind_storm": "Sturmwind (Regen/Gewitter)", "rain": "Regen", "thunder": "Donner", "crickets": "Grillen (Nacht)",
	"birds_amb": "Vogelchor (Tag)", "bird": "Vogelrufe (einzeln)", "lake": "Wellen am See", "fire": "Lagerfeuer", "engine": "Motor (Anfangsszene)", "rain_roof": "Regen aufs Dach (im Bauwagen)",
	"wolf_growl": "Wolf knurrt", "hooves": "Hufe (Reh flüchtet)", "tire": "Reifen zerstochen", "generator": "Generator läuft",
	"gen_start": "Generator springt an", "gen_stop": "Generator geht aus", "door_open": "Tür auf (knarrt)", "door_close": "Tür zu",
	"door_bolt": "Riegel vor", "bullet_hit": "Treffer (Tier)", "bodyfall": "Tier fällt um",
	"owl": "Eule", "caw": "Krähe", "wings": "Flügelschlag", "wolves": "Wolfsrudel", "wolf_howl": "Wolf (einzeln)", "whine": "Wolf winselt",
	"bite": "Wolf beißt", "scream": "Reh schreit", "deer_bark": "Reh schreckt", "grunt": "Wildschwein grunzt", "squeal": "Wildschwein quiekt",
	"growl": "Knurren", "howl": "Heulen", "roar": "Brüllen", "breath": "Atmen", "thump": "Schwere Schritte", "pain": "Schmerzschrei", "death": "Todesschrei",
	"eat": "Fressen", "swipe": "Wurf", "mimic_hallo": "Nachahmung „Hallo?“", "mimic_hilfe": "Nachahmung „Hilfe!“",
	"mimic_name": "Nachahmung (Name)", "ghost": "Geisterfunk", "snap": "Ast knackt", "crash": "Krachen im Unterholz", "knock": "Klopfen",
	"wood_bang": "Holzschlag", "whoosh": "Luftzug", "impact": "Aufprall", "step_grass": "Gras", "step_leaves": "Laub (Wald)",
	"step_gravel": "Weg/Kies", "step_wood": "Holz (Bauwagen, Hochsitz)", "step_water": "Wasser", "gunshot": "Schuss", "bolt": "Repetieren",
	"reload": "Nachladen", "clack": "Patrone/Klacken", "dry": "Leerklick", "shutter": "Kamera-Auslöser", "flare": "Leuchtfackel",
	"trap": "Falle schnappt", "place": "Ablegen", "heart": "Herzschlag", "pant": "Schnaufen (außer Atem)", "hurt": "Verletzt", "sting": "Schreck-Akzent",
	"squelch": "Funkrauschen", "voice": "Funkstimme", "beep": "Piepen", "click": "Klick (Menü)",
}
## Lautstärke, mit der das Spiel den Ton etwa spielt (aus der Nähe), fürs Probehören
const BASE := {
	"wind": -12.0, "wind_storm": -8.0, "rain": -6.0, "thunder": -8.0, "crickets": -18.0, "birds_amb": -10.0, "bird": -10.0, "lake": -8.0,
	"fire": -6.0, "engine": -13.0, "rain_roof": -6.0, "wolf_growl": -2.0, "whine": -4.0, "bite": 0.0, "hooves": -5.0,
	"tire": -2.0, "generator": -8.0, "gen_start": -4.0, "gen_stop": -4.0, "door_open": -4.0, "door_close": -2.0, "door_bolt": -4.0,
	"bullet_hit": 0.0, "bodyfall": -2.0, "scream": 4.0, "deer_bark": -4.0, "grunt": -8.0, "squeal": -4.0, "owl": -6.0, "caw": -2.0, "wings": -4.0, "wolves": -2.0, "wolf_howl": 0.0, "growl": 0.0, "howl": 2.0,
	"roar": 4.0, "breath": -2.0, "thump": -4.0, "pain": 2.0, "death": 4.0, "eat": -2.0, "swipe": 0.0, "ghost": -4.0, "snap": -4.0, "crash": 0.0,
	"knock": 0.0, "wood_bang": 4.0, "gunshot": 2.0, "bolt": -6.0, "reload": -6.0, "clack": -6.0, "dry": -6.0, "shutter": -6.0,
	"flare": -6.0, "place": -8.0, "heart": -12.0, "pant": -9.0, "hurt": -6.0, "sting": -8.0, "squelch": -12.0, "voice": -10.0, "beep": -14.0,
	"click": -8.0, "step_grass": -14.0, "step_leaves": -14.0, "step_gravel": -14.0, "step_wood": -14.0, "step_water": -14.0,
}

var title: Label
var status: Label
var sliders := {} # Name -> HSlider
var dirty := false

func build(box: VBoxContainer) -> void:
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.label_settings = UI.label_settings(UI.fs(32), UI.ACCENT, 6, 1.0)
	box.add_child(title)
	_text(box, "Pegel je Ton in dB, wirkt sofort (Schleifen wie Wind und Feuer hörst du direkt). ▶ spielt den Ton etwa so laut wie im Spiel aus der Nähe. ● = Aufnahme, sonst synthetisch. Speichern schreibt assets/sounds/pegel.cfg.", UI.DIM)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 10)
	box.add_child(bar)
	_button(bar, "Speichern", _save)
	_button(bar, "Gespeicherte laden", _reload)
	_button(bar, "Stopp", func(): Sfx.stop_preview())
	status = _text(box, "", LIGHT_TEAL)
	var names: Array = Sfx.streams.keys()
	var used := {}
	for g in GROUPS:
		var list := []
		for n in g[1]:
			if Sfx.streams.has(n):
				list.append(n)
				used[n] = true
		_group(box, g[0], list)
	var rest := []
	for n in names:
		if not used.has(n):
			rest.append(n)
	rest.sort()
	_group(box, "Sonstige", rest)
	_update_title()

func _group(box: VBoxContainer, head: String, list: Array) -> void:
	if list.is_empty():
		return
	var h := Label.new()
	h.text = head
	h.add_theme_font_size_override("font_size", UI.fs(24))
	h.add_theme_color_override("font_color", UI.ACCENT)
	box.add_child(h)
	for n in list:
		_row(box, n)

func _row(box: VBoxContainer, sname: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var l := Label.new()
	l.text = ("● " if Sfx.rec.has(sname) else "   ") + str(NAMES.get(sname, sname))
	l.tooltip_text = sname
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.custom_minimum_size = Vector2(300, 0)
	l.clip_text = true
	l.add_theme_font_size_override("font_size", UI.fs(16))
	l.add_theme_color_override("font_color", UI.PAPER if Sfx.rec.has(sname) else UI.DIM)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = MIN_DB
	s.max_value = MAX_DB
	s.step = 0.5
	s.value = Sfx.trim(sname)
	s.custom_minimum_size = Vector2(320, 0)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var v := Label.new()
	v.custom_minimum_size = Vector2(90, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", UI.fs(16))
	row.add_child(v)
	var show := func(db: float):
		v.text = "%+.1f dB" % db if absf(db) > 0.01 else "0 dB"
		v.add_theme_color_override("font_color", UI.ORANGE if db > 0.01 else (LIGHT_TEAL if db < -0.01 else UI.DIM))
	show.call(s.value)
	s.value_changed.connect(func(db: float):
		Sfx.set_level(sname, db)
		show.call(db)
		dirty = true
		_update_title())
	_small(_button(row, "▶", func(): Sfx.preview(sname, float(BASE.get(sname, -6.0)))))
	_small(_button(row, "0", func(): s.value = 0.0))
	sliders[sname] = s

func _button(parent: Container, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE # Pfeiltasten bewegen nicht die Regler daneben
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

## kleine Knöpfe in den Zeilen (die Menü-Knöpfe sind für eine lange Liste zu hoch)
func _small(b: Button) -> void:
	b.custom_minimum_size = Vector2(44, 0)
	b.add_theme_font_size_override("font_size", UI.fs(16))
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := UI.box(Color(0.2, 0.23, 0.3) if st == "hover" else (Color(0.1, 0.12, 0.16) if st == "pressed" else Color(0.14, 0.16, 0.21)), UI.INK, 0, 2, 2, 3.0)
		b.add_theme_stylebox_override(st, sb)

func _text(box: VBoxContainer, t: String, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", UI.fs(16))
	l.add_theme_color_override("font_color", col)
	box.add_child(l)
	return l

func _update_title() -> void:
	title.text = "Ton-Mischpult" + (" *" if dirty else "")

func _save() -> void:
	var err: Error = Sfx.save_levels()
	if err == OK:
		dirty = false
		status.text = "Gespeichert: " + ProjectSettings.globalize_path(Sfx.LEVELS_FILE)
	else:
		status.text = "Speichern fehlgeschlagen (%s) – im exportierten Spiel ist res:// schreibgeschützt" % error_string(err)
	_update_title()

func _reload() -> void:
	Sfx.load_levels()
	for n in sliders:
		var db := Sfx.trim(n)
		sliders[n].set_value_no_signal(db)
		sliders[n].value_changed.emit(db) # Anzeige + laufende Töne
	dirty = false
	status.text = "Gespeicherte Pegel geladen"
	_update_title()
