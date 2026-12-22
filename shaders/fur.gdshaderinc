// Fellkarten (scripts/sculpt.gd fur()): ausgestanzte Strähnen, Eckfarben (sRGB) × Textur, beide Seiten gleich beleuchtet
// (Godot dreht Rückseiten-Normalen um, sonst wären die Karten von hinten schwarz), weicher Saum gegen das Licht.
uniform sampler2D tex : filter_nearest_mipmap;
uniform float cut = 0.4;

void vertex() {
	vec3 c = COLOR.rgb;
	COLOR.rgb = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void fragment() {
	vec4 t = texture(tex, UV);
	if (t.a < cut) {
		discard;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = COLOR.rgb * t.rgb * t.rgb * 1.6;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	RIM = 0.35;
	RIM_TINT = 0.5;
#ifdef ANIMAL
	FOG = vec4(animal_fog.rgb, (1.0 - exp(-animal_fog.a * length(VERTEX))) * 0.5);
#endif
}
