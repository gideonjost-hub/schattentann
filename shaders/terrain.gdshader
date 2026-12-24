// Boden: 6 Foto-Materialien (CC0; Normalenbilder tragen im Blaukanal die Höhe), gemischt über Splat-Gewichte in den Eckfarben
// r = Waldboden, g = Wiese, b = Weg/Erde, a = Fels. Höhenbasiertes Überblenden, Makro-Variation gegen Kachelmuster.
shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/retro.gdshaderinc"
#include "res://shaders/canopy.gdshaderinc"

uniform sampler2D leaves_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaves_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D needles_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D needles_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D meadow_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D meadow_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable; // kachelbares Rauschen
uniform float water_level = -1.5;
uniform float night = 0.0;

varying vec3 wpos;
varying vec4 splat;
varying float view_d; // Abstand zur Kamera
varying float canopy; // Kronendach über diesem Punkt (fragment -> light)
varying float canopy_sunk; // Sonnenfaktor aus der Kronendach-Karte (fragment -> light)

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	splat = COLOR;
	view_d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	POSITION = retro_snap(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE); // Retro: wackelnde Ecken
}


// Gegen sichtbare Wiederholung: zwei versetzte Lagen, je Bodenkorn (grain) wird eine gewählt statt beide zu mischen –
// halbiert die Texturzugriffe, der Übergang ist gestreut. Ferne: grobe Stufe in viel größerem Maßstab.
vec4 tex2(sampler2D s, vec2 uv, float m, float grain) {
	vec2 ts = vec2(textureSize(s, 0));
	vec2 dx = dFdx(uv * ts);
	vec2 dy = dFdy(uv * ts);
	float l = min(floor(max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))))), 9.0);
	if (smoothstep(22.0, 75.0, view_d) * 0.92 > grain) {
		return textureLod(s, uv * 0.09 + 0.2, 4.5);
	}
	vec2 u = m + (grain - 0.5) * 0.3 > 0.5 ? uv * 0.73 + vec2(0.37, 0.61) : uv;
	vec2 sz = vec2(textureSize(s, int(l)));
	return textureLod(s, (floor(u * sz) + 0.5) / sz, l);
}

