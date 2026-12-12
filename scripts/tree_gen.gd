class_name TreeGen
## Baum-Meshes per Code (Retro-Stil: wenige Ecken, kleine Pixel-Texturen auf den Kronen).
## Fläche 0 = Stamm (Foto-Rinde), Fläche 1 = Krone. lod 0 = nah, 1 = mittel, 2 = gröber.
## Typen: Fichte (gestapelte Kegel-Stufen), Kiefer (kahler Stamm, Schirmkrone aus flachen Ballen),
## Laubbaum und Birke (Ballenkronen aus verformten Kugeln).

## Stamm als Kegelstumpf-Röhre
static func _trunk(st: SurfaceTool, height: float, r0: float, r1: float, sides: int, rings: int, rng: RandomNumberGenerator) -> void:
	var bend := Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
	for j in rings:
		var y0 := height * j / rings
		var y1 := height * (j + 1) / rings
		var ra := lerpf(r0, r1, float(j) / rings)
		var rb := lerpf(r0, r1, float(j + 1) / rings)
		var oa := bend * pow(float(j) / rings, 2.0)
		var ob := bend * pow(float(j + 1) / rings, 2.0)
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var u0 := float(i) / sides * 2.0
			var u1 := float(i + 1) / sides * 2.0
			var p00 := Vector3(cos(a0) * ra + oa.x, y0, sin(a0) * ra + oa.y)
			var p10 := Vector3(cos(a1) * ra + oa.x, y0, sin(a1) * ra + oa.y)
			var p01 := Vector3(cos(a0) * rb + ob.x, y1, sin(a0) * rb + ob.y)
			var p11 := Vector3(cos(a1) * rb + ob.x, y1, sin(a1) * rb + ob.y)
			var n0 := Vector3(cos(a0), 0.15, sin(a0)).normalized()
			var n1 := Vector3(cos(a1), 0.15, sin(a1)).normalized()
			var v0 := y0 / 1.6
			var v1 := y1 / 1.6
			# im Uhrzeigersinn von außen gesehen (Godot: Vorderseite = Uhrzeigersinn)
			_v(st, p00, n0, Vector2(u0, v0)); _v(st, p10, n1, Vector2(u1, v0)); _v(st, p01, n0, Vector2(u0, v1))
			_v(st, p10, n1, Vector2(u1, v0)); _v(st, p11, n1, Vector2(u1, v1)); _v(st, p01, n0, Vector2(u0, v1))

static func _v(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, c := Color.WHITE) -> void:
	st.set_color(c)
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)

## Nadelfarben (Materialfarbe × TEX_GAIN; die Fernbilder werden damit gemalt, tools/paint.gd)
## Hell genug, dass die Schattenseite (nur Himmelslicht) grün bleibt; Sonne dafür gedämpft (forest.NEEDLE_GAIN)
const FIR_COL := Color(0.2, 0.46, 0.3) # Fichte: frisches Blaugrün
const PINE_COL := Color(0.27, 0.46, 0.16) # Kiefer: Gelbgrün

## Kronen-Texturen: needle_pixel_image / leaf_pixel_image (32×32), eine Wiederholung je TEX_M Meter
const TEX_M := 2.0
const TEX_GAIN := 1.5 # Pixel-Texturen sind im Mittel dunkler als die weiße Fläche -> Kronenfarbe so viel heller

static func _sub(lod: int) -> int:
	return [2, 1, 0][lod] # Unterteilung der Ballen je LOD-Stufe (nah 2: von unten sonst große flache Dreiecke)

## Fichte: gestapelte Kegel-Stufen mit gezacktem, hängendem Saum (geschlossene Flächen, keine Textur)
static func fir(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 20.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, H * 0.9, 0.36, 0.06, [8, 5, 4][lod], [6, 2, 1][lod], rng)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = [6, 5, 4][lod]
	var sides: int = [8, 6, 6][lod]
	var cc := Vector3(0, H * 0.45, 0) # Kronenmitte (Normalen leicht kugelig)
	for i in n:
		var f := float(i) / (n - 1)
		var yb := lerpf(H * 0.12, H * 0.74, f) + rng.randf_range(-0.25, 0.25)
		var th := lerpf(6.6, 5.2, f) if i < n - 1 else H - yb
		var r := lerpf(5.4, 1.9, f) * rng.randf_range(0.92, 1.08)
		_tier(sb, yb, yb + th, r, sides, lerpf(0.72, 1.05, f), cc, rng)
	sb.commit(mesh)
	return mesh

