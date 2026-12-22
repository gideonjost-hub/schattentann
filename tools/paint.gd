extends SceneTree
## Rendert die Fernansichten der Bäume (dieselben Meshes wie nah, mit Pixel-Texturen) von der Seite.
## Aufruf: Godot --path . --script res://tools/paint.gd   (schreibt nach assets/textures/painted/), danach --headless --import
## Fichte/Kiefer werden in Nadelfarbe aufgenommen, Laubbaum/Birke weiß (Laubfarbe je Instanz im Spiel).

const OUT := "res://assets/textures/painted/"
var vp: SubViewport
var holder: MeshInstance3D
var cam: Camera3D
var jobs: Array = [] # [name, mesh, Laubfarbe, Seitenverhältnis, (Rindenbild oder null), Kronentextur]
var wait := 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_setup_vp()
	var g := TreeGen.TEX_GAIN
	var nt := TreeGen.fir_image()
	var pt := TreeGen.pine_image()
	var lt := TreeGen.leaf_image()
	for i in 3:
		jobs.append(["far_fir_%d" % i, TreeGen.fir(0, 100 + i), TreeGen.FIR_COL * g, 0.6, null, nt])
	for i in 2:
		jobs.append(["far_pine_%d" % i, TreeGen.pine(0, 200 + i), TreeGen.PINE_COL * g, 0.6, null, pt])
	jobs.append(["far_oak", TreeGen.oak(0, 300), Color.WHITE, 0.8, null, lt])
	jobs.append(["far_birch", TreeGen.birch(0, 400), Color.WHITE, 0.5, TreeGen.birch_bark_image(), lt])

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
	var bark: ShaderMaterial
	if j.size() > 4 and j[4] != null: # eigene Rinde (Birke)
		bark = _flat(j[4], 0.0)
		bark.set_shader_parameter("tint", Vector3(0.8, 0.8, 0.8))
	else:
		bark = _flat(Image.load_from_file(ProjectSettings.globalize_path("res://assets/textures/pine_bark/pine_bark_Diffuse_1k.jpg")), 0.0)
		bark.set_shader_parameter("tint", Vector3(0.45, 0.4, 0.36))
	holder.set_surface_override_material(0, bark)
	var leaf := _flat(j[5], 0.4) # ausgestanzte Zweigkarten
	# im Spiel wandelt die source_color-Uniform die Farbe nach linear um -> hier genauso, sonst wird die Ferne blass
	var lc: Color = (j[2] as Color).srgb_to_linear()
	leaf.set_shader_parameter("tint", Vector3(lc.r, lc.g, lc.b))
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
