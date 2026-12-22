extends Node
## Globaler Spielzustand + Konfiguration (Autoload "G"). Entspricht state.js/util.js der Three.js-Version.

# ---------- Konfiguration ----------
const SIZE := 800.0
const HALF := 400.0
const SEG := 256
const WATER := -1.5
const CAMP := Vector2(-60, 170)
const LAKE := Vector3(110, 30, 62) # x, z, r
const HUT := Vector2(-225, -165)
const SECONDS_PER_HOUR := 40.0 # 16 Minuten pro Spieltag
const CAMP_SAFE_R := 30.0
const START_TIME := 8.0 # Ankunft am Morgen
const SUNRISE := 6.0
const SUNSET := 19.5
## Mögliche Höhlen: in jedem neuen Spiel liegt das Nest an einem anderen dieser Plätze (pick_lair, gespeichert als "lair").
## Alle vier haben dieselben Felsenkreise und Lichtungen (props, forest) – die Felsen allein verraten die Höhle nicht.
var LAIR_SPOTS := [
	{"x": 238.0, "z": -238.0, "dir": ["Nordosten", "the northeast"]},
	{"x": 0.0, "z": -322.0, "dir": ["Norden", "the north"]},
	{"x": 326.0, "z": 8.0, "dir": ["Osten", "the east"]},
	{"x": 292.0, "z": 188.0, "dir": ["Südosten", "the southeast"]},
]
## Verlassene Orte (places.gd): x, z, freier Radius (Wald, Gras, Felsen halten Abstand, Gelände eingeebnet)
const PLACES := {"turm": Vector3(100, -180, 9), "wrack": Vector3(-165, 48, 6), "zelte": Vector3(20, -62, 9), "holz": Vector3(-180, 138, 12), "bild": Vector3(215, -25, 6)}
var lair := {"x": 238.0, "z": -238.0, "index": 0}

## Schwierigkeitsgrade: Schaden an dir, Leben der Kreatur, Feuerverbrauch, Versatz der Beweis-Schwellen, Angriffspause,
## night_lag: Mindestphase = Nächte − night_lag (Wanderer erreicht Phase 3 erst nach 5 Nächten, Albtraum nach 3)
var DIFFS := {
	"wanderer": {"name": ["Wanderer", "Hiker"], "desc": ["Mehr Luft zum Erkunden: weniger Schaden, Feuer hält länger, es wird später aggressiv.", "More room to explore: less damage, the fire lasts longer, it gets aggressive later."], "dmg": 0.65, "hp": 0.8, "fire": 0.8, "phase": 5, "cool": 1.3, "night_lag": 2, "learn": 0.7},
	"jaeger": {"name": ["Jäger", "Hunter"], "desc": ["So ist es gedacht.", "The way it is meant to be played."], "dmg": 1.0, "hp": 1.0, "fire": 1.0, "phase": 0, "cool": 1.0, "night_lag": 1, "learn": 1.0},
	"albtraum": {"name": ["Albtraum", "Nightmare"], "desc": ["Es trifft härter, hält mehr aus und wird früher wütend. Das Feuer frisst Holz.", "It hits harder, takes more punishment and gets angry sooner. The fire eats wood."], "dmg": 1.35, "hp": 1.25, "fire": 1.2, "phase": -3, "cool": 0.75, "night_lag": 0, "learn": 1.4},
}

# ---------- Sprache ----------
var lang := "de"
func L(de: String, en: String) -> String:
	return keys_in(en if lang == "en" else de)
func Lp(pair: Array) -> String:
	return keys_in(pair[1] if lang == "en" else pair[0])

# ---------- Einstellungen ----------
const SETTINGS_PATH := "user://settings.cfg"
## Grafikwerte (scripts/look.gd, Look.V), gesetzt in main._ready
var look := {}
var settings := {"sens": 1.0, "fov": 72.0, "invert_y": false, "captions": true, "quality": "mittel", "lang": "de", "fullscreen": false,
	"vol_master": 0.45, "vol_amb": 0.7, "vol_sfx": 0.7, "dev": false, "keys": {}, "ui_scale": 0, "brightness": 1.0, "vsync": true, "show_fps": false, "cap_default_on": true,
	"hud_classic": false,
	}

