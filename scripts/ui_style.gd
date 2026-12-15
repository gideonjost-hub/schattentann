extends RefCounted
## Oberfläche (HUD + Menüs): eckige Kästen, Pixelschrift Pixel Operator (CC0) ohne Glättung in Vielfachen von 16 px (fs()).
## Umschaltbare Stile (settings["ui_style"], apply() vor dem Aufbau von HUD/Menü): 0 Klassisch, 1 Camcorder
## (Kamera-Einblendung: Schrift frei im Bild), 2 Videorekorder (blaues Bildschirmmenü), 3 Beweisakte (Papier),
## 4 Kameradisplay (LCD). Die Farben unten sind Rollen; apply() belegt sie je Stil. Nur statische Helfer, per preload.

const PIXEL_FONT := "res://assets/fonts/PixelOperator.ttf"
const PIXEL_FONT_BOLD := "res://assets/fonts/PixelOperator-Bold.ttf"
const PIXEL_SIZE := 16 # Pixel Operator ist für 16 px gebaut; andere Größen machen ungleich breite Pixel

const NAMES := [["Klassisch", "Classic"], ["Camcorder", "Camcorder"], ["Videorekorder", "VCR"], ["Beweisakte", "Case file"], ["Kameradisplay", "Camera display"]]
const COUNT := 5
static var style := 0

static var INK := Color(0.02, 0.025, 0.035) # Ränder, Kontur, Schatten
static var PAPER := Color(0.9, 0.91, 0.88) # Schrift auf Karten
static var DIM := Color(0.55, 0.59, 0.6) # Nebentext
static var ACCENT := Color(0.88, 0.72, 0.3) # Auswahl, Überschriften
static var ORANGE := Color(0.8, 0.42, 0.15)
static var RED := Color(0.6, 0.16, 0.1)
static var TEAL := Color(0.18, 0.46, 0.46)
static var GOOD := Color(0.6, 0.8, 0.6) # erledigt (Tagebuch)
static var CARD := Color(0.04, 0.05, 0.07, 0.82) # HUD-Karte
static var EDGE := Color(0.03, 0.03, 0.05, 0.9) # Rand der HUD-Karten
static var PANEL := Color(0.09, 0.1, 0.14, 0.9) # Menükarte
static var PANEL_EDGE := Color(0.02, 0.025, 0.035)
static var JOURNAL := Color(0.1, 0.11, 0.15, 0.96) # Fenster (Tagebuch, Funk)
static var JTEXT := Color(0.9, 0.87, 0.78) # Fließtext in Fenstern und am Ende
static var TITLE := Color(0.88, 0.72, 0.3) # Überschriften im Menü
static var WARN := Color(1.0, 0.86, 0.55) # wichtige Meldung
static var BTN := Color(0.15, 0.18, 0.24, 0.95)
static var SEL := Color(0.88, 0.72, 0.3) # Auswahl (Knopf, Ausrüstung, Tastenkappe)
static var SEL_TEXT := Color(0.02, 0.025, 0.035)
static var PRESS := Color(0.8, 0.42, 0.15)
static var NOTE := Color(0.9, 0.91, 0.88) # Gedanken-Blase
static var NOTE_TEXT := Color(0.02, 0.025, 0.035)
static var RADIO := Color(0.13, 0.35, 0.35) # Funk-Karte
static var SCRIM := Color(0.02, 0.025, 0.02) # Abdunkeln hinter Menüs (Alpha setzt der Aufrufer)
static var OUTLINE := true # Kontur + Schlagschatten an der Schrift (dunkle Schrift auf hellem Grund: aus)
static var DEPTH := true # unterer Rand dicker (Kanten-Look)
static var CAPS := false # Überschriften und Knöpfe in Großbuchstaben
static var MARK := "" # Zeichen vor dem gewählten Knopf
static var LEFT := false # Knöpfe linksbündig
static var HOVER_FILL := true # Auswahl als Fläche (sonst nur Schriftfarbe/Rahmen)
static var SHADOW := true # weicher Schatten unter Menükarte/Fenster

