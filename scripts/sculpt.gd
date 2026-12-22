extends RefCounted
## Formen aus weich verschmolzenen Körpern (Distanzfeld → Surface Nets) mit Knochengewichten, Eckfarben und Fellkarten.
## Damit sind Biest, Hände und Tiere je ein durchgehendes Mesh statt vieler Einzelteile mit Lücken an den Gelenken.
## Gerechnet wird nur in tools/bake_models.gd (Ergebnis: assets/models/*.res), im Spiel wird bloß geladen (rig.gd).
##
## Alle Maße in den Koordinaten des jeweiligen Knochens (bones = Ruhelage beim Backen).

const FAR := 1000.0

var vox := 0.02
var bones: Array[Transform3D] = []
var prims: Array = []
var sigma_w := 0.03 # Weichheit der Knochengewichte (m)
var sigma_c := 0.012 # Weichheit der Farbübergänge
var bump := 0.0 # Unebenheit der Oberfläche (m)
var bump_f := 14.0
var ao := 0.55 # Stärke der gebackenen Abschattung in Falten
var tint := Callable() # (Punkt, Normale, Farbe, Zufall) -> Farbe: Gegenschattierung, Flecken

var _o := Vector3.ZERO
var _nx := 0
var _ny := 0
var _nz := 0
var _d := PackedFloat32Array()

# ---------------- Bausteine ----------------
## Kapsel mit zwei Radien; o: k (Verschmelzung), sq (Querschnitt x/z gestaucht, Vector2), op "add"|"sub"|"paint", w (Gewicht der Farbe)
func cap(bone: int, a: Vector3, b: Vector3, ra: float, rb: float, col: Color, o := {}) -> void:
	prims.append(_mk(0, bone, a, b, Vector3(ra, rb, 0), Basis.IDENTITY, col, o))

## Ellipsoid; o zusätzlich: rot (Euler)
func ell(bone: int, c: Vector3, r: Vector3, col: Color, o := {}) -> void:
	prims.append(_mk(1, bone, c, c, r, Basis.from_euler(o.get("rot", Vector3.ZERO)), col, o))

func _mk(t: int, bone: int, a: Vector3, b: Vector3, r: Vector3, bs: Basis, col: Color, o: Dictionary) -> Dictionary:
	var x := bones[bone]
	var p := {"t": t, "bone": bone, "a": x * a, "b": x * b, "r": r, "k": float(o.get("k", 0.04)), "op": str(o.get("op", "add")), "col": col, "cw": float(o.get("w", 1.0)), "free": bool(o.get("free", false))}
	p["inv"] = (x.basis.orthonormalized() * bs).inverse()
	if o.has("sq"): # flacher Querschnitt: Stauchung quer zur Achse, in Knochenrichtungen
		p["sq"] = o["sq"]
	return p

func _dist(p: Dictionary, q: Vector3) -> float:
	if int(p["t"]) == 0:
		var a: Vector3 = p["a"]
		var b: Vector3 = p["b"]
		var r: Vector3 = p["r"]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((q - a).dot(ab) / l2, 0.0, 1.0) if l2 > 0.0 else 0.0
		var v := q - (a + ab * t)
		if p.has("sq"):
			var s: Vector2 = p["sq"]
			v = (p["inv"] as Basis) * v
			v = Vector3(v.x / s.x, v.y, v.z / s.y)
			return (v.length() - lerpf(r.x, r.y, t)) * minf(s.x, s.y)
		return v.length() - lerpf(r.x, r.y, t)
	var v2: Vector3 = (p["inv"] as Basis) * (q - (p["a"] as Vector3))
	var rr: Vector3 = p["r"]
	var k0 := (v2 / rr).length()
	var k1 := (v2 / (rr * rr)).length()
	return k0 * (k0 - 1.0) / k1 if k1 > 0.0001 else -minf(rr.x, minf(rr.y, rr.z))

