shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Traces the light arriving at one height from one direction, over the whole district.
// The map is a picture from above: r = solid up to here, g to b = something overhead (roof, lintel), a = how pale it is.
uniform sampler2D map : filter_nearest, repeat_disable;
uniform sampler2D before : filter_linear, repeat_disable, hint_default_black;  // the first pass, read by the second
uniform float again = 0.0;
uniform int face = 2;
uniform float level = 1.0;
uniform vec3 to_sun = vec3(-0.81, 0.51, 0.25);
uniform vec3 sun_rgb = vec3(3.6, 2.9, 2.05);
const vec2 AT = vec2(-27.0, -115.0);
const vec2 SIZE = vec2(54.0, 124.0);
const float TALL = 25.5;
const int RAYS = 44;

vec4 column(vec3 p) {
	vec2 uv = (p.xz - AT) / SIZE;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x >= 1.0 || uv.y >= 1.0) return vec4(0.0, 1.0, 1.0, 0.5) * vec4(TALL, TALL, TALL, 1.0);
	return texture(map, uv) * vec4(TALL, TALL, TALL, 1.0);
}
bool solid(vec4 c, float y) { return y < c.r - 0.05 || (y > c.g && y < c.b); }

float sunlit(vec3 p) {
	float t = 0.35;
	for (int i = 0; i < 16; i++) {
		vec3 q = p + to_sun * t;
		if (q.y > 19.0) break;
		if (solid(column(q), q.y)) return 0.0;
		t += max(0.3, t * 0.26);
	}
	return 1.0;
}
vec3 sky(vec3 d) {
	float h = pow(1.0 - clamp(d.y, 0.0, 1.0), 3.2);
	float s = clamp(dot(d, to_sun), 0.0, 1.0);
	return mix(vec3(0.34, 0.42, 0.54), vec3(0.80, 0.75, 0.68), h) + vec3(1.0, 0.72, 0.42) * pow(s, 6.0) * 0.45;
}
const float HIGH[6] = { 0.2, 1.1, 2.3, 4.0, 7.0, 12.0 };
// What the first pass found to arrive at a place on a wall or the ground: this is what lights deep shade.
vec3 found(vec3 p, vec3 n, vec3 otherwise) {
	if (again < 0.5) return otherwise;
	int l = p.y < 0.65 ? 0 : p.y < 1.7 ? 1 : p.y < 3.1 ? 2 : p.y < 5.5 ? 3 : p.y < 9.5 ? 4 : 5;
	int f = n.y > 0.5 ? 2 : n.x > 0.5 ? 0 : n.x < -0.5 ? 1 : n.z > 0.0 ? 4 : 5;
	vec2 uv = clamp((p.xz + n.xz * 0.5 - AT) / SIZE, vec2(0.005), vec2(0.995));
	vec4 c = texture(before, (vec2(float(f), float(l)) + uv) / 6.0);
	if (c.a < 0.1) return otherwise;
	vec3 e = c.rgb / c.a;
	return e * e * 4.0;
}
void fragment() {
	vec3 n = face == 0 ? vec3(1, 0, 0) : face == 1 ? vec3(-1, 0, 0) : face == 2 ? vec3(0, 1, 0) : face == 3 ? vec3(0, -1, 0) : face == 4 ? vec3(0, 0, 1) : vec3(0, 0, -1);
	vec3 u = abs(n.y) > 0.5 ? vec3(1, 0, 0) : vec3(0, 1, 0);
	vec3 v = cross(n, u);
	vec3 o = vec3(AT.x + UV.x * SIZE.x, level, AT.y + UV.y * SIZE.y);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < RAYS; i++) {
		float a = (float(i) + 0.5) / float(RAYS);
		float r = sqrt(a), f = float(i) * 2.39996323;
		vec3 d = normalize(u * r * cos(f) + v * r * sin(f) + n * sqrt(1.0 - a));
		float t = 0.12;
		vec3 got = vec3(-1.0);
		for (int s = 0; s < 22; s++) {
			vec3 q = o + d * t;
			if (q.y > 19.0) break;
			if (q.y < 0.0) {
				float g = o.y / max(-d.y, 0.001);
				vec3 at = o + d * g + vec3(0.0, 0.05, 0.0);
				got = vec3(0.17, 0.16, 0.15) * (sun_rgb * to_sun.y * sunlit(at) + found(at, vec3(0.0, 1.0, 0.0), vec3(0.22, 0.24, 0.27)));
				break;
			}
			vec4 c = column(q);
			if (solid(c, q.y)) {
				vec3 wall = abs(d.x) > abs(d.z) ? vec3(-sign(d.x), 0, 0) : vec3(0, 0, -sign(d.z));
				vec3 back = q - d * max(0.25, t * 0.12);
				float lit = max(dot(wall, to_sun), 0.0);
				if (lit > 0.0) lit *= sunlit(back);
				got = c.a * vec3(0.98, 0.90, 0.80) * (sun_rgb * lit + found(back, wall, vec3(0.16, 0.17, 0.19)));
				break;
			}
			t += max(0.22, t * 0.24);
		}
		sum += got.x < 0.0 ? (d.y > 0.0 ? sky(d) : vec3(0.12)) : got;
	}
	float ok = solid(column(o), level) ? 0.0 : 1.0;
	COLOR = vec4(sqrt(clamp(sum / float(RAYS) / 4.0, 0.0, 1.0)) * ok, ok);
}
