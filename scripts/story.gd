extends Node3D
## Edwins Spur (Port von story.js + Hütte/Höhle aus world.js): Edwins Jagdhütte mit Notizbuch und Munition,
## ausgestattete Höhle (Nest, Knochen, Felsdach), 7 Tagebuchseiten an Pfählen mit Absperrband auf der Strecke
## Hütte → Höhle, Edwins verlassenes Lager (Seite 4) und seine Überreste im Unterschlupf (Seite 7).

const PAGES := [
	["17. Okt.", "Oct 17", "Ich bin den Abdrücken vom Seeufer gefolgt. Heute Nacht hat jemand um Hilfe gerufen, draußen im Wald, eine Frauenstimme. Ich bin mit der Lampe hin. Da war niemand – nur Abdrücke, größer als meine. Kein Bär. Kein Mensch. Ich nenne es das Biest, mir fällt kein anderes Wort ein.\n\nIch reiße die Seiten aus und lasse sie an meiner Strecke, falls mich jemand sucht. Die Stellen markiere ich mit Absperrband.", "I followed the prints from the lake shore. Tonight someone called for help, out in the forest, a woman's voice. I went over with the lamp. There was no one – only footprints, bigger than mine. Not a bear. Not a person. I call it the Beast, I can't think of another word.\n\nI'm tearing out the pages and leaving them along my route, in case someone comes looking for me. I'm marking the spots with barrier tape."],
	["18. Okt.", "Oct 18", "Die Rufe kommen jede Nacht, immer aus einer anderen Richtung. Einmal klang es wie mein Klopfen am Stamm – aber falsch. Zu schnell. Wie ein Kind, das etwas nachmacht, das es nicht versteht.\n\nDas Biest meidet Feuer und grelles Licht. Eine rote Fackel hält es eine Weile auf Abstand. An mein Lagerfeuer wagt es sich nicht heran. Noch nicht.", "The calls come every night, always from a different direction. Once it sounded like my knocking on a trunk – but wrong. Too fast. Like a child copying something it doesn't understand.\n\nThe Beast avoids fire and bright light. A red flare keeps it at a distance for a while. It doesn't dare come near my campfire. Not yet."],
	["19. Okt.", "Oct 19", "Es hat meine Schritte nachgemacht. Ich bleibe stehen – es bleibt stehen. Ich gehe weiter – es geht weiter. Vierzig Meter hinter mir, im Dunkeln. Ich habe mich nicht umgedreht. Ich weiß nicht, ob das richtig war.\n\nDie Lampe lasse ich aus, wenn ich kann. Ihr Licht sieht es von weit her. Leuchte ich ihm ins Gesicht, zuckt es zurück – aber wie lange noch?\n\nEs wirft Steine. Und es versteht, was ein Gewehr ist.", "It copied my footsteps. I stop – it stops. I walk on – it walks on. Forty metres behind me, in the dark. I didn't turn around. I don't know if that was right.\n\nI keep the lamp off when I can. It sees the light from far away. When I shine it in its face, it flinches back – but for how much longer?\n\nIt throws stones. And it understands what a rifle is."],
	["20. Okt.", "Oct 20", "Lager am Hang. Das Funkgerät rauscht nachts, obwohl ich es ausgeschaltet habe. Unter dem Rauschen eine Stimme, zu leise für Worte. Ich habe die Batterie herausgenommen. Es rauscht weiter.", "Camp on the slope. The radio hisses at night, even though I switched it off. Under the hiss a voice, too quiet for words. I took the battery out. It keeps hissing."],
	["21. Okt.", "Oct 21", "Das Biest war im Lager, während ich geschlafen habe. Das Feuer ausgetreten, der Rucksack aufgerissen, die Laterne zerbrochen. Genommen hat es nur das Fleisch.\n\nFleisch lockt es an. Hätte ich eine Falle daneben gestellt, hätte ich es vielleicht halten können.", "The Beast was in the camp while I slept. The fire stamped out, the backpack torn open, the lantern broken. All it took was the meat.\n\nMeat draws it in. If I had set a trap next to it, I might have been able to hold it."],
	["22. Okt.", "Oct 22", "Ich habe das Nest gesehen. Unter den Felsen am Fuß der Berge. Dort schläft es, dort heilen seine Wunden. Wer das Nest anzündet, nimmt ihm den einzigen Ort, an dem es sicher ist. Ich habe noch zwei Fackeln.", "I have seen the nest. Under the rocks at the foot of the mountains. That's where it sleeps, where its wounds heal. Whoever sets the nest on fire takes away the only place where it is safe. I have two flares left."],
	["23. Okt.", "Oct 23", "Es hat meinen Namen gerufen. Mit meiner Stimme. Ich stand am Eingang und habe mich selbst aus der Dunkelheit rufen hören.\n\nWenn du das liest: Antworte nicht, wenn dich jemand ruft. Und dreh dich nicht um, wenn hinter dir jemand geht.\n\n– E. K.", "It called my name. With my voice. I stood at the entrance and heard myself calling from the darkness.\n\nIf you are reading this: don't answer if someone calls you. And don't turn around if someone is walking behind you.\n\n– E. K."],
]

var found := {} # Seitenindex -> true
var camp_found := false
var remains_found := false
var spots: Array = [] # Vector2 je Seite 0..5
var markers: Array = [] # {i, node, ribbons:[Node3D], page:Node3D}
var near_noted := {}
var camp_pos: Vector3
var camp_page_pos: Vector3
var remains_pos: Vector3
var hut_ammo: Node3D
var lair_root: Node3D
var nest_pos: Vector3
var note_pos: Vector3 # Edwins Notizbuch auf dem Tisch
var _objs: Array = []
var _mats := {}

