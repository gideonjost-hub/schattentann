extends Node3D
const Fauna := preload("res://scripts/fauna.gd")
## Wildtiere (Port von wildlife.js): Rehe (Ricke mit Kitz, Bock), Wildschweine (Rotte, Keiler), Wolfsrudel nachts.
## Einfache prozedurale Körper mit Beinschwung; erlegte Tiere geben Fleisch bzw. Fell.

const HP := {"deer": 30.0, "wolf": 40.0, "boar": 50.0}

class Animal extends Node3D:
	var kind := "deer"
	var variant := 0
	var scl := 1.0
	var young := false
	var hp := 30.0
	var alive := true
	var state := "idle"
	var t := 3.0
	var target := Vector2.INF
	var water := Vector2.INF
	var heading := 0.0
	var speed := 0.0
	var mother: Animal = null
	var from := Vector3.ZERO
	var graze := false
	var lie := false
	var bite_cool := 0.0
	var hit := false
	var orbit := 0.0
	var dir := 1.0
	var fed := false
	var butchered := false
	var corpse_t := 0.0
	var back_off := 0.0
	var treed_t := 0.0
	var phase := 0.0
	var legs: Array = []
	var knees: Array = []
	var head: Node3D
	var body: Node3D
	# Animation (Überblendungen 0..1, Kopf, Tod)
	var lie_k := 0.0
	var sit_k := 0.0
	var look_t := 3.0
	var alert := 0.0
	var look_y := 0.0
	var head0 := Vector3.ZERO
	var death_t := -1.0
	var dead_side := 1.0
	var anim_t := 0.0
	func take_damage(dmg: float, _part: String, _at: Vector3) -> void:
		G.wildlife.hurt(self, dmg)

var animals: Array = []
var posed: Array = [] # Testbilder: --animal --pose=rest|eat|drink|walk|run|sit|dead
var pack_timer := 90.0
var shore: Array = [] # [Vector2 Ufer, Vector2 Wasser]
var _mats := {}

func _ready() -> void:
	G.wildlife = self
	_sounds()
	_shore()
	for i in 9:
		spawn_deer_group(true)
	for i in 3:
		spawn_boar_group(true)

# ---------------- Töne ----------------
func _sounds() -> void:
	var R: int = Sfx.RATE
	var mk := func(sec: float, f0: float, f1: float, rough: float, vol: float) -> PackedFloat32Array:
		var a: PackedFloat32Array = Sfx._buf(sec)
		var ph := 0.0
		for i in a.size():
			var tt := float(i) / R
			var k := tt / sec
			ph += lerpf(f0, f1, k) / R
			var v := sin(ph * TAU) + (fmod(ph, 1.0) - 0.5) * rough + randf_range(-rough, rough) * 0.3
			a[i] = v * vol * smoothstep(0.0, 0.02, tt) * (1.0 - smoothstep(sec * 0.6, sec, tt))
		return a
	if not Sfx.rec.has("deer_bark"):
		Sfx.streams["deer_bark"] = Sfx._wav(mk.call(0.35, 520.0, 300.0, 1.2, 0.5))
	if not Sfx.rec.has("grunt"):
		Sfx.streams["grunt"] = Sfx._wav(mk.call(0.3, 110.0, 80.0, 1.6, 0.45))
	if not Sfx.rec.has("squeal"):
		Sfx.streams["squeal"] = Sfx._wav(mk.call(0.6, 1300.0, 900.0, 0.8, 0.35))
	if not Sfx.rec.has("whine"):
		Sfx.streams["whine"] = Sfx._wav(mk.call(0.8, 900.0, 600.0, 0.15, 0.3))

## Hufgetrappel beim Losrennen (Aufnahme eines Pferds, höher und leiser = Reh)
func _hooves(a: Animal) -> void:
	if Sfx.rec.has("hooves"):
		Sfx.play3d("hooves", a.position, -8.0 if a.young else -5.0, randf_range(1.2, 1.35) * (1.15 if a.young else 1.0), 90.0, 6.0)

func _snd(n: String, pos: Vector3, db := -4.0, max_d := 150.0) -> void:
	Sfx.play3d(n, pos + Vector3.UP, db, randf_range(0.9, 1.1), max_d, 8.0)

func _shore() -> void:
	var L := Vector2(G.LAKE.x, G.LAKE.y)
	for i in 48:
		var a := TAU * i / 48.0
		var d := Vector2(cos(a), sin(a))
		var prev := Vector2.INF
		for k in 40:
			var p := L + d * (G.LAKE.z * (0.4 + k * 0.04))
			if not Terrain.in_lake(p.x, p.y, 0.0):
				if prev != Vector2.INF:
					shore.append([p + d * 0.8, prev])
				break
			prev = p

# ---------------- Körper ----------------
func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.95
		_mats[c] = m
	return _mats[c]

