extends RefCounted
## Oberfläche (HUD + Menüs) im Retro-Stil: eckige Kästen mit dünnem Rand, Farben aus der Retro-Palette (look.gd),
## harter Schlagschatten, Pixelschrift Pixel Operator (CC0) ohne Glättung in Vielfachen von 16 px (fs()).
## Nur statische Helfer, per preload.

const PIXEL_FONT := "res://assets/fonts/PixelOperator.ttf"
const PIXEL_FONT_BOLD := "res://assets/fonts/PixelOperator-Bold.ttf"
const PIXEL_SIZE := 16 # Pixel Operator ist für 16 px gebaut; andere Größen machen ungleich breite Pixel

const INK := Color(0.02, 0.025, 0.035) # Ränder, Schatten
const PAPER := Color(0.9, 0.91, 0.88) # helle Schrift
const DIM := Color(0.55, 0.59, 0.6)
const ACCENT := Color(0.88, 0.72, 0.3) # Ocker (Auswahl, Überschriften)
const ORANGE := Color(0.8, 0.42, 0.15)
const RED := Color(0.6, 0.16, 0.1)
const TEAL := Color(0.18, 0.46, 0.46)
const CARD := Color(0.04, 0.05, 0.07, 0.82) # halbtransparente HUD-Karte

static var _fonts := {}

## Schriftgröße auf Vielfache von 16 px gerundet (Pixelschrift bleibt scharf); alle Größen in HUD/Menü hierüber
static func fs(size: int) -> int:
	return maxi(PIXEL_SIZE, roundi(size / float(PIXEL_SIZE)) * PIXEL_SIZE)

## Pixelschrift ohne Glättung (normal/fett); fehlt die Datei, die Standardschrift ohne Glättung
static func _pixel(bold: bool) -> Font:
	var key := "px_b" if bold else "px"
	if _fonts.has(key):
		return _fonts[key]
	var path := PIXEL_FONT_BOLD if bold else PIXEL_FONT
	var f: FontFile = null
	if ResourceLoader.exists(path):
		f = (load(path) as FontFile).duplicate()
	elif ThemeDB.fallback_font is FontFile:
		f = (ThemeDB.fallback_font as FontFile).duplicate()
	if f == null:
		return ThemeDB.fallback_font
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.generate_mipmaps = false
	# Pixel Operator hat keine Symbole (✓ ○ ● ▲ ☾ ✉ → …): Windows-Symbolschrift ungeglättet als Ersatz
	var sym := SystemFont.new()
	sym.font_names = PackedStringArray(["Segoe UI Symbol", "Segoe UI Emoji", "DejaVu Sans", "Noto Sans Symbols 2", "Noto Sans Symbols"])
	sym.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	sym.hinting = TextServer.HINTING_NONE
	sym.allow_system_fallback = true
	f.fallbacks = [sym]
	_fonts[key] = f
	return f

## Schrift: ab weight 0.7 fett
static func font(weight := 0.55) -> Font:
	return _pixel(weight >= 0.7)

## Schrift für Gedanken (gerade: schräg würde die Pixelschrift ausfransen)
static func font_italic() -> Font:
	return _pixel(false)

## Eckiger Kasten mit dünnem Rand; bw/bottom werden auf 2 px begrenzt, der Innenabstand gleicht das aus
## (Kastengröße bleibt wie bei dickem Rand, damit nichts verrutscht). radius wird ignoriert.
static func box(bg: Color, border := INK, _radius := 0, bw := 3, bottom := 3, pad := 10.0) -> StyleBoxFlat:
	pad += (bw - mini(bw, 2)) + (bottom - mini(bottom, 2)) * 0.5
	bw = mini(bw, 2)
	bottom = mini(bottom, 2)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.border_width_bottom = bw + bottom
	sb.content_margin_left = pad + 4.0
	sb.content_margin_right = pad + 4.0
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6 + bottom
	sb.anti_aliasing = false
	return sb

## Schrift mit dünner Kontur und hartem Schlagschatten
static func label_settings(size: int, col := PAPER, outline := 6, weight := 0.55) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font = font(weight)
	ls.font_size = fs(size)
	ls.font_color = col
	ls.outline_size = mini(outline, 2)
	ls.outline_color = INK
	ls.shadow_color = INK
	ls.shadow_offset = Vector2(2, 2)
	ls.shadow_size = 0
	return ls

## Thema für Menüs: große Knöpfe, Hover ocker mit dunkler Schrift
## Fokusrahmen (Gamepad/Tastatur-Navigation): ockerfarbener Rand um das gewählte Element
static func focus_box() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = ACCENT
	f.set_border_width_all(3)
	f.expand_margin_left = 3
	f.expand_margin_right = 3
	f.expand_margin_top = 3
	f.expand_margin_bottom = 3
	return f

## Reglergriff: eckiger Block mit dunklem Rand und hellem Streifen oben (2-px-Raster)
static func _grabber(col: Color) -> ImageTexture:
	var img := Image.create(12, 22, false, Image.FORMAT_RGBA8)
	img.fill(INK)
	img.fill_rect(Rect2i(2, 2, 8, 16), col)
	img.fill_rect(Rect2i(2, 2, 8, 2), col.lightened(0.4))
	img.fill_rect(Rect2i(2, 16, 8, 2), col.darkened(0.35))
	img.fill_rect(Rect2i(0, 20, 12, 2), Color(0, 0, 0, 0.45)) # Schlagschatten
	return ImageTexture.create_from_image(img)

