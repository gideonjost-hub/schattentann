// Rinde (Foto, CC0) mit Normal-Map und derselben Entfernungs-Überblendung wie foliage.gdshader
shader_type spatial;

#include "res://shaders/retro.gdshaderinc"
global uniform vec3 player_pos;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float lod_near = -1000.0;
uniform float lod_far = 100000.0;
uniform float fade = 10.0;
uniform bool use_custom = true;

varying float inst_fade;
varying float fade_in; // 1 = Instanz wird eingeblendet (nahe Grenze): Gegenmuster, damit sich zwei LOD-Stufen lückenlos ergänzen
varying vec3 vcol;
varying float vtint; // 0 = Instanzfarbe nicht auf die Rinde (Laubbäume: Herbstfarbe nur fürs Laub)

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float d = distance(origin.xz, player_pos.xz);
	inst_fade = smoothstep(lod_near - fade, lod_near, d) * (1.0 - smoothstep(lod_far - fade, lod_far, d));
	fade_in = d < lod_near ? 1.0 : 0.0;
	if (inst_fade <= 0.001) {
		VERTEX = vec3(0.0);
	}
	vcol = use_custom ? INSTANCE_CUSTOM.rgb : vec3(1.0);
	vtint = use_custom ? INSTANCE_CUSTOM.a : 1.0;
	UV *= uv_scale;
	POSITION = retro_snap(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE); // Retro: wackelnde Ecken
}

void fragment() {
	float dith = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (inst_fade < 0.999 && mix(dith, 1.0 - dith, fade_in) > inst_fade) {
		discard;
	}
	// Rinde mit groben Texeln (Retro), matt (light() unten)
	ALBEDO = retro_tex(albedo_tex, UV, 0.0).rgb * tint * mix(vec3(1.0), vcol, 0.5 * vtint);
	NORMAL_MAP = retro_tex(normal_tex, UV, 0.0).rgb;
	NORMAL_MAP_DEPTH = 1.5;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}

// wie terrain.gdshader: schlichtes Lambert ohne Glanz
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) / PI;
}
