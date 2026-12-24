## Eigene Modelle aus Blender (tools/blender/modelle.py): je Datei ein Bild mit fertig gebackener Farbe
## (Maserung, Rost, Schmutz, Schatten in Fugen) und ein oder mehrere Teile. Ein Teil = ein Mesh, ein Zeichenaufruf.
const DIR := "res://assets/models/eigen/"
static var _mats := {}
static var _parts := {} # "datei/teil" -> Mesh

static func mat(file: String) -> StandardMaterial3D:
	if not _mats.has(file):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(DIR + file + ".png")
		m.roughness = 0.82
		m.metallic_specular = 0.25
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		_mats[file] = m
	return _mats[file]

static func mesh(file: String, part: String) -> Mesh:
	var key := file + "/" + part
	if not _parts.has(key):
		var root: Node = (load(DIR + file + ".glb") as PackedScene).instantiate()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			_parts[file + "/" + String(n.name)] = (n as MeshInstance3D).mesh
		root.free()
	return _parts.get(key)

static func teil(file: String, part: String, parent: Node3D, pos := Vector3.ZERO, rot := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(file, part)
	mi.material_override = mat(file)
	mi.position = pos
	mi.rotation.y = rot
	parent.add_child(mi)
	return mi