## Schalter: Spur mit eckigem Schieber (aus: links, grau; an: rechts, ocker auf türkis)
static func _switch(on: bool) -> ImageTexture:
	var img := Image.create(40, 20, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, 2, 40, 16), INK)
	img.fill_rect(Rect2i(2, 4, 36, 12), TEAL if on else Color(0.08, 0.09, 0.12))
	var x := 20 if on else 0
	img.fill_rect(Rect2i(x, 0, 20, 20), INK)
	var kc := ACCENT if on else DIM
	img.fill_rect(Rect2i(x + 2, 2, 16, 16), kc)
	img.fill_rect(Rect2i(x + 2, 2, 16, 2), kc.lightened(0.4))
	img.fill_rect(Rect2i(x + 2, 16, 16, 2), kc.darkened(0.35))
	return ImageTexture.create_from_image(img)

static func menu_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(0.55)
	t.default_font_size = fs(21)
	var normal := box(Color(0.15, 0.18, 0.24, 0.95), INK, 16, 3, 5, 12.0)
	var hover := box(ACCENT, INK, 16, 3, 5, 12.0)
	var pressed := box(ORANGE, INK, 16, 3, 1, 12.0)
	pressed.content_margin_top += 4.0
	var dis := box(Color(0.12, 0.13, 0.16, 0.6), Color(0.05, 0.05, 0.07, 0.6), 16, 3, 5, 12.0)
	for ty in ["Button", "OptionButton", "CheckButton"]:
		t.set_stylebox("normal", ty, normal)
		t.set_stylebox("hover", ty, hover)
		t.set_stylebox("pressed", ty, pressed)
		t.set_stylebox("hover_pressed", ty, hover)
		t.set_stylebox("focus", ty, focus_box())
		t.set_stylebox("disabled", ty, dis)
		t.set_color("font_color", ty, PAPER)
		t.set_color("font_hover_color", ty, INK)
		t.set_color("font_pressed_color", ty, INK)
		t.set_color("font_hover_pressed_color", ty, INK)
		t.set_color("font_focus_color", ty, PAPER)
		t.set_color("font_disabled_color", ty, Color(0.55, 0.55, 0.55))
		t.set_color("font_outline_color", ty, INK)
		t.set_constant("outline_size", ty, 0)
	# Schalter: Zustand zeigt der Schieber, daher eingeschaltet wie normal; etwas flacher als Knöpfe
	var cb := box(Color(0.15, 0.18, 0.24, 0.95), INK, 14, 3, 3, 8.0)
	var cbh := box(ACCENT, INK, 14, 3, 3, 8.0)
	for ty in ["CheckButton", "OptionButton"]:
		t.set_stylebox("normal", ty, cb)
		t.set_stylebox("pressed", ty, cb)
		t.set_stylebox("hover", ty, cbh)
		t.set_stylebox("hover_pressed", ty, cbh)
		t.set_color("font_pressed_color", ty, PAPER)
	t.set_color("font_color", "Label", PAPER)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 5)
	# Schieberegler: Spur, Griffbereich türkis
	var track := box(Color(0.08, 0.09, 0.12), INK, 8, 2, 0, 0.0)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	var fill := box(TEAL, INK, 8, 2, 0, 0.0)
	fill.content_margin_top = 5
	fill.content_margin_bottom = 5
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	# Griff und Schalter als Pixelgrafik (statt der runden Godot-Standardgriffe)
	t.set_icon("grabber", "HSlider", _grabber(ACCENT))
	t.set_icon("grabber_highlight", "HSlider", _grabber(ORANGE))
	t.set_icon("grabber_disabled", "HSlider", _grabber(DIM))
	t.set_stylebox("focus", "HSlider", focus_box())
	t.set_icon("checked", "CheckButton", _switch(true))
	t.set_icon("unchecked", "CheckButton", _switch(false))
	t.set_icon("checked_disabled", "CheckButton", _switch(true))
	t.set_icon("unchecked_disabled", "CheckButton", _switch(false))
	# Rollbalken: schmale Spur, ockerfarbener Griff
	var sbt := box(Color(0.05, 0.06, 0.08, 0.8), Color(0, 0, 0, 0), 6, 0, 0, 0.0)
	sbt.content_margin_left = 5
	sbt.content_margin_right = 5
	t.set_stylebox("scroll", "VScrollBar", sbt)
	var gr := box(ACCENT, INK, 6, 2, 0, 0.0)
	t.set_stylebox("grabber", "VScrollBar", gr)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(ORANGE, INK, 6, 2, 0, 0.0))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ORANGE, INK, 6, 2, 0, 0.0))
	# Auswahlliste
	var pop := box(Color(0.13, 0.15, 0.2, 0.98), INK, 12, 3, 3, 8.0)
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_stylebox("hover", "PopupMenu", box(ACCENT, INK, 8, 0, 0, 6.0))
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_font_size("font_size", "PopupMenu", fs(19))
	return t
