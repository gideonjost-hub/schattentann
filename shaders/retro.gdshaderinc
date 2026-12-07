// Retro-Stil (früher 3D-Grafik nachempfunden):
// - retro_snap: Eckpunkte rasten auf ein Bildschirmraster von RETRO_SNAP Bildpunkten ein (wackelnde Geometrie).
//   Aufruf am Ende von vertex(): POSITION = retro_snap(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
// - retro_tex: Texturen ohne Glättung (Texel-Mitte in der passenden Mipmap). Aufruf: retro_tex(sampler, uv, bias)
#define RETRO_SNAP 1.0

vec4 retro_snap(vec3 v, mat4 mv, mat4 proj, vec2 vp) {
	vec4 clip = proj * (mv * vec4(v, 1.0));
	if (clip.w > 0.0) {
		vec2 g = vp * 0.5 / RETRO_SNAP;
		clip.xy = round(clip.xy / clip.w * g) / g * clip.w;
	}
	return clip;
}

vec4 retro_tex(sampler2D s, vec2 uv, float bias) {
	vec2 ts = vec2(textureSize(s, 0));
	vec2 dx = dFdx(uv * ts);
	vec2 dy = dFdy(uv * ts);
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))) + bias);
	float l = min(floor(lod), float(textureQueryLevels(s) - 1)); // Texturen ohne Mipmaps: nur Stufe 0
	vec2 sz = vec2(textureSize(s, int(l)));
	return textureLod(s, (floor(uv * sz) + 0.5) / sz, l);
}
