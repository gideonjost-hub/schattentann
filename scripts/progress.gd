extends Node3D
## Fortschritt: Beweise per Funkgerät (Bauwagen) melden -> Belohnungsstufen -> Lieferung an die Kiste.
## Nachtsichtgerät [N], Abholung per Hubschrauber [H], Aufgabenliste. Port von progress.js.

const DELIVERY_HOURS := 1.5

var reported := 0
var claimed := {}
var delivered := {}
var pending := {} # {at, goods: Array}
var crate: Array = [] # abholbereite Lieferung
var night_vision := false
var big_caliber := false
var heavy_trap := false
var extract_ready := false
var nv_on := false
var nv_hint := false
var cams_placed := 0
var meat_placed := false
var cam_creature := false
var radio_msg := ""
var heli := {}
var _nv_rect: ColorRect

func _ready() -> void:
	G.progress = self
	var cl := CanvasLayer.new()
	cl.layer = 3
	add_child(cl)
	_nv_rect = ColorRect.new()
	_nv_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_nv_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear;
void fragment() {
	vec3 c = texture(scr, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	l = 1.0 - exp(-l * 9.0);
	float n = fract(sin(dot(SCREEN_UV * 731.0 + TIME, vec2(12.9898, 78.233))) * 43758.5453);
	l += (n - 0.5) * 0.08;
	float v = smoothstep(0.85, 0.35, length((SCREEN_UV - 0.5) * vec2(1.6, 1.0)));
	COLOR = vec4(vec3(0.35, 1.0, 0.4) * l * v, 1.0);
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_nv_rect.material = sm
	_nv_rect.visible = false
	cl.add_child(_nv_rect)

## Stufen nach GEMELDETEN Punkten
func tiers() -> Array:
	return [
		{"at": 5, "name": G.L("Wildkamera-Paket", "Trail camera kit"), "desc": G.L("2 zusätzliche Wildkameras, 15 Patronen, 2 Leuchtfackeln", "2 extra trail cameras, 15 rounds, 2 flares")},
		{"at": 12, "name": G.L("Nachtsicht & Lockruf", "Night vision & lure call"), "desc": G.L("Nachtsichtgerät [N], 2 Lockruf-Lautsprecher [9], 2 Leuchtfackeln", "Night vision goggles [N], 2 lure-call speakers [9], 2 flares")},
		{"at": 20, "name": G.L("Großkaliber & Fangeisen", "Big calibre & leg-hold traps"), "desc": G.L("Großkaliber-Munition (+70 % Schaden), schwere Fangeisen (halten 2,5× länger), +1 Falle", "Big-calibre ammo (+70 % damage), heavy leg-hold traps (hold 2.5× longer), +1 trap")},
		{"at": 35, "name": G.L("Abholung", "Extraction"), "desc": G.L("Hubschrauber fliegt dich bei Morgengrauen mit allen Beweisen aus – im Funkgerät [H] anfordern. Dafür braucht George ein Bild vom Biest selbst", "A helicopter flies you out at dawn with all the evidence – request it on the radio [H]. For that George needs a picture of the Beast itself"), "instant": true},
	]

## Für den Hubschrauber reichen Spuren und Haare nicht: das Biest muss auf einem Bild sein (Kamera oder Wildkamera)
func has_proof() -> bool:
	return cam_creature or G.items.creature_photos > 0

func _give(g: Dictionary) -> void:
	if g.has("pelts"):
		G.items.reserve += g["pelts"] * 6
		return
	match int(g["at"]):
		5:
			G.items.counts["trailcam"] += 2
			G.items.reserve += 15
			G.items.counts["flare"] += 2
		12:
			night_vision = true
			G.items.counts["lure"] += 2
			G.items.counts["flare"] += 2
		20:
			big_caliber = true
			heavy_trap = true
			G.items.counts["trap"] += 1
		35:
			extract_ready = true

func pelt_goods(n: int) -> Dictionary:
	return {"pelts": n, "name": G.L("%d Wolfsfell(e)" % n, "%d wolf pelt(s)" % n), "desc": G.L("%d Patronen" % (n * 6), "%d rounds" % (n * 6))}

## Abholung: nächstes Morgengrauen (5:30), mindestens 5 Spielstunden ab jetzt (sonst ruft man kurz vor Tagesanbruch und wartet nur Sekunden)
func extraction_time() -> float:
	var at := floorf(G.time / 24.0) * 24.0 + 5.5
	while at < G.time + 5.0:
		at += 24.0
	return at

# ---------------- Funkgerät ----------------
func unreported() -> int:
	return maxi(0, G.evidence - reported)

func radio_label() -> String:
	if G.camp and not G.camp.has_power():
		return G.L("Funkgerät (kein Strom)", "Radio (no power)")
	if G.flow and G.flow.radio_label() != "":
		return G.flow.radio_label()
	var u := unreported()
	var p: int = G.items.pelts
	if u > 0 or p > 0:
		var parts_de: Array = []
		var parts_en: Array = []
		if u > 0:
			parts_de.append("%d neue Beweispunkte" % u)
			parts_en.append("%d new evidence points" % u)
		if p > 0:
			parts_de.append("%d Fell(e)" % p)
			parts_en.append("%d pelt(s)" % p)
		return G.L("Funkgerät: %s melden" % " + ".join(parts_de), "Radio: report %s" % " + ".join(parts_en))
	return G.L("Funkgerät (George)", "Radio (George)")

func open_radio() -> void:
	if G.camp and not G.camp.has_power():
		Sfx.play2d("click", -6.0)
		G.hud.say(G.L("Das Funkgerät ist tot. Ohne Strom vom Generator geht hier nichts.", "The radio is dead. Without power from the generator, nothing works.") if not G.camp.cable_cut else G.L("Kein Strom – das Generatorkabel ist herausgerissen. Ich muss es flicken.", "No power – the generator cable has been ripped out. I have to patch it."))
		return
	if G.flow and G.flow.on_radio():
		return
	radio_msg = ""
	G.hud.open_overlay("radio")
	render_radio()
	Sfx.squelch()

func render_radio() -> void:
	var t := "[font_size=24][b]%s[/b][/font_size]\n\n" % G.L("Funkgerät – George", "Radio – George")
	t += "%s: [b]%d[/b] %s · %s: [b]%d[/b] · %s: [b]%d[/b]\n" % [G.L("Gemeldet", "Reported"), reported, G.L("Punkte", "points"), G.L("Neu", "New"), unreported(), G.L("Wolfsfelle", "Wolf pelts"), G.items.pelts]
	for tr in tiers():
		if not claimed.has(tr["at"]):
			if reported >= int(tr["at"]):
				t += G.L("Nächste Stufe: %s – es fehlt ein Bild vom Biest\n" % tr["name"], "Next tier: %s – a picture of the Beast is missing\n" % tr["name"])
			else:
				t += G.L("Nächste Stufe: %s (noch %d Punkte)\n" % [tr["name"], tr["at"] - reported], "Next tier: %s (%d points to go)\n" % [tr["name"], tr["at"] - reported])
			break
	t += "\n"
	for tr in tiers():
		var st := G.L("✓ erhalten", "✓ received") if delivered.has(tr["at"]) else (G.L("unterwegs", "on the way") if claimed.has(tr["at"]) else G.L("ab %d Punkten" % tr["at"], "from %d points" % tr["at"]))
		var col := "#9c9" if delivered.has(tr["at"]) else "#ddd"
		t += "[color=%s][b]%d[/b]  %s – %s[/color]\n      [color=#999]%s[/color]\n" % [col, tr["at"], tr["name"], st, tr["desc"]]
	t += "\n[color=#999]%s[/color]\n" % G.L("Felle: je 6 Patronen. Gemeldete Beweise bleiben dir – du verlierst nichts.", "Pelts: 6 rounds each. Reported evidence stays yours – you lose nothing.")
	if not pending.is_empty():
		t += "[color=#e8c870]%s[/color]\n" % G.L("Lieferung unterwegs – %s gegen %s." % [drop_at(), G.fmt_time(pending["at"])], "Delivery on the way – %s around %s." % [drop_at(), G.fmt_time(pending["at"])])
	if crate.size() > 0:
		t += "[color=#e8c870]%s[/color]\n" % G.L("Eine Lieferung liegt %s bereit!" % drop_at(), "A delivery is waiting %s!" % drop_at())
	if extract_ready and heli.is_empty():
		t += "[color=#e8c870][b]%s[/b][/color]\n" % G.L("[H] Abholung anfordern – der Hubschrauber fliegt erst bei Morgengrauen (5:30). Bis dahin musst du durchhalten – und es wird wissen, dass du fliehen willst.", "[H] Request extraction – the helicopter only flies at dawn (5:30). Until then you have to hold out – and it will know that you want to flee.")
	if not heli.is_empty():
		t += "[color=#e8c870]%s[/color]\n" % G.L("Abholung angefordert – Hubschrauber gegen %s am Landeplatz (Karte [M])." % G.fmt_time(heli["at"]), "Extraction requested – helicopter at the landing site around %s (map [M])." % G.fmt_time(heli["at"]))
	if radio_msg != "":
		t += "\n[i]%s[/i]\n" % radio_msg
	t += "\n[color=#888]%s[/color]" % G.L("[R] Beweise melden · [E] schließen", "[R] report evidence · [E] close")
	G.hud.set_panel_text(t)

func report() -> void:
	var u := unreported()
	var pelts: int = G.items.pelts
	if u <= 0 and pelts <= 0:
		radio_msg = G.L("»Hier George. Melden Sie sich, wenn Sie etwas Neues haben. Ende.«", "“George here. Call in when you have something new. Over.”")
		render_radio()
		Sfx.squelch()
		Sfx.radio_voice(1.6)
		return
	reported += u
	G.items.pelts = 0
	var goods: Array = []
	for tr in tiers():
		if reported < tr["at"] or claimed.has(tr["at"]) or (int(tr["at"]) == 35 and not has_proof()):
			continue
		claimed[tr["at"]] = true
		if tr.get("instant", false):
			_give(tr)
			delivered[tr["at"]] = true
		else:
			goods.append(tr)
	if pelts > 0:
		goods.append(pelt_goods(pelts))
	if goods.size() > 0:
		var old: Array = pending.get("goods", [])
		pending = {"at": G.time + DELIVERY_HOURS, "goods": old + goods}
		var names := ", ".join(goods.map(func(g): return g["name"]))
		var pl_de := (" (für %d Fell(e))" % pelts) if pelts > 0 else ""
		var pl_en := (" (for %d pelt(s))" % pelts) if pelts > 0 else ""
		radio_msg = G.L("»%s Ich schicke einen Wagen%s: %s. Ende.«" % [belief(), pl_de, names], "“%s I'm sending a truck%s: %s. Over.”" % [belief(), pl_en, names])
	else:
		var nxt := "–"
		for tr in tiers():
			if not claimed.has(tr["at"]):
				nxt = str(tr["at"])
				break
		radio_msg = G.L("»%s Ende.«" % belief(), "“%s Over.”" % belief()) if reported >= 35 else G.L("»%s Bei %s Punkten schicke ich Ihnen mehr. Ende.«" % [belief(), nxt], "“%s At %s points I'll send you more. Over.”" % [belief(), nxt])
	Sfx.squelch()
	Sfx.radio_voice(minf(4.0, 1.2 + radio_msg.length() / 45.0))
	render_radio()

## Lieferungen: ab Tag 2 der Story sperren Stämme die Straße – der Fahrer legt alles hinter der Sperre ab
func _blocked() -> bool:
	return G.flow != null and G.flow.roadblock_on()

func drop_at() -> String:
	return G.L("an der Straßensperre", "at the roadblock") if _blocked() else G.L("an der Kiste", "at the crate")

func crate_label() -> String:
	return G.L("Lieferung von George abholen!", "Collect George's delivery!") if crate.size() > 0 else ""

func collect_delivery() -> bool:
	if crate.is_empty():
		return false
	for g in crate:
		_give(g)
		if g.has("at"):
			delivered[g["at"]] = true
	var descs := " · ".join(crate.map(func(g): return g["desc"]))
	G.note(G.L("Lieferung ausgepackt: %s" % descs, "Delivery unpacked: %s" % descs), 9, true)
	if night_vision and not nv_hint:
		nv_hint = true
		G.note(G.L("Nachtsichtgerät: [N] ein/aus (verbraucht Batterie).", "Night vision: [N] on/off (uses battery)."), 8)
	crate = []
	Sfx.play2d("click", -8.0)
	return true

# ---------------- Abholung per Hubschrauber ----------------
func request_extraction(restore_at := -1.0) -> void:
	var lz := Vector3(G.CAMP.x - 4.0, 0, G.CAMP.y + 20.0)
	lz.y = Terrain.height_at(lz.x, lz.z)
	heli = {"state": "waiting", "at": restore_at if restore_at >= 0.0 else extraction_time(), "lz": lz, "t": 0.0, "thump": 0.0}
	# Landeplatz: rote Rauchfackel (Licht)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.2, 0.1)
	l.omni_range = 14.0
	l.light_energy = 2.0
	add_child(l)
	l.global_position = lz + Vector3.UP * 0.6
	heli["marker"] = l
	if restore_at >= 0.0:
		return
	radio_msg = G.L("»George an Camp: Verstanden. Im Dunkeln fliegt hier keiner – der Hubschrauber startet im Morgengrauen, gegen %s am Landeplatz südlich vom Feuer. Rote Rauchfackel. Halten Sie durch. Ende.«" % G.fmt_time(heli["at"]), "“George to camp: copy. Nobody flies out here in the dark – the helicopter takes off at dawn, at the landing site south of the fire around %s. Red smoke flare. Hold on. Over.”" % G.fmt_time(heli["at"]))
	render_radio()
	var cr = G.creature
	if cr and cr.alive:
		cr.anger = 3
		if not cr.state in ["charge", "trapped", "dead"]:
			cr.set_state("stalk", {"timer": 25.0, "offset": 0.5, "dist": 60.0})
	G.note(G.L("Abholung angefordert. Hubschrauber gegen %s am Landeplatz südlich vom Feuer. Halte durch!" % G.fmt_time(heli["at"]), "Extraction requested. Helicopter at the landing site south of the fire around %s. Hold on!" % G.fmt_time(heli["at"])), 10, true)
	Sfx.squelch()
	Sfx.radio_voice(3.2)

func _build_heli() -> Node3D:
	var g := Node3D.new()
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.23, 0.27, 0.21)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.11, 0.1)
	var hull := MeshInstance3D.new()
	var sm := SphereMesh.new()
	hull.mesh = sm
	hull.material_override = body
	hull.scale = Vector3(1.1, 1.0, 2.0)
	hull.position.y = 1.5
	g.add_child(hull)
	var boom := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = 0.32
	cm.height = 4.6
	boom.mesh = cm
	boom.material_override = body
	boom.rotation.x = PI * 0.5
	boom.position = Vector3(0, 1.8, 3.6)
	g.add_child(boom)
	var rotor := Node3D.new()
	rotor.position.y = 2.95
	g.add_child(rotor)
	for a in [0.0, PI * 0.5]:
		var bl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(10, 0.04, 0.32)
		bl.mesh = bm
		bl.material_override = dark
		bl.rotation.y = a
		rotor.add_child(bl)
	for sx in [-0.75, 0.75]:
		var sk := MeshInstance3D.new()
		var km := BoxMesh.new()
		km.size = Vector3(0.08, 0.08, 3.2)
		sk.mesh = km
		sk.material_override = dark
		sk.position = Vector3(sx, 0.05, 0)
		g.add_child(sk)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1, 0.15, 0.1)
	lamp.omni_range = 10.0
	lamp.position = Vector3(0, 3.1, 5.9)
	g.add_child(lamp)
	g.set_meta("rotor", rotor)
	g.set_meta("lamp", lamp)
	return g

