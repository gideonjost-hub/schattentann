extends Node
## Höhenfeld des Waldes (Autoload "Terrain"). height_at() ist exakt gleich dem Gelände-Mesh (gleiche Dreiecke).
## Entspricht terrain.js der Three.js-Version (Rauschen jetzt FastNoiseLite, Layout gleich: Camp, See, Hütte, Straße, Höhlenplätze).

const N := 256 # = G.SEG
const S := 800.0 / 256.0 # 3,125 m pro Zelle (G.SIZE / G.SEG)

var heights := PackedFloat32Array()
var density := PackedFloat32Array() # Walddichte 0..1 je Gitterpunkt
var road: Array[Vector2] = []

var n1 := FastNoiseLite.new()
var n2 := FastNoiseLite.new()
var n3 := FastNoiseLite.new()
var nshore := FastNoiseLite.new()
var nforest := FastNoiseLite.new()
var ndetail := FastNoiseLite.new()

func _mk(n: FastNoiseLite, seed_v: int, freq: float, oct: int) -> void:
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if oct > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = oct

func _ready() -> void:
	_mk(n1, 9001, 0.0032, 5)
	_mk(n2, 77, 0.0011, 2)
	_mk(n3, 4242, 0.01, 1)
	_mk(nshore, 4243, 0.008, 3)
	_mk(nforest, 31337, 0.007, 2)
	_mk(ndetail, 555, 0.03, 2)
	var c := G.CAMP
	road = [Vector2(c.x + 2, c.y + 30), c, Vector2(-85, 118), Vector2(-122, 55), Vector2(-142, -20), Vector2(-186, -96), Vector2(G.HUT.x + 9, G.HUT.y + 12)]
	_build()

## Wildwechsel zur Lichtung der Rehjagd (setzt story_flow.gd): niedergetretenes Gras
var clear_spots := PackedVector3Array() # x, z, Radius: dort kein Gras (Feuerholz)
var game_trail := PackedVector2Array()
func trail_dist(x: float, z: float) -> float:
	if game_trail.size() < 2:
		return 1e9
	var p := Vector2(x, z)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, game_trail[0], game_trail[1]))