## Stil n setzen (vor dem Aufbau von HUD und Menü)
static func apply(n: int) -> void:
	style = clampi(n, 0, COUNT - 1)
	INK = Color(0.02, 0.025, 0.035); PAPER = Color(0.9, 0.91, 0.88); DIM = Color(0.55, 0.59, 0.6)
	ACCENT = Color(0.88, 0.72, 0.3); ORANGE = Color(0.8, 0.42, 0.15); RED = Color(0.6, 0.16, 0.1)
	TEAL = Color(0.18, 0.46, 0.46); GOOD = Color(0.6, 0.8, 0.6)
	CARD = Color(0.04, 0.05, 0.07, 0.82); EDGE = Color(0.03, 0.03, 0.05, 0.9)
	PANEL = Color(0.09, 0.1, 0.14, 0.9); PANEL_EDGE = INK; JOURNAL = Color(0.1, 0.11, 0.15, 0.96)
	JTEXT = Color(0.9, 0.87, 0.78); TITLE = ACCENT; WARN = Color(1.0, 0.86, 0.55)
	BTN = Color(0.15, 0.18, 0.24, 0.95); SEL = ACCENT; SEL_TEXT = INK; PRESS = ORANGE
	NOTE = PAPER; NOTE_TEXT = INK; RADIO = TEAL.darkened(0.25); SCRIM = Color(0.02, 0.025, 0.02)
	OUTLINE = true; DEPTH = true; CAPS = false; MARK = ""; LEFT = false; HOVER_FILL = true; SHADOW = true
	match style:
		1: # Camcorder: weiße Schrift mit schwarzer Kante frei im Bild, Auswahl gelb mit ▶
			INK = Color(0, 0, 0); PAPER = Color(0.97, 0.97, 0.93); DIM = Color(0.78, 0.78, 0.74)
			ACCENT = Color(1.0, 0.85, 0.28); TITLE = PAPER; WARN = ACCENT; RED = Color(0.9, 0.12, 0.1)
			CARD = Color(0, 0, 0, 0.0); EDGE = Color(0, 0, 0, 0.0)
			PANEL = Color(0, 0, 0, 0.0); PANEL_EDGE = Color(0, 0, 0, 0.0)
			JOURNAL = Color(0, 0, 0, 0.78); JTEXT = PAPER
			BTN = Color(0, 0, 0, 0.0); SEL = Color(0.97, 0.97, 0.93); SEL_TEXT = INK; PRESS = ACCENT
			NOTE = Color(0, 0, 0, 0.0); NOTE_TEXT = PAPER; RADIO = Color(0, 0, 0, 0.0)
			SCRIM = Color(0, 0, 0)
			DEPTH = false; CAPS = true; MARK = "▶ "; LEFT = true; HOVER_FILL = false; SHADOW = false
		2: # Videorekorder: blaue Flächen, weiße Blockschrift, Auswahl weiß hinterlegt
			INK = Color(0.0, 0.03, 0.18); PAPER = Color(0.95, 0.96, 1.0); DIM = Color(0.66, 0.74, 0.98)
			ACCENT = Color(0.45, 0.95, 1.0); TITLE = PAPER; WARN = Color(1.0, 0.92, 0.35)
			TEAL = Color(0.1, 0.5, 0.6); GOOD = Color(0.55, 1.0, 0.6)
			CARD = Color(0.05, 0.13, 0.6, 0.86); EDGE = Color(0, 0, 0, 0.0)
			PANEL = Color(0.05, 0.12, 0.58, 0.97); PANEL_EDGE = Color(0.75, 0.82, 1.0)
			JOURNAL = Color(0.05, 0.12, 0.58, 0.97); JTEXT = PAPER
			BTN = Color(0, 0, 0, 0.0); SEL = PAPER; SEL_TEXT = Color(0.05, 0.12, 0.58); PRESS = ACCENT
			NOTE = Color(0.95, 0.96, 1.0, 0.92); NOTE_TEXT = Color(0.05, 0.12, 0.58); RADIO = Color(0.02, 0.32, 0.42, 0.9)
			SCRIM = Color(0.02, 0.06, 0.35)
			DEPTH = false; CAPS = true; MARK = "▶ "; LEFT = true; SHADOW = false
		3: # Beweisakte: Papier, dunkle Tinte, roter Stempel
			INK = Color(0.2, 0.14, 0.09); PAPER = Color(0.14, 0.1, 0.07); DIM = Color(0.4, 0.33, 0.25)
			ACCENT = Color(0.62, 0.1, 0.06); ORANGE = Color(0.72, 0.32, 0.1); RED = Color(0.6, 0.1, 0.06)
			TEAL = Color(0.2, 0.38, 0.42); GOOD = Color(0.2, 0.42, 0.18)
			CARD = Color(0.88, 0.84, 0.72, 0.95); EDGE = Color(0.42, 0.33, 0.22)
			PANEL = Color(0.87, 0.83, 0.7, 0.98); PANEL_EDGE = Color(0.42, 0.33, 0.22)
			JOURNAL = Color(0.87, 0.83, 0.7, 0.98); JTEXT = PAPER; TITLE = ACCENT; WARN = ACCENT
			BTN = Color(0, 0, 0, 0.0); SEL = ACCENT; SEL_TEXT = Color(0.95, 0.92, 0.82); PRESS = Color(0.45, 0.06, 0.04)
			NOTE = Color(0.97, 0.95, 0.86, 0.96); NOTE_TEXT = PAPER; RADIO = Color(0.8, 0.85, 0.8, 0.95)
			SCRIM = Color(0.06, 0.045, 0.02)
			OUTLINE = false; MARK = "→ "; HOVER_FILL = false
		4: # Kameradisplay: graugrünes LCD, dunkle Segmente, Auswahl invertiert
			INK = Color(0.09, 0.12, 0.08); PAPER = Color(0.09, 0.12, 0.08); DIM = Color(0.3, 0.36, 0.27)
			ACCENT = Color(0.09, 0.12, 0.08); ORANGE = Color(0.25, 0.3, 0.2); RED = Color(0.42, 0.1, 0.06)
			TEAL = Color(0.3, 0.4, 0.3); GOOD = Color(0.09, 0.12, 0.08)
			CARD = Color(0.62, 0.68, 0.55, 0.94); EDGE = INK
			PANEL = Color(0.64, 0.7, 0.57, 0.98); PANEL_EDGE = INK
			JOURNAL = Color(0.64, 0.7, 0.57, 0.98); JTEXT = PAPER; TITLE = PAPER; WARN = RED
			BTN = Color(0, 0, 0, 0.0); SEL = INK; SEL_TEXT = Color(0.66, 0.72, 0.58); PRESS = Color(0.3, 0.36, 0.27)
			NOTE = Color(0.76, 0.8, 0.68, 0.95); NOTE_TEXT = PAPER; RADIO = Color(0.52, 0.6, 0.5, 0.95)
			SCRIM = Color(0.02, 0.03, 0.02)
			OUTLINE = false; DEPTH = false; CAPS = true; MARK = "► "; LEFT = true