## Kegel-Stufe: Spitze (0, yt, 0), Saum bei yb mit Zacken (abwechselnd außen-hängend / innen-hoch), Unterseite dunkel
static func _tier(st: SurfaceTool, yb: float, yt: float, r: float, sides: int, shade: float, cc: Vector3, rng: RandomNumberGenerator) -> void:
	var th := yt - yb
	var a0 := rng.randf() * TAU
	var mid: Array[Vector3] = []
	var rim: Array[Vector3] = []
	for k in sides:
		var a := a0 + TAU * k / sides
		var tip := k % 2 == 0
		var rr := r * (1.0 if tip else 0.8) * rng.randf_range(0.94, 1.06)
		var yy := yb - (th * 0.1 if tip else -th * 0.06)
		rim.append(Vector3(cos(a) * rr, yy, sin(a) * rr))
		mid.append(Vector3(cos(a) * r * 0.6, lerpf(yt, yb, 0.5), sin(a) * r * 0.6))
	var apex := Vector3(0, yt, 0)
	var under := Vector3(0, yb + th * 0.3, 0)
	var nrm := func(q: Vector3) -> Vector3:
		var cone := (Vector3(q.x, 0.0, q.z).normalized() * th + Vector3.UP * r).normalized()
		return cone.lerp((q - cc).normalized(), 0.35).normalized()
	var col := func(t: float) -> Color:
		var s := shade * lerpf(0.82, 1.08, t)
		return Color(s, s, s, 1.0)
	# UV: u rundum (ganze Wiederholungen), v die Schräge hinab
	var rep := maxf(1.0, roundf(TAU * r / TEX_M))
	var sl := sqrt(r * r + th * th) / TEX_M
	for k in sides:
		var k2 := (k + 1) % sides
		var u0 := float(k) / sides * rep
		var u1 := float(k + 1) / sides * rep
		var ua := Vector2((u0 + u1) * 0.5, 0.0)
		var m0 := Vector2(u0, sl * 0.5)
		var m1 := Vector2(u1, sl * 0.5)
		var r0 := Vector2(u0, sl)
		var r1 := Vector2(u1, sl)
		_tri(st, apex, mid[k], mid[k2], Vector3.UP, nrm.call(mid[k]), nrm.call(mid[k2]), col.call(0.0), col.call(0.5), col.call(0.5), ua, m0, m1)
		_tri(st, mid[k], rim[k], mid[k2], nrm.call(mid[k]), nrm.call(rim[k]), nrm.call(mid[k2]), col.call(0.5), col.call(1.0), col.call(0.5), m0, r0, m1)
		_tri(st, mid[k2], rim[k], rim[k2], nrm.call(mid[k2]), nrm.call(rim[k]), nrm.call(rim[k2]), col.call(0.5), col.call(1.0), col.call(1.0), m1, r0, r1)
		# Unterseite (von unten sichtbar): etwas dunkler, Normalen schräg nach außen (bekommt noch Himmels-/Seitenlicht)
		var dn := Color(shade * 0.7, shade * 0.7, shade * 0.7, 1.0)
		var dc := Color(shade * 0.5, shade * 0.5, shade * 0.5, 1.0)
		var nu := Vector3(0, -1, 0)
		var n1 := (Vector3(rim[k].x, 0.0, rim[k].z).normalized() + Vector3.DOWN * 0.5).normalized()
		var n2 := (Vector3(rim[k2].x, 0.0, rim[k2].z).normalized() + Vector3.DOWN * 0.5).normalized()
		_tri(st, under, rim[k2], rim[k], nu, n2, n1, dc, dn, dn)