func _ready() -> void:
	G.story = self
	_build_hut()
	build_lair()
	reset(G.seed_value)

# ---------------- Bauhilfen ----------------
func _mat(c: Color, rough := 0.9, emit := Color.BLACK) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [c, rough, emit]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emit != Color.BLACK:
		m.emission_enabled = true
		m.emission = emit
	_mats[key] = m
	return m

func _tex_mat(folder: String, base: String, tint: Color, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var T := "res://assets/textures/%s/%s_" % [folder, base]
	m.albedo_texture = load(T + "Diffuse_1k.jpg") if ResourceLoader.exists(T + "Diffuse_1k.jpg") else load(T + "diff_1k.jpg")
	m.normal_enabled = true
	m.normal_texture = load(T + "nor_gl_1k.jpg")
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	return m

## sammelt Teilmeshes je Material und fügt sie zu je einem Mesh zusammen (wenige Zeichenaufrufe)
class Batch:
	var sts := {}
	var mats := {}
	func add(mesh: Mesh, mat: Material, xf: Transform3D) -> void:
		var id := mat.get_instance_id()
		if not sts.has(id):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			sts[id] = st
			mats[id] = mat
		sts[id].append_from(mesh, 0, xf)
	func commit(parent: Node3D, shadows := true) -> MeshInstance3D:
		var am := ArrayMesh.new()
		var i := 0
		for id in sts:
			sts[id].commit(am)
			am.surface_set_material(i, mats[id])
			i += 1
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		return mi

static func _bx(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

static func _cy(r1: float, r2: float, h: float, seg := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r2
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func _xf(pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), pos)

func _wall(parent: Node3D, a: Vector3, b: Vector3, h: float, th := 0.3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 3
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(a.distance_to(b), h, th)
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	body.position = (a + b) * 0.5 + Vector3(0, h * 0.5, 0)
	body.rotation.y = -atan2(b.z - a.z, b.x - a.x)

func _post_col(parent: Node3D, p: Vector3, r: float, h: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 3
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	body.position = p + Vector3(0, h * 0.5, 0)

# ---------------- Edwins Jagdhütte ----------------
func _build_hut() -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(G.HUT.x, Terrain.height_at(G.HUT.x, G.HUT.y), G.HUT.y)
	var W := 6.0
	var D := 5.0
	var Hh := 2.8
	var logm := _tex_mat("pine_bark", "pine_bark", Color(0.85, 0.72, 0.6), 0.8)
	var plank := _tex_mat("weathered_plank_siding", "weathered_plank_siding", Color(0.6, 0.5, 0.42), 0.45)
	var dark := _mat(Color(0.23, 0.17, 0.12))
	var roofm := _tex_mat("weathered_plank_siding", "weathered_plank_siding", Color(0.32, 0.3, 0.28), 0.6)
	var stone := _tex_mat("rock_face", "rock_face", Color(0.75, 0.73, 0.7), 0.5)
	var glass := _mat(Color(0.05, 0.07, 0.08), 0.15, Color(0.02, 0.025, 0.03))
	var B := Batch.new()
	var R := 0.15
	var STEP := 0.28
	var rows := int(round(Hh / STEP))
	var log_mesh := _cy(R, R, 1.0, 9)
	# Wand aus liegenden Rundstämmen mit Aussparungen [von, bis, yUnten, yOben]
	var log_wall := func(along_x: bool, fixed: float, length: float, gaps: Array, row0: int) -> void:
		for r in rows:
			var y := R + r * STEP
			var over := 0.32 if (r + row0) % 2 == 0 else 0.12
			var segs := [[-length / 2.0 - over, length / 2.0 + over]]
			for g in gaps:
				if y + R < g[2] or y - R > g[3]:
					continue
				var ns := []
				for s in segs:
					if g[1] <= s[0] or g[0] >= s[1]:
						ns.append(s)
					else:
						if g[0] - s[0] > 0.05: ns.append([s[0], g[0]])
						if s[1] - g[1] > 0.05: ns.append([g[1], s[1]])
				segs = ns
			for s in segs:
				var m: float = (s[0] + s[1]) * 0.5
				var l: float = s[1] - s[0]
				if along_x:
					B.add(log_mesh, logm, _xf(Vector3(m, y, fixed), Vector3(0, 0, PI / 2), Vector3(1, l, 1)))
				else:
					B.add(log_mesh, logm, _xf(Vector3(fixed, y, m), Vector3(PI / 2, 0, 0), Vector3(1, l, 1)))
	log_wall.call(true, D / 2, W, [[-0.7, 0.7, 0.0, 2.05], [1.6, 2.5, 1.0, 1.75]], 0)
	log_wall.call(true, -D / 2, W, [[-1.8, -0.8, 1.0, 1.75]], 0)
	log_wall.call(false, -W / 2, D, [[-0.6, 0.6, 1.0, 1.75]], 1)
	log_wall.call(false, W / 2, D, [[-0.6, 0.6, 1.0, 1.75]], 1)
	B.add(_bx(Vector3(W + 0.5, 0.3, D + 0.5)), stone, _xf(Vector3(0, -0.1, 0)))
	# Giebel + Satteldach
	var pitch := 0.5
	var rise := tan(pitch) * (D / 2 + 0.2)
	var gable := PrismMesh.new()
	gable.size = Vector3(D + 0.3, rise, 0.12)
	for x in [-W / 2, W / 2]:
		B.add(gable, plank, _xf(Vector3(x, Hh + rise / 2, 0), Vector3(0, PI / 2, 0)))
	var roof_len := (D / 2 + 0.9) / cos(pitch)
	for s in [-1.0, 1.0]:
		B.add(_bx(Vector3(W + 1.2, 0.14, roof_len)), roofm, _xf(Vector3(0, Hh + rise / 2 + 0.12, s * (D / 4 + 0.35)), Vector3(s * pitch, 0, 0)))
	B.add(_bx(Vector3(W + 1.3, 0.14, 0.18)), dark, _xf(Vector3(0, Hh + rise + 0.2, 0)))
	G.rain_shelter(root, Vector3(W + 0.6, Hh + rise + 0.7, D + 0.6), Vector3(0, (Hh + rise + 0.7) * 0.5, 0))
	B.add(_bx(Vector3(0.7, 2.6, 0.7)), stone, _xf(Vector3(W / 2 - 1.0, Hh + 0.8, -D / 2 + 1.0)))
	B.add(_bx(Vector3(0.85, 0.12, 0.85)), stone, _xf(Vector3(W / 2 - 1.0, Hh + 2.15, -D / 2 + 1.0)))
	# Fenster mit Rahmen, Glas und Läden
	var win := func(p: Vector3, ry: float, w: float) -> void:
		var bs := Basis.from_euler(Vector3(0, ry, 0))
		var at := func(v: Vector3, rot := 0.0) -> Transform3D: return Transform3D(bs * Basis.from_euler(Vector3(0, rot, 0)), p + bs * v)
		B.add(_bx(Vector3(w + 0.16, 0.1, 0.24)), dark, at.call(Vector3(0, 0.42, 0)))
		B.add(_bx(Vector3(w + 0.16, 0.1, 0.28)), dark, at.call(Vector3(0, -0.42, 0.02)))
		B.add(_bx(Vector3(0.08, 0.8, 0.24)), dark, at.call(Vector3(-w / 2 - 0.04, 0, 0)))
		B.add(_bx(Vector3(0.08, 0.8, 0.24)), dark, at.call(Vector3(w / 2 + 0.04, 0, 0)))
		B.add(_bx(Vector3(w, 0.75, 0.03)), glass, at.call(Vector3(0, 0, -0.05)))
		B.add(_bx(Vector3(0.04, 0.75, 0.05)), dark, at.call(Vector3(0, 0, -0.03)))
		for s in [-1.0, 1.0]:
			B.add(_bx(Vector3(w / 2, 0.8, 0.04)), plank, at.call(Vector3(s * (w * 0.75 + 0.12), 0, 0.16), s * 0.25))
	win.call(Vector3(2.05, 1.38, D / 2 + 0.05), 0.0, 0.9)
	win.call(Vector3(-1.3, 1.38, -D / 2 - 0.05), PI, 0.9)
	win.call(Vector3(-W / 2 - 0.05, 1.38, 0), -PI / 2, 1.1)
	win.call(Vector3(W / 2 + 0.05, 1.38, 0), PI / 2, 1.1)
	# Tür (halb offen) mit Rahmen
	B.add(_bx(Vector3(0.12, 2.1, 0.34)), dark, _xf(Vector3(-0.76, 1.05, D / 2)))
	B.add(_bx(Vector3(0.12, 2.1, 0.34)), dark, _xf(Vector3(0.76, 1.05, D / 2)))
	B.add(_bx(Vector3(1.64, 0.14, 0.34)), dark, _xf(Vector3(0, 2.12, D / 2)))
	var dpiv := Transform3D(Basis.from_euler(Vector3(0, 1.25, 0)), Vector3(-0.7, 0, D / 2 + 0.1))
	B.add(_bx(Vector3(1.38, 2.0, 0.06)), plank, dpiv * _xf(Vector3(0.69, 1.0, 0)))
	B.add(_bx(Vector3(0.05, 0.12, 0.08)), _mat(Color(0.15, 0.15, 0.15), 0.4), dpiv * _xf(Vector3(1.2, 1.0, 0.05)))
	# Veranda: Boden, Pfosten, Bank, Laterne, Hackklotz mit Axt, Holzstapel
	B.add(_bx(Vector3(W + 0.4, 0.1, 1.5)), plank, _xf(Vector3(0, 0.05, D / 2 + 0.95)))
	for x in [-W / 2, W / 2]:
		B.add(_cy(0.08, 0.09, Hh + 0.2), logm, _xf(Vector3(x, (Hh + 0.2) / 2, D / 2 + 1.55)))
	B.add(_bx(Vector3(1.4, 0.08, 0.35)), plank, _xf(Vector3(-1.9, 0.48, D / 2 + 0.55)))
	for x in [-2.45, -1.35]:
		B.add(_bx(Vector3(0.08, 0.44, 0.3)), dark, _xf(Vector3(x, 0.24, D / 2 + 0.55)))
	B.add(_bx(Vector3(0.14, 0.24, 0.14)), _mat(Color(0.18, 0.18, 0.16), 0.5), _xf(Vector3(1.05, 2.0, D / 2 + 0.2)))
	B.add(_cy(0.3, 0.34, 0.55, 10), logm, _xf(Vector3(2.6, 0.28, D / 2 + 2.3)))
	B.add(_bx(Vector3(0.04, 0.7, 0.04)), _mat(Color(0.42, 0.29, 0.16)), _xf(Vector3(2.6, 0.8, D / 2 + 2.3), Vector3(0, 0, 0.5)))
	B.add(_bx(Vector3(0.18, 0.1, 0.03)), _mat(Color(0.45, 0.45, 0.45), 0.4), _xf(Vector3(2.48, 0.62, D / 2 + 2.3)))
	for i in 12:
		B.add(_cy(0.11, 0.11, 0.9, 7), logm, _xf(Vector3(-W / 2 - 0.35 - (i % 2) * 0.05, 0.12 + floor(i / 4.0) * 0.21, -1.4 + (i % 4) * 0.23), Vector3(PI / 2, 0, 0)))
	# Innen: Dielen, Tisch mit Notizbuch, umgekippter Stuhl, Bett, Regal mit Gläsern
	B.add(_bx(Vector3(W - 0.3, 0.05, D - 0.3)), dark, _xf(Vector3(0, 0.1, 0)))
	B.add(_bx(Vector3(1.6, 0.08, 0.9)), plank, _xf(Vector3(1.4, 0.85, -1.5)))
	for p in [[0.75, -1.1], [2.05, -1.1], [0.75, -1.9], [2.05, -1.9]]:
		B.add(_bx(Vector3(0.08, 0.8, 0.08)), dark, _xf(Vector3(p[0], 0.45, p[1])))
	B.add(_bx(Vector3(0.32, 0.03, 0.24)), _mat(Color(0.85, 0.82, 0.72), 0.95, Color(0.12, 0.11, 0.09)), _xf(Vector3(1.2, 0.905, -1.4), Vector3(0, 0.2, 0)))
	B.add(_bx(Vector3(0.5, 0.08, 0.5)), plank, _xf(Vector3(-0.4, 0.3, -0.6), Vector3(0, 0, 1.3)))
	B.add(_bx(Vector3(0.9, 0.35, 2.0)), dark, _xf(Vector3(-2.35, 0.3, -1.2)))
	B.add(_bx(Vector3(0.85, 0.12, 1.9)), _mat(Color(0.35, 0.31, 0.25)), _xf(Vector3(-2.35, 0.52, -1.2)))
	B.add(_bx(Vector3(0.8, 0.05, 1.0)), _mat(Color(0.42, 0.16, 0.12)), _xf(Vector3(-2.35, 0.6, -0.9)))
	for y in [1.2, 1.7]:
		B.add(_bx(Vector3(1.2, 0.04, 0.3)), plank, _xf(Vector3(0.3, y, -D / 2 + 0.35)))
	var jars := [Color(0.54, 0.42, 0.23), Color(0.29, 0.35, 0.23), Color(0.42, 0.23, 0.16)]
	for i in 5:
		B.add(_cy(0.05, 0.05, 0.16, 7), _mat(jars[i % 3], 0.4), _xf(Vector3(-0.1 + i * 0.2, 1.3, -D / 2 + 0.35)))
	B.commit(root)
	# Munitionsschachtel (eigenes Mesh, verschwindet beim Nehmen)
	hut_ammo = MeshInstance3D.new()
	hut_ammo.mesh = _bx(Vector3(0.35, 0.2, 0.22))
	hut_ammo.material_override = _mat(Color(0.36, 0.42, 0.23))
	root.add_child(hut_ammo)
	hut_ammo.position = Vector3(1.8, 0.99, -1.6)
	hut_ammo.visible = not G.hut_ammo_taken
	# Kollision: Wände (Tür bleibt offen), Pfosten, Hackklotz, Tisch, Bett
	_wall(root, Vector3(-W / 2, 0, -D / 2), Vector3(W / 2, 0, -D / 2), Hh + rise)
	_wall(root, Vector3(-W / 2, 0, -D / 2), Vector3(-W / 2, 0, D / 2), Hh + rise)
	_wall(root, Vector3(W / 2, 0, -D / 2), Vector3(W / 2, 0, D / 2), Hh + rise)
	_wall(root, Vector3(-W / 2, 0, D / 2), Vector3(-0.75, 0, D / 2), Hh + rise)
	_wall(root, Vector3(0.75, 0, D / 2), Vector3(W / 2, 0, D / 2), Hh + rise)
	for x in [-W / 2, W / 2]:
		_post_col(root, Vector3(x, 0, D / 2 + 1.55), 0.12, Hh)
	_post_col(root, Vector3(2.6, 0, D / 2 + 2.3), 0.35, 0.6)
	_wall(root, Vector3(0.6, 0, -1.5), Vector3(2.2, 0, -1.5), 0.9, 0.9)
	_wall(root, Vector3(-2.35, 0, -2.2), Vector3(-2.35, 0, -0.2), 0.6, 0.9)
	# Interaktion
	note_pos = root.to_global(Vector3(1.2, 0.9, -1.4))
	G.world.add_interactable(note_pos, func(): return G.L("Edwins Notizbuch lesen", "Read Edwin's notebook"), read_notebook, 1.8)
	G.world.add_interactable(root.to_global(Vector3(1.8, 1.0, -1.6)), func():
		return G.L("Leere Munitionsschachtel", "Empty ammo box") if G.hut_ammo_taken else G.L("Munition nehmen (+10)", "Take the ammo (+10)"),
		func():
			if G.hut_ammo_taken:
				return
			G.hut_ammo_taken = true
			hut_ammo.visible = false
			G.items.reserve += 10
			Sfx.clack()
			G.note(G.L("+10 Patronen.", "+10 rounds."), 4), 1.8)

func notebook_text() -> String:
	var t := "[font_size=24][b]%s[/b][/font_size]\n\n" % G.L("Notizbuch – Edwin Kessler", "Notebook – Edwin Kessler")
	# Gewöhnliche Jagdnotizen; dass etwas nicht stimmt, merkt man erst nach und nach
	var de := [["3. Okt.", "Ansitz am Moor. Zwei Ricken, ein Kitz. Den Bock vom Bachlauf wieder nicht gesehen."],
		["6. Okt.", "Holz gemacht, Ofenrohr geflickt. George hat gefunkt: ab Donnerstag Regen."],
		["9. Okt.", "Ein gerissenes Reh am Hang. Wölfe, vermutlich. Komisch nur, dass kaum etwas gefressen ist."],
		["11. Okt.", "Kein Wild mehr am Bachlauf. Seit Tagen. So ruhig war es hier noch nie."],
		["13. Okt.", "Nachts Klopfen im Wald. Dreimal, dann Stille. Ein Specht? Nachts?"],
		["15. Okt.", "Am Seeufer Abdrücke im Schlamm. Fünf Zehen, so lang wie mein Unterarm. Ein Bär? Hier gibt es keine Bären."],
		["16. Okt.", "Morgen früh gehe ich raus und sehe mir das an. Gewehr geölt, Rucksack gepackt."]]
	var en := [["Oct 3", "Sat in the blind by the moor. Two does, one fawn. Still no sign of the buck from the stream."],
		["Oct 6", "Chopped wood, patched the stovepipe. George radioed: rain from Thursday."],
		["Oct 9", "A torn deer on the slope. Wolves, probably. Odd, though, that hardly anything was eaten."],
		["Oct 11", "No more game at the stream. For days now. It's never been this quiet here."],
		["Oct 13", "Knocking in the forest at night. Three times, then silence. A woodpecker? At night?"],
		["Oct 15", "Prints in the mud on the lake shore. Five toes, as long as my forearm. A bear? There are no bears here."],
		["Oct 16", "Tomorrow morning I'll go out and take a look. Rifle oiled, backpack packed."]]
	for e in (en if G.lang == "en" else de):
		t += "[b]%s[/b] %s\n\n" % [e[0], e[1]]
	t += "[color=#999][i]%s[/i][/color]\n\n" % G.L("Danach fehlen ein paar Seiten – sauber herausgerissen.", "After that, a few pages are missing – neatly torn out.")
	return t

func read_notebook() -> void:
	var first := not G.read_hut
	G.read_hut = true
	G.hud.open_overlay("read")
	G.hud.set_panel_text(notebook_text() + "[color=#888]%s[/color]" % G.L("[E] schließen", "[E] close"))
	if first and not (G.flow and G.flow.scripted()):
		get_tree().create_timer(0.3).timeout.connect(func(): G.note(G.L("Die letzten Seiten fehlen – herausgerissen. Vielleicht liegen sie an Edwins Strecke Richtung %s." % G.lair_dir(), "The last pages are missing – torn out. Maybe they lie along Edwin's route towards %s." % G.lair_dir()), 9, true))

# ---------------- Höhle ----------------
## Nest, Knochen, dunkler Boden und Felsdach am aktuellen Höhlenplatz (Felsring steht schon über props.gd)
func build_lair() -> void:
	if lair_root:
		lair_root.queue_free()
	lair_root = Node3D.new()
	add_child(lair_root)
	var lx: float = G.lair["x"]
	var lz: float = G.lair["z"]
	var y0 := Terrain.height_at(lx, lz)
	nest_pos = Vector3(lx, y0, lz)
	var B := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + int(G.lair["index"])
	var floor_m := CylinderMesh.new()
	floor_m.top_radius = 5.5
	floor_m.bottom_radius = 5.5
	floor_m.height = 0.06
	floor_m.radial_segments = 24
	B.add(floor_m, _mat(Color(0.07, 0.06, 0.045)), _xf(Vector3(lx, y0 + 0.02, lz)))
	var twig := _mat(Color(0.2, 0.15, 0.1))
	var tm := _cy(0.03, 0.04, 1.6, 4)
	for i in 40:
		var a := TAU * i / 40.0
		B.add(tm, twig, _xf(Vector3(lx + cos(a) * 1.6, y0 + 0.2, lz + sin(a) * 1.6), Vector3(PI / 2, 0, a + 0.4)))
	for i in 25:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.2, 1.3)
		B.add(tm, twig, _xf(Vector3(lx + cos(a) * r, y0 + 0.08, lz + sin(a) * r), Vector3(PI / 2, rng.randf() * 3.0, rng.randf() * TAU)))
	var bone := _mat(Color(0.82, 0.78, 0.7), 0.7)
	for i in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(2.0, 5.0)
		B.add(_cy(0.04, 0.05, rng.randf_range(0.5, 1.0), 5), bone, _xf(Vector3(lx + cos(a) * r, y0 + 0.05, lz + sin(a) * r), Vector3(PI / 2, 0, rng.randf() * 6.0)))
	var sk := SphereMesh.new()
	sk.radius = 0.16
	sk.height = 0.32
	sk.radial_segments = 8
	sk.rings = 6
	B.add(sk, bone, _xf(Vector3(lx + 2.5, y0 + 0.12, lz - 1.0), Vector3.ZERO, Vector3(1, 0.8, 1.4)))
	B.commit(lair_root, false)
	# Felsdach aus einem der CC0-Felsen
	var rocks: Array = G.world.props.rock_meshes if G.world.props else []
	if rocks.size() > 0:
		# Felswand im Halbkreis (Öffnung zur Kartenmitte), darauf das Dach
		var to_center := atan2(-lx, -lz)
		for i in 11:
			var a := to_center + PI * 0.28 + (i / 10.0) * PI * 1.44
			var x := lx + sin(a) * 6.3
			var z := lz + cos(a) * 6.3
			var rm: Mesh = rocks[i % rocks.size()]
			var ab := rm.get_aabb()
			var w := rng.randf_range(4.2, 5.6)
			var s := w / maxf(ab.size.x, ab.size.z)
			var hs := 4.6 / maxf(ab.size.y, 0.1)
			var mi := MeshInstance3D.new()
			mi.mesh = rm
			lair_root.add_child(mi)
			mi.scale = Vector3(s, hs, s)
			mi.rotation.y = a + rng.randf_range(-0.4, 0.4)
			mi.position = Vector3(x, Terrain.height_at(x, z) - ab.position.y * hs - 0.4, z)
			_post_col(lair_root, Vector3(x, Terrain.height_at(x, z) - 0.4, z), w * 0.42, 4.6)
		var roof := MeshInstance3D.new()
		roof.mesh = rocks[0]
		lair_root.add_child(roof)
		var aabb: AABB = roof.mesh.get_aabb()
		var rs := 15.5 / maxf(aabb.size.x, aabb.size.z)
		roof.scale = Vector3(rs, 2.2 / maxf(aabb.size.y, 0.1), rs)
		roof.position = Vector3(lx, y0 + 3.9, lz)
		G.rain_shelter(lair_root, Vector3(11.0, 5.0, 11.0), Vector3(lx, y0 + 2.3, lz))

# ---------------- Edwins Strecke ----------------
func _marker(p: Vector3, yaw: float, with_page := true) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	root.position = p
	root.rotation.y = yaw
	var post := MeshInstance3D.new()
	post.mesh = _cy(0.04, 0.05, 1.9, 6)
	post.material_override = _mat(Color(0.42, 0.32, 0.21))
	root.add_child(post)
	post.position.y = 0.95
	var red := _mat(Color(0.77, 0.16, 0.12), 0.8, Color(0.23, 0.03, 0.02))
	red.cull_mode = BaseMaterial3D.CULL_DISABLED
	var white := _mat(Color(0.9, 0.89, 0.85), 0.8)
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ribbons := []
	var strip := QuadMesh.new()
	strip.size = Vector2(0.1, 0.06)
	for k in 3:
		var B := Batch.new()
		for i in 8:
			B.add(strip, white if i % 2 else red, _xf(Vector3(0.06 + i * 0.1, -i * 0.025, 0)))
		var holder := Node3D.new()
		root.add_child(holder)
		holder.position = Vector3(0.03, 1.82 - k * 0.07, 0)
		holder.rotation = Vector3(0, k * 2.1, -0.5 - k * 0.25)
		B.commit(holder, false)
		ribbons.append(holder)
	var page := MeshInstance3D.new()
	var pq := QuadMesh.new()
	pq.size = Vector2(0.21, 0.28)
	page.mesh = pq
	var pm := _mat(Color(0.91, 0.88, 0.78), 0.95, Color(0.29, 0.27, 0.23))
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	page.material_override = pm
	root.add_child(page)
	page.position = Vector3(0, 1.25, 0.05)
	page.rotation.z = 0.08
	page.visible = with_page
	_post_col(root, Vector3.ZERO, 0.08, 1.9)
	_objs.append(root)
	return {"node": root, "ribbons": ribbons, "page": page}

func _albrecht_camp(p: Vector3, yaw: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.position = p
	root.rotation.y = yaw
	var B := Batch.new()
	var tent_m := CylinderMesh.new()
	tent_m.top_radius = 0.0
	tent_m.bottom_radius = 1.1
	tent_m.height = 1.0
	tent_m.radial_segments = 4
	tent_m.cap_bottom = false
	var cloth := _mat(Color(0.31, 0.35, 0.22))
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	B.add(tent_m, cloth, _xf(Vector3(0, 0.35, 0), Vector3(0.5, 0.4, 0.3), Vector3(1.2, 0.8, 1.6)))
	var st := SphereMesh.new()
	st.radius = 0.13
	st.height = 0.2
	st.radial_segments = 6
	st.rings = 3
	var stone := _mat(Color(0.33, 0.32, 0.3))
	for i in 7:
		var a := TAU * i / 7.0
		B.add(st, stone, _xf(Vector3(2.2 + cos(a) * 0.45, 0.05, 0.6 + sin(a) * 0.45)))
	var ash := CylinderMesh.new()
	ash.top_radius = 0.4
	ash.bottom_radius = 0.4
	ash.height = 0.02
	ash.radial_segments = 10
	B.add(ash, _mat(Color(0.13, 0.12, 0.11)), _xf(Vector3(2.2, 0.02, 0.6)))
	B.add(_bx(Vector3(0.4, 0.5, 0.25)), _mat(Color(0.35, 0.29, 0.16)), _xf(Vector3(1.4, 0.2, -0.6), Vector3(0.9, 0.3, 0)))
	B.add(_bx(Vector3(0.38, 0.03, 0.3)), _mat(Color(0.29, 0.24, 0.13)), _xf(Vector3(1.55, 0.05, -0.35)))
	B.add(_cy(0.07, 0.08, 0.22, 8), _mat(Color(0.23, 0.23, 0.2), 0.5), _xf(Vector3(2.7, 0.08, -0.1), Vector3(0, 0, PI / 2)))
	B.add(_cy(0.06, 0.06, 0.04, 8), _mat(Color(0.66, 0.69, 0.69), 0.2), _xf(Vector3(2.55, 0.03, 0.05), Vector3(1.2, 0, 0.4)))
	B.commit(root)
	_objs.append(root)
	return root

func _remains(p: Vector3) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = p
	root.rotation.y = 0.7
	var B := Batch.new()
	var green := _mat(Color(0.24, 0.29, 0.2))
	var leather := _mat(Color(0.23, 0.16, 0.11))
	B.add(_cy(0.2, 0.2, 0.015, 14), green, _xf(Vector3(0, 0.03, 0), Vector3(0.25, 0, 0.15)))
	B.add(_cy(0.1, 0.12, 0.1, 12), green, _xf(Vector3(0, 0.085, 0), Vector3(0.25, 0, 0.15)))
	B.add(_bx(Vector3(0.6, 0.06, 0.7)), green, _xf(Vector3(0.7, 0.03, 0.4), Vector3(0, 0.6, 0)))
	B.add(_bx(Vector3(0.12, 0.2, 0.3)), leather, _xf(Vector3(-0.5, 0.1, 0.6), Vector3(0, 0.3, 0)))
	B.add(_bx(Vector3(0.12, 0.2, 0.3)), leather, _xf(Vector3(-0.7, 0.08, 0.2), Vector3(PI / 2, 1.4, 0)))
	B.add(_bx(Vector3(0.05, 0.05, 1.0)), _mat(Color(0.16, 0.15, 0.12), 0.5), _xf(Vector3(0.2, 0.03, -0.6), Vector3(0, 1.1, 0)))
	B.add(_bx(Vector3(0.15, 0.005, 0.2)), _mat(Color(0.85, 0.82, 0.72), 0.95, Color(0.2, 0.19, 0.16)), _xf(Vector3(0.35, 0.065, 0.35), Vector3(0, 0.4, 0)))
	B.commit(root, false)
	_objs.append(root)

## Strecke Hütte → Höhle (abhängig vom Welt-Startwert), Seiten bevorzugt an lichten Stellen
func reset(seed_v: int) -> void:
	for o in _objs:
		o.queue_free()
	_objs.clear()
	markers.clear()
	found.clear()
	near_noted.clear()
	camp_found = false
	remains_found = false
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7 + 13
	var H := G.HUT
	var Lr := Vector2(G.lair["x"], G.lair["z"])
	var dv := Lr - H
	var n := Vector2(-dv.y, dv.x).normalized()
	var LK := Vector2(G.LAKE.x, G.LAKE.y)
	spots.clear()
	for t in [0.1, 0.25, 0.4, 0.55, 0.7, 0.84]:
		var base: Vector2 = H + dv * t + n * rng.randf_range(-15.0, 15.0)
		var ring := G.LAKE.z * 1.9
		if base.distance_to(LK) < ring:
			base = LK + (base - LK).normalized() * ring
		var best := Vector2.INF
		var bs := 1e9
		for k in 120:
			if best != Vector2.INF and k >= 40:
				break
			var spread: float = 24.0 + floor(k / 40.0) * 40.0
			var s: float = rng.randf_range(-0.5, 0.5) * spread
			var p: Vector2 = base + n * s
			if Terrain.in_lake(p.x, p.y, 3.0) or Terrain.slope_at(p.x, p.y) > 0.5 or Terrain.height_at(p.x, p.y) > 55.0:
				continue
			var score := Terrain.forest_density(p.x, p.y) * 2.0 + absf(s) * 0.01
			if score < bs:
				bs = score
				best = p
		spots.append(best if best != Vector2.INF else base)
	for i in spots.size():
		if i == 3:
			continue
		var s: Vector2 = spots[i]
		var m := _marker(Vector3(s.x, Terrain.height_at(s.x, s.y), s.y), rng.randf() * TAU)
		m["i"] = i
		markers.append(m)
	var c: Vector2 = spots[3]
	var cy := Terrain.height_at(c.x, c.y)
	var camp := _albrecht_camp(Vector3(c.x, cy, c.y), rng.randf() * TAU)
	camp_pos = Vector3(c.x, cy + 0.3, c.y)
	camp_page_pos = camp.to_global(Vector3(1.4, 0.45, -0.6))
	var cm := _marker(Vector3(c.x - 1.6, Terrain.height_at(c.x - 1.6, c.y + 1.4), c.y + 1.4), 0.0, false)
	cm["i"] = -1
	markers.append(cm)
	var rx: float = G.lair["x"] - 2.6
	var rz: float = G.lair["z"] + 1.8
	_remains(Vector3(rx, Terrain.height_at(rx, rz), rz))
	remains_pos = Vector3(rx, Terrain.height_at(rx, rz) + 0.3, rz)

func page_pos(i: int) -> Vector3:
	if i == 3:
		return camp_page_pos
	if i == 6:
		return remains_pos
	var s: Vector2 = spots[i]
	return Vector3(s.x, Terrain.height_at(s.x, s.y) + 1.25, s.y)

func take_page(i: int) -> void:
	if found.has(i):
		read(i)
		return
	found[i] = true
	Sfx.clack()
	for m in markers:
		if m["i"] == i:
			m["page"].visible = false
	read(i)
	var n := found.size()
	if n < PAGES.size():
		G.note(G.L("Edwins Tagebuch: %d/%d Seiten. Die Seiten liegen an seiner Strecke Richtung %s – achte auf rot-weißes Band." % [n, PAGES.size(), G.lair_dir()], "Edwin's diary: %d/%d pages. The pages lie along his route towards %s – look out for red-and-white tape." % [n, PAGES.size(), G.lair_dir()]), 8)
	else:
		G.note(G.L("Du hast alle Seiten gefunden. Jetzt weißt du, was mit Edwin geschehen ist.", "You have found all the pages. Now you know what happened to Edwin."), 8, true)

func _page_text(i: int) -> String:
	var p: Array = PAGES[i]
	return "[b]%s[/b] %s" % [p[1] if G.lang == "en" else p[0], p[3] if G.lang == "en" else p[2]]

func read(i: int) -> void:
	G.hud.open_overlay("read")
	G.hud.set_panel_text("[font_size=24][b]%s[/b][/font_size]\n\n%s\n\n[color=#888]%s[/color]" % [G.L("Edwins Tagebuch – Seite %d" % (i + 1), "Edwin's diary – page %d" % (i + 1)), _page_text(i), G.L("[E] schließen", "[E] close")])

## Abschnitt fürs Tagebuch [Tab]
func journal_text() -> String:
	if not G.read_hut and found.is_empty():
		return ""
	var t := "[b]%s – %d/7 %s[/b]\n" % [G.L("Edwins Tagebuch", "Edwin's diary"), found.size(), G.L("Seiten", "pages")]
	if G.read_hut:
		t += "[i]%s[/i]\n" % G.L("Das Notizbuch aus der Hütte endet am 16. Okt. Die letzten Seiten fehlen – herausgerissen.", "The notebook from the hut ends on Oct 16. The last pages are missing – torn out.")
	var ks := found.keys()
	ks.sort()
	for i in ks:
		t += _page_text(i).replace("\n\n", " ") + "\n"
	if found.size() < 7:
		t += "[color=#aa9]%s[/color]\n" % G.L("Weitere Seiten liegen an seiner Strecke Richtung Höhle (%s) – Pfähle mit rot-weißem Absperrband." % G.lair_dir(), "More pages lie along his route towards the cave (%s) – posts with red-and-white barrier tape." % G.lair_dir())
	return t

func interactables() -> Array:
	var out := []
	var pp: Vector3 = G.player.global_position
	for i in PAGES.size():
		var pos := page_pos(i)
		if absf(pos.x - pp.x) > 4.0 or absf(pos.z - pp.z) > 4.0:
			continue
		var lbl := G.L("Edwins Seite %d nochmal lesen" % (i + 1), "Read Edwin's page %d again" % (i + 1)) if found.has(i) else G.L("Eine Tagebuchseite – lesen", "Read the diary page")
		out.append({"pos": pos, "label": lbl, "use": take_page.bind(i)})
	if not camp_found and camp_pos.distance_to(pp) < 5.0:
		out.append({"pos": camp_pos, "label": G.L("Verlassenes Lager untersuchen", "Examine the abandoned camp"), "r": 3.5, "use": func():
			camp_found = true
			G.add_evidence(G.L("Edwins verlassenes Lager", "Edwin's abandoned camp"), 2)
			G.note(G.L("Ein eingefallenes Zelt, die Feuerstelle kalt, der Rucksack aufgerissen. Edwins Lager. Etwas hat hier gewütet.", "A collapsed tent, the fireplace cold, the backpack torn open. Edwin's camp. Something went on a rampage here."), 8)})
	if not remains_found and remains_pos.distance_to(pp) < 3.5:
		out.append({"pos": remains_pos, "label": G.L("Ein grüner Hut …", "A green hat …"), "use": func():
			remains_found = true
			G.add_evidence(G.L("Edwins Überreste im Unterschlupf", "Edwin's remains in the shelter"), 3)
			G.note(G.L("Sein Hut. Seine Jacke, zerrissen. Seine Stiefel. Edwin ist nie zurückgekommen.", "His hat. His jacket, torn. His boots. Edwin never came back."), 9, true)})
	return out

## Karten-Hinweis: Bereich der nächsten noch nicht gefundenen Seite
func next_hint() -> Dictionary:
	if not G.read_hut:
		return {}
	for i in 6:
		if not found.has(i):
			var p := page_pos(i)
			return {"x": p.x, "z": p.z, "i": i}
	return {}

func _process(_dt: float) -> void:
	if G.player == null:
		return
	var pp: Vector3 = G.player.global_position
	var t := G.clock
	for m in markers:
		var nd: Node3D = m["node"]
		var d := Vector2(nd.position.x - pp.x, nd.position.z - pp.z).length()
		nd.visible = d < 300.0
		if d < 60.0:
			m["ribbons"][0].rotation.y = sin(t * 3.1 + nd.position.x) * 0.5
			m["ribbons"][1].rotation.y = 0.8 + sin(t * 2.7 + nd.position.z) * 0.6
		var i: int = m["i"]
		if i >= 0 and not found.has(i) and not near_noted.has(i) and d < 35.0:
			near_noted[i] = true
			G.note(G.L("Zwischen den Bäumen flattert etwas Rot-Weißes. Absperrband?", "Something red and white is fluttering between the trees. Barrier tape?"), 6)

func to_save() -> Dictionary:
	return {"found": found.keys(), "camp": camp_found, "remains": remains_found}

func from_save(d: Dictionary) -> void:
	found.clear()
	for i in d.get("found", []):
		found[int(i)] = true
	camp_found = d.get("camp", false)
	remains_found = d.get("remains", false)
	for m in markers:
		if m["i"] >= 0:
			m["page"].visible = not found.has(m["i"])
	hut_ammo.visible = not G.hut_ammo_taken
