extends RefCounted
## Prozedurale Ego-Hände (Ersatz für hands.js): Handfläche, 4 Finger à 3 Glieder, Daumen à 2 Glieder.
## Lokales System: Handgelenk im Ursprung, Finger zeigen nach −Z, Daumen nach +Y,
## Handfläche zeigt nach −X·side (side = +1 rechts, −1 links), Finger krümmen sich zur Handfläche hin.

const FINGERS := [ # y-Versatz, Gliedlängen, Dicke
	[0.027, [0.04, 0.026, 0.021], 0.0098],
	[0.009, [0.045, 0.029, 0.022], 0.0102],
	[-0.009, [0.042, 0.027, 0.021], 0.0097],
	[-0.026, [0.034, 0.022, 0.018], 0.0088],
]

static var _skin: StandardMaterial3D
static var _sleeve: StandardMaterial3D
static var _cuff: StandardMaterial3D

static func skin() -> StandardMaterial3D:
	if _skin == null:
		_skin = StandardMaterial3D.new()
		_skin.albedo_color = Color(0.72, 0.53, 0.43)
		_skin.roughness = 0.65
		_skin.rim_enabled = true
		_skin.rim = 0.25
		_sleeve = StandardMaterial3D.new()
		_sleeve.albedo_color = Color(0.24, 0.3, 0.16) # kräftiger grün: die Lichtseite kippte sonst ins Olivgrau der Palette
		_sleeve.albedo_texture = _sleeve_tex() # Stoff mit Knitterfalten (vorher ein glatter Zylinder)
		_sleeve.roughness = 0.95
		_cuff = StandardMaterial3D.new()
		_cuff.albedo_color = Color(0.15, 0.16, 0.12)
		_cuff.roughness = 0.95
	return _skin

static func sleeve() -> StandardMaterial3D:
	skin()
	return _sleeve

## Jackenstoff: grobe Pixel, leicht fleckig, quer laufende Knitterfalten und eine Naht (u = rundherum, v = längs)
static func _sleeve_tex() -> ImageTexture:
	var img := Image.create(16, 32, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for y in 32:
		for x in 16:
			var v := rng.randf_range(0.8, 0.95)
			for c in [[7.0, 0.0], [15.0, 2.0], [24.0, 5.0]]: # Falten: dunkle Rinne, darüber heller Grat
				var fy: float = c[0] + sin((x + c[1]) * TAU / 16.0) * 1.5
				if absf(y - fy) < 1.3:
					v *= 0.5
				elif absf(y - (fy - 2.0)) < 0.8:
					v = minf(1.0, v * 1.08)
			if x == 12: # Naht
				v *= 0.72
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _caps(r: float, len: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = len + r * 2.0
	c.radial_segments = 8
	c.rings = 2
	return c

static func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

## Fingerkette: Gelenke drehen um Y (Richtung Handfläche)
static func _chain(parent: Node3D, base: Vector3, lens: Array, r: float, side: float, curl: float, spread: float) -> void:
	var piv := Node3D.new()
	parent.add_child(piv)
	piv.position = base
	piv.rotation.y = side * curl * 0.75
	piv.rotation.x = spread
	var k := [0.75, 1.15, 0.85]
	for i in lens.size():
		var l: float = lens[i]
		_mi(piv, _caps(r * (1.0 - i * 0.08), l), skin(), Vector3(0, 0, -l * 0.5), Vector3(PI / 2, 0, 0))
		var nxt := Node3D.new()
		piv.add_child(nxt)
		nxt.position = Vector3(0, 0, -l)
		if i + 1 < lens.size():
			nxt.rotation.y = side * curl * k[i + 1]
		piv = nxt

static func make(side: float, curl: float, thumb: float) -> Node3D:
	var h := Node3D.new()
	# Handfläche (flach, leicht gewölbt) + Handballen
	var palm := BoxMesh.new()
	palm.size = Vector3(0.026, 0.074, 0.082)
	_mi(h, palm, skin(), Vector3(0, 0, -0.045))
	var ball := SphereMesh.new()
	ball.radius = 0.02
	ball.height = 0.04
	ball.radial_segments = 8
	ball.rings = 4
	_mi(h, ball, skin(), Vector3(-0.006 * side, 0.022, -0.02), Vector3.ZERO, Vector3(0.8, 1.0, 1.3))
	_mi(h, ball, skin(), Vector3(0, -0.018, -0.012), Vector3.ZERO, Vector3(0.75, 1.1, 1.0))
	# Knöchel
	for f in FINGERS:
		_mi(h, ball, skin(), Vector3(0.002 * side, f[0], -0.084), Vector3.ZERO, Vector3(0.55, 0.5, 0.5))
	for f in FINGERS:
		_chain(h, Vector3(0, f[0], -0.086), f[1], f[2], side, curl, -f[0] * 1.2)
	# Daumen: setzt an der Handfläche an, zeigt nach vorn-oben
	var tb := Node3D.new()
	h.add_child(tb)
	tb.position = Vector3(-0.008 * side, 0.03, -0.028)
	tb.rotation = Vector3(0.75, side * (0.35 + thumb * 0.5), 0)
	_chain(tb, Vector3.ZERO, [0.036, 0.03], 0.0115, side, thumb, 0.0)
	# Handgelenk
	_mi(h, _caps(0.024, 0.03), skin(), Vector3(0, 0, 0.012), Vector3(PI / 2, 0, 0), Vector3(0.8, 1.0, 1.0))
	return h

## Unterarm mit Ärmel: als Kind der Kamera, wird pro Bild vom Handgelenk zum Ellbogen ausgerichtet
static func make_arm() -> Node3D:
	var a := Node3D.new()
	var sl := CylinderMesh.new()
	sl.top_radius = 0.036
	sl.bottom_radius = 0.05
	sl.height = 0.5
	sl.radial_segments = 10
	_mi(a, sl, sleeve(), Vector3(0, 0.25 + 0.05, 0))
	var cuff := CylinderMesh.new()
	cuff.top_radius = 0.034
	cuff.bottom_radius = 0.037
	cuff.height = 0.035
	cuff.radial_segments = 10
	skin()
	_mi(a, cuff, _cuff, Vector3(0, 0.06, 0))
	_mi(a, _caps(0.024, 0.04), skin(), Vector3(0, 0.025, 0), Vector3.ZERO, Vector3(0.9, 1.0, 0.75))
	return a