func _reach(p: Dictionary) -> float:
	var r: Vector3 = p["r"]
	var m := maxf(r.x, maxf(r.y, r.z))
	if p.has("sq"):
		m *= maxf(1.0, maxf((p["sq"] as Vector2).x, (p["sq"] as Vector2).y))
	return m

# ---------------- Feld ----------------
func _fill() -> void:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in prims:
		if p["op"] != "add":
			continue
		var m := _reach(p) + vox * 5.0
		lo = lo.min((p["a"] as Vector3).min(p["b"]) - Vector3.ONE * m)
		hi = hi.max((p["a"] as Vector3).max(p["b"]) + Vector3.ONE * m)
	_o = lo
	_nx = int(ceil((hi.x - lo.x) / vox)) + 1
	_ny = int(ceil((hi.y - lo.y) / vox)) + 1
	_nz = int(ceil((hi.z - lo.z) / vox)) + 1
	_d.resize(_nx * _ny * _nz)
	_d.fill(FAR)
	for p in prims:
		if p["op"] == "paint":
			continue
		var k: float = p["k"]
		var m := _reach(p) + maxf(k, vox * 3.5) + vox
		var a := (((p["a"] as Vector3).min(p["b"]) - Vector3.ONE * m - _o) / vox).floor()
		var b := (((p["a"] as Vector3).max(p["b"]) + Vector3.ONE * m - _o) / vox).ceil()
		var sub: bool = p["op"] == "sub"
		for z in range(maxi(0, int(a.z)), mini(_nz, int(b.z) + 1)):
			for y in range(maxi(0, int(a.y)), mini(_ny, int(b.y) + 1)):
				var row := _nx * (y + _ny * z)
				for x in range(maxi(0, int(a.x)), mini(_nx, int(b.x) + 1)):
					var i := row + x
					var old := _d[i]
					var d := _dist(p, _o + Vector3(x, y, z) * vox)
					if sub:
						if old >= FAR:
							continue
						d = -d
						var h1 := maxf(k - absf(old - d), 0.0) / k
						_d[i] = maxf(old, d) + h1 * h1 * k * 0.25
					elif d < m:
						var h2 := maxf(k - absf(old - d), 0.0) / k
						_d[i] = minf(old, d) - h2 * h2 * k * 0.25
	if bump > 0.0:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = bump_f * 0.1
		fn.fractal_octaves = 3
		for z in _nz:
			for y in _ny:
				var row := _nx * (y + _ny * z)
				for x in _nx:
					var v := _d[row + x]
					if absf(v) < vox * 3.0:
						_d[row + x] = v + fn.get_noise_3d(x * vox * 10.0, y * vox * 10.0, z * vox * 10.0) * bump

func _at(p: Vector3) -> float:
	var g := (p - _o) / vox
	var x := clampi(int(g.x), 0, _nx - 2)
	var y := clampi(int(g.y), 0, _ny - 2)
	var z := clampi(int(g.z), 0, _nz - 2)
	var f := g - Vector3(x, y, z)
	var i := x + _nx * (y + _ny * z)
	var sy := _nx
	var sz := _nx * _ny
	var c00 := lerpf(_d[i], _d[i + 1], f.x)
	var c10 := lerpf(_d[i + sy], _d[i + sy + 1], f.x)
	var c01 := lerpf(_d[i + sz], _d[i + sz + 1], f.x)
	var c11 := lerpf(_d[i + sy + sz], _d[i + sy + sz + 1], f.x)
	return lerpf(lerpf(c00, c10, f.y), lerpf(c01, c11, f.y), f.z)

# ---------------- Mesh ----------------
var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var bidx := PackedInt32Array()
var bwgt := PackedFloat32Array()
var idx := PackedInt32Array()

