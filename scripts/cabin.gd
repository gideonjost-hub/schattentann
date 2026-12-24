extends Node3D
## Begehbarer Forst-Bauwagen (Port von cabin.js + monitor.js): Bretterwände mit Türöffnung, Bogendach,
## Innenraum mit Funkstation, 2×2 Kamera-Monitoren (live, IR-Nachtsicht), Pritsche, Ofen, Pinnwand, Deckenlampe.
## Lokale Koordinaten: x = Länge (−3.2..3.2), z = Breite (−1.25..1.25, Tür auf +z), y = 0 am Boden.

const LEN := 6.4
const WID := 2.5
const HGT := 2.3
const FY := 0.6 # Fußboden
const T := 0.08 # Wandstärke
const DOOR_X := 1.6
const DW := 0.9
const DH := 1.95
const DOOR_OPEN_ROT := -1.75
const WINS := [[-1.6, 1.0], [0.1, 1.0], [-1.5, -1.0]] # Fenster: x, Seite (+1 vorne, −1 hinten); 0,9 × 0,7 m
const WIN_Y := FY + 1.45

var camp: Node
var body: StaticBody3D
var win_mat: StandardMaterial3D
var win_in: StandardMaterial3D # Scheiben von innen: tagsüber hell (draußen spiegeln sie dunkel)
var lamp: OmniLight3D
var moon_lights: Array[SpotLight3D] = [] # Mondlicht durch die Fenster (nachts, ohne Strom sonst stockdunkel)
var moon_fill: OmniLight3D
var lamp_mat: StandardMaterial3D
var led_mat: StandardMaterial3D
var door_outside := Vector3.ZERO # global, vor der Treppe
var radio_pos := Vector3.ZERO
var monitor_pos := Vector3.ZERO
var cot_pos := Vector3.ZERO
var medkit_pos := Vector3.ZERO
var door_hinge: Node3D
var door_col: CollisionShape3D
var door_open := true

# Monitore
var feeds: Array = [] # [{vp, cam, screen_mat}]
var _next := 0
var _ir_env: Environment
var _off_mat: StandardMaterial3D
var _ui: CanvasLayer
var _tiles: Array = [] # [{tex, label}]