static func style_name(n: int) -> String:
	return G.Lp(NAMES[clampi(n, 0, COUNT - 1)])

## Abdunkel-Farbe hinter Menüs
static func scrim(a: float) -> Color:
	return Color(SCRIM.r, SCRIM.g, SCRIM.b, a)

## Text für Überschriften/Knöpfe (Großbuchstaben je nach Stil)
static func cap(t: String) -> String:
	return t.to_upper() if CAPS else t

## Wörter, die je Stil anders heißen (Spielstände als Kassetten, Akten, Dateien …)
static func slot_name(s: int) -> String:
	match style:
		1: return G.L("Letzter Clip", "Last clip") if s == 0 else G.L("Clip %02d", "Clip %02d") % s
		2: return G.L("Band »Zuletzt«", "Tape \"Latest\"") if s == 0 else G.L("Kassette %d", "Tape %d") % s
		3: return G.L("Letzter Eintrag", "Latest entry") if s == 0 else G.L("Akte %d", "File %d") % s
		4: return "AUTO.DAT" if s == 0 else "SPIEL_%02d.DAT" % s
	return G.L("Automatisch", "Autosave") if s == 0 else G.L("Platz %d", "Slot %d") % s

static func word(key: String) -> String:
	var w := {
		"pause": [G.L("Pause", "Paused"), "II PAUSE", G.L("II Standbild", "II Still"), G.L("Pause", "Paused"), "‖ PAUSE"],
		"loading": [G.L("Lädt …", "Loading …"), G.L("● Lädt …", "● Loading …"), G.L("Spur wird gesucht …", "Tracking …"), G.L("Akte wird geholt …", "Fetching file …"), G.L("Lese Karte …", "Reading card …")],
	}
	return w[key][style] if w.has(key) else key

