shader_type spatial;
// Plain blockout surface with a one-metre grid, so distances can be judged by eye.
uniform vec3 colour : source_color = vec3(0.5);
varying vec3 wpos;
varying vec3 wn;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = mat3(MODEL_MATRIX) * NORMAL; }
float grid(vec2 p, float w) {
	vec2 d = fwidth(p);
	vec2 a = abs(fract(p - 0.5) - 0.5);
	vec2 l = 1.0 - smoothstep(vec2(w), vec2(w) + d * 1.2, a);
	return max(l.x, l.y) * clamp(1.0 - max(d.x, d.y) * 1.6, 0.0, 1.0);
}
void fragment() {
	vec3 n = abs(normalize(wn));
	vec2 p = n.y > 0.6 ? wpos.xz : n.x > n.z ? wpos.zy : wpos.xy;
	float g = grid(p, 0.012) * 0.42 + grid(p * 4.0, 0.02) * 0.10;
	vec2 c = floor(p);
	ALBEDO = colour * 0.55 * (1.0 - g) * (0.96 + 0.08 * mod(c.x + c.y, 2.0));
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
