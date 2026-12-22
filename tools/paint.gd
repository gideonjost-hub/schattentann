extends SceneTree
## Rendert die Fernansichten der Bäume (dieselben Meshes und Fotos wie nah) von der Seite.
## Aufruf: Godot --path . --script res://tools/paint.gd   (schreibt nach assets/textures/painted/), danach --headless --import
## Aufgenommen wird die reine Fotofarbe; Tönung, Laubfarbe je Instanz und Licht kommen im Spiel dazu (forest.gd).

const OUT := "res://assets/textures/painted/"
var vp: SubViewport
var holder: MeshInstance3D
var cam: Camera3D
var jobs: Array = [] # [name, mesh, Seitenverhältnis, Rindenbild, Kronentextur]
var wait := 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_setup_vp()
	var needle := _img("nadel.webp")
	var leaf := _img("laub.webp")
	var barks := ["r_fichte_d.jpg", "r_fichte_d.jpg", "r_fichte_d.jpg", "r_kiefer_d.jpg", "r_kiefer_d.jpg", "r_buche_d.jpg", "", "r_eiche_d.jpg"]
	for i in TreeGen.FAR_IMG.size():
		jobs.append([TreeGen.FAR_IMG[i], TreeGen.tree_mesh(i, 0), TreeGen.FAR_ASPECT[i], TreeGen.birch_bark_image() if barks[i] == "" else _img(barks[i]), leaf if i >= 5 else needle])

func _img(f: String) -> Image:
	var im := Image.load_from_file(ProjectSettings.globalize_path("res://assets/textures/natur/" + f))
	im.generate_mipmaps()
	return im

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
	var aspect: float = j[2]
	vp.size = Vector2i(int(512 * aspect), 512)
	cam.position = Vector3(0, TreeGen.IMP_H * 0.5, 60)
	holder.mesh = mesh
	var bark := _flat(j[3], 0.0)
	bark.set_shader_parameter("tint", Vector3(0.7, 0.68, 0.66))
	holder.set_surface_override_material(0, bark)
	holder.set_surface_override_material(1, _flat(j[4], 0.35)) # Fotofarbe pur; Tönung und Instanzfarbe rechnet das Spiel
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
