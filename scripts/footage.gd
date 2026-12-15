extends CanvasLayer
## Titelbildschirm im Found-Footage-Stil (Varianten zum Vergleichen, Einstellung "title_style"):
## 0 klassisch (ohne diese Ebene), 1 VHS-Camcorder, 2 Nachtsicht-Camcorder, 3 Wildkamera, 4 16-mm-Film.
## Liegt über dem Bildfilter (paint.gdshader) und unter dem Menü: zuerst der Bildeffekt (shaders/footage.gdshader),
## darüber scharfe Kamera-Einblendungen (REC, Zeitstempel, Akku, Sucherecken …). Szene je Variante: main._title_scene.

const UI := preload("res://scripts/ui_style.gd")
const NAMES := [["Klassisch", "Classic"], ["VHS-Camcorder", "VHS camcorder"], ["Nachtsicht", "Night vision"], ["Wildkamera", "Trail camera"], ["16-mm-Film", "16 mm film"]]
const COUNT := 5

const OSD := Color(0.96, 0.96, 0.92)
const NV := Color(0.62, 1.0, 0.62)
const FILM := Color(0.96, 0.9, 0.76)
const REC_RED := Color(0.92, 0.12, 0.08)

var style := 0
var _rect: ColorRect
var _mat: ShaderMaterial
var root: Control
var _t := 0.0
var _clock: Label # Uhrzeit, läuft mit
var _counter: Label # Bandzähler / Bildnummer
var _blink: Array[CanvasItem] = []
var _holes: Array[Control] = [] # Filmperforation
var _sec0 := 0.0

static func style_name(i: int) -> String:
	return G.L(NAMES[i][0], NAMES[i][1])

func _ready() -> void:
	layer = 1
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/footage.gdshader")
	_rect.material = _mat
	add_child(_rect)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	visible = false

## Variante aufbauen (0 = aus)
func show_style(s: int) -> void:
	style = s
	for c in root.get_children():
		c.queue_free()
	_blink.clear()
	_holes.clear()
	_clock = null
	_counter = null
	visible = s > 0
	_mat.set_shader_parameter("mode", s)
	root.size = get_viewport().get_visible_rect().size # verankerte Einblendungen brauchen die Bildgröße schon beim Aufbau
	_sec0 = fmod(G.time, 24.0) * 3600.0
	match s:
		1: _vhs()
		2: _nightvision()
		3: _trailcam()
		4: _film()

func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	var vs := get_viewport().get_visible_rect().size
	if root.size != vs:
		root.size = vs
	_mat.set_shader_parameter("time", _t)
	var on := fmod(_t, 1.0) < 0.6
	for b in _blink:
		b.visible = on
	if _clock:
		_clock.text = _time_text(_sec0 + _t)
	if _counter:
		match style:
			1: _counter.text = "0:%02d:%02d" % [int(_t / 60.0 + 47) % 60, int(_t + 12) % 60]
			3: _counter.text = "#%04d" % (147 + int(_t / 4.0))
	for i in _holes.size(): # Film läuft: Perforation wandert nach unten
		var h := _holes[i]
		var vh := get_viewport().get_visible_rect().size.y
		h.position.y = fmod(i * 96.0 + _t * 180.0, vh + 96.0) - 48.0

func _time_text(sec: float) -> String:
	var s := int(sec) % 86400
	return "%02d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]

# ---------------- Bausteine ----------------
func _label(text: String, size: int, col: Color, anchor: int, off: Vector2, outline := 4) -> Label:
	var l := Label.new()
	l.text = text
	var ls := UI.label_settings(size, col, outline, 0.55)
	ls.shadow_offset = Vector2(2, 2)
	ls.shadow_color = Color(0, 0, 0, 0.7)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	l.set_anchors_and_offsets_preset(anchor)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN if anchor in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT] else Control.GROW_DIRECTION_END
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN if anchor in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT] else Control.GROW_DIRECTION_END
	l.position += off
	return l