func _update_heli(dt: float) -> void:
	if heli.is_empty():
		return
	heli["t"] += dt
	if heli.has("marker"):
		heli["marker"].light_energy = 2.0 + sin(G.clock * 6.0) * 0.5 + randf() * 0.4
	if heli["state"] == "waiting":
		if G.time >= heli["at"]:
			heli["state"] = "approach"
			var m := _build_heli()
			add_child(m)
			var lz: Vector3 = heli["lz"]
			heli["from"] = lz + Vector3(380, 90, -300)
			m.global_position = heli["from"]
			m.look_at(Vector3(lz.x, heli["from"].y, lz.z))
			m.rotate_y(PI)
			heli["mesh"] = m
			heli["t"] = 0.0
			G.note(G.L("Rotorgeräusch über den Bäumen! Der Hubschrauber kommt – zum Landeplatz!", "Rotor noise above the trees! The helicopter is coming – get to the landing site!"), 8, true)
		return
	var m: Node3D = heli["mesh"]
	m.get_meta("rotor").rotation.y += dt * 28.0
	m.get_meta("lamp").visible = sin(G.clock * 5.0) > 0.3
	heli["thump"] -= dt
	if heli["thump"] <= 0.0:
		heli["thump"] = 0.09
		Sfx.thump(m.global_position, 0.9)
	match heli["state"]:
		"approach":
			var k := minf(1.0, heli["t"] / 26.0)
			var e := k * k * (3.0 - 2.0 * k)
			var lz: Vector3 = heli["lz"]
			m.global_position = heli["from"].lerp(Vector3(lz.x, lz.y + (1.0 - e) * 25.0 + 0.1, lz.z), e)
			if k >= 1.0:
				heli["state"] = "landed"
				G.note(G.L("Der Hubschrauber ist gelandet! Steig ein [E] – schnell!", "The helicopter has landed! Get in [E] – quick!"), 8, true)
				G.world.add_interactable(m.global_position + Vector3.UP * 1.4, func(): return G.L("Einsteigen und ausfliegen", "Board and fly out"), escape)
		"landed":
			if G.player.global_position.distance_to(m.global_position) < 4.5:
				escape()
		"leaving":
			m.global_position += Vector3(-heli["t"] * 6.0, 4.0 + heli["t"] * 3.0, 0) * dt

