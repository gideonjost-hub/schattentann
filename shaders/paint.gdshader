// Malfilter (Kuwahara, 4 Quadranten): glättet feine Details zu Farbflächen mit erhaltenen Kanten – wirkt wie Pinselstriche.
shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
uniform int radius = 3;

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
	vec3 col = vec3(0.0);
	for (int q = 0; q < 4; q++) {
		vec3 m = mean[q] / n;
		vec3 v = abs(sq[q] / n - m * m);
		float s = v.r + v.g + v.b;
		if (s < best) {
			best = s;
			col = m;
		}
	}
	COLOR = vec4(col, 1.0);
}