## BBCode-Farben der Texte (Tagebuch, Funk) an den Stil anpassen
static func bb(t: String) -> String:
	if style == 0:
		return t
	var dim := "#" + DIM.to_html(false)
	for c in ["#999", "#888", "#aaa", "#aa9"]:
		t = t.replace("[color=%s]" % c, "[color=%s]" % dim)
	t = t.replace("[color=#e8c870]", "[color=#%s]" % (WARN if style != 4 else PAPER).to_html(false))
	t = t.replace("[color=#ddd]", "[color=#%s]" % JTEXT.to_html(false))
	for c in ["#9c9", "#8a8"]:
		t = t.replace("[color=%s]" % c, "[color=#%s]" % GOOD.to_html(false))
	return t

## Knopf im Stil schmücken: Markierung vor dem gewählten Eintrag, linksbündig
static func decorate(b: Button) -> void:
	if LEFT:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if MARK == "":
		return
	var base := b.text
	var pad := "    " if LEFT else ""
	b.text = pad + base
	var on := func(): b.text = MARK + base
	var off := func(): b.text = pad + base
	b.mouse_entered.connect(on)
	b.focus_entered.connect(on)
	b.mouse_exited.connect(func():
		if not b.has_focus():
			off.call())
	b.focus_exited.connect(off)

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
	if not DEPTH: # flache Stile: kein dicker Unterrand, Größe bleibt
		pad += bottom * 0.5
		bottom = 0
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
	if not OUTLINE: # dunkle Schrift auf hellem Grund: ohne Kontur und Schatten
		ls.outline_size = 0
		ls.shadow_color = Color(0, 0, 0, 0)
	return ls

## Schrift frei im Bild (Tagesstempel, FPS): immer hell mit dunkler Kontur, egal welcher Stil
static func over_settings(size: int, weight := 0.55) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font = font(weight)
	ls.font_size = fs(size)
	ls.font_color = Color(0.95, 0.94, 0.9) if style in [3, 4] else PAPER
	ls.outline_size = 2
	ls.outline_color = Color(0, 0, 0) if style in [3, 4] else INK
	ls.shadow_color = ls.outline_color
	ls.shadow_offset = Vector2(2, 2)
	return ls

## Spur der Regler und Schalter
static func _track() -> Color:
	match style:
		1: return Color(0, 0, 0, 0.55)
		2: return Color(0.02, 0.05, 0.3)
		3, 4: return PANEL.darkened(0.25)
	return Color(0.08, 0.09, 0.12)

static func _fill() -> Color:
	match style:
		1: return PAPER
		2, 3: return ACCENT
		4: return INK
	return TEAL