# ---------- Systeme (werden von main.gd gesetzt) ----------
var main: Node3D
var player: Node3D
var creature: Node3D
var camp: Node3D
var sky: Node
var hud: CanvasLayer
var world: Node3D
var items: Node
var clues: Node
var progress: Node
var story: Node
var events: Node
var weather: Node
var wildlife: Node
var hunt: Node
var places: Node # verlassene Orte (places.gd)
var senses: Node # Wind, Geruch, Deckung, Atem (senses.gd)
var habits: Node # was das Biest vom Spieler lernt (habits.gd)
var menu: Node
var runlog: Node
var dev: Node # Entwicklermodus (devmode.gd)
var flow: Node # Story-Regie (story_flow.gd)
var perf := {} # Messung (--bench): Name -> [Summe µs, Max µs, Anzahl]
var perf_on := false # nur bei --bench messen

func perf_add(k: String, us: int) -> void:
	if not perf_on:
		return
	var p: Array = perf.get(k, [0, 0, 0, []])
	if us > 4000:
		p[3].append("%d:%.0fms" % [Engine.get_process_frames(), us / 1000.0])
	perf[k] = [p[0] + us, maxi(p[1], us), p[2] + 1, p[3]]

# ---------- Zustand ----------
var time := START_TIME
var day := 1
var nights := 0
var clock := 0.0 # Sekunden Spielzeit (pausiert mit dem Spiel)
var running := false
var over := false
var paused := false
var overlay := "" # "map" | "journal" | "read" | "radio" | "monitor" | ""
var evidence := 0
var evidence_log: Array = [] # {text, points, time}
var placed: Array = [] # platzierte Objekte (Wildkamera, Falle, Köder)
var crate_ready_day := 1
var read_hut := false
var stats := {"shots": 0, "hits": 0, "photos": 0, "sightings": 0}
var diff := "jaeger"
var D: Dictionary
var seed_value := 777
var marks: Array = []
var bearings: Array = []
var hut_ammo_taken := false

signal note_posted(text: String, secs: float, important: bool)
signal evidence_added(text: String, points: int)

func _ready() -> void:
	D = DIFFS["jaeger"]
	load_settings()
	lang = settings["lang"]
	_setup_input()

## Entwicklermodus und Test-Optionen (--shot, --selftest, --story …) nur im Editor und in Debug-Exporten
func dev_allowed() -> bool:
	return OS.is_debug_build()

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("s", k, settings[k])
		if not cf.has_section_key("s", "cap_default_on"): # Untertitel sind seit 12.12. Standard: alte Einstellungen einmal umstellen
			settings["captions"] = true

func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("s", k, settings[k])
	cf.save(SETTINGS_PATH)

