extends Node
## Retro-Stil für alles, was im Code mit StandardMaterial3D gebaut wird (Camp, Bauwagen, Gegenstände, Tiere, Hände):
## Texturen ohne Glättung (grobe Texel wie bei früher 3D-Grafik). Die eigenen Shader (Boden, Rinde, Laub, Wasser)
## machen das selbst (shaders/retro.gdshaderinc).
## Läuft automatisch für jeden neuen MeshInstance3D (node_added); Material/Knoten mit Meta "nostyle" bleiben unberührt.

var _pending: Array[MeshInstance3D] = []
var _done_mats := {}

func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)

func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)

func _on_node_added(n: Node) -> void:
	if n is MeshInstance3D:
		_pending.append(n)

func _process(_dt: float) -> void:
	if _pending.is_empty():
		return
	var list := _pending
	_pending = []
	for mi in list:
		if is_instance_valid(mi) and not mi.has_meta("nostyle"):
			style_mesh(mi)

func style_mesh(mi: MeshInstance3D) -> void:
	var mat := mi.material_override
	if mat is StandardMaterial3D:
		style_mat(mat)
	elif mi.mesh:
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				style_mat(m)

func style_mat(m: StandardMaterial3D) -> void:
	if _done_mats.has(m) or m.has_meta("nostyle"):
		return
	_done_mats[m] = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