## Thema für Menüs: große Knöpfe, Hover ocker mit dunkler Schrift
## Fokusrahmen (Gamepad/Tastatur-Navigation): ockerfarbener Rand um das gewählte Element
static func focus_box() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = ACCENT if style != 1 else PAPER
	if style == 1: # Camcorder: Auswahl zeigt schon die Markierung
		f.border_color = Color(0, 0, 0, 0)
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
	img.fill_rect(Rect2i(2, 4, 36, 12), _fill() if on else _track())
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
	var none := Color(0, 0, 0, 0)
	var edge := INK if style == 0 else none # Knöpfe: nur der klassische Stil hat Kästen
	var normal := box(BTN, edge, 16, 3, 5, 12.0)
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	var hover_text := SEL_TEXT
	if HOVER_FILL:
		hover = box(SEL, edge, 16, 3, 5, 12.0)
		pressed = box(PRESS, edge, 16, 3, 1, 12.0)
	else: # Auswahl nur als Schriftfarbe (Camcorder) bzw. roter Rahmen (Akte)
		hover = box(none, ACCENT if style == 3 else none, 16, 3, 5, 12.0)
		pressed = box(none, ACCENT if style == 3 else none, 16, 3, 1, 12.0)
		hover_text = ACCENT
	pressed.content_margin_top += 4.0
	var dis := box(Color(0.12, 0.13, 0.16, 0.6) if style == 0 else none, Color(0.05, 0.05, 0.07, 0.6) if style == 0 else none, 16, 3, 5, 12.0)
	for ty in ["Button", "OptionButton", "CheckButton"]:
		t.set_stylebox("normal", ty, normal)
		t.set_stylebox("hover", ty, hover)
		t.set_stylebox("pressed", ty, pressed)
		t.set_stylebox("hover_pressed", ty, hover)
		t.set_stylebox("focus", ty, focus_box() if style == 0 else hover) # neue Stile: Gamepad-Auswahl sieht aus wie die Maus-Auswahl
		t.set_stylebox("disabled", ty, dis)
		t.set_color("font_color", ty, PAPER)
		t.set_color("font_hover_color", ty, hover_text)
		t.set_color("font_pressed_color", ty, hover_text)
		t.set_color("font_hover_pressed_color", ty, hover_text)
		t.set_color("font_focus_color", ty, PAPER if style == 0 else hover_text)
		t.set_color("font_disabled_color", ty, Color(0.55, 0.55, 0.55) if style == 0 else Color(DIM.r, DIM.g, DIM.b, 0.6))
		t.set_color("font_outline_color", ty, INK)
		t.set_constant("outline_size", ty, 2 if style == 1 else 0) # Camcorder: Schrift frei im Bild braucht Kante
		t.set_color("icon_normal_color", ty, PAPER)
		t.set_color("icon_hover_color", ty, hover_text)
	# Schalter: Zustand zeigt der Schieber, daher eingeschaltet wie normal; etwas flacher als Knöpfe
	var cb := box(BTN, edge, 14, 3, 3, 8.0)
	var cbh := box(SEL, edge, 14, 3, 3, 8.0) if HOVER_FILL else box(none, ACCENT if style == 3 else none, 14, 3, 3, 8.0)
	for ty in ["CheckButton", "OptionButton"]:
		t.set_stylebox("normal", ty, cb)
		t.set_stylebox("pressed", ty, cb)
		t.set_stylebox("hover", ty, cbh)
		t.set_stylebox("hover_pressed", ty, cbh)
		t.set_color("font_pressed_color", ty, PAPER)
	t.set_color("font_color", "Label", PAPER)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 5 if OUTLINE else 0)
	# Schieberegler: Spur, Griffbereich in der Füllfarbe des Stils
	var track := box(_track(), INK if style == 0 else none, 8, 2, 0, 0.0)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	var fill := box(_fill(), INK if style == 0 else none, 8, 2, 0, 0.0)
	fill.content_margin_top = 5
	fill.content_margin_bottom = 5
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	# Griff und Schalter als Pixelgrafik (statt der runden Godot-Standardgriffe)
	t.set_icon("grabber", "HSlider", _grabber(ACCENT if style != 1 else PAPER))
	t.set_icon("grabber_highlight", "HSlider", _grabber(ORANGE if style == 0 else (ACCENT if style == 1 else PRESS)))
	t.set_icon("grabber_disabled", "HSlider", _grabber(DIM))
	t.set_stylebox("focus", "HSlider", focus_box())
	t.set_icon("checked", "CheckButton", _switch(true))
	t.set_icon("unchecked", "CheckButton", _switch(false))
	t.set_icon("checked_disabled", "CheckButton", _switch(true))
	t.set_icon("unchecked_disabled", "CheckButton", _switch(false))
	# Rollbalken: schmale Spur, Griff in der Auswahlfarbe
	var sbt := box(Color(0.05, 0.06, 0.08, 0.8) if style == 0 else _track(), none, 6, 0, 0, 0.0)
	sbt.content_margin_left = 5
	sbt.content_margin_right = 5
	t.set_stylebox("scroll", "VScrollBar", sbt)
	var gr := box(ACCENT if style != 1 else PAPER, INK if style == 0 else none, 6, 2, 0, 0.0)
	t.set_stylebox("grabber", "VScrollBar", gr)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(ORANGE if style == 0 else PRESS, INK if style == 0 else none, 6, 2, 0, 0.0))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ORANGE if style == 0 else PRESS, INK if style == 0 else none, 6, 2, 0, 0.0))
	# Auswahlliste
	var pop := box(Color(0.13, 0.15, 0.2, 0.98) if style == 0 else Color(PANEL.r, PANEL.g, PANEL.b, 0.98) if style != 1 else Color(0, 0, 0, 0.9), INK if style == 0 else PANEL_EDGE, 12, 3, 3, 8.0)
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_stylebox("hover", "PopupMenu", box(SEL, INK if style == 0 else none, 8, 0, 0, 6.0))
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_hover_color", "PopupMenu", SEL_TEXT)
	t.set_font_size("font_size", "PopupMenu", fs(19))
	return t