# ---------- Steuerung (Tastatur, Maus, Gamepad) ----------
## Standardbelegung; die erste Taste lässt sich in den Einstellungen ändern (settings["keys"]: Aktion → physischer Tastencode)
const KEY_DEFAULTS := {
	"move_fwd": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT], "crouch": [KEY_C], "jump": [KEY_SPACE], "flashlight": [KEY_F], "use": [KEY_E],
	"map": [KEY_M], "journal": [KEY_TAB], "reload": [KEY_R], "prev_item": [KEY_Q], "next_item": [], "night_vision": [KEY_N],
	"pause": [KEY_ESCAPE], "dev": [KEY_F9], "heli": [KEY_H], "skip": [KEY_ENTER, KEY_KP_ENTER],
	"slot_1": [KEY_1], "slot_2": [KEY_2], "slot_3": [KEY_3], "slot_4": [KEY_4], "slot_5": [KEY_5],
	"slot_6": [KEY_6], "slot_7": [KEY_7], "slot_8": [KEY_8], "slot_9": [KEY_9], "slot_10": [KEY_0],
}
## Gamepad: Zahl = Knopf (JOY_BUTTON_*), [Achse, Richtung] = Stick/Schulter-Trigger
const PAD_DEFAULTS := {
	"move_fwd": [JOY_AXIS_LEFT_Y, -1], "move_back": [JOY_AXIS_LEFT_Y, 1], "move_left": [JOY_AXIS_LEFT_X, -1], "move_right": [JOY_AXIS_LEFT_X, 1],
	"look_up": [JOY_AXIS_RIGHT_Y, -1], "look_down": [JOY_AXIS_RIGHT_Y, 1], "look_left": [JOY_AXIS_RIGHT_X, -1], "look_right": [JOY_AXIS_RIGHT_X, 1],
	"aim": [JOY_AXIS_TRIGGER_LEFT, 1], "fire": [JOY_AXIS_TRIGGER_RIGHT, 1],
	"jump": JOY_BUTTON_A, "crouch": JOY_BUTTON_B, "reload": JOY_BUTTON_X, "use": JOY_BUTTON_Y,
	"prev_item": JOY_BUTTON_LEFT_SHOULDER, "next_item": JOY_BUTTON_RIGHT_SHOULDER, "sprint": JOY_BUTTON_LEFT_STICK,
	"flashlight": JOY_BUTTON_RIGHT_STICK, "pause": JOY_BUTTON_START, "journal": JOY_BUTTON_BACK,
	"map": JOY_BUTTON_DPAD_UP, "night_vision": JOY_BUTTON_DPAD_DOWN, "heli": JOY_BUTTON_DPAD_LEFT, "skip": JOY_BUTTON_DPAD_RIGHT,
}
## In den Einstellungen änderbar (Reihenfolge = Liste im Menü)
const REBINDABLE := [
	["move_fwd", ["Vorwärts", "Forward"]], ["move_back", ["Rückwärts", "Back"]], ["move_left", ["Links", "Left"]], ["move_right", ["Rechts", "Right"]],
	["sprint", ["Rennen", "Sprint"]], ["crouch", ["Ducken", "Crouch"]], ["jump", ["Springen", "Jump"]], ["use", ["Benutzen", "Use"]],
	["flashlight", ["Taschenlampe", "Flashlight"]], ["reload", ["Nachladen / Melden", "Reload / report"]], ["prev_item", ["Letzte Ausrüstung", "Last item"]],
	["map", ["Karte", "Map"]], ["journal", ["Tagebuch", "Journal"]], ["night_vision", ["Nachtsicht", "Night vision"]],
	["heli", ["Hubschrauber rufen", "Call helicopter"]], ["skip", ["Gespräch überspringen", "Skip dialogue"]],
]
## zuletzt benutztes Gerät: Tastennamen in Texten zeigen dann Gamepad-Knöpfe
var pad_active := false
var _key_tokens := {} # "[E]" → "[E]" bzw. "[Y]"; neu gebaut, wenn sich Belegung oder Gerät ändern
var _key_lang := ""
var _key_re: RegEx

func _setup_input() -> void:
	var custom: Dictionary = settings.get("keys", {})
	var acts: Array = KEY_DEFAULTS.keys()
	for a in ["fire", "aim", "look_up", "look_down", "look_left", "look_right"]:
		acts.append(a)
	for a in acts:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.25)
		InputMap.action_erase_events(a)
		var ks: Array = KEY_DEFAULTS.get(a, []).duplicate()
		if custom.has(a) and int(custom[a]) > 0:
			ks.erase(int(custom[a]))
			if ks.is_empty():
				ks.append(int(custom[a]))
			else:
				ks[0] = int(custom[a])
		for k in ks:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
		if PAD_DEFAULTS.has(a):
			var pd = PAD_DEFAULTS[a]
			if pd is Array:
				var jm := InputEventJoypadMotion.new()
				jm.axis = pd[0]
				jm.axis_value = float(pd[1])
				InputMap.action_add_event(a, jm)
			else:
				var jb := InputEventJoypadButton.new()
				jb.button_index = pd
				InputMap.action_add_event(a, jb)
	for pair in [["fire", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		var mb := InputEventMouseButton.new()
		mb.button_index = pair[1]
		InputMap.action_add_event(pair[0], mb)
	_key_tokens.clear()

## Taste neu belegen (physischer Code). Hat eine andere änderbare Aktion sie als erste Taste, werden die beiden getauscht.
## Gehört sie zu einer festen Aktion (Ausrüstungsplätze, Pause …) oder ist sie eine Zweittaste (Pfeile, Ziffernblock-Eingabe),
## wird abgelehnt (false) – sonst löste ein Druck zwei Aktionen aus.
func rebind(action: String, keycode: int) -> bool:
	var primary := {}
	for r in REBINDABLE:
		primary[r[0]] = key_code(r[0])
	for a in InputMap.get_actions():
		if a == action or str(a).begins_with("ui_"):
			continue
		for ev in InputMap.action_get_events(a):
			if ev is InputEventKey and ev.physical_keycode == keycode and not (primary.has(a) and primary[a] == keycode):
				return false
	var custom: Dictionary = settings.get("keys", {})
	for r in REBINDABLE:
		var other: String = r[0]
		if other != action and key_code(other) == keycode:
			custom[other] = key_code(action) # tauschen statt doppelt belegen
	custom[action] = keycode
	settings["keys"] = custom
	_setup_input()
	return true

func reset_keys() -> void:
	settings["keys"] = {}
	_setup_input()

## aktuelle (erste) Taste einer Aktion
func key_code(action: String) -> int:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return ev.physical_keycode
	return 0

const PAD_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_START: "Start",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_DPAD_UP: "Kreuz hoch|D-pad up", JOY_BUTTON_DPAD_DOWN: "Kreuz runter|D-pad down",
	JOY_BUTTON_DPAD_LEFT: "Kreuz links|D-pad left", JOY_BUTTON_DPAD_RIGHT: "Kreuz rechts|D-pad right"}

## Name der Taste/des Knopfs für eine Aktion (für Texte und das Menü)
func key_name(action: String, pad := pad_active) -> String:
	if pad and PAD_DEFAULTS.has(action):
		var pd = PAD_DEFAULTS[action]
		if pd is Array:
			match int(pd[0]):
				JOY_AXIS_TRIGGER_LEFT: return "LT"
				JOY_AXIS_TRIGGER_RIGHT: return "RT"
				JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y: return L("linker Stick", "left stick")
				_: return L("rechter Stick", "right stick")
		var pn: String = PAD_NAMES.get(pd, "?")
		return pn.get_slice("|", 1) if lang == "en" and "|" in pn else pn.get_slice("|", 0)
	if action == "fire":
		return L("linke Maustaste", "left mouse button")
	if action == "aim":
		return L("rechte Maustaste", "right mouse button")
	var k := key_code(action)
	if k == 0:
		return "–"
	match k:
		KEY_SHIFT: return L("Umschalt", "Shift")
		KEY_CTRL: return L("Strg", "Ctrl")
		KEY_SPACE: return L("Leertaste", "Space")
		KEY_ESCAPE: return "Esc"
		KEY_ENTER: return L("Eingabe", "Enter")
		KEY_TAB: return "Tab"
	if DisplayServer.get_name() == "headless": # kein Tastaturlayout (Fehlermeldung je Aufruf)
		return OS.get_keycode_string(k)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(k))

