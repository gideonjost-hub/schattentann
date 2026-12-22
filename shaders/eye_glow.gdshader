shader_type spatial;
// Augenschein des Biests: Billboard, additiv, ein Stück zur Kamera gezogen (sonst schneidet der eigene Schädel ihn ab).
// Bäume und Wände davor verdecken ihn weiter, weil der Tiefentest bleibt.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 col : source_color = vec3(1.0, 0.72, 0.32);
uniform float strength = 0.0;
uniform float pull = 0.3;

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec4 vc = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	vc.xyz *= max(0.2, 1.0 - pull / max(length(vc.xyz), 0.01)); // auf dem Sehstrahl, sonst wandert der Schein seitlich aus der Höhle
	vc.xyz += vec3(VERTEX.xy * sc.xy, 0.0);
	POSITION = PROJECTION_MATRIX * vc;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float k = clamp(1.0 - d, 0.0, 1.0);
	ALBEDO = col * strength * (k * k * 2.5 + step(d, 0.25) * 1.5);
}
