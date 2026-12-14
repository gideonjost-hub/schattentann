shader_type spatial;
// Augenleuchten der Wildtiere im Lampenlicht (wildlife._eyes): Billboard, additiv, zur Kamera gezogen.
// WÃ¤chst mit der Entfernung (mind. ~1,5 Render-Pixel), sonst frisst es das Pixelraster. StÃ¤rke je Tier: instance uniform.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 col : source_color = vec3(0.8, 1.0, 0.7);
instance uniform float strength = 0.0;
uniform float pull = 0.12;

void vertex() {
	vec4 vc = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float d = length(vc.xyz);
	float s = max(0.05, d * 0.011);
	vc.xyz += vec3(VERTEX.xy * s, 0.0);
	vc.z += pull;
	POSITION = PROJECTION_MATRIX * vc;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float k = clamp(1.0 - d, 0.0, 1.0);
	ALBEDO = col * strength * (k * k * 1.6 + step(d, 0.4) * 1.0);
}
