// Himmel: Farbverlauf, Sonne, Mond, Sterne, Wolken aus kachelbarer Textur (zwei Schichten, ziehen langsam)
shader_type sky;
render_mode use_debanding;

uniform vec3 top_col : source_color = vec3(0.25, 0.45, 0.8);
uniform vec3 hor_col : source_color = vec3(0.7, 0.8, 0.9);
uniform vec3 ground_col : source_color = vec3(0.12, 0.13, 0.12);
uniform vec3 sun_col : source_color = vec3(1.0, 0.9, 0.75);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform float night = 0.0;
uniform float dusk = 0.0;
uniform float cloud_cover = 0.5; // größer = weniger Wolken
uniform float cloud_dark = 0.0; // Wetter: dunkle Wolkendecke
uniform vec3 cloud_lit : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.55, 0.6, 0.68);
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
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
	col += sun_col * pow(max(sd, 0.0), 6.0) * (0.25 + dusk * 0.6) * sun_vis;
	// Dämmerung: breites goldenes Leuchten auf der Sonnenseite + heller Kern
	col += sun_col * (pow(max(sd, 0.0), 2.5) * 0.45 + pow(max(sd, 0.0), 40.0) * 0.8) * dusk * sun_vis * (1.0 - night);
	col += sun_col * pow(max(sd, 0.0), 200.0) * 1.5 * sun_vis;
	col += sun_col * smoothstep(0.99955, 0.9998, sd) * 30.0 * sun_vis;

	// Sterne + Mond (nur nachts)
	if (night > 0.01 && h > 0.0) {
		vec3 sp = floor(d * 420.0);
		float s = hash(sp);
		float star = step(0.9965, s) * (0.4 + 0.6 * hash(sp + 7.0));
		star *= 0.6 + 0.4 * sin(t * (2.0 + 5.0 * hash(sp + 3.0)) + s * 40.0); // funkeln
		col += vec3(0.8, 0.85, 1.0) * star * night * smoothstep(0.0, 0.25, h) * 1.4;
		float md = dot(d, moon_dir);
		float disk = smoothstep(0.99935, 0.99955, md);
		col += vec3(0.85, 0.88, 0.95) * disk * 2.2 * night;
		col += vec3(0.3, 0.38, 0.55) * pow(max(md, 0.0), 30.0) * 0.12 * night;
	}

	// Wolken: Ebene über dem Betrachter
	if (h > 0.0) {
		vec2 uv = d.xz / (h + 0.06) * 0.18;
		float c1 = texture(clouds, uv + vec2(t * 0.0025, t * 0.0011)).r;
		float c2 = texture(clouds, uv * 2.7 + vec2(-t * 0.004, t * 0.002)).r;
		float c = c1 * 0.72 + c2 * 0.28;
		float dens = smoothstep(cloud_cover, cloud_cover + 0.28, c);
		dens = max(dens, cloud_dark * 0.92);
		dens *= smoothstep(0.0, 0.12, h); // zum Horizont hin ausblenden
		// Selbstschatten: dichtere Stellen dunkler, zur Sonne hin heller
		float thick = smoothstep(cloud_cover, cloud_cover + 0.5, c);
		vec3 cc = mix(cloud_lit, cloud_shade, thick * 0.8 + cloud_dark * 0.4);
		cc += sun_col * pow(max(sd, 0.0), 5.0) * 0.35 * sun_vis * (1.0 - thick);
		col = mix(col, cc, dens * 0.95);
	}
	COLOR = col;
}
