// Bildfilter über dem 3D-Bild (unter dem HUD), Retro-Stil (Werte aus scripts/look.gd):
// grobe Pixel (je Block eine Farbe), Farbstimmung (dunkle Töne kühl, helle warm), Vignette, Filmkorn,
// feste Farbpalette mit geordnetem Raster (Bayer 4x4).
shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
uniform float night = 0.0; // 0 Tag .. 1 Nacht
uniform vec3 shadow_tint = vec3(0.9, 1.0, 0.98);
uniform vec3 light_tint = vec3(1.04, 1.0, 0.92);
uniform float vignette = 0.5;
uniform float grain = 0.0;
uniform float time = 0.0;
uniform float pixel = 4.0; // Pixelgröße in Bildpunkten (das 3D-Bild ist schon so grob gerendert)
uniform vec3 pal[48]; // feste Farbpalette (sRGB)
uniform int pal_n = 0;
uniform float pal_dither = 0.12; // Stärke der Rasterpunkte zwischen den Palettenfarben
uniform float gamma = 1.0; // Helligkeit aus den Einstellungen (1 = wie gedacht, größer = hellere Schatten)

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
	// Filmkorn
	if (grain > 0.0) {
		float h = fract(sin(dot(floor(FRAGCOORD.xy) + fract(time) * 91.7, vec2(12.9898, 78.233))) * 43758.5453);
		col += (h - 0.5) * grain;
	}
	// feste Palette mit geordnetem Raster je Pixelblock: nächste Palettenfarbe in YCoCg (Helligkeit + zwei
	// Farbachsen; Farbe zählt mehr, sonst kippt Grau ins Orange); Raster im Dunkeln schwächer, sonst krisselt die Nacht
	if (pal_n > 0) {
		int bx = int(mod(cell.x, 4.0));
		int by = int(mod(cell.y, 4.0));
		int bayer[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
		float th = (float(bayer[by * 4 + bx]) + 0.5) / 16.0 - 0.5;
		// ruhige Flächen (Himmel, Nebel, Wasser): kaum Raster, sonst wirken sie wie Zeitungsdruck;
		// Kontrast aus den Nachbar-Pixelblöcken
		vec2 st = max(pixel, 1.0) * SCREEN_PIXEL_SIZE;
		vec3 w = vec3(0.299, 0.587, 0.114);
		float ln = dot(texture(scr, uv + vec2(st.x, 0.0)).rgb, w);
		float ls = dot(texture(scr, uv - vec2(st.x, 0.0)).rgb, w);
		float le = dot(texture(scr, uv + vec2(0.0, st.y)).rgb, w);
		float lw = dot(texture(scr, uv - vec2(0.0, st.y)).rgb, w);
		float contrast = max(max(abs(ln - l), abs(ls - l)), max(abs(le - l), abs(lw - l)));
		float busy = mix(0.3, 1.0, smoothstep(0.01, 0.07, contrast));
		vec3 c = clamp(col + th * pal_dither * busy * (0.6 + 0.4 * smoothstep(0.0, 0.25, l2)), 0.0, 1.0);
		mat3 ycc = mat3(vec3(0.25, 0.5, -0.25), vec3(0.5, 0.0, 0.5), vec3(0.25, -0.5, -0.25));
		vec3 cy = ycc * c;
		float best = 1e9;
		vec3 bc = c;
		for (int i = 0; i < pal_n; i++) {
			vec3 dd = cy - ycc * pal[i];
			float dist = dot(dd * dd, vec3(1.0, 2.0, 2.0));
			if (dist < best) {
				best = dist;
				bc = pal[i];
			}
		}
		col = bc;
	}
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
