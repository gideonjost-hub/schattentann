extends Node3D
## Story-Regie (IDEEN.md, Abschnitt 3): Tag 1 mit Tutorial, erste Nacht im Bauwagen, Tag 2 bis zur ersten Meldung.
## Danach läuft das Spiel frei (Aufgabenliste aus progress.gd). Erzählt wird über Gedanken des Jägers und
## Funksprüche von George (hud.say). Am ersten Tag und in der ersten Nacht bremst eine unsichtbare Leine den
## Spieler, wenn er sich zu weit von der gedachten Route entfernt. Ab Nacht 3 meldet sich einmal ein falscher George.
## step == "" heißt: keine Regie (Selbsttest, Bildaufnahmen, alte Spielstände).

const STICKS_NEEDED := 3

var step := ""
var flags := {} # einmalige Gedanken und Fortschritt je Schritt
var hunt_spot := Vector2.ZERO
var sticks: Array = [] # {pos: Vector3, node: Node3D, taken: bool}
var fake := {} # falscher George: {state, x, z, night}
var cine := false # Zwischensequenz: kein HUD, Spieler eingefroren
var _then := Callable() # nach dem Ende der aktuellen Sprechzeilen
var _brake_t := 0.0
var _cine_t := 0.0
var _cam: Camera3D
var _view: Array = [] # Anfangsszene: [Auge, Blickziel, seitwärts]
var _engine: AudioStreamPlayer
var _crumbs: Array = [] # Spur des Spielers auf dem Rückweg (Vector2 alle 1,5 m)
var _st := {} # Verfolger
var _hut_obj: Array = []

func _ready() -> void:
	G.flow = self
	Terrain.clear_spots = PackedVector3Array()
	hunt_spot = _find_hunt_spot()
	var tp := _track_pts()
	Terrain.game_trail = PackedVector2Array([Vector2(tp[0].x, tp[0].z), hunt_spot + (hunt_spot - G.CAMP).normalized() * 6.0])
	_build_tracks()
	call_deferred("_build_hut_props")

# ---------------- Abfragen für andere Systeme ----------------
func story_game() -> bool:
	return step != ""

## Regie greift noch ein (Tag 1 bis zur ersten Meldung an Tag 2)
func scripted() -> bool:
	return step != "" and step != "free"

func can_sleep() -> bool:
	return step == "sleep"

func objective() -> String:
	match step:
		"wood": return G.L("Sammle Feuerholz am Waldrand (%d/%d)" % [_sticks_taken(), STICKS_NEEDED], "Collect firewood at the forest edge (%d/%d)" % [_sticks_taken(), STICKS_NEEDED])
		"fire": return G.L("Zünde das Lagerfeuer an [E]", "Light the campfire [E]")
		"gen":
			if G.camp.gas < 1.0 and G.camp.cans <= 0:
				return G.L("Hol den Benzinkanister von der Ladefläche des Pickups", "Get the fuel can from the pickup's bed")
			if G.camp.gas < 1.0:
				return G.L("Tanke den Generator auf", "Refuel the generator")
			return G.L("Schalte den Generator ein", "Switch on the generator")
		"crate": return G.L("Nimm deine Ausrüstung aus der Kiste", "Take your gear from the crate")
		"call1": return G.L("Melde dich bei George – Funkgerät im Bauwagen", "Check in with George – radio in the trailer")
		"hunt":
			var t := G.L("Rehjagd auf der Lichtung (Karte [M])", "Deer hunt at the clearing (map [M])")
			t += "\n" + _tick(flags.has("tracks")) + G.L("Fährte am Wildwechsel ansehen", "Look at the tracks on the game trail")
			t += "\n" + _tick(_cam_at_spot()) + G.L("Wildkamera am Wildwechsel aufstellen", "Set up a trail camera on the game trail")
			t += "\n" + _tick(flags.has("deer")) + G.L("Ein Reh schießen", "Shoot a deer")
			return t
		"wait": return G.L("Zurück ins Camp, bevor es dunkel wird\n– im Bauwagen ausruhen, bis George sich meldet", "Back to camp before it gets dark\n– rest in the trailer until George calls")
		"call18": return G.L("Zurück ins Camp, bevor es dunkel wird", "Back to camp before it gets dark")
		"hut": return G.L("Schau bei Edwins Hütte vorbei – der Straße nach Norden folgen", "Check on Edwin's hut – follow the road north")
		"return": return G.L("Zurück ins Camp", "Back to camp")
		"report1": return G.L("Melde George, dass Edwin nicht da ist (Funkgerät)", "Tell George that Edwin isn't there (radio)")
		"sleep": return G.L("Schlaf im Bauwagen – Tür zu, dann auf die Pritsche [E]", "Sleep in the trailer – shut the door, then the cot [E]")
		"call_d2": return G.L("Funk George an", "Radio George")
		"trail": return G.L("Sieh dich rund um Edwins Hütte nach Spuren um", "Look around Edwin's hut for signs of him")
		"report_d2": return G.L("Erzähl George von Edwins Tagebuch (Funkgerät)", "Tell George about Edwin's diary (radio)")
	return ""

func _tick(done: bool) -> String:
	return "✓ " if done else "○ "

func radio_label() -> String:
	if step in ["call1", "report1", "call_d2", "report_d2"] or fake.get("state", "") == "debrief":
		return G.L("Funkgerät: George rufen", "Radio: call George")
	return ""

func map_marks() -> Array:
	var out := []
	if step == "wood":
		for s in sticks:
			if not s["taken"]:
				out.append({"x": s["pos"].x, "z": s["pos"].z, "text": G.L("Holz", "Wood")})
	if step in ["call1", "hunt", "wait"] and flags.has("called1"):
		out.append({"x": hunt_spot.x, "z": hunt_spot.y, "text": G.L("Rehe", "Deer")})
	if fake.get("state", "") == "called":
		out.append({"x": float(fake["x"]), "z": float(fake["z"]), "text": "?"})
	return out

func interactables() -> Array:
	var out := []
	if step in ["", "wood", "fire", "gen", "crate", "call1"] or _sticks_taken() < sticks.size():
		for s in sticks:
			if not s["taken"]:
				out.append({"pos": s["pos"] + Vector3.UP * 0.7, "label": G.L("Reisig aufheben", "Pick up brushwood") if G.camp.wood < 4 else G.L("Du trägst schon genug Holz", "You're carrying enough wood"), "use": _take_stick.bind(s), "r": 2.8})
	if step == "hunt" and not flags.has("tracks"):
		var tp: Vector3 = _track_pts()[0]
		out.append({"pos": tp + Vector3.UP * 0.3, "label": G.L("Fährte ansehen", "Look at the tracks"), "use": func():
			flags["tracks"] = true
			think(G.L("Frische Trittsiegel. Ein Wildwechsel – hier ziehen sie zur Lichtung.", "Fresh hoofprints. A game trail – this is where they cross to the clearing."))
			think(G.L("Hier hänge ich eine Wildkamera auf. Dann sehe ich, wann sie kommen.", "I'll hang a trail camera here. Then I'll see when they come.")), "r": 5.0})
	return out

# ---------------- Erzählen ----------------
func think(text: String, secs := 0.0) -> void:
	G.hud.say(text, "", secs)

func george(text: String, secs := 0.0) -> void:
	G.hud.say(text, "george", secs)

