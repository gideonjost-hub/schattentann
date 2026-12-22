// Lagerfeuer: züngelnde Flammen auf einer stehenden Fläche, die sich zur Kamera dreht. Rauschen zieht nach oben und
// reißt Zungen ab; wenige Farbstufen (weißgelb innen, orange, dunkelrot außen) passen zum groben Pixelbild.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float power = 1.0; // 0 aus .. 1 volles Feuer (camp.gd)
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	// um die senkrechte Achse zur Kamera drehen
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - o;
	to.y = 0.0;
	to = normalize(to + vec3(0.0001, 0.0, 0.0));
	vec3 side = vec3(to.z, 0.0, -to.x);
	vec3 w = o + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0) + to * 0.12;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0;
	float t = TIME * 1.0 + seed * 7.0;
	float n = vnoise(vec2(x * 2.6 + seed, y * 3.2 - t * 2.6)) * 0.62 + vnoise(vec2(x * 6.0 - seed, y * 7.0 - t * 4.6)) * 0.38;
	x += (n - 0.5) * 0.75 * y; // Zungen schwanken oben stärker
	float width = (1.0 - pow(y, 0.8)) * 0.78 * smoothstep(-0.06, 0.16, y) + 0.02;
	float body = 1.0 - abs(x) / max(width, 0.02);
	float v = body * 1.15 + (n - 0.56) * (0.7 + y * 1.6) - y * (1.35 - power * 0.6);
	v = floor(clamp(v, 0.0, 1.0) * 6.0) / 6.0;
	vec3 c = mix(vec3(0.5, 0.06, 0.01), vec3(1.6, 0.42, 0.05), smoothstep(0.0, 0.35, v));
	c = mix(c, vec3(2.3, 1.35, 0.42), smoothstep(0.35, 0.85, v));
	ALBEDO = c * step(0.01, v) * smoothstep(0.0, 0.15, power);
}
