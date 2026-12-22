// Bildfilter über dem 3D-Bild (unter dem HUD), Retro-Stil (Werte aus scripts/look.gd):
// grobe Pixel (je Block eine Farbe), Farbstimmung (dunkle Töne kühl, helle warm), Vignette, Filmkorn, wenige Farbstufen.
shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
uniform float night = 0.0; // 0 Tag .. 1 Nacht
uniform vec3 shadow_tint = vec3(0.9, 1.0, 0.98);
uniform vec3 light_tint = vec3(1.04, 1.0, 0.92);
uniform float vignette = 0.5;
uniform float grain = 0.0;
uniform float time = 0.0;
uniform float pixel = 4.0; // Pixelgröße in Bildpunkten (das 3D-Bild ist schon so grob gerendert)
uniform float levels = 24.0; // Helligkeitsstufen (0 = aus)
uniform float dither = 0.8; // Raster zwischen zwei Stufen (1 = volle Überblendung)
uniform float gamma = 1.0; // Helligkeit aus den Einstellungen (1 = wie gedacht, größer = hellere Schatten)
// Zustand des Spielers statt Balken (hud.gd): Erschöpfung = Schwärze von außen, Blut = roter Rand, wenig Leben = blasse Farben
uniform float tired = 0.0;
uniform float hurt = 0.0;
uniform float pale = 0.0;

void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / max(pixel, 1.0));
	vec2 uv = (cell + 0.5) * max(pixel, 1.0) * SCREEN_PIXEL_SIZE;
	vec3 col = texture(scr, uv).rgb;
	col = pow(max(col, vec3(0.0)), vec3(1.0 / max(gamma, 0.1)));
	// Farbstimmung: dunkle Töne kühl, helle warm (nachts kaum warm)
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col *= mix(shadow_tint, mix(light_tint, vec3(1.0), night * 0.7), smoothstep(0.08, 0.7, l));
	float l2 = dot(col, vec3(0.299, 0.587, 0.114));
	// Vignette (oval, weich)
	vec2 d = (uv - 0.5) * vec2(1.0, 0.82);
	col *= mix(1.0, smoothstep(0.85, 0.2, length(d) * 1.25), vignette);
	// Spielerzustand: läuft vor der Palette, damit Ränder als grobe Pixel mit Raster erscheinen
	float rr = length(d) * 1.25; // 0 Mitte .. ~0.8 Ecken
	if (pale > 0.0) {
		col = mix(col, vec3(dot(col, vec3(0.299, 0.587, 0.114))), pale);
	}
	if (hurt > 0.0) {
		float e = smoothstep(0.6 - 0.32 * hurt, 0.86 - 0.16 * hurt, rr);
		col = mix(col, vec3(0.55, 0.07, 0.05) * (0.7 + 0.3 * l), e * min(1.0, hurt * 1.6));
	}
	if (tired > 0.0) {
		float e = smoothstep(0.78 - 0.52 * tired, 0.98 - 0.3 * tired, rr);
		col *= 1.0 - e * min(1.0, tired * 1.5);
		col = mix(col, vec3(dot(col, vec3(0.299, 0.587, 0.114))), tired * 0.35);
	}
	// Filmkorn
	if (grain > 0.0) {
		float h = fract(sin(dot(cell + floor(fract(time) * 91.7), vec2(12.9898, 78.233))) * 43758.5453);
		col += (h - 0.5) * grain;
	}
	// wenige Farbstufen wie bei früher 3D-Grafik: Helligkeit und Farbe (YCoCg) getrennt gestuft, feines Bayer-Raster
	// überblendet die Stufen. Farbtöne bleiben erhalten (die frühere feste Palette kippte Grün ins Türkis, Haut ins Rosa).
	if (levels > 0.0) {
		int bx = int(mod(cell.x, 4.0));
		int by = int(mod(cell.y, 4.0));
		int bayer[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
		float th = (float(bayer[by * 4 + bx]) + 0.5) / 16.0 - 0.5;
		col = clamp(col, 0.0, 1.0);
		float y = dot(col, vec3(0.25, 0.5, 0.25));
		float co = (col.r - col.b) * 0.5;
		float cg = (col.g * 2.0 - col.r - col.b) * 0.25;
		// Stufen im Dunkeln enger (Wurzel): sonst bricht die Nacht in schwarze Flächen
		float ys = sqrt(max(y, 0.0));
		float yq = floor(ys * levels + 0.5 + th * dither) / levels;
		yq *= yq;
		float cl = levels * 1.6;
		float k = y > 0.001 ? yq / y : 1.0; // Farbanteil mit der Helligkeit mitführen
		co = floor(co * k * cl + 0.5 + th * dither * 0.6) / cl;
		cg = floor(cg * k * cl + 0.5 - th * dither * 0.6) / cl;
		float t = yq - cg;
		col = vec3(t + co, yq + cg, t - co);
	}
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
