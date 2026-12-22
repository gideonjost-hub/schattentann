extends RefCounted
## Oberfläche (HUD + Menüs), ein Stil: dunkle, eckige Flächen, knochenbleiche Schrift, Bernstein für alles Ausgewählte.
## Menüknöpfe sind reine Textzeilen, die Auswahl bekommt links einen Balken. Pixelschrift Pixel Operator (CC0) ohne
## Glättung in Vielfachen von 16 px (fs()). Nur statische Helfer, per preload.

const PIXEL_FONT := "res://assets/fonts/PixelOperator.ttf"
const PIXEL_FONT_BOLD := "res://assets/fonts/PixelOperator-Bold.ttf"
const PIXEL_SIZE := 16 # Pixel Operator ist für 16 px gebaut; andere Größen machen ungleich breite Pixel

const INK := Color(0.02, 0.025, 0.03) # Ränder, Kontur, Schatten
const PAPER := Color(0.88, 0.87, 0.8) # Schrift
const DIM := Color(0.56, 0.59, 0.55) # Nebentext
const ACCENT := Color(0.93, 0.68, 0.27) # Auswahl, Überschriften (Licht der Lampe)
const ORANGE := Color(0.8, 0.42, 0.15)
const RED := Color(0.66, 0.16, 0.1)
const TEAL := Color(0.18, 0.46, 0.46)
const GOOD := Color(0.6, 0.8, 0.6) # erledigt (Tagebuch)
const CARD := Color(0.03, 0.04, 0.045, 0.8) # HUD-Karte
const EDGE := Color(0.02, 0.025, 0.03, 0.9) # Rand der HUD-Karten
const PANEL := Color(0.045, 0.055, 0.055, 0.97) # Auswahllisten
const JOURNAL := Color(0.055, 0.065, 0.065, 0.97) # Fenster (Tagebuch, Funk)
const JTEXT := Color(0.88, 0.85, 0.76) # Fließtext in Fenstern und am Ende
const WARN := Color(1.0, 0.86, 0.55) # wichtige Meldung
const SEL := ACCENT # Auswahl (Ausrüstung, Tastenkappe)
const SEL_TEXT := INK
const NOTE := Color(0.88, 0.87, 0.8) # Gedanken-Blase
const NOTE_TEXT := INK
const RADIO := Color(0.1, 0.27, 0.26) # Funk-Karte

## Abdunkel-Farbe hinter Menüs
static func scrim(a: float) -> Color:
	return Color(0.015, 0.02, 0.02, a)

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

const TRACK := Color(0.12, 0.14, 0.14)

## Fokusrahmen (Gamepad/Tastatur) für Regler
static func focus_box() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = ACCENT
	f.set_border_width_all(2)
	f.set_expand_margin_all(4)
	return f

## Reglergriff: schmaler eckiger Block
static func _grabber(col: Color) -> ImageTexture:
	var img := Image.create(10, 20, false, Image.FORMAT_RGBA8)
	img.fill(INK)
	img.fill_rect(Rect2i(2, 2, 6, 16), col)
	return ImageTexture.create_from_image(img)

## Schalter: Kästchen, eingeschaltet gefüllt
static func _switch(on: bool, hover := false) -> ImageTexture:
	var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	img.fill(ACCENT if on or hover else DIM)
	img.fill_rect(Rect2i(2, 2, 16, 16), INK)
	if on:
		img.fill_rect(Rect2i(5, 5, 10, 10), ACCENT)
	return ImageTexture.create_from_image(img)

## Zeile im Menü: durchsichtig; ausgewählt mit Balken links und schwachem Schein
static func row_box(on: bool, pad := 7.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.13) if on else Color(0, 0, 0, 0)
	sb.border_color = ACCENT
	sb.border_width_left = 4 if on else 0
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.anti_aliasing = false
	return sb

static func menu_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(0.55)
	t.default_font_size = fs(16)
	for ty in ["Button", "OptionButton", "CheckButton"]:
		for st in ["normal", "disabled"]:
			t.set_stylebox(st, ty, row_box(false))
		for st in ["hover", "pressed", "hover_pressed", "focus"]:
			t.set_stylebox(st, ty, row_box(true))
		t.set_color("font_color", ty, PAPER)
		for st in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "icon_hover_color"]:
			t.set_color(st, ty, ACCENT)
		t.set_color("font_disabled_color", ty, Color(DIM.r, DIM.g, DIM.b, 0.55))
		t.set_color("font_outline_color", ty, INK)
		t.set_constant("outline_size", ty, 2)
		t.set_color("icon_normal_color", ty, PAPER)
	t.set_stylebox("pressed", "CheckButton", row_box(false)) # Zustand zeigt das Kästchen
	t.set_color("font_pressed_color", "CheckButton", PAPER)
	t.set_font_size("font_size", "Button", fs(24)) # Hauptzeilen groß, Einstellungen klein
	t.set_color("font_color", "Label", PAPER)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 2)
	var track := box(TRACK, INK, 0, 0, 0, 0.0)
	var fill := box(DIM, INK, 0, 0, 0, 0.0)
	for sb: StyleBoxFlat in [track, fill]:
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _grabber(PAPER))
	t.set_icon("grabber_highlight", "HSlider", _grabber(ACCENT))
	t.set_icon("grabber_disabled", "HSlider", _grabber(DIM))
	t.set_stylebox("focus", "HSlider", focus_box())
	for d in ["", "_disabled"]:
		t.set_icon("checked" + d, "CheckButton", _switch(true))
		t.set_icon("unchecked" + d, "CheckButton", _switch(false))
	var sbt := box(TRACK, INK, 0, 0, 0, 0.0)
	sbt.content_margin_left = 3
	sbt.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", sbt)
	t.set_stylebox("grabber", "VScrollBar", box(DIM, INK, 0, 0, 0, 0.0))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(ACCENT, INK, 0, 0, 0, 0.0))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ACCENT, INK, 0, 0, 0, 0.0))
	t.set_stylebox("panel", "PopupMenu", box(PANEL, DIM, 0, 2, 0, 8.0))
	t.set_stylebox("hover", "PopupMenu", box(SEL, INK, 0, 0, 0, 6.0))
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_hover_color", "PopupMenu", SEL_TEXT)
	t.set_font_size("font_size", "PopupMenu", fs(16))
	return t
