extends Node
## Bildertour (nur Entwicklung): feste Ansichten in EINEM Start rendern, um Licht und Farben zu beurteilen.
##   Godot --path . --resolution 1280x720 -- --shot=x --tour=<ordner> [--views=wald,nacht_lampe] [--q=hoch] [--nohud]
## Je Ansicht: <ordner>/<name>.png und eine Zeile Messwerte (Helligkeit 0–255 nach dem Bildfilter: Mittel, 5 %/50 %/95 %,
## Anteil ausgebrannt/schwarz, GPU-Zeit). Am Ende <ordner>/_bogen.png mit allen Bildern verkleinert.

## Name -> Uhrzeit, x, z, Blickrichtung (Grad, 0 = Norden), Neigung, dazu flash / wetter / biest / slot / höhe
const VIEWS := {
	"camp_morgen": {"t": 8.0, "p": [-60, 184, 0, -4]},
	"camp_mittag": {"t": 13.0, "p": [-76, 180, -60, -3]},
	"wiese": {"t": 14.0, "p": [-20, 130, -50, -3]},
	"wald": {"t": 14.0, "p": [-150, 190, 40, 0]},
	"wald_dicht": {"t": 11.0, "p": [150, -150, 200, 0]},
	"strasse": {"t": 16.0, "p": [-120, 60, 15, -3]},
	"see": {"t": 10.0, "p": [30, 78, -60, -3]},
	"see_abend": {"t": 19.0, "p": [190, 20, 90, 0]},
	"see_daemmer": {"t": 20.2, "p": [190, 20, 90, 2]},
	"daemmer": {"t": 20.3, "p": [-76, 180, -60, -2]},
	"huette": {"t": 15.0, "p": [-212, -150, 45, -2]},
	"nebel": {"t": 12.0, "p": [-20, 130, -50, -3], "wetter": "nebel"},
	"regen": {"t": 15.0, "p": [-120, 60, 15, -3], "wetter": "regen"},
	"nacht_wiese": {"t": 23.5, "p": [-20, 130, -50, 2]},
	"nacht_camp": {"t": 23.5, "p": [-60, 184, 0, -4]},
	"nacht_see": {"t": 0.5, "p": [30, 78, -60, 0]},
	"lampe_wald": {"t": 23.5, "p": [-150, 190, 40, -4], "flash": true},
	"lampe_weg": {"t": 23.5, "p": [-120, 60, 15, -6], "flash": true},
	"lampe_wiese": {"t": 23.5, "p": [-20, 130, -50, -4], "flash": true},
	"lampe_boden": {"t": 23.5, "p": [-150, 190, 40, -45], "flash": true},
	"lampe_wand": {"t": 23.5, "cabin": [0.0, 3.2, 0], "flash": true},
	"lampe_nebel": {"t": 23.5, "p": [-120, 60, 15, -3], "flash": true, "wetter": "nebel"},
	"lampe_biest": {"t": 23.5, "p": [-120, 60, 15, 0], "flash": true, "biest": 14.0},
	"nah_pickup": {"t": 13.0, "p": [-58, 168, 60, -8]},
	"nah_zelt": {"t": 13.0, "p": [-62, 172, 100, -10]},
	"nah_wagen": {"t": 13.0, "p": [-55, 171, -50, 2]},
	"nah_kiste": {"t": 13.0, "p": [-59.5, 176.5, -60, -22]},
	"nah_holz": {"t": 13.0, "p": [-62, 173, 150, -20]},
	"nah_feuer": {"t": 21.5, "p": [-60, 174.5, 0, -15]},
	"nah_gen": {"t": 13.0, "p": [-50, 171, -60, -15]},
	"wagen_tag": {"t": 13.0, "inside": 270.0},
	"wagen_tag2": {"t": 13.0, "inside": 20.0},
	"nacht_wagen": {"t": 22.5, "cabin": [1.2, 8.0, 12.0], "strom": true},
	"wagen_strom": {"t": 22.5, "inside": 20.0, "strom": true},
	"wagen_strom2": {"t": 22.5, "inside": -60.0, "strom": true},
	"wagen_innen": {"t": 22.5, "inside": 180.0},
	"wagen_lampe": {"t": 23.5, "inside": 90.0, "flash": true},
}

var dir := ""
var results: Array = []

