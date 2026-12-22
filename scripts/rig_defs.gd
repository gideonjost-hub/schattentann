extends RefCounted
## Gelenke von Biest, Hand und Tieren in Ruhelage. Eine Quelle für beide Seiten: tools/bake_models.gd formt die Körper um
## diese Gelenke, im Spiel hängen creature_body.gd, hands.gd und fauna.gd das fertige Mesh daran (rig.gd).
## Nach Änderungen hier müssen die Modelle neu gebacken werden.

const L_THIGH := 0.8
const L_SHIN := 0.8
const L_META := 0.52
const L_UARM := 0.72
const L_FARM := 0.58
const L_FARM2 := 0.46

static func pivot(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n

## Lage eines Gelenks relativ zu root (geht auch außerhalb des Szenenbaums)
static func rel(n: Node3D, root: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

static func rest(joints: Array, root: Node3D) -> Array:
	return joints.map(func(j): return rel(j, root))

# ---------------- Biest ----------------
## Arme und Beine leicht abgespreizt, damit sie beim Backen nicht mit dem Rumpf verschmelzen. joints: Reihenfolge = Knochennummern
static func beast(root: Node3D) -> Dictionary:
	var r := {"arms": [], "legs": []}
	r["hips"] = pivot(root, Vector3(0, 1.9, 0))
	r["spine"] = pivot(r["hips"], Vector3(0, 0.08, 0))
	r["chest"] = pivot(r["spine"], Vector3(0, 0.47, 0.0))
	r["neck"] = pivot(r["chest"], Vector3(0, 0.62, -0.02))
	r["neck2"] = pivot(r["neck"], Vector3(0, 0.28, -0.02))
	var j: Array = [r["hips"], r["spine"], r["chest"], r["neck"], r["neck2"]]
	for sx: float in [-1.0, 1.0]:
		var sh := pivot(r["chest"], Vector3(sx * 0.37, 0.52, 0.03), Vector3(0, 0, sx * 0.5))
		var el := pivot(sh, Vector3(0, -L_UARM, 0))
		var el2 := pivot(el, Vector3(0, -L_FARM, 0))
		var wr := pivot(el2, Vector3(0, -L_FARM2, 0))
		j.append_array([sh, el, el2, wr])
		var fingers := []
		var tips := []
		for f in 4:
			var fp := pivot(wr, Vector3((f - 1.5) * 0.045, -0.095, -0.01), Vector3(0, 0, (f - 1.5) * 0.16))
			var tp := pivot(fp, Vector3(0, -(0.2 if f in [1, 2] else 0.17), 0))
			fingers.append(fp)
			tips.append(tp)
			j.append_array([fp, tp])
		r["arms"].append({"sh": sh, "el": el, "el2": el2, "wr": wr, "fingers": fingers, "tips": tips, "side": sx})
	for sx: float in [-1.0, 1.0]:
		var hp := pivot(r["hips"], Vector3(sx * 0.17, -0.04, 0), Vector3(0, 0, sx * 0.06))
		var kn := pivot(hp, Vector3(0, -L_THIGH, 0))
		var an := pivot(kn, Vector3(0, -L_SHIN, 0))
		var toe := pivot(an, Vector3(0, -L_META, 0))
		j.append_array([hp, kn, an, toe])
		r["legs"].append({"hip": hp, "kn": kn, "an": an, "toe": toe, "side": sx})
	r["joints"] = j
	return r

# ---------------- Hand ----------------
## Rechte Hand: Handgelenk im Ursprung, Finger nach −Z, Daumen nach +Y, Handfläche nach −X (links = gespiegelt)
const FINGERS := [ # y-Versatz, Gliedlängen, Dicke
	[0.027, [0.04, 0.026, 0.021], 0.0098],
	[0.009, [0.045, 0.029, 0.022], 0.0102],
	[-0.009, [0.042, 0.027, 0.021], 0.0097],
	[-0.026, [0.034, 0.022, 0.018], 0.0088],
]
const THUMB := [0.036, 0.03]

## joints: 0 Handfläche, je Finger drei Glieder, Daumen zwei; curl/thumb = Krümmung. curl < 0 = Ruhelage zum Backen: gestreckt, Finger auseinander
## (sonst verschmelzen sie)
static func hand(root: Node3D, curl := -1.0, thumb := 0.0) -> Array:
	var rest_k := 1.75 if curl < 0.0 else 1.0
	curl = maxf(curl, 0.0)
	var j: Array = [pivot(root, Vector3.ZERO)]
	var k := [0.75, 1.15, 0.85]
	for f: Array in FINGERS:
		var y: float = f[0]
		var p := pivot(root, Vector3(0, y * rest_k, -0.086), Vector3(-y * (1.2 if rest_k == 1.0 else 6.0), curl * 0.75, 0))
		j.append(p)
		for i in 2:
			p = pivot(p, Vector3(0, 0, -float(f[1][i])), Vector3(0, curl * k[i + 1], 0))
			j.append(p)
	var tb := pivot(root, Vector3(-0.008, 0.03, -0.028), Vector3(0.75, 0.35 + thumb * 1.25, 0))
	j.append(tb)
	j.append(pivot(tb, Vector3(0, 0, -float(THUMB[0])), Vector3(0, thumb * 1.15, 0)))
	return j

# ---------------- Tiere ----------------
## Bein: Ansatz, Länge oben/unten, Versatz des Sprunggelenks nach hinten
const ANIMAL := {
	"deer": {"head": Vector3(0, 0.82, -0.37), "f": [Vector3(0.075, 0.7, -0.28), 0.3, 0.4, 0.0], "h": [Vector3(0.08, 0.76, 0.3), 0.36, 0.4, 0.1]},
	"wolf": {"head": Vector3(0, 0.72, -0.44), "f": [Vector3(0.075, 0.62, -0.33), 0.28, 0.32, 0.0], "h": [Vector3(0.075, 0.62, 0.36), 0.28, 0.32, 0.08]},
	"boar": {"head": Vector3(0, 0.56, -0.52), "f": [Vector3(0.11, 0.42, -0.36), 0.2, 0.21, 0.0], "h": [Vector3(0.11, 0.42, 0.38), 0.2, 0.21, 0.06]},
}

## joints: Rumpf, Kopf, dann je Bein Ansatz und Knie (vorn links, vorn rechts, hinten links, hinten rechts)
static func animal(root: Node3D, kind: String) -> Dictionary:
	var d: Dictionary = ANIMAL[kind]
	var body := pivot(root, Vector3.ZERO)
	var head := pivot(body, d["head"])
	var r := {"body": body, "head": head, "legs": [], "knees": [], "joints": [body, head]}
	for i in 4:
		var c: Array = d["f"] if i < 2 else d["h"]
		var at: Vector3 = c[0]
		var hp := pivot(body, Vector3(at.x * (-1.0 if i % 2 == 0 else 1.0), at.y, at.z))
		var kn := pivot(hp, Vector3(0, -float(c[1]), float(c[3])))
		r["legs"].append(hp)
		r["knees"].append(kn)
		r["joints"].append_array([hp, kn])
	return r