func _box(col: Color, anchor: int, pos: Vector2, size: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(r)
	r.set_anchors_and_offsets_preset(anchor)
	r.position += pos
	r.size = size
	return r

## Akku-Symbol aus Kästen (Rand, Pol, Balken); der letzte Balken blinkt
func _battery(col: Color, anchor: int, pos: Vector2, bars := 2) -> void:
	_box(col, anchor, pos, Vector2(44, 4))
	_box(col, anchor, pos + Vector2(0, 18), Vector2(44, 4))
	_box(col, anchor, pos, Vector2(4, 22))
	_box(col, anchor, pos + Vector2(40, 0), Vector2(4, 22))
	_box(col, anchor, pos + Vector2(44, 6), Vector2(5, 10))
	for i in bars:
		var b := _box(col, anchor, pos + Vector2(8 + i * 11, 7), Vector2(8, 8))
		if i == bars - 1:
			_blink.append(b)

## Sucherecken (L-Formen) im Abstand m vom Rand
func _brackets(col: Color, m: float, len := 46.0, w := 4.0) -> void:
	for c in [[Control.PRESET_TOP_LEFT, 1, 1], [Control.PRESET_TOP_RIGHT, -1, 1], [Control.PRESET_BOTTOM_LEFT, 1, -1], [Control.PRESET_BOTTOM_RIGHT, -1, -1]]:
		var a: int = c[0]
		var sx: float = c[1]
		var sy: float = c[2]
		var o := Vector2(m if sx > 0 else -m - len, m if sy > 0 else -m - w)
		_box(col, a, o, Vector2(len, w))
		var o2 := Vector2(m if sx > 0 else -m - w, m if sy > 0 else -m - len)
		_box(col, a, o2, Vector2(w, len))

func _date(year: int) -> String:
	return G.L("14. OKT. %d" % year, "OCT. 14 %d" % year)

# ---------------- Varianten ----------------
func _vhs() -> void:
	var dot := _box(REC_RED, Control.PRESET_TOP_LEFT, Vector2(48, 44), Vector2(18, 18))
	_blink.append(dot)
	_label("REC", 32, OSD, Control.PRESET_TOP_LEFT, Vector2(76, 34))
	_label("SP", 32, OSD, Control.PRESET_TOP_RIGHT, Vector2(-150, 34))
	_battery(OSD, Control.PRESET_TOP_RIGHT, Vector2(-100, 40))
	_counter = _label("0:47:12", 32, OSD, Control.PRESET_BOTTOM_LEFT, Vector2(48, -44))
	_label(_date(1998), 32, OSD, Control.PRESET_BOTTOM_RIGHT, Vector2(-48, -84))
	_clock = _label("", 32, OSD, Control.PRESET_BOTTOM_RIGHT, Vector2(-48, -44))

func _nightvision() -> void:
	_brackets(NV, 34.0)
	var dot := _box(REC_RED, Control.PRESET_TOP_LEFT, Vector2(64, 62), Vector2(14, 14))
	_blink.append(dot)
	_label("REC", 32, NV, Control.PRESET_TOP_LEFT, Vector2(86, 52))
	_label("NIGHTSHOT", 32, NV, Control.PRESET_TOP_LEFT, Vector2(64, 92))
	_battery(NV, Control.PRESET_TOP_RIGHT, Vector2(-112, 58), 1)
	# Zoom-Leiste oben in der Mitte: W ▮▮▮▯▯ T
	_label("W", 32, NV, Control.PRESET_CENTER_TOP, Vector2(-120, 52))
	_label("T", 32, NV, Control.PRESET_CENTER_TOP, Vector2(106, 52))
	for i in 10:
		var r := _box(NV if i < 6 else NV * Color(1, 1, 1, 0.3), Control.PRESET_CENTER_TOP, Vector2(-96 + i * 20, 64), Vector2(14, 10))
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Mitte: kleines Fadenkreuz
	_box(NV * Color(1, 1, 1, 0.7), Control.PRESET_CENTER, Vector2(-14, -1), Vector2(28, 2))
	_box(NV * Color(1, 1, 1, 0.7), Control.PRESET_CENTER, Vector2(-1, -14), Vector2(2, 28))
	_label("AF", 32, NV, Control.PRESET_BOTTOM_LEFT, Vector2(64, -62))
	_clock = _label("", 32, NV, Control.PRESET_BOTTOM_RIGHT, Vector2(-64, -62))

func _trailcam() -> void:
	# Infoleiste unten wie bei einer Wildkamera: Kamera, Temperatur, Mond, Datum, Uhrzeit
	var bar := _box(Color(0, 0, 0, 0.92), Control.PRESET_BOTTOM_WIDE, Vector2(0, -44), Vector2(0, 44))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -44
	bar.offset_bottom = 0
	_label("CAM-03", 32, OSD, Control.PRESET_BOTTOM_LEFT, Vector2(20, -6), 0)
	_label("-3°C  ◑", 32, OSD, Control.PRESET_CENTER_BOTTOM, Vector2(-60, -6), 0)
	_label("10/14/2026", 32, OSD, Control.PRESET_BOTTOM_RIGHT, Vector2(-170, -6), 0)
	_clock = _label("", 32, OSD, Control.PRESET_BOTTOM_RIGHT, Vector2(-20, -6), 0)
	_label("MOTION", 32, OSD, Control.PRESET_TOP_LEFT, Vector2(20, 16))
	_counter = _label("#0147", 32, OSD, Control.PRESET_TOP_RIGHT, Vector2(-20, 16))

func _film() -> void:
	# Perforation am linken Rand (schwarzer Streifen, helle Löcher wandern mit dem Film)
	var strip := _box(Color(0.02, 0.015, 0.01), Control.PRESET_LEFT_WIDE, Vector2.ZERO, Vector2(46, 0))
	strip.offset_right = 46
	for i in 16:
		var h := ColorRect.new()
		h.color = Color(0.85, 0.8, 0.68, 0.9)
		h.size = Vector2(22, 34)
		h.position = Vector2(12, i * 96.0)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(h)
		_holes.append(h)
	_label(G.L("ROLLE 2   AUFNAHME 14", "REEL 2   TAKE 14"), 32, FILM, Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -36), 0)