## Tastennamen in Texten: „[E]“, „[Tab]“, „[2]“ … stehen für Aktionen und zeigen die aktuelle Belegung
const KEY_TOKENS := {"E": "use", "F": "flashlight", "R": "reload", "M": "map", "N": "night_vision", "H": "heli", "C": "crouch", "Shift": "sprint", "Leertaste": "jump", "Space": "jump",
	"Q": "prev_item", "Tab": "journal", "1": "slot_1", "2": "slot_2", "3": "slot_3", "4": "slot_4", "5": "slot_5", "6": "slot_6",
	"7": "slot_7", "8": "slot_8", "9": "slot_9", "0": "slot_10", "rechte Maustaste": "aim", "right mouse button": "aim",
	"linke Maustaste": "fire", "left mouse button": "fire"}
func keys_in(text: String) -> String:
	if not "[" in text:
		return text
	if _key_tokens.is_empty() or _key_lang != lang: # Namen wie „Leertaste“ hängen von der Sprache ab
		_key_tokens.clear()
		_key_lang = lang
		for t in KEY_TOKENS:
			var a: String = KEY_TOKENS[t]
			# Ausrüstungsplätze haben am Gamepad keinen eigenen Knopf (LB/RB blättern): dann Tastenname lassen
			_key_tokens["[" + t + "]"] = "[" + key_name(a, pad_active and PAD_DEFAULTS.has(a)) + "]"
	# ein Durchgang (nacheinander ersetzen würde nach einem Tausch E↔R das Ersetzte zurücktauschen)
	if _key_re == null:
		var alts := PackedStringArray()
		for t in KEY_TOKENS:
			alts.append(t)
		_key_re = RegEx.create_from_string("\\[(" + "|".join(alts) + ")\\]")
	var out := ""
	var last := 0
	for m in _key_re.search_all(text):
		out += text.substr(last, m.get_start() - last) + str(_key_tokens.get(m.get_string(), m.get_string()))
		last = m.get_end()
	return out + text.substr(last)

func set_pad_active(on: bool) -> void:
	if on != pad_active:
		pad_active = on
		_key_tokens.clear()

# ---------- Zeit ----------
## 0 = Tag, 1 = tiefe Nacht. Abenddämmerung 19:00–22:00, Morgen 4:30–6:30
func night_factor() -> float:
	var t := fmod(time, 24.0)
	if t >= 12.0:
		return smoothstep(19.0, 22.0, t)
	return 1.0 - smoothstep(4.5, 6.5, t)