func me(text: String, secs := 0.0) -> void:
	G.hud.say(text, "me", secs)

## nach den gerade eingereihten Zeilen ausführen
func after(cb: Callable) -> void:
	_then = cb

func _once(key: String) -> bool:
	if flags.has(key):
		return false
	flags[key] = true
	return true

# ---------------- Start ----------------
## Neues Spiel: Ankunft mit dem Pickup, Camp noch kalt, Generator leer, Ausrüstung in der Kiste
func begin(intro := true) -> void:
	step = "intro"
	G.camp.fuel = 0.0
	G.camp.pile = 0
	G.camp.gas = 0.0
	G.camp.gen_on = false
	G.camp.cans = 0
	G.items.has_gear = false
	_spawn_sticks()
	G.creature.set_state("script")
	_park_creature()
	if intro:
		_start_intro()

func go(s: String) -> void:
	step = s
	match s:
		"wood":
			think(G.L("Ganz schön kühl hier draußen. Am besten sammle ich schnell Holz und mache das Lagerfeuer an.", "Pretty chilly out here. I'd better grab some wood quickly and light the campfire."))
			var ns = _nearest_stick()
			if ns != null:
				var sp: Vector3 = ns["pos"]
				var sv := Vector2(sp.x, sp.z)
				think(G.L("Da drüben am Waldrand im %s steht Reisig zum Trocknen. Das nehme ich." % _dir_word(sv), "Over there at the forest edge to the %s there is brushwood stacked to dry. I will take that." % _dir_word(sv, true)))
			else:
				think(G.L("Am Waldrand liegen bestimmt ein paar trockene Äste.", "There must be some dry branches at the edge of the forest."))
		"fire":
			think(G.L("Das sollte reichen. Jetzt das Feuer.", "That should do. Now the fire."))
		"gen":
			think(G.L("Schon besser. Jetzt Strom – ohne den Generator ist das Funkgerät tot.", "Much better. Now power – without the generator the radio is dead."))
			if G.camp.gas < 1.0:
				think(G.L("Der Tank ist leer. Der Kanister liegt noch auf der Ladefläche vom Pickup.", "The tank is empty. The fuel can is still on the pickup's bed."))
		"crate":
			think(G.L("Er läuft. Dann hole ich jetzt meine Sachen aus der Kiste.", "It's running. Now I'll get my things out of the crate."))
		"call1":
			think(G.L("Gewehr, Kamera, Wildkameras – alles da.", "Rifle, camera, trail cameras – all there."))
			think(G.L("Ich sollte mich bei George melden. Das Funkgerät steht im Bauwagen.", "I should check in with George. The radio is in the trailer."))
			G.note(G.L("Ausrüstung wählen: [1]–[9] oder Mausrad. Gewehr: Zielen [rechte Maustaste], Schießen [linke Maustaste].", "Select gear: [1]–[9] or mouse wheel. Rifle: aim [right mouse button], shoot [left mouse button]."), 10)
		"hunt":
			_spawn_hunt_deer()
		"hut":
			think(G.L("Na gut. Bis es richtig dunkel ist, bin ich zurück.", "All right. I'll be back before it's properly dark."))
		"return":
			_crumbs.clear()
			_st = {}
		"report1":
			pass
		"sleep":
			think(G.L("Ich bin hundemüde. Ab in den Bauwagen – Tür zu und auf die Pritsche.", "I'm dead tired. Into the trailer – shut the door and onto the cot."))
		"trail":
			think(G.L("Jugendliche. Hier draußen. Sicher.", "Kids. Out here. Sure."))
			think(G.L("Erst mal zu Edwins Hütte. Wenn er Spuren hinterlassen hat, dann dort.", "First, Edwin's hut. If he left any trace, it'll be there."))
		"free":
			G.note(G.L("Ab jetzt bestimmst du das Tempo. Beweise meldest du George am Funkgerät [R].", "From now on you set the pace. Report evidence to George on the radio [R]."), 9, true)

# ---------------- Ablauf je Bild ----------------
func _process(dt: float) -> void:
	if step == "" or not G.running or G.paused or G.over:
		return
	if not _then.is_null() and not G.hud.say_busy():
		var cb := _then
		_then = Callable()
		cb.call()
	_brake_t = maxf(0.0, _brake_t - dt)
	var h := fmod(G.time, 24.0)
	var pp := G.player.global_position
	var p2 := Vector2(pp.x, pp.z)
	match step:
		"intro":
			_intro(dt)
		"wood":
			if G.camp.fuel > 0.0:
				go("gen")
			elif _sticks_taken() >= STICKS_NEEDED or G.camp.wood >= STICKS_NEEDED:
				go("fire")
		"fire":
			if G.camp.fuel > 0.0:
				go("gen")
		"gen":
			if G.camp.has_power():
				go("crate" if not G.items.has_gear else "call1")
			elif G.camp.gas > 1.0 and _once("gen_full"):
				think(G.L("Voll. Jetzt einschalten.", "Full. Now switch it on."))
		"crate":
			if G.items.has_gear:
				go("call1")
		"hunt", "wait":
			if step == "hunt":
				_keep_deer(p2)
				if p2.distance_to(hunt_spot) < 45.0 and _once("at_spot"):
					think(G.L("Die Lichtung. Ab jetzt leise – ducken [C] und gegen den Wind.", "The clearing. Quiet from here on – crouch [C] and stay downwind."))
			if h >= 18.0:
				go("call18")
				if _radio_dist() > 30.0:
					think(G.L("Schon so spät. Ich sollte zurück ins Camp.", "It's late already. I should head back to camp."))
		"call18":
			if _radio_dist() < 30.0 and G.camp.has_power() and not G.hud.say_busy():
				_call18()
		"hut":
			_hut_step(p2)
		"return":
			_stalker(dt, p2)
		"sleep":
			if G.day >= 2 and h >= 6.0:
				think(G.L("Kein Auge zugetan. Die ganze Nacht.", "Didn't sleep a wink. All night."))
				_morning(false)
		"trail":
			if G.story.found.has(0) and _once("page1"):
				think(G.L("Das ist Edwins Handschrift. Er schreibt von … „dem Biest“?", "That's Edwin's handwriting. He writes about … 'the Beast'?"))
				think(G.L("Das muss George erfahren.", "George needs to hear about this."))
				step = "report_d2"
	if step in ["", "free"] or step == "trail" or step == "report_d2":
		_fake_george(h, p2)

func _radio_dist() -> float:
	return G.camp.cabin.radio_pos.distance_to(G.player.global_position)