func build(c: Node, p: Vector3, rot: float) -> void:
	camp = c
	position = Vector3(p.x, Terrain.height_at(p.x, p.z), p.z)
	rotation.y = rot
	body = StaticBody3D.new()
	body.collision_layer = 3
	add_child(body)
	var wall: StandardMaterial3D = camp._planks(Color(1.0, 0.95, 0.92), "rot") # rot gestrichen, blättert ab
	var inner: StandardMaterial3D = camp._planks(Color(0.85, 0.78, 0.66))
	var floor_m: StandardMaterial3D = camp._planks(Color(0.8, 0.7, 0.6), "dunkel")
	var dark: StandardMaterial3D = camp._mat(Color(0.08, 0.08, 0.08))
	# Boden + Fahrgestell
	_box(Vector3(LEN, 0.12, WID), floor_m, Vector3(0, FY - 0.06, 0), true)
	_box(Vector3(LEN - 0.4, 0.15, WID - 0.3), dark, Vector3(0, FY - 0.2, 0))
	for x in [-2.2, 2.2]:
		for z in [-1.1, 1.1]:
			var wh := _cyl(0.38, 0.38, 0.22, dark, Vector3(x, 0.38, z), 16)
			wh.rotation.x = PI * 0.5
	_box(Vector3(0.08, 0.08, 1.4), dark, Vector3(-LEN * 0.5 - 0.7, 0.45, 0)).rotation.y = PI * 0.5
	# Wände: außen grün gestrichen, innen Holz (zwei Schalen)
	var wy := FY + HGT * 0.5
	for m in [[wall, 0.0], [inner, T]]:
		var mat: StandardMaterial3D = m[0]
		var o: float = m[1]
		var col := o == 0.0
		_box(Vector3(LEN, HGT, T), mat, Vector3(0, wy, -WID * 0.5 + T * 0.5 + o), col) # hinten
		var dl := DOOR_X - DW * 0.5
		var dr := DOOR_X + DW * 0.5
		_box(Vector3(dl + LEN * 0.5, HGT, T), mat, Vector3((-LEN * 0.5 + dl) * 0.5, wy, WID * 0.5 - T * 0.5 - o), col) # vorne links
		_box(Vector3(LEN * 0.5 - dr, HGT, T), mat, Vector3((LEN * 0.5 + dr) * 0.5, wy, WID * 0.5 - T * 0.5 - o), col) # vorne rechts
		_box(Vector3(DW, HGT - DH, T), mat, Vector3(DOOR_X, FY + DH + (HGT - DH) * 0.5, WID * 0.5 - T * 0.5 - o), col) # Sturz
		for sx in [-1.0, 1.0]:
			_box(Vector3(T, HGT, WID), mat, Vector3(sx * (LEN * 0.5 - T * 0.5 - o), wy, 0), col)
	# Decke (Kollision) + Bogendach
	var ceil_c := CollisionShape3D.new()
	var cs := BoxShape3D.new()
	cs.size = Vector3(LEN, 0.1, WID)
	ceil_c.shape = cs
	ceil_c.position = Vector3(0, FY + HGT + 0.05, 0)
	body.add_child(ceil_c)
	_roof(camp._mat(Color(0.22, 0.22, 0.23), 0.55), inner)
	# Regen endet schon über dem Dachfirst (Tropfen sind 0,6 m lange Striche)
	var rtop := FY + HGT + 0.55 + 0.4
	G.rain_shelter(self, Vector3(LEN + 0.4, rtop - FY, WID + 0.4), Vector3(0, (rtop + FY) * 0.5, 0))
	# Fenster (leuchten, wenn Strom da ist)
	win_mat = StandardMaterial3D.new()
	win_mat.albedo_color = Color(0.05, 0.06, 0.07)
	win_mat.roughness = 0.1
	win_mat.emission_enabled = true
	win_mat.emission = Color(1.0, 0.75, 0.4)
	win_mat.emission_energy_multiplier = 0.0
	win_in = win_mat.duplicate()
	var trim: StandardMaterial3D = camp._planks(Color(1.5, 1.45, 1.35)) # verwittertes Weiß: reines Weiß leuchtete nachts wie eine Lampe
	for w in WINS:
		for s in [1.0, -1.0]: # außen/innen
			var z: float = w[1] * (WID * 0.5 + 0.012 * s - (T * 2.0 if s < 0.0 else 0.0))
			_box(Vector3(0.9, 0.7, 0.01), win_mat if s > 0.0 else win_in, Vector3(w[0], FY + 1.45, z))
			_box(Vector3(1.0, 0.06, 0.03), trim, Vector3(w[0], FY + 1.82, z))
			_box(Vector3(1.0, 0.06, 0.03), trim, Vector3(w[0], FY + 1.08, z))
			_box(Vector3(0.03, 0.7, 0.03), trim, Vector3(w[0], FY + 1.45, z))
	# Tür: schwenkt nach außen auf; zu = Kollision (Spieler sicher vor dem Hineingreifen)
	door_hinge = Node3D.new()
	add_child(door_hinge)
	door_hinge.position = Vector3(DOOR_X - DW * 0.5, FY, WID * 0.5 + 0.03)
	door_hinge.rotation.y = DOOR_OPEN_ROT
	var leaf := _box(Vector3(DW, DH, 0.05), camp._mat(Color(0.82, 0.62, 0.22)), Vector3(DW * 0.5, DH * 0.5, 0))
	remove_child(leaf)
	door_hinge.add_child(leaf)
	var knob_m: StandardMaterial3D = camp._mat(Color(0.15, 0.15, 0.16), 0.4)
	for kz in [0.05, -0.05]:
		var knob := _box(Vector3(0.1, 0.05, 0.05), knob_m, Vector3(DW - 0.13, 1.0, kz))
		remove_child(knob)
		door_hinge.add_child(knob)
	door_col = CollisionShape3D.new()
	var dcs := BoxShape3D.new()
	dcs.size = Vector3(DW, DH, 0.12)
	door_col.shape = dcs
	door_col.position = Vector3(DOOR_X, FY + DH * 0.5, WID * 0.5 - T * 0.5)
	door_col.disabled = true
	body.add_child(door_col)
	# Treppe: sichtbare Stufen + Rampe als Kollision
	var step_m: StandardMaterial3D = camp._planks(Color(1.0, 0.9, 0.8))
	for i in 3:
		_box(Vector3(DW, 0.06, 0.32), step_m, Vector3(DOOR_X, FY - 0.15 - i * 0.18, WID * 0.5 + 0.2 + i * 0.3))
	var ramp := CollisionShape3D.new()
	var rs := BoxShape3D.new()
	rs.size = Vector3(DW + 0.2, 0.1, 1.45)
	ramp.shape = rs
	ramp.position = Vector3(DOOR_X, FY * 0.5 - 0.05, WID * 0.5 + 0.62)
	ramp.rotation.x = atan2(FY, 1.3)
	body.add_child(ramp)
	door_outside = to_global(Vector3(DOOR_X, 0, WID * 0.5 + 1.5))
	_interior(inner, dark)
	_mast()
	_build_views()
	_build_monitors()