## Dreieck mit Vorderseite in Normalenrichtung (Godot: Uhrzeigersinn)
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color,
		ta := Vector2.ZERO, tb := Vector2.ZERO, tc := Vector2.ZERO) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		_v(st, a, na, ta, ca); _v(st, c, nc, tc, cc); _v(st, b, nb, tb, cb)
	else:
		_v(st, a, na, ta, ca); _v(st, b, nb, tb, cb); _v(st, c, nc, tc, cc)

## Kiefer: langer kahler Stamm, Schirmkrone aus flachen Ballen auf kurzen Ästen
static func pine(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 20.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, H * 0.9, 0.3 if lod == 0 else 0.24, 0.08, [8, 5, 4][lod], [6, 2, 1][lod], rng)
	var n: int = [6, 5, 4][lod]
	var spots: Array[Vector3] = []
	var a0 := rng.randf() * TAU
	for i in n:
		var f := float(i) / (n - 1)
		var a := a0 + i * 2.4 + rng.randf_range(-0.3, 0.3)
		var off := lerpf(2.8, 0.6, f) * rng.randf_range(0.85, 1.1)
		var p := Vector3(cos(a) * off, lerpf(H * 0.68, H * 0.93, f) + rng.randf_range(-0.4, 0.4), sin(a) * off)
		spots.append(p)
		if lod < 2 and off > 1.0:
			_tube(st, Vector3(0, p.y - 1.4, 0), p, 0.16, 0.07, 5)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sub := _sub(lod)
	var c := Vector3(0, H * 0.82, 0)
	for i in n:
		var f := float(i) / (n - 1)
		var rad := lerpf(2.7, 1.7, f) * rng.randf_range(0.9, 1.1)
		_blob(sb, spots[i], Vector3(rad, rad * 0.5, rad), sub, c, 4.0, rng)
	sb.commit(mesh)
	return mesh

## Laubbaum: kräftiger, leicht krummer Stamm mit Ästen, Krone aus 8 verbeulten Ballen
## (geschlossene Flächen statt Blattkarten). Normalen zur Kronenkugel hin gemischt -> die Krone schattiert wie
## EIN weicher Ballen. Herbst-/Sommerfarbe je Instanz (forest.gd LEAF).
static func oak(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 9.5, 0.62, 0.26, [8, 5, 4][lod], [5, 2, 1][lod], rng)
	var c := Vector3(0, 11.0, 0)
	for b in [4, 3, 0][lod]:
		var a := TAU * float(b) / 4.0 + rng.randf_range(-0.3, 0.3)
		var from := Vector3(0, rng.randf_range(6.0, 8.0), 0)
		var to := c + Vector3(cos(a) * 2.4, rng.randf_range(-1.2, 0.6), sin(a) * 2.4)
		_tube(st, from, to, 0.24, 0.08, 5)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sub := _sub(lod)
	var cr := 5.0 # Kronenradius (für Normalen und Farbverlauf)
	_blob(sb, c + Vector3(0, 0.6, 0), Vector3(3.6, 3.1, 3.6), sub, c, cr, rng)
	var a0 := rng.randf() * TAU
	for i in 6:
		var a := a0 + TAU * i / 6.0 + rng.randf_range(-0.25, 0.25)
		var rad := rng.randf_range(2.2, 2.9)
		var p := c + Vector3(cos(a) * 3.0, rng.randf_range(-1.3, 0.9), sin(a) * 3.0)
		_blob(sb, p, Vector3(rad, rad * 0.82, rad), sub, c, cr, rng)
	_blob(sb, c + Vector3(rng.randf_range(-0.8, 0.8), 3.4, rng.randf_range(-0.8, 0.8)), Vector3(2.4, 2.0, 2.4), sub, c, cr, rng)
	sb.commit(mesh)
	return mesh

