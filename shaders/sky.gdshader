// Himmel: Farbverlauf, Sonne, Mond, Sterne und Raumwolken (Strahlen durch 3D-Rauschen, 1,4–3,4 km hoch).
// Die Wolken laufen im Durchgang mit halber Auflösung (AT_HALF_RES_PASS): Farbe × Deckung in rgb, Deckung in a.
shader_type sky;
render_mode use_debanding, use_half_res_pass;

uniform vec3 top_col : source_color = vec3(0.25, 0.45, 0.8);
uniform vec3 hor_col : source_color = vec3(0.7, 0.8, 0.9);
uniform vec3 ground_col : source_color = vec3(0.12, 0.13, 0.12);
uniform vec3 sun_col : source_color = vec3(1.0, 0.9, 0.75);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform float night = 0.0;
uniform float dusk = 0.0;
uniform float cloud_cover = 0.4; // 0 klar .. 1 geschlossen
uniform float cloud_dark = 0.0; // Wetter: dunkle Wolkendecke
uniform vec3 cloud_lit : source_color = vec3(1.0); // Sonnenseite
uniform vec3 cloud_top : source_color = vec3(0.6, 0.7, 0.85); // Himmelslicht von oben
uniform vec3 cloud_shade : source_color = vec3(0.4, 0.44, 0.5); // Unterseite
uniform vec3 light_dir = vec3(0.0, 1.0, 0.0); // Sonne oder Mond
uniform sampler3D noise : filter_linear, repeat_enable;
uniform float t = 0.0;
uniform float afterglow = 0.0; // Nachglühen nach Sonnenuntergang (sky.gd)

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

const float B0 = 1400.0; // Unterkante
const float B1 = 3400.0; // Oberkante
const float ER = 900000.0; // Erdkrümmung (kleiner als echt: Wolken senken sich zum Horizont)

float shell(float mu, float h) {
	float b = ER * mu;
	return -b + sqrt(b * b + 2.0 * ER * h + h * h);
}

float density(vec3 p, float h, bool fine) {
	vec3 w = vec3(t * 9.0, 0.0, t * 3.5);
	vec3 q = p + w;
	float big = textureLod(noise, vec3(q.x * 0.0000231, q.z * 0.0000231, 0.37), 0.0).g;
	vec4 n = textureLod(noise, q * vec3(0.000158, 0.00021, 0.000158), 0.0);
	float cov = cloud_cover + (big - 0.5) * 0.42;
	// unten flach, oben rund; dichte Bewölkung füllt die Schicht
	float prof = smoothstep(0.0, 0.1, h) * smoothstep(1.0, mix(0.25, 0.7, cloud_cover), h);
	float d = n.r * 0.72 + n.g * 0.28 - (1.0 - cov);
	d = d * prof - (1.0 - prof) * 0.16;
	if (d <= 0.0 || !fine) {
		return max(d, 0.0);
	}
	float e1 = textureLod(noise, (q + w * 0.4) * 0.00101, 0.0).g;
	float e2 = textureLod(noise, (q + w * 0.4) * 0.0037, 0.0).b;
	return max(d - ((1.0 - e1) * 0.13 + (1.0 - e2) * 0.05) * (1.0 - smoothstep(0.0, 0.5, d)), 0.0);
}

float hg(float c, float g) {
	return (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * c, 0.001), 1.5) * 0.0796;
}

vec4 march(vec3 d, vec2 px) {
	if (d.y < 0.01) {
		return vec4(0.0);
	}
	const int STEPS = 36;
	float t0 = shell(d.y, B0);
	float t1 = min(shell(d.y, B1), t0 + 14000.0);
	float dt = (t1 - t0) / float(STEPS);
	float s = t0 + dt * fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
	float mu = dot(d, light_dir);
	float tr = 1.0;
	float acc = 0.0;
	vec3 col = vec3(0.0);
	for (int i = 0; i < STEPS; i++) {
		float alt = sqrt(ER * ER + 2.0 * ER * s * d.y + s * s) - ER;
		float h = (alt - B0) / (B1 - B0);
		vec3 p = vec3(d.x * s, alt, d.z * s);
		float dn = density(p, h, true);
		if (dn > 0.0) {
			float sig = dn * 0.045;
			float od = 0.0;
			float ls = 90.0;
			vec3 lp = p;
			for (int k = 0; k < 4; k++) { // Weg zur Sonne: Selbstschatten
				lp += light_dir * ls;
				float lh = (lp.y - B0) / (B1 - B0);
				if (lh > 1.0 || lh < 0.0) {
					break;
				}
				od += density(lp, lh, false) * 0.045 * ls;
				ls *= 2.0;
			}
			// drei Streuordnungen: vorwärts gerichtet, dann immer weicher (heller Rand gegen die Sonne)
			float sc = 0.0;
			float a = 1.0;
			float b = 1.0;
			float g = 1.0;
			for (int k = 0; k < 3; k++) {
				sc += a * exp(-od * b) * mix(hg(mu, 0.7 * g), hg(mu, -0.25 * g), 0.35);
				a *= 0.55;
				b *= 0.32;
				g *= 0.6;
			}
			vec3 S = cloud_lit * sc * 13.0 * (1.0 - 0.6 * exp(-sig * 60.0)) + mix(cloud_shade, cloud_top, clamp(h * 1.2 + 0.05, 0.0, 1.0)) * 0.85 * (1.0 - cloud_dark * 0.5);
			float a1 = 1.0 - exp(-sig * dt);
			col += S * a1 * tr;
			acc += s * a1 * tr;
			tr *= 1.0 - a1;
			if (tr < 0.02) {
				tr = 0.0;
				break;
			}
		}
		s += dt;
	}
	// Ferne: Wolken gehen im Dunst auf
	float cover = 1.0 - tr;
	float far = exp(-acc / max(cover, 0.0001) / 26000.0) * smoothstep(0.01, 0.1, d.y);
	return vec4(col, cover) * far;
}

