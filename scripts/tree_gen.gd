class_name TreeGen
## Baum-Meshes per Code: Stamm als Röhre, Kronen aus ausgestanzten Zweigkarten (echte, ausgefranste Silhouette).
## Fläche 0 = Stamm (Foto-Rinde), Fläche 1 = Krone. lod 0 = nah, 1 = mittel, 2 = gröber.
## Typen: Fichte (Astquirle mit Hängezweigen), Kiefer (kahler Stamm, Schirm aus Nadelbüscheln),
## Laubbaum und Birke (Blattbüschel auf einer lückigen Kronenschale).

## Stamm als Kegelstumpf-Röhre
static func _trunk(st: SurfaceTool, height: float, r0: float, r1: float, sides: int, rings: int, rng: RandomNumberGenerator, crooked := 0.3) -> void:
	var bend := Vector2(rng.randf_range(-crooked, crooked), rng.randf_range(-crooked, crooked))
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

## Nadel- und Laubfarben (sRGB, × TEX_GAIN; die Fernbilder werden damit gemalt, tools/paint.gd)
const FIR_COL := Color(0.15, 0.25, 0.17) # Fichte: kaltes, dunkles Grün
const PINE_COL := Color(0.21, 0.29, 0.14) # Kiefer: etwas gelber
const TEX_GAIN := 1.5 # Kronentexturen sind im Mittel dunkler als eine weiße Fläche

static func _shade(v: float) -> Color:
	return Color(v, v, v, 1.0)

## Karte (zwei Dreiecke, beidseitig sichtbar): a–b Ansatz, c–d Ende; Normalen und Helligkeit je Seite
static func _card(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n0: Vector3, n1: Vector3, s0: float, s1: float, ta: Vector2, tb: Vector2, tc: Vector2, td: Vector2) -> void:
	var c0 := _shade(s0)
	var c1 := _shade(s1)
	_v(st, a, n0, ta, c0); _v(st, b, n0, tb, c0); _v(st, c, n1, tc, c1)
	_v(st, b, n0, tb, c0); _v(st, d, n1, td, c1); _v(st, c, n1, tc, c1)

## Fichtenast: dachförmig gefaltete Zweigkarte (von oben/unten sichtbar) und darunter hängende Zweige (von der Seite).
## Textur (fir_image): obere Hälfte = Zweig von oben, untere Hälfte = Hängezweige; u läuft vom Stamm zur Spitze.
static func _fir_branch(st: SurfaceTool, base: Vector3, yaw: float, length: float, rise: float, droop: float, width: float, hang: float, s_in: float, s_out: float, segs: int) -> void:
	var dir := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-dir.z, 0, dir.x)
	var pts: Array[Vector3] = []
	for k in segs + 1:
		var t := float(k) / segs
		pts.append(base + dir * (length * t) + Vector3.UP * (rise * t - droop * t * t))
	for k in segs:
		var t0 := float(k) / segs
		var t1 := float(k + 1) / segs
		var sa := lerpf(s_in, s_out, t0)
		var sb := lerpf(s_in, s_out, t1)
		for s: float in [-1.0, 1.0]:
			var w: Vector3 = side * (width * 0.5 * s) + Vector3.DOWN * (width * 0.24)
			var n: Vector3 = (Vector3.UP * 0.9 + dir * 0.45 + side * (0.35 * s)).normalized()
			var ve := 0.25 + 0.245 * s
			_card(st, pts[k], pts[k] + w, pts[k + 1], pts[k + 1] + w, n, n, sa, sb, Vector2(t0, 0.25), Vector2(t0, ve), Vector2(t1, 0.25), Vector2(t1, ve))
		var h := Vector3.DOWN * hang
		var nh := (dir * 0.7 + Vector3.UP * 0.45).normalized()
		_card(st, pts[k], pts[k] + h, pts[k + 1], pts[k + 1] + h, nh, nh, sa * 0.85, sb * 0.85, Vector2(t0, 0.52), Vector2(t0, 0.99), Vector2(t1, 0.52), Vector2(t1, 0.99))