# ---------------- Menü im Stil der Variante ----------------
func card_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.0)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	if style == 3: # Wildkamera: Einstellungsmenü der Kamera, schwarzer Kasten
		sb.bg_color = Color(0, 0, 0, 0.78)
		sb.border_color = OSD
		sb.set_border_width_all(2)
	return sb

func text_col() -> Color:
	return {2: NV, 4: FILM}.get(style, OSD)

func menu_theme() -> Theme:
	var t := UI.menu_theme()
	var col := text_col()
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 6
	empty.content_margin_right = 6
	empty.content_margin_top = 4
	empty.content_margin_bottom = 4
	var hover := StyleBoxFlat.new()
	hover.content_margin_left = 6
	hover.content_margin_right = 6
	hover.content_margin_top = 4
	hover.content_margin_bottom = 4
	var hover_font := Color(0, 0, 0)
	match style:
		1: # VHS: Auswahl als blauer Balken wie im Menü eines Videorekorders
			hover.bg_color = Color(0.12, 0.2, 0.75, 0.85)
			hover_font = OSD
		2:
			hover.bg_color = Color(NV.r, NV.g, NV.b, 0.22)
			hover_font = Color(0.85, 1.0, 0.85)
		3:
			hover.bg_color = OSD
			hover_font = Color(0, 0, 0)
		4:
			hover.bg_color = Color(0, 0, 0, 0.0)
			hover_font = Color(1.0, 0.98, 0.9)
	for ty in ["Button"]:
		t.set_stylebox("normal", ty, empty)
		t.set_stylebox("hover", ty, hover)
		t.set_stylebox("pressed", ty, hover)
		t.set_stylebox("hover_pressed", ty, hover)
		t.set_stylebox("focus", ty, StyleBoxEmpty.new())
		t.set_stylebox("disabled", ty, empty)
		t.set_color("font_color", ty, col)
		t.set_color("font_focus_color", ty, col)
		t.set_color("font_hover_color", ty, hover_font)
		t.set_color("font_pressed_color", ty, hover_font)
		t.set_color("font_hover_pressed_color", ty, hover_font)
		t.set_color("font_outline_color", ty, Color(0, 0, 0))
		t.set_constant("outline_size", ty, 0 if style == 3 else 4)
	t.set_color("font_color", "Label", col)
	return t

## Knopf im Kamera-Stil: linksbündig, Markierung vor dem gewählten Eintrag
func decorate(b: Button) -> void:
	var base := b.text
	var mark: String = {1: "▶ ", 2: "▶ ", 3: "▸ ", 4: "— "}.get(style, "> ")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if style != 4 else HORIZONTAL_ALIGNMENT_CENTER
	b.text = "   " + base if style != 4 else base
	var on := func(): b.text = mark + base if style != 4 else "— " + base + " —"
	var off := func(): b.text = "   " + base if style != 4 else base
	b.mouse_entered.connect(on)
	b.focus_entered.connect(on)
	b.mouse_exited.connect(func(): if not b.has_focus(): off.call())
	b.focus_exited.connect(off)

## Titelzeile der Variante (Name des Spiels, darunter eine Zeile wie auf einem Bandetikett)
func title_labels(box: VBoxContainer, demo: bool) -> void:
	var col := text_col()
	var t := Label.new()
	t.text = "SCHATTENTANN" + (" – DEMO" if demo else "")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if style == 4 else HORIZONTAL_ALIGNMENT_LEFT
	var ls := UI.label_settings(64, col, 0 if style == 3 else 10, 1.0)
	ls.shadow_offset = Vector2(4, 4)
	ls.shadow_color = Color(0, 0, 0, 0.75)
	t.label_settings = ls
	box.add_child(t)
	var sub := Label.new()
	sub.text = {
		1: G.L("BAND 3 VON 7  ·  NICHT ÜBERSPIELEN", "TAPE 3 OF 7  ·  DO NOT RECORD OVER"),
		2: G.L("LETZTE AUFNAHME VON E. K.", "LAST RECORDING OF E. K."),
		3: G.L("BEWEGUNG ERKANNT  ·  3 BILDER", "MOTION DETECTED  ·  3 IMAGES"),
		4: G.L("UNBEARBEITET  ·  NICHT VERÖFFENTLICHT", "UNEDITED  ·  NOT FOR RELEASE"),
	}.get(style, "")
	sub.horizontal_alignment = t.horizontal_alignment
	var ss := UI.label_settings(16, col * Color(1, 1, 1, 0.85), 0 if style == 3 else 4, 0.55)
	sub.label_settings = ss
	box.add_child(sub)
