// Malfilter (Kuwahara, 4 Quadranten), sanft: nur teilweise mit dem Original gemischt und danach nachgeschärft,
// damit Flächen leicht gemalt wirken, Kanten und feine Details (Halme, Zweige, Gewehr) aber scharf bleiben.
shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
uniform int radius = 2;
uniform float strength = 0.5; // Anteil des Pinsel-Effekts
uniform float sharpen = 0.55; // Nachschärfen (Unschärfemaske aus den 4 Nachbarn)

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = SCREEN_UV;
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
	vec3 orig = texture(scr, uv).rgb;
	vec3 nb = (texture(scr, uv + vec2(px.x, 0.0)).rgb + texture(scr, uv - vec2(px.x, 0.0)).rgb
		+ texture(scr, uv + vec2(0.0, px.y)).rgb + texture(scr, uv - vec2(0.0, px.y)).rgb) * 0.25;
	vec3 col = mix(orig, kuw, strength) + (orig - nb) * sharpen;
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
