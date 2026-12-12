extends Node
## Plattform-Schicht (Autoload "Platform"): Steam über GodotSteam, falls vorhanden – sonst läuft alles ohne Steam.
## Erfolge werden hier aus dem Spielzustand abgeleitet (ein Mal pro Sekunde geprüft) und lokal gemerkt,
## damit sie auch ohne Steam nicht doppelt gemeldet werden. Demo-Build: Export mit Feature-Tag "demo".

const ACH := {
	"NOTEBOOK": ["Jagdnotizen", "Hunting notes", "Lies Edwins Notizbuch in der Hütte.", "Read Edwin's notebook in the hut."],
	"FIRST_PHOTO": ["Beweisstück", "Exhibit A", "Sichere deinen ersten Beweis mit der Kamera.", "Secure your first piece of evidence with the camera."],
	"TRAIL_CAM": ["Erwischt", "Caught on camera", "Eine Wildkamera fotografiert das Biest.", "A trail camera photographs the Beast."],
	"ALL_PAGES": ["Edwins Strecke", "Edwin's route", "Finde alle 7 Tagebuchseiten.", "Find all 7 diary pages."],
	"REMAINS": ["Heimgekehrt", "Brought home", "Finde, was von Edwin übrig ist.", "Find what is left of Edwin."],
	"NEST": ["Kein Ort zum Heilen", "Nowhere to heal", "Brenne das Nest des Biests nieder.", "Burn down the Beast's nest."],
	"STAND": ["Hochsitz", "High seat", "Klettere auf einen Hochsitz.", "Climb a hunting stand."],
	"NIGHTS_3": ["Drei Nächte", "Three nights", "Überlebe drei Nächte im Schattentann.", "Survive three nights in the Schattentann."],
	"ESCAPE": ["Ausgeflogen", "Airlifted", "Entkomme mit dem Hubschrauber.", "Escape by helicopter."],
	"KILL": ["Das Biest", "The Beast", "Erlege das Biest.", "Bring down the Beast."],
	"NIGHTMARE": ["Albtraum", "Nightmare", "Gewinne auf der Schwierigkeit Albtraum.", "Win on Nightmare difficulty."],
}
const ACH_PATH := "user://achievements.cfg"

var steam: Object = null
var steam_ok := false
var demo := false
var unlocked := {}
var _t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	demo = OS.has_feature("demo") or (OS.is_debug_build() and "--demo" in OS.get_cmdline_user_args())
	var cf := ConfigFile.new()
	if cf.load(ACH_PATH) == OK:
		for k in cf.get_section_keys("a"):
			unlocked[k] = true
	if Engine.has_singleton("Steam"):
		steam = Engine.get_singleton("Steam")
		var r = steam.call("steamInitEx") if steam.has_method("steamInitEx") else steam.call("steamInit")
		var status := int(r.get("status", 1)) if r is Dictionary else (0 if r else 1)
		steam_ok = status == 0
		print("Steam: ", "verbunden" if steam_ok else "nicht verfügbar (%s)" % str(r))
		if steam_ok and not demo and unlocked.size() > 0: # ohne Steam erreichte Erfolge nachreichen
			for id in unlocked:
				steam.call("setAchievement", id)
			steam.call("storeStats")
		if steam_ok and steam.has_method("getCurrentGameLanguage") and not FileAccess.file_exists(G.SETTINGS_PATH):
			# erste Sprache nach Steam-Einstellung
			G.lang = "de" if str(steam.call("getCurrentGameLanguage")) == "german" else "en"
			G.settings["lang"] = G.lang

func _process(dt: float) -> void:
	if steam_ok:
		steam.call("run_callbacks")
	_t -= dt
	if _t > 0.0 or not G.running:
		return
	_t = 1.0
	if G.read_hut: unlock("NOTEBOOK")
	if G.evidence > 0: unlock("FIRST_PHOTO")
	if G.progress and G.progress.cam_creature: unlock("TRAIL_CAM")
	if G.story and G.story.found.size() >= 7: unlock("ALL_PAGES")
	if G.story and G.story.remains_found: unlock("REMAINS")
	if G.hunt and G.hunt.nest_burned: unlock("NEST")
	if G.player and G.player.elevated: unlock("STAND")
	if G.nights >= 3 and G.day >= 4: unlock("NIGHTS_3")
	_presence()

func on_end(kind: String) -> void:
	if kind == "escape": unlock("ESCAPE")
	if kind == "kill": unlock("KILL")
	if kind in ["escape", "kill"] and G.diff == "albtraum": unlock("NIGHTMARE")

func unlock(id: String) -> void:
	if unlocked.has(id) or demo or (OS.is_debug_build() and "--selftest" in str(OS.get_cmdline_user_args())) or (is_instance_valid(G.dev) and G.dev.on): # Entwicklermodus: keine Erfolge
		return
	unlocked[id] = true
	var cf := ConfigFile.new()
	cf.load(ACH_PATH)
	cf.set_value("a", id, true)
	cf.save(ACH_PATH)
	if steam_ok:
		steam.call("setAchievement", id)
		steam.call("storeStats")
	else:
		var a: Array = ACH[id]
		G.note(G.L("Erfolg: %s – %s" % [a[0], a[2]], "Achievement: %s – %s" % [a[1], a[3]]), 6)

var _last_presence := ""
func _presence() -> void:
	if not steam_ok or not steam.has_method("setRichPresence"):
		return
	var p := G.L("Tag %d · %s · %d Beweise", "Day %d · %s · %d evidence") % [G.day, G.fmt_time(fmod(G.time, 24.0)), G.evidence]
	if p != _last_presence:
		_last_presence = p
		steam.call("setRichPresence", "steam_display", "#Status")
		steam.call("setRichPresence", "status", p)
