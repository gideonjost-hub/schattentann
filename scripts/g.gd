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
## Höhle: einer von vier Plätzen am Fuß der Berge
var LAIR_SPOTS := [
	{"x": 238.0, "z": -238.0, "dir": ["Nordosten", "the northeast"]},
	{"x": 0.0, "z": -322.0, "dir": ["Norden", "the north"]},
	{"x": 326.0, "z": 8.0, "dir": ["Osten", "the east"]},
	{"x": 292.0, "z": 188.0, "dir": ["Südosten", "the southeast"]},
]
var lair := {"x": 238.0, "z": -238.0, "index": 0}

## Schwierigkeitsgrade: Schaden an dir, Leben der Kreatur, Feuerverbrauch, Versatz der Beweis-Schwellen, Angriffspause,
## night_lag: Mindestphase = Nächte − night_lag (Wanderer erreicht Phase 3 erst nach 5 Nächten, Albtraum nach 3)
var DIFFS := {
	"wanderer": {"name": ["Wanderer", "Hiker"], "desc": ["Mehr Luft zum Erkunden: weniger Schaden, Feuer hält länger, es wird später aggressiv.", "More room to explore: less damage, the fire lasts longer, it gets aggressive later."], "dmg": 0.65, "hp": 0.8, "fire": 0.8, "phase": 5, "cool": 1.3, "night_lag": 2},
	"jaeger": {"name": ["Jäger", "Hunter"], "desc": ["So ist es gedacht.", "The way it is meant to be played."], "dmg": 1.0, "hp": 1.0, "fire": 1.0, "phase": 0, "cool": 1.0, "night_lag": 1},
	"albtraum": {"name": ["Albtraum", "Nightmare"], "desc": ["Es trifft härter, hält mehr aus und wird früher wütend. Das Feuer frisst Holz.", "It hits harder, takes more punishment and gets angry sooner. The fire eats wood."], "dmg": 1.35, "hp": 1.25, "fire": 1.2, "phase": -3, "cool": 0.75, "night_lag": 0},
}

# ---------- Sprache ----------
var lang := "de"
func L(de: String, en: String) -> String:
	return en if lang == "en" else de
func Lp(pair: Array) -> String:
	return pair[1] if lang == "en" else pair[0]

# ---------- Einstellungen ----------
const SETTINGS_PATH := "user://settings.cfg"
## Grafikwerte (scripts/look.gd, Look.V), gesetzt in main._ready
var look := {}
var settings := {"sens": 1.0, "fov": 72.0, "invert_y": false, "captions": false, "quality": "mittel", "lang": "de", "fullscreen": false,
	"vol_master": 0.45, "vol_amb": 0.7, "vol_sfx": 0.7, "dev": false}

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
var save_slot := 1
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

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("s", k, settings[k])

func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("s", k, settings[k])
	cf.save(SETTINGS_PATH)

func _setup_input() -> void:
	var keys := {
		"move_fwd": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "crouch": [KEY_C], "jump": [KEY_SPACE], "flashlight": [KEY_F], "use": [KEY_E],
		"map": [KEY_M], "journal": [KEY_TAB], "reload": [KEY_R], "prev_item": [KEY_Q], "night_vision": [KEY_N],
		"mark": [KEY_P], "pause": [KEY_ESCAPE], "dev": [KEY_F9], "heli": [KEY_H],
	}
	for i in range(1, 10):
		keys["slot_%d" % i] = [KEY_0 + i]
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	for pair in [["fire", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
		var mb := InputEventMouseButton.new()
		mb.button_index = pair[1]
		InputMap.action_add_event(pair[0], mb)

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