func _part(parent: Node3D, mesh: Mesh, c: Color, pos: Vector3, rot := Vector3.ZERO, s := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = pos
	mi.rotation = rot
	mi.scale = s
	mi.visibility_range_end = 170.0
	parent.add_child(mi)
	return mi

static func _caps(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return c

static func _cyl(r1: float, r2: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r2
	c.height = h
	c.radial_segments = 6
	c.rings = 1
	return c

## Maße je Art: Rumpfhöhe, Rumpflänge, Rumpfradius, Beinlänge
func _build(a: Animal) -> void:
	var col: Color
	var belly: Color
	var hip: float
	var blen: float
	var br: float
	match a.kind:
		"deer":
			col = Color(0.47, 0.32, 0.2) if a.variant != 2 else Color(0.5, 0.36, 0.22)
			belly = Color(0.75, 0.66, 0.52)
			hip = 0.78; blen = 1.15; br = 0.22
		"boar":
			col = Color(0.2, 0.17, 0.14) if a.variant != 2 else Color(0.38, 0.29, 0.2)
			belly = col.darkened(0.2)
			hip = 0.42; blen = 1.05; br = 0.27
		_:
			col = Color(0.42, 0.4, 0.37) if a.variant == 0 else Color(0.3, 0.28, 0.26)
			belly = Color(0.62, 0.6, 0.56)
			hip = 0.55; blen = 1.0; br = 0.17
	a.body = Node3D.new()
	a.add_child(a.body)
	var bh := hip + br * 0.6
	_part(a.body, _caps(br, blen + br * 2.0), col, Vector3(0, bh, 0), Vector3(PI / 2, 0, 0), Vector3(1, 1, 1.15 if a.kind == "boar" else 1.0))
	_part(a.body, _caps(br * 0.8, blen * 0.8), belly, Vector3(0, bh - br * 0.35, 0), Vector3(PI / 2, 0, 0))
	# Beine: Pivot an der Hüfte, Bein hängt nach unten
	for p in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		var piv := Node3D.new()
		a.body.add_child(piv)
		piv.position = Vector3(p[0] * br * 0.55, hip + 0.05, p[1] * blen * 0.42)
		_part(piv, _cyl(0.035 if a.kind == "deer" else 0.05, 0.05 if a.kind == "deer" else 0.07, hip), col.darkened(0.1), Vector3(0, -hip * 0.5, 0))
		_part(piv, _cyl(0.03, 0.035, 0.06), Color(0.1, 0.09, 0.08), Vector3(0, -hip + 0.03, 0))
		a.legs.append(piv)
	# Hals + Kopf (vorne = -Z)
	a.head = Node3D.new()
	a.body.add_child(a.head)
	match a.kind:
		"deer":
			a.head.position = Vector3(0, bh + 0.1, -blen * 0.55)
			_part(a.head, _cyl(0.07, 0.1, 0.55), col, Vector3(0, 0.22, -0.08), Vector3(-0.35, 0, 0))
			_part(a.head, _caps(0.08, 0.32), col, Vector3(0, 0.5, -0.2), Vector3(PI / 2 - 0.4, 0, 0))
			_part(a.head, _caps(0.03, 0.1), Color(0.08, 0.07, 0.06), Vector3(0, 0.44, -0.36))
			for s in [-1, 1]:
				_part(a.head, _caps(0.03, 0.14), col, Vector3(s * 0.08, 0.62, -0.12), Vector3(0, 0, s * 0.9))
			if a.variant == 1:
				for s in [-1, 1]:
					_part(a.head, _cyl(0.012, 0.02, 0.32), Color(0.6, 0.52, 0.4), Vector3(s * 0.07, 0.76, -0.12), Vector3(0.2, 0, s * 0.3))
					_part(a.head, _cyl(0.01, 0.015, 0.14), Color(0.6, 0.52, 0.4), Vector3(s * 0.1, 0.8, -0.2), Vector3(0.9, 0, s * 0.2))
			_part(a.body, _caps(0.06, 0.14), Color(0.9, 0.88, 0.84), Vector3(0, bh + 0.05, blen * 0.62))
		"boar":
			a.head.position = Vector3(0, bh - 0.02, -blen * 0.6)
			_part(a.head, _cyl(0.07, 0.22, 0.45), col, Vector3(0, -0.04, -0.15), Vector3(-PI / 2 + 0.25, 0, 0))
			_part(a.head, _cyl(0.06, 0.06, 0.04), Color(0.3, 0.22, 0.2), Vector3(0, -0.1, -0.38), Vector3(PI / 2, 0, 0))
			for s in [-1, 1]:
				_part(a.head, _caps(0.03, 0.12), col, Vector3(s * 0.1, 0.16, 0.0), Vector3(0, 0, s * 0.5))
				if a.variant == 1:
					_part(a.head, _cyl(0.005, 0.015, 0.09), Color(0.9, 0.88, 0.8), Vector3(s * 0.07, -0.06, -0.33), Vector3(0, 0, -s * 0.6))
			_part(a.body, _cyl(0.04, 0.12, 0.6), col.darkened(0.3), Vector3(0, bh + br * 0.85, -0.1), Vector3(PI / 2, 0, 0)) # Borstenkamm
		_:
			a.head.position = Vector3(0, bh + 0.05, -blen * 0.55)
			_part(a.head, _cyl(0.08, 0.11, 0.3), col, Vector3(0, 0.1, -0.05), Vector3(-0.7, 0, 0))
			_part(a.head, _caps(0.09, 0.24), col, Vector3(0, 0.22, -0.18), Vector3(PI / 2, 0, 0))
			_part(a.head, _cyl(0.025, 0.06, 0.2), col.darkened(0.15), Vector3(0, 0.19, -0.36), Vector3(-PI / 2, 0, 0))
			for s in [-1, 1]:
				_part(a.head, _cyl(0.0, 0.04, 0.1), col, Vector3(s * 0.06, 0.34, -0.12))
			_part(a.body, _caps(0.06, 0.5), col, Vector3(0, bh - 0.05, blen * 0.72), Vector3(PI / 2 + 0.6, 0, 0))

func make(kind: String, x: float, z: float, variant := 0, s := 1.0) -> Animal:
	var a := Animal.new()
	a.kind = kind
	a.variant = variant
	a.scl = s
	a.young = s < 0.7
	a.hp = HP[kind] * (0.4 if a.young else 1.0)
	a.heading = randf() * TAU
	a.t = randf_range(2, 8)
	a.back_off = randf_range(-1.2, 1.2)
	Fauna.build(a)
	a.head0 = a.head.position
	a.anim_t = randf() * 100.0
	add_child(a)
	a.scale = Vector3.ONE * s
	a.position = Vector3(x, Terrain.height_at(x, z), z)
	animals.append(a)
	return a

# ---------------- Spawns ----------------
func random_spot(cx: float, cz: float, rmin: float, rmax: float, forest := -1.0) -> Vector2:
	for i in 40:
		var ang := randf() * TAU
		var r := randf_range(rmin, rmax)
		var x := cx + sin(ang) * r
		var z := cz + cos(ang) * r
		if absf(x) > G.HALF - 20.0 or absf(z) > G.HALF - 20.0:
			continue
		if Terrain.in_lake(x, z, 1.0) or Terrain.height_at(x, z) > 55.0:
			continue
		if Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < 45.0:
			continue
		if forest >= 0.0 and Terrain.forest_density(x, z) < forest:
			continue
		return Vector2(x, z)
	return Vector2.INF

func _pp() -> Vector3:
	return G.player.global_position if G.player else Vector3(G.CAMP.x, 0, G.CAMP.y)

func spawn_deer_group(initial := false) -> void:
	var pp := _pp()
	var s := random_spot(0, 0, 0, 360) if initial else random_spot(pp.x, pp.z, 150, 260)
	if s == Vector2.INF:
		return
	var r := randf()
	if r < 0.25:
		make("deer", s.x, s.y, 1)
		return
	var doe := make("deer", s.x, s.y, 0)
	if r < 0.75:
		for i in (1 if randf() < 0.5 else 2):
			var k := make("deer", s.x + randf_range(-2, 2), s.y + randf_range(-2, 2), 2, randf_range(0.58, 0.66))
			k.mother = doe
			k.state = "follow"

func spawn_boar_group(initial := false) -> void:
	var pp := _pp()
	var s := random_spot(0, 0, 60, 360, 0.45) if initial else random_spot(pp.x, pp.z, 140, 240, 0.45)
	if s == Vector2.INF:
		return
	if randf() < 0.35:
		make("boar", s.x, s.y, 1)
		return
	var sow := make("boar", s.x, s.y, 0)
	for i in 2 + randi() % 3:
		var k := make("boar", s.x + randf_range(-2, 2), s.y + randf_range(-2, 2), 2, randf_range(0.42, 0.5))
		k.mother = sow
		k.state = "follow"

func spawn_pack() -> void:
	var pp := _pp()
	var s := random_spot(pp.x, pp.z, 70, 100)
	if s == Vector2.INF:
		return
	for i in 2 + randi() % 2:
		var w := make("wolf", s.x + randf_range(-4, 4), s.y + randf_range(-4, 4), randi() % 2)
		w.state = "howl"
		w.t = randf_range(3.5, 5.0)
		w.orbit = randf() * TAU
		w.dir = 1.0 if randf() < 0.5 else -1.0
	var hp := Vector3(s.x, Terrain.height_at(s.x, s.y) + 1.0, s.y)
	Sfx.wolf_howl(hp)
	G.note(G.L("Wolfsgeheul. Ganz in der Nähe.", "Wolves howling. Very close."), 4)

# ---------------- Bewegung ----------------
func move(a: Animal, tx: float, tz: float, spd: float, dt: float) -> float:
	var dx := tx - a.position.x
	var dz := tz - a.position.z
	var d := Vector2(dx, dz).length()
	if d < 0.2:
		a.speed = 0.0
		return d
	var want := atan2(-dx, -dz)
	a.heading += clampf(G.angle_diff(a.heading, want), -5.0 * dt, 5.0 * dt)
	var o := a.position
	var st := minf(spd * dt, d)
	var p := Vector2(o.x - sin(a.heading) * st, o.z - cos(a.heading) * st)
	if G.world.forest:
		for c in G.world.forest.query(p.x, p.y, 0.5):
			var v := p - Vector2(c.x, c.y)
			var rr: float = c.z + 0.4 * a.scl
			if v.length() < rr and v.length() > 0.001:
				p = Vector2(c.x, c.y) + v.normalized() * rr
	if Terrain.in_lake(p.x, p.y, -0.3):
		p = Vector2(o.x, o.z)
		a.heading += 2.0
	if a.kind != "deer" and G.camp and G.camp.fuel > 0.0:
		var cv := p - G.CAMP
		if cv.length() < G.CAMP_SAFE_R:
			p = G.CAMP + cv.normalized() * G.CAMP_SAFE_R
	var lim := G.HALF - 8.0
	p = p.clamp(Vector2(-lim, -lim), Vector2(lim, lim))
	a.position = Vector3(p.x, Terrain.height_at(p.x, p.y), p.y)
	a.speed = Vector2(p.x - o.x, p.y - o.z).length() / maxf(dt, 0.001)
	return d

func flee_from(a: Animal, from: Vector3, spd: float, dt: float) -> void:
	var v := Vector2(a.position.x - from.x, a.position.z - from.z)
	v = v.normalized() if v.length() > 0.01 else Vector2(1, 0)
	move(a, a.position.x + v.x * 20.0, a.position.z + v.y * 20.0, spd, dt)

func follow(a: Animal, dt: float) -> void:
	var m := a.mother
	if m == null or not m.alive or not animals.has(m):
		a.mother = null
		a.state = "idle"
		a.t = randf_range(2, 5)
		return
	if m.state == "flee":
		a.state = "flee"
		a.t = m.t
		a.from = m.from
		return
	a.lie = m.state == "rest"
	var tx := m.position.x + sin(m.heading) * 1.6 + cos(m.heading) * a.back_off
	var tz := m.position.z + cos(m.heading) * 1.6 - sin(m.heading) * a.back_off
	var d := Vector2(tx - a.position.x, tz - a.position.z).length()
	if d > 0.6:
		move(a, tx, tz, minf(6.0, maxf(1.2, m.speed * 1.1 + d * 0.4)), dt)
	else:
		a.speed = 0.0
	a.graze = m.graze and m.state == "idle"

# ---------------- Hauptschleife ----------------
func _process(dt: float) -> void:
	if not G.running or G.paused or G.over or G.player == null:
		return
	for a in posed:
		_pose(a, dt)
	var pp: Vector3 = G.player.global_position
	var night := G.night_factor()
	for a in animals.duplicate():
		if not a.alive:
			a.corpse_t += dt
			if a.death_t >= 0.0 and a.death_t < 3.5:
				_death_anim(a, dt)
			if a.corpse_t > 150.0:
				remove(a)
			continue
		a.t -= dt
		a.bite_cool -= dt
		var pd := Vector2(a.position.x - pp.x, a.position.z - pp.z).length()
		a.lie = false
		match a.kind:
			"deer": _deer(a, dt, pd)
			"boar": _boar(a, dt, pd)
			_: _wolf(a, dt, pd, night)
		if animals.has(a):
			_animate(a, dt, pd)
	var deer := animals.filter(func(x): return x.kind == "deer" and x.alive and not x.young).size()
	if deer < 9 and randf() < dt * 0.02:
		spawn_deer_group()
	var boars := animals.filter(func(x): return x.kind == "boar" and x.alive and not x.young).size()
	if boars < 3 and randf() < dt * 0.008:
		spawn_boar_group()
	pack_timer -= dt
	if pack_timer <= 0.0:
		pack_timer = randf_range(140, 220)
		var wolves := animals.filter(func(x): return x.kind == "wolf" and x.alive).size()
		if night > 0.7 and wolves == 0 and not G.player.in_camp and G.nights >= 1 and randf() < 0.55 and not (G.flow and G.flow.scripted()):
			spawn_pack()

## Körpermaße für die Animation: Schrittlänge, Absenken beim Liegen, Kopfneigung beim Fressen/Trinken,
## Kopf-Verschiebung (Hals streckt sich nach unten), ab welcher Geschwindigkeit getrabt bzw. galoppiert wird
const RIG := {
	"deer": {"stride": 0.55, "drop": 0.56, "sit": 0.0, "graze": -1.7, "drink": -1.85, "hdy": -0.28, "hdz": -0.12, "trot": 2.0, "gallop": 5.5, "lie_y": 0.18},
	"boar": {"stride": 0.48, "drop": 0.24, "sit": 0.0, "graze": -0.6, "drink": -0.75, "hdy": -0.08, "hdz": -0.04, "trot": 1.5, "gallop": 5.0, "lie_y": 0.25},
	"wolf": {"stride": 0.6, "drop": 0.36, "sit": 0.18, "graze": -0.95, "drink": -1.1, "hdy": -0.12, "hdz": -0.06, "trot": 2.2, "gallop": 6.0, "lie_y": 0.15},
}

## Laufen (Schritt → Trab → Galopp), Ruhen (Beine eingeklappt), Sitzen (Wolf heult), Fressen (Kopf unten,
## kauen, ab und zu sichern), Trinken (Vorderbeine gespreizt, Kopf tief, schlabbern)
func _animate(a: Animal, dt: float, pd: float) -> void:
	a.rotation.y = a.heading
	if pd > 170.0:
		return
	var R: Dictionary = RIG[a.kind]
	a.anim_t += dt
	var drink := a.state == "drink"
	var still := a.speed < 0.3
	var eat := a.graze and still and not a.lie and not drink
	a.lie_k = move_toward(a.lie_k, 1.0 if a.lie else 0.0, dt * 1.1)
	a.sit_k = move_toward(a.sit_k, 1.0 if (a.kind == "wolf" and a.state == "howl") else 0.0, dt * 2.5)
	var drink_k: float = a.get_meta("drink_k", 0.0)
	drink_k = move_toward(drink_k, 1.0 if drink else 0.0, dt * 2.0)
	a.set_meta("drink_k", drink_k)
	# Gangart
	var trot: float = R["trot"]
	var gal: float = R["gallop"]
	var run := clampf((a.speed - trot) / (gal - trot), 0.0, 1.0)
	var stride: float = R["stride"] * a.scl * (1.0 + run * 0.9)
	a.phase += a.speed * dt / stride * PI
	var amp := clampf(a.speed * 0.22, 0.0, 0.5 + run * 0.3)
	var pose := maxf(a.lie_k, a.sit_k)
	var move_k := 1.0 - pose
	var lk := minf(1.0, dt * 12.0)
	for i in a.legs.size():
		var front := i < 2
		var off_walk := 0.0 if i == 0 or i == 3 else PI # diagonal (Schritt/Trab)
		var off_gal := (0.0 if front else PI * 0.85) + (0.3 if i % 2 == 1 else 0.0) # paarweise (Galopp)
		var off := lerpf(off_walk, off_gal, run)
		var sw := sin(a.phase + off) * amp
		var lift := maxf(0.0, cos(a.phase + off)) * amp * 1.4
		var up := sw * move_k
		var kn := (-lift if front else lift * 0.8) * move_k
		# Liegen: Vorderbeine unter die Brust, Hinterbeine unter den Bauch geklappt
		up += (-1.25 if front else 1.35) * a.lie_k
		kn += (2.45 if front else -2.5) * a.lie_k
		# Sitzen: Hinterbeine eingeklappt, Vorderbeine gestreckt
		up += (0.25 if front else 1.15) * a.sit_k
		kn += (0.0 if front else -2.2) * a.sit_k
		# Trinken: Vorderbeine nach vorn und auseinander
		if front:
			up += -0.3 * drink_k
		a.legs[i].rotation.x = lerpf(a.legs[i].rotation.x, up, lk)
		a.legs[i].rotation.z = lerpf(a.legs[i].rotation.z, ((0.16 if i == 0 else -0.16) if front else 0.0) * drink_k, lk)
		a.legs[i].visible = true
		if i < a.knees.size():
			a.knees[i].rotation.x = lerpf(a.knees[i].rotation.x, kn, lk)
	# Rumpf: Wippen, Galopp-Schaukeln, Absenken (Liegen/Sitzen), Atmen
	var drop: float = R["drop"]
	var by := absf(sin(a.phase)) * amp * 0.06 * move_k - drop * a.lie_k - float(R["sit"]) * a.sit_k - 0.06 * drink_k
	if a.lie_k > 0.5:
		by += sin(a.anim_t * 1.7) * 0.006
	a.body.position.y = lerpf(a.body.position.y, by, minf(1.0, dt * 8.0))
	var bx := sin(a.phase) * 0.07 * run * move_k + 0.4 * a.sit_k - 0.1 * drink_k - (0.06 if eat else 0.0)
	a.body.rotation.x = lerpf(a.body.rotation.x, bx, minf(1.0, dt * 6.0))
	# Kopf: fressen mit Kauen und Sichern, trinken mit Schlabbern, heulen, umsehen im Liegen
	if eat:
		a.look_t -= dt
		if a.look_t <= 0.0:
			if a.alert > 0.0:
				a.alert = 0.0
				a.look_t = randf_range(4.0, 9.0)
			else:
				a.alert = 1.0
				a.look_y = randf_range(-0.7, 0.7)
				a.look_t = randf_range(1.5, 3.0)
	else:
		a.alert = 0.0
	var down := 0.0
	if drink:
		down = 1.0
	elif eat and a.alert <= 0.0:
		down = 0.85
	var hx := 0.0
	var hy := 0.0
	if drink_k > 0.01:
		hx = lerpf(0.0, float(R["drink"]), drink_k) + sin(a.anim_t * 11.0) * 0.04 * drink_k
	elif down > 0.0:
		hx = float(R["graze"]) + sin(a.anim_t * 7.5) * 0.05
		if a.kind == "boar":
			hy = sin(a.anim_t * 5.0) * 0.18 # wühlen
	elif a.state == "howl":
		hx = 0.85 if a.kind == "wolf" else 0.0
	elif a.lie_k > 0.5 or (still and a.alert > 0.0):
		hx = 0.12
		hy = sin(a.anim_t * 0.35 + a.back_off) * 0.55 if a.alert <= 0.0 else a.look_y
	elif a.speed > 0.3:
		hx = sin(a.phase * 2.0) * 0.05 * amp - 0.1 * run
	var hk := minf(1.0, dt * 3.5)
	a.head.rotation.x = lerpf(a.head.rotation.x, hx, hk)
	a.head.rotation.y = lerpf(a.head.rotation.y, hy, hk)
	var stretch := clampf(maxf(down, drink_k), 0.0, 1.0)
	a.head.position = a.head.position.lerp(a.head0 + Vector3(0, float(R["hdy"]) * stretch, float(R["hdz"]) * stretch), hk)

## Sterben: Beine knicken ein, das Tier kippt zur Seite, die Beine zucken nach und werden steif
func _death_anim(a: Animal, dt: float) -> void:
	a.death_t += dt
	var t := a.death_t
	var R: Dictionary = RIG[a.kind]
	var buckle := smoothstep(0.0, 0.35, t)
	var fall := smoothstep(0.3, 1.0, t)
	fall = fall * fall
	a.rotation.z = a.dead_side * PI * 0.5 * fall
	a.body.position.y = lerpf(0.0, -float(R["drop"]) * 0.35, buckle) * (1.0 - fall)
	a.position.y = Terrain.height_at(a.position.x, a.position.z) + float(R["lie_y"]) * a.scl * fall
	var kick := clampf(1.0 - (t - 1.0) / 1.8, 0.0, 1.0) if t > 1.0 else 0.0
	for i in a.legs.size():
		var front := i < 2
		var base := (-0.25 if front else 0.3) * buckle * (1.0 - fall) + (0.15 if front else -0.1) * fall
		a.legs[i].rotation.x = base + sin(t * 15.0 + i * 1.7) * 0.35 * kick
		a.legs[i].rotation.z = 0.0
		a.legs[i].visible = true
		if i < a.knees.size():
			a.knees[i].rotation.x = ((1.2 if front else -1.2) * buckle * (1.0 - fall)) + sin(t * 13.0 + i) * 0.3 * kick
	a.head.rotation.x = lerpf(a.head.rotation.x, 0.25 * fall, minf(1.0, dt * 4.0))
	a.head.rotation.y = 0.0
	a.head.position = a.head.position.lerp(a.head0, minf(1.0, dt * 4.0))

func _deer(a: Animal, dt: float, pd: float) -> void:
	var p = G.player
	var hear := (45.0 if p.noise >= 1.0 else (9.0 if p.crouching else 22.0)) * (0.7 if a.state == "rest" else 1.0)
	var cr = G.creature
	var cd: float = Vector2(a.position.x - cr.global_position.x, a.position.z - cr.global_position.z).length() if cr.alive else 999.0
	if a.state == "follow":
		follow(a, dt)
		if a.state != "flee":
			return
	if pd < hear and a.state != "flee":
		a.state = "flee"
		a.t = randf_range(4, 7)
		a.from = p.global_position
		if not a.young:
			_snd("deer_bark", a.position)
		_hooves(a)
	if cd < 35.0 and a.state != "flee":
		a.state = "flee"
		_hooves(a)
		a.t = randf_range(5, 8)
		a.from = cr.global_position
	var hour := fmod(G.time, 24.0)
	match a.state:
		"flee":
			flee_from(a, a.from, 7.5 if a.young else 8.5, dt)
			if a.t <= 0.0:
				a.state = "follow" if a.mother else "idle"
				a.t = randf_range(3, 8)
		"idle":
			a.speed = 0.0
			if a.t <= 0.0:
				var r := randf()
				var midday := hour > 10.5 and hour < 16.0
				if r < (0.35 if midday else 0.12):
					a.state = "rest"
					a.t = randf_range(25, 70)
				elif r < (0.45 if midday else 0.28):
					_go_drink(a)
				else:
					a.state = "walk"
					a.target = random_spot(a.position.x, a.position.z, 8, 30)
					a.t = 20.0
		"rest":
			a.speed = 0.0
			a.lie = true
			if a.t <= 0.0:
				a.state = "idle"
				a.graze = true
				a.t = randf_range(4, 10)
		"walk":
			if a.target == Vector2.INF or move(a, a.target.x, a.target.y, 1.3, dt) < 1.0 or a.t <= 0.0:
				a.state = "idle"
				a.graze = randf() < 0.7
				a.t = randf_range(4, 12)
		"to_water":
			if move(a, a.target.x, a.target.y, 1.4, dt) < 0.8 or a.t <= 0.0:
				a.state = "drink"
				a.t = randf_range(8, 16)
				a.graze = true
		"drink":
			var want := atan2(-(a.water.x - a.position.x), -(a.water.y - a.position.z))
			a.heading += clampf(G.angle_diff(a.heading, want), -2.0 * dt, 2.0 * dt)
			a.speed = 0.0
			a.graze = true
			if a.t <= 0.0:
				a.state = "idle"
				a.t = randf_range(3, 8)
	if pd > 330.0 and not a.young:
		remove(a)

func _go_drink(a: Animal) -> void:
	var pts := shore.filter(func(s): return s[0].distance_to(Vector2(a.position.x, a.position.z)) < 160.0)
	if pts.is_empty():
		a.state = "idle"
		a.t = randf_range(3, 8)
		return
	var s: Array = pts.pick_random()
	a.target = s[0]
	a.water = s[1]
	a.state = "to_water"
	a.t = 90.0

func _boar(a: Animal, dt: float, pd: float) -> void:
	var p = G.player
	var cr = G.creature
	var cd: float = Vector2(a.position.x - cr.global_position.x, a.position.z - cr.global_position.z).length() if cr.alive else 999.0
	if a.state == "follow":
		follow(a, dt)
		if a.state != "flee":
			if randf() < dt * 0.15 and pd < 60.0:
				_snd("grunt", a.position, -10.0, 50.0)
			return
	var hear := 35.0 if p.noise >= 1.0 else (7.0 if p.crouching else 16.0)
	var has_young := animals.any(func(o): return o.mother == a and o.alive)
	if not a.young and pd < 7.0 and a.state != "charge" and a.state != "flee" and (a.variant == 1 or has_young) and a.bite_cool <= 0.0 and randf() < 0.6:
		a.state = "charge"
		a.t = 3.0
		a.hit = false
		_snd("squeal", a.position)
	if a.state != "charge" and a.state != "flee" and (pd < hear or cd < 40.0):
		a.state = "flee"
		a.t = randf_range(5, 8)
		a.from = cr.global_position if cd < 40.0 else p.global_position
		_snd("squeal", a.position, -8.0)
	match a.state:
		"charge":
			move(a, p.global_position.x, p.global_position.z, 8.5, dt)
			if not a.hit and pd < 1.4 and not p.elevated:
				a.hit = true
				p.damage(16.0 if a.variant == 1 else 11.0, a.position)
				Sfx.thump(a.position, 1.0)
			if a.hit or a.t <= 0.0:
				a.state = "flee"
				a.t = randf_range(4, 6)
				a.from = p.global_position
				a.bite_cool = 20.0
		"flee":
			flee_from(a, a.from, 6.0 if a.young else 7.2, dt)
			if a.t <= 0.0:
				a.state = "idle"
				a.t = randf_range(3, 8)
		"idle":
			a.graze = true
			if a.target == Vector2.INF or a.t <= 0.0:
				a.target = random_spot(a.position.x, a.position.z, 1, 4)
				a.t = randf_range(2, 6)
				var hr := fmod(G.time, 24.0)
				var r := randf()
				if r < (0.07 if hr > 11.0 and hr < 16.0 else 0.025):
					a.state = "rest" # Mittagsruhe im Kessel
					a.t = randf_range(30, 70)
					a.target = Vector2.INF
					return
				if r < 0.1:
					_go_drink(a)
					if a.state == "to_water":
						return
				if randf() < 0.08:
					a.state = "walk"
					a.target = random_spot(a.position.x, a.position.z, 15, 40, 0.3)
					a.t = 25.0
			if a.target != Vector2.INF and a.state == "idle":
				move(a, a.target.x, a.target.y, 0.35, dt)
			if randf() < dt * 0.2 and pd < 60.0:
				_snd("grunt", a.position, -8.0, 60.0)
		"walk":
			a.graze = false
			if a.target == Vector2.INF or move(a, a.target.x, a.target.y, 1.2, dt) < 1.0 or a.t <= 0.0:
				a.state = "idle"
				a.t = randf_range(5, 12)
				a.target = Vector2.INF
		"rest":
			a.speed = 0.0
			a.lie = true
			a.graze = false
			if a.t <= 0.0:
				a.state = "idle"
				a.t = randf_range(3, 8)
		"to_water", "drink":
			_water(a, dt, 1.0)
	if pd > 340.0 and not a.young:
		remove(a)

func _wolf(a: Animal, dt: float, pd: float, night: float) -> void:
	var p = G.player
	var pp: Vector3 = p.global_position
	a.treed_t = a.treed_t + dt if p.elevated and pd < 25.0 else 0.0
	var scared: bool = a.hp < 16.0 or night < 0.35 or G.items.near_flare(a.position, 11.0) or (p.in_camp and G.camp.fuel > 0.0) or a.treed_t > 25.0
	if scared and a.state != "flee":
		a.state = "flee"
		a.t = 10.0
		_snd("whine", a.position)
	match a.state:
		"flee":
			flee_from(a, pp, 8.0, dt)
			if pd > 130.0 or a.t <= 0.0:
				remove(a)
		"howl":
			a.speed = 0.0
			if a.t <= 0.0:
				a.state = "approach"
		"approach":
			if not a.fed and pd > 35.0 and G.clues:
				for c in G.clues.list:
					if c["type"] == "carcass" and Vector2(c["pos"].x - a.position.x, c["pos"].z - a.position.z).length() < 80.0:
						a.state = "to_feed"
						a.target = Vector2(c["pos"].x, c["pos"].z)
						a.t = 40.0
						return
			move(a, pp.x, pp.z, 6.5, dt)
			if pd < 14.0:
				a.state = "circle"
				a.t = randf_range(3, 7)
				Sfx.wolf_growl(a.position)
		"to_feed":
			if move(a, a.target.x + sin(a.orbit) * 1.2, a.target.y + cos(a.orbit) * 1.2, 5.0, dt) < 0.5 or a.t <= 0.0:
				a.state = "feed"
				a.t = randf_range(18, 30)
			if pd < 18.0:
				a.state = "circle"
				a.t = randf_range(2, 4)
				Sfx.wolf_growl(a.position)
		"feed":
			a.speed = 0.0
			a.graze = true
			if randf() < dt * 0.5:
				Sfx.eat_snd(a.position)
			if pd < 18.0:
				a.state = "circle"
				a.t = randf_range(2, 4)
				a.fed = true
				a.graze = false
				Sfx.wolf_growl(a.position)
			if a.t <= 0.0:
				a.fed = true
				a.graze = false
				if pd > 45.0:
					a.state = "rest" # satt: hinlegen, danach trinken
					a.t = randf_range(12, 25)
				else:
					a.state = "approach"
		"rest":
			a.speed = 0.0
			a.lie = true
			if pd < 30.0:
				a.state = "circle"
				a.t = randf_range(2, 4)
				Sfx.wolf_growl(a.position)
			elif a.t <= 0.0:
				_go_drink(a)
				if a.state != "to_water":
					a.state = "approach"
		"to_water", "drink":
			if pd < 25.0:
				a.state = "circle"
				a.t = randf_range(2, 4)
			else:
				_water(a, dt, 2.5)
				if a.state == "idle":
					a.state = "approach"
		"circle":
			a.orbit += a.dir * dt * 0.55
			move(a, pp.x + sin(a.orbit) * 11.0, pp.z + cos(a.orbit) * 11.0, 4.5, dt)
			if randf() < dt * 0.3:
				Sfx.wolf_growl(a.position)
			if a.t <= 0.0:
				a.state = "lunge"
				a.t = 4.0
		"lunge":
			move(a, pp.x, pp.z, 9.5, dt)
			if pd < 1.7 and a.bite_cool <= 0.0 and not p.elevated:
				a.bite_cool = 1.5
				p.damage(9.0, a.position)
				Sfx.bite(a.position)
				a.state = "circle"
				a.t = randf_range(2.5, 5.0)
			if a.t <= 0.0:
				a.state = "circle"
				a.t = randf_range(2, 4)

func remove(a: Animal) -> void:
	animals.erase(a)
	a.queue_free()

func hit_spheres() -> Array:
	var out := []
	for a in animals:
		if not a.alive:
			continue
		var h: float = {"deer": 0.8, "boar": 0.6, "wolf": 0.7}[a.kind] * a.scl
		out.append({"center": a.position + Vector3.UP * h, "r": (0.45 if a.kind == "deer" else 0.45) * a.scl, "part": "body", "dmg": 30.0, "who": a})
	return out

func hurt(a: Animal, dmg: float) -> void:
	if not a.alive:
		return
	a.hp -= dmg
	Sfx.play3d("bullet_hit", a.position + Vector3.UP * 0.8 * a.scl, 0.0, randf_range(0.9, 1.1), 80.0, 5.0)
	if a.kind == "wolf":
		_snd("whine", a.position)
	if a.kind == "boar":
		_snd("squeal", a.position)
	if a.hp <= 0.0:
		a.alive = false
		a.speed = 0.0
		a.lie = false
		a.death_t = 0.0 # Sterbeanimation: einknicken, umfallen, zucken (_death_anim)
		a.dead_side = 1.0 if randf() < 0.5 else -1.0
		var fall_at: Vector3 = a.position
		var fall_db := -2.0 if a.kind == "deer" else -4.0
		get_tree().create_timer(0.85).timeout.connect(func(): Sfx.play3d("bodyfall", fall_at, fall_db, randf_range(0.85, 1.0), 60.0, 5.0))
		if G.hunt and G.hunt.has_method("add_blood"):
			G.hunt.add_blood(a.position.x, a.position.z, -1, 1.5)
		if G.flow:
			G.flow.on_kill(a)
	elif a.kind == "wolf":
		a.state = "lunge"
		a.t = 3.0
	elif a.kind == "boar" and not a.young and randf() < 0.5:
		a.state = "charge"
		a.t = 3.0
		a.hit = false
	else:
		a.state = "flee"
		a.t = 8.0
		a.from = G.player.global_position
		if a.kind == "deer":
			_hooves(a)
		if G.hunt and G.hunt.has_method("add_blood"):
			G.hunt.add_blood(a.position.x, a.position.z, -1, 1.0)

func interactables() -> Array:
	var out := []
	var pp: Vector3 = G.player.global_position
	for a in animals:
		if a.alive or a.butchered:
			continue
		if Vector2(a.position.x - pp.x, a.position.z - pp.z).length() > 4.0:
			continue
		var pos: Vector3 = a.position + Vector3.UP * 0.3 * a.scl
		if a.kind == "wolf":
			out.append({"pos": pos, "label": G.L("Fell abziehen", "Skin the pelt"), "use": func():
				a.butchered = true
				G.items.pelts += 1
				G.note(G.L("Wolfsfell genommen. George zahlt dafür in Munition – melde es per Funk.", "Wolf pelt taken. George pays for it in ammo – report it by radio."), 6)})
		else:
			var n := 1 if a.young else (2 if a.kind == "boar" else (2 if a.variant == 1 else 1))
			out.append({"pos": pos, "label": G.L("Fleisch nehmen (+%d)" % n, "Take meat (+%d)" % n), "use": func():
				a.butchered = true
				G.items.counts["meat"] += n
				Sfx.place_snd()
				G.note(G.L("+%d Fleisch. Frisches Fleisch ist ein viel stärkerer Köder [5] als Dosenköder." % n, "+%d meat. Fresh meat is a much stronger bait [5] than canned bait." % n), 6)})
	return out

func scare(pos: Vector3, r: float) -> void:
	for a in animals:
		if a.alive and a.kind != "wolf" and Vector2(a.position.x - pos.x, a.position.z - pos.z).length() < r:
			a.state = "flee"
			a.t = randf_range(5, 9)
			a.from = pos

func nearest_deer(pos: Vector3, r: float) -> Animal:
	var best: Animal = null
	var bd := r
	for a in animals:
		if a.alive and a.kind == "deer":
			var d := Vector2(a.position.x - pos.x, a.position.z - pos.z).length()
			if d < bd:
				bd = d
				best = a
	return best

func kill_deer(a: Animal) -> void:
	a.alive = false
	Sfx.scream(a.position + Vector3.UP)
	G.clues.add_carcass(a.position.x, a.position.z, true)
	remove(a)

## Ziele für Wildkameras (Tiere lösen auch aus)
func cam_targets() -> Array:
	return animals.filter(func(a): return a.alive).map(func(a): return {"p": a.position, "h": 0.8 * a.scl, "who": a.kind})

## Zum Ufer laufen und trinken (Wildschwein, Wolf; das Reh hat dieselbe Logik in _deer)
func _water(a: Animal, dt: float, spd: float) -> void:
	if a.state == "to_water":
		if move(a, a.target.x, a.target.y, spd, dt) < 0.8 or a.t <= 0.0:
			a.state = "drink"
			a.t = randf_range(8, 14)
		return
	var want := atan2(-(a.water.x - a.position.x), -(a.water.y - a.position.z))
	a.heading += clampf(G.angle_diff(a.heading, want), -2.0 * dt, 2.0 * dt)
	a.speed = 0.0
	if a.t <= 0.0:
		a.state = "idle"
		a.t = randf_range(3, 8)

func _pose(a: Animal, dt: float) -> void:
	var p: String = a.get_meta("pose")
	a.lie = p == "rest"
	a.graze = p == "eat"
	a.speed = {"walk": 1.3, "run": 8.0}.get(p, 0.0)
	a.state = {"rest": "rest", "drink": "drink", "sit": "howl", "walk": "walk", "run": "flee"}.get(p, "idle")
	if p == "dead":
		if a.alive:
			a.alive = false
			a.death_t = 0.0
		if a.death_t < 3.5:
			_death_anim(a, dt)
		return
	_animate(a, dt, 5.0)
