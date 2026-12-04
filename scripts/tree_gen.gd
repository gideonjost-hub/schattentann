class_name TreeGen
## Baum-Meshes per Code: Stamm (Foto-Rinde) + Zweigkarten (gezeichnete Nadeltextur).
## Fläche 0 = Stamm, Fläche 1 = Nadeln. lod 0 = nah (viele Karten), 1 = fern (wenige große Karten).

## Nadelzweig-Textur: Mittelrippe + Seitenzweige + Nadeln, Alpha. Einmal gezeichnet.
static func needle_texture(pine := false) -> ImageTexture:
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base := Color(0.09, 0.24, 0.08) if not pine else Color(0.14, 0.29, 0.08)
	img.fill(Color(base.r, base.g, base.b, 0.0)) # helle Füllung gegen dunkle Säume
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if not pine else 11
	# Seitenzweige von der Mittelrippe (y = h/2), nach außen kürzer
	var twigs := 14
	for i in twigs:
		var x0 := 10.0 + i * (w - 30.0) / twigs
		var len := lerpf(52.0, 18.0, float(i) / twigs) * rng.randf_range(0.8, 1.15)
		for side in [-1.0, 1.0]:
			var ang: float = side * rng.randf_range(0.45, 0.8)
			var p := Vector2(x0, h * 0.5)
			var dir := Vector2(cos(ang), sin(ang))
			var steps := int(len)
			for s in steps:
				p += dir
				dir = dir.rotated(side * 0.004)
				_dot(img, p, Color(0.2, 0.15, 0.1, 1.0), 0)
				# Nadeln
				if s % 2 == 0:
					for ns in [-1.0, 1.0]:
						var nd: Vector2 = dir.rotated(ns * rng.randf_range(0.7, 1.2))
						var nl := rng.randf_range(4.0, 8.0) * (1.0 - float(s) / steps * 0.4)
						var c := base.lerp(Color(0.2, 0.44, 0.12) if not pine else Color(0.3, 0.48, 0.12), rng.randf() * 0.6)
						for k in int(nl):
							_dot(img, p + nd * k, Color(c.r, c.g, c.b, 1.0), 0)
	# Mittelrippe
	for x in range(2, w - 6):
		_dot(img, Vector2(x, h * 0.5), Color(0.22, 0.16, 0.1, 1.0), 1)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _dot(img: Image, p: Vector2, c: Color, r: int) -> void:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := int(p.x) + dx
			var y := int(p.y) + dy
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, c)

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

## Zweigkarte: von base nach außen (Richtung dir), Breite w, hängt durch (droop). Normalen kugelförmig vom Kronenzentrum.
## grad: innen (am Stamm) dunkler als an der Spitze – gemalte Tiefe in der Krone.
static func _card(st: SurfaceTool, base: Vector3, dir: Vector3, length: float, w: float, droop: float, roll: float, center: Vector3, shade: float, segs := 3, grad := 0.45) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	side = side.rotated(dir, roll)
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for s in segs + 1:
		var f := float(s) / segs
		var p := base + dir * length * f + Vector3.DOWN * droop * f * f
		var ww := w * (0.55 + 0.45 * sin(f * PI * 0.9 + 0.2))
		var l := p - side * ww * 0.5
		var r := p + side * ww * 0.5
		if s > 0:
			var f0 := float(s - 1) / segs
			var sa := shade * lerpf(1.0 - grad, 1.0 + grad * 0.1, f0)
			var sb := shade * lerpf(1.0 - grad, 1.0 + grad * 0.1, f)
			var c0 := Color(sa, sa, sa, 1.0)
			var c1 := Color(sb, sb, sb, 1.0)
			var nl0 := (prev_l - center).normalized().lerp(Vector3.UP, 0.35).normalized()
			var nr0 := (prev_r - center).normalized().lerp(Vector3.UP, 0.35).normalized()
			var nl1 := (l - center).normalized().lerp(Vector3.UP, 0.35).normalized()
			var nr1 := (r - center).normalized().lerp(Vector3.UP, 0.35).normalized()
			_v(st, prev_l, nl0, Vector2(f0, 0.0), c0); _v(st, l, nl1, Vector2(f, 0.0), c1); _v(st, prev_r, nr0, Vector2(f0, 1.0), c0)
			_v(st, prev_r, nr0, Vector2(f0, 1.0), c0); _v(st, l, nl1, Vector2(f, 0.0), c1); _v(st, r, nr1, Vector2(f, 1.0), c1)
		prev_l = l
		prev_r = r