# ---------------- Bausteine ----------------
func _box(size: Vector3, mat: Material, pos: Vector3, collide := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	if collide:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = size
		c.shape = s
		c.position = pos
		body.add_child(c)
	return mi

func _cyl(r1: float, r2: float, h: float, mat: Material, pos: Vector3, seg := 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r2
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

## Bogendach: Halbellipse über die ganze Länge (außen Blech), innen Holz, Stirnseiten zu
func _roof(metal: StandardMaterial3D, inner: StandardMaterial3D) -> void:
	var segs := 14
	var rw := WID * 0.5 + 0.12
	var rh := 0.55
	var y0 := FY + HGT
	for side in [[metal, 1.0, LEN * 0.5 + 0.15], [inner, 0.96, LEN * 0.5 - T]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var k: float = side[1]
		var hx: float = side[2]
		for i in segs:
			var a0 := PI * i / segs
			var a1 := PI * (i + 1) / segs
			var p0 := Vector3(0, y0 + sin(a0) * rh * k, cos(a0) * rw * k)
			var p1 := Vector3(0, y0 + sin(a1) * rh * k, cos(a1) * rw * k)
			var n0 := Vector3(0, sin(a0) / rh, cos(a0) / rw).normalized() * (1.0 if k == 1.0 else -1.0)
			var n1 := Vector3(0, sin(a1) / rh, cos(a1) / rw).normalized() * (1.0 if k == 1.0 else -1.0)
			var q := [p0 + Vector3(-hx, 0, 0), p1 + Vector3(-hx, 0, 0), p1 + Vector3(hx, 0, 0), p0 + Vector3(hx, 0, 0)]
			var nn := [n0, n1, n1, n0]
			var order := [0, 1, 2, 0, 2, 3] if k == 1.0 else [0, 2, 1, 0, 3, 2]
			for j in order:
				st.set_normal(nn[j])
				st.set_uv(Vector2(q[j].x, q[j].z))
				st.add_vertex(q[j])
		# Stirnseiten (Fächer), beidseitig
		for sx in [-1.0, 1.0]:
			for i in segs:
				var a0 := PI * i / segs
				var a1 := PI * (i + 1) / segs
				var c := Vector3(sx * hx, y0, 0)
				var p0 := Vector3(sx * hx, y0 + sin(a0) * rh * k, cos(a0) * rw * k)
				var p1 := Vector3(sx * hx, y0 + sin(a1) * rh * k, cos(a1) * rw * k)
				for v in [c, p0, p1, c, p1, p0]:
					st.set_normal(Vector3(sx, 0, 0))
					st.set_uv(Vector2(v.z, v.y))
					st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = side[0]
		add_child(mi)
	# Rippen
	for x in range(-3, 4):
		_box(Vector3(0.04, 0.03, WID + 0.2), metal, Vector3(x * 0.95, y0 + rh + 0.01, 0))

func _interior(inner: StandardMaterial3D, dark: StandardMaterial3D) -> void:
	var furn: StandardMaterial3D = camp._mat(Color(0.36, 0.26, 0.17))
	var furn_d: StandardMaterial3D = camp._mat(Color(0.24, 0.17, 0.11))
	var bz := -WID * 0.5 + T * 2.0 # Innenseite Rückwand
	# Pritsche (West, an der Rückwand)
	_box(Vector3(1.9, 0.06, 0.75), furn, Vector3(-2.15, FY + 0.42, bz + 0.4))
	for lx in [-3.0, -1.3]:
		for lz in [bz + 0.07, bz + 0.73]:
			_box(Vector3(0.05, 0.42, 0.05), furn_d, Vector3(lx, FY + 0.21, lz))
	_box(Vector3(1.85, 0.12, 0.7), camp._mat(Color(0.3, 0.33, 0.24)), Vector3(-2.15, FY + 0.51, bz + 0.4))
	_box(Vector3(0.4, 0.1, 0.5), camp._mat(Color(0.78, 0.76, 0.7)), Vector3(-2.85, FY + 0.62, bz + 0.4))
	_box(Vector3(1.1, 0.03, 0.72), camp._mat(Color(0.45, 0.16, 0.12)), Vector3(-1.75, FY + 0.585, bz + 0.4)) # Decke
	cot_pos = to_global(Vector3(-2.0, FY + 0.6, bz + 0.4))
	# Verbandskasten an der Rückwand über dem Kopfende der Pritsche: weiß mit rotem Kreuz
	_box(Vector3(0.34, 0.26, 0.1), camp._mat(Color(0.92, 0.9, 0.84)), Vector3(-2.85, FY + 1.3, bz + 0.06))
	_box(Vector3(0.16, 0.05, 0.02), camp._mat(Color(0.8, 0.1, 0.08)), Vector3(-2.85, FY + 1.3, bz + 0.115))
	_box(Vector3(0.05, 0.16, 0.02), camp._mat(Color(0.8, 0.1, 0.08)), Vector3(-2.85, FY + 1.3, bz + 0.115))
	medkit_pos = to_global(Vector3(-2.85, FY + 1.3, bz + 0.1))
	# Schreibtisch (Ost, an der Rückwand) + Stuhl
	var dx := 1.15
	var dlen := 2.5
	var ddep := 0.62
	var dz := bz + ddep * 0.5
	_box(Vector3(dlen, 0.05, ddep), furn, Vector3(dx, FY + 0.75, dz))
	_box(Vector3(0.5, 0.7, ddep - 0.06), furn_d, Vector3(dx - dlen * 0.5 + 0.3, FY + 0.37, dz))
	for lx in [dx + dlen * 0.5 - 0.05]:
		for lz in [bz + 0.05, bz + ddep - 0.05]:
			_box(Vector3(0.05, 0.75, 0.05), furn_d, Vector3(lx, FY + 0.37, lz))
	_box(Vector3(0.42, 0.05, 0.42), furn_d, Vector3(0.9, FY + 0.46, dz + 0.65))
	_box(Vector3(0.42, 0.45, 0.04), furn_d, Vector3(0.9, FY + 0.7, dz + 0.86))
	for lx in [0.72, 1.08]:
		for lz in [dz + 0.47, dz + 0.83]:
			_box(Vector3(0.04, 0.46, 0.04), dark, Vector3(lx, FY + 0.23, lz))
	# Funkstation (links auf dem Tisch)
	var ty := FY + 0.775
	var radio_m: StandardMaterial3D = camp._mat(Color(0.2, 0.21, 0.2), 0.5)
	_box(Vector3(0.46, 0.2, 0.3), radio_m, Vector3(0.25, ty + 0.1, bz + 0.2))
	_box(Vector3(0.4, 0.12, 0.01), camp._mat(Color(0.1, 0.1, 0.1)), Vector3(0.25, ty + 0.11, bz + 0.355))
	for i in 3:
		_cyl(0.022, 0.022, 0.02, camp._mat(Color(0.7, 0.7, 0.68)), Vector3(0.1 + i * 0.12, ty + 0.06, bz + 0.36), 10).rotation.x = PI * 0.5
	led_mat = StandardMaterial3D.new()
	led_mat.albedo_color = Color(0.2, 1.0, 0.3)
	led_mat.emission_enabled = true
	led_mat.emission = Color(0.2, 1.0, 0.3)
	_box(Vector3(0.02, 0.02, 0.01), led_mat, Vector3(0.43, ty + 0.17, bz + 0.356))
	_box(Vector3(0.18, 0.22, 0.16), radio_m, Vector3(-0.1, ty + 0.11, bz + 0.15)) # Lautsprecher
	_cyl(0.05, 0.06, 0.02, dark, Vector3(0.0, ty + 0.01, bz + 0.48)) # Mikrofon
	_cyl(0.008, 0.008, 0.18, dark, Vector3(0.0, ty + 0.1, bz + 0.48))
	_box(Vector3(0.05, 0.06, 0.05), dark, Vector3(0.0, ty + 0.2, bz + 0.48))
	_box(Vector3(0.3, 0.42, 0.005), camp._mat(Color(0.9, 0.88, 0.8)), Vector3(0.25, FY + 1.35, bz + 0.003)) # Frequenzliste
	radio_pos = to_global(Vector3(0.25, ty + 0.2, bz + 0.3))
	# Monitorwand: 2×2 Röhrenmonitore (rechts auf dem Tisch)
	var crt: StandardMaterial3D = camp._mat(Color(0.75, 0.72, 0.64), 0.6)
	_off_mat = StandardMaterial3D.new()
	_off_mat.albedo_color = Color(0.03, 0.04, 0.035)
	_off_mat.roughness = 0.15
	for i in 4:
		var mx := 1.45 + (i % 2) * 0.42
		var my := ty + 0.17 + (i / 2) * 0.35
		_box(Vector3(0.4, 0.33, 0.32), crt, Vector3(mx, my, bz + 0.19))
		var scr := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.33, 0.25)
		scr.mesh = qm
		scr.material_override = _off_mat
		scr.position = Vector3(mx, my + 0.01, bz + 0.352)
		add_child(scr)
		feeds.append({"screen": scr})
	monitor_pos = to_global(Vector3(1.66, ty + 0.35, bz + 0.3))
	_box(Vector3(0.45, 0.02, 0.15), dark, Vector3(1.66, ty + 0.01, bz + 0.48)) # Tastatur
	_cyl(0.04, 0.035, 0.09, camp._mat(Color(0.7, 0.2, 0.15)), Vector3(2.2, ty + 0.045, bz + 0.45), 10) # Tasse
	# Ofen + Holzkiste (Ostecke, rechts neben der Tür)
	var iron: StandardMaterial3D = camp._mat(Color(0.12, 0.11, 0.1), 0.7)
	var ox := LEN * 0.5 - T * 2.0 - 0.32
	var oz := WID * 0.5 - T * 2.0 - 0.32
	_box(Vector3(0.5, 0.65, 0.5), iron, Vector3(ox, FY + 0.33, oz))
	_box(Vector3(0.3, 0.2, 0.01), camp._mat(Color(1.0, 0.45, 0.15)), Vector3(ox - 0.255, FY + 0.3, oz)).rotation.y = PI * 0.5
	_cyl(0.06, 0.06, HGT + 0.9, iron, Vector3(ox, FY + 0.65 + (HGT + 0.9) * 0.5, oz))
	_box(Vector3(0.45, 0.35, 0.4), furn_d, Vector3(ox, FY + 0.18, oz - 0.6))
	_evidence_wall()
	# Haken mit Jacke an der Westwand
	_box(Vector3(0.12, 0.7, 0.42), camp._mat(Color(0.35, 0.3, 0.16)), Vector3(-LEN * 0.5 + T * 2.0 + 0.07, FY + 1.3, 0.6))
	# Teppich
	_box(Vector3(1.8, 0.01, 0.9), camp._mat(Color(0.4, 0.17, 0.12)), Vector3(-0.2, FY + 0.005, 0.25))
	# Deckenlampe + Licht (ohne Schatten)
	lamp_mat = StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.9, 0.7)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.85, 0.6)
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	bulb.mesh = sm
	bulb.material_override = lamp_mat
	bulb.position = Vector3(0.0, FY + HGT + 0.15, 0)
	add_child(bulb)
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.82, 0.6)
	lamp.omni_range = 5.5
	lamp.light_energy = 0.0
	lamp.position = Vector3(0.0, FY + HGT - 0.05, 0.1)
	add_child(lamp)
	# Mondlicht: kühle, schwache Kegel von den Fenstern schräg nach unten in den Wagen
	for w in [[-1.6, 1.0], [0.1, 1.0], [-1.5, -1.0]]:
		var ml := SpotLight3D.new()
		ml.light_color = Color(0.55, 0.68, 1.0)
		ml.spot_range = 4.5
		ml.spot_angle = 42.0
		ml.spot_angle_attenuation = 0.6
		ml.light_energy = 0.0
		ml.shadow_enabled = false
		var mp := Vector3(w[0], FY + 1.55, w[1] * (WID * 0.5 - 0.1))
		ml.transform = Transform3D(Basis.looking_at(Vector3(w[0] + 0.3, FY, -w[1] * 0.4) - mp, Vector3.UP), mp)
		add_child(ml)
		moon_lights.append(ml)
	moon_fill = OmniLight3D.new() # schwache Aufhellung, damit man die Umrisse im Wagen erkennt
	moon_fill.light_color = Color(0.5, 0.62, 0.95)
	moon_fill.omni_range = 3.4
	moon_fill.light_energy = 0.0
	moon_fill.shadow_enabled = false
	moon_fill.position = Vector3(0.0, FY + 1.3, 0.0)
	add_child(moon_fill)