## Birke: schlanker, heller Stamm (eigene Rinde, forest.gd), lockere, hochgezogene Krone aus 5 kleineren Ballen
static func birch(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 14.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, H, 0.24, 0.05, [7, 5, 4][lod], [6, 2, 1][lod], rng)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sub := _sub(lod)
	var c := Vector3(0, H * 0.72, 0)
	var cr := 3.6
	for i in 5:
		var f := float(i) / 4.0
		var a := rng.randf() * TAU
		var off := lerpf(1.5, 0.4, f)
		var p := Vector3(cos(a) * off, lerpf(H * 0.5, H * 0.92, f), sin(a) * off)
		var rad := lerpf(2.1, 1.3, f) * rng.randf_range(0.9, 1.1)
		_blob(sb, p, Vector3(rad, rad * 1.25, rad), sub, c, cr, rng)
	sb.commit(mesh)
	return mesh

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

## Ballen: verbeulte Ikosaeder-Kugel um p (Halbachsen rad). Normalen zur Kronenkugel (Mitte c) gemischt,
## Eckfarbe: unten/innen dunkel, oben hell (gemalte Tiefe ohne Textur). UV = 0 (kein Flattern im Laub-Shader).
static func _blob(st: SurfaceTool, p: Vector3, rad: Vector3, sub: int, c: Vector3, cr: float, rng: RandomNumberGenerator) -> void:
	var verts: Array[Vector3] = []
	var faces: Array = []
	var t := (1.0 + sqrt(5.0)) / 2.0
	for v in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append(v.normalized())
	faces = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for s in sub:
		var mid := {}
		var nf: Array = []
		for f in faces:
			var m := []
			for e in 3:
				var a: int = f[e]
				var b: int = f[(e + 1) % 3]
				var k := Vector2i(mini(a, b), maxi(a, b))
				if not mid.has(k):
					mid[k] = verts.size()
					verts.append((verts[a] + verts[b]).normalized())
				m.append(mid[k])
			nf.append([f[0], m[0], m[2]])
			nf.append([f[1], m[1], m[0]])
			nf.append([f[2], m[2], m[1]])
			nf.append([m[0], m[1], m[2]])
		faces = nf
	# Beulen: drei Wellen in zufälliger Richtung
	var waves := []
	for i in 3:
		waves.append([Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * rng.randf_range(2.5, 4.5), rng.randf() * TAU])
	var pos: Array[Vector3] = []
	var nrm: Array[Vector3] = []
	var col: Array[Color] = []
	for d in verts:
		var k := 1.0
		for wv in waves:
			k += 0.07 * sin((d as Vector3).dot(wv[0]) + wv[1])
		# Unterseite klumpig (hängende Laubbüschel): von unten sah man sonst große, glatte Dreiecke.
		# Feste Funktion der Richtung statt rng, damit Form und Lage aller übrigen Ballen gleich bleiben.
		var under := smoothstep(0.15, -0.75, d.y)
		if under > 0.0:
			k += under * (0.24 * sin(d.x * 13.1 + d.z * 7.7 + p.x) * sin(d.z * 11.3 - d.x * 5.1 + p.z) - 0.05)
		var q := p + Vector3(d.x * rad.x, d.y * rad.y, d.z * rad.z) * k
		pos.append(q)
		var out := (q - c).normalized()
		nrm.append(d.lerp(out, 0.6).normalized())
		var hgt := clampf((q.y - (c.y - cr)) / (cr * 2.0), 0.0, 1.0)
		var inner := clampf(1.0 - (q - c).length() / cr, 0.0, 1.0) # tief in der Krone dunkler
		var sh := lerpf(0.62, 1.1, hgt) * (1.0 - inner * 0.35)
		col.append(Color(sh, sh, sh, 1.0))
	for f in faces:
		var i0: int = f[0]
		var i1: int = f[1]
		var i2: int = f[2]
		# Godot: Vorderseite im Uhrzeigersinn -> Kreuzprodukt zeigt nach innen
		if (pos[i1] - pos[i0]).cross(pos[i2] - pos[i0]).dot(nrm[i0] + nrm[i1] + nrm[i2]) > 0.0:
			var tmp := i1
			i1 = i2
			i2 = tmp
		# UV je Dreieck aus der Hauptachse der Fläche projiziert (keine verschmierte Naht wie bei Kugel-UVs)
		var fnrm := (nrm[i0] + nrm[i1] + nrm[i2]).abs()
		for i in [i0, i1, i2]:
			var q: Vector3 = pos[i] / TEX_M
			var uv := Vector2(q.x, q.z) if fnrm.y >= maxf(fnrm.x, fnrm.z) else (Vector2(q.z, q.y) if fnrm.x >= fnrm.z else Vector2(q.x, q.y))
			_v(st, pos[i], nrm[i], uv, col[i])

