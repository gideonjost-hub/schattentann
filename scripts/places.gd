extends Node3D
## Verlassene Orte: Feuerwachturm, Autowrack, Zeltlager, Holzeinschlag, Bildstock (Lage: G.PLACES).
## Jeder Ort erzählt von Leuten, die vor Edwin hier waren, verrät dabei etwas über das Biest (und wie man es überlebt),
## gibt einen Beweispunkt und einmalig Vorräte. Entdeckte Orte stehen auf der Karte; vom Turm aus sieht man die übrigen.

const S := preload("res://scripts/story.gd")
const TOWER_H := 9.0

## Kopfzeile, Text (de, en) und Gedanke beim Entdecken
var INFO := {
	"turm": {"name": ["Feuerwachturm", "Fire lookout"], "head": ["Wachbuch, Sommer 1961", "Lookout log, summer 1961"],
		"see": ["Ein alter Feuerwachturm. Von da oben müsste man das ganze Tal sehen.", "An old fire lookout. From up there you should see the whole valley."],
		"text": ["9. Aug. Kein Rauch, kein Gewitter. Am Kahlschlag geht jemand spazieren, nachts, ohne Licht. Sehr groß.\n\n11. Aug. Er geht nie quer über die Lichtung. Immer am Rand, von Stamm zu Stamm, und immer so, dass der Wind von uns zu ihm steht. Wie ein Wolf.\n\n12. Aug. Ich habe meine Jacke unten an die Leiter gehängt und bin mit dem Wind im Gesicht zum Bach gegangen. Er ist die halbe Nacht um die Jacke herumgeschlichen.\n\n14. Aug. Er weiß jetzt, dass ich hier oben bin. Er klopft an die Streben.",
			"9 Aug. No smoke, no storms. Someone is out walking by the clearing at night, without a light. Very tall.\n\n11 Aug. He never crosses the clearing. Always along the edge, trunk to trunk, and always so that the wind blows from us to him. Like a wolf.\n\n12 Aug. I hung my jacket at the foot of the ladder and walked to the stream with the wind in my face. He crept around that jacket half the night.\n\n14 Aug. He knows I'm up here now. He's knocking on the struts."]},
	"wrack": {"name": ["Autowrack", "Wrecked car"], "head": ["Zettel aus dem Handschuhfach, Oktober 1974", "Note from the glove box, October 1974"],
		"see": ["Ein Wagen. Mitten im Wald, die Räder überwachsen. Der steht seit Jahrzehnten hier.", "A car. In the middle of the forest, its wheels overgrown. It has been here for decades."],
		"text": ["Falls uns jemand findet: Familie Brandt, drei Personen. Wir sind von der Straße abgekommen, weil etwas darauf stand.\n\nEs ist auf uns losgerannt und vor der Haube stehen geblieben. Einfach stehen geblieben. Hat geschrien. Ich habe gehupt und nicht losgelassen, und nach einer Weile ist es gegangen.\n\nJürgen ist zur Straße gelaufen, Hilfe holen. Gerannt. Wir haben gehört, wie es umgedreht ist.\n\nWenn es kommt: nicht rennen. Bitte nicht rennen.",
			"If anyone finds us: the Brandt family, three people. We left the road because something was standing on it.\n\nIt ran straight at us and stopped in front of the hood. Just stopped. Screamed. I leaned on the horn and didn't let go, and after a while it left.\n\nJürgen went to the road to get help. He ran. We heard it turn around.\n\nIf it comes: don't run. Please don't run."]},
	"zelte": {"name": ["Zeltlager", "Tent camp"], "head": ["Kassettenhülle, beschriftet, Mai 1987", "Cassette sleeve with handwriting, May 1987"],
		"see": ["Drei Zelte, alle aufgeschlitzt. Von außen.", "Three tents, all slashed open. From the outside."],
		"text": ["SEITE A – Vogelstimmen, Exkursion Prof. Lindner\nSEITE B – nicht überspielen!!\n\nIn der zweiten Nacht lief der Rekorder weiter. Man hört, wie es zwischen den Zelten steht und riecht. Vier Minuten lang. Katrin und ich lagen im Farn und haben die Luft angehalten, bis es weiter war. Dann wieder. Und wieder.\n\nMarkus hat geatmet.",
			"SIDE A – birdsong, Prof. Lindner's field trip\nSIDE B – do not tape over!!\n\nOn the second night the recorder kept running. You can hear it standing between the tents, sniffing. For four minutes. Katrin and I lay in the ferns and held our breath until it moved on. Then again. And again.\n\nMarkus breathed."]},
	"holz": {"name": ["Holzeinschlag", "Logging site"], "head": ["Aushang der Forstverwaltung, November 1992", "Forestry notice, November 1992"],
		"see": ["Ein aufgegebener Einschlag. Die Motorsäge liegt noch im Schnitt.", "An abandoned logging site. The chainsaw is still in the cut."],
		"text": ["Die Arbeiten im Abschnitt 7 sind bis auf Weiteres eingestellt.\n\nVon Hand darunter:\nBis auf Weiteres heißt für immer. Holger hat ihm mit dem Harvester das Bein erwischt, seitdem hinkt es und kommt nicht mehr hinterher, wenn man geradeaus läuft. Zwei Tage später war das Bein wieder heil. Es schläft irgendwo unter Felsen und wacht gesund auf.\n\nSolange es dieses Nest hat, braucht ihr gar nicht erst anzufangen.",
			"Work in section 7 is suspended until further notice.\n\nHandwritten below:\nUntil further notice means forever. Holger caught its leg with the harvester; after that it limped and couldn't keep up if you ran in a straight line. Two days later the leg was fine again. It sleeps somewhere under rocks and wakes up healed.\n\nAs long as it has that nest, don't even bother starting."]},
	"bild": {"name": ["Bildstock", "Wayside shrine"], "head": ["Inschrift, 1893, mehrfach nachgeritzt", "Inscription, 1893, recarved many times"],
		"see": ["Ein Bildstock. Die Blumen darunter sind … frisch.", "A wayside shrine. The flowers beneath it are … fresh."],
		"text": ["DEM, DER UMGEHT\n\nGib ihm Fleisch, so geht es vorüber.\nZeig ihm Feuer, so bleibt es fern.\nRuft es dich beim Namen, so schweig.\nSpringt es, so weiche. Es springt nur geradeaus.\n\nDarunter elf Namen. Der letzte ist nicht verwittert.",
			"TO THE ONE THAT WALKS\n\nGive it meat and it will pass.\nShow it fire and it stays away.\nIf it calls your name, be silent.\nIf it leaps, step aside. It only leaps straight ahead.\n\nBelow, eleven names. The last one isn't weathered."]},
}

