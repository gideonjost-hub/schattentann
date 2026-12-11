// See: dunkles Wasser, heller Ufersaum, Glanzstreifen auf Wellenkämmen, Wellen-Normalen aus zwei verschobenen Rauschtexturen, Fresnel, Ufer-Ausblendung über Tiefe.
shader_type spatial;
render_mode cull_back, depth_draw_always;
#include "res://shaders/retro.gdshaderinc"

uniform sampler2D wave : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform vec3 deep : source_color = vec3(0.02, 0.045, 0.05);
uniform vec3 shallow : source_color = vec3(0.09, 0.12, 0.1);
uniform vec3 shore : source_color = vec3(0.42, 0.44, 0.4);
uniform float glint = 1.0; // Tag 1, nachts 0 (water.gd)

void vertex() {
	POSITION = retro_snap(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE); // Retro: wackelnde Ecken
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
	EMISSION = vec3(0.55, 0.58, 0.56) * crest * glint * (1.0 - edge);
	ROUGHNESS = 0.22; // glatt spiegelte den hellen Himmel – der See wirkte wie graue Fläche
	METALLIC = 0.0;
	SPECULAR = 0.25;
	ALPHA = max(smoothstep(0.0, 0.25, depth) * 0.96, edge * smoothstep(0.0, 0.03, depth) * 0.9);
}
