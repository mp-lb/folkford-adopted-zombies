// Sky light and sun bounce around the district, traced at load by trace.gdshader.
// Six directions side by side, six heights below each other. Alpha is 0 inside solid things.
uniform sampler2D vol_tex : filter_linear, repeat_disable, hint_default_black;
uniform float vol_on = 0.0;
const vec2 VOL_AT = vec2(-27.0, -115.0);
const vec2 VOL_SIZE = vec2(54.0, 124.0);
const vec2 VOL_CELLS = vec2(108.0, 248.0);
const float VOL_Y[6] = { 0.2, 1.1, 2.3, 4.0, 7.0, 12.0 };

vec4 vol_tap(int face, int level, vec2 uv) { return texture(vol_tex, (vec2(float(face), float(level)) + uv) / 6.0); }

vec3 sky_light(vec3 p, vec3 n) {
	p += n * 0.4;
	vec2 uv = (p.xz - VOL_AT) / VOL_SIZE;
	vec2 away = max(abs(uv - 0.5) - 0.5, 0.0) * VOL_SIZE;
	uv = clamp(uv, 0.5 / VOL_CELLS, 1.0 - 0.5 / VOL_CELLS);
	int k = p.y < 1.1 ? 0 : p.y < 2.3 ? 1 : p.y < 4.0 ? 2 : p.y < 7.0 ? 3 : 4;
	float t = clamp((p.y - VOL_Y[k]) / (VOL_Y[k + 1] - VOL_Y[k]), 0.0, 1.0);
	int fx = n.x > 0.0 ? 0 : 1, fy = n.y > 0.0 ? 2 : 3, fz = n.z > 0.0 ? 4 : 5;
	vec3 w = n * n;
	vec4 c = mix(vol_tap(fx, k, uv), vol_tap(fx, k + 1, uv), t) * w.x + mix(vol_tap(fy, k, uv), vol_tap(fy, k + 1, uv), t) * w.y + mix(vol_tap(fz, k, uv), vol_tap(fz, k + 1, uv), t) * w.z;
	vec3 e = c.rgb / max(c.a, 0.04);
	vec3 open = mix(vec3(0.34, 0.30, 0.26), vec3(0.62, 0.64, 0.68), n.y * 0.5 + 0.5);
	return mix(e * e * 4.0, open, clamp(max(away.x, away.y) * 0.5, 0.0, 1.0)) * vec3(2.05, 2.2, 2.4) + vec3(0.014, 0.018, 0.025);  // lifted, so that soldiers can be made out in deep shade
}

// --- Sun
// Neither the sun nor the town moves, so the town's shadows are drawn once, into a map that stays put (sun_depth.gdshader).
// They look the same from everywhere. The engine's own shadows follow the camera, and are left to things that move.
uniform highp sampler2D sun_tex : filter_nearest, repeat_disable, hint_default_black;
uniform highp mat4 sun_from;  // world to map: across, down, distance from the sun
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform float sun_on = 0.0;
varying highp vec3 wpos;
varying vec3 wnrm;

float sun_tap(ivec2 at, float d) {
	vec4 c = texelFetch(sun_tex, at, 0);
	if (c.a < 0.5) return 1.0;  // open sky
	vec3 digit = floor(c.rgb * 63.75);
	return step(d, (digit.r * 4096.0 + digit.g * 64.0 + digit.b) / 262143.0);
}

// Share of the sun that reaches a place. The sun is a disc, so a shadow is crisp beside what casts it and soft far from it.
const float SUN_WIDE = 0.011;  // metres of blur for each metre between the two, about twice the real sun's
float town_shade() {
	vec3 n = normalize(wnrm);
	n *= dot(n, to_sun) < 0.0 ? -1.0 : 1.0;
	float facing = dot(n, to_sun);
	highp vec3 p = (sun_from * vec4(wpos + n * 0.05 * sqrt(1.0 - facing * facing) + to_sun * 0.03, 1.0)).xyz;
	if (any(lessThan(p.xy, vec2(0.002))) || any(greaterThan(p.xy, vec2(0.998)))) return 1.0;
	vec3 across = vec3(sun_from[0].x, sun_from[1].x, sun_from[2].x), down = vec3(sun_from[0].y, sun_from[1].y, sun_from[2].y), away = vec3(sun_from[0].z, sun_from[1].z, sun_from[2].z);
	vec2 size = vec2(textureSize(sun_tex, 0));
	float texel = 1.0 / (length(across) * size.x), deep = 1.0 / length(away);
	// A surface leans towards or away from the sun: how much further off it is, one pixel across and one down.
	vec2 lean = clamp(vec2(dot(n, normalize(across)), dot(n, normalize(down))) / max(facing, 0.05), -4.0, 4.0) * texel / deep;
	highp vec2 t = p.xy * size;
	// How far off is whatever stands in the way?
	float found = 0.0, gap = 0.0;
	for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
		vec2 o = vec2(float(x), float(y)) * 2.2;
		vec4 c = texelFetch(sun_tex, ivec2(floor(t + o)), 0);
		if (c.a < 0.5) continue;
		vec3 digit = floor(c.rgb * 63.75);
		float off = p.z + dot(o, lean) - (digit.r * 4096.0 + digit.g * 64.0 + digit.b) / 262143.0;
		if (off > 0.0) { found += 1.0; gap += off * deep; }
	}
	if (found < 0.5) return 1.0;
	if (found > 24.5) return 0.0;
	float wide = clamp(gap / found * SUN_WIDE / texel, 0.8, 5.0);  // in pixels
	// An even spread of places on the disc, each smoothed between four pixels.
	float sum = 0.0;
	for (int k = 0; k < 14; k++) {
		float a = float(k) * 2.39996323;
		vec2 o = vec2(cos(a), sin(a)) * sqrt((float(k) + 0.5) / 14.0) * wide;
		highp vec2 q = t + o - 0.5;
		ivec2 i = ivec2(floor(q));
		vec2 f = fract(q);
		float d = p.z + dot(o, lean);
		sum += mix(mix(sun_tap(i, d), sun_tap(i + ivec2(1, 0), d), f.x), mix(sun_tap(i + ivec2(0, 1), d), sun_tap(i + ivec2(1, 1), d), f.x), f.y);
	}
	return sum / 14.0;
}

// The engine's standard lighting, with the town's shadow added to the sun.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (nl > 0.0) {
		float lit = ATTENUATION;
		if (LIGHT_IS_DIRECTIONAL && sun_on > 0.5 && lit > 0.0) lit *= town_shade();
		vec3 h = normalize(VIEW + LIGHT);
		float nv = max(abs(dot(NORMAL, VIEW)), 1e-4), nh = clamp(dot(NORMAL, h), 0.0, 1.0), lh = clamp(dot(LIGHT, h), 0.0, 1.0);
		float a = ROUGHNESS * ROUGHNESS;
		float k = a / max(1.0 - nh * nh + nh * nh * a * a, 1e-6);
		vec3 f0 = mix(vec3(0.04), ALBEDO, METALLIC);
		vec3 f = f0 + (clamp(dot(f0, vec3(16.5)), METALLIC, 1.0) - f0) * pow(1.0 - lh, 5.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * lit * nl / PI;
		SPECULAR_LIGHT += LIGHT_COLOR * lit * SPECULAR_AMOUNT * nl * (k * k / PI) * f * 0.5 / mix(2.0 * nl * nv, nl + nv, a);
	}
}
