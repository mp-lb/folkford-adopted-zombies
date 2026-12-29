// Shared by every lit surface: baked reflections from one panorama, bent to fit the junction.
uniform sampler2D pano_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform float pano_max = 8.0;
const vec3 PANO_AT = vec3(0.0, 1.7, 3.0);

vec3 reflection(vec3 pos, vec3 dir, float rough) {
	vec3 p = pos - PANO_AT;
	float b = dot(p, dir);
	float disc = max(b * b - dot(p, p) + 26.0 * 26.0, 0.0);
	vec3 d = normalize(p + dir * max(-b + sqrt(disc), 0.1));
	vec2 uv = vec2(0.5 + atan(d.x, -d.z) / TAU, acos(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 c = textureLod(pano_tex, uv, sqrt(rough) * 7.0).rgb;
	return c * c * pano_max;
}
// Karis' analytic approximation of the split-sum environment BRDF.
vec3 env_brdf(vec3 f0, float rough, float nv) {
	vec4 r = rough * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
	float a = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
	vec2 ab = vec2(-1.04, 1.04) * a + r.zw;
	return f0 * ab.x + ab.y;
}