func escape() -> void:
	if heli.is_empty() or heli["state"] != "landed":
		return
	heli["state"] = "leaving"
	heli["t"] = 0.0
	G.main.end_game(true, "escape")

# ---------------- Ereignisse ----------------
func on_place(type: String, obj: Dictionary) -> void:
	if type == "trailcam":
		cams_placed += 1
	if type == "bait" and obj.get("strong", false):
		meat_placed = true

func on_cam_creature() -> void:
	cam_creature = true

# ---------------- Aufgaben ----------------
func objectives() -> Array:
	var last := ""
	if not heli.is_empty():
		last = G.L("Halte am Landeplatz südlich vom Feuer durch, bis der Hubschrauber landet!", "Hold out at the landing site south of the fire until the helicopter lands!")
	elif extract_ready:
		last = G.L("Erlege das Biest – oder fordere per Funkgerät [H] die Abholung an.", "Bring down the Beast – or request extraction on the radio [H].")
	else:
		if reported >= 35 and not has_proof():
			last = G.L("George braucht ein Bild vom Biest selbst: fotografiere es [2] oder locke es vor eine Wildkamera [3].", "George needs a picture of the Beast itself: photograph it [2] or lure it in front of a trail camera [3].")
		else:
			last = G.L("Stell ihm eine Falle mit Köder und erlege das Biest – oder melde 35 Beweispunkte für die Abholung. Tipp: Verbrennst du sein Nest (Fackel), heilt es nicht mehr.", "Set a baited trap and bring down the Beast – or report 35 evidence points for extraction. Tip: if you burn its nest (flare), it can't heal anymore.")
	var lair_found: bool = G.clues != null and G.clues.lair.get("discovered", false)
	return [
		{"text": G.L("Folge der Straße zu Edwins Hütte und lies das Notizbuch.", "Follow the road to Edwin's hut and read the notebook."), "done": G.read_hut},
		{"text": G.L("Stelle 2 Wildkameras an Spuren oder Wildwechseln auf [3].", "Set up 2 trail cameras at tracks or game trails [3]."), "done": cams_placed >= 2},
		{"text": G.L("Fotografiere Spuren [2] und melde 5 Beweispunkte per Funkgerät am Bauwagen.", "Photograph tracks [2] and report 5 evidence points on the radio at the trailer."), "done": reported >= 5},
		{"text": G.L("Erlege ein Reh oder Wildschwein, nimm das Fleisch [E] und lege es als Köder aus [5].", "Hunt a deer or wild boar, take the meat [E] and put it out as bait [5]."), "done": meat_placed},
		{"text": G.L("Warte nachts, bis eine Wildkamera das Biest erwischt.", "Wait at night until a trail camera catches the Beast."), "done": cam_creature},
		{"text": G.L("Finde die Höhle des Biests im %s." % G.lair_dir(), "Find the Beast's cave in %s." % G.lair_dir()), "done": lair_found},
		{"text": last, "done": not G.creature.alive},
	]

