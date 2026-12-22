extends SceneTree
## Formt Biest, Hände und Tiere (scripts/sculpt.gd) um die Gelenke aus scripts/rig_defs.gd und speichert sie nach assets/models/.
## Aufruf: Godot --headless --path . --script res://tools/bake_models.gd [-- <name> …]   (ohne Namen: alle)
## Namen: beast_body beast_ends beast_skull beast_jaw hand sleeve deer0 deer2 wolf0 wolf1 boar0 boar2

const Sculpt := preload("res://scripts/sculpt.gd")
const Defs := preload("res://scripts/rig_defs.gd")
const OUT := "res://assets/models/"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var names := ["beast_body", "beast_ends", "beast_skull", "beast_jaw", "hand", "sleeve", "deer0", "deer2", "wolf0", "wolf1", "boar0", "boar2"]
	var want := OS.get_cmdline_user_args()
	for n: String in names:
		if not want.is_empty() and not n in want:
			continue
		var t := Time.get_ticks_msec()
		if n.begins_with("beast"):
			call("_" + n)
		elif n in ["hand", "sleeve"]:
			call("_" + n)
		else:
			call("_" + n.left(-1), int(n.right(1)))
		print("%s: %d ms" % [n, Time.get_ticks_msec() - t])
	quit()

func _new(joints: Array, root: Node3D, vox: float) -> Sculpt:
	var s := Sculpt.new()
	s.vox = vox
	for t in Defs.rest(joints, root):
		s.bones.append(t)
	return s