# ---------------- Beweiswand (Stirnwand Ost) ----------------
## Korkwand mit den eigenen Fotos und Wildkamera-Bildern, roter Faden zwischen den Bildern mit Beweiswert,
## dazu für je drei Beweise ein Notizzettel. Füllt sich im Lauf des Spiels.
const WALL_N := 9
var _wall: Node3D
var wall_pos := Vector3.ZERO

func _evidence_wall() -> void:
	var px := LEN * 0.5 - T * 2.0 - 0.012
	_box(Vector3(0.03, 1.12, 1.5), camp._mat(Color(0.3, 0.2, 0.12)), Vector3(px + 0.004, FY + 1.45, -0.38))
	_box(Vector3(0.02, 1.04, 1.42), camp._mat(Color(0.56, 0.41, 0.25)), Vector3(px - 0.006, FY + 1.45, -0.38))
	wall_pos = to_global(Vector3(px - 0.05, FY + 1.45, -0.38))
	_wall = Node3D.new() # z = nach rechts, y = hoch, Mitte der Wand
	add_child(_wall)
	_wall.position = Vector3(px - 0.018, FY + 1.45, -0.38)
	_wall.rotation.y = -PI * 0.5
	refresh_wall()

func _pin(q: Vector3, size: Vector2, m: Material, rot: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	mi.material_override = m
	mi.position = q
	mi.rotation.z = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall.add_child(mi)
	return mi

func refresh_wall() -> void:
	if _wall == null:
		return
	for c in _wall.get_children():
		c.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# Zettel und Kartenausschnitt (immer da), mehr Zettel mit mehr Beweisen
	_pin(Vector3(-0.5, 0.26, 0.001), Vector2(0.34, 0.4), camp._mat(Color(0.72, 0.68, 0.5)), 0.04)
	for i in mini(10, 2 + G.evidence / 3):
		_pin(Vector3(rng.randf_range(-0.62, 0.62), rng.randf_range(-0.45, 0.45), 0.002 + i * 0.0003), Vector2(rng.randf_range(0.08, 0.13), rng.randf_range(0.1, 0.16)), camp._mat(Color(0.86, 0.82, 0.7) if i % 3 else Color(0.78, 0.7, 0.4)), rng.randf_range(-0.2, 0.2))
	var shots: Array = G.items.wall_photos(WALL_N) if G.items else []
	var last := Vector3.INF
	for i in shots.size():
		var q := Vector3((i % 3 - 1) * 0.45 + rng.randf_range(-0.03, 0.03), 0.32 - (i / 3) * 0.33 + rng.randf_range(-0.02, 0.02), 0.006 + i * 0.0004)
		var rot := rng.randf_range(-0.09, 0.09)
		_pin(q, Vector2(0.4, 0.245), camp._mat(Color(0.88, 0.86, 0.8)), rot)
		var m := StandardMaterial3D.new()
		m.albedo_texture = shots[i]["tex"]
		m.roughness = 0.6
		_pin(q + Vector3(0, 0.004, 0.0015), Vector2(0.37, 0.208), m, rot)
		var top := q + Vector3(0, 0.105, 0.006)
		if int(shots[i].get("points", 0)) > 0:
			_pin(top, Vector2(0.022, 0.022), camp._mat(Color(0.7, 0.06, 0.04)), PI * 0.25)
			if last != Vector3.INF: # roter Faden
				var d := top - last
				_pin((top + last) * 0.5 + Vector3(0, 0, 0.004), Vector2(d.length(), 0.008), camp._mat(Color(0.62, 0.05, 0.04)), atan2(d.y, d.x))
			last = top

func _mast() -> void:
	var steel: StandardMaterial3D = camp._mat(Color(0.5, 0.5, 0.52), 0.4)
	var mx := -LEN * 0.5 - 0.3
	_cyl(0.03, 0.05, 7.0, steel, Vector3(mx, 3.5, -0.6))
	_box(Vector3(0.04, 0.04, 1.1), steel, Vector3(mx, 6.6, -0.6)).rotation.x = 0.0
	for i in 5:
		_box(Vector3(0.02, 0.3 - i * 0.04, 0.02), steel, Vector3(mx, 6.6, -1.1 + i * 0.25))

# ---------------- Zustand ----------------
## Tür auf/zu (zu: Kollision, das Biest kann nicht hineingreifen)
func toggle_door(open := not door_open, snd := true) -> void:
	if open == door_open:
		return
	door_open = open
	door_col.set_deferred("disabled", open)
	var tw := create_tween()
	tw.tween_property(door_hinge, "rotation:y", DOOR_OPEN_ROT if open else 0.0, 0.5 if snd else 0.01).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT if open else Tween.EASE_IN)
	if not snd:
		return
	if not Sfx.rec.has("door_close"): # synthetisch wie früher
		if not open:
			tw.tween_callback(func(): Sfx.play3d("thump", door_pos(), -2.0, 1.4, 40.0, 4.0))
		else:
			Sfx.play2d("click", -6.0, 0.7)
		return
	if open:
		Sfx.play3d("door_open", door_pos(), -4.0, randf_range(0.95, 1.05), 40.0, 4.0)
		return
	tw.tween_callback(func(): Sfx.play3d("door_close", door_pos(), -2.0, randf_range(0.95, 1.05), 40.0, 4.0))
	if G.player and in_cabin(G.player.global_position): # von innen: Riegel vor
		tw.tween_interval(0.45)
		tw.tween_callback(func(): Sfx.play3d("door_bolt", door_pos(), -4.0, 1.0, 30.0, 3.0))