# ---------------- Funkgerät ----------------
## true = die Regie hat den Funkspruch übernommen
func on_radio() -> bool:
	if step == "" or step == "free":
		if fake.get("state", "") == "debrief":
			_debrief()
			return true
		return false
	if G.hud.say_busy():
		return true
	match step:
		"wood", "fire", "gen", "crate":
			think(G.L("Erst richte ich das Camp ein. Dann melde ich mich bei George.", "First I'll set up camp. Then I'll check in with George."))
		"call1":
			_call1()
		"hunt", "wait":
			if flags.has("deer"):
				george(G.L("Ein Reh! Waidmannsheil, Glückwunsch! Hängen Sie es ruhig über Nacht am Camp auf. Ende.", "A deer! Congratulations, good hunting! Hang it up at camp overnight. Over."))
			else:
				george(G.L("Noch nichts? Die Lichtung im %s, nicht vergessen. Geduld, die kommen. Ende." % _dir_word(hunt_spot), "Nothing yet? The clearing to the %s, don't forget. Patience, they'll come. Over." % _dir_word(hunt_spot)))
		"call18":
			_call18()
		"hut", "return":
			george(G.L("Waren Sie schon bei Edwin? Melden Sie sich, wenn Sie zurück sind. Ende.", "Have you been to Edwin's yet? Call me when you're back. Over."))
		"report1":
			_report1()
		"sleep":
			think(G.L("George schläft längst. Ich sollte auch schlafen.", "George has been asleep for ages. I should sleep too."))
		"call_d2":
			_call_d2()
		"trail":
			return false
		"report_d2":
			_report_d2()
	return true

func _call1() -> void:
	flags["called1"] = true
	var m := int(round(G.CAMP.distance_to(hunt_spot) / 10.0)) * 10
	george(G.L("Hier George. Na, gut angekommen? Schön, dass Sie da sind!", "George here. Made it all right? Good to have you here!"))
	if fmod(G.time, 24.0) >= 17.0:
		george(G.L("Für die Jagd ist es heute schon spät. Morgen früh zeige ich Ihnen die besten Stellen.", "It's late for hunting today. Tomorrow morning I'll show you the best spots."))
		after(_call18)
		return
	george(G.L("Die Rehe stehen gern auf der Lichtung im %s, keine %d Meter vom Camp. Ich hab's Ihnen auf der Karte markiert [M]." % [_dir_word(hunt_spot), m], "The deer like to stand in the clearing to the %s, less than %d metres from camp. I've marked it on your map [M]." % [_dir_word(hunt_spot), m]))
	george(G.L("Achten Sie auf die Fährte am Wildwechsel. Da hängen Sie am besten eine Wildkamera auf.", "Watch for the tracks on the game trail. That's the best place for a trail camera."))
	george(G.L("Und dann leise ranpirschen. Waidmannsheil! Ende.", "Then sneak up quietly. Good hunting! Over."))
	after(func():
		think(G.L("Also dann: Rehe.", "Right then: deer."))
		go("hunt"))

func _call18() -> void:
	if step == "hut":
		return
	step = "hut"
	G.hud.say_clear()
	george(G.L("George an Camp, hören Sie mich? … Gut.", "George to camp, do you read me? … Good."))
	george(G.L("Eine Bitte hätte ich noch. Ein Bekannter von mir, Edwin, hat eine Jagdhütte ein Stück die Straße hoch, nach Norden.", "One more favour. A friend of mine, Edwin, has a hunting hut a little way up the road, to the north."))
	george(G.L("Er meldet sich seit ein paar Tagen nicht. Das ist bei ihm nicht ungewöhnlich, der ist gern mal tagelang draußen.", "He hasn't called in for a few days. That's not unusual for him, he likes to stay out for days."))
	george(G.L("Trotzdem … Könnten Sie heute noch kurz bei ihm vorbeischauen? Einfach der Straße nach. Danke! Ende.", "Still … could you look in on him today? Just follow the road. Thanks! Over."))
	after(func(): go("hut"))

func _report1() -> void:
	me(G.L("Edwin ist nicht da. Die Tür ist offen, das Essen auf dem Tisch verschimmelt. Und sein Gewehr fehlt.", "Edwin isn't there. The door's open, the food on the table is mouldy. And his rifle is gone."))
	george(G.L("Hm. Das gefällt mir nicht. … Aber er ist ein erfahrener Jäger. Vielleicht sitzt er irgendwo an und hat sein Funkgerät vergessen.", "Hm. I don't like that. … But he's an experienced hunter. Maybe he's sitting in a blind somewhere and forgot his radio."))
	me(G.L("Auf dem Rückweg … ich glaube, mir ist etwas gefolgt.", "On the way back … I think something followed me."))
	george(G.L("Wahrscheinlich ein Hirsch, die sind gerade in der Brunft. Die laufen einem schon mal nach.", "Probably a stag, it's rutting season. They do follow you sometimes."))
	george(G.L("Bleiben Sie heute Nacht beim Camp. Morgen früh, bei Tageslicht, sehen Sie sich bitte rund um Edwins Hütte um.", "Stay at camp tonight. Tomorrow morning, in daylight, please have a look around Edwin's hut."))
	var h := fmod(G.time, 24.0)
	if h >= 22.0 or h < 6.0:
		george(G.L("Eigentlich schlafe ich um zehn schon längst – aber heute bin ich extra wach geblieben. Gute Nacht. Ende.", "I'm normally fast asleep by ten – but tonight I stayed up for you. Good night. Over."))
	else:
		george(G.L("Ich gehe jetzt ins Bett. Nach zehn erreichen Sie mich nicht mehr. Gute Nacht. Ende.", "I'm off to bed now. After ten you won't reach me. Good night. Over."))
	after(func(): go("sleep"))

func _call_d2() -> void:
	me(G.L("George, die Reifen von meinem Pickup sind zerstochen. Alle vier.", "George, the tyres on my pickup have been slashed. All four."))
	george(G.L("Was? … Das waren bestimmt Jugendliche aus dem Dorf. Kommt leider vor.", "What? … Must have been kids from the village. Happens, sadly."))
	george(G.L("Ich kümmere mich drum. Aber neue Reifen hier raus, das dauert ein paar Tage.", "I'll take care of it. But getting new tyres out there will take a few days."))
	george(G.L("Von Edwin immer noch nichts. Bitte sehen Sie sich rund um seine Hütte um. Ende.", "Still nothing from Edwin. Please have a look around his hut. Over."))
	after(func(): go("trail"))

func _report_d2() -> void:
	me(G.L("George, ich habe Seiten aus Edwins Tagebuch gefunden. Er schreibt von etwas im Wald. Er nennt es „das Biest“.", "George, I found pages from Edwin's diary. He writes about something in the forest. He calls it 'the Beast'."))
	george(G.L("Ein Biest? … Edwin hat schon immer gern Geschichten erzählt.", "A beast? … Edwin always did like telling stories."))
	george(G.L("Hören Sie, ohne Beweise kann ich niemanden losschicken. Fotos, Abdrücke, irgendetwas Handfestes.", "Look, without evidence I can't send anyone. Photos, prints, something solid."))
	george(G.L("Melden Sie mir alles, was Sie finden. Wenn da wirklich etwas ist, schicke ich Ihnen Ausrüstung. Ende.", "Report everything you find. If there really is something, I'll send you equipment. Over."))
	after(func():
		think(G.L("Beweise also. Fotos, Spuren, Wildkameras … und Edwins restliche Seiten.", "Evidence, then. Photos, tracks, trail cameras … and the rest of Edwin's pages."))
		go("free"))

# ---------------- Ereignisse aus anderen Systemen ----------------
func on_event(kind: String) -> void:
	match kind:
		"can":
			if step == "gen":
				think(G.L("Jetzt ab damit in den Generator.", "Now into the generator with it."))
		"gear":
			pass