## Fichte: schmaler, hoher Kegel aus Astquirlen, unten ein Stück kahler Stamm mit toten Aststümpfen
static func fir(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 21.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, H * 0.97, 0.36, 0.03, [8, 5, 4][lod], [6, 2, 1][lod], rng, 0.12)
	var bare := 4.4 + 0.9 * float(seed_v % 3) # Astansatz je Variante verschieden hoch
	if lod == 0:
		for i in 9: # tote, kahle Äste
			var a := rng.randf() * TAU
			var y := rng.randf_range(1.3, bare + 1.2)
			var d := Vector3(cos(a), rng.randf_range(-0.35, 0.1), sin(a))
			_tube(st, Vector3(0, y, 0), Vector3(0, y, 0) + d * rng.randf_range(0.7, 1.7), 0.035, 0.01, 3)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = [19, 11, 8][lod]
	var per: int = [5, 4, 4][lod]
	var a0 := rng.randf() * TAU
	for i in n:
		var f := float(i) / (n - 1)
		var y := lerpf(bare, H - 0.7, pow(f, 0.9))
		var full := lerpf(3.7, 0.4, pow(f, 0.82))
		a0 += 2.4
		for b in per:
			var a := a0 + TAU * b / per + rng.randf_range(-0.28, 0.28)
			var ln := full * rng.randf_range(0.72, 1.12)
			if rng.randf() < 0.07 and f < 0.6:
				ln *= 0.45 # Lücken: abgebrochene Äste
			var sh := lerpf(0.72, 1.05, f)
			_fir_branch(sb, Vector3(0, y + rng.randf_range(-0.22, 0.22), 0), a, ln, lerpf(0.1, 0.55, f) * ln * 0.6, lerpf(0.34, 0.12, f) * ln,
				ln * [0.66, 0.85, 0.95][lod], lerpf(0.36, 0.5, f) * minf(ln, 2.6) * [1.0, 1.25, 1.4][lod], sh * 0.42, sh * 1.1, 2 if lod == 0 else 1)
	# Wipfel
	for q in 2:
		var dq := Vector3(cos(q * PI * 0.5), 0, sin(q * PI * 0.5)) * 0.34
		var top := Vector3(0, H + 0.5, 0)
		var low := Vector3(0, H - 1.5, 0)
		_card(sb, low - dq, low + dq, top - dq * 0.2, top + dq * 0.2, Vector3.UP, Vector3.UP, 0.9, 1.1, Vector2(0.3, 0.02), Vector2(0.3, 0.48), Vector2(0.95, 0.02), Vector2(0.95, 0.48))
	sb.commit(mesh)
	return mesh

## Büschel: flache Dachkarte + zwei stehende Karten (Kiefernschirm) bzw. gekreuzte Karten (Laub)
static func _puff(st: SurfaceTool, p: Vector3, r: float, flat: float, cc: Vector3, sh: float, rng: RandomNumberGenerator, cards := 3) -> void:
	var a := rng.randf() * TAU
	var out := (p - cc)
	out.y *= 0.8
	var n := (out.normalized() + Vector3.UP * 0.55).normalized()
	var u0 := Vector2(0, 0)
	for k in cards:
		var x: Vector3
		var y: Vector3
		if k == 0: # liegend, leicht gekippt
			x = Vector3(cos(a), rng.randf_range(-0.25, 0.25), sin(a)) * r
			y = Vector3(-sin(a), rng.randf_range(-0.25, 0.25), cos(a)) * r
		else:
			var b := a + k * PI / float(cards - 1) + 0.4
			x = Vector3(cos(b), 0, sin(b)) * r
			y = Vector3(rng.randf_range(-0.2, 0.2), 1.0, rng.randf_range(-0.2, 0.2)) * (r * flat)
		var s1 := sh * (1.05 if k > 0 else 0.95)
		var s0 := sh * (0.62 if k > 0 else 0.95) # stehende Karten: unten dunkel
		_card(st, p - x - y, p + x - y, p - x + y, p + x + y, n, n, s0, s1, u0 + Vector2(0, 1), u0 + Vector2(1, 1), u0, u0 + Vector2(1, 0))

## Kiefer: langer kahler Stamm, lockere Schirmkrone aus Nadelbüscheln auf krummen Ästen
static func pine(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 20.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, H * 0.95, 0.32, 0.07, [8, 5, 4][lod], [6, 2, 1][lod], rng, 0.7)
	var cc := Vector3(0, H * 0.8, 0)
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = [11, 9, 8][lod]
	var a := rng.randf() * TAU
	for i in n:
		var f := float(i) / (n - 1)
		a += 2.4 + rng.randf_range(-0.4, 0.4)
		var ln := lerpf(3.4, 1.1, f) * rng.randf_range(0.75, 1.15)
		var y0 := lerpf(H * 0.6, H * 0.93, f)
		var dir := Vector3(cos(a), 0, sin(a))
		var mid := Vector3(0, y0, 0) + dir * ln * 0.55 + Vector3.UP * rng.randf_range(0.0, 0.5)
		var tip := mid + dir * ln * 0.45 + Vector3.UP * rng.randf_range(0.3, 1.0)
		if lod < 2:
			_tube(st, Vector3(0, y0, 0), mid, 0.09, 0.06, 4 if lod == 0 else 3)
			_tube(st, mid, tip, 0.06, 0.03, 4 if lod == 0 else 3)
		var sh := lerpf(0.78, 1.05, f)
		_puff(sb, tip, rng.randf_range(1.15, 1.5) * [1.0, 1.15, 1.25][lod], 0.55, cc, sh * 1.05, rng)
		_puff(sb, mid + Vector3.UP * 0.35, rng.randf_range(0.95, 1.3) * [1.0, 1.15, 1.25][lod], 0.5, cc, sh * 0.8, rng)
		if lod == 0:
			var off := Vector3(-dir.z, 0, dir.x)
			for s: float in [-1.0, 1.0]:
				_puff(sb, mid.lerp(tip, 0.6) + off * s * rng.randf_range(0.7, 1.2) + Vector3.UP * rng.randf_range(0.0, 0.5), rng.randf_range(0.8, 1.15), 0.5, cc, sh * 0.95, rng)
	_puff(sb, Vector3(0, H * 0.98, 0), 1.3, 0.6, cc, 1.08, rng)
	if lod == 0:
		for i in 4: # kahle Aststümpfe am Stamm
			var aa := rng.randf() * TAU
			var y := rng.randf_range(H * 0.25, H * 0.55)
			_tube(st, Vector3(0, y, 0), Vector3(cos(aa) * 0.9, y + 0.15, sin(aa) * 0.9), 0.04, 0.012, 3)
	st.generate_tangents()
	var mesh := st.commit()
	sb.commit(mesh)
	return mesh