func current() -> Dictionary:
	for o in objectives():
		if not o["done"]:
			return o
	return {}

## Text oben rechts im HUD
func objective_text() -> String:
	var c := current()
	if G.flow and G.flow.objective() != "":
		c = {"text": G.flow.objective()}
	var t := ""
	if not c.is_empty():
		t = G.L("AUFGABE", "TASK") + "\n" + c["text"]
	if not heli.is_empty() and heli["state"] == "waiting":
		t += "\n" + G.L("Hubschrauber gegen ", "Helicopter around ") + G.fmt_time(heli["at"])
	if crate.size() > 0:
		t += "\n" + G.L("Lieferung %s!" % drop_at(), "Delivery %s!" % drop_at())
	if unreported() >= 3:
		t += "\n" + G.L("%d Beweispunkte noch nicht gemeldet" % unreported(), "%d evidence points not reported yet" % unreported())
	if G.camp and G.camp.has_method("hud_alerts"):
		for a in G.camp.hud_alerts():
			t += "\n" + a
	return t

func journal_text() -> String:
	var t := "[b]%s[/b]\n" % G.L("Aufgaben", "Tasks")
	for o in objectives():
		t += ("[color=#8a8]✓ %s[/color]\n" if o["done"] else "○ %s\n") % o["text"]
	return t

