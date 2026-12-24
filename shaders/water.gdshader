// See: spiegelt Ufer und Himmel (Strahl durch das Bildschirmbild, sonst Himmelsverlauf mit Waldsaum), dunkles Wasser, heller Ufersaum, Glanzstreifen auf Wellenkämmen, Wellen-Normalen aus zwei verschobenen Rauschtexturen, Fresnel, Ufer-Ausblendung über Tiefe.
shader_type spatial;
render_mode cull_back, depth_draw_always;
#include "res://shaders/retro.gdshaderinc"

uniform sampler2D wave : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform vec3 deep : source_color = vec3(0.02, 0.045, 0.05);
uniform vec3 shallow : source_color = vec3(0.09, 0.12, 0.1);
uniform vec3 shore : source_color = vec3(0.42, 0.44, 0.4);
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform vec3 sky_top : source_color = vec3(0.2, 0.36, 0.6);
uniform vec3 sky_hor : source_color = vec3(0.6, 0.66, 0.7);
uniform vec3 wood_col : source_color = vec3(0.1, 0.14, 0.12); // gespiegelter Waldsaum (wo der Strahl das Bild verlässt)
uniform vec3 sun_dir = vec3(0.0, 0.5, 0.8);
uniform vec3 sun_col : source_color = vec3(1.0);
uniform float sun_glint = 0.0;
uniform float afterglow = 0.0; // Nachglühen am Westhimmel (sky.gd)
uniform float glint = 1.0; // Tag 1, nachts 0 (water.gd)
uniform vec3 moon_dir = vec3(0.0, 0.5, -0.8); // Richtung zum Mond (sky.gd)
uniform float moon_glint = 0.0; // nachts bei klarem Himmel 1 (water.gd)

void vertex() {
	POSITION = retro_snap(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE); // Retro: wackelnde Ecken
}

// Spiegelung: Strahl im Blickraum, Treffer am Tiefenbild
vec4 trace(vec3 pos, vec3 dir, float jitter, mat4 proj, mat4 inv_proj) {
	float s = 0.6 + jitter * 0.8;
	for (int i = 0; i < 26; i++) {
		vec3 q = pos + dir * s;
		vec4 c = proj * vec4(q, 1.0);
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (c.w <= 0.0 || uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			break;
		}
		vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, textureLod(depth_tex, uv, 0.0).r, 1.0);
		float dz = v.z / v.w - q.z; // > 0: Strahl liegt hinter der Fläche
		if (dz > 0.0 && dz < 1.5 + s * 0.35) {
			vec2 e = smoothstep(vec2(0.0), vec2(0.12, 0.08), uv) * smoothstep(vec2(0.0), vec2(0.12, 0.08), 1.0 - uv);
			return vec4(textureLod(screen_tex, uv, 0.0).rgb, e.x * e.y);
		}
		s *= 1.24;
	}
	return vec4(0.0);
}

void fragment() {
	vec2 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec3 n1 = texture(wave, p / 9.0 + TIME * vec2(0.012, 0.006)).rgb;
	vec3 n2 = texture(wave, p / 4.3 - TIME * vec2(0.008, 0.015)).rgb;
	NORMAL_MAP = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.35;
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 world = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	world.xyz /= world.w;
	float depth = clamp((VERTEX.z - world.z) / 2.5, 0.0, 1.0);
	ALBEDO = mix(shallow, deep, depth);
	// heller Saum am Ufer (nasser Rand, etwas Schaum): macht die Wasserkante im Nebel lesbar
	float edge = 1.0 - smoothstep(0.03, 0.16, depth);
	ALBEDO = mix(ALBEDO, shore, edge * 0.85);
	// Glanzstreifen auf den Wellenkämmen (wenige helle Pixel statt einer gleichmäßig grauen Spiegelfläche)
	float crest = smoothstep(0.62, 0.7, n1.g * 0.6 + n2.r * 0.4);
	EMISSION = vec3(0.16, 0.175, 0.18) * crest * glint * (1.0 - edge);
	// Mondbahn: nachts glitzern nur die Wellen, die den Mond zum Auge spiegeln – eine schmale helle Bahn über den See
	// zum Mond hin (Spiegelung über die Wellen-Normale, harte Schwelle: einzelne Pixel statt Schimmer)
	if (moon_glint > 0.0) {
		vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 vdir = normalize(wpos - CAMERA_POSITION_WORLD);
		vec3 wn = normalize(vec3((n1.r + n2.r - 1.0) * 0.4, 1.0, (n1.g + n2.g - 1.0) * 0.4));
		float sp = max(dot(reflect(vdir, wn), normalize(moon_dir)), 0.0);
		float glit = smoothstep(0.988, 0.996, sp) * smoothstep(0.48, 0.58, n2.g); // zweites Rauschen bricht die Bahn in Funkeln auf
		EMISSION += vec3(0.42, 0.47, 0.52) * glit * moon_glint * (1.0 - edge);
	}
	// Spiegelbild: Wellen verziehen es (fern flacher, sonst rauscht es im Pixelraster), Fresnel blendet es nach vorn aus
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 vd = normalize(wp - CAMERA_POSITION_WORLD);
	float dist = length(VERTEX);
	float rough = mix(0.16, 0.05, smoothstep(5.0, 90.0, dist));
	vec3 wnr = normalize(vec3((n1.r + n2.r - 1.0) * rough, 1.0, (n1.g + n2.g - 1.0) * rough));
	vec3 rd = reflect(vd, wnr);
	rd.y = max(rd.y, 0.015);
	rd = normalize(rd);
	vec3 refl = mix(sky_hor, sky_top, pow(clamp(rd.y, 0.0, 1.0), 0.55));
	if (afterglow > 0.0) {
		float az = max(dot(normalize(rd.xz), normalize(sun_dir.xz + vec2(1e-5))), 0.0);
		refl += mix(vec3(0.75, 0.2, 0.05), vec3(0.42, 0.24, 0.16), smoothstep(0.0, 0.22, rd.y)) * exp(-rd.y * 5.0) * pow(az, 1.6) * afterglow * 1.3;
	}
	refl = mix(wood_col, refl, smoothstep(0.1, 0.24, rd.y + (n2.b - 0.8) * 0.1));
	float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec4 hit = trace(VERTEX, normalize((VIEW_MATRIX * vec4(rd, 0.0)).xyz), jit, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	refl = mix(refl, hit.rgb, hit.a);
	float fr = 0.03 + 0.97 * pow(1.0 - clamp(dot(-vd, wnr), 0.0, 1.0), 4.0);
	fr = clamp(fr * 1.15, 0.0, 0.85) * (1.0 - edge);
	ALBEDO *= 1.0 - fr;
	EMISSION += refl * fr;
	if (sun_glint > 0.0) { // Sonnenbahn: einzelne funkelnde Wellen
		vec3 sn = normalize(vec3((n1.r + n2.r - 1.0) * 0.4, 1.0, (n1.g + n2.g - 1.0) * 0.4));
		float sp = max(dot(reflect(vd, sn), sun_dir), 0.0);
		EMISSION += sun_col * smoothstep(0.985, 0.997, sp) * smoothstep(0.45, 0.6, n2.g) * sun_glint * 2.5 * (1.0 - edge);
	}
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0; // Spiegelung steckt in EMISSION
	ALPHA = max(smoothstep(0.0, 0.25, depth) * 0.96, edge * smoothstep(0.0, 0.03, depth) * 0.9);
}
