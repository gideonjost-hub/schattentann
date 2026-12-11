extends RefCounted
## Grafikstil (Retro-Horror) an einem Ort: grobe Pixel, wackelnde Ecken, feste Farbpalette mit Rasterpunkten,
## dichter Nebel, dunkle Nächte, harter Lampenkegel. Gelesen über G.look[...] (main, sky, forest, player).
## Paare [Tag, Nacht] werden mit dem Nachtanteil gemischt (dn).

const V := {
	# Bildfilter (shaders/paint.gdshader)
	"pixel": 4.0, # 3D in 1/pixel Auflösung, scharf hochskaliert
	"palette": 0.12, # Stärke der Rasterpunkte zwischen den Palettenfarben (PALETTE)
	"shadow_tint": Color(0.9, 1.0, 0.98), # dunkle Töne leicht kühl
	"light_tint": Color(1.02, 1.0, 0.97), # helle Töne kaum warm (stärker zog Nebel und Himmel ins Beige)
	"vignette": [0.5, 0.7],
	"grain": [0.035, 0.06],
	# Shader (globale Parameter): Eckpunkte rasten auf ein Raster von snap Bildpunkten ein; Texturen ohne Glättung
	"snap": 1.0,
	"nearest": 1.0,
	# Himmel, Licht, Nebel (sky.gd)
	"sat": [0.82, 0.7],
	"contrast": [1.12, 1.05],
	"exposure": [1.2, 1.5],
	"sun": 2.2,
	"moon": 0.16,
	"ambient": [0.8, 0.4],
	"shadow_blur": 0.5,
	"day_top": Color(0.28, 0.36, 0.46),
	"day_hor": Color(0.6, 0.64, 0.62),
	"fog": [0.0105, 0.024], # Distanznebel (forest.set_quality kürzt die Sichtweite danach); Tag: halb verschleiert nach ~65 m, fast weg nach ~300 m
	"fog_col": [Color(0.52, 0.57, 0.55), Color(0.02, 0.025, 0.03)],
	"aerial": 0.0,
	"haze": 0.3, # Faktor auf den Lichtstrahlen-Dunst am Tag
	# Taschenlampe (player.gd): spot_angle_attenuation – klein = hell bis zum Rand mit harter Kante
	"lamp_edge": 0.15,
}

## Feste Farbpalette (sRGB, 45 Farben, höchstens 48 = Größe im Shader): jedes Bild-Pixel nimmt die nächste Farbe,
## Übergänge entstehen nur durch Rasterpunkte. Reihen: Blaugrau (Nebel, Himmel, Nacht), Grün (Gras, Laub), kühles
## Grün (Nadeln), Braun (Boden, Rinde, Haut), Warm (Bauwagen, Zelt, Generator, Lampenlicht), Blau (Himmel, Nacht).
const PALETTE := [
	Color(0.02, 0.025, 0.035), Color(0.04, 0.05, 0.07), Color(0.07, 0.08, 0.1), Color(0.15, 0.17, 0.2), Color(0.27, 0.3, 0.33),
	Color(0.4, 0.44, 0.46), Color(0.55, 0.59, 0.6), Color(0.72, 0.75, 0.75), Color(0.9, 0.91, 0.88),
	Color(0.04, 0.08, 0.04), Color(0.08, 0.15, 0.07), Color(0.14, 0.24, 0.1), Color(0.22, 0.34, 0.14),
	Color(0.32, 0.45, 0.18), Color(0.45, 0.56, 0.24), Color(0.6, 0.68, 0.36),
	Color(0.1, 0.2, 0.16), Color(0.2, 0.33, 0.27), Color(0.36, 0.5, 0.42),
	Color(0.08, 0.05, 0.03), Color(0.17, 0.11, 0.06), Color(0.28, 0.19, 0.11), Color(0.42, 0.3, 0.18),
	Color(0.58, 0.44, 0.28), Color(0.76, 0.62, 0.46),
	Color(0.35, 0.08, 0.06), Color(0.6, 0.16, 0.1), Color(0.8, 0.42, 0.15), Color(0.88, 0.72, 0.3), Color(0.98, 0.93, 0.74),
	Color(0.07, 0.1, 0.18), Color(0.25, 0.35, 0.5), Color(0.45, 0.58, 0.7),
	# Graugrün (Nebel, Ferne), Haut, Türkis (Pickup), Himmelsgrau
	Color(0.1, 0.13, 0.11), Color(0.3, 0.36, 0.31), Color(0.47, 0.52, 0.49), Color(0.63, 0.67, 0.64),
	Color(0.62, 0.43, 0.33), Color(0.86, 0.66, 0.53), Color(0.18, 0.46, 0.46), Color(0.36, 0.44, 0.53),
	# Herbstlaub im Nebel: Olivgrau, Ocker, Rostbraun (sonst landen orange Kronen im Dunst auf dem Hautton)
	Color(0.64, 0.64, 0.56), Color(0.55, 0.52, 0.38), Color(0.6, 0.48, 0.26), Color(0.46, 0.3, 0.16),
]

const BAYER4 := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

## Wildkamera-Bild im Retro-Stil (wie der Bildfilter): Tag = nächste Palettenfarbe mit Bayer-Raster,
## Nacht (ir) = wenige Grünstufen. Danach scale-fach pixelig vergrößert (bleibt grob, egal wie es angezeigt wird).
static func retro_image(img: Image, ir: bool, scale := 2) -> Image:
	img.convert(Image.FORMAT_RGB8)
	var w := img.get_width()
	var h := img.get_height()
	const IR_LEVELS := 10.0
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			var b: float = (float(BAYER4[(y % 4) * 4 + x % 4]) + 0.5) / 16.0 - 0.5
			if ir:
				var l := clampf(c.g + b * 0.45 / IR_LEVELS, 0.0, 1.0)
				l = round(l * IR_LEVELS) / IR_LEVELS
				img.set_pixel(x, y, Color(l * 0.8, l, l * 0.76))
			else:
				var q := Color(c.r + b * 0.06, c.g + b * 0.06, c.b + b * 0.06) # schwaches Raster (0,14 war zu krisselig)
				var best: Color = PALETTE[0]
				var bd := 1e9
				for p in PALETTE:
					var pc: Color = p
					var d := (pc.r - q.r) * (pc.r - q.r) * 0.3 + (pc.g - q.g) * (pc.g - q.g) * 0.59 + (pc.b - q.b) * (pc.b - q.b) * 0.11
					if d < bd:
						bd = d
						best = pc
				img.set_pixel(x, y, best)
	if scale > 1:
		img.resize(w * scale, h * scale, Image.INTERPOLATE_NEAREST)
	return img

## Wert für Tag/Nacht: Paare [Tag, Nacht] mit nf mischen, Einzelwerte direkt
static func dn(v, nf: float):
	if v is Array:
		var a = v[0]
		var b = v[1]
		if a is Color:
			return (a as Color).lerp(b, nf)
		return lerpf(float(a), float(b), nf)
	return v