# ---------------- pro Bild ----------------
func _process(dt: float) -> void:
	if not G.running:
		return
	if not pending.is_empty() and G.time >= pending["at"]:
		crate.append_array(pending["goods"])
		pending = {}
		G.note(G.L("Motorengeräusch unten am Weg … Der Fahrer hat Georges Lieferung hinter der Straßensperre abgelegt und ist gleich wieder umgedreht.", "Engine noise down the road … The driver left George's delivery behind the roadblock and turned straight back.") if _blocked() else G.L("Motorengeräusch auf der Straße... George hat eine Lieferung an die Ausrüstungskiste gebracht.", "Engine noise on the road... George has brought a delivery to the supply crate."), 8, true)
		Sfx.beep()
	if G.overlay == "radio":
		if Input.is_action_just_pressed("reload"):
			report()
		if Input.is_action_just_pressed("heli") and extract_ready and heli.is_empty():
			request_extraction()
	_update_heli(dt)
	if Input.is_action_just_pressed("night_vision") and G.overlay == "" and not G.paused:
		if not night_vision:
			G.note(G.L("Kein Nachtsichtgerät. George schickt eins ab 12 gemeldeten Punkten.", "No night vision goggles. George sends a pair from 12 reported points."), 5)
		elif G.player.battery <= 0.0:
			G.note(G.L("Batterie leer.", "Battery empty."), 4)
		else:
			nv_on = not nv_on
			Sfx.play2d("click", -8.0)
	if nv_on:
		G.player.battery = maxf(0.0, G.player.battery - dt * 0.25)
		if G.player.battery <= 0.0:
			nv_on = false
	_nv_rect.visible = nv_on