func build() -> void:
	_fill()
	var sy := _nx
	var sz := _nx * _ny
	var id := PackedInt32Array()
	id.resize(_d.size())
	id.fill(-1)
	var co := [0, 1, sy, sy + 1, sz, sz + 1, sz + sy, sz + sy + 1]
	var cp := [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)]
	var ed := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]
	for z in _nz - 1:
		for y in _ny - 1:
			var row := _nx * (y + _ny * z)
			for x in _nx - 1:
				var i := row + x
				if _d[i] > vox * 2.0: # weit draußen: kein Vorzeichenwechsel in dieser Zelle möglich
					continue
				var m := 0
				for c in 8:
					if _d[i + co[c]] < 0.0:
						m |= 1 << c
				if m == 0 or m == 255:
					continue
				var s := Vector3.ZERO
				var n := 0
				for e: Array in ed:
					var ia: int = e[0]
					var ib: int = e[1]
					if ((m >> ia) & 1) != ((m >> ib) & 1):
						var da := _d[i + co[ia]]
						var db := _d[i + co[ib]]
						s += (cp[ia] as Vector3).lerp(cp[ib], da / (da - db))
						n += 1
				id[i] = verts.size()
				verts.append(_o + (Vector3(x, y, z) + s / n) * vox)
	# Vierecke über jede Gitterkante mit Vorzeichenwechsel
	for z in range(1, _nz - 1):
		for y in range(1, _ny - 1):
			var row := _nx * (y + _ny * z)
			for x in range(1, _nx - 1):
				var i := row + x
				if id[i] < 0:
					continue
				var a := _d[i] < 0.0
				if a != (_d[i + 1] < 0.0):
					_quad(id[i], id[i - sy], id[i - sy - sz], id[i - sz], a)
				if a != (_d[i + sy] < 0.0):
					_quad(id[i], id[i - sz], id[i - sz - 1], id[i - 1], a)
				if a != (_d[i + sz] < 0.0):
					_quad(id[i], id[i - 1], id[i - 1 - sy], id[i - sy], a)
	for v in verts:
		norms.append(_grad(v))
	_paint()

func _quad(a: int, b: int, c: int, d: int, flip: bool) -> void:
	if a < 0 or b < 0 or c < 0 or d < 0:
		return
	if flip:
		idx.append_array(PackedInt32Array([a, c, b, a, d, c]))
	else:
		idx.append_array(PackedInt32Array([a, b, c, a, c, d]))

func _grad(v: Vector3) -> Vector3:
	var h := vox * 0.8
	return Vector3(_at(v + Vector3(h, 0, 0)) - _at(v - Vector3(h, 0, 0)), _at(v + Vector3(0, h, 0)) - _at(v - Vector3(0, h, 0)), _at(v + Vector3(0, 0, h)) - _at(v - Vector3(0, 0, h))).normalized()

func _paint() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var np := prims.size()
	var ds := PackedFloat32Array()
	ds.resize(np)
	for vi in verts.size():
		var v := verts[vi]
		var dm := FAR
		for i in np:
			var d := _dist(prims[i], v)
			if prims[i]["op"] == "sub":
				d = absf(d)
			ds[i] = d
			if prims[i]["op"] == "add":
				dm = minf(dm, d)
		var bw := {}
		var c := Color(0, 0, 0, 0)
		var cs := 0.0
		for i in np:
			var p: Dictionary = prims[i]
			if p["op"] == "add" and not p["free"]:
				var w := exp(-(ds[i] - dm) / sigma_w)
				if w > 0.004:
					bw[p["bone"]] = maxf(float(bw.get(p["bone"], 0.0)), w)
			var cw := exp(-maxf(0.0, ds[i] - dm) / sigma_c) * float(p["cw"])
			if p["op"] == "paint":
				cw = float(p["cw"]) * 6.0 if ds[i] < 0.0 else 0.0
			elif p["op"] == "sub":
				cw = float(p["cw"]) * 8.0 * exp(-ds[i] / (sigma_c * 0.5)) if p["cw"] > 0.0 else 0.0
			c += (p["col"] as Color) * cw
			cs += cw
		c /= maxf(cs, 0.0001)
		if tint.is_valid():
			c = tint.call(v, norms[vi], c, rng)
		# Falten dunkler: Abstand ein Stück vor der Oberfläche
		var occ := 0.0
		for k: float in [2.0, 4.5]:
			occ += clampf(1.0 - _at(v + norms[vi] * vox * k) / (vox * k), 0.0, 1.0)
		var sh := (1.0 - ao * occ * 0.7) * rng.randf_range(0.93, 1.05)
		cols.append(Color(c.r * sh, c.g * sh, c.b * sh, 1.0))
		var ks := bw.keys()
		ks.sort_custom(func(a, b): return bw[a] > bw[b])
		var tot := 0.0
		for j in mini(4, ks.size()):
			tot += bw[ks[j]]
		for j in 4:
			bidx.append(int(ks[j]) if j < ks.size() else 0)
			bwgt.append(float(bw[ks[j]]) / tot if j < ks.size() else 0.0)

