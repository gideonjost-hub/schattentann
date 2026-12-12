extends SceneTree
## Windows-Symbol aus icon.svg: assets/icon.ico mit 16/32/48/64/128/256 px (PNG-Einträge)
## Aufruf: Godot --headless --path . --script res://tools/make_icon.gd
func _init() -> void:
	var svg := FileAccess.get_file_as_string("res://icon.svg")
	var sizes := [16, 32, 48, 64, 128, 256]
	var pngs: Array[PackedByteArray] = []
	for s in sizes:
		var img := Image.new()
		img.load_svg_from_string(svg, s / 256.0)
		pngs.append(img.save_png_to_buffer())
	var f := FileAccess.open("res://assets/icon.ico", FileAccess.WRITE)
	f.store_16(0) # reserviert
	f.store_16(1) # Typ: Symbol
	f.store_16(sizes.size())
	var off := 6 + 16 * sizes.size()
	for i in sizes.size():
		var s: int = sizes[i]
		f.store_8(0 if s >= 256 else s) # Breite (0 = 256)
		f.store_8(0 if s >= 256 else s)
		f.store_8(0) # Farbanzahl
		f.store_8(0)
		f.store_16(1) # Ebenen
		f.store_16(32) # Bit je Pixel
		f.store_32(pngs[i].size())
		f.store_32(off)
		off += pngs[i].size()
	for p in pngs:
		f.store_buffer(p)
	f.close()
	print("assets/icon.ico geschrieben (", off, " Bytes)")
	quit()
