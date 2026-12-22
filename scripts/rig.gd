extends Skeleton3D
## Hängt ein gebackenes Mesh (assets/models, tools/bake_models.gd) an vorhandene Gelenk-Knoten: Die Animation dreht weiter
## die Node3D-Gelenke, sync() überträgt sie auf die Knochen (ohne Hierarchie, Lage relativ zum Rig).

var joints: Array = []

## rest = Lage der Gelenke beim Backen (relativ zum Rig)
static func make(parent: Node3D, joints_: Array, rest: Array) -> Skeleton3D:
	var r: Skeleton3D = load("res://scripts/rig.gd").new()
	r.joints = joints_
	for i in joints_.size():
		r.add_bone("b%d" % i)
		r.set_bone_rest(i, rest[i])
	parent.add_child(r)
	return r

func add_mesh(mesh: Mesh, mats: Array, rest: Array) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var sk := Skin.new()
	for i in rest.size():
		sk.add_bind(i, (rest[i] as Transform3D).affine_inverse())
	add_child(mi)
	mi.skin = sk
	mi.skeleton = NodePath("..")
	for i in mats.size():
		mi.set_surface_override_material(i, mats[i])
	return mi

func sync() -> void:
	var inv := global_transform.affine_inverse()
	for i in joints.size():
		set_bone_pose(i, inv * (joints[i] as Node3D).global_transform)
