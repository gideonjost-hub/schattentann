extends Node
## Das Biest lernt aus den Gewohnheiten des Spielers (G.habits). Was man immer gleich macht, wirkt irgendwann schlechter:
## Fallen neben Ködern löst es mit einem Stein aus, unter dem Hochsitz lauert es, dem Bauwagen steigt es aufs Dach …
## Jede Gewohnheit hat Punkte; Stufe 1 ab 1, Stufe 2 ab 2,5. Wer eine Nacht darauf verzichtet, lässt es wieder verlernen.
## Der Jäger merkt es (ein Gedanke je Stufe) und schreibt es ins Tagebuch („Was es gelernt hat“).

const KINDS := ["trap", "stand", "cabin", "lamp", "flare", "tins"]
const STEP := [1.0, 2.5]
const FORGET := 0.7 # je Nacht ohne diese Gewohnheit

var pts := {}
var used := {} # in dieser Nacht genutzt
var told := {}
var stand_use := {} # Hochsitz-Index -> Sekunden bei Nacht
var _night := 0
var _say := [] # wartende Gedanken

func _ready() -> void:
	G.habits = self
	for k in KINDS:
		pts[k] = 0.0
	_night = G.nights

func level(k: String) -> int:
	var p: float = pts.get(k, 0.0)
	return 2 if p >= STEP[1] else (1 if p >= STEP[0] else 0)

func learn(k: String, amount: float) -> void:
	var was := level(k)
	pts[k] = minf(4.0, float(pts[k]) + amount * float(G.D.get("learn", 1.0)))
	used[k] = true
	var now := level(k)
	if now > was and not told.has("%s%d" % [k, now]):
		told["%s%d" % [k, now]] = true
		_say.append(k + str(now))

func _process(dt: float) -> void:
	if not G.running or G.paused or G.creature == null or not G.creature.alive:
		return
	if G.nights != _night:
		for k in KINDS:
			if not used.has(k) and G.nights > _night:
				pts[k] = maxf(0.0, float(pts[k]) - FORGET)
		_night = G.nights
		used.clear()
	var pl = G.player
	if G.night_factor() > 0.5 and not (G.flow and G.flow.scripted()):
		if pl.elevated:
			var st: Dictionary = G.hunt.on_stand()
			if not st.is_empty() and not st.get("solid", false):
				learn("stand", dt / 150.0)
				var i: int = G.hunt.stands.find(st)
				stand_use[i] = float(stand_use.get(i, 0.0)) + dt
		elif pl.in_cabin and G.creature.distance_to_player() < 220.0:
			learn("cabin", dt / 280.0)
		if G.creature.lamp_shows():
			learn("lamp", dt / 330.0)
	if not _say.is_empty() and not G.hud.say_busy() and pl.hp > 0.0 and not G.creature.state in ["charge", "bluff", "stalk", "throw", "freeze"]:
		G.hud.say(thought(_say.pop_front()))

func thought(k: String) -> String:
	match k:
		"trap1": return G.L("Es weiß jetzt, wie ein Fangeisen aussieht. Neben einem Köder wird es danach suchen.", "It knows what a leg-hold trap looks like now. Next to bait, it's going to look for one.")
		"trap2": return G.L("Kein Fangeisen am Köder wird es noch erwischen. Auf einem Wechsel vielleicht, wo es nichts erwartet.", "No trap at a bait will catch it anymore. On a trail maybe, where it isn't expecting one.")
		"stand1": return G.L("Ich sitze zu oft da oben. Unten riecht es nach ihm.", "I sit up there too often. It smells of it down below.")
		"stand2": return G.L("Es kennt meinen Hochsitz. Ich sollte mir die Streben ansehen, bevor ich wieder hochklettere.", "It knows my stand. I should check the struts before I climb up again.")
		"cabin1": return G.L("Es hat begriffen, dass ich nachts im Wagen hocke.", "It has figured out that I sit in the trailer at night.")
		"cabin2": return G.L("Der Wagen ist kein Versteck mehr. Es weiß genau, wo ich schlafe.", "The trailer isn't a hiding place anymore. It knows exactly where I sleep.")
		"lamp1": return G.L("Es achtet auf die Lampe. Das Licht findet es schneller als mich.", "It's watching for the lamp. It finds the light faster than it finds me.")
		"lamp2": return G.L("Das Licht blendet es nicht mehr. Es kneift die Augen zu und wartet.", "The light doesn't blind it anymore. It squints and waits.")
		"flare1": return G.L("Die Fackel hat es weniger gestört als beim letzten Mal.", "The flare bothered it less than last time.")
		"flare2": return G.L("Es wartet einfach am Rand, bis die Fackel ausgeht.", "It just waits at the edge until the flare burns out.")
		"tins1": return G.L("Die Dosen haben nicht gescheppert. Aber die Spur führt genau über die Schnur.", "The cans didn't rattle. But the tracks go right across the string.")
		"tins2": return G.L("Es steigt über die Schnüre. Ich muss sie woanders spannen.", "It steps over the strings. I need to put them somewhere else.")
	return ""

