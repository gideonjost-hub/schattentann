// Boden: 5 Foto-Materialien (CC0, Poly Haven), gemischt über Splat-Gewichte in den Eckfarben
// r = Waldboden, g = Wiese, b = Weg/Erde, a = Fels. Höhenbasiertes Überblenden, Makro-Variation gegen Kachelmuster.
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D leaves_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaves_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D needles_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D needles_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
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

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	splat = COLOR;
}

// Comic-Stil: Foto-Detail weichzeichnen (gröbere Mipmap) -> ruhige, gemalte Flächen statt Kieselrauschen
const float DETAIL_BIAS = 1.8;

// zweimal versetzt abtasten und über Rauschen mischen -> weniger sichtbare Wiederholung
vec4 tex2(sampler2D s, vec2 uv, float m) {
	vec4 a = texture(s, uv, DETAIL_BIAS);
	vec4 b = texture(s, uv * 0.73 + vec2(0.37, 0.61), DETAIL_BIAS);
	return mix(a, b, smoothstep(0.35, 0.65, m));
}

void fragment() {
	vec2 p = wpos.xz;
	float m = texture(macro, p / 90.0).r;
	float m2 = texture(macro, p / 23.0 + 0.5).r;
	vec2 uvL = p / 2.6, uvN = p / 3.1, uvM = p / 9.0, uvR = p / 2.2, uvK = p / 3.0;

	vec4 la = tex2(leaves_a, uvL, m2);
	vec4 na = tex2(needles_a, uvN, m2);
	vec4 ma = tex2(meadow_a, uvM, m2);
	vec4 ra = texture(road_a, uvR, DETAIL_BIAS);
	ra.rgb = mix(vec3(dot(ra.rgb, vec3(0.3, 0.55, 0.15))), ra.rgb, 0.3) * vec3(0.95, 0.9, 0.82); // Schotter weniger rot
	ra.rgb *= vec3(0.58, 0.5, 0.34); // dunkles Erdbraun
	// Fels: zweiseitig projiziert (Hänge), damit er nicht verzerrt
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 uvK2 = abs(wn.x) > abs(wn.z) ? wpos.zy / 3.0 : wpos.xy / 3.0;
	vec4 ka = mix(texture(rock_a, uvK, DETAIL_BIAS), texture(rock_a, uvK2, DETAIL_BIAS), smoothstep(0.55, 0.8, 1.0 - wn.y));
	// Fels entsättigt und bemoost (sonst rosa Hänge in der Ferne)
	ka.rgb = mix(vec3(dot(ka.rgb, vec3(0.3, 0.55, 0.15))), ka.rgb, 0.15) * vec3(0.5, 0.53, 0.5); // dunkler Granit statt Sandstein
	ka.rgb = mix(ka.rgb, ka.rgb * vec3(0.62, 0.88, 0.45), smoothstep(0.25, 0.7, m2) * 0.8);
	ka.rgb = mix(ka.rgb, vec3(dot(ka.rgb, vec3(0.33))) * vec3(0.6, 0.95, 0.35), smoothstep(0.45, 0.8, wn.y) * 0.6); // Moos auf flacheren Stellen
	// Wiese unter dem Gras grasfarben (Lücken lesen sich als Grasnarbe, nicht als nackte Erde)
	float lm = dot(ma.rgb, vec3(0.33));
	ma.rgb = mix(ma.rgb, vec3(lm) * vec3(0.4, 0.78, 0.24) * 0.7, 0.85); // Comic-Stil: grüner (zwischen den Büscheln sichtbar)

	// Waldboden = Laub oder Nadeln, großflächig wechselnd
	float needle_w = smoothstep(0.38, 0.62, m);
	vec3 forest = mix(la.rgb, na.rgb, needle_w);
	forest = mix(vec3(dot(forest, vec3(0.33))), forest, 0.7) * vec3(0.7, 0.62, 0.52); // Waldboden kräftig dunkelbraun, nicht orange
	// Moosflecken und Grasnarbe im Waldboden (große sonnige Flächen sonst sandfarben)
	float fl = dot(forest, vec3(0.33));
	forest = mix(forest, vec3(fl) * vec3(0.55, 0.78, 0.3), smoothstep(0.35, 0.7, m2) * smoothstep(0.25, 0.6, m) * 0.7);
	forest *= mix(0.8, 1.0, m2);
	// Schotter/Camp-Boden mit Flecken aus Waldboden (zertreten, nicht einfarbig)
	ra.rgb = mix(ra.rgb, forest * 0.9, smoothstep(0.45, 0.75, m2) * 0.5);
	// Höhen aus Helligkeit -> Steine/Laub ragen beim Überblenden heraus
	float hF = dot(forest, vec3(0.33)), hM = dot(ma.rgb, vec3(0.33)), hR = dot(ra.rgb, vec3(0.33)), hK = dot(ka.rgb, vec3(0.33));
	vec4 w = splat * (vec4(hF, hM, hR, hK) + 0.35);
	float mx = max(max(w.r, w.g), max(w.b, w.a));
	w = max(w - mx + 0.22, vec4(0.0));
	w /= (w.r + w.g + w.b + w.a + 1e-4);

	vec3 alb = forest * w.r + ma.rgb * w.g + ra.rgb * w.b + ka.rgb * w.a;
	// Makro-Variation (Helligkeit + leichte Farbe)
	alb *= mix(0.78, 1.15, m);
	alb = mix(alb, alb * vec3(1.05, 0.97, 0.86), m2 * 0.4);
	// nass am Seeufer
	float wet = 1.0 - smoothstep(water_level + 0.1, water_level + 0.9, wpos.y);
	alb *= mix(1.0, 0.55, wet);

	vec3 nF = mix(tex2(leaves_n, uvL, m2).rgb, tex2(needles_n, uvN, m2).rgb, needle_w);
	vec3 nrm = nF * w.r + tex2(meadow_n, uvM, m2).rgb * w.g + texture(road_n, uvR).rgb * w.b + texture(rock_n, uvK).rgb * w.a;

	ALBEDO = alb;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.5; // Comic-Stil: nur noch leichtes Relief
	ROUGHNESS = mix(0.92, 0.35, wet);
	SPECULAR = 0.3;
}

// Comic-Licht: Sonne/Mond in zwei weichen Stufen (Licht- und Schattenseite klar getrennt),
// Lichtseite warm, Schattenseite kühl. Lampen/Fackeln normal (sonst harte Ringe im Lichtkegel).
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
