class_name TreeGen
## Baum-Meshes per Code: Stamm und Äste als Röhren, Kronen aus gebogenen Karten mit fotografierten Zweigen (CC0-Scans).
## Fläche 0 = Holz (Foto-Rinde, Eckfarbe = Moos/Verlauf), Fläche 1 = Krone. lod 0 = nah, 1 = mittel und Schatten.
## Typen: Fichte, Kiefer, Laubbaum (zwei Formen), Birke. Nach Änderungen Fernbilder neu rendern (tools/paint.gd).

## Farben aus den Fotos (assets/textures/natur/nadel.webp, laub.webp); hier nur die Helligkeit je Sorte. Fernbilder
## (tools/paint.gd) enthalten die Fotofarben ohne diese Faktoren, forest.gd rechnet nah und fern dasselbe drauf.
const N := "res://assets/textures/natur/"

## Kacheln der Zweig-Atlanten (u0, v0, Breite, Höhe); der Zweig wächst vom unteren zum oberen Kachelrand.
static func _nt(c: int, r: int) -> Rect2:
	return Rect2(c / 4.0, r / 4.0, 0.25, 0.25)

static func _lt(c: int, r: int) -> Rect2:
	return Rect2(c / 4.0, r / 2.0, 0.25, 0.5)

## Sammelt Eckpunkte einer Fläche (indiziert)
class Geo:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

	func add_to(mesh: ArrayMesh, tangents: bool) -> void:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = i
		if tangents:
			var st := SurfaceTool.new()
			st.create_from_arrays(a)
			st.generate_tangents()
			st.commit(mesh)
		else:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)

	## Zweigkarte entlang eines gebogenen Astes: p0 Ansatz, az Richtung (um y), e0/e1 Steigung am Ansatz/an der Spitze,
	## roll Drehung um die Astachse, fold Dachform (Ränder hängen), center Kronenmitte (Lichtnormale zeigt nach außen),
	## s0/s1 Helligkeit am Ansatz/an der Spitze
	func branch(p0: Vector3, az: float, e0: float, e1: float, ln: float, w: float, tile: Rect2, center: Vector3, roll := 0.0, segs := 2, fold := 0.16, s0 := 0.45, s1 := 1.0, flip := false) -> void:
		var cols := 3 if fold > 0.0 else 2
		var base := p.size()
		var q := p0
		for j in segs + 1:
			var a := float(j) / segs
			var e := lerpf(e0, e1, a)
			var d := Vector3(cos(az) * cos(e), sin(e), sin(az) * cos(e))
			if j > 0:
				q += d * (ln / segs)
			var side := Vector3(-sin(az), 0, cos(az)).rotated(d, roll)
			var nn := side.cross(d).normalized()
			if nn.y < 0.0:
				nn = -nn
			for k in cols:
				var x := float(k) / (cols - 1) - 0.5
				var v := q + side * (x * w) - nn * (absf(x) * 2.0 * fold * w)
				p.append(v)
				n.append(((v - center).normalized() * 0.75 + nn * 0.45 + side * (x * 0.5) + Vector3.UP * 0.3).normalized())
				uv.append(Vector2(tile.position.x + tile.size.x * (0.004 + (0.5 - x if flip else 0.5 + x) * 0.992), tile.position.y + tile.size.y * (0.996 - a * 0.992)))
				var s := lerpf(s0, s1, pow(a, 0.8))
				c.append(Color(s, s, s))
		for j in segs:
			for k in cols - 1:
				var o := base + j * cols + k
				i.append_array([o, o + 1, o + cols, o + 1, o + cols + 1, o + cols])

	## Röhre entlang von Punkten; flare > 0: Wurzelanlauf an den unteren Ringen. col(y) färbt (Moos, rote Kiefernrinde)
	func limb(pts: PackedVector3Array, rad: PackedFloat32Array, sides: int, col: Callable, u_per := 1.0, flare := 0.0, ph := 0.0) -> void:
		var base := p.size()
		var v := 0.0
		for j in pts.size():
			var t := (pts[mini(j + 1, pts.size() - 1)] - pts[maxi(j - 1, 0)]).normalized()
			var a := Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.BACK
			a = (a - t * a.dot(t)).normalized()
			var b := t.cross(a)
			if j > 0:
				v += pts[j].distance_to(pts[j - 1])
			var cc: Color = col.call(pts[j].y)
			for k in sides + 1:
				var w := TAU * k / sides
				var nn := a * cos(w) + b * sin(w)
				var r := rad[j]
				if flare > 0.0:
					r += exp(-maxf(0.0, pts[j].y) * 3.2) * flare * (0.45 + 0.4 * maxf(0.0, sin(w * 4.0 + ph)))
				p.append(pts[j] + nn * r)
				n.append(nn)
				uv.append(Vector2(float(k) / sides * u_per, v / 1.6))
				c.append(cc)
				if j < pts.size() - 1 and k < sides: # Vorderseite außen (Godot: Uhrzeigersinn)
					var o := base + j * (sides + 1) + k
					i.append_array([o, o + sides + 1, o + 1, o + 1, o + sides + 1, o + sides + 2])