func road_dist(x: float, z: float) -> float:
	var best := 1e9
	var p := Vector2(x, z)
	for i in road.size() - 1:
		var a := road[i]
		var b := road[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best

func _base(x: float, z: float) -> float:
	var h := n1.get_noise_2d(x, z) * 22.0
	h += n2.get_noise_2d(x, z) * 20.0
	var d := maxf(absf(x), absf(z)) / G.HALF
	h += smoothstep(0.7, 1.0, d) * (75.0 + 30.0 * n3.get_noise_2d(x, z))
	# Godot-Rauschen liegt tiefer als das JS-Original: anheben, Senken außerhalb des Sees nie unter Wasser
	h = _smax(h + 6.0, G.WATER + 0.8, 3.0)
	return h

static func _flatten(h: float, x: float, z: float, cx: float, cz: float, ch: float, r0: float, r1: float) -> float:
	var d := Vector2(x - cx, z - cz).length()
	if d >= r1:
		return h
	return lerpf(h, ch, 1.0 - smoothstep(r0, r1, d))

static func _smax(a: float, b: float, k: float) -> float:
	var t := maxf(k - absf(a - b), 0.0) / k
	return maxf(a, b) + t * t * k * 0.25

var _camp_h := 0.0
var _hut_h := 0.0
var _lair_hs: Array[float] = []
var _place_hs: Array[float] = []

func height_raw(x: float, z: float) -> float:
	var h := _base(x, z)
	var L := G.LAKE
	var dl := Vector2(x - L.x, z - L.y).length()
	# Senke um den See zu einer flachen Uferwiese knapp über dem Wasser anheben
	if dl < L.z * 3.4:
		var floor_h := G.WATER + 0.6 + maxf(0.0, dl - L.z * 1.25) * 0.06
		h = lerpf(h, _smax(h, floor_h, 2.5), 1.0 - smoothstep(L.z * 2.3, L.z * 3.4, dl))
	# Seebecken mit unregelmäßiger Uferlinie
	var dn := dl + nshore.get_noise_2d(x, z) * 20.0 + ndetail.get_noise_2d(x, z) * 5.0
	if dn < L.z * 1.5:
		h = lerpf(h, G.WATER - 4.5, smoothstep(L.z * 1.5, L.z * 0.75, dn))
	h = _flatten(h, x, z, G.CAMP.x, G.CAMP.y, _camp_h, 16, 46)
	h = _flatten(h, x, z, G.HUT.x, G.HUT.y, _hut_h, 8, 26)
	for i in G.LAIR_SPOTS.size():
		var s: Dictionary = G.LAIR_SPOTS[i]
		h = _flatten(h, x, z, s["x"], s["z"], _lair_hs[i], 9, 22)
	var pi := 0
	for id in G.PLACES:
		var pl: Vector3 = G.PLACES[id]
		h = _flatten(h, x, z, pl.x, pl.y, _place_hs[pi], pl.z * 0.7, pl.z * 0.7 + 14.0)
		pi += 1
	var dr := road_dist(x, z)
	if dr < 7.0:
		h -= (1.0 - smoothstep(1.5, 7.0, dr)) * 0.3
	return h

func _build() -> void:
	var t0 := Time.get_ticks_msec()
	_camp_h = _base(G.CAMP.x, G.CAMP.y)
	_hut_h = _base(G.HUT.x, G.HUT.y)
	for id in G.PLACES:
		_place_hs.append(_base(G.PLACES[id].x, G.PLACES[id].y))
	for s in G.LAIR_SPOTS:
		_lair_hs.append(_base(s["x"], s["z"]))
	var W := N + 1
	heights.resize(W * W)
	density.resize(W * W)
	for iz in W:
		for ix in W:
			var x := ix * S - G.HALF
			var z := iz * S - G.HALF
			heights[iz * W + ix] = height_raw(x, z)
			density[iz * W + ix] = smoothstep(-0.3, 0.35, nforest.get_noise_2d(x + 14000.0, z - 5700.0))
	print("Gelände: %d ms" % (Time.get_ticks_msec() - t0))

## Höhe an (x, z), gleiche Dreiecksteilung wie das Mesh (Diagonale von (ix+1, iz) nach (ix, iz+1))
func height_at(x: float, z: float) -> float:
	var fx := clampf((x + G.HALF) / S, 0.0, N - 0.0001)
	var fz := clampf((z + G.HALF) / S, 0.0, N - 0.0001)
	var ix := int(fx)
	var iz := int(fz)
	var u := fx - ix
	var v := fz - iz
	var W := N + 1
	var ha := heights[iz * W + ix]
	var hb := heights[(iz + 1) * W + ix]
	var hc := heights[(iz + 1) * W + ix + 1]
	var hd := heights[iz * W + ix + 1]
	if u + v < 1.0:
		return ha + (hd - ha) * u + (hb - ha) * v
	return hc + (hb - hc) * (1.0 - u) + (hd - hc) * (1.0 - v)

func normal_at(x: float, z: float) -> Vector3:
	var e := 0.6
	var hx := height_at(x + e, z) - height_at(x - e, z)
	var hz := height_at(x, z + e) - height_at(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()

func slope_at(x: float, z: float) -> float:
	var e := 1.5
	var hx := height_at(x + e, z) - height_at(x - e, z)
	var hz := height_at(x, z + e) - height_at(x, z - e)
	return Vector2(hx, hz).length() / (2.0 * e)

## Wie dicht ist der Wald hier (0..1), bilinear aus dem Gitter
func forest_density(x: float, z: float) -> float:
	var fx := clampf((x + G.HALF) / S, 0.0, N - 0.0001)
	var fz := clampf((z + G.HALF) / S, 0.0, N - 0.0001)
	var ix := int(fx)
	var iz := int(fz)
	var u := fx - ix
	var v := fz - iz
	var W := N + 1
	var a := lerpf(density[iz * W + ix], density[iz * W + ix + 1], u)
	var b := lerpf(density[(iz + 1) * W + ix], density[(iz + 1) * W + ix + 1], u)
	return lerpf(a, b, v)

func in_lake(x: float, z: float, margin := 0.0) -> bool:
	var L := G.LAKE
	if Vector2(x - L.x, z - L.y).length() > L.z * 1.8:
		return false
	return height_at(x, z) < G.WATER + margin

func water_depth(x: float, z: float) -> float:
	if not in_lake(x, z):
		return 0.0
	return G.WATER - height_at(x, z)

func in_camp(x: float, z: float, r := 30.0) -> bool:
	return Vector2(x - G.CAMP.x, z - G.CAMP.y).length() < r