func run() -> void:
	dir = str(G.main.args["tour"])
	DirAccess.make_dir_recursive_absolute(dir)
	var names: Array = VIEWS.keys()
	if G.main.args.has("views"):
		names = Array(str(G.main.args["views"]).split(","))
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	seed(1)
	G.creature.process_mode = Node.PROCESS_MODE_DISABLED
	var thumbs: Array[Image] = []
	for n: String in names:
		var v: Dictionary = VIEWS[n]
		_setup(v)
		for i in 45:
			await get_tree().process_frame
		var gpu := 0.0
		for i in 20:
			await get_tree().process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png(dir + "/" + n + ".png")
		_measure(n, img, gpu / 20.0)
		img.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		thumbs.append(img)
	var cols := 3
	var rows := ceili(thumbs.size() / float(cols))
	var sheet := Image.create(640 * cols, 360 * rows, false, Image.FORMAT_RGB8)
	for i in thumbs.size():
		sheet.blit_rect(thumbs[i], Rect2i(0, 0, 640, 360), Vector2i((i % cols) * 640, (i / cols) * 360))
	sheet.save_png(dir + "/_bogen.png")
	get_tree().quit()

func _setup(v: Dictionary) -> void:
	var p = G.player
	G.time = float(v["t"])
	G.weather.set_kind(str(v.get("wetter", "klar")), 9999.0)
	for k in ["fog", "rain", "cloud", "dark"]:
		G.weather.k[k] = G.weather.KINDS[G.weather.kind][k]
	var cb = G.camp.cabin
	if v.has("cabin"): # vor der Außenwand des Bauwagens: Versatz längs, Abstand zur Mitte, zusätzliche Drehung
		var c: Array = v["cabin"]
		var at: Vector3 = cb.to_global(Vector3(c[0], 0, c[1]))
		var z: Vector3 = cb.global_transform.basis.z
		p.spawn(at, rad_to_deg(atan2(z.x, z.z)) + float(c[2]))
	elif v.has("inside"):
		p.spawn(cb.to_global(Vector3.ZERO), rad_to_deg(cb.global_rotation.y) + float(v["inside"]))
		p.global_position.y = cb.to_global(Vector3(0, cb.FY + 0.05, 0)).y
	else:
		var a: Array = v["p"]
		p.spawn(Vector3(a[0], 0, a[1]), a[2])
		p.pitch = deg_to_rad(a[3])
	G.camp.gen_on = v.has("strom")
	p.battery = 100.0
	p.flash_on = v.has("flash")
	if G.items and v.has("slot"):
		G.items.select(int(v["slot"]))
	G.creature.global_position = Vector3(390, -200, 390)
	if v.has("biest"):
		var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
		var c: Vector3 = p.global_position + f * float(v["biest"])
		G.creature.global_position = Vector3(c.x, Terrain.height_at(c.x, c.z), c.z)
		G.creature.heading = p.yaw + PI
		G.creature.rotation.y = G.creature.heading
		G.creature.visible = true
		for i in 8:
			G.creature.animate(0.25, true)
	RenderingServer.global_shader_parameter_set("player_pos", p.global_position)
	G.sky._adapt_new = true
	p.in_cabin = cb.in_cabin(p.global_position)
	G.main.forest.gather(p.global_position, true)
	G.main.grass.refresh(p.global_position, true)

func _measure(n: String, img: Image, gpu: float) -> void:
	var small := img.duplicate() as Image
	small.resize(320, 180, Image.INTERPOLATE_NEAREST)
	var ls: Array[float] = []
	var sat := 0.0
	for y in 180:
		for x in 320:
			var c := small.get_pixel(x, y)
			ls.append(c.r * 0.299 + c.g * 0.587 + c.b * 0.114)
			sat += c.s
	ls.sort()
	var sum := 0.0
	var hot := 0
	var black := 0
	for l in ls:
		sum += l
		if l > 0.94: hot += 1
		if l < 0.012: black += 1
	var c := ls.size()
	prints("     Kronendach %.2f  Anpassung %.2f" % [G.main.forest.canopy_at(G.player.global_position.x, G.player.global_position.z), G.sky.adapt])
	print("TOUR %-13s Mittel %5.1f  p5 %5.1f  p50 %5.1f  p95 %5.1f  p99 %5.1f  hell %4.1f%%  schwarz %4.1f%%  Satt %.2f  GPU %.2f ms" % [n, sum / c * 255, ls[c / 20] * 255, ls[c / 2] * 255, ls[c * 19 / 20] * 255, ls[c * 99 / 100] * 255, hot * 100.0 / c, black * 100.0 / c, sat / c, gpu])
