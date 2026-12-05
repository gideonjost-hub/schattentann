extends RefCounted
## Comic-Oberfläche (HUD + Menüs): dicke Schrift, runde „Bonbon“-Kästen mit dunklem Rand und
## kräftiger Unterkante (wirkt wie ein gedrückter Knopf), warme Akzentfarben. Nur statische Helfer, per preload.

const INK := Color(0.07, 0.07, 0.1) # Ränder, Schatten
const PAPER := Color(0.98, 0.95, 0.86) # helle Schrift
const DIM := Color(0.78, 0.76, 0.7)
const ACCENT := Color(1.0, 0.76, 0.2) # Gelb (Auswahl, Überschriften)
const ORANGE := Color(1.0, 0.5, 0.18)
const RED := Color(0.93, 0.25, 0.22)
const TEAL := Color(0.16, 0.62, 0.66)
const CARD := Color(0.1, 0.12, 0.16, 0.78) # halbtransparente HUD-Karte

static var _fonts := {}

## Standardschrift, kräftig gemacht (gleich auf allen Systemen, keine Zusatzdatei nötig)
static func font(weight := 0.55) -> Font:
	if _fonts.has(weight):
		return _fonts[weight]
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = weight
	fv.spacing_glyph = 1 if weight > 0.7 else 0
	_fonts[weight] = fv
	return fv

## Schräge Schrift für Gedanken
static func font_italic() -> Font:
	if _fonts.has("italic"):
		return _fonts["italic"]
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.35
	fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.22, 1), Vector2.ZERO)
	_fonts["italic"] = fv
	return fv

## Runder Kasten; bottom = dickere Unterkante (Knopf-Look)
static func box(bg: Color, border := INK, radius := 12, bw := 3, bottom := 3, pad := 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.border_width_bottom = bw + bottom
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 6
	sb.content_margin_left = pad + 4.0
	sb.content_margin_right = pad + 4.0
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6 + bottom
	sb.anti_aliasing = true
	return sb

static func label_settings(size: int, col := PAPER, outline := 6, weight := 0.55) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font = font(weight)
	ls.font_size = size
	ls.font_color = col
	ls.outline_size = outline
	ls.outline_color = INK
	ls.shadow_color = Color(0, 0, 0, 0.45)
	ls.shadow_offset = Vector2(0, 2)
	ls.shadow_size = 1
	return ls

## Thema für Menüs: große Bonbon-Knöpfe, Hover gelb mit dunkler Schrift
static func menu_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(0.55)
	t.default_font_size = 21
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
		t.set_stylebox("focus", ty, StyleBoxEmpty.new())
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
	# Schieberegler: dicke runde Spur, gelber Griffbereich
	var track := box(Color(0.08, 0.09, 0.12), INK, 8, 2, 0, 0.0)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	var fill := box(TEAL, INK, 8, 2, 0, 0.0)
	fill.content_margin_top = 5
	fill.content_margin_bottom = 5
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	# Rollbalken: schmale runde Spur, gelber Griff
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
	t.set_font_size("font_size", "PopupMenu", 19)
	return t
