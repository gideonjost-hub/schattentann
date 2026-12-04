// Bild-Look über dem 3D-Bild (unter dem HUD):
// 1. Malfilter (Kuwahara, 4 Quadranten, abschaltbar): sanft mit dem Original gemischt und nachgeschärft.
// 2. Stil-Grading (immer an, billig): Cartoon-Farben – kühle Schatten, warme Lichter, Vibrance,
//    Vignette und nachts ein feines Filmkorn (Gruselstimmung).
shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
uniform bool paint_on = true;
uniform int radius = 2;
uniform float strength = 0.5; // Anteil des Pinsel-Effekts
uniform float sharpen = 0.55; // Nachschärfen (Unschärfemaske aus den 4 Nachbarn)
uniform float night = 0.0; // 0 Tag .. 1 Nacht
uniform float vibrance = 0.25; // hebt blasse Farben stärker als satte
uniform vec3 shadow_tint = vec3(0.86, 0.95, 1.12); // Schatten Richtung Blaugrün
uniform vec3 light_tint = vec3(1.04, 1.0, 0.94); // Lichter warm
uniform float vignette = 0.32;
uniform float grain = 0.0;
uniform float time = 0.0;

vec3 kuwahara(vec2 uv, vec2 px) {
	vec3 mean[4];
	vec3 sq[4];
	for (int q = 0; q < 4; q++) {
		mean[q] = vec3(0.0);
		sq[q] = vec3(0.0);
	}
	vec2 dirs[4] = vec2[](vec2(-1.0, -1.0), vec2(1.0, -1.0), vec2(-1.0, 1.0), vec2(1.0, 1.0));
	float n = float((radius + 1) * (radius + 1));
	for (int q = 0; q < 4; q++) {
		for (int j = 0; j <= radius; j++) {
			for (int i = 0; i <= radius; i++) {
				vec3 c = texture(scr, uv + vec2(float(i), float(j)) * dirs[q] * px).rgb;
				mean[q] += c;
				sq[q] += c * c;
			}
		}
	}
	float best = 1e9;
	vec3 kuw = vec3(0.0);
	for (int q = 0; q < 4; q++) {
		vec3 m = mean[q] / n;
		vec3 v = abs(sq[q] / n - m * m);
		float s = v.r + v.g + v.b;
		if (s < best) {
			best = s;
			kuw = m;
		}
	}
	return kuw;
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = SCREEN_UV;
	vec3 orig = texture(scr, uv).rgb;
	vec3 col = orig;
	if (paint_on) {
		vec3 nb = (texture(scr, uv + vec2(px.x, 0.0)).rgb + texture(scr, uv - vec2(px.x, 0.0)).rgb
			+ texture(scr, uv + vec2(0.0, px.y)).rgb + texture(scr, uv - vec2(0.0, px.y)).rgb) * 0.25;
		col = mix(orig, kuwahara(uv, px), strength) + (orig - nb) * sharpen;
		col = clamp(col, 0.0, 1.0);
	}
	// Split-Toning: dunkle Töne kühl, helle warm (nachts kaum warm)
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 tint = mix(shadow_tint, mix(light_tint, vec3(1.0), night * 0.7), smoothstep(0.08, 0.7, l));
	col *= tint;
	// Vibrance: blasse Farben kräftiger, satte bleiben (kein Ausbrennen)
	float mx = max(col.r, max(col.g, col.b));
	float mn = min(col.r, min(col.g, col.b));
	float sat = mx - mn;
	float l2 = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l2), col, 1.0 + vibrance * (1.0 - sat) * (1.0 - night * 0.6));
	// Vignette (oval, weich)
	vec2 d = (uv - 0.5) * vec2(1.0, 0.82);
	float v = smoothstep(0.85, 0.2, length(d) * 1.25);
	col *= mix(1.0, v, vignette);
	// Filmkorn (nur nachts, fein)
	if (grain > 0.0) {
		float h = fract(sin(dot(floor(FRAGCOORD.xy) + fract(time) * 91.7, vec2(12.9898, 78.233))) * 43758.5453);
		col += (h - 0.5) * grain;
	}
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