var found := {} # gelesen (Beweis)
var looted := {}
var seen := {} # auf der Karte
var note_at := {} # id -> Stelle des Schriftstücks
var loot_at := {}
var tower := {} # Eintrag in hunt.stands
var _loot_nodes := {}
var _t := 0.0

func _ready() -> void:
	G.places = self
	_tower(G.PLACES["turm"])
	_wreck(G.PLACES["wrack"])
	_tents(G.PLACES["zelte"])
	_logging(G.PLACES["holz"])
	_shrine(G.PLACES["bild"])

# ---------------- Aufbau ----------------
func _m(c: Color, rough := 0.9) -> StandardMaterial3D:
	return G.story._mat(c, rough)

func _root(p: Vector3, yaw: float) -> Node3D:
	var r := Node3D.new()
	add_child(r)
	r.position = Vector3(p.x, Terrain.height_at(p.x, p.y), p.y)
	r.rotation.y = yaw
	return r

## unsichtbarer Klotz zum Anstoßen (Ebene 1 Spieler, 2 Sicht/Steine)
func _solid(r: Node3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 3
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	b.position = pos
	b.rotation = rot
	r.add_child(b)

func _paper(r: Node3D, id: String, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = S._bx(Vector3(0.2, 0.012, 0.27))
	mi.material_override = G.story._mat(Color(0.86, 0.82, 0.7), 0.95, Color(0.16, 0.15, 0.12))
	mi.position = pos
	mi.rotation = rot
	r.add_child(mi)
	note_at[id] = r.to_global(pos)

func _loot(r: Node3D, id: String, pos: Vector3, col: Color) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = pos
	var B := S.Batch.new()
	B.add(S._bx(Vector3(0.5, 0.28, 0.32)), _m(col), S._xf(Vector3(0, 0.14, 0)))
	B.add(S._bx(Vector3(0.52, 0.05, 0.34)), _m(col.darkened(0.3)), S._xf(Vector3(0, 0.29, 0)))
	B.add(S._bx(Vector3(0.1, 0.06, 0.02)), _m(Color(0.6, 0.58, 0.5), 0.4), S._xf(Vector3(0, 0.24, 0.17)))
	B.commit(n)
	loot_at[id] = r.to_global(pos + Vector3.UP * 0.2)
	_loot_nodes[id] = n

func _tower(p: Vector3) -> void:
	var r := _root(p, 0.4)
	var B := S.Batch.new()
	var wood := _m(Color(0.36, 0.29, 0.21))
	var dark := _m(Color(0.23, 0.18, 0.14))
	var roof := _m(Color(0.3, 0.13, 0.1))
	var H := TOWER_H
	for c: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		var lean := atan2(0.75, H)
		B.add(S._bx(Vector3(0.24, H + 0.1, 0.24)), wood, S._xf(Vector3(c[0] * 1.75, H * 0.5, c[1] * 1.75), Vector3(-c[1] * lean, 0, c[0] * lean)))
		_solid(r, Vector3(0.3, H, 0.3), Vector3(c[0] * 1.75, H * 0.5, c[1] * 1.75))
	for lv in 3: # Querstreben
		var y0 := 0.6 + lv * 2.8
		var w0 := lerpf(2.1, 1.4, y0 / H)
		for s: float in [-1.0, 1.0]:
			for t: float in [-1.0, 1.0]:
				var ln := Vector2(w0 * 2.0, 2.5).length()
				B.add(S._bx(Vector3(ln, 0.1, 0.06)), dark, S._xf(Vector3(0, y0 + 1.25, s * w0), Vector3(0, 0, t * atan2(2.5, w0 * 2.0))))
				B.add(S._bx(Vector3(0.06, 0.1, ln)), dark, S._xf(Vector3(s * w0, y0 + 1.25, 0), Vector3(t * atan2(2.5, w0 * 2.0), 0, 0)))
	# Kanzel: Boden, Brüstung, Eckpfosten, Dach
	B.add(S._bx(Vector3(3.4, 0.12, 3.4)), wood, S._xf(Vector3(0, H, 0)))
	_solid(r, Vector3(3.4, 0.12, 3.4), Vector3(0, H, 0))
	for s: float in [-1.0, 1.0]:
		B.add(S._bx(Vector3(3.4, 0.95, 0.08)), dark, S._xf(Vector3(0, H + 0.5, s * 1.66)))
		B.add(S._bx(Vector3(0.08, 0.95, 3.4)), dark, S._xf(Vector3(s * 1.66, H + 0.5, 0)))
		_solid(r, Vector3(3.4, 1.1, 0.1), Vector3(0, H + 0.55, s * 1.66))
		_solid(r, Vector3(0.1, 1.1, 3.4), Vector3(s * 1.66, H + 0.55, 0))
		for t: float in [-1.0, 1.0]:
			B.add(S._bx(Vector3(0.12, 2.3, 0.12)), wood, S._xf(Vector3(s * 1.6, H + 1.15, t * 1.6)))
	var hat := CylinderMesh.new()
	hat.top_radius = 0.1
	hat.bottom_radius = 2.9
	hat.height = 1.1
	hat.radial_segments = 4
	B.add(hat, roof, S._xf(Vector3(0, H + 2.8, 0), Vector3(0, PI / 4, 0)))
	G.rain_shelter(r, Vector3(3.6, 3.0, 3.6), Vector3(0, H + 1.5, 0))
	# Leiter an der Seite
	for s: float in [-0.25, 0.25]:
		B.add(S._bx(Vector3(0.07, H + 1.0, 0.07)), wood, S._xf(Vector3(s, H * 0.5 + 0.3, 2.35), Vector3(-0.05, 0, 0)))
	for i in 24:
		B.add(S._bx(Vector3(0.5, 0.045, 0.05)), wood, S._xf(Vector3(0, 0.4 + i * 0.38, 2.56 - i * 0.019)))
	# Tisch mit Wachbuch
	B.add(S._bx(Vector3(0.9, 0.06, 0.5)), wood, S._xf(Vector3(-0.95, H + 0.75, -1.3)))
	B.add(S._bx(Vector3(0.08, 0.75, 0.4)), dark, S._xf(Vector3(-0.6, H + 0.4, -1.3)))
	B.commit(r)
	_paper(r, "turm", Vector3(-0.95, H + 0.8, -1.3), Vector3(0, 0.3, 0))
	_loot(r, "turm", Vector3(1.2, H + 0.06, -1.25), Color(0.28, 0.33, 0.22))
	var foot := r.to_global(Vector3(0, 0, 3.6))
	foot.y = Terrain.height_at(foot.x, foot.z)
	tower = {"root": r, "foot": foot, "top": r.to_global(Vector3(0, H + 0.15, 0.4)), "y0": r.position.y + H, "look": r.rotation.y, "shakes": 0, "solid": true}
	G.hunt.stands.append(tower)

func _wreck(p: Vector3) -> void:
	var r := _root(p, 2.2)
	r.rotation.z = 0.07
	r.rotation.x = -0.05
	var B := S.Batch.new()
	var body := _m(Color(0.36, 0.42, 0.36), 0.7)
	var rust := _m(Color(0.34, 0.19, 0.11))
	var dark := _m(Color(0.05, 0.05, 0.05), 0.5)
	var moss := _m(Color(0.17, 0.23, 0.1))
	B.add(S._bx(Vector3(1.65, 0.5, 4.2)), body, S._xf(Vector3(0, 0.55, 0)))
	B.add(S._bx(Vector3(1.67, 0.16, 4.22)), rust, S._xf(Vector3(0, 0.34, 0)))
	B.add(S._bx(Vector3(1.4, 0.08, 1.7)), body, S._xf(Vector3(0, 1.36, 0.35), Vector3(0.03, 0, 0.06)))
	B.add(S._bx(Vector3(1.36, 0.5, 1.75)), dark, S._xf(Vector3(0, 1.05, 0.35)))
	for s: float in [-0.68, 0.68]:
		for z: float in [-0.5, 1.2]:
			B.add(S._bx(Vector3(0.07, 0.62, 0.07)), body, S._xf(Vector3(s, 1.08, z)))
	B.add(S._bx(Vector3(1.5, 0.05, 1.3)), rust, S._xf(Vector3(0, 1.05, -1.75), Vector3(0.65, 0, 0.04))) # offene Haube
	B.add(S._bx(Vector3(0.05, 0.62, 1.0)), body, S._xf(Vector3(1.2, 0.75, 0.1), Vector3(0, -1.0, 0))) # offene Tür
	B.add(S._bx(Vector3(1.2, 0.05, 0.9)), moss, S._xf(Vector3(0.05, 1.42, 0.5), Vector3(0.03, 0.2, 0.06)))
	B.add(S._bx(Vector3(1.0, 0.05, 0.6)), moss, S._xf(Vector3(-0.1, 0.82, 1.7)))
	for s: float in [-0.8, 0.8]:
		for z: float in [-1.3, 1.35]:
			B.add(S._cy(0.3, 0.3, 0.18, 10), dark, S._xf(Vector3(s, 0.22, z), Vector3(0, 0, PI / 2)))
	for s: float in [-0.55, 0.55]:
		B.add(S._cy(0.1, 0.1, 0.05, 8), _m(Color(0.6, 0.6, 0.52), 0.3), S._xf(Vector3(s, 0.62, -2.11), Vector3(PI / 2, 0, 0)))
	for i in 4: # Kratzer quer über die Tür
		B.add(S._bx(Vector3(0.01, 0.025, 1.3)), rust, S._xf(Vector3(-0.835, 0.5 + i * 0.09, 0.3 + i * 0.05), Vector3(0.18, 0, 0)))
	B.commit(r)
	_solid(r, Vector3(1.7, 1.4, 4.2), Vector3(0, 0.7, 0))
	_paper(r, "wrack", Vector3(1.25, 0.08, 0.75), Vector3(0, 0.5, 0))
	_loot(r, "wrack", Vector3(0.3, 0.03, 2.75), Color(0.42, 0.27, 0.15))

func _tents(p: Vector3) -> void:
	var r := _root(p, 0.0)
	var B := S.Batch.new()
	var cols := [Color(0.5, 0.33, 0.1), Color(0.16, 0.28, 0.36), Color(0.36, 0.14, 0.12)]
	var pole := _m(Color(0.55, 0.55, 0.52), 0.4)
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var q := Vector3(cos(a) * 3.4, 0, sin(a) * 3.4)
		q.y = Terrain.height_at(p.x + q.x, p.y + q.z) - r.position.y
		var yaw := -a + PI / 2
		var cloth := _m(cols[i])
		cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		var bs := Basis(Vector3.UP, yaw)
		var sag: float = [0.15, 0.7, 0.4][i]
		for s: float in [-1.0, 1.0]: # zwei Zeltbahnen, eine eingesunken
			var k := 1.0 - (sag if s > 0.0 else sag * 0.3)
			B.add(S._bx(Vector3(1.5, 0.025, 2.3)), cloth, Transform3D(bs * Basis.from_euler(Vector3(0, 0, -s * 0.9 * k)), q + bs * Vector3(s * 0.52, 0.58 * k, 0)))
		for f in 5: # Fetzen
			B.add(S._bx(Vector3(0.16, 0.015, 0.6)), cloth, Transform3D(bs * Basis.from_euler(Vector3(0.3, f * 1.3, 0.2)), q + bs * Vector3(1.0 + f * 0.17, 0.06, -0.8 + f * 0.42)))
		B.add(S._cy(0.02, 0.02, 1.25, 5), pole, Transform3D(bs * Basis.from_euler(Vector3(sag * 0.8, 0, 0)), q + bs * Vector3(0, 0.6, 1.1)))
	for i in 8: # kalte Feuerstelle
		var a := TAU * i / 8.0
		B.add(S._bx(Vector3(0.2, 0.16, 0.24)), _m(Color(0.32, 0.31, 0.3)), S._xf(Vector3(cos(a) * 0.55, 0.06, sin(a) * 0.55), Vector3(0, a, 0.2)))
	B.add(S._cy(0.42, 0.42, 0.03, 10), _m(Color(0.09, 0.08, 0.08)), S._xf(Vector3(0, 0.03, 0)))
	B.add(S._bx(Vector3(0.34, 0.09, 0.22)), _m(Color(0.12, 0.12, 0.13), 0.4), S._xf(Vector3(1.05, 0.06, 0.6), Vector3(0, 0.5, 0))) # Kassettenrekorder
	B.commit(r)
	_paper(r, "zelte", Vector3(1.35, 0.05, 0.85), Vector3(0, 0.8, 0))
	_loot(r, "zelte", Vector3(-1.5, 0.0, -0.9), Color(0.45, 0.12, 0.1))

func _logging(p: Vector3) -> void:
	var r := _root(p, 0.9)
	var B := S.Batch.new()
	var bark := _m(Color(0.27, 0.2, 0.14))
	var cut := _m(Color(0.62, 0.47, 0.28))
	var rng := RandomNumberGenerator.new()
	rng.seed = 92
	for row in 3: # Polter
		for i in 5 - row:
			var y := 0.3 + row * 0.5
			var x := (i - (4 - row) * 0.5) * 0.6
			var ln := 5.0 + rng.randf_range(-0.4, 0.4)
			B.add(S._cy(0.28, 0.29, ln, 8), bark, S._xf(Vector3(x - 2.6, y, 0), Vector3(PI / 2, 0, 0)))
			B.add(S._cy(0.25, 0.25, ln + 0.03, 8), cut, S._xf(Vector3(x - 2.6, y, 0), Vector3(PI / 2, 0, 0)))
	_solid(r, Vector3(3.0, 1.5, 5.0), Vector3(-2.6, 0.75, 0))
	for i in 9: # Stümpfe
		var a := rng.randf() * TAU
		var d := rng.randf_range(4.0, 8.5)
		var q := r.to_global(Vector3(cos(a) * d + 1.0, 0, sin(a) * d))
		var y := Terrain.height_at(q.x, q.z) - r.position.y
		B.add(S._cy(0.3, 0.38, 0.5, 8), bark, S._xf(Vector3(cos(a) * d + 1.0, y + 0.2, sin(a) * d)))
		B.add(S._cy(0.27, 0.27, 0.51, 8), cut, S._xf(Vector3(cos(a) * d + 1.0, y + 0.205, sin(a) * d)))
	# halb durchgesägter, liegender Stamm mit Motorsäge
	B.add(S._cy(0.32, 0.36, 7.0, 8), bark, S._xf(Vector3(2.2, 0.32, 0.5), Vector3(PI / 2, 0.5, 0)))
	_solid(r, Vector3(0.7, 0.7, 7.0), Vector3(2.2, 0.32, 0.5), Vector3(0, 0.5, 0))
	B.add(S._bx(Vector3(0.24, 0.24, 0.4)), _m(Color(0.75, 0.3, 0.06), 0.5), S._xf(Vector3(2.5, 0.78, 1.0), Vector3(0, 1.9, 0)))
	B.add(S._bx(Vector3(0.03, 0.12, 0.6)), _m(Color(0.4, 0.4, 0.4), 0.3), S._xf(Vector3(2.05, 0.72, 1.15), Vector3(0, 1.9, 0)))
	# Aushangtafel
	for s: float in [-0.5, 0.5]:
		B.add(S._bx(Vector3(0.09, 1.8, 0.09)), bark, S._xf(Vector3(s + 0.4, 0.9, 3.6)))
	B.add(S._bx(Vector3(1.2, 0.8, 0.05)), cut, S._xf(Vector3(0.4, 1.45, 3.6)))
	B.commit(r)
	_paper(r, "holz", Vector3(0.4, 1.45, 3.64), Vector3(PI / 2, 0, 0))
	_loot(r, "holz", Vector3(0.0, 0.0, -2.2), Color(0.55, 0.12, 0.08))

func _shrine(p: Vector3) -> void:
	var r := _root(p, -0.6)
	var B := S.Batch.new()
	var stone := _m(Color(0.42, 0.42, 0.4))
	var dark := _m(Color(0.1, 0.09, 0.08))
	var wood := _m(Color(0.3, 0.22, 0.15))
	B.add(S._bx(Vector3(0.9, 0.3, 0.9)), stone, S._xf(Vector3(0, 0.1, 0)))
	B.add(S._bx(Vector3(0.42, 1.4, 0.42)), stone, S._xf(Vector3(0, 0.9, 0), Vector3(0.02, 0, 0.04)))
	B.add(S._bx(Vector3(0.7, 0.75, 0.55)), stone, S._xf(Vector3(0.03, 1.9, 0), Vector3(0.02, 0, 0.04)))
	B.add(S._bx(Vector3(0.46, 0.5, 0.1)), dark, S._xf(Vector3(0.03, 1.9, 0.25), Vector3(0.02, 0, 0.04)))
	for s: float in [-1.0, 1.0]:
		B.add(S._bx(Vector3(0.62, 0.05, 0.8)), wood, S._xf(Vector3(0.03 + s * 0.24, 2.42, 0), Vector3(0, 0, -s * 0.7)))
	# im Fach: kleiner Tierschädel mit Astgeweih
	var bone := _m(Color(0.75, 0.7, 0.58))
	B.add(S._bx(Vector3(0.13, 0.12, 0.2)), bone, S._xf(Vector3(0.03, 1.8, 0.3), Vector3(0.3, 0, 0)))
	for s: float in [-1.0, 1.0]:
		B.add(S._bx(Vector3(0.02, 0.28, 0.02)), wood, S._xf(Vector3(0.03 + s * 0.1, 1.97, 0.28), Vector3(0, 0, -s * 0.5)))
	# frische Blumen, Kerzenstummel, Gaben
	for i in 7:
		B.add(S._bx(Vector3(0.05, 0.05, 0.05)), _m([Color(0.75, 0.6, 0.1), Color(0.55, 0.1, 0.12), Color(0.7, 0.68, 0.6)][i % 3]), S._xf(Vector3(-0.35 + i * 0.11, 0.32 + (i % 2) * 0.04, 0.4), Vector3(i, i, 0)))
	for i in 3:
		B.add(S._cy(0.03, 0.035, 0.1, 6), bone, S._xf(Vector3(-0.3 + i * 0.3, 0.3, 0.32)))
	B.commit(r)
	_solid(r, Vector3(0.7, 2.4, 0.7), Vector3(0, 1.2, 0))
	_paper(r, "bild", Vector3(0.0, 1.15, 0.23), Vector3(PI / 2, 0, 0))
	_loot(r, "bild", Vector3(0.95, 0.0, 0.2), Color(0.33, 0.26, 0.18))

# ---------------- Benutzen ----------------
func read(id: String) -> void:
	if not found.has(id):
		found[id] = true
		seen[id] = true
		Sfx.clack()
		G.add_evidence(G.L("Spur früherer Opfer: %s", "Trace of earlier victims: %s") % G.Lp(INFO[id]["name"]), 1)
	G.hud.open_overlay("read")
	G.hud.set_panel_text("[font_size=24][b]%s[/b][/font_size]\n\n%s\n\n[color=#888]%s[/color]" % [G.Lp(INFO[id]["head"]), G.Lp(INFO[id]["text"]), G.L("[E] schließen", "[E] close")])

func loot(id: String) -> void:
	if looted.has(id):
		return
	looted[id] = true
	(_loot_nodes[id] as Node3D).visible = false
	Sfx.place_snd()
	var c: Dictionary = G.items.counts
	var msg := ""
	match id:
		"turm":
			G.items.reserve += 8
			c["flare"] += 1
			msg = G.L("8 Patronen und eine Leuchtfackel.", "8 rounds and a flare.")
		"wrack":
			c["flare"] += 2
			G.player.battery = 100.0
			msg = G.L("Zwei Warnfackeln – und Batterien, die in meine Lampe passen.", "Two road flares – and batteries that fit my flashlight.")
		"zelte":
			G.camp.medkits += 1
			c["trailcam"] += 1
			msg = G.L("Verbandszeug für den Kasten im Wagen und eine Wildkamera.", "Dressings for the kit in the trailer, and a trail camera.")
		"holz":
			c["trap"] += 1
			G.camp.cans += 1
			msg = G.L("Ein Fangeisen und ein voller Benzinkanister.", "A leg-hold trap and a full fuel can.")
		"bild":
			c["bait"] += 2
			G.items.reserve += 5
			msg = G.L("Zwei Dosen Fleisch und 5 Patronen. Gaben – für es oder für uns?", "Two cans of meat and 5 rounds. Offerings – for it, or for us?")
	G.note(msg, 6)

func climb() -> void:
	G.hunt.climb(tower, true, true)
	for id in G.PLACES:
		seen[id] = true
	if not found.has("turm"):
		G.hud.say(G.L("Von hier sieht man alles. Ich trage ein, was da unten steht [M].", "You can see everything from here. I'll mark what's down there [M]."))

func interactables() -> Array:
	var out := []
	var pp: Vector3 = G.player.global_position
	for id: String in INFO:
		var np: Vector3 = note_at[id]
		if np.distance_to(pp) < 4.0:
			out.append({"pos": np, "label": G.L("Lesen: %s", "Read: %s") % G.Lp(INFO[id]["head"]), "use": read.bind(id)})
		var lp: Vector3 = loot_at[id]
		if not looted.has(id) and lp.distance_to(pp) < 4.0:
			out.append({"pos": lp, "label": G.L("Kiste durchsuchen", "Search the box"), "use": loot.bind(id)})
	if tower["foot"].distance_to(pp) < 4.0:
		out.append({"pos": tower["foot"] + Vector3.UP * 1.2, "label": G.L("Auf den Turm steigen", "Climb the lookout"), "use": climb, "r": 3.0})
	return out

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or G.player == null or not G.running:
		return
	_t = 0.5
	var pp: Vector3 = G.player.global_position
	for id: String in INFO:
		var p: Vector3 = G.PLACES[id]
		if not seen.get(id + "_near", false) and Vector2(p.x - pp.x, p.y - pp.z).length() < 26.0:
			seen[id] = true
			seen[id + "_near"] = true
			if not (G.flow and G.flow.scripted()):
				G.hud.say(G.Lp(INFO[id]["see"]))

func map_marks() -> Array:
	var out := []
	for id: String in INFO:
		if seen.has(id):
			out.append({"x": G.PLACES[id].x, "z": G.PLACES[id].y, "text": G.Lp(INFO[id]["name"]), "done": found.has(id)})
	return out

func journal_text() -> String:
	if found.is_empty():
		return ""
	var t := "[b]%s – %d/%d[/b]\n" % [G.L("Die vor uns hier waren", "Those who were here before"), found.size(), INFO.size()]
	for id: String in INFO:
		if found.has(id):
			t += "[b]%s[/b] %s\n" % [G.Lp(INFO[id]["head"]), G.Lp(INFO[id]["text"]).replace("\n\n", " ").replace("\n", " ")]
	return t

func to_save() -> Dictionary:
	return {"found": found.keys(), "looted": looted.keys(), "seen": seen.keys()}

func from_save(d: Dictionary) -> void:
	for k in d.get("found", []):
		found[k] = true
	for k in d.get("seen", []):
		seen[k] = true
	for k in d.get("looted", []):
		looted[k] = true
		if _loot_nodes.has(k):
			(_loot_nodes[k] as Node3D).visible = false