## Stamm mit Schwung und Wurzelanlauf; at(y) liefert die Stammmitte in Höhe y
class Trunk:
	var h: float
	var bend: float
	var ph: float
	var px: float

	func _init(g: Geo, height: float, r0: float, r1: float, lod: int, rng: RandomNumberGenerator, col: Callable, bend_v := 0.15) -> void:
		h = height
		bend = bend_v
		ph = rng.randf() * TAU
		px = rng.randf() * TAU
		var ys: Array = [-0.4, 0.0, 0.3, 0.8, 1.8] if lod == 0 else [-0.4, 0.5]
		var n: int = [8, 4, 2][lod]
		var y0: float = ys[-1]
		for k in n:
			ys.append(lerpf(y0, height, float(k + 1) / n))
		var pts := PackedVector3Array()
		var rad := PackedFloat32Array()
		for y: float in ys:
			pts.append(at(maxf(y, 0.0)) + Vector3(0, minf(y, 0.0), 0))
			rad.append(lerpf(r0, r1, pow(maxf(y, 0.0) / height, 0.85)))
		g.limb(pts, rad, [9, 5, 4][lod], col, 2.0, r0 * 0.9 if lod == 0 else 0.0, ph)

	func at(y: float) -> Vector3:
		var t := y / h
		return Vector3(sin(t * 4.0 + ph) * bend * t, y, cos(t * 3.3 + px) * bend * t)

static func _white(_y: float) -> Color:
	return Color.WHITE

## Moos am Stammfuß
static func _mossy(y: float) -> Color:
	var m := 1.0 - smoothstep(0.0, 2.6, y)
	return Color(lerpf(1.0, 0.72, m), lerpf(1.0, 0.88, m), lerpf(1.0, 0.55, m))

## Kiefer: oben rötliche Spiegelrinde
static func _pine_col(y: float) -> Color:
	var k := smoothstep(6.0, 12.5, y)
	var m := 1.0 - smoothstep(0.0, 1.8, y)
	return Color(lerpf(lerpf(1.0, 0.8, m), 1.5, k), lerpf(lerpf(1.0, 0.9, m), 0.98, k), lerpf(lerpf(1.0, 0.65, m), 0.66, k))

static func _finish(wood: Geo, leaves: Geo) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	wood.add_to(mesh, true)
	leaves.add_to(mesh, false)
	return mesh

