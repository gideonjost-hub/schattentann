extends SceneTree
## Malt die Baumtexturen im Pinselstil und rendert daraus die Fernansichten.
## Aufruf: Godot --path . --script res://tools/paint.gd   (schreibt nach assets/textures/painted/)
## Erst werden Zweig-/Laubtexturen getupft, danach die nahen Baum-Meshes damit von der Seite aufgenommen.

const OUT := "res://assets/textures/painted/"
var brushes := {}
var vp: SubViewport
var holder: MeshInstance3D
var cam: Camera3D
var jobs: Array = []
var wait := 0
var tex := {}

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	tex["fir"] = _branch(7, ["#0e2113", "#13281a"], ["#2c5530", "#35643a", "#3f7042", "#28502c", "#456e36"], ["#74a058", "#86ad5c"])
	tex["pine"] = _branch(11, ["#172812", "#1d3116"], ["#3d6a2e", "#4a7634", "#557d36", "#3a5f28"], ["#8fae5a", "#a0bb68"])
	tex["leaf"] = _leaves(5)
	for k in tex:
		(tex[k] as Image).save_png(OUT + k + ".png")
	_setup_vp()
	for i in 3:
		jobs.append(["far_fir_%d" % i, TreeGen.fir(0, 100 + i), "fir", 0.6])
	for i in 2:
		jobs.append(["far_pine_%d" % i, TreeGen.pine(0, 200 + i), "pine", 0.6])
	jobs.append(["far_oak", TreeGen.oak(0, 300), "leaf", 0.8])

## Pinseltupfer: weicher runder Fleck (Rand für das Alpha-Ausstanzen), je Farbe/Größe zwischengespeichert
func _brush(col: Color, r: int) -> Image:
	var key := "%s_%d" % [col.to_html(), r]
	if brushes.has(key):
		return brushes[key]
	var s := r * 2 + 1
	var b := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var d := Vector2(x - r, y - r).length() / (r + 0.5)
			b.set_pixel(x, y, Color(col.r, col.g, col.b, clampf((1.0 - d) * 3.0, 0.0, 1.0)))
	brushes[key] = b
	return b

func _dab(img: Image, p: Vector2, col: Color, r: int) -> void:
	var b := _brush(col, r)
	img.blend_rect(b, Rect2i(0, 0, b.get_width(), b.get_height()), Vector2i(int(p.x) - r, int(p.y) - r))

## Strich aus n Tupfern, zum Ende dünner
func _stroke(img: Image, p: Vector2, dir: Vector2, col: Color, r: int, n: int) -> void:
	for i in n:
		_dab(img, p + dir * (i * r * 1.1), col, maxi(1, r - i / 2))

## Zweigkarte (u = Länge vom Stamm zur Spitze, v = quer): dunkle Masse, darüber Grüntöne, helle Spitzen
func _branch(seed_v: int, darks: Array, mids: Array, lights: Array) -> Image:
	var W := 512
	var H := 256
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var fill := Color(mids[0])
	img.fill(Color(fill.r, fill.g, fill.b, 0.0))
	var twigs := []
	for i in 17:
		var f := float(i) / 17.0
		for sd in [-1.0, 1.0]:
			var x0 := 14.0 + f * 440.0 + rng.randf_range(-6, 6)
			var ln := lerpf(118.0, 34.0, f) * rng.randf_range(0.85, 1.1)
			var ang: float = sd * rng.randf_range(0.6, 0.9)
			twigs.append([Vector2(x0, H * 0.5), Vector2(cos(ang), sin(ang)), ln])
	# 1) dunkle Masse (Tiefe zwischen den Zweigen)
	for x in range(8, 490, 5):
		_dab(img, Vector2(x, H * 0.5 + rng.randf_range(-3, 3)), Color(darks[0]), int(lerpf(12, 6, x / 490.0)))
	for t in twigs:
		var ln: float = t[2]
		for s in range(0, int(ln), 5):
			var k := s / ln
			var p: Vector2 = t[0] + t[1] * s + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
			_dab(img, p, Color(darks[rng.randi() % darks.size()]), int(lerpf(10, 5, k)))
	# 2) Grüntöne als kurze Pinselstriche schräg nach vorn, zur Spitze kleiner
	for t in twigs:
		var ln: float = t[2]
		var dir: Vector2 = t[1]
		for s in range(4, int(ln), 7):
			var k := s / ln
			for sd in [-1.0, 1.0]:
				var p: Vector2 = t[0] + dir * s + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
				_stroke(img, p, dir.rotated(sd * rng.randf_range(0.5, 0.9)), Color(mids[rng.randi() % mids.size()]), int(lerpf(5, 3, k)), rng.randi_range(3, 5))
	# 3) helle Striche an den Zweigspitzen (Sonne auf frischen Trieben)
	for t in twigs:
		var ln: float = t[2]
		var dir: Vector2 = t[1]
		for s in range(int(ln * 0.4), int(ln), 8):
			if rng.randf() < 0.6:
				var p: Vector2 = t[0] + dir * s + Vector2(rng.randf_range(-3, 3), rng.randf_range(-4, 1))
				_stroke(img, p, dir.rotated(rng.randf_range(-0.6, 0.6)), Color(lights[rng.randi() % lights.size()]), rng.randi_range(2, 3), 3)
	img.generate_mipmaps()
	return img

