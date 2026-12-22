// Pflanzen (Zweigkarten, Gras, Farn): Alpha-Ausstanzen, Wind, Durchscheinen, Entfernungs-Überblendung je Instanz.
// lod_near/lod_far: Instanzen außerhalb [lod_near, lod_far] (Abstand zum Spieler) werden gerastert ausgeblendet.
render_mode cull_disabled;

#include "res://shaders/retro.gdshaderinc"
#include "res://shaders/canopy.gdshaderinc"
global uniform vec3 player_pos;
global uniform vec2 wind_vec; // Windrichtung × Stärke (senses.gd)
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform bool lum_alpha = false; // Alpha aus Helligkeit (Fotos auf schwarzem Grund)
uniform float alpha_cut = 0.45;
uniform vec3 tint : source_color = vec3(1.0);
uniform float wind = 1.0;
uniform float wind_height = 20.0; // ab welcher Höhe der volle Ausschlag erreicht ist
uniform float lod_near = -1000.0;
uniform float lod_far = 100000.0;
uniform float fade = 10.0;
uniform float translucency = 0.35;
uniform float roughness = 0.85;
uniform bool use_custom = true; // Tönung je Instanz (MultiMesh custom data)
uniform float base_dark = 0.0; // Gras: Halmansatz abdunkeln (Tiefe zwischen den Halmen)
uniform float light_gain = 0.9; // Stärke des gemalten Sonnenlichts (Gras etwas gedämpfter)
uniform float flutter = 1.0; // Flattern der Kartenspitzen (geschlossene Kronen: 0, sonst reißen Flächen auf)
uniform float recolor = -1.0; // Fotolaub: 0 = Fotofarbe, 1 = ganz in Instanzfarbe (Helligkeit aus dem Foto); < 0 = Textur × Instanzfarbe
uniform float photo_avg = 0.25; // mittlere Helligkeit des Fotos (linear)
uniform float shadow_holes = 0.0; // Kronen: Anteil der Lücken im Schatten
uniform bool use_canopy = false; // Gras/Farn am Boden: Kronendach dämpft Himmelslicht (Kronen selbst nicht)

varying float inst_fade;
varying float fade_in; // 1 = Instanz wird eingeblendet (nahe Grenze): Gegenmuster, damit sich zwei LOD-Stufen lückenlos ergänzen
varying vec3 vcol;
varying vec3 icol; // Instanzfarbe (recolor)
varying vec3 shade; // Abdunklung unten, hellere Spitzen
varying float canopy;
varying float canopy_sunk; // Sonnenfaktor aus der Kronendach-Karte (fragment -> light)

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float d = distance(origin.xz, player_pos.xz);
	inst_fade = smoothstep(lod_near - fade, lod_near, d) * (1.0 - smoothstep(lod_far - fade, lod_far, d));
	fade_in = d < lod_near ? 1.0 : 0.0;
	if (inst_fade <= 0.001) {
		VERTEX = vec3(0.0);
	}
	float k = clamp(VERTEX.y / wind_height, 0.0, 1.0);
	k *= k;
	float ph = origin.x * 0.13 + origin.z * 0.11;
	vec3 sway = vec3(sin(TIME * 1.1 + ph) + 0.4 * sin(TIME * 2.7 + ph * 2.0), 0.0, cos(TIME * 0.9 + ph) * 0.7);
	float wl = length(wind_vec);
	VERTEX += sway * k * wind * 0.25 * (0.4 + wl);
	// in Windrichtung geneigt, Böen laufen als Welle durch den Bestand (Welt → lokal: Instanzen sind gedreht)
	float gust = 0.6 + 0.4 * sin(TIME * 1.6 - dot(origin.xz, wind_vec) * 0.35);
	// durch die waagerechte Größe teilen (niedergetretenes Gras ist nur in der Höhe gestaucht); Plattes neigt sich kaum
	float sx2 = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.01);
	vec3 lean = vec3(wind_vec.x, 0.0, wind_vec.y) * mat3(MODEL_MATRIX) / sx2 * min(1.0, length(MODEL_MATRIX[1].xyz) / sqrt(sx2));
	VERTEX += lean * k * wind * gust * 0.7;
	// Flattern an den Kartenspitzen
	VERTEX.y += sin(TIME * 3.1 + ph * 5.0 + VERTEX.x * 2.0) * 0.04 * wind * flutter * UV.x;
	icol = use_custom ? INSTANCE_CUSTOM.rgb : vec3(1.0);
	vcol = COLOR.rgb * (recolor < 0.0 ? icol : vec3(1.0));
	float hg = clamp(max(VERTEX.y, 0.0) / max(wind_height, 0.01), 0.0, 1.0);
	shade = vec3(mix(1.0 - base_dark, 1.0, sqrt(hg))) * mix(vec3(1.0), vec3(1.12, 1.08, 0.82), base_dark * hg * hg);
	POSITION = retro_snap(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE); // Retro: wackelnde Ecken
}

void fragment() {
	vec4 t = retro_tex(tex, UV, 0.0);
	float a = lum_alpha ? smoothstep(0.03, 0.10, max(t.r, max(t.g, t.b))) : t.a;
	// Deckung über Mip-Stufen erhalten (sonst verschwinden dünne Nadeln/Halme in der Ferne)
	vec2 ts = vec2(textureSize(tex, 0));
	vec2 ddx = dFdx(UV * ts);
	vec2 ddy = dFdy(UV * ts);
	float mip = max(0.0, 0.5 * log2(max(dot(ddx, ddx), dot(ddy, ddy))));
	a = clamp(a * (1.0 + mip * 0.45), 0.0, 1.0);
	float dith = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (inst_fade < 0.999 && mix(dith, 1.0 - dith, fade_in) > inst_fade) {
		discard;
	}
	if (recolor >= 0.0) { // Fotofarbe zur Instanzfarbe hin verschieben, Zeichnung bleibt
		t.rgb = mix(t.rgb, dot(t.rgb, vec3(0.25, 0.6, 0.15)) / photo_avg * icol, recolor);
	}
	ALBEDO = t.rgb * tint * vcol * shade;
	canopy = use_canopy ? canopy_at((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) : 0.0;
	canopy_sunk = canopy_sun(canopy, length(VERTEX));
	if (use_canopy) {
		AO = canopy_ao(canopy);
	}
	if (shadow_holes > 0.0 && IN_SHADOW_PASS) { // Lücken im Kronenschatten: Sonnenflecken am Waldboden
		vec3 c = floor((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 1.7);
		if (fract(sin(dot(c, vec3(12.9898, 78.233, 37.719))) * 43758.5453) < shadow_holes) {
			a = 0.0;
		}
	}
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
#ifdef ALPHA_AA
	ALPHA_ANTIALIASING_EDGE = 0.25;
#endif
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = roughness;
	SPECULAR = 0.15;
}

// Gemaltes Licht: breite weiche Lichtkante statt physikalischem Abfall, Lichtseite warm, Schattenseite kühl,
// Gegenlicht leuchtet gelbgrün durch (wie Blätter vor der Sonne). Kein Glanzlicht.
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float w = smoothstep(-0.45, 0.6, ndl);
	vec3 warm = mix(vec3(0.78, 0.88, 1.0), vec3(1.08, 1.0, 0.84), w);
	float cs = (LIGHT_IS_DIRECTIONAL ? canopy_sunk : 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * cs * w * light_gain * warm / PI;
	float back = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * (1.0 - w * 0.5);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * cs * back * translucency * vec3(1.0, 1.1, 0.5) / PI;
}