## Fichte: Astquirle aus gebogenen Zweigkarten, dazu stehende Karten; Astansatz über Kopfhöhe, darunter tote Äste
static func fir(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 21.0
	var R: float = [3.9, 3.5, 3.1][seed_v % 3]
	var wood := Geo.new()
	var lv := Geo.new()
	var tr := Trunk.new(wood, H * 0.97, 0.34, 0.03, lod, rng, _mossy)
	var y0: float = [2.9, 4.6, 6.2][seed_v % 3] # Astansatz je Variante verschieden hoch
	var tiles := [_nt(0, 0), _nt(1, 0), _nt(2, 0)]
	var sides := [_nt(0, 1), _nt(1, 1)]
	var dens: float = [1.0, 0.55, 0.4][lod]
	var wide: float = [1.0, 1.35, 1.6][lod]
	var y := y0
	var az := 0.0
	while y < H - 2.2:
		var t := (y - y0) / (H - y0)
		var reach := R * (0.6 + 0.4 * smoothstep(0.0, 0.14, t + 0.04)) * pow(1.0 - t, 0.82) + 0.4
		var n := int(round(lerpf(6.0, 4.0, t)))
		for k in n:
			az += 2.39996 + rng.randf_range(-0.25, 0.25)
			if rng.randf() < 0.07:
				continue # abgebrochen: Lücken in der Krone
			var ln := reach * rng.randf_range(0.76, 1.16)
			var yy := y + rng.randf_range(-0.2, 0.2)
			var e0 := lerpf(-0.14, 0.5, t) + rng.randf_range(-0.1, 0.1)
			var e1 := e0 + lerpf(0.05, 0.2, rng.randf()) - (1.0 - t) * 0.28
			var kk := lerpf(0.72, 1.08, t) * rng.randf_range(0.86, 1.1)
			var c := Vector3(0, yy - 1.0, 0)
			lv.branch(tr.at(yy), az, e0, e1, ln, maxf(0.75, ln * 0.62) * wide, tiles[rng.randi() % 3], c, rng.randf_range(-0.35, 0.35), 2 if lod == 0 else 1, 0.17, 0.34 * kk, kk, rng.randf() < 0.5)
			if lod == 0 and rng.randf() < 0.6 or lod > 0 and k % 2 == 0:
				lv.branch(tr.at(yy), az + 0.06, e0 - 0.06, e1 - 0.1, ln * 0.96, ln * 0.42 * wide, sides[rng.randi() % 2], c, PI * 0.5 + rng.randf_range(-0.2, 0.2), 1, 0.0, 0.3 * kk, 0.82 * kk)
		y += lerpf(0.62, 0.42, t) / dens
	for k: int in ([0, 1, 2] if lod == 0 else [0, 1]):
		lv.branch(tr.at(H - 3.6), k * 1.05 if lod == 0 else k * PI * 0.5, PI * 0.5 - 0.01, PI * 0.5 - 0.01, 3.9, 1.95, _nt(2, 1), Vector3(0, H - 4.0, 0), 0.0, 1, 0.0, 0.85, 1.1)
	if lod < 2:
		var dead := int((y0 - 1.0) * (2.2 if lod == 0 else 0.8))
		for k in dead: # abgestorbene Äste unter der Krone
			lv.branch(tr.at(1.5 + float(k) / dead * (y0 - 1.1)), rng.randf() * TAU, rng.randf_range(-0.1, 0.2), -0.35, rng.randf_range(0.8, 2.2), rng.randf_range(0.8, 1.3), _nt(3, 0), Vector3.ZERO, rng.randf() * 3.0, 1, 0.0, 0.5, 0.7)
	return _finish(wood, lv)

## Waldkiefer: langer kahler Stamm, oben rötlich, lockere Schirmkrone
static func pine(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 20.5
	var R: float = [3.6, 4.2][seed_v % 2]
	var wood := Geo.new()
	var lv := Geo.new()
	var tr := Trunk.new(wood, H * 0.95, 0.31, 0.06, lod, rng, _pine_col, 0.55)
	var y0: float = H * [0.52, 0.45][seed_v % 2]
	var tiles := [_nt(0, 2), _nt(1, 2), _nt(2, 2)]
	var n: int = [30, 20, 14][lod]
	var wide: float = [1.0, 1.25, 1.5][lod]
	for i in n:
		var t := (i + rng.randf() * 0.6) / n
		var y := lerpf(y0, H * 0.93, t)
		var az := i * 2.39996 + rng.randf() * 0.6
		var ln := R * lerpf(0.95, 0.42, pow(t, 1.4)) * rng.randf_range(0.65, 1.15)
		var e0 := lerpf(0.05, 0.75, t) + rng.randf_range(-0.15, 0.15)
		var p0 := tr.at(y)
		var d := Vector3(cos(az) * cos(e0), sin(e0), sin(az) * cos(e0))
		if lod < 2:
			wood.limb(PackedVector3Array([p0, p0 + d * ln * 0.4, p0 + d * ln * 0.75 + Vector3(0, 0.05, 0)]), PackedFloat32Array([0.075 * (1.2 - t), 0.045, 0.014]), 4 if lod == 0 else 3, _pine_col)
		var c := Vector3(0, y - 0.9, 0)
		var kk := lerpf(0.75, 1.1, t) * rng.randf_range(0.85, 1.1)
		for k: int in ([0, 1, 2] if lod < 2 else [0, 2]):
			var s := 0.12 + k * 0.24 + rng.randf() * 0.1
			var l := ln * rng.randf_range(0.62, 0.92) * (1.0 - k * 0.12) + 0.5
			lv.branch(p0 + d * ln * s, az + (k - 1) * 0.55 + rng.randf_range(-0.2, 0.2), e0 + rng.randf_range(-0.14, 0.21), e0 + rng.randf_range(0.2, 0.55), l, l * 0.66 * wide, tiles[rng.randi() % 3], c, rng.randf_range(-0.55, 0.55), 2 if lod == 0 else 1, 0.14, 0.45 * kk, kk, rng.randf() < 0.5)
			if k != 1 and lod < 2:
				lv.branch(p0 + d * ln * s, az + (k - 1) * 0.3, e0 + 0.1, e0 + 0.45, l, l * 0.6 * wide, tiles[rng.randi() % 3], c, PI * 0.5 + rng.randf_range(-0.35, 0.35), 1, 0.0, 0.36, 0.78)
	for k in 2:
		lv.branch(tr.at(H * 0.86), k * PI * 0.5, 1.55, 1.55, H * 0.15, H * 0.09, tiles[0], Vector3(0, H * 0.8, 0), 0.0, 1, 0.0, 0.8, 1.05)
	if lod == 0:
		for k in 8: # tote Aststümpfe
			lv.branch(tr.at(H * rng.randf_range(0.2, 0.48)), rng.randf() * TAU, rng.randf() * 0.5, 0.2, rng.randf_range(0.9, 2.1), 1.0, _nt(3, 2), Vector3.ZERO, rng.randf() * 3.0, 1, 0.0, 0.6, 0.8)
	return _finish(wood, lv)

## Laubbaum: Stamm, verzweigte Hauptäste, Blattzweige an den Enden
static func _broad(lod: int, seed_v: int, H: float, R: float, r0: float, fork: float, slim: float, tiles: Array, col: Callable) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var wood := Geo.new()
	var lv := Geo.new()
	var tr := Trunk.new(wood, H * 0.86, r0, r0 * 0.18, lod, rng, col, 0.5)
	var c := Vector3(0, H * 0.62, 0)
	var mains: int = [12, 10, 9][lod]
	var size := R / 3.2 * lerpf(1.0, slim, 0.6)
	for i in mains:
		var t := i / (mains - 1.0)
		var az := i * 2.39996 + rng.randf() * 0.5
		var e := lerpf(0.55, 1.15, t) + rng.randf_range(-0.12, 0.12)
		var ln := R * slim * lerpf(1.05, 0.6, t) * rng.randf_range(0.8, 1.15)
		var d := Vector3(cos(az) * cos(e), sin(e), sin(az) * cos(e))
		var pts := PackedVector3Array([tr.at(lerpf(H * fork, H * 0.83, t))])
		for j in 4:
			d = (d + Vector3(rng.randf_range(-0.175, 0.175), rng.randf_range(-0.1, 0.18), rng.randf_range(-0.175, 0.175))).normalized()
			pts.append(pts[-1] + d * ln * 0.25)
		var r := r0 * lerpf(0.42, 0.2, t)
		if lod == 0:
			wood.limb(pts, PackedFloat32Array([r, r * 0.75, r * 0.52, r * 0.32, r * 0.12]), 5, col)
		elif lod == 1:
			wood.limb(PackedVector3Array([pts[0], pts[2], pts[4]]), PackedFloat32Array([r, r * 0.5, r * 0.12]), 3, col)
		var tips: Array = [[pts[4], az, e]]
		for j in range(1, 5):
			for s in 2:
				var a2 := az + (1.0 if s == 0 else -1.0) * rng.randf_range(0.7, 1.4)
				var e2 := e * 0.55 + rng.randf_range(-0.2, 0.4)
				var l2 := ln * (0.42 - j * 0.045) * rng.randf_range(0.8, 1.3)
				var m := pts[j] + Vector3(cos(a2) * cos(e2), sin(e2), sin(a2) * cos(e2)) * l2
				if lod == 0:
					wood.limb(PackedVector3Array([pts[j], m]), PackedFloat32Array([r * 0.4, r * 0.1]), 3, col)
				if lod < 2 or s == j % 2:
					tips.append([m, a2, e2])
				if lod == 0:
					tips.append([pts[j].lerp(m, 0.35), a2, e2])
		for tip: Array in tips:
			var p: Vector3 = tip[0]
			for k in int([2, 2, 1][lod]):
				var l3: float = rng.randf_range(1.35, 2.1) * size * [1.0, 1.3, 1.9][lod]
				var f := clampf((p.y - H * fork) / (H * (1.0 - fork)), 0.0, 1.0)
				var inner := clampf(Vector3(p.x, (p.y - c.y) * 0.8, p.z).length() / R, 0.25, 1.0)
				var kk := lerpf(0.6, 1.06, f * 0.55 + inner * 0.45) * rng.randf_range(0.85, 1.1)
				var a3 := float(tip[1]) + rng.randf_range(-1.1, 1.1)
				var e3 := float(tip[2])
				lv.branch(p, a3, e3 + rng.randf_range(-0.32, 0.48), e3 - rng.randf_range(0.35, 0.75), l3, l3 * 0.72, tiles[rng.randi() % tiles.size()], c, rng.randf_range(-1.2, 1.2), 2 if lod == 0 else 1, 0.1, 0.7 * kk, kk, rng.randf() < 0.5)
	return _finish(wood, lv)

## Ahorn (Typ 5) und Eiche/Buche (Typ 7): Laubfarbe aus dem Foto, je Instanz verschoben (forest.gd LEAF)
static func oak(lod: int, seed_v: int) -> ArrayMesh:
	return _broad(lod, seed_v, 15.0, 4.2, 0.42, 0.3, 1.0, [_lt(0, 0), _lt(1, 0)], _mossy)

static func oak2(lod: int, seed_v: int) -> ArrayMesh:
	return _broad(lod, seed_v, 16.0, 4.0, 0.44, 0.34, 1.0, [_lt(0, 1), _lt(1, 1), _lt(2, 0), _lt(3, 0)], _mossy)

## Birke: schlanker, heller Stamm (eigene Rinde, forest.gd), schmale, luftige Krone
static func birch(lod: int, seed_v: int) -> ArrayMesh:
	return _broad(lod, seed_v, 16.0, 3.4, 0.19, 0.34, 0.62, [_lt(2, 1), _lt(3, 1)], _white)

## Birkenrinde: weiß mit dunklen Querstrichen und Flecken (UV wie _trunk: u 0..2 rundum, v = Höhe / 1.6)
static func birch_bark_image() -> Image:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.9, 0.88, 0.82))
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 70:
		var y := rng.randi_range(0, h - 1)
		var x := rng.randi_range(0, w - 1)
		var ln := rng.randi_range(6, 26)
		var th := rng.randi_range(1, 3)
		var col := Color(0.12, 0.1, 0.09) if rng.randf() < 0.7 else Color(0.45, 0.42, 0.38)
		for dx in ln:
			for dy in th:
				img.set_pixel((x + dx) % w, (y + dy) % h, col)
	for i in 6: # größere dunkle Flecken
		var cx := rng.randi_range(0, w - 1)
		var cy := rng.randi_range(0, h - 1)
		var r := rng.randi_range(4, 8)
		for dy in range(-r, r + 1):
			for dx in range(-r * 2, r * 2 + 1):
				if float(dx * dx) / 4.0 + dy * dy <= r * r:
					img.set_pixel(posmod(cx + dx, w), posmod(cy + dy, h), Color(0.1, 0.09, 0.08))
	img.generate_mipmaps()
	return img