## Tag 1 der Story läuft langsamer (64 statt 40 s je Spielstunde bis 18 Uhr) – sonst blieb für Camp, Jagd und Hütte kaum Zeit
func clock_rate() -> float:
	if flow != null and flow.scripted() and day <= 1 and fmod(time, 24.0) < 18.0:
		return 1.0 / 1.6
	return 1.0

func advance_time(dt: float) -> void:
	var prev := time
	time += dt / SECONDS_PER_HOUR
	var pt := fmod(prev, 24.0)
	var nt := fmod(time, 24.0)
	if pt < 21.0 and nt >= 21.0:
		nights += 1
		if flow != null and flow.scripted():
			return
		note(L("Die erste Nacht bricht herein. Bleib in der Nähe des Feuers – oder geh auf die Jagd.", "The first night falls. Stay near the fire – or go hunting.") if nights == 1 else L("Nacht %d. Der Wald wird still.", "Night %d. The forest goes quiet.") % nights, 7, true)
	if pt < 6.0 and nt >= 6.0:
		day += 1
		if flow != null and flow.scripted():
			return
		note(L("Tag %d. Die Sonne geht auf. Die Kiste im Camp ist wieder gefüllt.", "Day %d. The sun rises. The crate at camp has been refilled.") % day, 7)

func note(text: String, secs := 5.0, important := false) -> void:
	note_posted.emit(text, secs, important)

func add_evidence(text: String, points: int) -> void:
	evidence += points
	evidence_log.append({"text": text, "points": points, "time": time})
	evidence_added.emit(text, points)
	note("+%d %s – %s" % [points, L("Beweis", "evidence"), text], 6, true)

func set_difficulty(key: String) -> void:
	diff = key if DIFFS.has(key) else "jaeger"
	D = DIFFS[diff]

# ---------- Hilfen ----------
static func fmt_time(h: float) -> String:
	var hh := int(floor(h)) % 24
	var mm := int(floor(fmod(h, 1.0) * 60.0))
	return "%02d:%02d" % [hh, mm]

func compass_name(yaw_deg: float) -> String:
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"] if lang == "en" else ["N", "NO", "O", "SO", "S", "SW", "W", "NW"]
	return names[int(round(fposmod(yaw_deg, 360.0) / 45.0)) % 8]

static func angle_diff(a: float, b: float) -> float:
	return wrapf(b - a, -PI, PI)

func near_place(x: float, z: float, extra := 0.0) -> bool:
	for id in PLACES:
		var p: Vector3 = PLACES[id]
		if absf(x - p.x) < p.z + extra and absf(z - p.y) < p.z + extra and Vector2(x - p.x, z - p.y).length() < p.z + extra:
			return true
	return false

## Höhlenplatz festlegen (−1 = zufällig); wirkt beim nächsten Aufbau der Welt
func pick_lair(i := -1) -> void:
	i = randi() % LAIR_SPOTS.size() if i < 0 else clampi(i, 0, LAIR_SPOTS.size() - 1)
	lair = {"x": LAIR_SPOTS[i]["x"], "z": LAIR_SPOTS[i]["z"], "index": i}

func lair_dir() -> String:
	return Lp(LAIR_SPOTS[lair["index"]]["dir"])

## Regenschutz: unsichtbarer Kasten, in dem Regentropfen (weather.gd, GPU-Partikel mit Kollision) verschwinden.
## Unter Dächern einsetzen (Bauwagen, Hütte, Hochsitz, Höhle); pos/size lokal zu parent.
static func rain_shelter(parent: Node3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var c := GPUParticlesCollisionBox3D.new()
	c.size = size
	c.position = pos
	c.rotation = rot
	parent.add_child(c)

# ---------- Neues Spiel / Laden ----------
var pending_load := {} # wird nach dem Neuaufbau der Szene angewendet (save.gd)
var skip_title := false # nach "Neues Spiel": direkt starten

func reset_state() -> void:
	time = START_TIME
	day = 1
	nights = 0
	clock = 0.0
	running = false
	over = false
	paused = false
	overlay = ""
	evidence = 0
	evidence_log = []
	placed = []
	crate_ready_day = 1
	read_hut = false
	stats = {"shots": 0, "hits": 0, "photos": 0, "sightings": 0}
	marks = []
	bearings = []
	hut_ammo_taken = false