func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_BONES] = bidx
	a[Mesh.ARRAY_WEIGHTS] = bwgt
	a[Mesh.ARRAY_INDEX] = idx
	return a

# ---------------- Fell ----------------
## Fellkarten aus der Oberfläche wachsen lassen. style(p, n, bone) → {ln, w, lift, col} oder {} (nackt); down = Strichrichtung.
## Jede Karte ist ein gebogener Streifen mit den Gewichten ihrer Wurzel.
func fur(count: int, style: Callable, seed_v := 3, down := Vector3.DOWN) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var U := PackedVector2Array()
	var C := PackedColorArray()
	var B := PackedInt32Array()
	var W := PackedFloat32Array()
	var I := PackedInt32Array()
	var made := 0
	var guard := 0
	while made < count and guard < count * 12:
		guard += 1
		var vi := rng.randi() % verts.size()
		var n := norms[vi]
		var main := bidx[vi * 4]
		var st: Dictionary = style.call(verts[vi], n, main, rng)
		if st.is_empty():
			continue
		made += 1
		var ln: float = float(st["ln"]) * rng.randf_range(0.75, 1.2)
		var w: float = float(st["w"]) * rng.randf_range(0.8, 1.2)
		var lift: float = st.get("lift", 0.3)
		var flow: Vector3 = (down + (st.get("flow", Vector3.ZERO) as Vector3) + Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.25, 0.25))).normalized()
		var along := (flow - n * flow.dot(n))
		along = along.normalized() if along.length() > 0.05 else flow
		var side := along.cross(n).normalized() * w * 0.5
		var root: float = st.get("root", 0.55) # Helligkeit am Ansatz
		var c: Color = (st["col"] as Color) * rng.randf_range(0.75, 1.2)
		var u0 := rng.randf_range(0.0, 0.66)
		var p := verts[vi] - n * 0.012
		var base := V.size()
		for s in 4:
			var t := s / 3.0
			var q := p + along * ln * t + n * ln * lift * sin(t * PI * 0.6) + down * ln * 0.25 * t * t
			for e: float in [-1.0, 1.0]:
				V.append(q + side * e * lerpf(1.0, 0.8, t))
				N.append((n + side.normalized() * e * 0.35).normalized())
				U.append(Vector2(u0 + (0.34 if e > 0.0 else 0.0), t))
				var k := lerpf(root, 1.1, t)
				C.append(Color(c.r * k, c.g * k, c.b * k, 1.0))
				for j in 4:
					B.append(bidx[vi * 4 + j])
					W.append(bwgt[vi * 4 + j])
		for s in 3:
			var b := base + s * 2
			I.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = V
	a[Mesh.ARRAY_NORMAL] = N
	a[Mesh.ARRAY_TEX_UV] = U
	a[Mesh.ARRAY_COLOR] = C
	a[Mesh.ARRAY_BONES] = B
	a[Mesh.ARRAY_WEIGHTS] = W
	a[Mesh.ARRAY_INDEX] = I
	return a
