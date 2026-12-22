extends RefCounted
## Ego-Hände: ein Mesh mit Knochen (assets/models/hand.res, tools/bake_models.gd) in Halbfinger-Handschuh, Fingerhaltung fest
## eingestellt. Lokales System: Handgelenk im Ursprung, Finger nach −Z, Daumen nach +Y, Handfläche nach −X·side
## (side = +1 rechts, −1 links = gespiegelt). Unterarm mit Jackenärmel: assets/models/sleeve.res.

const Defs := preload("res://scripts/rig_defs.gd")
const Rig := preload("res://scripts/rig.gd")

static var _mat: StandardMaterial3D

static func mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.75
		_mat.metallic_specular = 0.35
	return _mat

static func make(side: float, curl: float, thumb: float) -> Node3D:
	var h := Node3D.new()
	var flat := Node3D.new() # Ruhelage: gestreckte Hand, wie beim Backen
	var rest := Defs.rest(Defs.hand(flat), flat)
	flat.free()
	var posed := Node3D.new()
	var joints := Defs.hand(posed, curl, thumb)
	var rig: Skeleton3D = Rig.make(h, joints, rest)
	rig.scale.x = side
	for i in joints.size():
		rig.set_bone_pose(i, Defs.rel(joints[i], posed))
	rig.joints = []
	posed.free()
	var mi: MeshInstance3D = rig.add_mesh(preload("res://assets/models/hand.res"), [mat()], rest)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return h

## Unterarm mit Ärmel: als Kind der Kamera, wird pro Bild vom Handgelenk zum Ellbogen (+Y) ausgerichtet
static func make_arm() -> Node3D:
	var a := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = preload("res://assets/models/sleeve.res")
	mi.material_override = mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a.add_child(mi)
	return a