func on_kill(a) -> void:
	if a.kind == "deer" and step in ["hunt", "wait", "call18"] and _once("deer"):
		think(G.L("Sauberer Schuss. Waidmannsheil.", "Clean shot. Good hunting."))
		think(G.L("Das wollte ich. Kopf frei, ein Reh. Zurück ins Camp.", "That's what I came for. Clear head, one deer. Back to camp."))
		if step == "hunt":
			step = "wait"

# ---------------- Anfangsszene ----------------
## Ruhiger Blick über den See am Morgen, im Hintergrund nähert sich ein Motor; dann Schwarzblende,
## der Jäger steht schon neben dem geparkten Pickup.
func _start_intro() -> void:
	cine = true
	_cine_t = 0.0
	G.player.frozen = true
	var L := G.LAKE
	var lc := Vector2(L.x, L.y)
	var v := (G.CAMP - lc).normalized()
	var p := lc + v * (L.z * 0.9)
	for i in 30:
		if not Terrain.in_lake(p.x, p.y, 1.2):
			break
		p += v * 2.0
	var far := lc - v * (L.z + 25.0)
	var eye := Vector3(p.x, Terrain.height_at(p.x, p.y) + 2.4, p.y)
	var look := Vector3(far.x, maxf(G.WATER, Terrain.height_at(far.x, far.y)) + 9.0, far.y)
	_view = [eye, look, Vector3(-v.y, 0, v.x)]
	G.player.spawn(Vector3(p.x, 0, p.y), 0.0) # Gras und Umgebung um den Blickpunkt laden
	_cam = Camera3D.new()
	_cam.fov = 58.0
	_cam.far = 1400.0
	_cam.near = 0.1
	add_child(_cam)
	_cam.make_current()
	_engine = AudioStreamPlayer.new()
	if not Sfx.streams.has("engine"): # im Ton-Mischpult sichtbar
		Sfx.streams["engine"] = _engine_stream()
	_engine.stream = Sfx.streams["engine"]
	_engine.bus = "Sfx"
	_engine.volume_db = -40.0
	add_child(_engine)
	_engine.play()
	get_tree().create_timer(1.2).timeout.connect(func(): G.hud.stamp(G.L("Schattentann · Tag 1 · 8:00 Uhr", "Schattentann · Day 1 · 8:00 am"), 3.5))

func _engine_stream() -> AudioStreamWAV:
	var R: int = Sfx.RATE
	var a: PackedFloat32Array = Sfx._buf(1.0)
	var ph := 0.0
	for i in a.size():
		var t := float(i) / R
		ph += 46.0 / R
		var v := (fmod(ph, 1.0) - 0.5) * 0.7 + sin(ph * TAU * 2.0) * 0.3 + randf_range(-0.1, 0.1)
		a[i] = v * 0.4 * (0.85 + 0.15 * sin(t * TAU * 8.0))
	return Sfx._wav(a, true)

func _intro(dt: float) -> void:
	_cine_t += dt
	if _cine_t < 9.0 and (Input.is_action_just_pressed("use") or Input.is_action_just_pressed("jump")):
		_cine_t = 9.0
	# Kamera gleitet langsam seitlich und ein Stück nach vorn
	var k := clampf(_cine_t / 10.0, 0.0, 1.0)
	var eye: Vector3 = _view[0]
	var look: Vector3 = _view[1]
	var side: Vector3 = _view[2]
	var fwd := (look - eye) * Vector3(1, 0, 1)
	_cam.global_position = eye + side * lerpf(-2.5, 2.5, k) + fwd.normalized() * 4.0 * k
	_cam.look_at(look + side * lerpf(-6.0, 6.0, k), Vector3.UP)
	# Motor: leise aus der Ferne, kommt näher, gedämpft durch den Wald; verstummt beim Parken
	if _engine:
		var near := smoothstep(0.5, 7.5, _cine_t)
		var off := smoothstep(8.4, 9.6, _cine_t)
		_engine.volume_db = lerpf(-34.0, -13.0, near) - 40.0 * off + Sfx.trim("engine")
		_engine.pitch_scale = lerpf(1.0, 1.12, near) - 0.25 * off
	if _cine_t >= 9.2 and not flags.has("intro_fade"):
		flags["intro_fade"] = true
		G.hud.fade_out(_end_intro)

func _end_intro() -> void:
	G.camp.pickup.global_transform = G.camp.pickup_home
	if _engine:
		_engine.queue_free()
		_engine = null
	if _cam:
		_cam.queue_free()
		_cam = null
	G.player.cam.make_current()
	_place_at_door()
	cine = false
	G.player.frozen = false
	go("wood")

## Pritsche im Wartestand (Reh erlegt): Zeit springt bis kurz vor den 18-Uhr-Funk
func rest_until_call() -> void:
	var h := fmod(G.time, 24.0)
	if h >= 17.5:
		think(G.L("George meldet sich bestimmt gleich.", "George will call any minute."))
		return
	G.player.frozen = true
	G.hud.fade_out(func():
		G.time += 17.75 - h
		G.player.stamina = 100.0
		G.player.frozen = false
		G.hud.stamp(G.L("17:45", "5:45 pm"), 2.5))

func _place_at_door() -> void:
	var p: Vector3 = G.camp.pickup_home * Vector3(0.0, 0, -3.2)
	var C := Vector3(G.CAMP.x, 0, G.CAMP.y)
	G.player.spawn(p, rad_to_deg(atan2(-(C.x - p.x), -(C.z - p.z))))

# ---------------- Feuerholz ----------------
## Astbündel am Waldrand, 13–24 m vom Camp, gut verteilt; Gras an den Stellen entfernt, damit man sie sieht
func _spawn_sticks() -> void:
	for s in sticks:
		if is_instance_valid(s["node"]):
			s["node"].queue_free()
	sticks.clear()
	var C := G.CAMP
	var cands := []
	for i in 48:
		var a := TAU * i / 48.0
		for r in [13.0, 16.0, 19.0, 22.0, 24.0]:
			var p: Vector2 = C + Vector2(sin(a), cos(a)) * r
			var d := Terrain.forest_density(p.x, p.y)
			if d < 0.15 or d > 0.6 or Terrain.road_dist(p.x, p.y) < 4.0 or Terrain.in_lake(p.x, p.y, 0.5):
				continue
			cands.append([absf(d - 0.32) + r * 0.004, p])
	cands.sort_custom(func(x, y): return x[0] < y[0])
	var spots := PackedVector3Array()
	for c in cands:
		var p: Vector2 = c[1]
		if sticks.any(func(s): return Vector2(s["pos"].x, s["pos"].z).distance_to(p) < 8.0):
			continue
		var w := Vector3(p.x, Terrain.height_at(p.x, p.y), p.y)
		sticks.append({"pos": w, "node": _stick_mesh(w, sticks.size()), "taken": false})
		spots.append(Vector3(p.x, p.y, 2.6))
		if sticks.size() >= 5:
			break
	Terrain.clear_spots = spots
	if G.world and G.world.grass:
		G.world.grass.call("invalidate")

