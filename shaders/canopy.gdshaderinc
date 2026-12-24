// Kronendach-Karte (forest.build_canopy): Anteil des Himmels, den die Baumkronen über einem Punkt verdecken (0..1).
// Wirkt auf zwei Arten (siehe LICHT.md):
//  - Himmelslicht (Umgebungslicht) unter dichtem Wald gedämpft -> AO (betrifft nur indirektes Licht)
//  - jenseits der Sonnenschatten-Weite ersetzt die Karte den Kronenschatten (sonst hellt der ferne Wald plötzlich auf)
global uniform sampler2D canopy_tex;
global uniform vec4 canopy_set; // x: Welt-Ursprung, y: 1/Weltgröße, z: Stärke Himmelslicht, w: Sonnenschatten-Weite (m)
global uniform sampler2D cloud_shadow_tex : repeat_enable; // weiches Rauschen (sky.gd)
global uniform vec4 cloud_shadow; // xy: Versatz (ziehen mit dem Wind), z: Stärke 0..1, w: Schwelle (Bewölkung)

// Wolkenschatten: große, weiche Flecken, die über Wiesen und Wald ziehen (nur Sonne)
float cloud_sun(vec3 wp) {
	if (cloud_shadow.z <= 0.001) {
		return 1.0;
	}
	float n = textureLod(cloud_shadow_tex, wp.xz * 0.0026 + cloud_shadow.xy, 0.0).r;
	return 1.0 - cloud_shadow.z * smoothstep(cloud_shadow.w, cloud_shadow.w + 0.16, n);
}

float canopy_at(vec3 wp) {
	return textureLod(canopy_tex, (wp.xz - canopy_set.x) * canopy_set.y, 0.0).r;
}

// Faktor fürs Himmelslicht (AO)
float canopy_ao(float c) {
	return 1.0 - c * canopy_set.z;
}

// Faktor fürs Sonnen-/Mondlicht (in fragment() berechnen, in light() nur bei LIGHT_IS_DIRECTIONAL anwenden):
// erst ab ~70 % der Schattenweite, dort fehlen echte Schatten. view_dist = length(VERTEX) in fragment().
float canopy_sun(float c, float view_dist) {
	if (canopy_set.w <= 0.0) {
		return 1.0;
	}
	float far_k = smoothstep(canopy_set.w * 0.7, canopy_set.w, view_dist);
	return 1.0 - c * 0.8 * far_k;
}