## Fichte: Krone von 15 % bis Spitze, Quirle mit hängenden Zweigen. Höhe ~1 (Instanz skaliert).
static func fir(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 20.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, H, 0.36, 0.04, [8, 5, 4][lod], [6, 2, 1][lod], rng)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown0 := H * 0.14
	var whorls: int = [22, 9, 6][lod]
	for wi in whorls:
		var f := float(wi) / whorls
		var y := lerpf(crown0, H * 0.985, f)
		var reach := lerpf(5.3, 0.4, pow(f, 0.8)) * rng.randf_range(0.85, 1.1)
		var n: int = ([7, 6, 4][lod] if f < 0.85 else 4) if lod < 2 else 4
		var a0 := rng.randf() * TAU
		var center := Vector3(0, y - reach * 0.5, 0)
		for b in n:
			var a := a0 + TAU * b / n + rng.randf_range(-0.25, 0.25)
			var dir := Vector3(cos(a), rng.randf_range(-0.05, 0.12), sin(a)).normalized()
			var shade := lerpf(0.55, 1.0, f) * rng.randf_range(0.85, 1.05)
			if lod == 0:
				var rl := rng.randf_range(-0.2, 0.2)
				_card(sb, Vector3(0, y, 0) + dir * 0.1, dir, reach, reach * 0.7, reach * 0.35, rl + 0.6, center, shade, 2)
				_card(sb, Vector3(0, y, 0) + dir * 0.1, dir, reach * 0.95, reach * 0.7, reach * 0.4, rl - 0.6, center, shade * 0.9, 2)
			elif lod == 2:
				_card(sb, Vector3(0, y, 0), dir, reach * 1.3, reach * 2.8, reach * 0.5, 0.0, center, shade, 1)
			else:
				_card(sb, Vector3(0, y, 0), dir, reach * 1.15, reach * 1.5, reach * 0.45, 0.7, center, shade, 1)
				_card(sb, Vector3(0, y, 0), dir, reach * 1.1, reach * 1.5, reach * 0.5, -0.7, center, shade * 0.9, 1)
	# Spitze
	_card(sb, Vector3(0, H * 0.94, 0), Vector3(0.05, 1, 0).normalized(), H * 0.07, 0.6, 0.0, 0.0, Vector3(0, H * 0.9, 0), 1.0)
	_card(sb, Vector3(0, H * 0.94, 0), Vector3(0.05, 1, 0).normalized(), H * 0.07, 0.6, 0.0, PI * 0.5, Vector3(0, H * 0.9, 0), 1.0)
	sb.commit(mesh)
	return mesh

## Kiefer: langer kahler Stamm, lockere Krone im oberen Drittel aus Büscheln
static func pine(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var H := 20.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, H * 0.97, 0.3 if lod == 0 else 0.24, 0.07, [8, 5, 4][lod], [6, 2, 1][lod], rng)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tufts: int = [26, 12, 8][lod]
	for i in tufts:
		var f := rng.randf()
		var y := lerpf(H * (0.62 if lod == 0 else 0.57), H * 0.98, f)
		var a := rng.randf() * TAU
		var r := lerpf(3.2, 0.6, f) * rng.randf_range(0.5, 1.0)
		var c := Vector3(cos(a) * r, y, sin(a) * r)
		var center := Vector3(0, H * 0.8, 0)
		var k: int = [5, 4, 3][lod]
		var size := rng.randf_range(1.6, 2.4) * (1.0 if lod == 0 else (1.8 if lod == 1 else 2.1))
		for j in k:
			var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 0.6), rng.randf_range(-1, 1)).normalized()
			_card(sb, c - d * size * 0.4, d, size, size * 0.8, size * 0.15, rng.randf_range(-1.0, 1.0), center, rng.randf_range(0.75, 1.05), 2 if lod == 0 else 1)
	sb.commit(mesh)
	return mesh

## Laubbaum: kurzer Stamm mit Ästen, runde Krone aus großen Blattbüscheln (Herbstfarbe je Instanz).
static func oak(lod: int, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 9.5, 0.5, 0.2, [8, 5, 4][lod], [5, 2, 1][lod], rng)
	var c := Vector3(0, 11.0, 0)
	for b in [5, 3, 0][lod]:
		var a := TAU * float(b) / 5.0 + rng.randf_range(-0.3, 0.3)
		var from := Vector3(0, rng.randf_range(5.5, 8.5), 0)
		var to := c + Vector3(cos(a) * 2.6, rng.randf_range(-0.8, 1.5), sin(a) * 2.6)
		_tube(st, from, to, 0.17, 0.05, 5)
	st.generate_tangents()
	var mesh := st.commit()
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = [70, 26, 14][lod]
	for i in n:
		var a := rng.randf() * TAU
		var u := rng.randf_range(-1.0, 1.0)
		var r := pow(rng.randf(), 0.33)
		var rr := sqrt(1.0 - u * u)
		var p := c + Vector3(cos(a) * rr * r * 5.2, u * r * 3.8, sin(a) * rr * r * 5.2)
		var size: float = [rng.randf_range(3.4, 4.8), rng.randf_range(5.0, 6.4), rng.randf_range(6.5, 8.0)][lod]
		var nrm := (p - c).normalized().lerp(Vector3.UP, 0.25).normalized()
		var shade := lerpf(0.62, 1.08, clampf((p.y - c.y + 3.8) / 7.6, 0.0, 1.0)) * rng.randf_range(0.9, 1.08)
		_quad(sb, p, nrm, size, rng.randf() * TAU, c, shade)
	sb.commit(mesh)
	return mesh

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

## Blattbüschel: Fläche um p, zeigt nach nrm (außen), Normalen kugelförmig vom Kronenzentrum
static func _quad(st: SurfaceTool, p: Vector3, nrm: Vector3, size: float, rot: float, center: Vector3, shade: float) -> void:
	var t1 := nrm.cross(Vector3.UP if absf(nrm.y) < 0.95 else Vector3.RIGHT).normalized().rotated(nrm, rot)
	var t2 := nrm.cross(t1).normalized()
	var h := size * 0.5
	var q := [p - t1 * h - t2 * h, p + t1 * h - t2 * h, p - t1 * h + t2 * h, p + t1 * h + t2 * h]
	var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 0)]
	var col := Color(shade, shade, shade, 1.0)
	for k in [0, 2, 1, 1, 2, 3]:
		var v: Vector3 = q[k]
		_v(st, v, (v - center).normalized().lerp(Vector3.UP, 0.3).normalized(), uv[k], col)
