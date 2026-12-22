extends Control
## Schriftzug auf dem Titel: Pixelbuchstaben, aus deren Fuß Fichten wachsen; dazwischen blinzeln ab und zu zwei Augen.

const UI := preload("res://scripts/ui_style.gd")
const SIZE := 96 # Vielfaches von 16: ein Schriftpixel = SIZE/16
const PX := 6
const GROUND := 41 # Zeile (zu 3 px), auf der die Bäume stehen
const WORD := "SCHATTENTANN"
var _firs: Array = [] # [x, breite, höhe] in Pixeln des Rasters
var _t := 0.0
var _eyes := 1.5 # läuft, solange die Augen offen sind
var _next := 2.5
var _eye_x := 60

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var f := UI.font(1.0)
	var w := f.get_string_size(WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
	custom_minimum_size = Vector2(w + 32, 126)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var x := 6
	while x * 3 < w + 10:
		var h := r.randi_range(9, 18)
		_firs.append([x, h])
		x += r.randi_range(4, 9)

func _process(dt: float) -> void:
	_t += dt
	_next -= dt
	if _next < 0.0:
		_eyes = 1.6
		_next = randf_range(5.0, 12.0)
		_eye_x = randi_range(8, int(custom_minimum_size.x / PX) - 12)
		queue_redraw()
	if _eyes > 0.0:
		_eyes -= dt
		queue_redraw()

func _px(x: int, y: int, w: int, h: int, col: Color) -> void:
	draw_rect(Rect2(x * PX, y * PX, w * PX, h * PX), col)

func _draw() -> void:
	var f := UI.font(1.0)
	for t in _firs: # Raster PX/2: feinere Bäume unter den großen Buchstaben
		var x: int = t[0]
		var h: int = t[1]
		var col := Color(0.12, 0.17, 0.15) if (x + h) % 2 == 0 else Color(0.18, 0.25, 0.21)
		for i in h: # Etagen: nach unten breiter, am Etagenende eingezogen; unten zwei Zeilen Stamm
			var hw := 0 if i >= h - 2 else (i % 4) + int(i / 4.0)
			draw_rect(Rect2((x - hw) * 3, (GROUND - h + i) * 3, (hw * 2 + 1) * 3, 3), col)
	draw_string(f, Vector2(16 + PX, 84 + PX), WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(0.02, 0.03, 0.03))
	draw_string(f, Vector2(16, 84), WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, UI.PAPER)
	if _eyes > 0.0 and not (_eyes > 0.75 and _eyes < 0.85):
		var c := Color(1.0, 0.86, 0.5)
		_px(_eye_x, 17, 1, 1, c)
		_px(_eye_x + 3, 17, 1, 1, c)