void sky() {
	if (AT_HALF_RES_PASS) {
		vec4 c = march(EYEDIR, FRAGCOORD.xy);
		COLOR = c.rgb;
		ALPHA = c.a;
	} else {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(hor_col, top_col, pow(clamp(h, 0.0, 1.0), 0.45));
	// Dämmerung: Mischband zwischen Blau und Orange warm-grau statt lila
	float sl = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(sl) * vec3(1.08, 0.99, 0.86), dusk * 0.5 * (1.0 - night));
	col = mix(col, ground_col, smoothstep(0.0, -0.08, h));

	// Sonne: Hof + Scheibe
	float sd = dot(d, sun_dir);
	float sun_vis = smoothstep(-0.12, 0.02, sun_dir.y);
	col += sun_col * pow(max(sd, 0.0), 8.0) * (0.2 + dusk * 0.2) * sun_vis;
	// Dämmerung: breites goldenes Leuchten auf der Sonnenseite + heller Kern
	col += sun_col * (pow(max(sd, 0.0), 5.0) * 0.24 + pow(max(sd, 0.0), 40.0) * 0.8) * dusk * sun_vis * (1.0 - night);
	// Nachglühen: Glutstreifen am Horizont, wo die Sonne versunken ist (blaue Stunde)
	if (afterglow > 0.0) {
		float az = max(dot(normalize(d.xz + vec2(1e-5)), normalize(sun_dir.xz)), 0.0);
		col += mix(vec3(0.75, 0.2, 0.05), vec3(0.42, 0.24, 0.16), smoothstep(0.0, 0.22, h)) * exp(-max(h, 0.0) * 7.5) * pow(az, 1.6) * afterglow * 1.5;
	}
	col += sun_col * pow(max(sd, 0.0), 200.0) * 1.5 * sun_vis;
	col += sun_col * smoothstep(0.99955, 0.9998, sd) * 30.0 * sun_vis;

	// Sterne + Mond (nur nachts)
	if (night > 0.01 && h > 0.0) {
		vec3 sp = floor(d * 420.0);
		float s = hash(sp);
		float star = step(0.9965, s) * (0.4 + 0.6 * hash(sp + 7.0));
		star *= 0.6 + 0.4 * sin(t * (2.0 + 5.0 * hash(sp + 3.0)) + s * 40.0); // funkeln
		// Milchstraße: schwaches, wolkiges Band mit mehr kleinen Sternen
		vec3 mw = normalize(vec3(0.55, 0.42, 0.72));
		float band = exp(-pow(dot(d, mw) * 3.4, 2.0));
		float dust = textureLod(noise, d * 0.9 + 0.13, 0.0).g * 0.65 + textureLod(noise, d * 2.7, 0.0).b * 0.35;
		band *= smoothstep(0.25, 0.75, dust);
		col += vec3(0.02, 0.026, 0.036) * band * night * smoothstep(0.02, 0.3, h);
		star += step(0.988, s) * band * 0.3 * hash(sp + 11.0);
		star *= 0.55 + 1.1 * pow(hash(sp + 5.0), 3.0); // wenige helle, viele schwache
		col += mix(vec3(0.75, 0.84, 1.0), vec3(1.0, 0.9, 0.78), hash(sp + 9.0)) * star * night * smoothstep(0.0, 0.25, h) * 1.4;
		float md = dot(d, moon_dir);
		float disk = smoothstep(0.99935, 0.99955, md);
		vec3 mo = d - moon_dir; // Meere: fleckige Scheibe statt weißem Kreis
		float mare = smoothstep(0.42, 0.62, textureLod(noise, mo * 11.0 + 0.4, 0.0).g);
		col += mix(vec3(0.88, 0.9, 0.92), vec3(0.5, 0.55, 0.62), mare * 0.75) * disk * 2.0 * night;
		col += vec3(0.3, 0.38, 0.5) * (pow(max(md, 0.0), 30.0) * 0.12 + pow(max(md, 0.0), 260.0) * 0.3) * night;
	}

	// Wolken (im halben Durchgang berechnet)
	if (h > 0.0) {
		vec4 c = HALF_RES_COLOR;
		col = col * (1.0 - clamp(c.a, 0.0, 1.0)) + c.rgb;
	}
	COLOR = col;
	}
}