## Reisig, zum Trocknen kegelförmig aufgestellt: ragt über das Gras und ist von weitem zu sehen
func _stick_mesh(w: Vector3, idx: int) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = w
	n.rotation.y = idx * 2.1 + 0.4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.46, 0.32, 0.2)
	m.roughness = 0.95
	var cut := StandardMaterial3D.new()
	cut.albedo_color = Color(0.72, 0.58, 0.4)
	cut.roughness = 0.9
	for i in 6:
		var a := TAU * i / 6.0 + (i % 2) * 0.2
		var lean := 0.36 + (i % 3) * 0.05
		var ln := 1.55 + (i % 3) * 0.15
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.035 + (i % 2) * 0.01
		cm.bottom_radius = cm.top_radius * 1.4
		cm.height = ln
		cm.radial_segments = 7
		cm.material = m
		mi.mesh = cm
		var dir := Vector3(sin(a), 0, cos(a))
		var b := Basis(dir.cross(Vector3.UP).normalized(), lean) # Spitze zur Mitte
		mi.basis = b
		mi.position = dir * (sin(lean) * ln * 0.5 - 0.06) + Vector3.UP * cos(lean) * ln * 0.5
		n.add_child(mi)
		var ce := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = cm.top_radius * 0.95
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 0.02
		cyl.radial_segments = 7
		cyl.material = cut
		ce.mesh = cyl
		ce.position = Vector3(0, ln * 0.5 + 0.005, 0)
		mi.add_child(ce)
	return n

func _nearest_stick() -> Variant:
	var best = null
	var bd := 1e9
	var pp := G.player.global_position
	for s in sticks:
		if s["taken"]:
			continue
		var d: float = pp.distance_to(s["pos"])
		if d < bd:
			bd = d
			best = s
	return best

func _sticks_taken() -> int:
	return sticks.filter(func(s): return s["taken"]).size()

func _take_stick(s: Dictionary) -> void:
	if s["taken"] or G.camp.wood >= 4:
		return
	s["taken"] = true
	s["node"].visible = false
	G.camp.wood += 1
	Sfx.snap(s["pos"], 0.7)

# ---------------- Rehjagd ----------------
## Lichtung 80–130 m vom Camp: wenig Wald, flach, abseits der Straße und weit weg von der Höhle
func _find_hunt_spot() -> Vector2:
	var best := Vector2(G.CAMP.x + 90.0, G.CAMP.y)
	var bs := 1e9
	for i in 48:
		var a := TAU * i / 48.0
		for r in [85.0, 105.0, 125.0]:
			var p: Vector2 = G.CAMP + Vector2(sin(a), cos(a)) * r
			if absf(p.x) > G.HALF - 40.0 or absf(p.y) > G.HALF - 40.0 or Terrain.in_lake(p.x, p.y, 3.0):
				continue
			if Terrain.road_dist(p.x, p.y) < 30.0 or p.distance_to(Vector2(G.lair["x"], G.lair["z"])) < 180.0:
				continue
			var s: float = Terrain.forest_density(p.x, p.y) * 3.0 + Terrain.slope_at(p.x, p.y) * 4.0 + r * 0.004
			if s < bs:
				bs = s
				best = p
	return best

func _track_pts() -> Array:
	var C := G.CAMP
	var dir := (C - hunt_spot).normalized()
	var side := Vector2(-dir.y, dir.x)
	var out := []
	for i in 14:
		var p := hunt_spot + dir * (34.0 - i * 1.7) + side * (0.18 if i % 2 == 0 else -0.18)
		out.append(Vector3(p.x, Terrain.height_at(p.x, p.y), p.y))
	return out

## Trittsiegel am Wildwechsel (dunkle, paarige Abdrücke)
func _build_tracks() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.11, 0.07)
	m.roughness = 1.0
	var pts := _track_pts()
	var dir := (hunt_spot - G.CAMP).normalized()
	var yaw := atan2(-dir.x, -dir.y)
	for p in pts:
		for s in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = 0.05
			cm.height = 0.012
			cm.radial_segments = 8
			mi.mesh = cm
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			var off: Vector3 = Vector3(cos(yaw), 0, -sin(yaw)) * s * 0.04
			mi.global_position = p + off + Vector3.UP * 0.02
			mi.rotation.y = yaw
			mi.scale = Vector3(0.8, 1.0, 1.6)

func _spawn_hunt_deer() -> void:
	var W = G.wildlife
	var s := hunt_spot
	var doe = W.make("deer", s.x, s.y, 0)
	doe.state = "idle"
	var kid = W.make("deer", s.x + 2.0, s.y + 1.5, 2, 0.62)
	kid.mother = doe
	kid.state = "follow"
	var buck = W.make("deer", s.x - 4.0, s.y + 3.0, 1)
	buck.state = "idle"
	flags["deer_t"] = 0.0

## Pflichtjagd: sind alle Rehe der Lichtung weg und der Spieler weit genug, kommen neue
func _keep_deer(p2: Vector2) -> void:
	if flags.has("deer"):
		return
	var near: int = G.wildlife.animals.filter(func(a): return a.kind == "deer" and a.alive and not a.young and Vector2(a.position.x, a.position.z).distance_to(hunt_spot) < 120.0).size()
	if near == 0 and p2.distance_to(hunt_spot) > 90.0:
		_spawn_hunt_deer()

func _cam_at_spot() -> bool:
	for o in G.placed:
		if o["type"] == "trailcam" and Vector2(o["pos"].x, o["pos"].z).distance_to(hunt_spot) < 50.0:
			return true
	return false

# ---------------- Edwins Hütte ----------------
func _build_hut_props() -> void:
	var root := Vector3(G.HUT.x, Terrain.height_at(G.HUT.x, G.HUT.y), G.HUT.y)
	var mk := func(mesh: Mesh, c: Color, p: Vector3, s := Vector3.ONE) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		mi.material_override = m
		add_child(mi)
		mi.global_position = root + p
		mi.scale = s
		return mi
	# Teller mit verschimmeltem Essen
	var plate := CylinderMesh.new()
	plate.top_radius = 0.13
	plate.bottom_radius = 0.1
	plate.height = 0.025
	mk.call(plate, Color(0.9, 0.88, 0.82), Vector3(1.75, 0.905, -1.3))
	var food := SphereMesh.new()
	food.radius = 0.08
	food.height = 0.07
	mk.call(food, Color(0.42, 0.47, 0.32), Vector3(1.75, 0.93, -1.3), Vector3(1.0, 0.6, 0.8))
	mk.call(food, Color(0.72, 0.76, 0.66), Vector3(1.79, 0.95, -1.27), Vector3(0.45, 0.35, 0.4))
	# leerer Gewehrständer an der Ostwand: zwei Haken, heller Abdruck, wo das Gewehr hing
	var peg := BoxMesh.new()
	peg.size = Vector3(0.12, 0.05, 0.05)
	for y in [1.25, 1.6]:
		mk.call(peg, Color(0.3, 0.2, 0.12), Vector3(2.78, y, 0.6))
	var ghost := BoxMesh.new()
	ghost.size = Vector3(0.01, 0.45, 1.05)
	mk.call(ghost, Color(0.66, 0.55, 0.42), Vector3(2.83, 1.42, 0.6))
	G.world.add_interactable(root + Vector3(1.75, 1.0, -1.3), func(): return G.L("Teller ansehen", "Look at the plate"), func():
		flags["plate"] = true
		think(G.L("Das Essen ist verschimmelt. Das steht schon seit Tagen hier.", "The food has gone mouldy. It's been sitting here for days.")), 1.6)
	G.world.add_interactable(root + Vector3(2.7, 1.4, 0.6), func(): return G.L("Gewehrständer ansehen", "Look at the gun rack"), func():
		flags["rack"] = true
		think(G.L("Der Gewehrständer ist leer. Edwin ist mit dem Gewehr los.", "The gun rack is empty. Edwin left with his rifle.")), 1.8)