func door_pos() -> Vector3:
	return to_global(Vector3(DOOR_X, FY + 1.0, WID * 0.5))

func in_cabin(p: Vector3) -> bool:
	var l := to_local(p)
	return absf(l.x) < LEN * 0.5 - T and absf(l.z) < WID * 0.5 - T and l.y > FY - 0.3 and l.y < FY + HGT

func _process(dt: float) -> void:
	if G.items and not G.items.photos_changed.is_connected(refresh_wall):
		G.items.photos_changed.connect(refresh_wall)
		G.evidence_added.connect(func(_a, _b): refresh_wall())
		refresh_wall()
	var pw: bool = camp != null and camp.has_power()
	lamp.light_energy = lerpf(lamp.light_energy, 1.3 if pw else 0.3 * (1.0 - G.night_factor()), minf(1.0, dt * 6.0))
	lamp_mat.emission_energy_multiplier = 3.0 if pw else 0.0
	led_mat.emission_energy_multiplier = 4.0 if pw else 0.0
	var moon: float = G.night_factor() * (1.0 - (float(G.weather.k["cloud"]) * 0.6 if G.weather else 0.0))
	# Fensterlicht: nachts Mond (bläulich, nur ohne Strom), tagsüber kühles Tageslicht
	var day: float = 1.0 - G.night_factor()
	var c := Color(0.55, 0.68, 1.0).lerp(Color(0.92, 0.96, 1.0), day)
	for ml in moon_lights:
		ml.light_color = c
		ml.light_energy = (0.0 if pw else 0.6 * moon) + 2.4 * day
	moon_fill.light_color = c
	moon_fill.omni_range = 3.4 + 2.0 * day
	moon_fill.light_energy = (0.0 if pw else 0.35 * moon) + 1.1 * day
	win_mat.emission = Color(1.0, 0.68, 0.32) if pw else Color(0.35, 0.45, 0.55)
	win_mat.emission_energy_multiplier = lerpf(0.25, 1.5, G.night_factor()) if pw else 0.03 * moon # ohne Strom dunkles Glas
	win_in.emission = Color(0.35, 0.45, 0.65).lerp(Color(0.72, 0.8, 0.82), day)
	win_in.emission_energy_multiplier = lerpf(0.25 * moon, 1.0, day)
	_update_monitors(pw)
	_update_views(dt, pw)

