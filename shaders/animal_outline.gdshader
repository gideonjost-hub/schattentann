shader_type spatial;
// Dunkle Kontur um ferne Wildtiere (zweiter Durchgang am Rumpf-/Bein-Material, wildlife._outline):
// abgewandte Seite, im Bildraum um `px` Render-Pixel nach außen geschoben – überall gleich breit, egal wie weit weg.
// Unter `near_m` m keine Kontur, bis `near_m + 15` wächst sie auf volle Breite. Nebel wie animal.gdshader.
// cull_back: die Loft-Meshes (fauna.loft) sind andersherum gewickelt, ihre Außenseite gilt als Rückseite;
// mit cull_front lag die Kontur auf der Vorderseite und flimmerte durchs Fell.
render_mode unshaded, cull_back, shadows_disabled;

uniform vec3 dark : source_color = vec3(0.05, 0.045, 0.04);
uniform float px = 1.0;
uniform float near_m = 32.0;
uniform float fog_keep = 0.35; // Kontur noch etwas klarer als das Fell
global uniform vec4 animal_fog;
varying float dist;

void vertex() {
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	dist = length(vp.xyz);
	vec4 clip = PROJECTION_MATRIX * vp;
	vec3 nv = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec2 n2 = (PROJECTION_MATRIX * vec4(nv, 0.0)).xy;
	float w = smoothstep(near_m, near_m + 15.0, dist);
	if (dot(n2, n2) > 1e-10) {
		clip.xy += normalize(n2) * (2.0 * px * w / VIEWPORT_SIZE) * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	if (dist < near_m) {
		discard;
	}
	ALBEDO = dark;
	FOG = vec4(animal_fog.rgb, (1.0 - exp(-animal_fog.a * dist)) * fog_keep);
}