func _hut_step(p2: Vector2) -> void:
	var d := p2.distance_to(G.HUT)
	if d < 40.0 and _once("hut_near"):
		think(G.L("Da ist die Hütte. Kein Licht. Kein Rauch.", "There's the hut. No light. No smoke."))
	if d < 4.5 and _once("hut_in"):
		think(G.L("Hallo? Edwin? … Die Tür steht offen.", "Hello? Edwin? … The door's open."))
		think(G.L("Niemand da.", "Nobody here."))
	if G.read_hut and _once("hut_read"):
		think(G.L("Nur Jagdnotizen. Der letzte Eintrag ist zehn Tage alt – danach sind Seiten herausgerissen.", "Just hunting notes. The last entry is ten days old – after that, pages have been torn out."))
	if G.read_hut and (flags.has("plate") or flags.has("rack") or d > 30.0) and not G.hud.say_busy() and _once("hut_done"):
		think(G.L("Edwin ist nicht hier. Ich sollte zurück und George Bescheid geben.", "Edwin isn't here. I should head back and let George know."))
		after(func(): go("return"))

# ---------------- Rückweg: etwas folgt ----------------
func _stalker(dt: float, p2: Vector2) -> void:
	if _crumbs.is_empty() or p2.distance_to(_crumbs[-1]) > 1.5:
		_crumbs.append(p2)
	var cr = G.creature
	if p2.distance_to(G.CAMP) < 28.0:
		if _st.get("on", false):
			_st["on"] = false
			cr.data = {}
			_park_creature()
			think(G.L("Die Schritte sind weg.", "The footsteps are gone."))
		think(G.L("Ich muss George Bescheid geben.", "I have to tell George."))
		go("report1")
		return
	if cr.state != "script": # angeschossen o. Ä.: die KI hat übernommen
		return
	if not _st.get("on", false):
		if p2.distance_to(G.HUT) > 45.0 and _crumbs.size() > 30:
			_st = {"on": true, "i": 0.0, "mode": "follow", "t": 0.0, "still": 0.0, "acc": 0.0, "moved": 0.0}
			_put_creature(_crumb_at(0.0))
		return
	var last: Vector2 = _st.get("last", p2)
	_st["last"] = p2
	_st["spd"] = lerpf(float(_st.get("spd", 0.0)), last.distance_to(p2) / maxf(dt, 0.001), minf(1.0, dt * 6.0))
	var speed: float = _st["spd"]
	var target_i := maxf(0.0, float(_crumbs.size() - 1) - 32.0 / 1.5)
	var cp := Vector2(cr.global_position.x, cr.global_position.z)
	_st["t"] += dt
	match _st["mode"]:
		"follow":
			cr.data = {"tense": cp.distance_to(p2) < 45.0}
			if speed > 0.6:
				_st["still"] = 0.0
				var cs := clampf(speed * 1.02 + (target_i - float(_st["i"])) * 0.25, 0.0, 7.5)
				var ni := minf(target_i, float(_st["i"]) + cs * dt / 1.5)
				var np := _crumb_at(ni)
				var step_d := np.distance_to(cp)
				_st["i"] = ni
				_put_creature(np, (np - cp) if step_d > 0.01 else Vector2.ZERO)
				cr.cur_speed = step_d / maxf(dt, 0.001)
				_st["acc"] += step_d
				_st["moved"] += step_d
				if _st["acc"] > 1.15:
					_st["acc"] = 0.0
					Sfx.footstep_at(cr.global_position + Vector3.UP * 0.2, "leaves", 0.6)
				if _st["moved"] > 25.0 and _once("stalk_steps"):
					think(G.L("Da sind Schritte hinter mir … im selben Takt wie meine.", "There are footsteps behind me … in step with mine."))
			else:
				cr.cur_speed = 0.0
				_st["still"] += dt
				if _st["still"] > 1.5 and _st["moved"] > 25.0 and _once("stalk_stop"):
					think(G.L("Es bleibt stehen. Genau wie ich.", "It stops. Just like me."))
			if cp.distance_to(p2) < 70.0 and cr.player_sees():
				_st["mode"] = "dart"
				_st["t"] = 0.0
				var away := (cp - p2).normalized()
				var side := Vector2(-away.y, away.x) * (1.0 if randf() < 0.5 else -1.0)
				_st["to"] = cp + side * 18.0 + away * 10.0
				Sfx.snap(cr.global_position, 1.0)
				if _once("stalk_seen"):
					think(G.L("Da! Zwischen den Bäumen … Was war das?!", "There! Between the trees … What was that?!"))
		"dart":
			var to: Vector2 = _st["to"]
			var dv := to - cp
			var stp := minf(dv.length(), 9.0 * dt)
			if dv.length() > 0.3:
				_put_creature(cp + dv.normalized() * stp, dv)
				cr.cur_speed = 9.0
			if _st["t"] > 2.5:
				_st["mode"] = "hidden"
				_st["t"] = 0.0
				cr.cur_speed = 0.0
				_park_creature()
		"hidden":
			if _st["t"] > 8.0:
				var ni := maxf(0.0, target_i - 9.0)
				var np := _crumb_at(ni)
				var look: Vector3 = -G.player.cam.global_transform.basis.z
				var to_p := Vector2(np.x - p2.x, np.y - p2.y).normalized()
				if to_p.dot(Vector2(look.x, look.z).normalized()) < 0.2:
					_st["i"] = ni
					_st["mode"] = "follow"
					_put_creature(np)

func _crumb_at(i: float) -> Vector2:
	if _crumbs.is_empty():
		return G.HUT
	var a := clampi(int(floor(i)), 0, _crumbs.size() - 1)
	var b := mini(a + 1, _crumbs.size() - 1)
	return (_crumbs[a] as Vector2).lerp(_crumbs[b], i - floor(i))

func _put_creature(p: Vector2, dir := Vector2.ZERO) -> void:
	var cr = G.creature
	cr.global_position = Vector3(p.x, Terrain.height_at(p.x, p.y), p.y)
	if dir.length() > 0.01:
		cr.heading = atan2(-dir.x, -dir.y)

## außer Sicht an der Höhle
func _park_creature() -> void:
	var cr = G.creature
	var l := G.lair
	cr.global_position = Vector3(l["x"], Terrain.height_at(l["x"], l["z"]), l["z"])
	cr.cur_speed = 0.0

# ---------------- Nacht im Bauwagen ----------------
func sleep() -> void:
	if step != "sleep":
		return
	step = "sleeping"
	G.player.frozen = true
	G.hud.say_clear()
	get_tree().create_timer(0.6).timeout.connect(func():
		var tw := create_tween()
		tw.tween_property(G.hud.fade, "color:a", 1.0, 1.2)
		tw.tween_callback(_night_sequence))