void fragment() {
	vec2 p = wpos.xz;
	float m = texture(macro, p / 90.0).r;
	float m2 = texture(macro, p / 23.0 + 0.5).r;
	float m3 = texture(macro, p / 7.0 + 0.23).r;
	float grain = fract(sin(dot(floor(p * 26.0), vec2(12.9898, 78.233))) * 43758.5453);
	vec2 uvL = p / 2.4, uvN = p / 2.8, uvM = p / 3.4, uvR = p / 2.6, uvK = p / 3.2, uvO = p / 2.9;

	vec3 la = tex2(leaves_a, uvL, m2, grain).rgb * vec3(0.72, 0.665, 0.6);
	vec3 na = tex2(needles_a, uvN, m2, grain).rgb * vec3(3.4, 3.8, 4.6); // sehr dunkles Foto: angehoben, weniger rot
	vec3 oa = tex2(moss_a, uvO, m2, grain).rgb * vec3(0.42, 0.62, 0.4);
	float fern = smoothstep(25.0, 80.0, length(VERTEX)); // Ferne: flachere Normalen
	vec3 ma = tex2(meadow_a, uvM, m2, grain).rgb;
	vec3 ra = tex2(road_a, uvR, m3, grain).rgb * vec3(1.0, 1.1, 1.3); // Schotter dunkel, sonst rauscht er im Pixelraster
	// Fels: zweiseitig projiziert (Hänge), damit er nicht verzerrt
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 uvK2 = abs(wn.x) > abs(wn.z) ? wpos.zy / 3.2 : wpos.xy / 3.2;
	vec3 ka = mix(retro_tex(rock_a, uvK, 0.0), retro_tex(rock_a, uvK2, 0.0), smoothstep(0.55, 0.8, 1.0 - wn.y)).rgb * vec3(0.62, 0.62, 0.6);
	// Wiese unter dem Gras grasfarben (Lücken lesen sich als Grasnarbe, nicht als nackte Erde)
	float lm = dot(ma, vec3(0.33));
	float pn = clamp(0.5 + 0.3 * sin(p.x * 0.083 + p.y * 0.031) + 0.25 * sin(p.y * 0.071 - p.x * 0.047 + 1.3), 0.0, 1.0); // Flecken wie grass.patch()
	vec3 turf = mix(vec3(0.42, 0.52, 0.2), vec3(0.85, 0.67, 0.34), smoothstep(0.2, 0.9, pn + (m2 - 0.5) * 0.5));
	ma = mix(ma * vec3(0.45, 0.47, 0.42), vec3(lm) * turf * 0.55, 0.65);

	// Höhen aus dem Blaukanal der Normalenbilder -> Steine/Laub/Moos ragen beim Überblenden heraus
	vec3 nL = tex2(leaves_n, uvL, m2, grain).rgb, nN = tex2(needles_n, uvN, m2, grain).rgb, nO = tex2(moss_n, uvO, m2, grain).rgb;
	vec3 nM = tex2(meadow_n, uvM, m2, grain).rgb, nR = tex2(road_n, uvR, m3, grain).rgb, nK = texture(rock_n, uvK).rgb;
	// Waldboden: Nadelerde, Laubteppiche und Moospolster
	float lw = clamp(smoothstep(0.42, 0.66, 1.0 - m + (m3 - 0.5) * 0.35) + (nL.b - 0.5) * 0.7, 0.0, 1.0) * smoothstep(0.2, 0.5, 1.0 - m + 0.1);
	float ow = smoothstep(0.52, 0.72, m2 * 0.75 + m3 * 0.35 + (nO.b - 0.5) * 0.35);
	vec3 forest = mix(na, la, lw * 0.85);
	vec3 nF = mix(nN, nL, lw * 0.85);
	forest = mix(forest, oa, ow * 0.85);
	nF = mix(nF, nO, ow * 0.85);
	// Weg und Camp: Schotter mit Flecken aus Waldboden, Laub und Moos am Rand (zertreten, nicht einfarbig)
	float worn = smoothstep(0.42, 0.7, m2 * 0.6 + m3 * 0.5);
	ra = mix(ra, mix(na * 0.9, la * 0.7, smoothstep(0.55, 0.8, m3) * 0.5), 0.25 + worn * 0.6);
	// Pfützenmulden: dunkler, glatter
	float mud = smoothstep(0.62, 0.8, 1.0 - m2) * splat.b;
	ra *= 1.0 - mud * 0.4;
	vec4 w = splat * (vec4(nF.b, nM.b, nR.b, nK.b) + 0.3);
	float mx = max(max(w.r, w.g), max(w.b, w.a));
	w = max(w - mx + 0.2, vec4(0.0));
	w /= (w.r + w.g + w.b + w.a + 1e-4);

	vec3 alb = forest * w.r + ma * w.g + ra * w.b + ka * w.a;
	// Makro-Variation (Helligkeit + leichte Farbe)
	alb *= mix(0.78, 1.15, m);
	alb = mix(alb, alb * vec3(1.02, 0.97, 0.89), m2 * 0.4);
	// nass am Seeufer
	float wet = 1.0 - smoothstep(water_level + 0.1, water_level + 0.9, wpos.y);
	alb *= mix(1.0, 0.55, wet);

	vec3 nrm = nF * w.r + nM * w.g + nR * w.b + nK * w.a;

	canopy = canopy_at(wpos);
	canopy_sunk = canopy_sun(canopy, length(VERTEX)) * cloud_sun(wpos);
	AO = canopy_ao(canopy);
	ALBEDO = alb;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.2 * (1.0 - fern * 0.85);
	ROUGHNESS = mix(0.92, 0.35, wet);
	SPECULAR = 0.3;
}

// Licht: schlichtes Lambert ohne Glanz (Retro: matte Flächen, keine Glanzpunkte auf dem Boden)
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? canopy_sunk : 1.0) * max(dot(NORMAL, LIGHT), 0.0) / PI;
}
