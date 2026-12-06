// Rinde (Foto, CC0) mit Normal-Map und derselben Entfernungs-Überblendung wie foliage.gdshader
shader_type spatial;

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
}

void fragment() {
	float dith = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (inst_fade < 0.999 && mix(dith, 1.0 - dith, fade_in) > inst_fade) {
		discard;
	}
	// Comic-Stil: Rinde weichgezeichnet (gröbere Mipmap), flacheres Relief, Licht in Stufen (light() unten)
	ALBEDO = texture(albedo_tex, UV, 1.2).rgb * tint * mix(vec3(1.0), vcol, 0.5 * vtint);
	NORMAL_MAP = texture(normal_tex, UV, 1.2).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}

// wie terrain.gdshader: Sonne in zwei weichen Stufen (runde Stämme bekommen eine klare Licht- und Schattenseite)
void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float b = smoothstep(-0.08, 0.1, ndl) * 0.55 + smoothstep(0.28, 0.46, ndl) * 0.45;
		vec3 warm = mix(vec3(0.85, 0.92, 1.05), vec3(1.05, 1.0, 0.92), b);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b * warm / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(ndl, 0.0) / PI;
	}
}