const TEXT := {
	"trap": [["Fangeisen neben Ködern sucht es und löst sie mit einem Stein aus. Auf Wechseln, ohne Köder, rechnet es nicht damit.", "It looks for traps next to bait and springs them with a stone. On game trails, without bait, it doesn't expect them."]],
	"stand": [["Es lauert unter dem Hochsitz, bis ich herunterkomme.", "It lurks below the hunting stand until I come down."], ["Es lauert unter dem Hochsitz und lockert die Streben. Vor dem Hochklettern flicken.", "It lurks below the stand and loosens the struts. Patch them before climbing."]],
	"cabin": [["Nachts steigt es aufs Dach vom Bauwagen und wartet, ob ich herauskomme.", "At night it climbs onto the trailer roof and waits for me to come out."]],
	"lamp": [["Es sieht das Licht meiner Lampe von noch weiter her.", "It sees the light of my lamp from even farther away."], ["Es sieht die Lampe von weit her und weicht dem Licht nicht mehr aus.", "It sees the lamp from far away and no longer shies from the light."]],
	"flare": [["Leuchtfackeln halten es nur noch auf kurze Entfernung ab.", "Flares only keep it away at short range now."]],
	"tins": [["Es steigt manchmal über meine Dosenschnüre.", "It sometimes steps over my can strings."]],
}

func journal_text() -> String:
	var t := ""
	for k in KINDS:
		var l := level(k)
		if l > 0:
			var a: Array = TEXT[k]
			t += "– " + G.Lp(a[mini(l, a.size()) - 1]) + "\n"
	if t == "":
		return ""
	return "[b]%s[/b]\n%s[color=#888]%s[/color]\n" % [G.L("Was es gelernt hat", "What it has learned"), t, G.L("Lasse ich eine Nacht davon ab, vergisst es wieder ein Stück.", "If I leave it alone for a night, it forgets some of it.")]

## Hochsitz, dessen Streben es heute Nacht lockert (Stufe 2): der meistgenutzte
func favourite_stand() -> Dictionary:
	var best := -1
	for i in stand_use:
		if best < 0 or stand_use[i] > stand_use[best]:
			best = i
	return G.hunt.stands[best] if best >= 0 and best < G.hunt.stands.size() else {}

func to_save() -> Dictionary:
	var weak := []
	for i in G.hunt.stands.size():
		if G.hunt.stands[i].get("weak", false):
			weak.append(i)
	return {"pts": pts, "used": used, "told": told, "stand_use": stand_use, "night": _night, "weak": weak}

func from_save(d: Dictionary) -> void:
	for k in KINDS:
		pts[k] = float(d.get("pts", {}).get(k, 0.0))
	used = d.get("used", {})
	told = d.get("told", {})
	_night = int(d.get("night", G.nights))
	for k in d.get("stand_use", {}):
		stand_use[int(k)] = float(d["stand_use"][k])
	for i in d.get("weak", []):
		if int(i) < G.hunt.stands.size():
			G.hunt.stands[int(i)]["weak"] = true