## Ast als Röhre von a nach b (Vorderseite außen, wie _trunk)
static func _tube(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := ax.cross(u).normalized()
	var ln := a.distance_to(b) / 1.6
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var n0 := u * cos(a0) + w * sin(a0)
		var n1 := u * cos(a1) + w * sin(a1)
		var q := [a + n0 * r0, a + n1 * r0, b + n0 * r1, b + n1 * r1]
		var t := [Vector2(float(i) / sides, 0), Vector2(float(i + 1) / sides, 0), Vector2(float(i) / sides, ln), Vector2(float(i + 1) / sides, ln)]
		var nn := [n0, n1, n0, n1]
		var tris := [[0, 1, 2], [1, 3, 2]]
		# Godot: Vorderseite im Uhrzeigersinn -> Kreuzprodukt zeigt nach innen
		if (q[1] - q[0]).cross(q[2] - q[0]).dot(n0 + n1) > 0.0:
			tris = [[0, 2, 1], [1, 2, 3]]
		for tri in tris:
			for k in tri:
				_v(st, q[k], nn[k], t[k])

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

## Retro: Nadeltextur 32×32 (Helligkeit, Farbe kommt aus Material/Instanz): hängende Zweig-Striche mit
## hellen Spitzen, dunkle Lücken; kachelbar, mit Mipmaps
static func needle_pixel_image() -> Image:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for y in n:
		for x in n:
			var v := 0.5 + rng.randf_range(-0.06, 0.06)
			img.set_pixel(x, y, Color(v, v, v))
	for i in 46:
		var x0 := rng.randi_range(0, n - 1)
		var y0 := rng.randi_range(0, n - 1)
		var ln := rng.randi_range(3, 6)
		var sd := 1 if rng.randf() < 0.5 else -1
		for k in ln:
			var v := lerpf(0.66, 0.95, float(k) / ln) + rng.randf_range(-0.04, 0.04)
			img.set_pixel(posmod(x0 + sd * k, n), posmod(y0 + k / 2, n), Color(v, v, v))
		img.set_pixel(posmod(x0, n), posmod(y0 - 1, n), Color(0.28, 0.28, 0.28))
	_lift(img)
	img.generate_mipmaps()
	return img

## Retro: Laubtextur 32×32: Blätterbüschel aus 2×2-Flecken (oben hell, unten dunkel), dazwischen Schatten
static func leaf_pixel_image() -> Image:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.42, 0.42, 0.42))
	var rng := RandomNumberGenerator.new()
	rng.seed = 78
	for i in 120:
		var x := rng.randi_range(0, n - 1)
		var y := rng.randi_range(0, n - 1)
		var v := rng.randf_range(0.65, 0.92)
		img.set_pixel(x, y, Color(v, v, v))
		img.set_pixel(posmod(x + 1, n), y, Color(v * 0.95, v * 0.95, v * 0.95))
		img.set_pixel(x, posmod(y + 1, n), Color(v * 0.8, v * 0.8, v * 0.8))
		img.set_pixel(posmod(x + 1, n), posmod(y + 1, n), Color(v * 0.72, v * 0.72, v * 0.72))
		if rng.randf() < 0.5:
			img.set_pixel(x, posmod(y - 1, n), Color(1.0, 1.0, 1.0))
	_lift(img)
	img.generate_mipmaps()
	return img

## Helligkeit anheben (sRGB-Textur wird im Shader linear: dunkle Werte würden fast schwarz), Kontrast bleibt lesbar
static func _lift(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var v := 0.45 + 0.55 * img.get_pixel(x, y).r
			img.set_pixel(x, y, Color(v, v, v))