## Laubkrone: Blattbüschel auf einer unruhigen Ellipsoid-Schale um c (rx waagerecht, ry senkrecht)
static func _leaf_crown(sb: SurfaceTool, c: Vector3, rx: float, ry: float, count: int, size: float, rng: RandomNumberGenerator) -> void:
	for i in count:
		var k := (i + 0.5) / count
		var ph := acos(1.0 - 2.0 * k)
		var th := PI * (1.0 + sqrt(5.0)) * i + rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(th) * sin(ph), cos(ph), sin(th) * sin(ph))
		var lump := 0.82 + 0.2 * sin(d.x * 4.1 + d.z * 3.3 + rx) + rng.randf_range(-0.22, 0.12) # Krone mit Buchten und Lücken
		var p := c + Vector3(d.x * rx, d.y * ry, d.z * rx) * lump
		if d.y < -0.35:
			p.y += ry * 0.25 # Unterseite flacher
		var sh := lerpf(0.55, 1.1, clampf(d.y * 0.5 + 0.55, 0.0, 1.0)) * lerpf(0.75, 1.0, clampf(lump, 0.0, 1.0))
		_puff(sb, p, size * rng.randf_range(0.8, 1.2), 0.8, c, sh, rng, 3)

## Laubbaum: krummer Stamm, sichtbare Äste, lockere Krone (Farbe je Instanz, forest.gd LEAF)
static func oak(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 10.5, 0.55, 0.16, [8, 5, 4][lod], [6, 2, 1][lod], rng, 0.9)
	var c := Vector3(0, 10.8, 0)
	for b: int in range([7, 4, 0][lod]):
		var a := TAU * float(b) / 7.0 * 2.0 + rng.randf_range(-0.3, 0.3)
		var from := Vector3(0, rng.randf_range(4.2, 8.0), 0)
		var mid := from + Vector3(cos(a) * 1.8, rng.randf_range(1.0, 2.0), sin(a) * 1.8)
		var to := mid + Vector3(cos(a + 0.4) * 1.6, rng.randf_range(0.8, 2.0), sin(a + 0.4) * 1.6)
		_tube(st, from, mid, 0.2, 0.12, 5)
		_tube(st, mid, to, 0.12, 0.04, 4)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	_leaf_crown(sb, c, 4.4, 3.7, [64, 34, 22][lod], [1.35, 1.8, 2.2][lod], rng)
	if lod == 0:
		_leaf_crown(sb, c, 2.4, 2.0, 14, 1.3, rng)
	sb.commit(mesh)
	return mesh

## Birke: schlanker, heller Stamm (eigene Rinde, forest.gd), schmale, luftige Krone
static func birch(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 15.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, H, 0.2, 0.03, [7, 5, 4][lod], [6, 2, 1][lod], rng, 0.6)
	var c := Vector3(0, H * 0.7, 0)
	for b: int in range([8, 4, 0][lod]):
		var a := b * 2.4 + rng.randf_range(-0.3, 0.3)
		var y := lerpf(H * 0.38, H * 0.85, float(b) / 8.0)
		var r := lerpf(1.9, 0.7, float(b) / 8.0)
		_tube(st, Vector3(0, y, 0), Vector3(cos(a) * r, y + r * 1.1, sin(a) * r), 0.05, 0.015, 3)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	_leaf_crown(sb, c, 2.1, 4.6, [44, 24, 16][lod], [0.95, 1.3, 1.6][lod], rng)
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