## Blattbüschel in Grautönen (Herbstfarbe kommt je Instanz): dunkler Kern, helle Tupfer oben
func _leaves(seed_v: int) -> Image:
	var S := 256
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.7, 0.7, 0.7, 0.0))
	var c := Vector2(S * 0.5, S * 0.5)
	for i in 70:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 72.0
		var v := rng.randf_range(0.2, 0.28)
		_dab(img, c + Vector2(cos(a), sin(a)) * r, Color(v, v * 0.97, v * 0.9), rng.randi_range(9, 14))
	for i in 260:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 104.0
		var p := c + Vector2(cos(a), sin(a)) * r
		var top := clampf(1.0 - p.y / S, 0.0, 1.0)
		var v := rng.randf_range(0.36, 0.52) + top * 0.14
		_dab(img, p, Color(v, v * rng.randf_range(0.94, 1.0), v * 0.86), rng.randi_range(5, 9))
	img.generate_mipmaps()
	return img

func _setup_vp() -> void:
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_8X
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	holder = MeshInstance3D.new()
	vp.add_child(holder)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = TreeGen.IMP_H
	cam.near = 0.1
	cam.far = 200.0
	vp.add_child(cam)
	cam.current = true

func _flat(img: Image, cut: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float cut = 0.4;
uniform vec3 tint = vec3(1.0);
varying vec3 vc;
void vertex() { vc = COLOR.rgb; }
void fragment() {
	vec4 t = texture(tex, UV);
	if (t.a < cut) { discard; }
	ALBEDO = t.rgb * vc * tint;
}"""
	m.shader = sh
	m.set_shader_parameter("tex", ImageTexture.create_from_image(img))
	m.set_shader_parameter("cut", cut)
	return m

var cur := ""
func _process(_d: float) -> bool:
	if wait > 0:
		wait -= 1
		if wait == 0:
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			_fill_clear(img)
			img.save_png(OUT + cur + ".png")
			print("gespeichert ", cur)
		return false
	if jobs.is_empty():
		return true
	var j: Array = jobs.pop_front()
	cur = j[0]
	var mesh: ArrayMesh = j[1]
	var aspect: float = j[3]
	vp.size = Vector2i(int(512 * aspect), 512)
	cam.position = Vector3(0, TreeGen.IMP_H * 0.5, 60)
	holder.mesh = mesh
	var bark := _flat(Image.load_from_file(ProjectSettings.globalize_path("res://assets/textures/pine_bark/pine_bark_Diffuse_1k.jpg")), 0.0)
	bark.set_shader_parameter("tint", Vector3(0.45, 0.4, 0.36))
	holder.set_surface_override_material(0, bark)
	var leaf := _flat(tex[j[2]], 0.4)
	if j[2] == "leaf":
		leaf.set_shader_parameter("tint", Vector3(1.0, 1.0, 1.0))
	holder.set_surface_override_material(1, leaf)
	wait = 8
	return false

## durchsichtige Pixel mit der Mittelfarbe füllen (keine dunklen Säume in den Mipmaps)
func _fill_clear(img: Image) -> void:
	var sum := Vector3.ZERO
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				sum += Vector3(c.r, c.g, c.b)
				n += 1
	var avg := sum / maxf(1.0, n)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				img.set_pixel(x, y, Color(avg.x, avg.y, avg.z, 0.0))