static func _v(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, c := Color.WHITE) -> void:
	st.set_color(c)
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)

## Fernansicht: 3 gekreuzte Flächen mit dem vorab gemalten Bild des nahen Baums (tools/paint.gd).
## Bild: Höhe IMP_H ab y = 0, Breite IMP_H * aspect. Normalen nach außen gewölbt (runde Lichtkante statt flacher Fläche).
const IMP_H := 22.0
static func impostor(aspect := 0.5) -> ArrayMesh:
	var hw := IMP_H * aspect * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in 3:
		var a := PI * q / 3.0
		var side := Vector3(cos(a), 0, sin(a))
		var nl := (-side + Vector3.UP * 0.7).normalized()
		var nr := (side + Vector3.UP * 0.7).normalized()
		var bl := -side * hw
		var br := side * hw
		var tl := -side * hw + Vector3(0, IMP_H, 0)
		var tr := side * hw + Vector3(0, IMP_H, 0)
		_v(st, bl, nl, Vector2(0, 1)); _v(st, tl, nl, Vector2(0, 0)); _v(st, br, nr, Vector2(1, 1))
		_v(st, br, nr, Vector2(1, 1)); _v(st, tl, nl, Vector2(0, 0)); _v(st, tr, nr, Vector2(1, 0))
	return st.commit()

# ---------------- Helfer für gemalte Pixel-Texturen (grass.gd) ----------------
static func _px(img: Image, x: int, y: int, v: float) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, Color(v, v, v, 1.0))

static func _clear_image(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.55, 0.55, 0.55, 0.0))
	return img

## Helligkeit anheben (sRGB-Textur wird im Shader linear: dunkle Werte würden fast schwarz), Kontrast bleibt lesbar
static func _lift(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var v := 0.4 + 0.6 * c.r
			img.set_pixel(x, y, Color(v, v, v, c.a))

const FAR_IMG := ["far_fir_0", "far_fir_1", "far_fir_2", "far_pine_0", "far_pine_1", "far_oak", "far_birch", "far_oak2"]
const FAR_ASPECT := [0.6, 0.6, 0.6, 0.6, 0.6, 0.8, 0.5, 0.8]
## Mesh je Baumtyp (forest.gd, tools/paint.gd)
static func tree_mesh(type: int, lod: int) -> ArrayMesh:
	match type:
		0, 1, 2: return fir(lod, 99 + type)
		3, 4: return pine(lod, 197 + type)
		5: return oak(lod, 300)
		6: return birch(lod, 400)
	return oak2(lod, 500)