# ---------------- Blick durch die Fenster ----------------
## Die Wände sind massiv; von innen zeigt jede Scheibe ein kleines Echtzeitbild des Waldes. Die Kamera steht im Auge des Spielers,
## ihr Bildausschnitt ist genau das Fenster (verschobener Kegel, Nahebene hinter der Wand) – die Perspektive stimmt beim Umhergehen.
## Gerendert wird nur, solange der Spieler im Wagen ist, und je Bild höchstens ein Fenster.
var _views: Array = [] # {vp, cam, quad, mat}
var _view_next := 0
var _view_env: Environment
var _view_env_t := 0.0
var haze: Array = [0.0, 0.0, 0.0] # Atem an der Scheibe (Biest am Fenster)

func _build_views() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded;
uniform sampler2D feed : source_color, filter_nearest;
uniform float gain = 1.0;
uniform float lamp = 0.0; // Licht im Wagen spiegelt sich
uniform float haze = 0.0; // Atem auf der Scheibe
void fragment() {
	vec3 c = texture(feed, UV).rgb * gain;
	vec2 q = floor(UV * vec2(108.0, 84.0)) / vec2(108.0, 84.0);
	float n = fract(sin(dot(q, vec2(12.9898, 78.233))) * 43758.5453);
	float edge = smoothstep(0.32, 0.5, max(abs(q.x - 0.5), abs(q.y - 0.5))); // beschlagener Rand
	c = mix(c, vec3(0.045, 0.05, 0.055), edge * (0.35 + 0.3 * n));
	c += vec3(0.02, 0.013, 0.006) * lamp * (0.6 + 0.8 * smoothstep(0.9, 0.2, distance(q, vec2(0.7, 0.2))));
	float b = smoothstep(0.3, 0.0, length((q - vec2(0.5, 0.62)) * vec2(1.0, 1.3)) + n * 0.06) * haze;
	c = mix(c, vec3(0.1, 0.115, 0.13), b * 0.85);
	ALBEDO = c;
}
"""
	for w in WINS:
		var vp := SubViewport.new()
		vp.size = Vector2i(180, 140)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.positional_shadow_atlas_size = 0
		var cam := Camera3D.new()
		cam.cull_mask &= ~2 # ohne Gewehr und Hände
		vp.add_child(cam)
		add_child(vp)
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("feed", vp.get_texture())
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.9, 0.7)
		q.mesh = qm
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		q.position = Vector3(w[0], WIN_Y, w[1] * 1.07) # knapp vor der alten Scheibe, hinter dem Fensterkreuz
		q.rotation.y = PI if w[1] > 0.0 else 0.0
		q.visible = false
		_views.append({"vp": vp, "cam": cam, "quad": q, "mat": m})

func _update_views(dt: float, pw: bool) -> void:
	if G.player == null or _views.is_empty():
		return
	var inside: bool = G.player.in_cabin and G.running
	for v in _views:
		v["quad"].visible = inside and v.has("ready")
	for i in 3:
		haze[i] = maxf(0.0, float(haze[i]) - dt * 0.06)
	if not inside:
		return
	_view_env_t -= dt
	if _view_env == null or _view_env_t <= 0.0: # gleiche Stimmung wie draußen, ohne die teuren Effekte
		_view_env_t = 1.0
		_view_env = G.sky.env.duplicate()
		for k in ["ssao_enabled", "ssil_enabled", "ssr_enabled", "glow_enabled", "volumetric_fog_enabled"]:
			_view_env.set(k, false)
	var e: Vector3 = G.player.cam.global_position
	var look: Vector3 = -G.player.cam.global_transform.basis.z
	var todo: Array = []
	for i in 3:
		var c: Vector3 = _views[i]["quad"].global_position
		var n: Vector3 = _views[i]["quad"].global_transform.basis.z
		var d := (e - c).dot(n)
		if d > 0.12 and (c - e).normalized().dot(look) > 0.35 or not _views[i].has("ready"):
			todo.append([i, c, n, maxf(d, 0.12)])
	if todo.is_empty():
		return
	_view_next += 1
	var t: Array = todo[_view_next % todo.size()]
	var v: Dictionary = _views[t[0]]
	var cam: Camera3D = v["cam"]
	var n: Vector3 = t[2]
	var d: float = t[3]
	var bs := Basis(Vector3.UP.cross(n).normalized(), Vector3.UP, n)
	cam.global_transform = Transform3D(bs, e)
	var near := d + 0.24
	var k := near / d
	var o: Vector3 = (t[1] as Vector3) - e
	cam.set_frustum(0.7 * k, Vector2(o.dot(bs.x), o.dot(bs.y)) * k, near, 260.0)
	cam.environment = _view_env
	(v["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	v["ready"] = true
	var m: ShaderMaterial = v["mat"]
	m.set_shader_parameter("gain", lerpf(1.0, 1.5, G.night_factor()))
	m.set_shader_parameter("lamp", 1.0 if pw else 0.0)
	m.set_shader_parameter("haze", haze[t[0]])

## Führt die Linie a (im Wagen) → b (draußen) durch eine Scheibe? Punkt knapp außerhalb der Scheibe, sonst INF
func through_window(a: Vector3, b: Vector3) -> Vector3:
	var la := to_local(a)
	var lb := to_local(b)
	for w in WINS:
		var z: float = w[1] * (WID * 0.5)
		if (la.z - z) * (lb.z - z) >= 0.0 or absf(la.z) > WID * 0.5:
			continue
		var p := la.lerp(lb, (z - la.z) / (lb.z - la.z))
		if absf(p.x - w[0]) < 0.45 and absf(p.y - WIN_Y) < 0.35:
			return to_global(p + Vector3(0, 0, w[1] * 0.1))
	return Vector3.INF

## Platz des Biests draußen vor Fenster i
func window_spot(i: int, out := 1.0) -> Vector3:
	var p := to_global(Vector3(WINS[i][0], 0, WINS[i][1] * (WID * 0.5 + out)))
	return Vector3(p.x, Terrain.height_at(p.x, p.z), p.z)

# ---------------- Monitore (monitor.js) ----------------
## Je Monitor ein kleiner SubViewport mit eigener IR-Umgebung (Nacht wird grau sichtbar).
## Gerendert wird nur in der Nähe des Bauwagens, und pro Bild höchstens EINE Kamera (reihum).
func _build_monitors() -> void:
	_ir_env = Environment.new()
	_ir_env.background_mode = Environment.BG_COLOR
	_ir_env.background_color = Color(0.25, 0.25, 0.25)
	_ir_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_ir_env.ambient_light_color = Color(1, 1, 1)
	_ir_env.ambient_light_energy = 1.4
	_ir_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_ir_env.tonemap_exposure = 1.3
	_ir_env.fog_enabled = true
	_ir_env.fog_light_color = Color(0.3, 0.3, 0.3)
	_ir_env.fog_density = 0.012
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded;
uniform sampler2D feed : source_color, filter_nearest;
uniform float on = 1.0;
void fragment() {
	// Retro: grobe Bildpunkte (240×180), 10 Grünstufen mit schwachem Bayer-Raster (stärker war es zu krisselig)
	vec2 px = floor(UV * vec2(240.0, 180.0));
	vec2 uv = (px + 0.5) / vec2(240.0, 180.0);
	vec3 c = texture(feed, uv).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	float n = fract(sin(dot(px * 0.37 + floor(TIME * 12.0), vec2(12.9898, 78.233))) * 43758.5453);
	l = l * 1.25 + (n - 0.5) * 0.025;
	l *= 0.93 + 0.07 * step(0.5, fract(px.y * 0.5));
	int bi = int(mod(px.x, 4.0)) + int(mod(px.y, 4.0)) * 4;
	float bay[16] = float[](0.,8.,2.,10.,12.,4.,14.,6.,3.,11.,1.,9.,15.,7.,13.,5.);
	l = floor(clamp(l, 0.0, 1.0) * 10.0 + 0.5 + ((bay[bi] + 0.5) / 16.0 - 0.5) * 0.45) / 10.0;
	float vig = smoothstep(0.85, 0.35, length(uv - 0.5));
	ALBEDO = vec3(l * 0.82, l, l * 0.78) * vig * on;
}
"""
	for i in feeds.size():
		var vp := SubViewport.new()
		vp.size = Vector2i(320, 240)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.positional_shadow_atlas_size = 0
		var c := Camera3D.new()
		c.fov = 62.0
		c.far = 140.0
		c.near = 0.25 # nicht das eigene Gehäuse von innen
		c.environment = _ir_env
		vp.add_child(c)
		add_child(vp)
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("feed", vp.get_texture())
		feeds[i]["vp"] = vp
		feeds[i]["cam"] = c
		feeds[i]["mat"] = m
		feeds[i]["num"] = -1