## George glaubt dir mit jedem gemeldeten Beweis mehr (nach GEMELDETEN Punkten)
func belief() -> String:
	if reported < 5:
		return G.L("Hm. Das kann vieles sein – Wölfe, ein Bär auf Wanderschaft. Aber ich schreibe es mir auf.", "Hm. That could be a lot of things – wolves, a bear passing through. But I'm writing it down.")
	if reported < 12:
		return G.L("Das klingt nicht mehr nach Wölfen. Ich weiß nicht, was ich davon halten soll.", "That doesn't sound like wolves anymore. I don't know what to make of it.")
	if reported < 20:
		return G.L("Ich glaube Ihnen. Die Polizei lacht mich aus, aber ich glaube Ihnen.", "I believe you. The police laugh at me, but I believe you.")
	if reported < 35:
		return G.L("Das ist echt, oder? … Passen Sie auf sich auf. Noch ein paar Beweise, dann hole ich Sie da raus.", "It's real, isn't it? … Take care of yourself. A few more pieces of evidence and I'll get you out.")
	if not extract_ready and not has_proof():
		return G.L("Haare, Abdrücke, Kratzer – damit komme ich in die Zeitung, aber nicht an einen Hubschrauber. Ich brauche das Tier selbst. Ein einziges Bild, egal ob aus Ihrer Kamera oder einer Wildkamera.", "Hair, prints, scratches – that gets me into the newspaper, but not a helicopter. I need the animal itself. One single picture, from your camera or a trail camera, I don't care which.")
	return G.L("Das reicht. Ich habe einen Hubschrauber organisiert – fordern Sie ihn an, wenn Sie bereit sind [H].", "That's enough. I've arranged a helicopter – request it when you're ready [H].")