func _night_sequence() -> void:
	cine = true
	think(G.L("Tür zu. Riegel vor. … Endlich Ruhe.", "Door shut. Bolted. … Finally some peace."), 3.5)
	var pk: Vector3 = G.camp.cabin.global_position
	var cr = G.creature
	var t := get_tree()
	var at := func(sec: float, cb: Callable) -> void:
		t.create_timer(sec).timeout.connect(cb)
	at.call(4.5, func():
		G.nights = maxi(G.nights, 1)
		G.time = maxf(G.time, 24.0 + 2.65)
		G.hud.stamp("02:40", 2.5))
	at.call(7.5, func():
		_put_creature(Vector2(pk.x + 6.0, pk.z + 4.0))
		Sfx.thump(cr.global_position, 1.0)
		G.hud.caption("thump", cr.global_position))
	at.call(9.0, func(): think(G.L("… Was war das?", "… What was that?"), 2.5))
	at.call(11.5, func():
		_put_creature(Vector2(pk.x + 2.5, pk.z + 2.0))
		Sfx.breath(cr.global_position)
		G.hud.caption("breath", cr.global_position))
	at.call(13.5, func():
		Sfx.knock(G.camp.cabin.door_pos(), 2, 0.8)
		G.hud.caption("knock", G.camp.cabin.door_pos()))
	at.call(15.0, func(): think(G.L("Da ist etwas. Direkt am Wagen.", "Something's out there. Right by the trailer."), 3.0))
	at.call(18.0, func():
		Sfx.thump(pk, 1.2)
		Sfx.play3d("thump", pk + Vector3.UP, 0.0, 0.7, 30.0, 4.0)
		G.player.shake = 1.2)
	at.call(19.0, func(): think(G.L("Der Wagen wackelt!", "The trailer is rocking!"), 2.5))
	at.call(20.6, func(): _slash_tire(0.0)) # die Reifen (morgens entdeckt)
	at.call(21.5, func(): _slash_tire(1.0))
	at.call(22.5, func():
		_put_creature(Vector2(pk.x - 25.0, pk.z - 20.0))
		Sfx.snap(cr.global_position, 1.0)
		G.hud.caption("snap", cr.global_position))
	at.call(24.0, func(): think(G.L("… Es entfernt sich.", "… It's moving away."), 2.5))
	at.call(27.0, func(): think(G.L("Ganz ruhig. Nur ein Tier. Schlaf weiter.", "Easy. Just an animal. Go back to sleep."), 3.5))
	at.call(31.5, func(): _morning(true))

## Zischen am Pickup in der ersten Nacht (Aufnahme; ohne sie still wie bisher)
func _slash_tire(side: float) -> void:
	if not Sfx.rec.has("tire"):
		return
	var pp: Vector3 = G.camp.pickup_home.origin + Vector3(0, 0.4, 0) + G.camp.pickup_home.basis.x * lerpf(-1.0, 1.0, side)
	Sfx.play3d("tire", pp, -2.0, randf_range(0.9, 1.05), 60.0, 6.0)
	G.hud.caption("tire", pp)

func _morning(slept: bool) -> void:
	_park_creature()
	G.creature.set_state("rest")
	G.creature.data = {}
	G.camp.set_tires_flat(true)
	if slept:
		G.time = maxf(G.time, 24.0 + 6.65)
		G.day = maxi(G.day, 2)
		G.nights = maxi(G.nights, 1)
		G.player.hp = 100.0
		G.player.stamina = 100.0
		G.camp.toggle_door(true, false)
		var dp: Vector3 = G.camp.cabin.door_outside
		var pp: Vector3 = G.camp.pickup_home.origin
		G.player.spawn(dp, rad_to_deg(atan2(-(pp.x - dp.x), -(pp.z - dp.z))))
		G.hud.stamp(G.L("Tag 2 · 06:40", "Day 2 · 06:40"), 2.5)
		var tw := create_tween()
		tw.tween_interval(1.0)
		tw.tween_property(G.hud.fade, "color:a", 0.0, 2.0)
	cine = false
	G.player.frozen = false
	step = "call_d2"
	think(G.L("Morgen. Kalt.", "Morning. Cold."), 2.5)
	think(G.L("Moment … die Reifen! Alle vier zerstochen!", "Wait … the tyres! All four slashed!"))
	think(G.L("Damit komme ich hier nicht mehr weg. Ich muss George anfunken.", "I'm not getting out of here like this. I have to radio George."))

# ---------------- Routenbremse (Tag 1, Nacht 1) ----------------
func _zones() -> Array:
	var C := G.CAMP
	var camp := [[C, C, 45.0]]
	match step:
		"intro", "wood", "fire", "gen", "crate", "call1", "report1", "sleep":
			return camp
		"hunt", "wait", "call18":
			return camp + [[C, hunt_spot, 26.0], [hunt_spot, hunt_spot, 60.0]]
		"hut", "return":
			var z := camp + [[C, hunt_spot, 26.0], [hunt_spot, hunt_spot, 60.0], [G.HUT, G.HUT, 45.0]]
			var road: Array[Vector2] = Terrain.road
			for i in road.size() - 1:
				z.append([road[i], road[i + 1], 24.0])
			return z
	return []

## Bewegung nach außen wird mit wachsendem Abstand zur Route gedämpft, ab 22 m geht es nicht weiter
func brake(pos: Vector3, v: Vector3) -> Vector3:
	if not scripted() or G.day >= 2:
		return v
	var zs := _zones()
	if zs.is_empty():
		return v
	var p := Vector2(pos.x, pos.z)
	var best := 1e9
	var near := p
	for z in zs:
		var q := Geometry2D.get_closest_point_to_segment(p, z[0], z[1])
		var d: float = p.distance_to(q) - float(z[2])
		if d < best:
			best = d
			near = q
	if best <= 0.0:
		return v
	var out := (p - near).normalized()
	var vo := Vector2(v.x, v.z)
	var o := vo.dot(out)
	if o <= 0.0:
		return v
	var k := clampf(1.0 - best / 22.0, 0.0, 1.0)
	vo -= out * o * (1.0 - k * k)
	if best > 7.0 and _brake_t <= 0.0 and not G.hud.say_busy():
		_brake_t = 14.0
		think(_wrong_way())
	return Vector3(vo.x, v.y, vo.y)

func _wrong_way() -> String:
	match step:
		"hunt", "wait":
			return G.L("Das ist die falsche Richtung. Ich wollte doch zu den Rehen.", "That's the wrong way. I wanted to go to the deer.") if not flags.has("deer") else G.L("Falsche Richtung. Zurück ins Lager.", "Wrong way. Back to camp.")
		"hut":
			return G.L("Das ist die falsche Richtung. Die Hütte liegt an der Straße.", "That's the wrong way. The hut is on the road.")
		"return", "call18":
			return G.L("Nicht da lang. Ich muss zurück ins Lager.", "Not that way. I have to get back to camp.")
		"report1", "sleep":
			return G.L("Im Dunkeln gehe ich da nicht rein. Ich bleibe beim Lager.", "I'm not going in there in the dark. I'm staying at camp.")
	return G.L("Erst mal das Camp einrichten.", "Set up camp first.")