func _cams() -> Array:
	var out := []
	for o in G.placed:
		if o.get("type") == "trailcam" and not o.get("broken", false):
			out.append(o)
	out.sort_custom(func(a, b): return int(a.get("num", 0)) < int(b.get("num", 0)))
	return out

func _update_monitors(pw: bool) -> void:
	if G.player == null:
		return
	var near: bool = G.overlay == "monitor" or G.player.global_position.distance_to(global_position) < 14.0
	var cams := _cams()
	for i in feeds.size():
		var f: Dictionary = feeds[i]
		var live: bool = pw and i < cams.size()
		var scr: MeshInstance3D = f["screen"]
		scr.material_override = f["mat"] if live else _off_mat
		if live:
			var o: Dictionary = cams[i]
			f["num"] = o.get("num", 0)
			var cam: Camera3D = f["cam"]
			var lens: Vector3 = o["pos"] + Vector3.UP * 1.05
			cam.global_position = lens
			cam.look_at(lens + Vector3(-sin(o["yaw"]) * 10.0, -0.3, -cos(o["yaw"]) * 10.0))
		else:
			f["num"] = -1
	if not near or not pw or cams.is_empty():
		return
	# eine Kamera pro Bild neu zeichnen
	var n := mini(cams.size(), feeds.size())
	_next = (_next + 1) % n
	var vp: SubViewport = feeds[_next]["vp"]
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if G.overlay == "monitor":
		_refresh_ui()