# ---------------- Kronentexturen (klein, mit ausgestanztem Rand; Helligkeit, Farbe kommt aus Material/Instanz) ----------------
static func _px(img: Image, x: int, y: int, v: float) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, Color(v, v, v, 1.0))

static func _clear_image(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.55, 0.55, 0.55, 0.0))
	return img

## Fichtenzweig 128×128: obere Hälfte von oben (Mittelzweig, schräge Seitenzweige), untere Hälfte Hängezweige
static func fir_image() -> Image:
	var img := _clear_image(128, 128)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for x in range(0, 124):
		var u := x / 124.0
		for w in range(-1, 2):
			_px(img, x, 32 + w, 0.32 + 0.1 * u)
	for i in 30:
		var x0 := i * 4 + rng.randi_range(0, 1)
		var u := x0 / 124.0
		var prof := minf(1.0, u * 3.4 + 0.25) * pow(1.0 - u, 0.6)
		for s in [-1, 1]:
			var ln := 30.0 * prof * rng.randf_range(0.72, 1.05) + 2.0
			var y := 0.0
			var x := float(x0)
			while y < ln:
				var k := y / ln
				var v := lerpf(0.42, 0.95, k) + rng.randf_range(-0.09, 0.09)
				var thick := 2 if k < 0.75 else 1
				for t in range(-thick, thick + 1):
					if rng.randf() < 0.86:
						_px(img, int(x) + t, 32 + s * int(y), clampf(v - absf(t) * 0.09, 0.0, 1.0))
				y += 1.0
				x += 0.55
	for x in range(0, 126):
		_px(img, x, 67, 0.3)
		_px(img, x, 68, 0.36)
	for i in 42:
		var x0 := i * 3 + rng.randi_range(0, 1)
		var u := x0 / 126.0
		var ln := 56.0 * minf(1.0, u * 3.0 + 0.3) * pow(1.0 - u, 0.45) * rng.randf_range(0.45, 1.0) + 3.0
		var x := float(x0)
		for j in int(ln):
			var k := j / ln
			var v := lerpf(0.5, 0.86, k) + rng.randf_range(-0.09, 0.09)
			_px(img, int(x), 68 + j, v)
			if rng.randf() < 0.75 * (1.0 - k * 0.6):
				_px(img, int(x) + 1, 68 + j, v * 0.85)
			if rng.randf() < 0.4 * (1.0 - k):
				_px(img, int(x) - 1, 68 + j, v * 0.75)
			x += 0.12
	_lift(img)
	img.generate_mipmaps()
	return img

## Nadelbüschel der Kiefer 64×64: viele kurze Strahlen um mehrere Zentren
static func pine_image() -> Image:
	var img := _clear_image(64, 64)
	var rng := RandomNumberGenerator.new()
	rng.seed = 78
	for c in 17:
		var a := rng.randf() * TAU
		var r := 19.0 * sqrt(rng.randf())
		var cx := 32.0 + cos(a) * r
		var cy := 32.0 + sin(a) * r * 0.9
		for i in 26:
			var b := rng.randf() * TAU
			var ln := rng.randf_range(5.0, 11.0)
			for j in int(ln):
				var v := lerpf(0.45, 0.98, j / ln) * lerpf(1.05, 0.75, cy / 64.0)
				_px(img, clampi(int(cx + cos(b) * j), 1, 62), clampi(int(cy + sin(b) * j), 1, 62), v)
	_lift(img)
	img.generate_mipmaps()
	return img

## Laubbüschel 64×64: einzelne Blätter (3–4 Pixel) mit Lücken, oben heller
static func leaf_image() -> Image:
	var img := _clear_image(64, 64)
	var rng := RandomNumberGenerator.new()
	rng.seed = 79
	for i in 150:
		var a := rng.randf() * TAU
		var r := 27.0 * pow(rng.randf(), 0.6)
		var cx := 32.0 + cos(a) * r
		var cy := 32.0 + sin(a) * r
		var v := rng.randf_range(0.5, 0.95) * lerpf(1.08, 0.72, cy / 64.0)
		var rx := rng.randf_range(1.6, 3.2)
		var ry := rng.randf_range(1.2, 2.2)
		for y in range(-3, 4):
			for x in range(-3, 4):
				var e := (x / rx) * (x / rx) + (y / ry) * (y / ry)
				if e < 1.0:
					_px(img, clampi(int(cx) + x, 1, 62), clampi(int(cy) + y, 1, 62), v * (0.8 if y > 0 else 1.0))
	_lift(img)
	img.generate_mipmaps()
	return img

## Helligkeit anheben (sRGB-Textur wird im Shader linear: dunkle Werte würden fast schwarz), Kontrast bleibt lesbar
static func _lift(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var v := 0.4 + 0.6 * c.r
			img.set_pixel(x, y, Color(v, v, v, c.a))