## lod: vereinfachte Fassungen für die Ferne
func _save(name: String, surfaces: Array, lod := true) -> void:
	var im := ImporterMesh.new()
	for a in surfaces:
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	if lod:
		im.generate_lods(60.0, 25.0, [])
	var m := im.get_mesh()
	var err := ResourceSaver.save(m, OUT + name + ".res", ResourceSaver.FLAG_COMPRESS)
	print("  %s: %d Ecken, %d Dreiecke%s" % [name, (surfaces[0][Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), (surfaces[0][Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, "" if err == OK else "  FEHLER %d" % err])

# ================ Biest ================
const D1 := Color(0.12, 0.1, 0.09) # Haut im Schatten
const D2 := Color(0.27, 0.235, 0.205) # gespannte Haut, aschig
const D3 := Color(0.38, 0.335, 0.285) # Knochen drückt durch
const BONE := Color(0.7, 0.64, 0.51)
const BONE2 := Color(0.42, 0.34, 0.24)
const CLAW := Color(0.055, 0.045, 0.04)

func _beast_body() -> void:
	var root := Node3D.new()
	var r := Defs.beast(root)
	var s := _new(r["joints"], root, 0.019)
	s.bump = 0.007
	s.bump_f = 9.0
	s.sigma_w = 0.04
	const HIPS := 0
	const SPINE := 1
	const CHEST := 2
	const NECK := 3
	const NECK2 := 4
	# Becken: schmal, Beckenkämme stehen vor
	s.ell(HIPS, Vector3(0, 0.0, 0.02), Vector3(0.2, 0.13, 0.14), D2, {"k": 0.08})
	for x: float in [-1.0, 1.0]:
		s.cap(HIPS, Vector3(x * 0.06, 0.1, 0.1), Vector3(x * 0.2, 0.08, -0.07), 0.03, 0.028, D3, {"k": 0.04})
		s.ell(HIPS, Vector3(x * 0.1, -0.06, 0.11), Vector3(0.1, 0.13, 0.09), D2, {"k": 0.07})
	# Leib: eingefallen, hinten die Wirbelsäule
	s.cap(SPINE, Vector3(0, -0.02, 0.04), Vector3(0, 0.5, 0.05), 0.125, 0.16, D2, {"k": 0.1, "sq": Vector2(1.0, 0.78)})
	s.ell(SPINE, Vector3(0, 0.27, -0.16), Vector3(0.12, 0.2, 0.09), D1, {"op": "sub", "k": 0.1, "w": 0.0})
	# Brustkorb: tief und schmal, Rippen einzeln sichtbar
	s.ell(CHEST, Vector3(0, 0.27, 0.02), Vector3(0.245, 0.36, 0.215), D1.lerp(D2, 0.6), {"k": 0.08})
	for i in 7:
		var y := 0.02 + i * 0.075
		var w := sin(clampf((y + 0.12) / 0.62, 0.0, 1.0) * PI * 0.85 + 0.2)
		for x: float in [-1.0, 1.0]:
			var pts: Array[Vector3] = [Vector3(x * 0.05, y + 0.07, 0.235 * w), Vector3(x * 0.19 * w, y + 0.05, 0.19 * w), Vector3(x * 0.262 * w, y, 0.05), Vector3(x * 0.225 * w, y - 0.05, -0.11 * w), Vector3(x * 0.09, y - 0.075, -0.205 * w)]
			for q in 4:
				s.cap(CHEST, pts[q], pts[q + 1], 0.017, 0.017 if q < 3 else 0.012, D3, {"k": 0.022, "w": 1.2})
	s.cap(CHEST, Vector3(0, 0.5, -0.17), Vector3(0, 0.1, -0.2), 0.03, 0.02, D3, {"k": 0.04})
	# Schultergürtel: hoher Buckel, Schulterblätter, Schlüsselbeine, Brustmuskel
	s.ell(CHEST, Vector3(0, 0.56, 0.12), Vector3(0.3, 0.19, 0.18), D2, {"k": 0.12})
	for x: float in [-1.0, 1.0]:
		s.ell(CHEST, Vector3(x * 0.17, 0.42, 0.2), Vector3(0.1, 0.19, 0.045), D2, {"k": 0.04, "rot": Vector3(0.1, x * 0.35, x * 0.3)})
		s.cap(CHEST, Vector3(x * 0.03, 0.55, -0.14), Vector3(x * 0.33, 0.58, -0.02), 0.022, 0.026, D3, {"k": 0.04})
		s.ell(CHEST, Vector3(x * 0.14, 0.42, -0.14), Vector3(0.14, 0.09, 0.055), D2, {"k": 0.05, "rot": Vector3(0, 0, x * 0.35)})
		s.cap(CHEST, Vector3(x * 0.06, 0.66, 0.06), Vector3(x * 0.32, 0.56, 0.05), 0.09, 0.075, D2, {"k": 0.09})
	for i in 9: # Wirbeldornen
		s.cap(CHEST, Vector3(0, 0.0 + i * 0.07, 0.235 + sin(i / 8.0 * PI) * 0.07), Vector3(0, -0.015 + i * 0.07, 0.29 + sin(i / 8.0 * PI) * 0.08), 0.024, 0.01, D3, {"k": 0.02})
	for i in 5:
		s.cap(SPINE, Vector3(0, 0.02 + i * 0.1, 0.14), Vector3(0, 0.01 + i * 0.1, 0.185), 0.024, 0.01, D3, {"k": 0.02})
	# Hals: Sehnenstränge
	s.cap(NECK, Vector3(0, -0.08, 0.05), Vector3(0, 0.28, -0.01), 0.115, 0.075, D2, {"k": 0.08})
	s.cap(NECK2, Vector3(0, 0.0, 0.0), Vector3(0, 0.27, -0.01), 0.075, 0.062, D2, {"k": 0.05})
	for x: float in [-1.0, 1.0]:
		s.cap(NECK, Vector3(x * 0.1, -0.08, -0.08), Vector3(x * 0.045, 0.27, -0.06), 0.024, 0.018, D3, {"k": 0.02})
		s.cap(NECK2, Vector3(x * 0.045, 0.0, -0.05), Vector3(x * 0.04, 0.25, -0.04), 0.018, 0.016, D3, {"k": 0.02})
	s.cap(NECK, Vector3(0, -0.02, -0.09), Vector3(0, 0.27, -0.075), 0.028, 0.024, D1, {"k": 0.02}) # Kehle
	for a in 2:
		var b := 5 + a * 12
		var x := -1.0 if a == 0 else 1.0
		# Oberarm, Unterarm (zwei Ellbogen)
		s.ell(b, Vector3(x * 0.01, -0.03, 0.0), Vector3(0.105, 0.14, 0.11), D2, {"k": 0.09})
		s.cap(b, Vector3(0, -0.05, 0), Vector3(0, -0.72, 0), 0.07, 0.04, D2, {"k": 0.05})
		s.ell(b, Vector3(0, -0.3, -0.035), Vector3(0.05, 0.17, 0.05), D2, {"k": 0.03})
		s.ell(b, Vector3(0, -0.36, 0.04), Vector3(0.045, 0.2, 0.045), D2, {"k": 0.03})
		s.ell(b + 1, Vector3(0, 0.0, 0.02), Vector3(0.05, 0.055, 0.058), D3, {"k": 0.03})
		s.cap(b + 1, Vector3(0, 0, 0), Vector3(0, -0.58, 0), 0.05, 0.034, D2, {"k": 0.04})
		s.ell(b + 1, Vector3(x * 0.012, -0.15, 0.015), Vector3(0.05, 0.14, 0.048), D2, {"k": 0.03})
		s.cap(b + 1, Vector3(0, -0.2, -0.035), Vector3(0, -0.56, -0.022), 0.014, 0.012, D3, {"k": 0.015})
		s.ell(b + 2, Vector3(0, 0.0, -0.012), Vector3(0.044, 0.046, 0.05), D3, {"k": 0.025})
		s.cap(b + 2, Vector3(0, 0, 0), Vector3(0, -0.45, 0), 0.038, 0.029, D2, {"k": 0.03})
		s.cap(b + 2, Vector3(x * 0.018, -0.05, 0.02), Vector3(x * 0.014, -0.42, 0.014), 0.013, 0.012, D3, {"k": 0.014})
		s.cap(b + 3, Vector3(0, 0.02, 0), Vector3(0, -0.02, 0), 0.029, 0.03, D2, {"k": 0.02})
	for a in 2:
		var b := 29 + a * 4
		var x := -1.0 if a == 0 else 1.0
		# Oberschenkel kräftig, Unterschenkel lang und sehnig, Sprunggelenk wie beim Hirsch
		s.cap(b, Vector3(0, 0.0, 0.01), Vector3(0, -0.5, 0.0), 0.115, 0.068, D2, {"k": 0.09})
		s.ell(b, Vector3(x * 0.02, -0.22, -0.045), Vector3(0.075, 0.25, 0.07), D2, {"k": 0.05})
		s.ell(b, Vector3(0, -0.24, 0.06), Vector3(0.07, 0.24, 0.06), D2, {"k": 0.05})
		s.cap(b, Vector3(0, -0.45, 0), Vector3(0, -0.8, 0), 0.066, 0.05, D2, {"k": 0.05})
		s.ell(b + 1, Vector3(0, 0.0, -0.02), Vector3(0.057, 0.065, 0.06), D3, {"k": 0.03})
		s.cap(b + 1, Vector3(0, 0, 0), Vector3(0, -0.8, 0), 0.052, 0.033, D2, {"k": 0.04})
		s.ell(b + 1, Vector3(0, -0.2, 0.042), Vector3(0.05, 0.17, 0.05), D2, {"k": 0.04})
		s.cap(b + 1, Vector3(0, -0.35, 0.045), Vector3(0, -0.78, 0.04), 0.016, 0.018, D3, {"k": 0.015})
		s.cap(b + 1, Vector3(0, -0.05, -0.045), Vector3(0, -0.6, -0.03), 0.014, 0.012, D3, {"k": 0.015})
		s.ell(b + 2, Vector3(0, 0.01, 0.03), Vector3(0.04, 0.055, 0.05), D3, {"k": 0.03})
		s.cap(b + 2, Vector3(0, 0, 0), Vector3(0, -0.52, 0), 0.037, 0.034, D2, {"k": 0.03})
	s.tint = func(v: Vector3, n: Vector3, c: Color, _r: RandomNumberGenerator) -> Color:
		# Flecken, Dreck an den Füßen, dunkle Schultern unter dem Fell
		var m := sin(v.x * 21.0 + sin(v.y * 13.0) * 2.0) * sin(v.y * 17.0 + v.z * 19.0)
		c = c.lerp(Color(0.16, 0.13, 0.1), clampf(m * 0.35, 0.0, 0.35))
		c = c.lerp(Color(0.1, 0.075, 0.05), smoothstep(0.45, 0.0, v.y) * 0.7)
		return c.lerp(Color(0.09, 0.08, 0.07), smoothstep(2.6, 3.0, v.y) * clampf(n.z + 0.6, 0.0, 1.0) * 0.6)
	s.build()
	# Fell: Mähne über Nacken, Buckel und Schultern bis in den Rücken, Büschel an Armen und Schenkeln; Bauch, Rippen vorn und Gesicht nackt
	var F := Color(0.125, 0.108, 0.092)
	var style := func(v: Vector3, n: Vector3, bone: int, rng: RandomNumberGenerator) -> Dictionary:
		var back := n.z
		match bone:
			3, 4:
				if back < -0.75 and v.y < 3.2:
					return {}
				return {"ln": 0.3, "w": 0.085, "lift": 0.3, "col": F}
			2:
				if v.y > 2.82 and back > -0.35:
					return {"ln": 0.52, "w": 0.13, "lift": 0.3, "col": F * rng.randf_range(0.8, 1.2)}
				if back > 0.25 and rng.randf() < 0.75:
					return {"ln": 0.42, "w": 0.12, "lift": 0.24, "col": F}
				return {}
			1:
				if back > 0.2 and rng.randf() < 0.6:
					return {"ln": 0.3, "w": 0.1, "lift": 0.2, "col": F}
				return {}
			0:
				return {"ln": 0.34, "w": 0.1, "lift": 0.2, "col": F} if rng.randf() < 0.8 else {}
			5, 17:
				var t := rng.randf()
				if n.y < -0.5 or t < 0.2:
					return {}
				return {"ln": 0.36, "w": 0.1, "lift": 0.24, "col": F}
			6, 18:
				if back < 0.0 or rng.randf() < 0.35:
					return {}
				return {"ln": 0.24, "w": 0.06, "lift": 0.2, "col": F}
			29, 33:
				if rng.randf() < 0.35 or v.y < 1.25:
					return {}
				return {"ln": 0.26, "w": 0.085, "lift": 0.18, "col": F}
			30, 34:
				if back < 0.1 or v.y < 0.75 or rng.randf() < 0.5:
					return {}
				return {"ln": 0.18, "w": 0.05, "lift": 0.15, "col": F}
		return {}
	_save("beast_body", [s.arrays(), s.fur(1500, style)])

## Hände und Füße feiner aufgelöst als der Rumpf
func _beast_ends() -> void:
	var root := Node3D.new()
	var r := Defs.beast(root)
	var s := _new(r["joints"], root, 0.0085)
	s.bump = 0.002
	s.bump_f = 24.0
	s.sigma_w = 0.014
	s.sigma_c = 0.006
	for a in 2:
		var b := 8 + a * 12 # Handgelenk
		s.cap(b, Vector3(0, 0.05, 0), Vector3(0, -0.03, 0), 0.028, 0.031, D2, {"k": 0.02})
		s.cap(b, Vector3(0, -0.03, 0), Vector3(0, -0.085, -0.004), 0.04, 0.05, D2, {"k": 0.02, "sq": Vector2(1.35, 0.55)})
		for f in 4:
			var fp := b + 1 + f * 2
			var l1 := 0.2 if f in [1, 2] else 0.17
			s.cap(b, Vector3((f - 1.5) * 0.02, -0.01, 0.014), Vector3((f - 1.5) * 0.045, -0.095, 0.01), 0.008, 0.01, D3, {"k": 0.012})
			s.ell(fp, Vector3(0, 0.0, 0.003), Vector3(0.021, 0.024, 0.021), D3, {"k": 0.015})
			s.cap(fp, Vector3(0, 0, 0), Vector3(0, -l1, 0), 0.0165, 0.0135, D2, {"k": 0.012})
			s.ell(fp + 1, Vector3(0, 0, 0.002), Vector3(0.018, 0.02, 0.018), D3, {"k": 0.012})
			s.cap(fp + 1, Vector3(0, 0, 0), Vector3(0, -0.14, -0.004), 0.0135, 0.0125, D1.lerp(D2, 0.5), {"k": 0.01})
			s.cap(fp + 1, Vector3(0, -0.12, 0.0), Vector3(0, -0.2, -0.022), 0.013, 0.0095, CLAW, {"k": 0.006, "w": 3.0})
			s.cap(fp + 1, Vector3(0, -0.2, -0.022), Vector3(0, -0.27, -0.065), 0.0095, 0.0045, CLAW, {"k": 0.006, "w": 3.0})
	for a in 2:
		var an := 31 + a * 4
		var toe := an + 1
		s.cap(an, Vector3(0, -0.4, 0), Vector3(0, -0.5, 0), 0.034, 0.038, D2, {"k": 0.02})
		s.ell(toe, Vector3(0, -0.005, -0.03), Vector3(0.062, 0.036, 0.085), D2, {"k": 0.03})
		s.ell(toe, Vector3(0, -0.012, 0.05), Vector3(0.036, 0.03, 0.045), D2, {"k": 0.03})
		for t in 5:
			var tl := 0.17 if t == 2 else (0.145 if t == 1 or t == 3 else 0.11)
			var x := (t - 2) * 0.026
			s.cap(toe, Vector3(x * 0.8, 0.004, -0.05), Vector3(x * 1.4, -0.006, -0.05 - tl * 0.5), 0.02, 0.018, D2, {"k": 0.016})
			s.cap(toe, Vector3(x * 1.4, -0.006, -0.05 - tl * 0.5), Vector3(x * 1.6, -0.024, -0.05 - tl), 0.018, 0.014, D1.lerp(D2, 0.6), {"k": 0.014})
			s.cap(toe, Vector3(x * 1.6, -0.02, -0.04 - tl), Vector3(x * 1.75, -0.036, -0.13 - tl), 0.0125, 0.004, CLAW, {"k": 0.005, "w": 3.0})
	s.build()
	_save("beast_ends", [s.arrays()])

func _rigid(vox: float) -> Sculpt:
	var s := Sculpt.new()
	s.vox = vox
	s.bones = [Transform3D.IDENTITY]
	return s

func _no_bones(a: Array) -> Array:
	a[Mesh.ARRAY_BONES] = null
	a[Mesh.ARRAY_WEIGHTS] = null
	return a

## Hirschschädel: lange, schmale Schnauze, tiefe Höhlen, Jochbögen, offene Nasenhöhle, Zahnreihen, Sprünge
func _beast_skull() -> void:
	var s := _rigid(0.005)
	s.bump = 0.0022
	s.bump_f = 40.0
	s.sigma_c = 0.008
	s.ao = 0.9
	var K := {"k": 0.025}
	s.ell(0, Vector3(0, 0.085, 0.03), Vector3(0.082, 0.078, 0.095), BONE, K)
	s.ell(0, Vector3(0, 0.12, -0.045), Vector3(0.07, 0.05, 0.075), BONE, K)
	s.cap(0, Vector3(0, 0.085, -0.08), Vector3(0, 0.035, -0.33), 0.056, 0.03, BONE, {"k": 0.03, "sq": Vector2(0.9, 1.0)})
	s.cap(0, Vector3(0, 0.035, -0.31), Vector3(0, 0.012, -0.385), 0.03, 0.024, BONE2.lerp(BONE, 0.6), {"k": 0.02, "sq": Vector2(1.15, 0.9)})
	s.cap(0, Vector3(0, 0.135, -0.06), Vector3(0, 0.07, -0.27), 0.012, 0.009, BONE, {"k": 0.015}) # Nasenrücken
	for x: float in [-1.0, 1.0]:
		s.cap(0, Vector3(x * 0.04, 0.155, -0.045), Vector3(x * 0.098, 0.128, -0.075), 0.017, 0.015, BONE, {"k": 0.016}) # Brauenwulst
		s.cap(0, Vector3(x * 0.098, 0.128, -0.075), Vector3(x * 0.1, 0.07, -0.085), 0.013, 0.012, BONE, {"k": 0.01})
		s.cap(0, Vector3(x * 0.098, 0.066, 0.02), Vector3(x * 0.092, 0.05, -0.1), 0.012, 0.014, BONE, {"k": 0.012}) # Jochbogen
		s.cap(0, Vector3(x * 0.092, 0.05, -0.1), Vector3(x * 0.04, 0.035, -0.21), 0.016, 0.012, BONE, {"k": 0.02})
		s.ell(0, Vector3(x * 0.082, 0.096, -0.092), Vector3(0.036, 0.034, 0.042), Color(0.02, 0.015, 0.012), {"op": "sub", "k": 0.01, "w": 1.0})
		s.ell(0, Vector3(x * 0.058, 0.055, -0.19), Vector3(0.012, 0.016, 0.034), Color(0.06, 0.045, 0.035), {"op": "sub", "k": 0.01, "w": 0.6}) # Tränengrube
		s.cap(0, Vector3(x * 0.05, 0.175, 0.0), Vector3(x * 0.072, 0.21, 0.012), 0.03, 0.032, BONE2, {"k": 0.02}) # Rosenstock
		for i in 6: # Backenzähne
			s.cap(0, Vector3(x * (0.036 - i * 0.0012), 0.012, -0.13 - i * 0.021), Vector3(x * (0.035 - i * 0.0012), -0.018, -0.13 - i * 0.021), 0.0095, 0.0065, BONE2, {"k": 0.005})
		s.cap(0, Vector3(x * 0.021, 0.0, -0.365), Vector3(x * 0.019, -0.065, -0.378), 0.0088, 0.0035, BONE2.lerp(BONE, 0.4), {"k": 0.005}) # Hauer
		s.cap(0, Vector3(x * 0.008, 0.0, -0.392), Vector3(x * 0.007, -0.038, -0.4), 0.007, 0.004, BONE2, {"k": 0.004})
	s.ell(0, Vector3(0, 0.062, -0.355), Vector3(0.017, 0.022, 0.05), Color(0.03, 0.022, 0.018), {"op": "sub", "k": 0.008, "w": 1.0})
	# Sprung quer über die Stirn, abgeplatzte Stelle
	var cr: Array[Vector3] = [Vector3(0.012, 0.18, -0.02), Vector3(0.028, 0.168, -0.055), Vector3(0.016, 0.155, -0.085), Vector3(0.034, 0.128, -0.12)]
	for i in 3:
		s.cap(0, cr[i], cr[i + 1], 0.0045, 0.0035, Color(0.1, 0.07, 0.05), {"op": "sub", "k": 0.004, "w": 1.0})
	s.tint = func(v: Vector3, n: Vector3, c: Color, _r: RandomNumberGenerator) -> Color:
		# unten und hinten dunkel verkrustet, Moosflecken oben
		var g := smoothstep(0.03, -0.03, v.y) * 0.45 + smoothstep(0.02, 0.12, v.z) * 0.6
		c = c.lerp(Color(0.16, 0.1, 0.07), clampf(g, 0.0, 0.8))
		var m := sin(v.x * 70.0 + 1.0) * sin(v.z * 48.0) * sin(v.y * 60.0)
		return c.lerp(Color(0.3, 0.33, 0.2), clampf(m * 1.5, 0.0, 0.5) * clampf(n.y, 0.0, 1.0))
	s.build()
	_save("beast_skull", [_no_bones(s.arrays())])

func _beast_jaw() -> void:
	var s := _rigid(0.005)
	s.bump = 0.002
	s.bump_f = 40.0
	s.sigma_c = 0.007
	for x: float in [-1.0, 1.0]:
		s.cap(0, Vector3(x * 0.074, 0.045, 0.045), Vector3(x * 0.066, -0.018, 0.012), 0.014, 0.019, BONE2, {"k": 0.02})
		s.cap(0, Vector3(x * 0.066, -0.018, 0.012), Vector3(x * 0.03, -0.028, -0.17), 0.019, 0.013, BONE, {"k": 0.02, "sq": Vector2(0.75, 1.2)})
		s.cap(0, Vector3(x * 0.03, -0.028, -0.17), Vector3(x * 0.012, -0.018, -0.315), 0.013, 0.012, BONE, {"k": 0.02})
		for i in 5:
			s.cap(0, Vector3(x * (0.042 - i * 0.0035), -0.014, -0.075 - i * 0.02), Vector3(x * (0.041 - i * 0.0035), 0.01, -0.075 - i * 0.02), 0.009, 0.005, BONE2, {"k": 0.005})
		s.cap(0, Vector3(x * 0.015, -0.008, -0.305), Vector3(x * 0.016, 0.034, -0.32), 0.0075, 0.0035, BONE2, {"k": 0.004})
	s.tint = func(v: Vector3, _n: Vector3, c: Color, _r: RandomNumberGenerator) -> Color:
		return c.lerp(Color(0.15, 0.08, 0.06), clampf(smoothstep(0.0, 0.03, v.y) * 0.5 + smoothstep(0.0, 0.05, v.z) * 0.5, 0.0, 0.7))
	s.build()
	_save("beast_jaw", [_no_bones(s.arrays())])

# ================ Hände ================
const SKIN := Color(0.66, 0.47, 0.37)
const SKIN2 := Color(0.6, 0.39, 0.31) # Knöchel, Kuppen
const LEATHER := Color(0.2, 0.14, 0.09)
const LEATHER2 := Color(0.13, 0.09, 0.06)

func _hand() -> void:
	var root := Node3D.new()
	var s := _new(Defs.hand(root), root, 0.0024)
	s.sigma_w = 0.0045
	s.sigma_c = 0.0011
	s.bump = 0.0007
	s.bump_f = 90.0
	s.ao = 0.7
	# Handfläche mit Ballen, Handrücken; Handschuh aus Leder bis zum ersten Fingerglied
	s.cap(0, Vector3(0, -0.004, 0.02), Vector3(0, 0, -0.03), 0.026, 0.034, LEATHER, {"k": 0.015, "sq": Vector2(0.72, 1.0)})
	for d: Array in Defs.FINGERS:
		s.cap(0, Vector3(0, float(d[0]) * 0.8, -0.035), Vector3(0, float(d[0]) * 1.7, -0.08), 0.019, 0.0125, LEATHER, {"k": 0.012, "sq": Vector2(0.85, 1.0)})
	s.ell(0, Vector3(-0.011, -0.017, -0.022), Vector3(0.014, 0.017, 0.028), LEATHER, {"k": 0.012})
	s.cap(0, Vector3(0.0, 0.0, 0.03), Vector3(0.0, 0.0, 0.016), 0.029, 0.029, LEATHER2, {"k": 0.004, "sq": Vector2(0.78, 1.0)}) # Bund
	s.ell(0, Vector3(0.019, 0.002, 0.02), Vector3(0.006, 0.014, 0.009), LEATHER2, {"k": 0.003}) # Klettlasche
	for f in 4:
		var b := 1 + f * 3
		var d: Array = Defs.FINGERS[f]
		var l: Array = d[1]
		var r: float = d[2]
		s.ell(b, Vector3(0.006, 0, 0.002), Vector3(0.0105, 0.0105, 0.012), LEATHER2, {"k": 0.006}) # Knöchelpolster
		s.cap(b, Vector3.ZERO, Vector3(0, 0, -float(l[0]) * 0.82), r * 1.13, r * 1.12, LEATHER, {"k": 0.004})
		s.cap(b, Vector3(0, 0, -float(l[0]) * 0.74), Vector3(0, 0, -float(l[0]) * 0.84), r * 1.2, r * 1.2, LEATHER2, {"k": 0.002}) # Saum
		s.cap(b, Vector3(0, 0, -float(l[0]) * 0.6), Vector3(0, 0, -float(l[0])), r * 1.0, r * 0.98, SKIN, {"k": 0.002})
		s.ell(b + 1, Vector3(0.0012, 0, 0), Vector3(r * 1.02, r * 1.03, r * 1.15), SKIN2, {"k": 0.004})
		s.cap(b + 1, Vector3.ZERO, Vector3(0, 0, -float(l[1])), r * 0.96, r * 0.9, SKIN, {"k": 0.003})
		s.ell(b + 2, Vector3(0.001, 0, 0), Vector3(r * 0.93, r * 0.95, r * 1.0), SKIN2, {"k": 0.003})
		s.cap(b + 2, Vector3.ZERO, Vector3(0, 0, -float(l[2]) * 0.8), r * 0.9, r * 0.8, SKIN, {"k": 0.003})
		s.ell(b + 2, Vector3(-r * 0.25, 0, -float(l[2]) * 0.75), Vector3(r * 0.72, r * 0.78, r * 0.95), SKIN2, {"k": 0.004})
		s.ell(b + 2, Vector3(r * 0.75, 0, -float(l[2]) * 0.85), Vector3(r * 0.35, r * 0.6, r * 0.75), Color(0.82, 0.66, 0.56), {"op": "paint", "w": 1.5}) # Nagel
	# Daumen
	s.ell(0, Vector3(-0.008, 0.024, -0.024), Vector3(0.015, 0.018, 0.024), LEATHER, {"k": 0.014})
	s.cap(13, Vector3(0, 0, 0.006), Vector3(0, 0, -0.03), 0.0148, 0.0135, LEATHER, {"k": 0.01})
	s.cap(13, Vector3(0, 0, -0.026), Vector3(0, 0, -0.031), 0.0143, 0.0143, LEATHER2, {"k": 0.002})
	s.cap(13, Vector3(0, 0, -0.02), Vector3(0, 0, -0.036), 0.0116, 0.0115, SKIN, {"k": 0.002})
	s.ell(14, Vector3(0.001, 0, 0), Vector3(0.0118, 0.0118, 0.013), SKIN2, {"k": 0.004})
	s.cap(14, Vector3.ZERO, Vector3(0, 0, -0.025), 0.011, 0.0095, SKIN, {"k": 0.004})
	s.ell(14, Vector3(-0.002, 0, -0.023), Vector3(0.0085, 0.0095, 0.011), SKIN2, {"k": 0.004})
	s.ell(14, Vector3(0.0085, 0, -0.026), Vector3(0.0035, 0.0068, 0.0085), Color(0.82, 0.66, 0.56), {"op": "paint", "w": 1.5})
	s.build()
	_save("hand", [s.arrays()], false)

## Jackenärmel: Handgelenk im Ursprung, Unterarm nach +Y; Strickbund, Stulpe, Falten
func _sleeve() -> void:
	var s := _rigid(0.0052)
	s.sigma_c = 0.004
	s.bump = 0.0022
	s.bump_f = 22.0
	s.ao = 1.0
	var J := Color(0.215, 0.2, 0.145)
	var J2 := Color(0.15, 0.14, 0.1)
	s.cap(0, Vector3(0, 0.0, 0), Vector3(0, 0.05, 0), 0.024, 0.027, SKIN, {"k": 0.004})
	for i in 4: # gerippter Strickbund
		s.cap(0, Vector3(0, 0.03 + i * 0.0085, 0), Vector3(0, 0.031 + i * 0.0085, 0), 0.0335, 0.0335, Color(0.1, 0.095, 0.085), {"k": 0.003})
	s.cap(0, Vector3(0, 0.075, 0), Vector3(0, 0.62, 0.0), 0.039, 0.06, J, {"k": 0.008})
	s.cap(0, Vector3(0, 0.07, 0), Vector3(0, 0.082, 0), 0.0435, 0.0435, J2, {"k": 0.004})
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 7: # Knitterfalten: schräge Wülste, die halb um den Arm laufen
		var y := 0.12 + i * 0.07 + rng.randf_range(-0.01, 0.01)
		var a0 := rng.randf() * TAU
		var r := lerpf(0.0395, 0.058, (y - 0.075) / 0.545)
		var last := Vector3.ZERO
		for q in 6:
			var a := a0 + q * 0.5
			var p := Vector3(sin(a) * r, y + sin(q / 5.0 * PI) * 0.016 + q * 0.004, cos(a) * r)
			if q > 0:
				s.cap(0, last, p, 0.004, 0.004, J * 1.08, {"k": 0.02})
			last = p
	s.build()
	_save("sleeve", [_no_bones(s.arrays())], false)

# ================ Tiere ================
func _animal(kind: String, vox: float) -> Array:
	var root := Node3D.new()
	var r := Defs.animal(root, kind)
	var s := _new(r["joints"], root, vox)
	s.sigma_w = 0.03
	s.sigma_c = 0.02
	s.bump = 0.003
	s.bump_f = 16.0
	s.ao = 0.45
	return [s, r]

## Reh: schlanke Läufe, hohe Kruppe, langer Hals, keilförmiger Kopf. v 2 = Kitz mit Flecken
func _deer(v: int) -> void:
	var s: Sculpt = _animal("deer", 0.0135)[0]
	var top := Color(0.35, 0.235, 0.15) if v != 2 else Color(0.33, 0.225, 0.145)
	var bel := Color(0.52, 0.41, 0.29)
	var rump := Color(0.8, 0.76, 0.68)
	var hoof := Color(0.06, 0.05, 0.045)
	s.ell(0, Vector3(0, 0.665, -0.26), Vector3(0.12, 0.17, 0.2), top, {"k": 0.06})
	s.cap(0, Vector3(0, 0.685, -0.22), Vector3(0, 0.735, 0.2), 0.142, 0.122, top, {"k": 0.06, "sq": Vector2(0.84, 1.0)})
	s.ell(0, Vector3(0, 0.77, 0.3), Vector3(0.118, 0.13, 0.16), top, {"k": 0.06})
	s.ell(0, Vector3(0, 0.775, -0.23), Vector3(0.055, 0.075, 0.13), top, {"k": 0.05})
	s.ell(0, Vector3(0, 0.6, -0.4), Vector3(0.07, 0.1, 0.07), top, {"k": 0.05})
	s.ell(0, Vector3(0, 0.79, 0.455), Vector3(0.09, 0.105, 0.05), rump, {"op": "paint", "w": 1.0})
	s.ell(0, Vector3(0, 0.83, 0.45), Vector3(0.03, 0.035, 0.03), rump, {"k": 0.02})
	# Hals und Kopf (Gelenk an der Halswurzel)
	s.cap(1, Vector3(0, -0.12, 0.09), Vector3(0, 0.12, -0.05), 0.108, 0.07, top, {"k": 0.05, "sq": Vector2(0.78, 1.0)})
	s.cap(1, Vector3(0, 0.1, -0.045), Vector3(0, 0.31, -0.115), 0.07, 0.05, top, {"k": 0.04, "sq": Vector2(0.85, 1.0)})
	s.ell(1, Vector3(0, 0.35, -0.155), Vector3(0.053, 0.053, 0.075), top, {"k": 0.03})
	s.cap(1, Vector3(0, 0.34, -0.2), Vector3(0, 0.283, -0.365), 0.042, 0.0245, top * 0.92, {"k": 0.03, "sq": Vector2(0.9, 1.0)})
	s.cap(1, Vector3(0, 0.305, -0.17), Vector3(0, 0.262, -0.335), 0.034, 0.018, bel, {"k": 0.02})
	for x: float in [-1.0, 1.0]:
		s.ell(1, Vector3(x * 0.03, 0.315, -0.19), Vector3(0.024, 0.036, 0.05), top, {"k": 0.02})
		s.cap(1, Vector3(x * 0.03, 0.376, -0.19), Vector3(x * 0.047, 0.36, -0.235), 0.013, 0.01, top, {"k": 0.015})
	s.ell(1, Vector3(0, 0.283, -0.385), Vector3(0.024, 0.02, 0.018), Color(0.03, 0.03, 0.03), {"op": "paint", "w": 2.0})
	s.ell(1, Vector3(0, 0.3, -0.352), Vector3(0.03, 0.018, 0.014), rump, {"op": "paint", "w": 1.0})
	s.ell(1, Vector3(0, 0.25, -0.335), Vector3(0.03, 0.016, 0.045), rump, {"op": "paint", "w": 1.0})
	for i in 4:
		var h := 2 + i * 2
		var k := h + 1
		if i < 2:
			s.ell(h, Vector3(0, -0.02, 0.0), Vector3(0.05, 0.14, 0.085), top, {"k": 0.05})
			s.cap(h, Vector3(0, -0.08, 0), Vector3(0, -0.3, 0), 0.047, 0.027, top, {"k": 0.035})
			s.ell(k, Vector3(0, 0, -0.004), Vector3(0.026, 0.036, 0.029), top, {"k": 0.015})
			s.cap(k, Vector3.ZERO, Vector3(0, -0.33, 0), 0.023, 0.0185, top * 0.9, {"k": 0.015})
			s.cap(k, Vector3(0, -0.33, 0), Vector3(0, -0.375, -0.012), 0.022, 0.02, top * 0.75, {"k": 0.01})
			s.cap(k, Vector3(0, -0.385, -0.014), Vector3(0, -0.395, -0.034), 0.024, 0.017, hoof, {"k": 0.006, "w": 2.0})
		else:
			s.ell(h, Vector3(0, -0.04, 0.0), Vector3(0.068, 0.17, 0.125), top, {"k": 0.06})
			s.cap(h, Vector3(0, -0.12, -0.03), Vector3(0, -0.22, -0.02), 0.08, 0.052, top, {"k": 0.04})
			s.cap(h, Vector3(0, -0.2, -0.015), Vector3(0, -0.36, 0.1), 0.052, 0.025, top, {"k": 0.03})
			s.ell(k, Vector3(0, 0.012, 0.012), Vector3(0.024, 0.038, 0.03), top, {"k": 0.015})
			s.cap(k, Vector3(0, 0, 0), Vector3(0, -0.33, -0.035), 0.025, 0.0195, top * 0.9, {"k": 0.015})
			s.cap(k, Vector3(0, -0.33, -0.035), Vector3(0, -0.375, -0.05), 0.022, 0.02, top * 0.75, {"k": 0.01})
			s.cap(k, Vector3(0, -0.385, -0.05), Vector3(0, -0.395, -0.07), 0.024, 0.017, hoof, {"k": 0.006, "w": 2.0})
	s.tint = func(p: Vector3, n: Vector3, c: Color, rng: RandomNumberGenerator) -> Color:
		if c.r < 0.1 or c.g > 0.7:
			return c
		var under := smoothstep(-0.25, -0.85, n.y) * smoothstep(0.42, 0.56, p.y)
		c = c.lerp(bel, under * 0.85)
		c = c.lerp(c * 0.72, smoothstep(0.55, 0.95, n.y) * smoothstep(0.7, 0.85, p.y) * 0.7) # dunkler Aalstrich
		if v == 2 and p.y > 0.62 and p.z > -0.36 and absf(n.y) < 0.9: # Kitzflecken in Reihen
			var g := Vector2(p.z * 11.0, p.y * 13.0)
			g.x += 0.5 * float(int(floor(g.y)) % 2)
			if (g - g.floor() - Vector2(0.5 + 0.2 * sin(floorf(g.x) * 7.0 + g.y), 0.5 + 0.22 * sin(floorf(g.x) * 5.0))).length() < 0.2:
				c = c.lerp(Color(0.7, 0.63, 0.52), 0.85)
		return c * rng.randf_range(0.92, 1.06)
	s.build()
	_save("deer%d" % v, [s.arrays()])

## Wolf: tiefe Brust, dichter Kragen, lange Läufe, buschige Rute
func _wolf(v: int) -> void:
	var s: Sculpt = _animal("wolf", 0.014)[0]
	var top := Color(0.27, 0.25, 0.225) if v == 0 else Color(0.15, 0.14, 0.13)
	var bel := Color(0.5, 0.46, 0.39) if v == 0 else Color(0.3, 0.27, 0.23)
	s.ell(0, Vector3(0, 0.63, -0.3), Vector3(0.115, 0.19, 0.2), top, {"k": 0.06})
	s.cap(0, Vector3(0, 0.665, -0.25), Vector3(0, 0.66, 0.25), 0.145, 0.108, top, {"k": 0.06, "sq": Vector2(0.8, 1.0)})
	s.ell(0, Vector3(0, 0.66, 0.34), Vector3(0.098, 0.115, 0.15), top, {"k": 0.05})
	s.ell(0, Vector3(0, 0.79, -0.28), Vector3(0.06, 0.055, 0.14), top, {"k": 0.05})
	for q: Array in [[Vector3(0, 0.69, 0.44), Vector3(0, 0.62, 0.58), 0.035, 0.05], [Vector3(0, 0.62, 0.58), Vector3(0, 0.46, 0.68), 0.05, 0.048], [Vector3(0, 0.46, 0.68), Vector3(0, 0.33, 0.7), 0.048, 0.018]]:
		s.cap(0, q[0], q[1], q[2], q[3], top, {"k": 0.02})
	s.cap(1, Vector3(0, -0.06, 0.09), Vector3(0, 0.14, -0.08), 0.135, 0.09, top, {"k": 0.06, "sq": Vector2(0.88, 1.0)})
	s.ell(1, Vector3(0, 0.19, -0.13), Vector3(0.078, 0.07, 0.085), top, {"k": 0.04})
	s.cap(1, Vector3(0, 0.175, -0.19), Vector3(0, 0.14, -0.365), 0.047, 0.025, top, {"k": 0.03, "sq": Vector2(0.95, 1.0)})
	s.cap(1, Vector3(0, 0.135, -0.16), Vector3(0, 0.108, -0.33), 0.034, 0.017, bel, {"k": 0.015})
	s.ell(1, Vector3(0, 0.145, -0.388), Vector3(0.018, 0.015, 0.014), Color(0.03, 0.03, 0.03), {"k": 0.006, "w": 3.0})
	for x: float in [-1.0, 1.0]:
		s.ell(1, Vector3(x * 0.055, 0.15, -0.15), Vector3(0.036, 0.05, 0.06), bel, {"k": 0.03})
		s.cap(1, Vector3(x * 0.045, 0.24, -0.1), Vector3(x * 0.062, 0.335, -0.105), 0.032, 0.009, top * 0.8, {"k": 0.02, "sq": Vector2(1.0, 0.55)})
	for i in 4:
		var h := 2 + i * 2
		var k := h + 1
		var z := -0.0 if i < 2 else 0.08
		if i < 2:
			s.ell(h, Vector3(0, 0.0, 0.0), Vector3(0.052, 0.15, 0.09), top, {"k": 0.05})
			s.cap(h, Vector3(0, -0.08, 0), Vector3(0, -0.28, 0), 0.048, 0.031, top, {"k": 0.03})
		else:
			s.ell(h, Vector3(0, -0.02, -0.01), Vector3(0.06, 0.15, 0.11), top, {"k": 0.05})
			s.cap(h, Vector3(0, -0.1, -0.035), Vector3(0, -0.28, 0.08), 0.062, 0.027, top, {"k": 0.03})
		s.ell(k, Vector3(0, 0.0, 0.0), Vector3(0.029, 0.036, 0.032), top, {"k": 0.015})
		s.cap(k, Vector3.ZERO, Vector3(0, -0.27, -z * 0.4), 0.027, 0.0225, top.lerp(bel, 0.45), {"k": 0.015})
		s.ell(k, Vector3(0, -0.302, -z * 0.5 - 0.022), Vector3(0.032, 0.022, 0.046), top.lerp(bel, 0.3) * 0.8, {"k": 0.015})
	s.tint = func(p: Vector3, n: Vector3, c: Color, rng: RandomNumberGenerator) -> Color:
		if c.r < 0.06:
			return c
		c = c.lerp(bel, smoothstep(0.0, -0.8, n.y) * smoothstep(0.35, 0.5, p.y) * 0.8)
		c = c.lerp(top * 0.55, smoothstep(0.3, 0.9, n.y) * smoothstep(0.62, 0.78, p.y) * 0.8) # Sattel
		return c * rng.randf_range(0.88, 1.1)
	s.build()
	var style := func(p: Vector3, n: Vector3, bone: int, rng: RandomNumberGenerator) -> Dictionary:
		var col := top.lerp(top * 0.55, smoothstep(0.1, 0.8, n.y)).lerp(bel, smoothstep(0.1, -0.7, n.y) * 0.7)
		if bone == 1 and p.z > -0.54 and p.y < 0.87:
			return {"root": 0.9, "ln": 0.13, "w": 0.055, "lift": 0.3, "col": col, "flow": Vector3(0, 0, 1.2)}
		if bone == 0 and p.z > 0.5:
			return {"root": 0.9, "ln": 0.12, "w": 0.045, "lift": 0.3, "col": col, "flow": Vector3(0, -0.3, 0.5)}
		if bone == 0 and p.y > 0.55 and rng.randf() < 0.95:
			return {"root": 1.0, "ln": 0.1, "w": 0.05, "lift": 0.16, "col": col, "flow": Vector3(0, 0, 1.4)}
		if bone in [6, 8] and rng.randf() < 0.3:
			return {"root": 1.0, "ln": 0.08, "w": 0.04, "lift": 0.2, "col": col, "flow": Vector3(0, 0, 0.8)}
		return {}
	_save("wolf%d" % v, [s.arrays(), s.fur(1300, style, 7)])

## Wildschwein: keilförmig, hoher Widerrist mit Borstenkamm, kurze Läufe. v 2 = Frischling mit Streifen
func _boar(v: int) -> void:
	var s: Sculpt = _animal("boar", 0.0145)[0]
	var top := Color(0.13, 0.11, 0.095) if v != 2 else Color(0.36, 0.25, 0.155)
	var bel := top.lightened(0.1)
	s.ell(0, Vector3(0, 0.57, -0.28), Vector3(0.175, 0.28, 0.25), top, {"k": 0.08})
	s.cap(0, Vector3(0, 0.56, -0.2), Vector3(0, 0.52, 0.32), 0.25, 0.19, top, {"k": 0.08, "sq": Vector2(0.78, 1.0)})
	s.ell(0, Vector3(0, 0.5, 0.4), Vector3(0.14, 0.18, 0.15), top, {"k": 0.07})
	s.ell(0, Vector3(0, 0.79, -0.24), Vector3(0.075, 0.08, 0.22), top, {"k": 0.07})
	s.cap(0, Vector3(0, 0.6, 0.53), Vector3(0, 0.36, 0.58), 0.014, 0.012, top, {"k": 0.02})
	s.cap(1, Vector3(0, 0.03, 0.1), Vector3(0, -0.01, -0.12), 0.19, 0.125, top, {"k": 0.07, "sq": Vector2(0.8, 1.0)})
	s.cap(1, Vector3(0, -0.02, -0.12), Vector3(0, -0.1, -0.4), 0.115, 0.052, top, {"k": 0.05, "sq": Vector2(0.82, 1.0)})
	s.ell(1, Vector3(0, -0.105, -0.425), Vector3(0.05, 0.047, 0.02), Color(0.3, 0.2, 0.18), {"k": 0.008, "w": 3.0})
	for x: float in [-1.0, 1.0]:
		s.ell(1, Vector3(x * 0.075, -0.06, -0.1), Vector3(0.05, 0.075, 0.1), top, {"k": 0.04})
		s.cap(1, Vector3(x * 0.08, 0.11, -0.02), Vector3(x * 0.125, 0.215, -0.04), 0.042, 0.011, top * 0.85, {"k": 0.025, "sq": Vector2(1.0, 0.5)})
		s.ell(1, Vector3(x * 0.017, -0.105, -0.445), Vector3(0.009, 0.012, 0.012), Color(0.03, 0.02, 0.02), {"op": "paint", "w": 3.0})
	for i in 4:
		var h := 2 + i * 2
		var k := h + 1
		var z := 0.0 if i < 2 else 0.06
		s.ell(h, Vector3(0, 0.02, 0.0), Vector3(0.075, 0.15, 0.11), top, {"k": 0.06})
		s.cap(h, Vector3(0, -0.05, 0), Vector3(0, -0.2, z), 0.066, 0.038, top, {"k": 0.035})
		s.cap(k, Vector3.ZERO, Vector3(0, -0.165, -z * 0.4), 0.036, 0.027, top * 0.85, {"k": 0.02})
		s.cap(k, Vector3(0, -0.185, -z * 0.5), Vector3(0, -0.2, -z * 0.5 - 0.03), 0.032, 0.022, Color(0.05, 0.04, 0.04), {"k": 0.008, "w": 2.0})
	s.tint = func(p: Vector3, n: Vector3, c: Color, rng: RandomNumberGenerator) -> Color:
		if v == 2 and p.y > 0.42 and p.z > -0.5: # Streifen längs
			var q := fposmod(p.y * 9.0 + sin(p.z * 5.0) * 0.25, 1.0)
			if q < 0.38:
				c = c.lerp(Color(0.66, 0.53, 0.36), 0.8)
		return c.lerp(bel, smoothstep(-0.2, -0.9, n.y) * 0.5) * rng.randf_range(0.85, 1.12)
	s.build()
	var style := func(p: Vector3, n: Vector3, bone: int, rng: RandomNumberGenerator) -> Dictionary:
		if v == 2:
			return {}
		if bone in [0, 1] and n.y > 0.55 and absf(p.x) < 0.045 and p.z < 0.25 and p.z > -0.75: # Kamm
			return {"ln": 0.13, "w": 0.045, "lift": 0.6, "col": top * 0.8, "flow": Vector3(0, 0.6, 1.4)}
		if (bone == 0 or (bone == 1 and p.z > -0.68)) and p.y > 0.36:
			return {"root": 0.9, "ln": 0.1, "w": 0.045, "lift": 0.13, "col": top * rng.randf_range(0.95, 1.35), "flow": Vector3(0, -0.2, 1.3)}
		return {}
	var surf := [s.arrays()]
	if v != 2:
		surf.append(s.fur(1300, style, 9))
	_save("boar%d" % v, surf)
