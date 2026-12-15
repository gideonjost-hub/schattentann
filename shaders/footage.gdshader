// Found-Footage-Look über dem fertigen Bild (nach dem Bildfilter paint.gdshader, unter Menü und Einblendungen).
// mode: 1 VHS-Camcorder, 2 Nachtsicht-Camcorder, 3 Wildkamera (Infrarot), 4 16-mm-Film. 0 = aus.
// Titel-Varianten in scripts/footage.gd.
shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
uniform int mode = 0;
uniform float time = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 tex(vec2 uv) {
	return texture(scr, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = FRAGCOORD.xy * px;
	float frame = floor(time * 24.0);
	vec3 col = vec3(0.0);

	if (mode == 1) {
		// VHS: Zeilen zittern, ein Störband wandert durchs Bild, Kopfumschaltung unten, Farbe verschmiert seitlich
		float row = floor(FRAGCOORD.y / 2.0);
		float bandp = fract(time * 0.06);
		float band = smoothstep(0.05, 0.0, abs(uv.y - bandp));
		float jit = (hash(vec2(row, frame)) - 0.5) * 0.0016 + band * sin(uv.y * 160.0 + time * 40.0) * 0.008;
		float head = smoothstep(0.955, 0.975, uv.y); // unterster Rand
		jit += head * (hash(vec2(row * 0.5, frame)) - 0.3) * 0.04;
		vec2 u = uv + vec2(jit, 0.0);
		float y = luma(tex(u));
		// Farbe: breit verschmiert und nach rechts versetzt (geringe Farbbandbreite)
		vec3 cs = vec3(0.0);
		for (int i = -3; i <= 3; i++) {
			cs += tex(u + vec2(float(i) * 3.0 * px.x + 0.004, 0.0));
		}
		cs /= 7.0;
		float ys = luma(cs);
		col = cs - vec3(ys) + vec3(y); // Helligkeit scharf, Farbe weich
		col = mix(vec3(luma(col)), col, 0.78); // etwas ausgewaschen
		col = col * vec3(1.04, 1.0, 0.94) * 0.92 + vec3(0.035, 0.03, 0.05); // Schwarz angehoben, warm
		col += (hash(uv * 900.0 + frame) - 0.5) * 0.06;
		// Bandaussetzer: kurze weiße Striche
		float drop = step(0.9975, hash(vec2(row, floor(time * 12.0))));
		col = mix(col, vec3(0.9), drop * step(hash(vec2(row, frame + 3.0)), 0.35) * 0.8);
		col = mix(col, vec3(luma(col)) + 0.15, band * 0.25 + head * 0.6);
		col *= 0.93 + 0.07 * step(0.5, fract(FRAGCOORD.y * 0.5)); // Zeilen
	} else if (mode == 2) {
		// Nachtsicht: Restlicht stark verstärkt, grüner Leuchtschirm, grobes Rauschen, Überstrahlen
		vec3 c = tex(uv);
		vec3 blur = (tex(uv + vec2(4.0, 0.0) * px) + tex(uv - vec2(4.0, 0.0) * px) + tex(uv + vec2(0.0, 4.0) * px) + tex(uv - vec2(0.0, 4.0) * px)) * 0.25;
		float l = luma(c) * 0.7 + luma(blur) * 0.5;
		l = smoothstep(0.06, 0.9, clamp(l * 3.2, 0.0, 1.0));
		float n = hash(floor(FRAGCOORD.xy / 2.0) + frame * 7.0) - 0.5;
		l = clamp(l + n * 0.22, 0.0, 1.0);
		col = vec3(0.32, 1.0, 0.42) * l + vec3(0.03, 0.09, 0.04);
		col = mix(col, vec3(0.85, 1.0, 0.85), smoothstep(0.75, 1.0, l) * 0.5); // helle Stellen fast weiß
		float r = length((uv - 0.5) * vec2(1.0, 0.75));
		col *= smoothstep(0.62, 0.3, r); // Röhre: runder dunkler Rand
		col *= 0.9 + 0.1 * step(0.5, fract(FRAGCOORD.y * 0.5));
	} else if (mode == 3) {
		// Wildkamera nachts: Infrarot schwarz-weiß, hart, Mitte vom Blitz hell, Ecken fallen ab, grobe Blöcke
		vec2 b = floor(FRAGCOORD.xy / 3.0) * 3.0 * px;
		float l = luma(tex(b));
		l = pow(clamp(l * 5.0, 0.0, 1.0), 0.8);
		float r = length((uv - vec2(0.5, 0.48)) * vec2(1.0, 0.8));
		l *= smoothstep(0.85, 0.15, r) * 1.15;
		l += (hash(b * 500.0 + floor(time * 2.0)) - 0.5) * 0.1;
		l = floor(clamp(l, 0.0, 1.0) * 20.0) / 20.0; // wenige Stufen wie stark komprimiert
		col = vec3(l) * vec3(1.0, 0.98, 0.94);
	} else if (mode == 4) {
		// 16-mm-Film: Bildstand wackelt, Helligkeit flackert, ausgebleichte warme Farben, Korn, Kratzer, Staub
		float f = floor(time * 18.0);
		vec2 weave = vec2(hash(vec2(f, 1.0)) - 0.5, hash(vec2(f, 2.0)) - 0.5) * vec2(0.0025, 0.004);
		vec2 u = uv + weave;
		vec3 c = tex(u);
		float l = luma(c);
		col = mix(vec3(l), c, 0.55);
		col = col * vec3(1.1, 0.98, 0.78) + vec3(0.07, 0.045, 0.02);
		col = mix(col, vec3(1.0, 0.92, 0.75), smoothstep(0.7, 1.0, l) * 0.4);
		col *= 0.92 + 0.08 * hash(vec2(f, 5.0));
		col += (hash(floor(FRAGCOORD.xy / 2.0) + f * 13.0) - 0.5) * 0.12;
		// Kratzer: dünne helle Längsstriche, springen von Bild zu Bild
		for (int i = 0; i < 3; i++) {
			float sx = hash(vec2(f + float(i) * 17.0, 9.0));
			float on = step(0.45, hash(vec2(f, float(i) + 30.0)));
			col += on * 0.35 * smoothstep(1.5 * px.x, 0.0, abs(uv.x - sx));
		}
		// Staub: dunkle Flecken
		vec2 dc = floor(FRAGCOORD.xy / 6.0);
		col *= 1.0 - 0.7 * step(0.9993, hash(dc + f * 3.1));
		// Bildfenster: Ecken gerundet, Rand dunkel
		vec2 q = abs(uv - 0.5) * 2.0;
		float corner = length(max(q - vec2(0.9, 0.86), 0.0)) / 0.12;
		col *= smoothstep(1.0, 0.7, corner) * smoothstep(1.15, 0.45, length((uv - 0.5) * vec2(1.0, 0.85)) * 1.3);
	} else {
		col = tex(uv);
	}
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
