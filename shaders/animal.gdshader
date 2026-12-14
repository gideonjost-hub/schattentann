shader_type spatial;
// Wildtiere (fauna.gd): wie StandardMaterial3D (Farbe bzw. Eckfarben), aber mit eigenem, schwächerem Distanznebel.
// Rehe, Wildschweine und Wölfe heben sich so in der Ferne besser vom Dunst ab, ohne dass es nach Effekt aussieht.
// animal_fog (sky.gd): rgb = Nebelfarbe (linear), a = Dichte – dieselbe Dichte wie der Umgebungsnebel.
render_mode cull_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vc = false; // Eckfarben (sRGB) als Grundfarbe
uniform float rough = 0.6;
uniform float fog_keep = 0.5; // Anteil des Umgebungsnebels
global uniform vec4 animal_fog;

void vertex() {
	if (use_vc) {
		vec3 c = COLOR.rgb;
		COLOR.rgb = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	}
}

void fragment() {
	vec3 c = albedo.rgb;
	if (use_vc) {
		c *= COLOR.rgb;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	FOG = vec4(animal_fog.rgb, (1.0 - exp(-animal_fog.a * length(VERTEX))) * fog_keep);
}