# ---------------- Falscher George (ab Nacht 3) ----------------
func _fake_george(h: float, p2: Vector2) -> void:
	var st: String = fake.get("state", "")
	if st == "" and G.nights >= 3 and (h >= 0.5 and h < 3.5) and _radio_dist() < 30.0 and G.camp.has_power() and not G.hud.say_busy():
		_fake_call()
	elif st == "called":
		var fp := Vector2(float(fake["x"]), float(fake["z"]))
		if p2.distance_to(fp) < 18.0 and G.night_factor() > 0.4:
			_ambush()
		elif h >= 6.0 and h < 18.0:
			fake["state"] = "debrief"
	elif st == "sprung" and h >= 6.0 and h < 18.0:
		fake["state"] = "debrief"

func _fake_call() -> void:
	var s := Vector2.INF
	var rng := RandomNumberGenerator.new()
	rng.seed = G.seed_value + 31
	for i in 40:
		var a := rng.randf() * TAU
		var p := G.CAMP + Vector2(sin(a), cos(a)) * rng.randf_range(150.0, 220.0)
		if absf(p.x) > G.HALF - 30.0 or absf(p.y) > G.HALF - 30.0 or Terrain.in_lake(p.x, p.y, 2.0):
			continue
		s = p
		break
	if s == Vector2.INF:
		return
	fake = {"state": "called", "x": s.x, "z": s.y, "night": G.nights}
	var m := int(round(G.CAMP.distance_to(s) / 10.0)) * 10
	Sfx.ghost_radio(G.camp.cabin.radio_pos)
	G.hud.say(G.L("…Hier George. … Hören Sie mich?", "…George here. … Do you read me?"), "fake")
	G.hud.say(G.L("Edwin … Edwin, sind Sie das? Kommen Sie zur alten Fichte, %d Meter %s vom Camp. Schnell." % [m, _dir_adj(s)], "Edwin … Edwin, is that you? Come to the old spruce, %d metres %s of camp. Quickly." % [m, _dir_word(s, true)]), "fake")
	G.hud.say(G.L("Ich habe … etwas gefunden. Kommen Sie allein. Ende.", "I've … found something. Come alone. Over."), "fake")
	think(G.L("George? Um diese Uhrzeit?", "George? At this hour?"))

func _ambush() -> void:
	fake["state"] = "sprung"
	var cr = G.creature
	if not cr.alive:
		return
	var pp: Vector3 = G.player.global_position
	var back := Vector3(sin(G.player.yaw), 0, cos(G.player.yaw)) * 24.0
	var q := pp + back
	cr.global_position = Vector3(q.x, Terrain.height_at(q.x, q.z), q.z)
	cr.heading = atan2(-(pp.x - q.x), -(pp.z - q.z))
	cr.roar()
	cr.set_state("charge")
	think(G.L("Das war nicht George!", "That wasn't George!"), 3.0)

func _debrief() -> void:
	fake["state"] = "done"
	me(G.L("George, was wollten Sie heute Nacht? Sie haben mich gerufen.", "George, what did you want last night? You called me."))
	george(G.L("Ich? Heute Nacht? Nein. Um die Zeit schlafe ich wie ein Stein.", "Me? Last night? No. At that hour I sleep like a log."))
	george(G.L("Und Edwin soll ich Sie genannt haben? … Das war nicht ich.", "And I called you Edwin? … That wasn't me."))
	george(G.L("Wer auch immer das war: Antworten Sie nachts nicht mehr. Ende.", "Whoever that was: don't answer at night anymore. Over."))
	after(func(): G.add_evidence(G.L("Gefälschter Funkspruch", "Faked radio call"), 2))

func _dir_word(p: Vector2, en := false) -> String:
	var dx := p.x - G.CAMP.x
	var dz := p.y - G.CAMP.y
	var c := G.compass_name(rad_to_deg(atan2(dx, -dz)))
	if G.lang == "en" or en:
		return {"N": "north", "NE": "northeast", "E": "east", "SE": "southeast", "S": "south", "SW": "southwest", "W": "west", "NW": "northwest"}.get(c, c)
	return {"N": "Norden", "NO": "Nordosten", "O": "Osten", "SO": "Südosten", "S": "Süden", "SW": "Südwesten", "W": "Westen", "NW": "Nordwesten"}.get(c, c)

# ---------------- Speichern ----------------
func to_save() -> Dictionary:
	var s := step
	if s == "intro":
		s = "wood"
	return {"step": s, "flags": flags, "sticks": sticks.map(func(x): return x["taken"]), "fake": fake,
		"gear": G.items.has_gear, "tires": G.camp.tires_flat, "cdoor": G.camp.cabin.door_open, "can": G.camp.pickup_can.visible}

func from_save(d: Dictionary) -> void:
	step = str(d.get("step", ""))
	flags = d.get("flags", {})
	fake = d.get("fake", {})
	G.items.has_gear = bool(d.get("gear", true))
	G.camp.set_tires_flat(bool(d.get("tires", false)))
	G.camp.toggle_door(bool(d.get("cdoor", true)), false)
	G.camp.pickup_can.visible = bool(d.get("can", true))
	if step == "" or step == "free":
		return
	var taken: Array = d.get("sticks", [])
	_spawn_sticks()
	for i in mini(taken.size(), sticks.size()):
		if taken[i]:
			sticks[i]["taken"] = true
			sticks[i]["node"].visible = false
	if step in ["intro", "wood", "fire", "gen", "crate", "call1", "hunt", "wait", "call18", "hut", "return", "report1", "sleep", "sleeping"]:
		G.creature.set_state("script")
		_park_creature()
	if step == "hunt":
		_spawn_hunt_deer()
	if step == "return":
		_crumbs.clear()
		_st = {}
	if step == "sleeping":
		step = "sleep"
		_morning(true)

# ---------------- Testen: --story=<schritt> ----------------
## Springt direkt in einen Schritt (für Bilder/Tests), Welt wird passend vorbereitet
func debug_jump(s: String) -> void:
	if s == "intro":
		begin()
		return
	begin(false)
	G.camp.pickup.global_transform = G.camp.pickup_home
	var order := ["wood", "fire", "gen", "crate", "call1", "hunt", "wait", "call18", "hut", "return", "report1", "sleep", "call_d2", "trail", "report_d2", "free"]
	var i := order.find(s)
	if i >= order.find("gen"):
		G.camp.fuel = 80.0
		for st in sticks:
			st["taken"] = true
			st["node"].visible = false
	if i >= order.find("crate"):
		G.camp.gas = 60.0
		G.camp.gen_on = true
		G.camp.pickup_can.visible = false
	if i >= order.find("call1"):
		G.items.has_gear = true
		G.crate_ready_day = G.day + 1
	if i >= order.find("hunt"):
		flags["called1"] = true
	if i >= order.find("call_d2"):
		G.day = 2
		G.nights = 1
		G.camp.set_tires_flat(true)
		G.creature.set_state("rest")
	if not G.main.args.has("pos"):
		_place_at_door()
	print("Jagdplatz: ", hunt_spot, "  Hütte: ", G.HUT, "  Holz: ", sticks.map(func(s): return Vector2(s["pos"].x, s["pos"].z)))
	go(s)

## „südlich“, „nordöstlich“ … (für „%d Meter … vom Camp“)
func _dir_adj(p: Vector2) -> String:
	var w := _dir_word(p)
	return {"Norden": "nördlich", "Nordosten": "nordöstlich", "Osten": "östlich", "Südosten": "südöstlich", "Süden": "südlich", "Südwesten": "südwestlich", "Westen": "westlich", "Nordwesten": "nordwestlich"}.get(w, w)
