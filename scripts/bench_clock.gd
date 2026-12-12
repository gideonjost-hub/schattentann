extends Node
## Bench (--bench): misst die Zeit aller _process- bzw. _physics_process-Aufrufe eines Bildes.
## Zwei Knoten: „first“ läuft vor allen anderen (Priorität −1000), „last“ nach allen (Priorität 1000).
## (Performance.TIME_PROCESS enthält in Godot 4 auch Warten/Synchronisieren und lag über der Bildzeit.)
var first := true
static var t_proc := 0
static var t_phys := 0
static var proc_ms := 0.0
static var phys_ms := 0.0 # Summe der Physikschritte seit dem letzten Bild

func _init(is_first := true) -> void:
	first = is_first
	process_priority = -1000 if first else 1000
	process_physics_priority = -1000 if first else 1000

func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if tag != "":
		if tag != "#start":
			var e: Array = prof.get(tag, [0, 0])
			e[0] += now - _last
			e[1] += 1
			prof[tag] = e
		_last = Time.get_ticks_usec()
		return
	if first:
		t_proc = now
	else:
		proc_ms = (now - t_proc) / 1000.0

func _physics_process(_dt: float) -> void:
	if tag != "":
		return
	if first:
		t_phys = Time.get_ticks_usec()
	else:
		phys_ms += (Time.get_ticks_usec() - t_phys) / 1000.0

## --benchprof: Zeit je Knoten. Jeder Knoten mit _process bekommt eine eigene Reihenfolge, dahinter ein Messpunkt.
static var prof := {} # Name → [Summe µs, Bilder]
static var _last := 0
var tag := ""

static func setup_profile(root: Node) -> void:
	var nodes: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.get_script() != null and n.is_processing() and n.get_script().resource_path != "res://scripts/bench_clock.gd":
			nodes.append(n)
		stack.append_array(n.get_children())
	var BC: GDScript = load("res://scripts/bench_clock.gd")
	var start: Node = BC.new(true)
	start.tag = "#start"
	start.process_priority = -100000
	root.add_child(start)
	for i in nodes.size():
		var n := nodes[i]
		n.process_priority = i * 2
		var m: Node = BC.new(false)
		m.tag = "%s (%s)" % [n.name, n.get_script().resource_path.get_file()]
		m.process_priority = i * 2 + 1
		root.add_child(m)

static func report() -> void:
	var rows := []
	for k in prof:
		rows.append([prof[k][0] / float(maxi(1, prof[k][1])) / 1000.0, k])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows.slice(0, 15):
		print("  PROF %6.3f ms  %s" % [r[0], r[1]])