## Vollbild-Ansicht [E] am Monitor
func open_monitor() -> void:
	if not camp.has_power():
		G.note(G.L("Kein Strom. Der Generator muss laufen.", "No power. The generator has to run."), 4)
		return
	if _cams().is_empty():
		G.note(G.L("Keine Wildkamera aufgestellt. Die Monitore zeigen nur Rauschen.", "No trail camera set up. The monitors only show static."), 5)
		return
	if _ui == null:
		_make_ui()
	G.hud.open_overlay("monitor")
	_ui.visible = true
	_refresh_ui()
	Sfx.play2d("click", -10.0)

func _make_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 8
	add_child(_ui)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.025, 0.02, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 60
	box.offset_right = -60
	box.offset_top = 30
	box.offset_bottom = -30
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(box)
	var head := Label.new()
	head.text = G.L("ÜBERWACHUNG · BAUWAGEN", "SURVEILLANCE · TRAILER")
	head.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
	box.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	box.add_child(grid)
	for i in feeds.size():
		var tile := Control.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tile.clip_contents = true
		grid.add_child(tile)
		var tr := TextureRect.new()
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.material = _ui_mat()
		tile.add_child(tr)
		var lb := Label.new()
		lb.position = Vector2(10, 6)
		lb.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75))
		tile.add_child(lb)
		_tiles.append({"tex": tr, "label": lb})
	var foot := Label.new()
	foot.text = G.L("[E] schließen · Kameras laufen weiter, auch wenn du nicht hinsiehst", "[E] close · cameras keep running even when you are not watching")
	foot.add_theme_color_override("font_color", Color(0.6, 0.75, 0.6))
	box.add_child(foot)

func _ui_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	// Retro: grobe Bildpunkte (240×180), 10 Grünstufen mit schwachem Bayer-Raster (stärker war es zu krisselig)
	vec2 px = floor(UV * vec2(240.0, 180.0));
	vec3 c = texture(TEXTURE, (px + 0.5) / vec2(240.0, 180.0)).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11)) * 1.25;
	float n = fract(sin(dot(px * 0.37 + floor(TIME * 12.0), vec2(12.9898, 78.233))) * 43758.5453);
	l += (n - 0.5) * 0.02;
	l *= 0.95 + 0.05 * step(0.5, fract(px.y * 0.5));
	int bi = int(mod(px.x, 4.0)) + int(mod(px.y, 4.0)) * 4;
	float bay[16] = float[](0.,8.,2.,10.,12.,4.,14.,6.,3.,11.,1.,9.,15.,7.,13.,5.);
	l = floor(clamp(l, 0.0, 1.0) * 10.0 + 0.5 + ((bay[bi] + 0.5) / 16.0 - 0.5) * 0.45) / 10.0;
	COLOR = vec4(l * 0.82, l, l * 0.78, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func _refresh_ui() -> void:
	if _ui == null:
		return
	_ui.visible = G.overlay == "monitor"
	for i in _tiles.size():
		var t: Dictionary = _tiles[i]
		var f: Dictionary = feeds[i]
		var num: int = f["num"]
		var tr: TextureRect = t["tex"]
		var lb: Label = t["label"]
		tr.texture = f["vp"].get_texture() if num >= 0 else null
		lb.text = ("CAM %d · %s" % [num, G.fmt_time(fmod(G.time, 24.0))]) if num >= 0 else G.L("KEIN SIGNAL", "NO SIGNAL")

func close_monitor() -> void:
	if _ui:
		_ui.visible = false
